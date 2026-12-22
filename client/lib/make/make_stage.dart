import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../widgets/motion.dart';

/// 만들기 창 위쪽의 무대입니다. 고른 재킷 사진이 뒤로 크게 번지고, 앞에는 재킷에서 반쯤 나온 판이 천천히 돕니다.
class MakeStage extends StatefulWidget {
  const MakeStage({
    super.key,
    required this.id,
    required this.art,
    required this.color,
    required this.title,
    required this.note,
  });

  /// 바뀌면 새 재킷으로 부드럽게 넘어갑니다.
  final String id;
  final Widget art;

  /// 판 가운데 라벨색입니다.
  final Color color;
  final String title, note;

  @override
  State<MakeStage> createState() => _MakeStageState();
}

class _MakeStageState extends State<MakeStage>
    with SingleTickerProviderStateMixin {
  static const _side = 156.0;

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

  Widget _swap(Widget child) => AnimatedSwitcher(
    duration: Duration(milliseconds: reducedMotion(context) ? 0 : 420),
    layoutBuilder: (now, before) =>
        Stack(fit: StackFit.expand, children: [...before, ?now]),
    child: KeyedSubtree(key: ValueKey(widget.id), child: child),
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: _swap(
              ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: 28,
                  sigmaY: 28,
                  tileMode: TileMode.mirror,
                ),
                child: widget.art,
              ),
            ),
          ),
        ),
        // 흰 글자가 어떤 사진 위에서도 읽히도록 어둡게 덮습니다.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x7316161A), Color(0xB816161A)],
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity, // 좁은 글이 와도 무대 한가운데에 섭니다
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
          child: Column(
            children: [
              SizedBox(
                width: _side * 1.44,
                height: _side,
                child: Stack(
                  children: [
                    Positioned(right: 0, top: 5, child: _disc()),
                    _sleeve(),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.note,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: Color(0xD9FFFFFF)),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _disc() => RotationTransition(
    turns: _spin,
    child: CustomPaint(
      size: const Size.square(_side - 10),
      painter: _DiscPainter(widget.color),
    ),
  );

  Widget _sleeve() => Container(
    width: _side,
    height: _side,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      boxShadow: const [
        BoxShadow(
          color: Color(0x80000000),
          blurRadius: 28,
          offset: Offset(4, 12),
        ),
      ],
    ),
    child: _swap(widget.art),
  );
}

class _DiscPainter extends CustomPainter {
  _DiscPainter(this.label);

  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF111114));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..color = const Color(0x1FFFFFFF);
    for (var k = .44; k < .97; k += .045) {
      canvas.drawCircle(c, r * k, groove);
    }
    // 도는 것이 보이도록 판에 빛줄기 두 개를 얹습니다.
    final shine = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0x00FFFFFF),
          Color(0x40FFFFFF),
          Color(0x00FFFFFF),
          Color(0x00FFFFFF),
          Color(0x40FFFFFF),
          Color(0x00FFFFFF),
        ],
        stops: [.05, .13, .21, .55, .63, .71],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, shine);
    canvas.drawCircle(c, r * .36, Paint()..color = label);
    canvas.drawCircle(
      c,
      r * .3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x40FFFFFF),
    );
    canvas.drawCircle(
      c + Offset.fromDirection(pi / 5, r * .22),
      r * .03,
      Paint()..color = const Color(0xB3FFFFFF),
    );
    canvas.drawCircle(c, r * .05, Paint()..color = const Color(0xFF111114));
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.label != label;
}
