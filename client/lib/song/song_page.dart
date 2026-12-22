import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/download.dart';
import '../widgets/motion.dart';
import '../widgets/night_page.dart';
import '../widgets/sleeve.dart';
import 'info_panel.dart';
import 'remake_panel.dart';
import 'share_panel.dart';

/// 곡 화면을 닫으며 부른 쪽에 맡기는 일입니다.
enum SongExit { play, remade, remove }

/// 곡 화면에서 펼쳐 보는 자리입니다.
enum SongPanel { share, extend, remix }

/// 곡 하나의 모든 것을 한 페이지에서 봅니다. 듣기, 받기, 공유, 늘이기, 리믹스, 가사가 다 여기 있습니다.
class SongPage extends StatefulWidget {
  const SongPage({
    super.key,
    required this.api,
    required this.track,
    required this.onLike,
    required this.onShareChanged,
    this.open,
  });

  final Api api;
  final Track track;

  /// 좋아요를 뒤집고 새 값을 돌려줍니다.
  final Future<bool> Function() onLike;
  final VoidCallback onShareChanged;

  /// 처음부터 펼쳐 둘 자리입니다.
  final SongPanel? open;

  @override
  State<SongPage> createState() => _SongPageState();
}

class _SongPageState extends State<SongPage> {
  late SongPanel? _panel = widget.open;
  late bool _liked = widget.track.liked;
  String? _said;
  bool _bad = false;

  void _exit(SongExit how) => Navigator.of(context).pop(how);

  void _toggle(SongPanel panel) {
    HapticFeedback.selectionClick();
    setState(() => _panel = _panel == panel ? null : panel);
  }

  void _say(String text, {bool bad = false}) => setState(() {
    _said = text;
    _bad = bad;
  });

  Future<void> _like() async {
    final s = S.of(context);
    try {
      final liked = await widget.onLike();
      if (mounted) setState(() => _liked = liked);
    } on Exception catch (e) {
      if (mounted) _say(s.describe(e), bad: true);
    }
  }

  Future<void> _download() async {
    final s = S.of(context);
    var ok = false;
    try {
      ok = await downloadTrack(widget.api, widget.track.id);
    } on Exception {
      ok = false;
    }
    if (mounted) _say(ok ? s.downloadStarted : s.downloadFailed, bad: !ok);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = widget.track;
    return NightPage(
      artId: t.id,
      art: SleeveArt(track: t, api: widget.api),
      title: t.title,
      note: [
        if (t.artist.isNotEmpty) t.artist,
        if (t.duration > 0) formatTime(t.duration),
      ].join(' · '),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('song-play'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Palette.butter,
                    foregroundColor: Palette.deep,
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => _exit(SongExit.play),
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: Text(s.menuPlay),
                ),
              ),
              _tool(
                'song-like',
                _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                _liked ? s.menuUnlike : s.like,
                _like,
                on: _liked,
              ),
              _tool(
                'info-download',
                Icons.download_rounded,
                s.download,
                _download,
              ),
              _tool(
                'song-share',
                Icons.ios_share_rounded,
                s.menuShare,
                () => _toggle(SongPanel.share),
                on: _panel == SongPanel.share,
              ),
            ],
          ),
        ),
        if (_said != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              _said!,
              style: TextStyle(
                fontSize: 14,
                color: _bad ? Palette.bad : Palette.secondary,
              ),
            ),
          ),
        _reveal(
          _panel == SongPanel.share
              ? SharePanel(
                  track: t,
                  api: widget.api,
                  onChanged: widget.onShareChanged,
                )
              : null,
        ),
        if (t.isMade) ...[
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _way(
                  SongPanel.extend,
                  Icons.keyboard_double_arrow_right_rounded,
                  s.menuExtend,
                ),
                const SizedBox(width: 10),
                _way(SongPanel.remix, Icons.auto_fix_high_rounded, s.menuRemix),
              ],
            ),
          ),
          _reveal(switch (_panel) {
            SongPanel.extend || SongPanel.remix => RemakePanel(
              key: ValueKey(_panel),
              api: widget.api,
              track: t,
              kind: _panel == SongPanel.extend ? Remake.extend : Remake.remix,
              onQueued: () => _exit(SongExit.remade),
            ),
            _ => null,
          }),
        ],
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: InfoPanel(track: t, api: widget.api),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('song-remove'),
              style: TextButton.styleFrom(
                foregroundColor: Palette.bad,
                minimumSize: const Size(0, 48),
              ),
              onPressed: () => _exit(SongExit.remove),
              child: Text(s.menuRemove),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tool(
    String key,
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool on = false,
  }) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: IconButton(
      key: Key(key),
      tooltip: label,
      isSelected: on,
      style: IconButton.styleFrom(minimumSize: const Size.square(50)),
      onPressed: onTap,
      icon: Icon(icon, size: 26, color: on ? Palette.butter : Palette.ink),
    ),
  );

  /// 늘이기와 리믹스 가운데 하나를 고릅니다. 고른 쪽이 바로 아래에서 펼쳐집니다.
  Widget _way(SongPanel panel, IconData icon, String label) {
    final on = _panel == panel;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: Pressable(
          key: Key('song-${panel.name}'),
          scale: .97,
          onTap: () => _toggle(panel),
          child: AnimatedContainer(
            duration: Duration(milliseconds: reducedMotion(context) ? 0 : 180),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: on ? Palette.ink : Palette.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 21, color: on ? Palette.deep : Palette.butter),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: on ? Palette.deep : Palette.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // AnimatedSize 는 길이가 0 이면 오류를 내므로 움직임을 줄일 때도 1ms 를 줍니다.
  Widget _reveal(Widget? child) => AnimatedSize(
    duration: Duration(milliseconds: reducedMotion(context) ? 1 : 260),
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: child == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: child,
          ),
  );
}
