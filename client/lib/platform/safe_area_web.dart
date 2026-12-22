import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

web.HTMLElement? _probe;

/// 홈 막대나 노치에 가리는 폭입니다. Flutter 웹은 이 값을 읽지 않아서, 홈 화면에 추가한 아이폰에서
/// 아래 메뉴가 홈 막대에 붙습니다. 보이지 않는 칸에 여백을 걸어 브라우저가 계산한 값을 읽습니다.
EdgeInsets browserInsets() {
  final probe = _probe ??= () {
    final e = web.document.createElement('div') as web.HTMLElement;
    e.style.cssText =
        'position:fixed;visibility:hidden;pointer-events:none;'
        'padding:env(safe-area-inset-top) env(safe-area-inset-right) '
        'env(safe-area-inset-bottom) env(safe-area-inset-left)';
    web.document.body?.append(e);
    return e;
  }();
  final s = web.window.getComputedStyle(probe);
  double px(String v) => double.tryParse(v.replaceAll('px', '')) ?? 0;
  return EdgeInsets.fromLTRB(
    px(s.paddingLeft),
    px(s.paddingTop),
    px(s.paddingRight),
    px(s.paddingBottom),
  );
}
