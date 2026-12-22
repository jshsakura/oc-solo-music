import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'make_draft.dart';
import 'theme_art.dart';

/// 설명 칸 아래의 스니펫 줄입니다. 저장한 것이 없으면 시작용 문구를 보여 줍니다.
class SnippetBar extends StatefulWidget {
  const SnippetBar({
    super.key,
    required this.snippets,
    required this.idea,
    required this.onToggle,
    required this.onAdd,
    required this.onRemove,
  });

  final List<Snippet> snippets;
  final String idea;
  final ValueChanged<String> onToggle;
  final VoidCallback onAdd;
  final ValueChanged<Snippet> onRemove;

  @override
  State<SnippetBar> createState() => _SnippetBarState();
}

class _SnippetBarState extends State<SnippetBar> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final saved = widget.snippets;
    final editing = _editing && saved.isNotEmpty;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(left: 12),
              child: Row(
                children: [
                  _Chip(
                    key: const Key('snippet-add'),
                    label: s.snippetAdd,
                    icon: Icons.add_rounded,
                    onTap: widget.onAdd,
                  ),
                  if (saved.isEmpty)
                    for (final text in s.snippetStarters) _phrase(text),
                  for (final snippet in saved)
                    editing
                        ? _Chip(
                            key: Key('snippet-remove-${snippet.id}'),
                            label: snippet.text,
                            icon: Icons.close_rounded,
                            hint: s.makeForget,
                            onTap: () => widget.onRemove(snippet),
                          )
                        : _phrase(snippet.text),
                ],
              ),
            ),
          ),
          if (saved.isNotEmpty)
            IconButton(
              key: const Key('snippet-edit'),
              tooltip: editing ? s.snippetDone : s.snippetEdit,
              onPressed: () => setState(() => _editing = !editing),
              icon: Icon(
                editing ? Icons.check_rounded : Icons.edit_outlined,
                size: 20,
                color: Palette.secondary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _phrase(String text) => _Chip(
    key: Key('snippet-$text'),
    label: text,
    on: hasSnippet(widget.idea, text),
    onTap: () => widget.onToggle(text),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.hint,
    this.on = false,
  });

  final String label;
  final String? hint;
  final IconData? icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    hint: hint,
    child: Pressable(
      scale: .95,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      // 보이는 알약은 36 이지만 누르는 자리는 줄 높이를 다 씁니다.
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(right: 8),
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: Duration(milliseconds: reducedMotion(context) ? 0 : 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: on ? Palette.butter : Palette.ground,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: Palette.ink),
                const SizedBox(width: 4),
              ],
              Text(label, style: const TextStyle(fontSize: 14)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 최근에 쓴 프롬프트입니다. 누르면 창 전체가 그때 내용으로 채워집니다.
class RecentRail extends StatelessWidget {
  const RecentRail({
    super.key,
    required this.prompts,
    required this.themeName,
    required this.onUse,
    required this.onForget,
  });

  final List<MakePrompt> prompts;
  final String Function(String id) themeName;
  final ValueChanged<MakePrompt> onUse, onForget;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 76,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: prompts.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, i) => _card(S.of(context), prompts[i]),
    ),
  );

  Widget _card(S s, MakePrompt p) {
    final theme = themeName(p.theme);
    final note = [
      if (p.idea.isNotEmpty && theme.isNotEmpty) theme,
      if (p.instrumental)
        s.makeInstrumental
      else if (p.lyrics.isNotEmpty)
        s.makeVocalsOwn
      else
        s.makeVocalsAuto,
    ].join(' · ');
    return Container(
      width: 284,
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Palette.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              child: Pressable(
                key: Key('recent-${p.id}'),
                scale: .97,
                onTap: () => onUse(p),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox.square(
                          dimension: 52,
                          child: ThemeArt(id: p.theme, size: 52),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.idea.isEmpty ? theme : p.idea,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Palette.secondary,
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
          ),
          IconButton(
            key: Key('recent-forget-${p.id}'),
            tooltip: s.makeForget,
            onPressed: () => onForget(p),
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: Palette.faint,
            ),
          ),
        ],
      ),
    );
  }
}

/// 새 스니펫을 받습니다. 설명에서 골라 둔 글이 있으면 [initial] 로 미리 채웁니다.
Future<String?> askSnippet(BuildContext context, String initial) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SnippetDialog(initial: initial),
    );

class _SnippetDialog extends StatefulWidget {
  const _SnippetDialog({required this.initial});

  final String initial;

  @override
  State<_SnippetDialog> createState() => _SnippetDialogState();
}

class _SnippetDialogState extends State<_SnippetDialog> {
  static const _max = 80;

  late final _text = TextEditingController(
    text: widget.initial.characters.take(_max).toString(),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_text.text.trim());

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      title: Text(
        s.snippetAdd,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        key: const Key('snippet-text'),
        controller: _text,
        autofocus: true,
        maxLength: _max,
        style: const TextStyle(fontSize: 16),
        cursorColor: Palette.ink,
        decoration: InputDecoration(
          hintText: s.snippetHint,
          hintStyle: const TextStyle(color: Palette.faint),
          counterText: '',
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Palette.ink, width: 2),
          ),
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            s.makeClose,
            style: const TextStyle(color: Palette.secondary),
          ),
        ),
        TextButton(
          key: const Key('snippet-save'),
          onPressed: _save,
          child: Text(
            s.snippetSave,
            style: const TextStyle(
              color: Palette.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
