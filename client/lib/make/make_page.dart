import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/night_page.dart';
import 'length_picker.dart';
import 'make_draft.dart';
import 'make_parts.dart';
import 'prompt_shelf.dart';
import 'theme_art.dart';

/// 곡 만들기 화면을 엽니다. 대기열에 넣었으면 true 입니다.
Future<bool?> showMakePage(
  BuildContext context, {
  required Api api,
  required MakeDraft draft,
}) => openPage<bool>(context, MakePage(api: api, draft: draft));

/// 어떤 곡을 만들지 받는 페이지입니다. 대기열에 넣으면 true 로 닫힙니다.
class MakePage extends StatefulWidget {
  const MakePage({super.key, required this.api, this.draft = MakeDraft.empty});

  final Api api;
  final MakeDraft draft;

  @override
  State<MakePage> createState() => _MakePageState();
}

class _MakePageState extends State<MakePage> {
  static const _maxCount = 4;

  late final _idea = TextEditingController(text: widget.draft.prompt.idea);
  late final _lyrics = TextEditingController(text: widget.draft.prompt.lyrics);
  late String _theme = widget.draft.prompt.theme;
  late Vocals _vocals = widget.draft.vocals;
  late int _count = widget.draft.count;
  late int _seconds = widget.draft.prompt.seconds;
  List<MakeTheme> _themes = const [];
  List<MakePrompt> _recent = const [];
  List<Snippet> _snippets = const [];
  bool _sending = false;

  /// 새 문구를 적는 중이면 미리 채울 글입니다.
  String? _newSnippet;
  String? _error;

  @override
  void initState() {
    super.initState();
    _idea.addListener(_onText);
    _lyrics.addListener(_onText);
    unawaited(widget.api.warmUp());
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
    seconds: _seconds,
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
      _seconds = p.seconds;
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

  void _askSnippet() {
    final range = _idea.selection;
    setState(
      () => _newSnippet = _newSnippet != null
          ? null
          : range.isValid
          ? range.textInside(_idea.text).trim()
          : '',
    );
  }

  Future<void> _addSnippet(String text) async {
    setState(() => _newSnippet = null);
    if (text.isEmpty) return;
    await _try(() async {
      final made = await widget.api.addSnippet(text);
      if (!mounted || _snippets.any((s) => s.id == made.id)) return;
      setState(() => _snippets = [..._snippets, made]);
    });
  }

  /// 사진을 넘기면 다음 테마로 갑니다. 맨 앞은 테마를 고르지 않은 자리입니다.
  void _swipe(int by) {
    final to = _themes.indexWhere((t) => t.id == _theme) + by;
    if (to < -1 || to >= _themes.length) return;
    HapticFeedback.selectionClick();
    _pickTheme(to < 0 ? _themes.first : _themes[to]);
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
        seconds: p.seconds,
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
    final name = _themeName(_theme);
    return NightPage(
      artId: _theme,
      art: ThemeArt(id: _theme),
      title: name.isEmpty ? s.makeUntitled : name,
      onSwipe: _themes.isEmpty ? null : _swipe,
      footer: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          12 + MediaQuery.paddingOf(context).bottom,
        ),
        child: NightButton(
          error: _error,
          busy: _sending,
          label: _songs > 1 ? s.makeSubmitCount(_songs) : s.makeSubmit,
          onPressed: _canSend ? _send : null,
        ),
      ),
      children: [
        if (_themes.isNotEmpty)
          ThemeStrip(themes: _themes, picked: _theme, onPick: _pickTheme),
        const SizedBox(height: 16),
        _inset(
          MakeField(
            key: const Key('make-idea'),
            controller: _idea,
            hint: _theme.isEmpty ? s.makeIdeaHint : s.makeIdeaHintTheme,
            minLines: 2,
            maxLines: 7,
            maxLength: 2000,
          ),
        ),
        SnippetBar(
          snippets: _snippets,
          idea: _idea.text,
          onToggle: (text) => _setIdea(toggleSnippet(_idea.text, text)),
          onAdd: _askSnippet,
          onRemove: _removeSnippet,
        ),
        if (_newSnippet != null)
          _inset(SnippetInput(initial: _newSnippet!, onSave: _addSnippet)),
        const _Rule(),
        _inset(MakeLabel(s.makeVocals)),
        const SizedBox(height: 12),
        _inset(
          VocalsPicker(
            value: _vocals,
            nameOf: (v) => _vocalsName(s, v),
            onPick: (v) => _change(() => _vocals = v),
          ),
        ),
        // AnimatedSize 는 길이가 0 이면 오류를 내므로 움직임을 줄일 때도 1ms 를 줍니다.
        AnimatedSize(
          duration: Duration(milliseconds: reducedMotion(context) ? 1 : 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _vocals == Vocals.own
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: MakeField(
                    key: const Key('make-lyrics'),
                    controller: _lyrics,
                    hint: s.makeLyricsHint,
                    minLines: 4,
                    maxLines: 12,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const _Rule(),
        _inset(
          LengthPicker(
            seconds: _seconds,
            onPick: (v) => _change(() => _seconds = v),
          ),
        ),
        // 직접 쓴 가사는 한 곡에만 붙으므로 곡 수를 묻지 않습니다.
        if (_vocals != Vocals.own) ...[
          const _Rule(),
          _inset(
            Row(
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
        ],
        if (_recent.isNotEmpty) ...[
          const _Rule(),
          _inset(MakeLabel(s.makeRecent)),
          const SizedBox(height: 12),
          RecentRail(
            prompts: _recent,
            themeName: _themeName,
            onUse: _useRecent,
            onForget: _forget,
          ),
        ],
      ],
    );
  }

  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );
}

/// 묶음 사이의 가는 줄입니다.
class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, 20),
    child: Divider(height: 1, color: Palette.line),
  );
}
