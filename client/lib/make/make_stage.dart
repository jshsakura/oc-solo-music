import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/motion.dart';
import 'theme_art.dart';

/// 만들기 창 위쪽의 무대입니다. 고른 테마의 재킷에서 판이 반쯤 나와 천천히 돕니다.
class MakeStage extends StatefulWidget {
  const MakeStage({
    super.key,
    required this.theme,
    required this.title,
    required this.note,
  });

  final String theme, title, note;

  @override
  State<MakeStage> createState() => _MakeStageState();
}

class _MakeStageState extends State<MakeStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reducedMotion(context) ? _spin.stop() : _spin.repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const side = 124.0;
    final still = reducedMotion(context);
    return Row(
      children: [
        SizedBox(
          width: side * 1.42,
          height: side,
          child: Stack(
            children: [
              Positioned(
                right: 0,
                top: 5,
                child: RotationTransition(
                  turns: _spin,
                  child: CustomPaint(
                    size: const Size.square(side - 10),
                    painter: _DiscPainter(ThemeArt.colorOf(widget.theme)),
                  ),
                ),
              ),
              Container(
                width: side,
                height: side,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33161A1A),
                      blurRadius: 18,
                      offset: Offset(2, 8),
                    ),
                  ],
                ),
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: still ? 0 : 320),
                  child: ThemeArt(
                    key: ValueKey(widget.theme),
                    id: widget.theme,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Palette.secondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DiscPainter extends CustomPainter {
  _DiscPainter(this.label);

  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = Palette.ink);
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0x24FFFFFF);
    for (var k = .46; k < .96; k += .08) {
      canvas.drawCircle(c, r * k, groove);
    }
    // 도는 것이 보이도록 판에 빛줄기 두 개를 얹습니다.
    final shine = Paint()..color = const Color(0x1FFFFFFF);
    for (final a in const [-.5, pi - .5]) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        a,
        .42,
        true,
        shine,
      );
    }
    canvas.drawCircle(c, r * .36, Paint()..color = label);
    canvas.drawCircle(
      c + Offset(r * .22, 0),
      r * .035,
      Paint()..color = const Color(0x99FFFFFF),
    );
    canvas.drawCircle(c, r * .06, Paint()..color = Palette.ground);
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.label != label;
}
