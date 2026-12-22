import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'make_draft.dart';
import 'make_parts.dart';
import 'make_stage.dart';
import 'prompt_shelf.dart';

/// 곡 만들기 창을 엽니다. 대기열에 넣었으면 true 입니다.
Future<bool?> showMakeSheet(
  BuildContext context, {
  required Api api,
  required MakeDraft draft,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Palette.ground,
  clipBehavior: Clip.antiAlias,
  constraints: const BoxConstraints(maxWidth: 600),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => FractionallySizedBox(
    heightFactor: .96,
    child: MakeSheet(api: api, draft: draft),
  ),
);

/// 어떤 곡을 만들지 받는 창입니다. 대기열에 넣으면 true 로 닫힙니다.
class MakeSheet extends StatefulWidget {
  const MakeSheet({super.key, required this.api, this.draft = MakeDraft.empty});

  final Api api;
  final MakeDraft draft;

  @override
  State<MakeSheet> createState() => _MakeSheetState();
}

class _MakeSheetState extends State<MakeSheet> {
  static const _maxCount = 4;

  late final _idea = TextEditingController(text: widget.draft.prompt.idea);
  late final _lyrics = TextEditingController(text: widget.draft.prompt.lyrics);
  late String _theme = widget.draft.prompt.theme;
  late Vocals _vocals = widget.draft.vocals;
  late int _count = widget.draft.count;
  List<MakeTheme> _themes = const [];
  List<MakePrompt> _recent = const [];
  List<Snippet> _snippets = const [];
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _idea.addListener(_onText);
    _lyrics.addListener(_onText);
    widget.api.themes().then((list) {
      if (mounted) setState(() => _themes = list);
    });
    widget.api.prompts().then((shelf) {
      if (!mounted) return;
      setState(() {
        _recent = shelf.recent;
        _snippets = shelf.snippets;
      });
    });
  }

  @override
  void dispose() {
    _idea.dispose();
    _lyrics.dispose();
    super.dispose();
  }

  bool get _canSend =>
      !_sending && (_theme.isNotEmpty || _idea.text.trim().isNotEmpty);

  /// 직접 쓴 가사는 한 곡에만 붙습니다.
  int get _songs => _vocals == Vocals.own ? 1 : _count;

  MakePrompt get _prompt => MakePrompt(
    idea: _idea.text.trim(),
    theme: _theme,
    lyrics: _vocals == Vocals.own ? _lyrics.text.trim() : '',
    instrumental: _vocals == Vocals.none,
  );

  void _onText() => _change(() {});

  /// 고친 것은 바로 기기에 남겨, 실수로 닫아도 다음에 그대로 열립니다.
  void _change(VoidCallback edit) {
    setState(edit);
    unawaited(MakeDraft(_prompt, count: _count).save());
  }

  /// 같은 테마를 다시 누르면 풉니다. 연주곡인지는 그 테마의 기본을 따르되, 직접 쓴 가사는 지키고 둡니다.
  void _pickTheme(MakeTheme theme) => _change(() {
    _theme = _theme == theme.id ? '' : theme.id;
    if (_vocals == Vocals.own) return;
    _vocals = _theme.isNotEmpty && theme.instrumental
        ? Vocals.none
        : Vocals.auto;
  });

  void _setIdea(String text) => _idea.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  void _useRecent(MakePrompt p) {
    HapticFeedback.selectionClick();
    _lyrics.text = p.lyrics;
    _setIdea(p.idea);
    _change(() {
      _theme = p.theme;
      _vocals = MakeDraft(p).vocals;
    });
  }

  Future<void> _try(Future<void> Function() action) async {
    final s = S.of(context);
    try {
      await action();
      if (mounted) setState(() => _error = null);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = s.describe(e));
    }
  }

  Future<void> _forget(MakePrompt p) => _try(() async {
    await widget.api.forgetPrompt(p.id);
    if (!mounted) return;
    setState(() => _recent = _recent.where((r) => r.id != p.id).toList());
  });

  Future<void> _addSnippet() async {
    final range = _idea.selection;
    final picked = range.isValid ? range.textInside(_idea.text).trim() : '';
    final text = await askSnippet(context, picked);
    if (text == null || text.isEmpty) return;
    await _try(() async {
      final made = await widget.api.addSnippet(text);
      if (!mounted || _snippets.any((s) => s.id == made.id)) return;
      setState(() => _snippets = [..._snippets, made]);
    });
  }

  Future<void> _removeSnippet(Snippet snippet) => _try(() async {
    await widget.api.removeSnippet(snippet.id);
    if (!mounted) return;
    setState(
      () => _snippets = _snippets.where((s) => s.id != snippet.id).toList(),
    );
  });

  Future<void> _send() async {
    if (!_canSend) return;
    final s = S.of(context);
    final p = _prompt;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.api.make(
        idea: p.idea,
        theme: p.theme,
        count: _songs,
        lyrics: p.lyrics,
        instrumental: p.instrumental,
      );
      await MakeDraft.empty.save();
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = s.describe(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _vocalsName(S s, Vocals v) => switch (v) {
    Vocals.auto => s.makeVocalsAuto,
    Vocals.own => s.makeVocalsOwn,
    Vocals.none => s.makeInstrumental,
  };

  String _themeName(String id) =>
      _themes.where((t) => t.id == id).firstOrNull?.name ?? '';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final idea = _idea.text.trim();
    final themeName = _themeName(_theme);
    return Material(
      color: Palette.ground,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            _header(s),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8, bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _inset(
                      MakeStage(
                        theme: _theme,
                        title: idea.isNotEmpty
                            ? idea
                            : themeName.isNotEmpty
                            ? themeName
                            : s.makeUntitled,
                        note: [
                          if (idea.isNotEmpty && themeName.isNotEmpty)
                            themeName,
                          _vocalsName(s, _vocals),
                        ].join(' · '),
                      ),
                    ),
                    if (_themes.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      _inset(MakeLabel(s.makeThemes)),
                      const SizedBox(height: 10),
                      ThemeRail(
                        themes: _themes,
                        picked: _theme,
                        onPick: _pickTheme,
                      ),
                    ],
                    const SizedBox(height: 20),
                    _inset(_promptCard(s)),
                    if (_recent.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      _inset(MakeLabel(s.makeRecent)),
                      const SizedBox(height: 10),
                      RecentRail(
                        prompts: _recent,
                        themeName: _themeName,
                        onUse: _useRecent,
                        onForget: _forget,
                      ),
                    ],
                    const SizedBox(height: 24),
                    _inset(MakeLabel(s.makeVocals)),
                    const SizedBox(height: 10),
                    _inset(
                      VocalsPicker(
                        value: _vocals,
                        nameOf: (v) => _vocalsName(s, v),
                        onPick: (v) => _change(() => _vocals = v),
                      ),
                    ),
                    // AnimatedSize 는 길이가 0 이면 오류를 내므로 움직임을 줄일 때도 1ms 를 줍니다.
                    AnimatedSize(
                      duration: Duration(
                        milliseconds: reducedMotion(context) ? 1 : 220,
                      ),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _vocals == Vocals.own
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                              child: MakeCard(
                                child: MakeField(
                                  key: const Key('make-lyrics'),
                                  controller: _lyrics,
                                  hint: s.makeLyricsHint,
                                  minLines: 4,
                                  maxLines: 10,
                                ),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                              child: Row(
                                children: [
                                  Expanded(child: MakeLabel(s.makeCount)),
                                  for (var n = 1; n <= _maxCount; n++)
                                    CountDot(
                                      key: Key('make-count-$n'),
                                      count: n,
                                      on: _count == n,
                                      onTap: () => _change(() => _count = n),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            _footer(s),
          ],
        ),
      ),
    );
  }

  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );

  Widget _header(S s) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            s.makeTitle,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: const Key('make-close'),
          tooltip: s.makeClose,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded, color: Palette.secondary),
        ),
      ],
    ),
  );

  Widget _promptCard(S s) => MakeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MakeField(
          key: const Key('make-idea'),
          controller: _idea,
          hint: _theme.isEmpty ? s.makeIdeaHint : s.makeIdeaHintTheme,
          minLines: 3,
          maxLines: 7,
          maxLength: 2000,
        ),
        const Divider(height: 1, color: Palette.line),
        SnippetBar(
          snippets: _snippets,
          idea: _idea.text,
          onToggle: (text) => _setIdea(toggleSnippet(_idea.text, text)),
          onAdd: _addSnippet,
          onRemove: _removeSnippet,
        ),
      ],
    ),
  );

  Widget _footer(S s) => Container(
    padding: EdgeInsets.fromLTRB(
      20,
      12,
      20,
      12 + MediaQuery.paddingOf(context).bottom,
    ),
    decoration: const BoxDecoration(
      color: Palette.ground,
      border: Border(top: BorderSide(color: Palette.line)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: Palette.bad),
            ),
          ),
        FilledButton(
          key: const Key('make-send'),
          style: FilledButton.styleFrom(
            backgroundColor: Palette.butter,
            foregroundColor: Palette.ink,
            disabledBackgroundColor: Palette.sunk,
            disabledForegroundColor: Palette.faint,
            minimumSize: const Size.fromHeight(56),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: _canSend ? _send : null,
          child: _sending
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Palette.ink,
                  ),
                )
              : Text(_songs > 1 ? s.makeSubmitCount(_songs) : s.makeSubmit),
        ),
      ],
    ),
  );
}
