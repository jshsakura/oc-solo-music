import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/crate_chip.dart';

/// 곡 화면 안에서 펼쳐지는 공유입니다. 펼치기만 해서는 공개되지 않습니다.
class SharePanel extends StatefulWidget {
  const SharePanel({
    super.key,
    required this.track,
    required this.api,
    required this.onChanged,
  });

  final Track track;
  final Api api;

  /// 공유를 켜거나 껐을 때 부릅니다.
  final VoidCallback onChanged;

  @override
  State<SharePanel> createState() => _SharePanelState();
}

class _SharePanelState extends State<SharePanel> {
  ShareLink? _link;
  int? _days = ShareLink.defaultDays;
  String? _error;
  bool _busy = false;
  bool _copied = false;
  Timer? _reset;

  @override
  void initState() {
    super.initState();
    // 이미 공유 중인 곡이면 쓰던 링크를 바로 보여 줍니다.
    if (widget.track.shared) {
      _days = null;
      unawaited(_open());
    }
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Exception catch (e) {
      if (mounted) setState(() => _error = S.of(context).describe(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() => _run(() async {
    final link = await widget.api.share(widget.track.id);
    if (mounted) setState(() => _link = link);
  });

  Future<void> _share() => _run(() async {
    final link = await widget.api.share(
      widget.track.id,
      days: _days ?? ShareLink.defaultDays,
    );
    if (!mounted) return;
    setState(() => _link = link);
    widget.onChanged();
  });

  /// 공유 중에 고르면 바로 기한을 다시 셉니다. 링크 주소는 그대로입니다.
  void _pickDays(int days) {
    setState(() => _days = days);
    if (_link != null) unawaited(_share());
  }

  Future<void> _stop() => _run(() async {
    await widget.api.unshare(widget.track.id);
    if (!mounted) return;
    setState(() {
      _link = null;
      _days = ShareLink.defaultDays;
    });
    widget.onChanged();
  });

  Future<void> _copy(String link) async {
    try {
      await Clipboard.setData(ClipboardData(text: link));
    } on PlatformException {
      return; // 브라우저가 막으면 주소를 길게 눌러 직접 고를 수 있습니다.
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final link = _link;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            link == null ? s.shareNote : s.shareOnNote,
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              color: Palette.secondary,
            ),
          ),
          if (link != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SelectableText(
                link.url,
                style: const TextStyle(fontSize: 16, color: Palette.ink),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            link == null
                ? s.shareLasts
                : '${s.shareLasts} · ${s.shareLeft(link.left)}',
            style: const TextStyle(fontSize: 14, color: Palette.secondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in ShareLink.days)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CrateChip(
                      key: Key('share-days-$d'),
                      label: s.shareDays(d),
                      on: _days == d,
                      onTap: () => _busy ? null : _pickDays(d),
                    ),
                  ],
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 14, color: Palette.bad),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton.icon(
                key: Key(link == null ? 'share-on' : 'share-copy'),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.butter,
                  foregroundColor: Palette.deep,
                  disabledBackgroundColor: Palette.surface,
                  disabledForegroundColor: Palette.secondary,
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
                onPressed: _busy
                    ? null
                    : link == null
                    ? _share
                    : () => _copy(link.url),
                icon: Icon(
                  link == null
                      ? Icons.link_rounded
                      : _copied
                      ? Icons.check_rounded
                      : Icons.copy_rounded,
                  size: 20,
                ),
                label: Text(
                  link == null
                      ? s.shareOn
                      : _copied
                      ? s.copied
                      : s.shareCopy,
                ),
              ),
              if (link != null)
                TextButton(
                  key: const Key('share-off'),
                  style: TextButton.styleFrom(
                    foregroundColor: Palette.bad,
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  onPressed: _busy ? null : _stop,
                  child: Text(s.shareOff),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
