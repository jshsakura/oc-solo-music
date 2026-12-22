import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import 'skeleton.dart';

/// 판 표지입니다. 서버에 표지가 있으면 그 그림을, 없으면 색 바탕에 첫 글자를 씁니다.
class Sleeve extends StatelessWidget {
  const Sleeve({
    super.key,
    required this.track,
    required this.api,
    this.size = 60,
    this.radius = 8,
    this.shadow = true,
  });

  final Track track;
  final Api api;
  final double size;
  final double radius;

  /// 기울여 세운 판에는 끕니다. 원근으로 기운 흐림은 매 프레임 새로 계산해야 해서 아주 느립니다.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          if (shadow)
            const BoxShadow(
              color: Color(0x66000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SleeveArt(track: track, api: api),
    );
  }
}

/// 테두리와 그림자 없이 표지 그림만입니다. 주어진 자리를 꽉 채웁니다.
class SleeveArt extends StatelessWidget {
  const SleeveArt({super.key, required this.track, required this.api});

  final Track track;
  final Api api;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: Palette.sleeveOf(track.id),
      child: LayoutBuilder(
        builder: (_, box) => Center(
          child: Text(
            track.letter,
            style: letterStyle(box.biggest.shortestSide * 0.42),
          ),
        ),
      ),
    );
    return track.hasCover
        ? CoverImage(
            url: api.coverUri(track).toString(),
            headers: api.headers,
            fallback: fallback,
          )
        : fallback;
  }
}
