import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:solo/api.dart';
import 'package:solo/player/crate_row.dart';
import 'package:solo/player/turntable.dart';
import 'package:solo/player/turntable_motion.dart';
import 'package:solo/player_controller.dart';

Track _t(String id) => Track(
  id: id,
  title: 'Song $id',
  artist: 'Artist',
  source: 'suno',
  duration: 120,
  hasCover: false,
  liked: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('solo/scratch');
  late List<MethodCall> heard;
  late List<String> asked;
  late PlayerController ctl;

  setUp(() {
    heard = [];
    asked = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          heard.add(call);
          return null;
        });
    ctl = PlayerController(
      Api(
        Uri.parse('http://192.0.2.1:38550'),
        client: MockClient((r) async {
          asked.add(r.url.path);
          return http.Response.bytes(Uint8List(8), 200);
        }),
      ),
    )..queue = [_t('a'), _t('b')];
    ctl.position = const Duration(seconds: 28);
  });

  List<double> speeds() => [
    for (final c in heard)
      if (c.method == 'move') (c.arguments as Map)['speed'] as double,
  ];

  test(
    'turning the record backwards rewinds the song and plays it in reverse',
    () async {
      ctl.grab();
      ctl.turn(-.5, -2);
      await Future<void>.delayed(Duration.zero);

      expect(ctl.shownSecs, 27.5);
      expect(speeds().last, -2);
      expect(asked, contains('/api/pcm/a/2'));
      expect(asked, contains('/api/pcm/a/3'), reason: 'the edge is near');
      expect(heard.where((c) => c.method == 'chunk'), isNotEmpty);
    },
  );

  test('the record cannot be turned past the start of the song', () {
    ctl
      ..position = const Duration(milliseconds: 200)
      ..grab()
      ..turn(-3, -4);
    expect(ctl.shownSecs, 0);
    expect(speeds().last, 0, reason: 'the groove has run out');
  });

  Future<void> pump(WidgetTester t, Widget Function() child) => t.pumpWidget(
    MaterialApp(
      home: Center(
        child: Material(
          child: ListenableBuilder(listenable: ctl, builder: (_, _) => child()),
        ),
      ),
    ),
  );

  testWidgets('one full turn by hand moves the song by one groove, 1.8 s', (
    t,
  ) async {
    await pump(t, () => Turntable(ctl: ctl, onHint: (_) {}));
    final mid = t.getTopLeft(find.byType(Turntable)) + const Offset(171, 171);
    final hand = await t.startGesture(mid + const Offset(-100, 0));
    await hand.moveBy(const Offset(0, -20));
    await t.pump(const Duration(milliseconds: 16));
    final from = ctl.shownSecs;
    // 시계 방향으로 반 바퀴입니다.
    await hand.moveTo(mid + const Offset(0, -100));
    await hand.moveTo(mid + const Offset(100, 20));
    await t.pump(const Duration(milliseconds: 16));
    expect(ctl.shownSecs - from, closeTo(180 / normalSpeed, .06));
    expect(speeds().last, greaterThan(0));

    await hand.moveTo(mid + const Offset(0, -100));
    await t.pump(const Duration(milliseconds: 16));
    expect(speeds().last, lessThan(0));
    await hand.cancel();
    await t.pumpWidget(const SizedBox());
    ctl.dispose();
  });

  testWidgets('the zoomed wave places the needle within a tenth of a second', (
    t,
  ) async {
    await pump(
      t,
      () => SizedBox(
        width: 350,
        child: CrateRow(ctl: ctl, onPrev: () {}, onNext: () {}),
      ),
    );
    expect(find.byKey(const Key('fine-strip')), findsNothing);
    ctl.openFine();
    await t.pumpAndSettle();

    final hand = await t.startGesture(
      t.getCenter(find.byKey(const Key('fine-strip'))),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveBy(const Offset(4, 0));
    await t.pump();
    final from = ctl.shownSecs;
    await hand.moveBy(const Offset(-2, 0));
    await t.pump();
    expect(ctl.shownSecs - from, inInclusiveRange(.05, .1));
    await hand.cancel();
    await t.pumpWidget(const SizedBox());
    ctl.dispose();
  });
}
