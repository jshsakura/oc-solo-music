import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../player_controller.dart';
import '../theme.dart';
import 'turntable_motion.dart';

/// 바늘 둘레 몇 초를 크게 펼친 파형입니다. 파형을 밀면 판을 손으로 돌리듯 소리를 들으며 자리를 맞춥니다.
class FineStrip extends StatefulWidget {
  const FineStrip({super.key, required this.ctl, required this.height});

  final PlayerController ctl;
  final double height;

  /// 가운데 바늘에서 한쪽 끝까지의 시간(초)입니다.
  static const reach = 5.0;

  @override
  State<FineStrip> createState() => _FineStripState();
}

class _FineStripState extends State<FineStrip> {
  Duration? _at;

  void _drag(DragUpdateDetails d, double width) {
    final secs = -d.delta.dx / (width / (FineStrip.reach * 2));
    final now = d.sourceTimeStamp ?? Duration.zero;
    final dt = max((now - (_at ?? now)).inMicroseconds / 1e6, 1 / 120);
    _at = now;
    widget.ctl.turn(secs, secs / dt);
  }

  void _end() {
    _at = null;
    widget.ctl.letGo();
  }

  void _nudge(double secs) {
    HapticFeedback.selectionClick();
    widget.ctl
      ..openFine()
      ..seekSecs(
        (widget.ctl.shownSecs + secs).clamp(0.0, widget.ctl.durationSecs),
      );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctl;
    final s = S.of(context);
    return Container(
      key: const Key('fine-strip'),
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Palette.ink,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _step('fine-back', Icons.chevron_left_rounded, s.fineBack, -1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: Semantics(
                  label: s.fineLabel,
                  value: formatTimeFine(c.shownSecs),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (d) {
                      _at = d.sourceTimeStamp;
                      c.grab();
                    },
                    onHorizontalDragUpdate: (d) => _drag(d, box.maxWidth),
                    onHorizontalDragEnd: (_) => _end(),
                    onHorizontalDragCancel: _end,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _ZoomPainter(
                          peaks: c.peaks,
                          secs: c.shownSecs,
                          total: c.durationSecs,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _step('fine-forward', Icons.chevron_right_rounded, s.fineForward, 1),
        ],
      ),
    );
  }

  Widget _step(String key, IconData icon, String label, double secs) =>
      IconButton(
        key: Key(key),
        tooltip: label,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
        onPressed: () => _nudge(secs),
        icon: Icon(icon, color: Palette.ground),
      );
}

class _ZoomPainter extends CustomPainter {
  _ZoomPainter({required this.peaks, required this.secs, required this.total});

  final Uint8List? peaks;
  final double secs, total;

  static const _group = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final perSec = size.width / (FineStrip.reach * 2);
    final mid = size.width / 2;
    const top = 24.0;
    final half = (size.height - top - 8) / 2;
    final y = top + half;
    final bar = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = max(1.6, perSec / peaksPerSec * _group * .55);
    // 막대는 곡의 자리에 붙어 있어서, 밀면 모양이 바뀌지 않고 그대로 흘러갑니다.
    final from = ((secs - FineStrip.reach) * peaksPerSec / _group).floor();
    final to = ((secs + FineStrip.reach) * peaksPerSec / _group).ceil();
    for (var i = max(0, from); i <= to; i++) {
      final at = i * _group / peaksPerSec;
      if (at > total) break;
      final x = mid + (at - secs) * perSec;
      final h = max(1.0, peakAt(peaks, i * _group, _group) * half);
      canvas.drawLine(
        Offset(x, y - h),
        Offset(x, y + h),
        bar..color = at < secs ? Palette.butter : const Color(0xFF85848C),
      );
    }
    canvas.drawLine(
      Offset(mid, top - 3),
      Offset(mid, size.height - 5),
      Paint()
        ..color = Palette.surface
        ..strokeWidth = 2,
    );
    final time = TextPainter(
      text: TextSpan(
        text: formatTimeFine(secs),
        style: const TextStyle(
          color: Palette.surface,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    time.paint(canvas, Offset(mid - time.width / 2, 3));
  }

  @override
  bool shouldRepaint(_ZoomPainter old) =>
      old.secs != secs || old.peaks != peaks || old.total != total;
}

/// [from] 칸부터 [count] 칸 가운데 가장 큰 소리(0~1)입니다. 파형을 아직 못 받았으면 낮은 막대로 둡니다.
double peakAt(Uint8List? peaks, int from, int count) {
  if (peaks == null) return .12;
  var top = 0;
  for (var i = max(0, from); i < min(peaks.length, from + count); i++) {
    top = max(top, peaks[i]);
  }
  return top / 255;
}
