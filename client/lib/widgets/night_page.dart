import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../theme.dart';
import 'motion.dart';

/// 사진이 주인공인 어두운 페이지의 색입니다. 만들기와 곡 화면이 같이 씁니다.
abstract final class Night {
  static const ground = Color(0xFF131316);
  static const raised = Color(0xFF232328);
  static const line = Color(0xFF34343A);
  static const text = Color(0xFFF6F4EF);
  static const dim = Color(0xFFB0AFB6);
  static const bad = Color(0xFFFF8F84);
}

/// 화면을 통째로 쓰는 페이지로 넘어갑니다. 아래에서 덮는 창이 아니라 다음 화면입니다.
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (context, open, _, child) {
          if (reducedMotion(context)) return child;
          final eased = CurvedAnimation(
            parent: open,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(.12, 0),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      ),
    );

/// 사진이 화면 끝까지 차고, 그 아래로 내용이 이어지는 페이지입니다.
/// 넓은 화면에서는 사진이 왼쪽에 서고 내용만 오른쪽에서 움직입니다.
class NightPage extends StatefulWidget {
  const NightPage({
    super.key,
    required this.artId,
    required this.art,
    required this.title,
    required this.children,
    this.note = '',
    this.footer,
    this.onSwipe,
  });

  /// 바뀌면 새 사진으로 번지듯 넘어갑니다.
  final String artId;
  final Widget art;
  final String title, note;
  final List<Widget> children;
  final Widget? footer;

  /// 사진을 옆으로 넘기면 1(다음)이나 -1(이전)을 줍니다.
  final ValueChanged<int>? onSwipe;

  @override
  State<NightPage> createState() => _NightPageState();
}

class _NightPageState extends State<NightPage> {
  static const _wideFrom = 860.0;
  static const _column = 620.0;

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static double _photoHeight(BoxConstraints box) =>
      min(box.maxWidth, max(box.maxHeight * .46, 220));

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Night.ground,
      body: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            Positioned.fill(
              child: box.maxWidth >= _wideFrom ? _wide(box) : _narrow(box),
            ),
            if (box.maxWidth < _wideFrom)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _TopBar(
                  scroll: _scroll,
                  title: widget.title,
                  // 사진 위의 큰 제목이 막대 밑으로 들어갈 때쯤 막대가 나타납니다.
                  from: _photoHeight(box) - 130,
                ),
              ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              child: const _Back(),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _narrow(BoxConstraints box) => Column(
    children: [
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: _photoHeight(box),
                child: _Photo(page: widget),
              ),
              _body(),
            ],
          ),
        ),
      ),
      ?_foot(),
    ],
  );

  Widget _wide(BoxConstraints box) => Row(
    children: [
      SizedBox(
        width: min(box.maxWidth * .46, box.maxHeight),
        height: double.infinity,
        child: _Photo(page: widget),
      ),
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 40),
                child: _body(),
              ),
            ),
            ?_foot(),
          ],
        ),
      ),
    ],
  );

  Widget _body() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _column),
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.children,
        ),
      ),
    ),
  );

  Widget? _foot() => widget.footer == null
      ? null
      : Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _column),
            child: widget.footer,
          ),
        );
}

/// 사진이 밀려 올라간 뒤에만 나타나는 위쪽 막대입니다. 내용이 뒤로 가기 단추와 겹치지 않게 합니다.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.scroll,
    required this.title,
    required this.from,
  });

  final ScrollController scroll;
  final String title;
  final double from;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ListenableBuilder(
      listenable: scroll,
      builder: (context, child) {
        final at = scroll.hasClients ? scroll.offset : 0.0;
        final shown = ((at - from) / 40).clamp(0.0, 1.0);
        return IgnorePointer(
          child: ExcludeSemantics(
            child: Opacity(opacity: shown, child: child),
          ),
        );
      },
      child: Container(
        height: top + 62,
        padding: EdgeInsets.fromLTRB(72, top, 20, 0),
        alignment: Alignment.centerLeft,
        decoration: const BoxDecoration(
          color: Night.ground,
          border: Border(bottom: BorderSide(color: Night.line)),
        ),
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Night.text,
          ),
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.page});

  final NightPage page;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragEnd: page.onSwipe == null
        ? null
        : (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() > 120) page.onSwipe!(v < 0 ? 1 : -1);
          },
    child: Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: Duration(milliseconds: reducedMotion(context) ? 0 : 480),
          layoutBuilder: (now, before) =>
              Stack(fit: StackFit.expand, children: [...before, ?now]),
          child: KeyedSubtree(key: ValueKey(page.artId), child: page.art),
        ),
        // 사진 아래쪽이 바탕으로 녹아들어 제목이 어떤 사진 위에서도 읽힙니다.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .22, .5, .82, 1],
              colors: [
                Color(0x59131316),
                Color(0x00131316),
                Color(0x26131316),
                Color(0xD9131316),
                Night.ground,
              ],
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                page.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 32,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                  color: Night.text,
                ),
              ),
              if (page.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    page.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, color: Night.dim),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Back extends StatelessWidget {
  const _Back();

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('page-back'),
    tooltip: S.of(context).makeClose,
    style: IconButton.styleFrom(
      backgroundColor: const Color(0x73131316),
      minimumSize: const Size.square(46),
    ),
    onPressed: () => Navigator.of(context).maybePop(),
    icon: const Icon(Icons.arrow_back_rounded, color: Night.text),
  );
}

/// 어두운 페이지의 큰 노란 단추입니다. 실패하면 바로 위에 까닭을 적습니다.
class NightButton extends StatelessWidget {
  const NightButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.error,
  });

  final String label;
  final String? error;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            error!,
            style: const TextStyle(fontSize: 14, color: Night.bad),
          ),
        ),
      FilledButton(
        key: const Key('make-send'),
        style: FilledButton.styleFrom(
          backgroundColor: Palette.butter,
          foregroundColor: Palette.ink,
          disabledBackgroundColor: Night.raised,
          disabledForegroundColor: Night.dim,
          minimumSize: const Size.fromHeight(58),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        onPressed: onPressed,
        child: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Night.text,
                ),
              )
            : Text(label),
      ),
    ],
  );
}
