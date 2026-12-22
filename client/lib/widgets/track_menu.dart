import 'package:flutter/material.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';

/// 마우스로 곡을 오른쪽 클릭하면 고를 수 있는 동작입니다. 손가락으로는 곡 화면을 엽니다.
enum TrackAction { play, info, like, extend, remix, share, download, remove }

/// 화면이 곡의 메뉴를 열어 달라고 위로 알리는 콜백입니다. [at] 이 있으면 마우스 클릭 위치입니다.
typedef TrackMenuCallback = void Function(Track track, Offset? at);

/// 마우스가 누른 자리에 메뉴를 열고 고른 동작만 돌려줍니다. 실행은 부른 쪽이 합니다.
Future<TrackAction?> showTrackMenu(
  BuildContext context, {
  required Track track,
  required Offset at,
}) {
  final s = S.of(context);
  final items = [
    (TrackAction.play, Icons.play_arrow_rounded, s.menuPlay),
    (TrackAction.info, Icons.info_outline_rounded, s.menuInfo),
    (
      TrackAction.like,
      track.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      track.liked ? s.menuUnlike : s.like,
    ),
    if (track.isMade) ...[
      (
        TrackAction.extend,
        Icons.keyboard_double_arrow_right_rounded,
        s.menuExtend,
      ),
      (TrackAction.remix, Icons.auto_fix_high_rounded, s.menuRemix),
    ],
    (TrackAction.share, Icons.ios_share_rounded, s.menuShare),
    (TrackAction.download, Icons.download_rounded, s.download),
    (TrackAction.remove, Icons.remove_circle_outline_rounded, s.menuRemove),
  ];
  Color colorOf(TrackAction a) =>
      a == TrackAction.remove ? Palette.bad : Palette.ink;

  final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<TrackAction>(
    context: context,
    color: Palette.surface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: Palette.line),
    ),
    position: RelativeRect.fromRect(
      Rect.fromPoints(at, at),
      Offset.zero & box.size,
    ),
    items: [
      for (final (a, icon, label) in items)
        PopupMenuItem(
          value: a,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: colorOf(a)),
              const SizedBox(width: 12),
              Flexible(
                child: Text(label, style: TextStyle(color: colorOf(a))),
              ),
            ],
          ),
        ),
    ],
  );
}
