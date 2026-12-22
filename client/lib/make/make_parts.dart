import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'make_draft.dart';
import 'theme_art.dart';

class MakeLabel extends StatelessWidget {
  const MakeLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: Palette.ink,
    ),
  );
}

class MakeField extends StatelessWidget {
  const MakeField({
    super.key,
    required this.controller,
    required this.hint,
    required this.minLines,
    required this.maxLines,
    this.maxLength,
  });

  final TextEditingController controller;
  final String hint;
  final int minLines, maxLines;
  final int? maxLength;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    minLines: minLines,
    maxLines: maxLines,
    maxLength: maxLength,
    // 폰 브라우저가 입력칸을 누를 때 확대하지 않도록 글자를 16 보다 크게 둡니다.
    style: const TextStyle(fontSize: 16, height: 1.5, color: Palette.ink),
    cursorColor: Palette.butter,
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Palette.secondary),
      hintMaxLines: 3,
      counterText: '',
      filled: true,
      fillColor: Palette.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Palette.butter, width: 2),
      ),
      contentPadding: const EdgeInsets.all(16),
    ),
  );
}

/// 테마 사진을 작게 늘어놓은 띠입니다. 고른 것만 또렷하고 나머지는 가라앉습니다.
class ThemeStrip extends StatefulWidget {
  const ThemeStrip({
    super.key,
    required this.themes,
    required this.picked,
    required this.onPick,
  });

  final List<MakeTheme> themes;
  final String picked;
  final ValueChanged<MakeTheme> onPick;

  @override
  State<ThemeStrip> createState() => _ThemeStripState();
}

class _ThemeStripState extends State<ThemeStrip> {
  static const _side = 68.0, _gap = 8.0;

  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(ThemeStrip old) {
    super.didUpdateWidget(old);
    if (old.picked != widget.picked) _follow();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 고른 사진이 띠 가운데로 오게 합니다.
  void _follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final i = widget.themes.indexWhere((t) => t.id == widget.picked);
    if (!mounted || i < 0 || !_scroll.hasClients) return;
    final at = _scroll.position;
    final to = (i * (_side + _gap) + 20 + _side / 2 - at.viewportDimension / 2)
        .clamp(0.0, at.maxScrollExtent);
    reducedMotion(context)
        ? _scroll.jumpTo(to)
        : _scroll.animateTo(
            to,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _scroll,
    scrollDirection: Axis.horizontal,
    physics: const ClampingScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        for (final (i, t) in widget.themes.indexed)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : _gap),
            child: _thumb(t, widget.picked == t.id),
          ),
      ],
    ),
  );

  Widget _thumb(MakeTheme t, bool on) => Semantics(
    button: true,
    selected: on,
    label: t.name,
    child: Pressable(
      key: Key('make-theme-${t.id}'),
      scale: .94,
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onPick(t);
      },
      child: AnimatedOpacity(
        duration: Duration(milliseconds: reducedMotion(context) ? 0 : 200),
        opacity: on || widget.picked.isEmpty ? 1 : .5,
        child: Container(
          width: _side,
          height: _side,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: on ? Border.all(color: Palette.ink, width: 3) : null,
          ),
          child: ThemeArt(id: t.id, size: _side),
        ),
      ),
    ),
  );
}

/// 노래를 맡길지, 직접 쓸지, 연주만 할지 고릅니다.
class VocalsPicker extends StatelessWidget {
  const VocalsPicker({
    super.key,
    required this.value,
    required this.nameOf,
    required this.onPick,
  });

  final Vocals value;
  final String Function(Vocals) nameOf;
  final ValueChanged<Vocals> onPick;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Stack(
      children: [
        AnimatedAlign(
          alignment: Alignment(value.index - 1, 0),
          duration: Duration(milliseconds: reducedMotion(context) ? 0 : 220),
          curve: Curves.easeOutCubic,
          child: FractionallySizedBox(
            widthFactor: 1 / Vocals.values.length,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.ink,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A161A1A),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final v in Vocals.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: v == value,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: Key('make-vocals-${v.name}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onPick(v);
                      },
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              nameOf(v),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: v == value
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: v == value
                                    ? Palette.deep
                                    : Palette.secondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// 곡 수를 고르는 작은 판입니다.
class CountDot extends StatelessWidget {
  const CountDot({
    super.key,
    required this.count,
    required this.on,
    required this.onTap,
  });

  final int count;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Pressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: AnimatedContainer(
            duration: Duration(milliseconds: reducedMotion(context) ? 0 : 180),
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? Palette.ink : Palette.surface,
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: on ? Palette.deep : Palette.secondary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
