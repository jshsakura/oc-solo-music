import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/widgets/night_page.dart';
import 'package:solo/widgets/reveal.dart';
import 'package:solo/widgets/reveal_math.dart';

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

  /// 전환은 사진을 찍느라 프레임 몇 장 뒤에 시작합니다.
  Future<void> halfway(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 40));
    }
  }

  RevealStageState stage(WidgetTester t) =>
      t.state<RevealStageState>(find.byType(RevealStage).first);

  testWidgets('a change shows at once underneath and the stage clears after', (
    t,
  ) async {
    var built = 0;
    late StateSetter set;
    var on = 0;
    await t.pumpWidget(
      MaterialApp(
        home: RevealStage(
          child: StatefulBuilder(
            builder: (_, s) {
              set = s;
              return _Counted(onInit: () => built++, child: Text('tab $on'));
            },
          ),
        ),
      ),
    );
    stage(t).change(() => set(() => on = 1));
    expect(stage(t).playing, isTrue);
    await halfway(t);
    expect(find.text('tab 1'), findsOneWidget);
    // 다 열리기 전에 또 바꿔도 끝까지 갑니다.
    stage(t).change(() => set(() => on = 2));
    await halfway(t);
    expect(stage(t).playing, isTrue);
    await t.pumpAndSettle();
    expect(stage(t).playing, isFalse);
    expect(find.text('tab 2'), findsOneWidget);
    expect(built, 1, reason: 'the screen keeps its state');
  });

  testWidgets('with less motion the change is instant', (t) async {
    var done = false;
    await t.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: RevealStage(child: Text('page')),
        ),
      ),
    );
    stage(t).change(() => done = true);
    expect((done, stage(t).playing), (true, false));
  });

  testWidgets('a page opens and closes through the stage', (t) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => RevealStage(child: child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openPage<void>(context, const Text('page')),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await halfway(t);
    expect(stage(t).playing, isTrue);
    await t.pumpAndSettle();
    expect((stage(t).playing, find.text('page').evaluate().length), (false, 1));
    Navigator.of(t.element(find.text('page'))).pop();
    await halfway(t);
    expect(stage(t).playing, isTrue);
    await t.pumpAndSettle();
    expect((stage(t).playing, find.text('page').evaluate().length), (false, 0));
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.onInit, required this.child});
  final VoidCallback onInit;
  final Widget child;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
