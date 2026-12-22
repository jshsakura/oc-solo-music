import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';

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
  String? _link;
  String? _error;
  bool _busy = false;
  bool _copied = false;
  Timer? _reset;

  @override
  void initState() {
    super.initState();
    // 이미 공유 중인 곡이면 쓰던 링크를 바로 보여 줍니다.
    if (widget.track.shared) unawaited(_share(isNew: false));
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

  Future<void> _share({bool isNew = true}) => _run(() async {
    final link = await widget.api.share(widget.track.id);
    if (!mounted) return;
    setState(() => _link = link);
    if (isNew) widget.onChanged();
  });

  Future<void> _stop() => _run(() async {
    await widget.api.unshare(widget.track.id);
    if (!mounted) return;
    setState(() => _link = null);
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
                link,
                style: const TextStyle(fontSize: 16, color: Palette.ink),
              ),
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
                    : () => _copy(link),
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
