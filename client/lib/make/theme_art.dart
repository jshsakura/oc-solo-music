import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// 테마마다 다른 재킷 그림입니다. 1x1 좌표에 그리고 크기에 맞춰 늘리므로 작은 목록과 큰 재킷이 같은 그림을 씁니다.
class ThemeArt extends StatelessWidget {
  const ThemeArt({super.key, required this.id});

  final String id;

  /// 재킷 바탕색이자 판 가운데 라벨색입니다.
  static Color colorOf(String id) => switch (id) {
    'game-field' => const Color(0xFF9FD3C7),
    'game-battle' => const Color(0xFFE8604C),
    'game-town' => const Color(0xFFF6C9A0),
    'game-boss' => const Color(0xFF3B2A5C),
    'cafe' => const Color(0xFFD9B08C),
    'focus' => const Color(0xFFB9C8F0),
    'sleep' => const Color(0xFF27345E),
    'cat' => const Color(0xFFF4B6C2),
    'rainy' => const Color(0xFF7E9BB5),
    'drive' => const Color(0xFFF08A5D),
    'party' => const Color(0xFF7A4FD0),
    'ballad' => const Color(0xFFCDBDF2),
    'citypop' => const Color(0xFFFF8FA3),
    _ => Palette.butter,
  };

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _ArtPainter(id), size: Size.infinite),
  );
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.id);

  final String id;

  static const _cream = Color(0xFFFFF6E3);
  static const _butter = Palette.butter;
  static const _ink = Palette.ink;

  late Canvas _c;

  Paint _fill(Color color) => Paint()..color = color;
  Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _dot(double x, double y, double r, Color color) =>
      _c.drawCircle(Offset(x, y), r, _fill(color));
  void _box(double l, double t, double w, double h, Color color) =>
      _c.drawRect(Rect.fromLTWH(l, t, w, h), _fill(color));
  void _shape(List<Offset> points, Color color) =>
      _c.drawPath(Path()..addPolygon(points, true), _fill(color));

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width, size.height);
    _box(0, 0, 1, 1, ThemeArt.colorOf(id));
    switch (id) {
      case 'game-field':
        _field();
      case 'game-battle':
        _battle();
      case 'game-town':
        _town();
      case 'game-boss':
        _boss();
      case 'cafe':
        _cafe();
      case 'focus':
        _focus();
      case 'sleep':
        _sleep();
      case 'cat':
        _cat();
      case 'rainy':
        _rainy();
      case 'drive':
        _drive();
      case 'party':
        _party();
      case 'ballad':
        _ballad();
      case 'citypop':
        _cityPop();
      default:
        _waves();
    }
    canvas.restore();
  }

  void _field() {
    _dot(.7, .32, .14, _butter);
    _c.drawOval(
      const Rect.fromLTWH(-.35, .55, 1.1, .9),
      _fill(const Color(0xFF4F9D83)),
    );
    _c.drawOval(
      const Rect.fromLTWH(.3, .66, 1.1, .9),
      _fill(const Color(0xFF2F7461)),
    );
  }

  void _battle() {
    _shape(const [
      Offset(.58, .08),
      Offset(.22, .56),
      Offset(.46, .56),
      Offset(.38, .92),
      Offset(.78, .4),
      Offset(.53, .4),
    ], _butter);
    for (final (x, y) in const [(.14, .2), (.86, .74)]) {
      _c.drawLine(
        Offset(x - .06, y + .1),
        Offset(x + .06, y - .1),
        _line(_cream, .035),
      );
    }
  }

  void _town() {
    _dot(.2, .22, .08, _cream);
    void house(double x, double y, double w, Color wall, Color roof) {
      _box(x, y, w, 1 - y, wall);
      _shape([
        Offset(x - .04, y),
        Offset(x + w / 2, y - .19),
        Offset(x + w + .04, y),
      ], roof);
      _box(x + w / 2 - .045, y + .1, .09, .11, _butter);
    }

    house(.56, .48, .34, const Color(0xFF9FD3C7), const Color(0xFF2F7461));
    house(.12, .6, .36, _cream, const Color(0xFFCC5A45));
  }

  void _boss() {
    final spikes = Path();
    for (var i = 0; i < 24; i++) {
      final a = i * pi / 12, r = i.isEven ? .42 : .29;
      final p = Offset(.5 + cos(a) * r, .5 + sin(a) * r);
      i == 0 ? spikes.moveTo(p.dx, p.dy) : spikes.lineTo(p.dx, p.dy);
    }
    _c.drawPath(spikes..close(), _fill(const Color(0xFFE8604C)));
    _c.drawOval(const Rect.fromLTWH(.27, .37, .46, .26), _fill(_cream));
    _c.drawOval(const Rect.fromLTWH(.455, .38, .09, .24), _fill(_ink));
  }

  void _cafe() {
    _c.drawArc(
      const Rect.fromLTWH(.6, .5, .24, .22),
      -pi / 2,
      pi,
      false,
      _line(_cream, .055),
    );
    _c.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(.24, .46, .48, .34),
        bottomLeft: const Radius.circular(.16),
        bottomRight: const Radius.circular(.16),
      ),
      _fill(_cream),
    );
    _box(.24, .46, .48, .06, const Color(0xFF7A4B2E));
    for (final x in const [.37, .5, .63]) {
      _c.drawPath(
        Path()
          ..moveTo(x, .37)
          ..cubicTo(x - .07, .3, x + .07, .24, x, .16),
        _line(const Color(0xFF7A4B2E), .025),
      );
    }
  }

  void _focus() {
    for (final (r, color) in const [
      (.4, Color(0xFF93A8E3)),
      (.29, Color(0xFF6C84CF)),
      (.18, _cream),
      (.075, Color(0xFFE8604C)),
    ]) {
      _dot(.5, .5, r, color);
    }
  }

  void _sleep() {
    _dot(.48, .48, .25, _butter);
    _dot(.6, .4, .22, ThemeArt.colorOf('sleep'));
    for (final (x, y, r) in const [
      (.2, .2, .018),
      (.78, .24, .026),
      (.84, .6, .016),
      (.68, .5, .02),
      (.22, .8, .022),
      (.6, .84, .015),
    ]) {
      _dot(x, y, r, _cream);
    }
  }

  void _cat() {
    for (final side in const [-1.0, 1.0]) {
      _shape([
        Offset(.5 + side * .3, .22),
        Offset(.5 + side * .31, .56),
        Offset(.5 + side * .05, .38),
      ], _ink);
    }
    _c.drawOval(const Rect.fromLTWH(.18, .33, .64, .5), _fill(_ink));
    for (final x in const [.37, .63]) {
      _c.drawOval(
        Rect.fromCenter(center: Offset(x, .54), width: .12, height: .14),
        _fill(_butter),
      );
      _c.drawOval(
        Rect.fromCenter(center: Offset(x, .54), width: .035, height: .12),
        _fill(_ink),
      );
    }
    _shape(const [
      Offset(.46, .65),
      Offset(.54, .65),
      Offset(.5, .69),
    ], ThemeArt.colorOf('cat'));
  }

  void _rainy() {
    _dot(.36, .36, .13, _cream);
    _dot(.53, .29, .17, _cream);
    _dot(.68, .38, .11, _cream);
    _box(.36, .36, .32, .13, _cream);
    for (final (x, y) in const [
      (.3, .6),
      (.47, .66),
      (.64, .6),
      (.38, .8),
      (.56, .84),
      (.73, .78),
    ]) {
      _c.drawLine(
        Offset(x, y),
        Offset(x - .035, y + .09),
        _line(const Color(0xFF2E4A66), .03),
      );
    }
  }

  void _drive() {
    _dot(.5, .46, .22, _butter);
    _box(0, .5, 1, .5, const Color(0xFF6B3A5B));
    _shape(const [
      Offset(.46, .5),
      Offset(.54, .5),
      Offset(.9, 1),
      Offset(.1, 1),
    ], _ink);
    for (final (y, w, h) in const [
      (.56, .012, .05),
      (.67, .022, .08),
      (.82, .036, .13),
    ]) {
      _box(.5 - w / 2, y, w, h, _cream);
    }
  }

  void _party() {
    _c.drawLine(const Offset(.5, 0), const Offset(.5, .24), _line(_cream, .02));
    _dot(.5, .5, .27, _cream);
    final grid = _line(const Color(0xFFB79AF0), .016);
    for (final w in const [.16, .36]) {
      _c.drawOval(
        Rect.fromCenter(center: const Offset(.5, .5), width: w, height: .54),
        grid,
      );
    }
    for (final y in const [.37, .5, .63]) {
      final half = sqrt(.27 * .27 - (y - .5) * (y - .5));
      _c.drawLine(Offset(.5 - half, y), Offset(.5 + half, y), grid);
    }
    for (final (x, y, color) in const [
      (.14, .26, _butter),
      (.86, .2, Color(0xFFFF8FA3)),
      (.12, .72, Color(0xFF9FD3C7)),
      (.88, .7, _butter),
      (.3, .88, Color(0xFFFF8FA3)),
      (.7, .9, Color(0xFF9FD3C7)),
    ]) {
      _dot(x, y, .034, color);
    }
  }

  void _ballad() {
    Path heart(double x, double y, double r) => Path()
      ..moveTo(x, y + r)
      ..cubicTo(
        x - r * 1.7,
        y - r * .1,
        x - r * .8,
        y - r * 1.25,
        x,
        y - r * .4,
      )
      ..cubicTo(x + r * .8, y - r * 1.25, x + r * 1.7, y - r * .1, x, y + r);
    _c.drawPath(heart(.58, .46, .33), _fill(const Color(0xFF9C84DB)));
    _c.drawPath(heart(.4, .6, .24), _fill(_cream));
  }

  void _cityPop() {
    _dot(.5, .42, .27, _butter);
    for (var i = 0; i < 4; i++) {
      _box(.2, .44 + i * .06, .6, .012 + i * .006, ThemeArt.colorOf(id));
    }
    const night = Color(0xFF3A2D6B);
    for (final (x, y, w) in const [
      (0.0, .66, .17),
      (.17, .54, .14),
      (.31, .72, .16),
      (.47, .6, .13),
      (.6, .74, .15),
      (.75, .5, .13),
      (.88, .65, .12),
    ]) {
      _box(x, y, w + .003, 1 - y, night);
      for (var wy = y + .06; wy < .94; wy += .12) {
        _box(x + w / 2 - .014, wy, .028, .035, _butter);
      }
    }
  }

  /// 테마를 고르지 않았을 때의 재킷입니다.
  void _waves() {
    for (var i = 0; i < 9; i++) {
      final h = .1 + .3 * sin(i * pi / 8) * (i.isEven ? 1 : .55);
      final x = .14 + i * .09;
      _c.drawLine(Offset(x, .5 - h), Offset(x, .5 + h), _line(_ink, .038));
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.id != id;
}
