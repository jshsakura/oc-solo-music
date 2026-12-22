import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import 'sleeve.dart';

/// 한 곡의 공유 링크를 켜고, 복사하고, 끄는 시트입니다. 열기만 해서는 공개되지 않습니다.
Future<void> showShareSheet(
  BuildContext context, {
  required Track track,
  required Api api,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Palette.surface,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 520),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _ShareBody(track: track, api: api),
);

class _ShareBody extends StatefulWidget {
  const _ShareBody({required this.track, required this.api});

  final Track track;
  final Api api;

  @override
  State<_ShareBody> createState() => _ShareBodyState();
}

class _ShareBodyState extends State<_ShareBody> {
  String? _link;
  String? _error;
  bool _busy = false;
  bool _copied = false;
  Timer? _reset;

  @override
  void initState() {
    super.initState();
    // 이미 공유 중인 곡이면 쓰던 링크를 바로 보여 줍니다.
    if (widget.track.shared) unawaited(_share());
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

  Future<void> _share() => _run(() async {
    final link = await widget.api.share(widget.track.id);
    if (mounted) setState(() => _link = link);
  });

  Future<void> _stop() => _run(() async {
    await widget.api.unshare(widget.track.id);
    if (mounted) setState(() => _link = null);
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Sleeve(track: widget.track, api: widget.api, radius: 10),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  widget.track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            link == null ? s.shareNote : s.shareOnNote,
            style: const TextStyle(fontSize: 14, color: Palette.secondary),
          ),
          const SizedBox(height: 16),
          if (link != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Palette.ground,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SelectableText(link, style: const TextStyle(fontSize: 14)),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 13, color: Palette.bad),
              ),
            ),
          FilledButton.icon(
            key: Key(link == null ? 'share-on' : 'share-copy'),
            style: FilledButton.styleFrom(
              backgroundColor: Palette.butter,
              foregroundColor: Palette.ink,
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 15,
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
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _busy ? null : _stop,
              child: Text(s.shareOff),
            ),
        ],
      ),
    );
  }
}
