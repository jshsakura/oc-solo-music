import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../player_controller.dart';
import '../theme.dart';
import 'fine_strip.dart';
import 'turntable_motion.dart';

/// 곡 전체의 파형으로 그린 진행 막대입니다. 누르거나 끌면 그 자리로 가고, 바로 아래에 확대 파형이 펼쳐집니다.
class SeekBar extends StatelessWidget {
  const SeekBar({super.key, required this.ctl, this.height = 40});

  final PlayerController ctl;
  final double height;

  double _secs(Offset local, double width) =>
      (local.dx / width).clamp(0.0, 1.0) * ctl.durationSecs;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      const small = TextStyle(
        fontSize: 12,
        color: Palette.secondary,
        fontFeatures: [FontFeature.tabularFigures()],
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => ctl
          ..openFine()
          ..seekSecs(_secs(d.localPosition, w)),
        onHorizontalDragUpdate: (d) => ctl
          ..openFine()
          ..scrubTo(_secs(d.localPosition, w)),
        onHorizontalDragEnd: (_) {
          final target = ctl.scrubbing;
          ctl.scrubTo(null);
          if (target != null) ctl.seekSecs(target);
        },
        child: Column(
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: Size.fromHeight(height),
                painter: _WavePainter(
                  peaks: ctl.peaks,
                  progress: ctl.progress,
                  grabbed: ctl.scrubbing != null,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  ctl.fine
                      ? formatTimeFine(ctl.shownSecs)
                      : formatTime(ctl.shownSecs),
                  style: small,
                ),
                const Spacer(),
                Text(formatTime(ctl.durationSecs), style: small),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.peaks,
    required this.progress,
    required this.grabbed,
  });

  final Uint8List? peaks;
  final double progress;
  final bool grabbed;

  static const _pitch = 4.0, _bar = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * progress.clamp(0.0, 1.0);
    final n = (size.width / _pitch).floor();
    // 첫 막대와 끝 막대가 데크의 양 끝에 딱 맞도록 간격을 나눕니다.
    final gap = n > 1 ? (size.width - _bar) / (n - 1) : 0.0;
    final per = (peaks?.length ?? n) / n;
    final y = size.height / 2;
    final paint = Paint();
    for (var i = 0; i < n; i++) {
      final left = gap * i;
      final loud = peakAt(peaks, (i * per).floor(), max(1, per.ceil()));
      final h = max(3.0, loud * loud * size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, y - h / 2, _bar, h),
          const Radius.circular(_bar),
        ),
        paint..color = left + _bar / 2 <= x ? Palette.ink : Palette.line2,
      );
    }
    final head = x.clamp(1.5, size.width - 1.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(head, y),
          width: grabbed ? 5 : 3,
          height: size.height,
        ),
        const Radius.circular(3),
      ),
      paint..color = Palette.butter,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.progress != progress || old.peaks != peaks || old.grabbed != grabbed;
}
