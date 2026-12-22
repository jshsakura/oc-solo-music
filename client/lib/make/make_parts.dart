import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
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
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: Palette.secondary,
    ),
  );
}

/// 글을 적는 흰 종이입니다.
class MakeCard extends StatelessWidget {
  const MakeCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Palette.line),
    ),
    child: child,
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
    // 폰 브라우저가 입력칸을 누를 때 확대하지 않도록 글자를 16 으로 둡니다.
    style: const TextStyle(fontSize: 16, height: 1.5),
    cursorColor: Palette.ink,
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Palette.faint),
      hintMaxLines: 3,
      counterText: '',
      border: InputBorder.none,
      contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    ),
  );
}

/// 테마 재킷을 옆으로 늘어놓습니다. 고른 재킷에는 노란 테두리와 체크가 붙습니다.
class ThemeRail extends StatelessWidget {
  const ThemeRail({
    super.key,
    required this.themes,
    required this.picked,
    required this.onPick,
  });

  static const _side = 116.0;

  final List<MakeTheme> themes;
  final String picked;
  final ValueChanged<MakeTheme> onPick;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    physics: const ClampingScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        for (final (i, t) in themes.indexed)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
            child: Semantics(
              button: true,
              selected: picked == t.id,
              child: Pressable(
                key: Key('make-theme-${t.id}'),
                scale: .95,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onPick(t);
                },
                child: _sleeve(context, t, picked == t.id),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _sleeve(BuildContext context, MakeTheme t, bool on) => Container(
    width: _side,
    height: _side,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      border: on ? Border.all(color: Palette.butter, width: 4) : null,
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        ThemeArt(id: t.id, size: _side),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.center,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0xBF000000)],
            ),
          ),
        ),
        Positioned(
          left: 11,
          right: 8,
          bottom: 9,
          child: Text(
            t.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        if (on)
          const Positioned(
            top: 9,
            right: 9,
            child: CircleAvatar(
              radius: 11,
              backgroundColor: Palette.butter,
              child: Icon(Icons.check_rounded, size: 16, color: Palette.ink),
            ),
          ),
      ],
    ),
  );
}

/// 사진 위에 놓는 닫기 단추입니다.
class SheetClose extends StatelessWidget {
  const SheetClose({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('make-close'),
    tooltip: S.of(context).makeClose,
    style: IconButton.styleFrom(
      backgroundColor: const Color(0x5916161A),
      minimumSize: const Size.square(44),
    ),
    onPressed: () => Navigator.of(context).maybePop(),
    icon: const Icon(Icons.close_rounded, color: Colors.white),
  );
}

/// 창 아래에 늘 보이는 만들기 단추입니다. 실패하면 바로 위에 까닭을 적습니다.
class SheetFooter extends StatelessWidget {
  const SheetFooter({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.error,
  });

  final String label;
  final String? error;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Container(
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
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              error!,
              style: const TextStyle(fontSize: 13, color: Palette.bad),
            ),
          ),
        FilledButton(
          key: const Key('make-send'),
          style: FilledButton.styleFrom(
            backgroundColor: Palette.butter,
            foregroundColor: Palette.ink,
            disabledBackgroundColor: Palette.sunk,
            disabledForegroundColor: Palette.secondary,
            minimumSize: const Size.fromHeight(56),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: onPressed,
          child: busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Palette.ink,
                  ),
                )
              : Text(label),
        ),
      ],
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
      color: Palette.sunk,
      borderRadius: BorderRadius.circular(26),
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
                color: Palette.surface,
                borderRadius: BorderRadius.circular(22),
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
                                    ? Palette.ink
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
              color: on ? Palette.ink : Palette.sunk,
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: on ? Palette.butter : Palette.secondary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
