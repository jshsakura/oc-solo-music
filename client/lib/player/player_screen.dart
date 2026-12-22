import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../player_controller.dart';
import '../widgets/artist_tag.dart';
import '../theme.dart';
import 'control_row.dart';
import 'crate_row.dart';
import 'lyrics_panel.dart';
import 'seek_bar.dart';
import '../widgets/marquee.dart';
import 'turntable.dart';
import '../api.dart';
import '../l10n.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.ctl,
    this.loading = false,
    this.onInfo,
  });

  final PlayerController ctl;

  /// 지금 곡의 화면을 엽니다.
  final ValueChanged<Track>? onInfo;

  /// 보관함 목록을 받는 중입니다. 아직 올릴 곡이 없으면 제목 자리에 막대를 둡니다.
  final bool loading;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  /// 턴테이블 아래 제목, 진행 막대, 이전·다음 카드가 차지하는 높이의 넉넉한 어림값입니다.
  static const _belowDeck = 240.0;

  final _turntable = GlobalKey<TurntableState>();
  final _stage = GlobalKey();
  String? _hint;

  Timer? _hintTimer;

  /// 방금 한 동작의 알림을 잠깐 띄웠다가 치웁니다. 평소의 재생 화면에는 안내 문구가 없습니다.
  void _setHint(String text) {
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _hint = null);
    });
    if (text != _hint) setState(() => _hint = text);
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  void _prev() {
    final c = widget.ctl;
    if (c.shownSecs > 3) {
      c.seekSecs(0);
      _setHint(S.of(context).hintRestart);
      return;
    }
    _setHint(S.of(context).hintPrevRecord);
    _turntable.currentState?.swap(-1);
  }

  void _next() {
    _setHint(S.of(context).hintNextRecord);
    _turntable.currentState?.swap(1);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctl,
      builder: (context, _) {
        final c = widget.ctl;
        final track = c.current;
        final waiting = widget.loading && track == null;
        // 지금 판의 슬리브 색이 위에서 은은하게 번집니다. 판이 바뀌면 천천히 다음 색으로 넘어갑니다.
        final tint = track == null
            ? Palette.ground
            : Palette.sleeveOf(track.id);
        return TweenAnimationBuilder<Color?>(
          key: _stage,
          tween: ColorTween(end: tint),
          duration: reducedMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 900),
          curve: Curves.easeOut,
          builder: (context, glow, child) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  (glow ?? tint).withValues(alpha: .34),
                  (glow ?? tint).withValues(alpha: .10),
                  Palette.ground.withValues(alpha: 0),
                ],
                stops: const [0, .45, .8],
              ),
            ),
            child: child,
          ),
          // 판이 바뀌면 바탕 색이 천천히 넘어가는데, 그동안 화면 전체가 매 프레임 다시 그려지지 않게
          // 바탕과 내용을 나눕니다.
          child: RepaintBoundary(
            child: SafeArea(
              bottom: false,
              child: LayoutBuilder(
                builder: (context, box) {
                  // 높이가 짧은 기기(가로 화면, 작은 폰)에서는 틈과 표지를 줄이고 턴테이블이 남는 높이에 맞춰 작아집니다.
                  final compact = box.maxHeight < 640;
                  final gap = compact ? 8.0 : 16.0;
                  final titleStyle = TextStyle(
                    fontSize: compact ? 19 : 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: Palette.ink,
                  );
                  const artistStyle = TextStyle(
                    fontSize: 14,
                    color: Palette.secondary,
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: compact ? 8 : 16),
                        // 위쪽 묶음이 남는 높이를 다 받고, 턴테이블은 그 안에서 필요한 만큼만 커집니다.
                        // 키 큰 화면에서 남는 자리는 판 더미와 아래 버튼 막대 사이로 갑니다.
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, inner) {
                              // 턴테이블이 제 크기로 서고도 아래에 가사 칸을 둘 만큼 남으면 그 자리에 가사를 띄웁니다.
                              // 넓은 화면의 재생 칸처럼 키가 큰 곳에서만 해당되고, 폰에서는 턴테이블이 먼저입니다.
                              // 가사를 띄울 때 턴테이블은 키우지 않고 제 크기(또는 폭에 맞춘 크기)로 섭니다.
                              final deckW = min(
                                inner.maxWidth,
                                Turntable.size.width,
                              );
                              final deckH =
                                  deckW *
                                  Turntable.size.height /
                                  Turntable.size.width;
                              final lyrics =
                                  (track?.hasLyrics ?? false) &&
                                  inner.maxHeight - deckH - _belowDeck > 140;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Flexible(
                                    fit: lyrics ? FlexFit.tight : FlexFit.loose,
                                    flex: lyrics ? 0 : 1,
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: Turntable.size.width * 1.2,
                                      ),
                                      child: Stack(
                                        // 데크가 칸의 폭을 그대로 받아 양 끝까지 커집니다.
                                        fit: StackFit.passthrough,
                                        alignment: Alignment.topCenter,
                                        children: [
                                          FittedBox(
                                            child: Turntable(
                                              key: _turntable,
                                              ctl: c,
                                              onHint: _setHint,
                                              stage: _stage,
                                            ),
                                          ),
                                          // 방금 한 동작이나 열 수 없다는 말만 잠깐 띄웁니다.
                                          if (c.error != null || _hint != null)
                                            Positioned(
                                              top: 12,
                                              left: 12,
                                              right: 12,
                                              child: IgnorePointer(
                                                child: Center(
                                                  child: _HintChip(
                                                    text: c.error != null
                                                        ? S
                                                              .of(context)
                                                              .cannotOpen
                                                        : _hint!,
                                                    bad: c.error != null,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: gap + 4),
                                  LoadSwitch(
                                    loading: waiting,
                                    alignment: Alignment.topLeft,
                                    skeleton: _TitleSkeleton(
                                      titleStyle: titleStyle,
                                      artistStyle: artistStyle,
                                    ),
                                    child: _WithInfo(
                                      ctl: c,
                                      onInfo: widget.onInfo,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Marquee(
                                            track?.title ??
                                                S.of(context).noTrack,
                                            style: titleStyle,
                                          ),
                                          const SizedBox(height: 6),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: track == null
                                                ? Text(
                                                    S
                                                        .of(context)
                                                        .pickFromLibrary,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: artistStyle,
                                                  )
                                                : ArtistTag(
                                                    track.artist,
                                                    large: true,
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: gap),
                                  SeekBar(
                                    ctl: c,
                                    height: compact
                                        ? 28
                                        : box.maxHeight < 740
                                        ? 40
                                        : 56,
                                  ),
                                  SizedBox(height: compact ? 4 : 10),
                                  CrateRow(
                                    ctl: c,
                                    onPrev: _prev,
                                    onNext: _next,
                                    compact: compact,
                                  ),
                                  if (lyrics) ...[
                                    SizedBox(height: gap),
                                    Expanded(child: LyricsPanel(ctl: c)),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                        SizedBox(height: gap),
                        ControlRow(ctl: c, onHint: _setHint),
                        SizedBox(height: compact ? 8 : 14),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 첫 곡이 올라오기 전의 제목과 이름 자리입니다. 같은 글꼴 높이라 곡이 들어와도 아래가 움직이지 않습니다.
class _TitleSkeleton extends StatelessWidget {
  const _TitleSkeleton({required this.titleStyle, required this.artistStyle});

  final TextStyle titleStyle;
  final TextStyle artistStyle;

  @override
  Widget build(BuildContext context) => Skeleton(
    key: const Key('player-skeleton'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextBone(style: titleStyle, width: 190),
        TextBone(style: artistStyle, width: 110),
      ],
    ),
  );
}

/// 오른쪽 안내 문구입니다. 반투명 흰 알약에 담고, 바뀔 때 살짝 갈아 끼웁니다.
class _HintChip extends StatelessWidget {
  const _HintChip({required this.text, required this.bad});

  final String text;
  final bool bad;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    child: Container(
      key: ValueKey(text),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bad ? const Color(0xFFF8E3E1) : const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: bad ? const Color(0x40CC3E34) : Palette.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            bad ? Icons.error_outline_rounded : Icons.touch_app_outlined,
            size: 13,
            color: bad ? Palette.bad : Palette.faint,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: bad ? Palette.bad : Palette.secondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 제목 오른쪽에 곡 정보 단추를 둡니다. 올린 곡이 없으면 제목만 보입니다.
class _WithInfo extends StatelessWidget {
  const _WithInfo({
    required this.ctl,
    required this.onInfo,
    required this.child,
  });

  final PlayerController ctl;
  final ValueChanged<Track>? onInfo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final track = ctl.current;
    return Row(
      children: [
        Expanded(child: child),
        if (track != null && onInfo != null)
          IconButton(
            key: const Key('player-info'),
            tooltip: S.of(context).menuInfo,
            // 아이콘의 오른쪽 끝을 데크와 파형의 오른쪽 끝에 맞춥니다.
            alignment: Alignment.centerRight,
            padding: EdgeInsets.zero,
            onPressed: () => onInfo!(track),
            icon: const Icon(
              Icons.info_outline_rounded,
              color: Palette.secondary,
            ),
          ),
      ],
    );
  }
}
