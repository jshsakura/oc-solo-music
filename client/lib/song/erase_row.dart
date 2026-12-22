import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// 곡 화면 맨 아래의 두 갈래입니다. 목록에서 빼면 되돌릴 수 있고, 파일까지 삭제하면 되돌릴 수 없어 한 번 더 묻습니다.
class EraseRow extends StatefulWidget {
  const EraseRow({super.key, required this.onRemove, required this.onErase});

  final VoidCallback onRemove, onErase;

  @override
  State<EraseRow> createState() => _EraseRowState();
}

class _EraseRowState extends State<EraseRow> {
  bool _asking = false;

  void _ask() {
    setState(() => _asking = true);
    // 화면 맨 아래에서 펼쳐지므로, 확인 단추가 가려지지 않게 끌어올립니다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 1,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  Widget _quiet(String key, String label, VoidCallback onTap, Color color) =>
      TextButton(
        key: Key(key),
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(0, 48),
        ),
        onPressed: onTap,
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!_asking) {
      return Wrap(
        spacing: 4,
        children: [
          _quiet('song-remove', s.menuRemove, widget.onRemove, Palette.ink),
          _quiet('song-erase', s.eraseFile, _ask, Palette.bad),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.eraseNote,
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              color: Palette.ink,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              FilledButton.icon(
                key: const Key('song-erase-yes'),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.bad,
                  foregroundColor: Palette.deep,
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: widget.onErase,
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                label: Text(s.eraseYes),
              ),
              const SizedBox(width: 6),
              _quiet(
                'song-erase-no',
                s.cancel,
                () => setState(() => _asking = false),
                Palette.secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
