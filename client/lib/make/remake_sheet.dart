import 'package:flutter/material.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/sleeve.dart';
import 'length_picker.dart';
import 'make_parts.dart';
import 'make_stage.dart';

/// 만들어 둔 곡으로 무엇을 할지입니다.
enum Remake { extend, remix }

/// 이 서버가 만든 곡을 더 길게 늘이거나 다른 소리로 리믹스합니다. 대기열에 넣었으면 true 입니다.
Future<bool?> showRemakeSheet(
  BuildContext context, {
  required Api api,
  required Track track,
  required Remake kind,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Palette.ground,
  clipBehavior: Clip.antiAlias,
  constraints: const BoxConstraints(maxWidth: 600),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => RemakeSheet(api: api, track: track, kind: kind),
);

class RemakeSheet extends StatefulWidget {
  const RemakeSheet({
    super.key,
    required this.api,
    required this.track,
    required this.kind,
  });

  final Api api;
  final Track track;
  final Remake kind;

  @override
  State<RemakeSheet> createState() => _RemakeSheetState();
}

class _RemakeSheetState extends State<RemakeSheet> {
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
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final id = widget.track.id;
      _extend
          ? await widget.api.extend(id, _seconds)
          : await widget.api.remix(id, idea: _idea.text.trim(), theme: _theme);
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = S.of(context).describe(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final track = widget.track;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      MakeStage(
                        id: track.id,
                        art: SleeveArt(track: track, api: widget.api),
                        color: Palette.sleeveOf(track.id),
                        title: track.title,
                        note:
                            '${_extend ? s.menuExtend : s.menuRemix} · ${formatTime(track.duration)}',
                      ),
                      const Positioned(top: 10, right: 10, child: SheetClose()),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Text(
                      _extend ? s.extendNote : s.remixNote,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: Palette.secondary,
                      ),
                    ),
                  ),
                  if (_extend && !_tooLong)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: LengthPicker(
                        seconds: _seconds,
                        min: _shortest == LengthPicker.max
                            ? LengthPicker.max - LengthPicker.step
                            : _shortest,
                        label: s.extendTo,
                        onPick: (v) => setState(() => _seconds = v),
                      ),
                    ),
                  if (!_extend) ...[
                    const SizedBox(height: 16),
                    if (_themes.isNotEmpty)
                      ThemeRail(
                        themes: _themes,
                        picked: _theme,
                        onPick: (t) =>
                            setState(() => _theme = _theme == t.id ? '' : t.id),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: MakeCard(
                        child: MakeField(
                          key: const Key('remix-idea'),
                          controller: _idea,
                          hint: s.remixHint,
                          minLines: 2,
                          maxLines: 5,
                          maxLength: 2000,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          SheetFooter(
            error: _error,
            busy: _sending,
            label: _extend ? s.extendSubmit : s.remixSubmit,
            onPressed: _canSend ? _send : null,
          ),
        ],
      ),
    );
  }
}
