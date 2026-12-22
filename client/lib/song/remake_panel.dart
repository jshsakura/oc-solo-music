import 'package:flutter/material.dart';

import '../api.dart';
import '../l10n.dart';
import '../make/length_picker.dart';
import '../make/make_parts.dart';
import '../theme.dart';
import '../widgets/night_page.dart';

/// 만들어 둔 곡으로 무엇을 할지입니다.
enum Remake { extend, remix }

/// 곡 화면 안에서 바로 펼쳐지는 늘이기와 리믹스입니다. 대기열에 넣으면 [onQueued] 를 부릅니다.
class RemakePanel extends StatefulWidget {
  const RemakePanel({
    super.key,
    required this.api,
    required this.track,
    required this.kind,
    required this.onQueued,
  });

  final Api api;
  final Track track;
  final Remake kind;
  final VoidCallback onQueued;

  @override
  State<RemakePanel> createState() => _RemakePanelState();
}

class _RemakePanelState extends State<RemakePanel> {
  final _idea = TextEditingController();
  List<MakeTheme> _themes = const [];
  String _theme = '';
  bool _sending = false;
  String? _error;

  bool get _extend => widget.kind == Remake.extend;

  /// 지금 길이보다 긴 첫 30초 눈금입니다. 서버는 10초 이상 길어야 받습니다.
  late final int _shortest =
      (((widget.track.duration + 10) / LengthPicker.step).ceil() *
              LengthPicker.step)
          .clamp(LengthPicker.step, LengthPicker.max);
  late int _seconds = (_shortest + 60).clamp(_shortest, LengthPicker.max);

  bool get _tooLong => widget.track.duration + 10 > LengthPicker.max;

  bool get _canSend =>
      !_sending &&
      (_extend ? !_tooLong : _theme.isNotEmpty || _idea.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _idea.addListener(() => setState(() {}));
    widget.api.warmUp();
    if (_extend) return;
    widget.api.themes().then((list) {
      if (mounted) setState(() => _themes = list);
    });
  }

  @override
  void dispose() {
    _idea.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final s = S.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final id = widget.track.id;
      _extend
          ? await widget.api.extend(id, _seconds)
          : await widget.api.remix(id, idea: _idea.text.trim(), theme: _theme);
      if (mounted) widget.onQueued();
    } on Exception catch (e) {
      if (mounted) setState(() => _error = s.describe(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _inset(Widget child, {double top = 0}) =>
      Padding(padding: EdgeInsets.fromLTRB(20, top, 20, 0), child: child);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final picked = _themes.where((t) => t.id == _theme).firstOrNull?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inset(
          Text(
            _extend ? s.extendNote : s.remixNote,
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              color: Palette.secondary,
            ),
          ),
        ),
        if (_extend && !_tooLong)
          _inset(
            LengthPicker(
              seconds: _seconds,
              min: _shortest == LengthPicker.max
                  ? LengthPicker.max - LengthPicker.step
                  : _shortest,
              label: s.extendTo,
              onPick: (v) => setState(() => _seconds = v),
            ),
            top: 16,
          ),
        if (!_extend) ...[
          _inset(
            MakeField(
              key: const Key('remix-idea'),
              controller: _idea,
              hint: s.remixHint,
              minLines: 1,
              maxLines: 5,
              maxLength: 2000,
            ),
            top: 12,
          ),
          if (_themes.isNotEmpty) ...[
            _inset(MakeLabel(picked ?? s.makeThemes), top: 12),
            const SizedBox(height: 10),
            ThemeStrip(
              themes: _themes,
              picked: _theme,
              onPick: (t) =>
                  setState(() => _theme = _theme == t.id ? '' : t.id),
            ),
          ],
        ],
        _inset(
          NightButton(
            label: _extend ? s.extendSubmit : s.remixSubmit,
            busy: _sending,
            error: _error,
            onPressed: _canSend ? _send : null,
          ),
          top: 24,
        ),
      ],
    );
  }
}
