import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/widgets/night_page.dart';
import 'package:solo/widgets/reveal.dart';
import 'package:solo/widgets/reveal_math.dart';
import 'package:solo/widgets/tab_swap.dart';

void main() {
  const size = Size(390, 844);
  const from = Offset(40, 800);

  /// 화면을 촘촘히 짚어 열린 자리의 비율을 셉니다.
  double open(RevealShape shape, double t, [Offset at = from]) {
    final path = revealPath(shape, size, at, t);
    var hit = 0, all = 0;
    for (var x = 3.0; x < size.width; x += 13) {
      for (var y = 3.0; y < size.height; y += 13) {
        all++;
        if (path.contains(Offset(x, y))) hit++;
      }
    }
    return hit / all;
  }

  for (final shape in RevealShape.values) {
    test('${shape.name} starts closed, keeps opening, and ends whole', () {
      expect(open(shape, 0), 0);
      expect(open(shape, .5), inExclusiveRange(.05, .999));
      var before = 0.0;
      for (var t = .1; t < 1; t += .1) {
        final now = open(shape, t);
        expect(now, greaterThanOrEqualTo(before - .02), reason: 'at $t');
        before = now;
      }
      expect(open(shape, .995), greaterThan(.95), reason: 'no jump at the end');
      expect(open(shape, .995, const Offset(-100, 90)), greaterThan(.95));
      expect(open(shape, 1), 1);
    });
  }

  test('the first is a circle, and no shape comes twice in a row', () {
    final bag = RevealBag(Random(7));
    final drawn = [for (var i = 0; i < 200; i++) bag.next()];
    expect(drawn.first, RevealShape.circle);
    for (var i = 1; i < drawn.length; i++) {
      expect(drawn[i], isNot(drawn[i - 1]), reason: 'draw $i');
    }
    expect(drawn.toSet(), hasLength(RevealShape.values.length));
  });

  testWidgets('leaving a tab halfway shows it whole underneath', (t) async {
    var settled = 0;
    Widget at(int on) => MaterialApp(
      home: Stack(
        children: [
          for (var i = 0; i < 2; i++)
            TabSwap(
              active: on == i,
              onSettled: on == i ? () => settled++ : null,
              child: Text('tab $i'),
            ),
        ],
      ),
    );
    await t.pumpWidget(at(0));
    await t.pumpWidget(at(1));
    await t.pump(const Duration(milliseconds: 100));
    expect(settled, 0);
    await t.pumpWidget(at(0));
    await t.pump();
    final reveals = t.widgetList<Reveal>(find.byType(Reveal)).toList();
    expect(reveals[1].animation.value, 1);
    await t.pumpAndSettle();
    expect(settled, 1);
  });

  testWidgets('a page opens over the last one and closes again', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openPage<void>(context, const Text('page')),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('go'), findsOneWidget, reason: 'still underneath');
    await t.pumpAndSettle();
    expect(find.text('page'), findsOneWidget);
    Navigator.of(t.element(find.text('page'))).pop();
    await t.pumpAndSettle();
    expect(find.text('page'), findsNothing);
  });
}
