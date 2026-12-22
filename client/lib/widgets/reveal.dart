import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'reveal_math.dart';

/// 손이 마지막으로 닿은 자리(화면 좌표)입니다. 화면 전환이 여기서 퍼집니다.
abstract final class Touch {
  static Offset? last;
  static bool _watching = false;

  static void watch() {
    if (_watching) return;
    _watching = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e is PointerDownEvent) last = e.position;
    });
  }
}

/// 앱 전체가 같이 쓰는 모양 주머니입니다. 탭과 페이지를 오가도 같은 모양이 이어지지 않습니다.
final revealBag = RevealBag();

const revealTime = Duration(milliseconds: 620);
const revealBackTime = Duration(milliseconds: 420);

/// 쉽캣 화면 전환과 같은 결입니다. 빠르게 열리고 부드럽게 앉습니다.
const _round = Cubic(.22, .8, .2, 1);

/// 새 화면을 [shape] 모양으로 엽니다. 열리는 동안 화면이 살짝 작게 시작해 제 크기로 앉고,
/// 가장자리에 버터색 빛이 따라갑니다. 다 열리면 아무것도 덧그리지 않습니다.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.animation,
    required this.shape,
    required this.from,
    required this.child,
  });

  final Animation<double> animation;
  final RevealShape shape;

  /// 퍼지기 시작하는 자리(화면 좌표)입니다. 모르면 화면 가운데입니다.
  final Offset? from;
  final Widget child;

  static const _small = .95;

  Offset? _local(BuildContext context) {
    final box = context.findRenderObject();
    if (from == null || box is! RenderBox || !box.attached || !box.hasSize) {
      return from;
    }
    return box.globalToLocal(from!);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    // 다 열린 뒤에도 감싸는 모양을 그대로 둡니다. 모양이 바뀌면 화면이 통째로 새로 만들어집니다.
    builder: (_, child) {
      final done = animation.value >= 1;
      final t = switch (shape) {
        RevealShape.circle ||
        RevealShape.liquid ||
        RevealShape.petals => _round.transform(animation.value),
        _ => Curves.easeInOutCubic.transform(animation.value),
      };
      final at = done ? null : _local(context);
      return CustomPaint(
        foregroundPainter: done ? null : _Edge(shape, at, t),
        child: ClipPath(
          clipBehavior: done ? Clip.none : Clip.antiAlias,
          clipper: done ? null : _Cut(shape, at, t),
          child: Transform.scale(
            scale: done ? 1 : _small + (1 - _small) * t,
            origin: Offset.zero,
            child: child,
          ),
        ),
      );
    },
    child: RepaintBoundary(child: child),
  );
}

class _Cut extends CustomClipper<Path> {
  const _Cut(this.shape, this.from, this.t);

  final RevealShape shape;
  final Offset? from;
  final double t;

  @override
  Path getClip(Size size) =>
      revealPath(shape, size, from ?? size.center(Offset.zero), t);

  @override
  bool shouldReclip(_Cut old) =>
      old.t != t || old.shape != shape || old.from != from;
}

class _Edge extends CustomPainter {
  const _Edge(this.shape, this.from, this.t);

  final RevealShape shape;
  final Offset? from;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // 점은 서로 겹치면 테두리가 그물처럼 엉켜서, 만나기 전까지만 빛을 냅니다.
    final glow = shape == RevealShape.dots ? 1 - t * 2.4 : 1 - t;
    if (t <= 0 || glow <= 0) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawPath(
        revealPath(shape, size, from ?? size.center(Offset.zero), t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 + 7 * glow
          ..color = Palette.butter.withValues(alpha: .9 * glow),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Edge old) =>
      old.t != t || old.shape != shape || old.from != from;
}
