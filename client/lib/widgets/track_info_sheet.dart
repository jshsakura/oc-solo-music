import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import 'download.dart';
import 'sleeve.dart';

/// 곡 파일에 담긴 정보를 아래에서 올라오는 시트로 보여줍니다.
/// 스타일과 가사는 복사할 수 있어서 같은 결의 곡을 다시 만들 때 그대로 붙여 넣습니다.
Future<void> showTrackInfo(
  BuildContext context, {
  required Track track,
  required Api api,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Palette.surface,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.7,
    maxChildSize: 0.95,
    builder: (_, scroll) => _InfoBody(track: track, api: api, scroll: scroll),
  ),
);

class _InfoBody extends StatefulWidget {
  const _InfoBody({
    required this.track,
    required this.api,
    required this.scroll,
  });

  final Track track;
  final Api api;
  final ScrollController scroll;

  @override
  State<_InfoBody> createState() => _InfoBodyState();
}

class _InfoBodyState extends State<_InfoBody> {
  late final Future<TrackInfo> _info = widget.api.info(widget.track.id);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        _Header(track: widget.track, api: widget.api),
        const SizedBox(height: 16),
        _DownloadButton(track: widget.track, api: widget.api),
        const SizedBox(height: 16),
        FutureBuilder<TrackInfo>(
          future: _info,
          builder: (context, snap) {
            if (snap.hasError) {
              return _Note(
                snap.error is ApiException
                    ? s.describe(snap.error! as ApiException)
                    : s.apiFail(ApiFail.info),
              );
            }
            final info = snap.data;
            if (info == null) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return _Details(info: info);
          },
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.track, required this.api});

  final Track track;
  final Api api;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Sleeve(track: track, api: api, size: 64, radius: 10),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              track.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (track.artist.isNotEmpty)
              Text(
                track.artist,
                style: const TextStyle(fontSize: 14, color: Palette.secondary),
              ),
          ],
        ),
      ),
    ],
  );
}

class _Details extends StatelessWidget {
  const _Details({required this.info});

  final TrackInfo info;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final suno = Uri.tryParse(info.sunoUrl);
    // 올린 파일에 든 아무 주소나 열지 않도록 수노 주소일 때만 단추를 둡니다.
    final fromSuno =
        suno != null && suno.scheme == 'https' && suno.host == 'suno.com';
    final rows = [
      (s.infoAlbum, info.album),
      (s.infoYear, info.year),
      (s.infoLength, info.duration > 0 ? formatTime(info.duration) : ''),
      (s.infoAdded, _day(info.added)),
      (s.infoModel, info.sunoModel),
    ].where((r) => r.$2.isNotEmpty).toList();
    final empty =
        rows.isEmpty && info.genre.isEmpty && info.lyrics.isEmpty && !fromSuno;
    if (empty) return _Note(s.infoNothing);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in rows) _Row(label: label, value: value),
        if (fromSuno)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => launchUrl(suno, webOnlyWindowName: '_blank'),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(s.infoOpenSuno),
            ),
          ),
        if (info.genre.isNotEmpty)
          _Block(label: fromSuno ? s.infoStyle : s.infoGenre, text: info.genre),
        if (info.lyrics.isNotEmpty)
          _Block(label: s.lyricsLabel, text: info.lyrics),
      ],
    );
  }

  static String _day(int seconds) {
    if (seconds <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: const TextStyle(color: Palette.faint)),
        ),
        Expanded(child: SelectableText(value)),
      ],
    ),
  );
}

/// 제목 줄 오른쪽에 복사 단추가 붙은 긴 글입니다.
/// 복사했다는 표시는 단추 자리에 잠깐 띄웁니다. 스낵바는 시트 뒤에 깔려 보이지 않습니다.
class _Block extends StatefulWidget {
  const _Block({required this.label, required this.text});

  final String label;
  final String text;

  @override
  State<_Block> createState() => _BlockState();
}

class _BlockState extends State<_Block> {
  var _copied = false;
  Timer? _reset;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
    } on PlatformException {
      return; // 브라우저가 클립보드를 막으면 글을 길게 눌러 직접 고를 수 있습니다
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: _copy,
              icon: Icon(
                _copied ? Icons.check_rounded : Icons.copy_rounded,
                size: 18,
              ),
              label: Text(_copied ? S.of(context).copied : S.of(context).copy),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Palette.sunk,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            widget.text,
            style: const TextStyle(height: 1.5),
          ),
        ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Palette.secondary),
    ),
  );
}

class _DownloadButton extends StatefulWidget {
  const _DownloadButton({required this.track, required this.api});

  final Track track;
  final Api api;

  @override
  State<_DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<_DownloadButton> {
  /// 결과는 단추 글자로 알립니다. 스낵바는 시트 뒤에 깔려 보이지 않습니다.
  bool? _ok;

  Future<void> _download() async {
    bool ok;
    try {
      ok = await downloadTrack(widget.api, widget.track.id);
    } on Exception {
      ok = false;
    }
    if (mounted) setState(() => _ok = ok);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return FilledButton.icon(
      key: const Key('info-download'),
      style: FilledButton.styleFrom(
        backgroundColor: Palette.butter,
        foregroundColor: Palette.ink,
        minimumSize: const Size.fromHeight(50),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      onPressed: _download,
      icon: Icon(_ok == true ? Icons.check_rounded : Icons.download_rounded),
      label: Text(switch (_ok) {
        null => s.download,
        true => s.downloadStarted,
        false => s.downloadFailed,
      }),
    );
  }
}
