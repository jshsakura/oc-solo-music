import 'package:flutter/material.dart';

import '../theme.dart';

/// 테마마다 다른 재킷 사진입니다. 새로 만든 곡의 표지(app/cover_art.py)와 같은 필름 사진 결로 그렸습니다.
class ThemeArt extends StatelessWidget {
  const ThemeArt({super.key, required this.id, this.size});

  final String id;

  /// 화면에 보이는 한 변입니다. 주면 그 크기로만 풀어 메모리를 아낍니다.
  final double? size;

  static const _colors = {
    'game-field': Color(0xFF6FA04A),
    'game-battle': Color(0xFFB4471F),
    'game-town': Color(0xFFE0A04A),
    'game-boss': Color(0xFF8A5BB0),
    'cafe': Color(0xFFC79A63),
    'focus': Color(0xFF1F6B5C),
    'sleep': Color(0xFF3D5AA8),
    'cat': Color(0xFFF2A5B4),
    'rainy': Color(0xFFC23B35),
    'drive': Color(0xFFF0944A),
    'party': Color(0xFFC23D8C),
    'ballad': Color(0xFF7A2A35),
    'citypop': Color(0xFFE58BB5),
  };

  /// 판 가운데 라벨색입니다. 재킷 사진에서 가장 눈에 띄는 색입니다.
  static Color colorOf(String id) => _colors[id] ?? Palette.butter;

  @override
  Widget build(BuildContext context) {
    final name = _colors.containsKey(id) ? id : 'none';
    final px = size == null
        ? null
        : (size! * MediaQuery.devicePixelRatioOf(context)).round();
    return Image.asset(
      'assets/themes/$name.webp',
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: px,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => ColoredBox(color: colorOf(id)),
    );
  }
}
