import 'package:flutter/material.dart';

import 'motion.dart';
import 'reveal.dart';
import 'reveal_math.dart';

/// 탭을 바꾸면 새 화면이 손이 닿은 자리에서 퍼지며 앞 화면을 덮습니다.
/// 다 열리면 [onSettled] 를 불러 앞 화면을 치우게 합니다.
class TabSwap extends StatefulWidget {
  const TabSwap({
    super.key,
    required this.active,
    required this.child,
    this.onSettled,
  });

  final bool active;
  final Widget child;
  final VoidCallback? onSettled;

  @override
  State<TabSwap> createState() => _TabSwapState();
}

class _TabSwapState extends State<TabSwap> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: revealTime,
    value: 1,
  )..addStatusListener(_status);

  RevealShape _shape = RevealShape.circle;
  Offset? _from;

  void _status(AnimationStatus s) {
    if (s == AnimationStatus.completed) widget.onSettled?.call();
  }

  @override
  void didUpdateWidget(TabSwap old) {
    super.didUpdateWidget(old);
    if (!widget.active && old.active) {
      // 다 열리기 전에 또 다른 탭으로 가면, 아래에 깔릴 이 화면은 온전히 보여야 합니다.
      _c.value = 1;
    }
    if (widget.active && !old.active) {
      if (reducedMotion(context)) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => widget.onSettled?.call(),
        );
      } else {
        _shape = revealBag.next();
        _from = Touch.last;
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Reveal(animation: _c, shape: _shape, from: _from, child: widget.child);
}
