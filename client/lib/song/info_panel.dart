import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/night_page.dart';

/// 곡 파일에 담긴 정보입니다. 스타일과 가사는 복사할 수 있어서 같은 결의 곡을 다시 만들 때 그대로 붙여 넣습니다.
class InfoPanel extends StatefulWidget {
  const InfoPanel({super.key, required this.track, required this.api});

  final Track track;
  final Api api;

  @override
  State<InfoPanel> createState() => _InfoPanelState();
}

class _InfoPanelState extends State<InfoPanel> {
  late final Future<TrackInfo> _info = widget.api.info(widget.track.id);

  @override
  Widget build(BuildContext context) => FutureBuilder<TrackInfo>(
    future: _info,
    builder: (context, snap) {
      final s = S.of(context);
      if (snap.hasError) {
        return _Note(
          snap.error is ApiException
              ? s.describe(snap.error! as ApiException)
              : s.apiFail(ApiFail.info),
        );
      }
      final info = snap.data;
      return info == null ? const SizedBox(height: 160) : _Details(info: info);
    },
  );
}

class _Details extends StatelessWidget {
  const _Details({required this.info});

  final TrackInfo info;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final suno = Uri.tryParse(info.sunoUrl);
    // 올린 파일에 든 아무 주소나 열지 않도록 수노 주소일 때만 단추를 둡니다.
    final fromSuno =
        suno != null && suno.scheme == 'https' && suno.host == 'suno.com';
    final rows = [
      (s.infoAlbum, info.album),
      (s.infoYear, info.year),
      (s.infoLength, info.duration > 0 ? formatTime(info.duration) : ''),
      (s.infoAdded, _day(info.added)),
      (s.infoModel, info.sunoModel),
    ].where((r) => r.$2.isNotEmpty).toList();
    final empty =
        rows.isEmpty && info.genre.isEmpty && info.lyrics.isEmpty && !fromSuno;
    if (empty) return _Note(s.infoNothing);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (info.genre.isNotEmpty)
          _Block(label: fromSuno ? s.infoStyle : s.infoGenre, text: info.genre),
        if (info.lyrics.isNotEmpty)
          _Block(label: s.lyricsLabel, text: info.lyrics),
        const SizedBox(height: 28),
        for (final (label, value) in rows) _Row(label: label, value: value),
        if (fromSuno)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Palette.butter),
              onPressed: () => launchUrl(suno, webOnlyWindowName: '_blank'),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(s.infoOpenSuno),
            ),
          ),
      ],
    );
  }

  static String _day(int seconds) {
    if (seconds <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: const TextStyle(color: Night.dim)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: const TextStyle(color: Night.text),
          ),
        ),
      ],
    ),
  );
}

/// 제목 줄 오른쪽에 복사 단추가 붙은 긴 글입니다.
/// 복사했다는 표시는 단추 자리에 잠깐 띄웁니다. 무엇을 복사했는지 바로 보입니다.
class _Block extends StatefulWidget {
  const _Block({required this.label, required this.text});

  final String label;
  final String text;

  @override
  State<_Block> createState() => _BlockState();
}

class _BlockState extends State<_Block> {
  var _copied = false;
  Timer? _reset;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
    } on PlatformException {
      return; // 브라우저가 클립보드를 막으면 글을 길게 눌러 직접 고를 수 있습니다
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Night.text,
                ),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Palette.butter),
              onPressed: _copy,
              icon: Icon(
                _copied ? Icons.check_rounded : Icons.copy_rounded,
                size: 18,
              ),
              label: Text(_copied ? S.of(context).copied : S.of(context).copy),
            ),
          ],
        ),
        SelectableText(
          widget.text,
          style: const TextStyle(fontSize: 16, height: 1.65, color: Night.text),
        ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Night.dim),
    ),
  );
}
