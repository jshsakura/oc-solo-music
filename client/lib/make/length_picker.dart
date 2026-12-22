import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../theme.dart';
import '../widgets/night_page.dart';
import 'make_parts.dart';

/// 곡 길이를 30초 단위로 고릅니다. 맨 왼쪽은 곡에 맞춰 알아서 정하는 자리입니다.
class LengthPicker extends StatelessWidget {
  const LengthPicker({
    super.key,
    required this.seconds,
    required this.onPick,
    this.label,
    this.min = 0,
  });

  static const step = 30;
  static const max = 600;

  /// 0 이면 알아서 정합니다.
  final int seconds;
  final ValueChanged<int> onPick;
  final String? label;

  /// 고를 수 있는 가장 짧은 길이입니다. 0 이면 알아서 정하기도 고를 수 있습니다.
  final int min;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final shown = seconds == 0 ? s.lengthAuto : s.lengthOf(seconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: MakeLabel(label ?? s.makeLength)),
            Text(
              shown,
              key: const Key('make-length-value'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Night.text,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            activeTrackColor: Palette.butter,
            inactiveTrackColor: Night.line,
            thumbColor: Palette.butter,
            overlayColor: Palette.butter.withValues(alpha: .25),
            valueIndicatorColor: Night.text,
            valueIndicatorTextStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Palette.ink,
            ),
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          ),
          child: Slider(
            key: const Key('make-length'),
            value: seconds.clamp(min, max).toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: (max - min) ~/ step,
            label: shown,
            semanticFormatterCallback: (v) =>
                v == 0 ? s.lengthAuto : s.lengthOf(v.round()),
            onChanged: (v) {
              if (v.round() == seconds) return;
              HapticFeedback.selectionClick();
              onPick(v.round());
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _end(min == 0 ? s.lengthAuto : s.lengthOf(min)),
              _end(s.lengthOf(max)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _end(String text) =>
      Text(text, style: const TextStyle(fontSize: 12.5, color: Night.dim));
}
