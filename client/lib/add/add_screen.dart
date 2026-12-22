import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../make/make_draft.dart';
import '../make/make_page.dart';
import '../make/theme_art.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/pager.dart';
import '../widgets/skeleton.dart';
import 'deck.dart';
import 'jobs_watch.dart';

/// 추가 화면입니다. 내가 만든 수노 곡 주소는 녹음 대기열에 넣고, 가진 곡 파일은 바로 올립니다.
class AddScreen extends StatefulWidget {
  const AddScreen({
    super.key,
    required this.api,
    required this.watch,
    this.opened,
    this.onHear,
  });

  final Api api;
  final JobsWatch watch;

  /// 만드는 중인 곡을 재생 화면에서 듣게 합니다.
  final ValueChanged<Job>? onHear;

  /// 추가 탭을 누를 때마다 값이 오릅니다. 그때 클립보드의 수노 주소를 입력칸에 넣습니다.
  final ValueListenable<int>? opened;

  /// 클립보드 글에서 수노 곡 주소만 골라냅니다.
  static List<String> sunoLinks(String text) => RegExp(
    r'https?://(?:www\.)?suno\.com/(?:song|s|hook)/[A-Za-z0-9-]+',
  ).allMatches(text).map((m) => m.group(0)!).toSet().toList();

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  /// 작업 기록에서 보고 있는 쪽입니다.
  int _page = 0;
  static const _pageSize = 6;

  final _input = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;
  String? _note;
  bool _noteBad = false;

  /// 올리는 중이면 (끝낸 수, 전체 수) 입니다.
  (int, int)? _uploading;

  static const _audioTypes = [
    'mp3',
    'm4a',
    'flac',
    'wav',
    'ogg',
    'opus',
    'aac',
  ];

  /// 이미 한 번 넣어 준 클립보드 글입니다. 지운 뒤 탭을 다시 열어도 또 넣지 않습니다.
  String? _pasted;

  /// 서버가 곡 만들기를 켜 두었는지입니다. 켜 둔 서버에서만 만들기 카드를 보여 줍니다.
  bool _canMake = false;

  @override
  void initState() {
    super.initState();
    _checkMake();
    widget.opened?.addListener(_checkMake);
    // 탭 화면은 앱이 뜰 때 한꺼번에 만들어지므로 여기서 클립보드를 읽으면 누르지도 않았는데 읽게 됩니다.
    // 폰 브라우저는 클립보드를 읽을 때마다 붙여넣기 확인 풍선을 띄우므로, 웹에서는 저절로 읽지 않고
    // 입력칸의 붙여넣기 단추를 누를 때만 읽습니다. 앱은 풍선이 없어 탭을 열 때 알아서 넣습니다.
    if (!kIsWeb) widget.opened?.addListener(_pasteFromClipboard);
  }

  Future<void> _pasteFromClipboard() async {
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Exception {
      return; // 권한을 거절하면 그냥 손으로 붙여 넣으면 됩니다.
    }
    if (!mounted || text == null || text == _pasted) return;
    final links = AddScreen.sunoLinks(text);
    if (links.isEmpty || _input.text.trim().isNotEmpty) return;
    _pasted = text;
    _input.text = links.join('\n');
    _say(S.of(context).pastedFromClipboard(links.length));
  }

  /// 붙여넣기 단추를 눌렀을 때입니다. 수노 주소만 골라 넣고, 없으면 복사한 글을 그대로 넣습니다.
  Future<void> _pasteOnTap() async {
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Exception {
      return;
    }
    if (!mounted || text == null || text.trim().isEmpty) return;
    final links = AddScreen.sunoLinks(text);
    _input.text = links.isEmpty ? text.trim() : links.join('\n');
    _pasted = text;
    if (links.isNotEmpty) _say(S.of(context).pastedFromClipboard(links.length));
  }

  /// 앱이 뜰 때와 추가 탭을 열 때마다 묻습니다. 한 번 실패해도 카드가 영영 숨지 않습니다.
  void _checkMake() {
    if (_canMake) return;
    widget.api.canMake().then((on) {
      if (mounted && on) setState(() => _canMake = true);
    });
  }

  @override
  void dispose() {
    widget.opened?.removeListener(_checkMake);
    widget.opened?.removeListener(_pasteFromClipboard);
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _say(String text, {bool bad = false}) => setState(() {
    _note = text;
    _noteBad = bad;
  });

  Future<void> _submit() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final s = S.of(context);
    setState(() => _sending = true);
    try {
      final urls = text
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      final n = await widget.api.add(urls);
      _input.clear();
      _say(n > 0 ? s.queued(n) : s.alreadyHave);
      await widget.watch.refresh();
    } on Exception catch (e) {
      _say(s.describe(e), bad: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _upload() async {
    if (_uploading != null) return;
    final s = S.of(context);
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _audioTypes,
      );
    } on Exception catch (e) {
      _say(s.describe(e), bad: true);
      return;
    }
    if (files.isEmpty || !mounted) return;
    var added = 0, skipped = 0;
    Object? failure;
    for (var i = 0; i < files.length; i++) {
      setState(() => _uploading = (i, files.length));
      try {
        final bytes = await files[i].readAsBytes();
        (await widget.api.upload(files[i].name, bytes)) ? added++ : skipped++;
      } on Exception catch (e) {
        failure = e;
      }
    }
    if (!mounted) return;
    setState(() => _uploading = null);
    if (added > 0) {
      await HapticFeedback.mediumImpact();
      widget.watch.onFinished();
    }
    failure != null && added == 0 && skipped == 0
        ? _say(s.describe(failure), bad: true)
        : _say(s.uploadDone(added, skipped), bad: failure != null);
  }

  /// 만들기 창을 엽니다. [from] 을 주면 그 곡을 부탁했던 내용으로 채워서 엽니다.
  Future<void> _openMake({MakePrompt? from}) async {
    final s = S.of(context);
    final draft = from == null ? await MakeDraft.load() : MakeDraft(from);
    if (!mounted) return;
    final queued = await showMakePage(context, api: widget.api, draft: draft);
    if (queued != true || !mounted) return;
    _say(s.makeQueued);
    await widget.watch.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: widget.watch,
        builder: (context, _) {
          final w = widget.watch;
          final history = PageSlice(
            w.jobs.where((j) => !j.isRunning).toList(),
            _page,
            _pageSize,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Text(
                S.of(context).tabAdd,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 14),
              if (_canMake) ...[
                _MakeCard(onTap: () => _openMake()),
                const SizedBox(height: 16),
              ],
              _InputRow(
                controller: _input,
                focus: _focus,
                busy: _sending,
                onSubmit: _submit,
                onPaste: kIsWeb ? _pasteOnTap : null,
              ),
              if (_note != null || w.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
                  child: Text(
                    w.error != null ? S.of(context).describe(w.error!) : _note!,
                    style: TextStyle(
                      fontSize: 12,
                      color: (_noteBad || w.error != null)
                          ? Palette.bad
                          : Palette.faint,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 0, 0),
                child: Text(
                  S.of(context).sunoOwnNote,
                  style: const TextStyle(fontSize: 14, color: Palette.faint),
                ),
              ),
              const SizedBox(height: 14),
              _UploadCard(progress: _uploading, onTap: _upload),
              const SizedBox(height: 16),
              Deck(
                api: widget.api,
                job: w.running,
                waiting: w.waiting,
                onCancel: () => w.running == null ? null : w.cancel(w.running!),
                onHear: widget.onHear == null || w.running == null
                    ? null
                    : () => widget.onHear!(w.running!),
              ),
              LoadSwitch(
                loading: !w.loaded,
                skeleton: const _HistorySkeleton(),
                child: history.items.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _HistoryTitle(),
                          for (final (i, j) in history.items.indexed)
                            Appear(
                              key: ValueKey((history.page, j.id)),
                              index: i,
                              rise: 20,
                              child: _JobRow(
                                job: j,
                                onCancel: () => w.cancel(j),
                                onRetry: () => w.retry(j),
                                onRemake: j.prompt == null
                                    ? null
                                    : () => _openMake(from: j.prompt),
                              ),
                            ),
                          Pager(
                            page: history.page,
                            pages: history.pages,
                            onPage: (p) => setState(() => _page = p),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InputRow extends StatelessWidget {
  const _InputRow({
    required this.controller,
    required this.focus,
    required this.busy,
    required this.onSubmit,
    this.onPaste,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool busy;
  final VoidCallback onSubmit;

  /// 웹에서만 입력칸 안에 붙여넣기 단추를 둡니다.
  final VoidCallback? onPaste;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          focusNode: focus,
          onSubmitted: (_) => onSubmit(),
          textInputAction: TextInputAction.go,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: S.of(context).inputHint,
            suffixIcon: onPaste == null
                ? null
                : IconButton(
                    key: const Key('add-paste'),
                    tooltip: S.of(context).pasteLabel,
                    icon: const Icon(Icons.content_paste_rounded, size: 20),
                    color: Palette.secondary,
                    onPressed: onPaste,
                  ),
            hintStyle: const TextStyle(color: Palette.faint),
            filled: true,
            fillColor: Palette.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(100),
              borderSide: const BorderSide(color: Palette.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(100),
              borderSide: const BorderSide(color: Palette.ink),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Semantics(
        button: true,
        label: S.of(context).submit,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onSubmit,
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Palette.butter,
              ),
              alignment: Alignment.center,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Palette.deep,
                      ),
                    )
                  : const Icon(
                      Icons.add_rounded,
                      size: 26,
                      color: Palette.deep,
                    ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.progress, required this.onTap});

  final (int, int)? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = progress;
    return Semantics(
      button: true,
      label: s.uploadTitle,
      child: Material(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: p == null ? onTap : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Palette.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Palette.butter,
                  ),
                  alignment: Alignment.center,
                  child: p == null
                      ? const Icon(
                          Icons.upload_rounded,
                          size: 24,
                          color: Palette.deep,
                        )
                      : const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Palette.deep,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p == null ? s.uploadTitle : s.uploading(p.$1 + 1, p.$2),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        s.uploadNote,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Palette.faint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryTitle extends StatelessWidget {
  const _HistoryTitle();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 22, 0, 8),
    child: Text(
      S.of(context).history,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    ),
  );
}

/// 작업 기록을 처음 받는 동안의 자리입니다. [_JobRow] 와 같은 카드 모양입니다.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  static const _widths = [.7, .52, .62];

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('history-skeleton'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _HistoryTitle(),
      Skeleton(
        child: LayoutBuilder(
          builder: (context, box) {
            final text = box.maxWidth - 14 - 8 - 18 - 10;
            return Column(
              children: [
                for (final f in _widths)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    decoration: BoxDecoration(
                      color: Palette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Palette.line),
                    ),
                    child: Row(
                      children: [
                        const Bone(width: 18, height: 18, circle: true),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextBone(
                              style: const TextStyle(fontSize: 14),
                              width: text * f,
                            ),
                            TextBone(
                              style: const TextStyle(fontSize: 12),
                              width: text * f * .55,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class _JobRow extends StatelessWidget {
  const _JobRow({
    required this.job,
    required this.onCancel,
    required this.onRetry,
    this.onRemake,
  });

  final Job job;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  /// 부탁했던 내용을 만들기 창에 다시 채웁니다. 내가 부탁한 곡에만 있습니다.
  final VoidCallback? onRemake;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final (icon, color, text) = switch (job.status) {
      'done' => (Icons.check_circle_rounded, Palette.good, s.jobDone),
      'failed' => (
        Icons.error_rounded,
        Palette.bad,
        job.detail.isEmpty ? s.jobFailed : job.detail,
      ),
      'canceled' => (
        Icons.remove_circle_outline_rounded,
        Palette.faint,
        s.jobStopped,
      ),
      _ => (Icons.schedule_rounded, Palette.faint, s.jobWaiting),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Palette.line),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.label.isEmpty ? s.crateMade : job.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${job.isMake ? s.crateMade : s.suno} · $text',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, color: Palette.faint),
                ),
              ],
            ),
          ),
          if (onRemake != null && !job.isActive)
            IconButton(
              key: Key('job-remake-${job.id}'),
              tooltip: s.makeAgain,
              onPressed: onRemake,
              icon: const Icon(
                Icons.tune_rounded,
                size: 20,
                color: Palette.ink,
              ),
            ),
          // 실패했거나 멈춘 곡은 같은 주소로 다시 녹음할 수 있습니다.
          if (job.status == 'failed' || job.status == 'canceled')
            Semantics(
              button: true,
              label: s.retryJob,
              child: Tooltip(
                message: s.retryJob,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: Key('job-retry-${job.id}'),
                    onTap: onRetry,
                    child: const SizedBox.square(
                      dimension: 40,
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 21,
                        color: Palette.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (job.isActive)
            Semantics(
              button: true,
              label: s.removeFromQueue,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onCancel,
                  child: const SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: Palette.secondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 곡 만들기로 들어가는 큰 그림 카드입니다.
class _MakeCard extends StatelessWidget {
  const _MakeCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Semantics(
      button: true,
      label: s.makeTitle,
      child: Pressable(
        key: const Key('make-open'),
        scale: .97,
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 208,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ThemeArt(id: 'citypop'),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [.2, 1],
                      colors: [
                        Palette.deep.withValues(alpha: 0),
                        Palette.deep.withValues(alpha: .88),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.makeTitle,
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.5,
                                color: Palette.paper,
                              ),
                            ),
                            Text(
                              s.makeNote,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Palette.paper,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      const CircleAvatar(
                        radius: 24,
                        backgroundColor: Palette.butter,
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          size: 24,
                          color: Palette.deep,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
