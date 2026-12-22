import 'package:flutter/material.dart';

import '../theme.dart';

/// 홈과 보관함의 분류 단추입니다.
class CrateChip extends StatelessWidget {
  const CrateChip({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Palette.ink : Palette.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: on ? Palette.ink : Palette.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: on ? Palette.ground : Palette.secondary,
            ),
          ),
        ),
      ),
    ),
  );
}
