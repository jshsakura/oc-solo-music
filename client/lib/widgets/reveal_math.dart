import 'dart:math';
import 'dart:ui';

/// 화면이 바뀔 때 새 화면이 열리는 모양입니다. 모두 손이 닿은 자리에서 시작합니다.
enum RevealShape {
  /// 원이 화면 끝까지 퍼집니다.
  circle,

  /// 판의 홈처럼 고리가 안쪽부터 차례로 채워집니다.
  groove,

  /// 가장자리가 출렁이는 물방울입니다.
  liquid,

  /// 판이 한 바퀴 돌며 열립니다.
  sweep,

  /// 이퀄라이저 막대가 아래에서 솟습니다.
  bars,

  /// 점들이 커지며 번집니다.
  dots,

  /// 꽃잎이 돌며 피어납니다.
  petals,
}

/// 처음은 원으로 열고, 그다음부터는 모양을 섞어 하나씩 꺼냅니다. 같은 모양이 잇따라 나오지 않습니다.
class RevealBag {
  RevealBag([Random? random]) : _random = random ?? Random();

  final Random _random;
  final List<RevealShape> _bag = [RevealShape.circle];
  RevealShape? _last;

  RevealShape next() {
    if (_bag.isEmpty) {
      _bag.addAll(RevealShape.values);
      _bag.shuffle(_random);
      if (_bag.last == _last) _bag.insert(0, _bag.removeLast());
    }
    return _last = _bag.removeLast();
  }
}

/// 차례로 움직이는 조각에서, 순서가 [order](0~1)인 조각의 진행도입니다. 마지막 조각도 t 가 1 이면 끝납니다.
double _turnOf(double t, double order, double spread) =>
    (t * (1 + spread) - order * spread).clamp(0.0, 1.0);

/// [t] 만큼 열렸을 때 새 화면이 보이는 자리입니다. 0 이면 비어 있고 1 이면 화면 전체입니다.
Path revealPath(RevealShape shape, Size size, Offset from, double t) {
  if (t >= .999) return Path()..addRect(Offset.zero & size);
  final path = Path();
  if (t <= 0 || size.isEmpty) return path;
  final far = [
    Offset.zero,
    Offset(size.width, 0),
    Offset(0, size.height),
    Offset(size.width, size.height),
  ].map((c) => (c - from).distance).reduce(max);
  switch (shape) {
    case RevealShape.circle:
      path.addOval(Rect.fromCircle(center: from, radius: far * t));
    case RevealShape.groove:
      const rings = 6;
      path.fillType = PathFillType.evenOdd;
      for (var i = 0; i < rings; i++) {
        final open = _turnOf(t, i / (rings - 1), 1.4);
        if (open == 0) break;
        final inner = far * i / rings;
        if (i > 0) path.addOval(Rect.fromCircle(center: from, radius: inner));
        path.addOval(
          Rect.fromCircle(center: from, radius: inner + far / rings * open),
        );
      }
    case RevealShape.liquid:
      _petal(path, from, (a) {
        final wave = .14 * sin(5 * a + 6 * t) + .07 * sin(9 * a - 5 * t);
        return far * 1.3 * t * (1 + wave * (1 - t * .3));
      });
    case RevealShape.petals:
      _petal(
        path,
        from,
        (a) => far * 1.6 * t * (1 + .22 * cos(6 * a + 2.4 * t)) / 1.22,
      );
    case RevealShape.sweep:
      final center = size.center(Offset.zero);
      path
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: size.longestSide),
          -pi / 2,
          2 * pi * t,
          false,
        )
        ..close();
    case RevealShape.bars:
      final count = (size.width / 44).round().clamp(7, 18);
      final width = size.width / count;
      for (var i = 0; i < count; i++) {
        final away = ((i + .5) * width - from.dx).abs() / max(far, 1);
        final height =
            (size.height + width) *
            _turnOf(t, min(1, away + .18 * (i % 3)), .8);
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              i * width - .5,
              size.height - height,
              width + 1,
              height + width,
            ),
            Radius.circular(width / 2),
          ),
        );
      }
    case RevealShape.dots:
      final cell = max(64.0, size.longestSide / 11);
      for (var y = cell / 2; y < size.height + cell / 2; y += cell) {
        for (var x = cell / 2; x < size.width + cell / 2; x += cell) {
          final at = Offset(x, y);
          final open = _turnOf(t, min(1, (at - from).distance / far), 1.2);
          if (open > 0) {
            path.addOval(
              Rect.fromCircle(center: at, radius: cell * .72 * open),
            );
          }
        }
      }
  }
  return path;
}

void _petal(Path path, Offset from, double Function(double angle) reach) {
  const points = 90;
  for (var i = 0; i < points; i++) {
    final a = 2 * pi * i / points;
    final p = from + Offset(cos(a), sin(a)) * reach(a);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  path.close();
}
