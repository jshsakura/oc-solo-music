import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';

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
      (s.infoTempo, info.bpm > 0 ? '${info.bpm} BPM' : ''),
      (s.infoKey, info.key),
      (s.infoQuality, info.quality),
      (
        s.infoSize,
        info.size > 0 ? '${(info.size / 1e6).toStringAsFixed(1)} MB' : '',
      ),
      (s.infoAdded, _day(info.added)),
      (s.infoModel, info.sunoModel),
    ].where((r) => r.$2.isNotEmpty).toList();
    final empty =
        rows.isEmpty && info.genre.isEmpty && info.lyrics.isEmpty && !fromSuno;
    if (empty) return _Note(s.infoNothing);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (info.genres.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final g in info.genres) _Chip(g)],
            ),
          ),
        if (info.genre.isNotEmpty)
          _Block(
            label: fromSuno || info.genres.isNotEmpty
                ? s.infoStyle
                : s.infoGenre,
            text: info.genre,
          ),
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 13),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Palette.line)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(label, style: const TextStyle(color: Palette.secondary)),
        ),
        Expanded(
          child: SelectableText(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Palette.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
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
  var _open = false;

  /// 줄바꿈 없이 길게 이어진 스타일 글은 앞부분만 보이고 접어 둡니다. 가사는 접지 않습니다.
  static const _fold = 180;
  static final _section = RegExp(r'^\s*\[(.+)\]\s*$');

  bool get _long =>
      widget.text.length > _fold * 1.3 && !widget.text.contains('\n');

  String get _short =>
      '${widget.text.characters.take(_fold).toString().trimRight()}…';

  /// 가사의 [Verse 1] 같은 줄은 노래하는 말이 아니라 자리 이름이라 작고 흐리게 씁니다.
  static List<TextSpan> _lines(String text) {
    final lines = text.split('\n');
    return [
      for (final (i, line) in lines.indexed)
        TextSpan(
          text:
              (_section.firstMatch(line)?[1] ?? line) +
              (i == lines.length - 1 ? '' : '\n'),
          style: _section.hasMatch(line)
              ? const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Palette.secondary,
                )
              : null,
        ),
    ];
  }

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
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Palette.ink,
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
        SelectableText.rich(
          TextSpan(children: _lines(_open || !_long ? widget.text : _short)),
          style: const TextStyle(
            fontSize: 16,
            height: 1.65,
            color: Palette.ink,
          ),
        ),
        if (_long)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Palette.secondary,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => setState(() => _open = !_open),
              child: Text(
                _open ? S.of(context).showLess : S.of(context).showMore,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(100),
    ),
    child: Text(text, style: const TextStyle(fontSize: 14, color: Palette.ink)),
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
      style: const TextStyle(color: Palette.secondary),
    ),
  );
}
