import 'package:flutter/material.dart';

import '../theme.dart';

/// 제목 아래의 만든 사람 이름입니다. 제목과 같은 줄에서 시작하도록 테두리 없이 글자만 씁니다.
class ArtistTag extends StatelessWidget {
  const ArtistTag(
    this.name, {
    super.key,
    this.large = false,
    this.color = Palette.secondary,
  });

  final String name;

  /// 재생 화면처럼 제목이 큰 곳에서 씁니다.
  final bool large;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: large ? 15 : 13, color: color, height: 1.3),
  );
}
