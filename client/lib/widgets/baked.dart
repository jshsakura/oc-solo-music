import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 변하지 않는 그림을 처음 한 번만 그려 사진으로 두고 씁니다. 웹은 화면이 조금만 바뀌어도 전체를
/// 다시 그리므로, 흐림 효과나 가는 원 수십 개를 그대로 두면 옆에서 뭔가 돌 때마다 같이 느려집니다.
///
/// [painter] 는 늘 같은 그림을 그리는 것이어야 합니다. 같은 종류와 크기면 사진 한 장을 같이 씁니다.
class Baked extends StatelessWidget {
  const Baked({
    super.key,
    required this.painter,
    required this.size,
    this.pad = 0,
    this.opacity = 1,
  });

  final CustomPainter painter;
  final Size size;

  /// 그림자처럼 자리 바깥으로 번지는 폭입니다.
  final double pad;
  final double opacity;

  static const _sharpest = 3.0;

  /// 턴테이블은 설계 크기보다 이만큼까지 커집니다.
  static const _grown = 1.2;

  static final _photos = <(Type, Size, double), ui.Image>{};

  ui.Image _photo(double scale) =>
      _photos.putIfAbsent((painter.runtimeType, size, scale), () {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..scale(scale)
          ..translate(pad, pad);
        painter.paint(canvas, size);
        final picture = recorder.endRecording();
        final image = picture.toImageSync(
          ((size.width + pad * 2) * scale).ceil(),
          ((size.height + pad * 2) * scale).ceil(),
        );
        picture.dispose();
        return image;
      });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: size,
    painter: _Photo(
      _photo(min(_sharpest, MediaQuery.devicePixelRatioOf(context) * _grown)),
      pad,
      opacity,
    ),
  );
}

class _Photo extends CustomPainter {
  const _Photo(this.image, this.pad, this.opacity);
  final ui.Image image;
  final double pad, opacity;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    (Offset.zero & size).inflate(pad),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, opacity),
  );

  @override
  bool shouldRepaint(_Photo old) =>
      old.image != image || old.pad != pad || old.opacity != opacity;
}
