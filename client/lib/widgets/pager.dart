import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../theme.dart';

/// 긴 목록을 [size] 개씩 나눈 한 쪽입니다. 목록이 줄어 없어진 쪽을 가리키면 마지막 쪽을 줍니다.
class PageSlice<T> {
  PageSlice(List<T> all, int page, int size)
    : pages = max(1, (all.length / size).ceil()),
      page = page.clamp(0, max(1, (all.length / size).ceil()) - 1),
      items = all
          .skip(page.clamp(0, max(1, (all.length / size).ceil()) - 1) * size)
          .take(size)
          .toList(growable: false),
      _size = size;

  final int pages, page;
  final List<T> items;
  final int _size;

  /// 이 쪽 첫 항목이 전체에서 몇 번째인지입니다.
  int get start => page * _size;
}

/// 목록 아래에서 쪽을 넘깁니다. 한 쪽뿐이면 자리도 차지하지 않습니다.
class Pager extends StatelessWidget {
  const Pager({
    super.key,
    required this.page,
    required this.pages,
    required this.onPage,
  });

  final int page, pages;
  final ValueChanged<int> onPage;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    if (pages <= 1) return const SizedBox.shrink();
    final s = S.of(context);
    final first = max(0, min(page - _shown ~/ 2, pages - _shown));
    void go(int to) {
      HapticFeedback.selectionClick();
      onPage(to);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            key: const Key('page-prev'),
            tooltip: s.pagePrevious,
            onPressed: page == 0 ? null : () => go(page - 1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          for (var i = first; i < min(pages, first + _shown); i++)
            Semantics(
              selected: i == page,
              child: TextButton(
                key: Key('page-${i + 1}'),
                style: TextButton.styleFrom(
                  fixedSize: const Size(40, 40),
                  minimumSize: const Size(40, 40),
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  backgroundColor: i == page ? Palette.ink : null,
                  foregroundColor: i == page
                      ? Palette.surface
                      : Palette.secondary,
                ),
                onPressed: i == page ? () {} : () => go(i),
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('page-next'),
            tooltip: s.pageNext,
            onPressed: page == pages - 1 ? null : () => go(page + 1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}
