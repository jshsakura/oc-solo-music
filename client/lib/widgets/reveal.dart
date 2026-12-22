import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'motion.dart';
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

const revealTime = Duration(milliseconds: 520);
const revealBackTime = Duration(milliseconds: 380);

/// 빠르게 열리고 부드럽게 앉습니다.
const _round = Cubic(.22, .8, .2, 1);

/// 화면을 바꾸는 무대입니다. 바꾸는 순간 앞뒤 화면을 사진으로 찍어 멈춰 세우고, 전환은 그 사진
/// 두 장으로만 그립니다. 살아 있는 두 화면을 매 프레임 다시 그리면 폰에서 뚝뚝 끊깁니다.
class RevealStage extends StatefulWidget {
  const RevealStage({super.key, required this.child});
  final Widget child;

  @override
  State<RevealStage> createState() => RevealStageState();
}

class RevealStageState extends State<RevealStage>
    with SingleTickerProviderStateMixin {
  /// 사진의 또렷함입니다. 움직이는 동안만 보이므로 이보다 촘촘해도 티가 나지 않고 찍는 데만 오래 걸립니다.
  static const _sharpest = 2.0;

  /// 새 화면의 그림이 풀리기를 이만큼까지 기다렸다 찍습니다.
  static const _patience = Duration(milliseconds: 200);

  final _shot = GlobalKey();
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });

  ui.Image? _old, _new;
  RevealShape _shape = RevealShape.circle;
  Offset _from = Offset.zero;
  bool _closing = false;
  int _turn = 0;

  bool get playing => _old != null;

  /// [apply] 로 화면을 바꾸면서 전환을 보여 줍니다. [closing] 이면 앞 화면이 [from] 으로 오므라듭니다.
  void change(
    VoidCallback apply, {
    Offset? from,
    RevealShape? shape,
    bool closing = false,
  }) {
    // 도는 중에 또 바꾸면 지금 찍어 둔 새 화면이 이번의 앞 화면입니다.
    final before = reducedMotion(context) ? null : _new?.clone() ?? _take();
    final turn = ++_turn;
    _c.stop();
    _drop();
    if (before == null) {
      if (mounted) setState(() {});
      return apply();
    }
    final box = context.findRenderObject()! as RenderBox;
    final at = from ?? Touch.last;
    setState(() {
      _old = before;
      _shape = shape ?? revealBag.next();
      _from = at == null ? box.size.center(Offset.zero) : box.globalToLocal(at);
      _closing = closing;
    });
    Appear.still = true;
    apply();
    unawaited(_play(turn));
  }

  Future<void> _play(int turn) async {
    final frames = WidgetsBinding.instance;
    final waited = Stopwatch()..start();
    await frames.endOfFrame;
    Appear.still = false;
    while (mounted &&
        turn == _turn &&
        waited.elapsed < _patience &&
        PaintingBinding.instance.imageCache.pendingImageCount > 0) {
      frames.scheduleFrame();
      await frames.endOfFrame;
    }
    if (!mounted || turn != _turn) return;
    final after = _take();
    if (after == null) return _finish();
    setState(() => _new = after);
    _c.duration = _closing ? revealBackTime : revealTime;
    unawaited(_c.forward(from: 0));
  }

  ui.Image? _take() {
    final box = _shot.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.hasSize || box.size.isEmpty) {
      return null;
    }
    try {
      return box.toImageSync(
        pixelRatio: min(_sharpest, MediaQuery.devicePixelRatioOf(context)),
      );
    } catch (e) {
      // 사진을 못 찍는 기기에서는 전환 없이 바로 바꿉니다.
      debugPrint('reveal: $e');
      return null;
    }
  }

  void _drop() {
    _old?.dispose();
    _new?.dispose();
    _old = _new = null;
  }

  void _finish() {
    if (mounted) setState(_drop);
  }

  @override
  void dispose() {
    _c.dispose();
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // 새 화면을 찍고 나면 다 열릴 때까지 그리지 않습니다. 감싸는 모양은 늘 같아야 화면이 유지됩니다.
      Opacity(
        opacity: _new == null ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: TickerMode(
          enabled: _new == null,
          child: RepaintBoundary(key: _shot, child: widget.child),
        ),
      ),
      if (_old case final old?)
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _Frames(
                _c,
                old: old,
                fresh: _new,
                shape: _shape,
                from: _from,
                closing: _closing,
              ),
            ),
          ),
        ),
    ],
  );
}

class _Frames extends CustomPainter {
  _Frames(
    this.clock, {
    required this.old,
    required this.fresh,
    required this.shape,
    required this.from,
    required this.closing,
  }) : super(repaint: clock);

  final Animation<double> clock;
  final ui.Image old;
  final ui.Image? fresh;
  final RevealShape shape;
  final Offset from;
  final bool closing;

  static const _small = .95;

  void _photo(Canvas canvas, Size size, ui.Image image) => canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.low,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final now = fresh;
    if (now == null) return _photo(canvas, size, old);
    final eased = switch (shape) {
      RevealShape.circle ||
      RevealShape.liquid ||
      RevealShape.petals => _round.transform(clock.value),
      _ => Curves.easeInOutCubic.transform(clock.value),
    };
    final t = closing ? 1 - eased : eased;
    _photo(canvas, size, closing ? now : old);
    final path = revealPath(shape, size, from, t);
    final zoom = _small + (1 - _small) * t;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..save()
      ..clipPath(path)
      ..translate(from.dx, from.dy)
      ..scale(zoom)
      ..translate(-from.dx, -from.dy);
    _photo(canvas, size, closing ? old : now);
    canvas.restore();
    // 점은 서로 겹치면 테두리가 그물처럼 엉켜서, 만나기 전까지만 빛을 냅니다.
    final glow = shape == RevealShape.dots ? 1 - t * 2.4 : 1 - t;
    if (t > 0 && glow > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 + 7 * glow
          ..color = Palette.butter.withValues(alpha: .9 * glow),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Frames was) =>
      was.old != old ||
      was.fresh != fresh ||
      was.shape != shape ||
      was.from != from ||
      was.closing != closing;
}

/// 열린 자리로 다시 오므라드는 페이지 길입니다. 움직임은 [RevealStage] 가 맡습니다.
class RevealRoute<T> extends PageRouteBuilder<T> {
  RevealRoute({required Widget page, required this.stage})
    : super(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => page,
      );

  final RevealStageState? stage;
  final Offset? _from = Touch.last;
  final RevealShape _shape = revealBag.next();

  Future<T?> open(NavigatorState navigator) {
    final stage = this.stage;
    if (stage == null) return navigator.push(this);
    late final Future<T?> result;
    stage.change(
      () => result = navigator.push(this),
      from: _from,
      shape: _shape,
    );
    return result;
  }

  @override
  bool didPop(T? result) {
    final stage = this.stage;
    if (stage != null && stage.mounted) {
      stage.change(() {}, from: _from, shape: _shape, closing: true);
    }
    return super.didPop(result);
  }
}
