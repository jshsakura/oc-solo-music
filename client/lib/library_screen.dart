import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'widgets/artist_tag.dart';
import 'widgets/scroll_header.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/pager.dart';
import 'widgets/skeleton.dart';
import 'widgets/sleeve.dart';
import 'widgets/track_menu.dart';
import 'l10n.dart';

enum Crate { all, liked, suno, uploaded, made }

String _crateName(S s, Crate c) => switch (c) {
  Crate.all => s.crateAll,
  Crate.liked => s.crateLiked,
  Crate.suno => s.crateSuno,
  Crate.uploaded => s.crateUploaded,
  Crate.made => s.crateMade,
};

bool _inCrate(Track t, Crate c) => switch (c) {
  Crate.all => true,
  Crate.liked => t.liked,
  Crate.suno => t.source == 'suno',
  Crate.uploaded => t.source == 'upload',
  Crate.made => t.source == 'ace',
};

/// 보관함 목록입니다. 곡을 누르면 그 분류 전체를 대기열로 올리고 그 곡부터 재생합니다.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.api,
    required this.tracks,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onPlay,
    required this.currentId,
    this.playing = false,
    this.onMenu,
  });

  final Api api;
  final List<Track> tracks;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final void Function(List<Track> list, int index) onPlay;
  final String? currentId;

  /// 지금 곡이 돌고 있는지입니다. 돌고 있으면 그 줄의 판이 천천히 돌고 막대가 들썩입니다.
  final bool playing;

  /// 곡을 길게 누르거나 오른쪽 클릭하면 부릅니다. 없으면 메뉴가 열리지 않습니다.
  final TrackMenuCallback? onMenu;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  Crate _crate = Crate.all;
  int _page = 0;
  static const _pageSize = 15;

  /// 줄이 차례로 들어오기 시작한 때입니다. 분류를 바꾸면 다시 셉니다.
  DateTime _shownAt = DateTime.now();

  @override
  Widget build(BuildContext context) {
    // 만든 곡 칸은 만든 곡이 있을 때만 보입니다. 지운 뒤 그 칸에 머물러 있었다면 전체로 돌아갑니다.
    final crates = Crate.values
        .where(
          (c) => c != Crate.made || widget.tracks.any((t) => _inCrate(t, c)),
        )
        .toList(growable: false);
    final crate = crates.contains(_crate) ? _crate : Crate.all;
    final shown = widget.tracks
        .where((t) => _inCrate(t, crate))
        .toList(growable: false);
    final likes = widget.tracks.where((t) => t.liked).length;
    final waiting = widget.loading && widget.tracks.isEmpty;
    const countStyle = TextStyle(fontSize: 13, color: Palette.faint);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: HeaderedBody(
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
                    child: Text(
                      S.of(context).tabLibrary,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: waiting
                        ? const Skeleton(
                            label: false,
                            child: TextBone(style: countStyle, width: 110),
                          )
                        : Text(
                            S
                                .of(context)
                                .libraryCount(widget.tracks.length, likes),
                            style: countStyle,
                          ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Palette.line)),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      child: Row(
                        children: [
                          for (final c in crates)
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () {
                                  if (c == crate) return;
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _crate = c;
                                    _page = 0;
                                    _shownAt = DateTime.now();
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  height: 36,
                                  margin: const EdgeInsets.only(right: 18),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: c == crate
                                            ? Palette.ink
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _crateName(S.of(context), c),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: c == crate
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: c == crate
                                          ? Palette.ink
                                          : Palette.faint,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              body: LoadSwitch(
                loading: waiting,
                skeleton: const _ListSkeleton(),
                child: _body(shown, crate),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<Track> shown, Crate crate) {
    if (widget.error != null && widget.tracks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.error!, style: const TextStyle(color: Palette.bad)),
            TextButton(
              onPressed: widget.onRetry,
              child: Text(S.of(context).reload),
            ),
          ],
        ),
      );
    }
    if (shown.isEmpty) {
      return Center(
        child: Text(
          S.of(context).emptyCrate,
          style: const TextStyle(color: Palette.faint),
        ),
      );
    }
    final slice = PageSlice(shown, _page, _pageSize);
    return ListView.separated(
      key: ValueKey((crate, slice.page)),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      itemCount: slice.items.length + (slice.pages > 1 ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1, color: Palette.sunk),
      itemBuilder: (context, i) {
        if (i == slice.items.length) {
          return Pager(
            page: slice.page,
            pages: slice.pages,
            onPage: (p) => setState(() {
              _page = p;
              _shownAt = DateTime.now();
            }),
          );
        }
        final t = slice.items[i];
        final on = t.id == widget.currentId;
        return Appear(
          key: ValueKey(t.id),
          index: i,
          since: _shownAt,
          child: Pressable(
            scale: .97,
            onTap: () {
              HapticFeedback.lightImpact();
              widget.onPlay(shown, slice.start + i);
            },
            onLongPress: widget.onMenu == null
                ? null
                : () => widget.onMenu!(t, null),
            onSecondaryTapUp: widget.onMenu == null
                ? null
                : (d) => widget.onMenu!(t, d.globalPosition),
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Sleeve(track: t, api: widget.api, size: 56, radius: 8),
                      // 지금 곡은 표지 위에 표시해서, 모든 줄의 글자가 같은 자리에서 시작합니다.
                      if (on)
                        Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0x8016161A),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: EqualizerBars(
                            playing: widget.playing,
                            height: 18,
                            color: Palette.butter,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(child: ArtistTag(t.artist)),
                            Text(
                              ' · ${formatTime(t.duration)}',
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.3,
                                color: Palette.secondary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (t.shared) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.link_rounded,
                                key: Key('song-shared-${t.id}'),
                                size: 16,
                                color: Palette.secondary,
                                semanticLabel: S.of(context).menuShare,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: PopBurst(
                      on: t.liked,
                      reach: 13,
                      child: AnimatedScale(
                        scale: t.liked ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(
                          Icons.favorite_rounded,
                          size: 14,
                          color: Palette.bad,
                        ),
                      ),
                    ),
                  ),
                  if (widget.onMenu != null)
                    IconButton(
                      key: Key('song-more-${t.id}'),
                      tooltip: S.of(context).menuMore,
                      onPressed: () => widget.onMenu!(t, null),
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 22,
                        color: Palette.secondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 곡 목록을 받는 동안의 보관함 줄입니다. 표지 자리와 글 막대 두 줄로, 실제 줄과 높이가 같습니다.
class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  static const _rows = 9;
  static const _titleWidths = [.62, .48, .7, .55, .4, .66, .5, .58, .45];

  @override
  Widget build(BuildContext context) => Skeleton(
    key: const Key('library-skeleton'),
    child: LayoutBuilder(
      builder: (context, box) {
        final text = box.maxWidth - 40 - 56 - 14 - 22;
        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          itemCount: _rows,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, color: Palette.sunk),
          itemBuilder: (_, i) => SizedBox(
            height: 72,
            child: Row(
              children: [
                const Bone(width: 56, height: 56, radius: 8),
                const SizedBox(width: 14),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextBone(
                      style: const TextStyle(fontSize: 15),
                      width: text * _titleWidths[i],
                    ),
                    TextBone(
                      style: const TextStyle(fontSize: 12),
                      width: text * _titleWidths[i] * .6,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
