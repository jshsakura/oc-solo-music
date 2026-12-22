import 'package:flutter/material.dart';

import '../l10n.dart';
import '../player_controller.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/sleeve.dart';
import 'fine_strip.dart';

/// 이전 곡과 다음 곡 카드입니다. 누르거나 옆으로 밀면 판을 갈고, 바늘을 옮기는 동안에는 이 자리에
/// 확대 파형이 펼쳐집니다. 두 카드의 바깥 끝은 데크의 양 끝과 같은 줄에 섭니다.
class CrateRow extends StatefulWidget {
  const CrateRow({
    super.key,
    required this.ctl,
    required this.onPrev,
    required this.onNext,
    this.compact = false,
  });

  final PlayerController ctl;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  /// 위아래가 짧은 화면에서는 카드를 줄입니다.
  final bool compact;

  @override
  State<CrateRow> createState() => _CrateRowState();
}

class _CrateRowState extends State<CrateRow> {
  static const _swipeToSkip = 56.0;
  double _drag = 0;
  bool _dragging = false;

  void _endDrag() {
    final d = _drag;
    setState(() {
      _drag = 0;
      _dragging = false;
    });
    if (d <= -_swipeToSkip) widget.onNext();
    if (d >= _swipeToSkip) widget.onPrev();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctl;
    final art = widget.compact ? 40.0 : 52.0;
    final height = art + 20;
    return AnimatedSwitcher(
      duration: Duration(milliseconds: reducedMotion(context) ? 0 : 200),
      child: c.fine
          ? FineStrip(ctl: c, height: height)
          : c.queue.length < 2
          ? SizedBox(height: height, width: double.infinity)
          : _cards(c, art, height),
    );
  }

  Widget _cards(PlayerController c, double art, double height) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (d) => setState(() => _drag += d.delta.dx),
        onHorizontalDragEnd: (_) => _endDrag(),
        onHorizontalDragCancel: _endDrag,
        child: AnimatedSlide(
          duration: _dragging
              ? Duration.zero
              : const Duration(milliseconds: 380),
          curve: Curves.easeOutBack,
          offset: Offset(_drag.clamp(-90.0, 90.0) / 600, 0),
          child: SizedBox(
            height: height,
            child: Row(
              children: [
                _card(c, art, left: true),
                const SizedBox(width: 10),
                _card(c, art, left: false),
              ],
            ),
          ),
        ),
      );

  Widget _card(PlayerController c, double art, {required bool left}) {
    final s = S.of(context);
    final t = c.peek(left ? -1 : 1);
    final label = left ? s.prevTrack : s.nextTrack;
    final cover = Sleeve(track: t, api: c.api, size: art, radius: 8);
    final words = Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: left
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              height: 1.25,
              color: Palette.secondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        child: Pressable(
          scale: .97,
          onTap: left ? widget.onPrev : widget.onNext,
          child: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xB3FFFFFF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Palette.line),
            ),
            child: Row(
              children: left
                  ? [cover, const SizedBox(width: 10), words]
                  : [words, const SizedBox(width: 10), cover],
            ),
          ),
        ),
      ),
    );
  }
}
