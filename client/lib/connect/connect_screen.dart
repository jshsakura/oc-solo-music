import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'pair_dialog.dart';

/// 연결 탭입니다. 붙어 있는 서버, 공유 중인 곡, 짝지은 기기, 앱 받기를 한곳에서 다룹니다.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({
    super.key,
    required this.api,
    this.songs = 0,
    this.onShareChanged,
    this.onChangeServer,
  });

  final Api api;

  /// 보관함의 곡 수입니다. 연결 상태 옆에 보여 줍니다.
  final int songs;

  /// 여기서 공유를 껐을 때 부릅니다.
  final VoidCallback? onShareChanged;

  /// 앱에서만 있습니다. 기억한 서버를 지우고 처음 화면으로 돌아갑니다.
  final VoidCallback? onChangeServer;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  Me? _me;
  List<Device>? _devices;
  List<ShareLink>? _shares;
  String? _copied;
  AppBuild? _android;

  /// 처음 계정과 기기 목록을 물어본 답이 왔는지입니다.
  bool _loaded = false;

  bool _shown = false;

  /// 탭을 다시 열 때마다 새로 받습니다. 그사이 다른 화면에서 공유했거나 기기가 붙었을 수 있습니다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && !_shown) unawaited(_load());
    _shown = shown;
  }

  Future<T?> _try<T>(Future<T> f) async {
    try {
      return await f;
    } on Exception {
      return null;
    }
  }

  Future<void> _load() async {
    final api = widget.api;
    final me = await _try(api.me());
    final results = await Future.wait([
      if (me?.owner ?? false) _try(api.devices()) else Future.value(null),
      kIsWeb ? _try(api.androidBuild()) : Future.value(null),
      if (me != null) _try(api.shares()) else Future.value(null),
    ]);
    if (!mounted) return;
    setState(() {
      _me = me;
      _devices = results[0] as List<Device>?;
      _android = results[1] as AppBuild?;
      _shares = results[2] as List<ShareLink>?;
      _loaded = true;
    });
  }

  Future<void> _pair() async {
    final paired = await showPairDialog(context, widget.api);
    if (paired) await _load();
  }

  Future<void> _copy(ShareLink link) async {
    try {
      await Clipboard.setData(ClipboardData(text: link.url));
    } on PlatformException {
      return; // 브라우저가 막으면 곡 화면의 공유에서 주소를 직접 고를 수 있습니다.
    }
    if (mounted) setState(() => _copied = link.id);
  }

  Future<void> _stopSharing(ShareLink link) async {
    await _try(widget.api.unshare(link.id));
    widget.onShareChanged?.call();
    await _load();
  }

  Future<void> _remove(Device d) async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Palette.surface,
        content: Text(s.deviceRemoveAsk(d.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: Palette.secondary),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Palette.bad,
              foregroundColor: Palette.deep,
            ),
            child: Text(s.deviceRemove),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _try(widget.api.removeDevice(d.id));
    await _load();
  }

  String _seen(S s, DateTime? at) {
    if (at == null) return s.seenAgo(s.justNow);
    final d = DateTime.now().difference(at);
    final when = d.inMinutes < 1
        ? s.justNow
        : d.inHours < 1
        ? s.minutesAgo(d.inMinutes)
        : d.inDays < 1
        ? s.hoursAgo(d.inHours)
        : s.daysAgo(d.inDays);
    return s.seenAgo(when);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final me = _me;
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _load,
            color: Palette.ink,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Text(
                  s.tabConnect,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                LoadSwitch(
                  loading: !_loaded,
                  skeleton: const _ConnectSkeleton(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),
                      _Group(
                        children: [
                          _Row(
                            key: const Key('server-state'),
                            icon: me == null
                                ? Icons.cloud_off_rounded
                                : Icons.cloud_done_rounded,
                            color: me == null ? Palette.bad : Palette.good,
                            title: me == null ? s.serverOff : s.serverOk,
                            sub: [
                              [
                                widget.api.base.host,
                                if (me != null) s.serverSongs(widget.songs),
                              ].join(' · '),
                              if (me != null && me.email.isNotEmpty)
                                s.signedInAs(me.email),
                            ].join('\n'),
                            trailing: me == null
                                ? _IconButton(
                                    icon: Icons.refresh_rounded,
                                    label: s.reload,
                                    onTap: _load,
                                  )
                                : widget.onChangeServer == null
                                ? null
                                : _IconButton(
                                    icon: Icons.swap_horiz_rounded,
                                    label: s.serverChange,
                                    onTap: widget.onChangeServer!,
                                  ),
                          ),
                        ],
                      ),
                      if (_shares != null) ...[
                        _Header(s.sharesTitle),
                        _Group(
                          children: [
                            if (_shares!.isEmpty)
                              _Row(
                                icon: Icons.link_off_rounded,
                                title: s.sharesNone,
                              ),
                            for (final link in _shares!)
                              _Row(
                                key: Key('shared-${link.id}'),
                                icon: Icons.link_rounded,
                                title: link.title,
                                sub: s.shareLeft(link.left),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _IconButton(
                                      icon: _copied == link.id
                                          ? Icons.check_rounded
                                          : Icons.copy_rounded,
                                      label: s.shareCopy,
                                      onTap: () => _copy(link),
                                    ),
                                    const SizedBox(width: 8),
                                    _IconButton(
                                      key: Key('shared-off-${link.id}'),
                                      icon: Icons.link_off_rounded,
                                      label: s.shareOff,
                                      onTap: () => _stopSharing(link),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (_devices != null) ...[
                        _Header(s.devicesTitle),
                        _Group(
                          children: [
                            if (_devices!.isEmpty)
                              _Row(
                                icon: Icons.devices_other_rounded,
                                title: s.devicesNone,
                              ),
                            for (final d in _devices!)
                              _Row(
                                icon: _deviceIcon(d.platform),
                                title: d.name,
                                sub: _seen(s, d.lastSeen),
                                trailing: _IconButton(
                                  icon: Icons.link_off_rounded,
                                  label: s.deviceRemove,
                                  onTap: () => _remove(d),
                                ),
                              ),
                            _Row(
                              icon: Icons.qr_code_2_rounded,
                              title: s.deviceAdd,
                              sub: s.pairCardNote,
                              trailing: _IconButton(
                                key: const Key('pair-open'),
                                icon: Icons.add_rounded,
                                label: s.deviceAdd,
                                onTap: _pair,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_android != null) ...[
                        _Header(s.appSection),
                        _Group(
                          children: [
                            _Row(
                              icon: Icons.android_rounded,
                              title: s.androidApp,
                              sub: [
                                s.androidAppNote,
                                if (_android!.version.isNotEmpty)
                                  s.androidBuild(
                                    _android!.version,
                                    _android!.sizeLabel,
                                  ),
                              ].join('\n'),
                              trailing: _IconButton(
                                icon: Icons.download_rounded,
                                label: s.androidGet,
                                filled: true,
                                onTap: () => launchUrl(
                                  widget.api.apkUri,
                                  webOnlyWindowName: '_self',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  s.ownMusicNote,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: Palette.faint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _deviceIcon(String platform) => switch (platform) {
    'android' || 'iOS' => Icons.smartphone_rounded,
    'macOS' || 'windows' || 'linux' => Icons.laptop_rounded,
    _ => Icons.devices_other_rounded,
  };
}

/// 계정과 기기 목록을 처음 받는 동안의 자리입니다. 연결 상태와 묶음 하나를 같은 모양으로 둡니다.
class _ConnectSkeleton extends StatelessWidget {
  const _ConnectSkeleton();

  static Widget _box(List<Widget> rows) => Container(
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Palette.line),
    ),
    child: Column(children: rows),
  );

  static Widget _row(double title, double sub) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
    child: Row(
      children: [
        const Bone(width: 48, height: 48, radius: 16),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextBone(style: const TextStyle(fontSize: 16), width: title),
              TextBone(style: const TextStyle(fontSize: 14), width: sub),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const Bone(width: 44, height: 44, circle: true),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Skeleton(
    key: const Key('connect-skeleton'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        _box([_row(170, 200)]),
        const Padding(
          padding: EdgeInsets.fromLTRB(0, 28, 0, 10),
          child: TextBone(
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            width: 60,
          ),
        ),
        _box([_row(150, 70)]),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Appear(
    index: 0,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 0, 10),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  // 묶음이 떠오르고, 그 안의 줄이 한 줄씩 뒤따라 들어옵니다.
  @override
  Widget build(BuildContext context) => Appear(
    index: 1,
    child: Container(
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Palette.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Palette.sunk),
            Appear(index: i + 2, rise: 8, child: children[i]),
          ],
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.title,
    this.sub = '',
    this.color = Palette.ink,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String sub;
  final Color color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Palette.sunk,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, size: 22, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (sub.isNotEmpty)
                Text(
                  sub,
                  style: const TextStyle(fontSize: 14, color: Palette.faint),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    ),
  );
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: Pressable(
        scale: .86,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? Palette.butter : Palette.sunk,
          ),
          child: Icon(
            icon,
            size: 20,
            color: filled ? Palette.deep : Palette.ink,
          ),
        ),
      ),
    ),
  );
}
