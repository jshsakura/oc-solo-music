import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/add/add_screen.dart';
import 'package:solo/add/deck.dart';
import 'package:solo/api.dart';
import 'package:solo/library_screen.dart'; // privacy-ok: 패키지 경로

/// 만들기 요청을 서버로 보내지 않고 받아 둡니다.
class _MakeApi extends Api {
  _MakeApi() : super(Uri.parse('http://192.0.2.1:38550'));

  final sent = <Map<String, Object>>[];

  @override
  Future<void> make({
    String idea = '',
    String theme = '',
    int count = 1,
    String lyrics = '',
    bool? instrumental,
  }) async {
    sent.add({
      'idea': idea,
      'theme': theme,
      'count': count,
      'lyrics': lyrics,
      'instrumental': ?instrumental,
    });
  }

  @override
  Future<List<MakeTheme>> themes() async => const [
    MakeTheme(id: 'game-battle', name: 'Game battle', instrumental: true),
    MakeTheme(id: 'cafe', name: 'Cafe'),
  ];
}

Job making({String detail = 'Making the song'}) => Job.fromJson({
  'id': 'm1',
  'kind': 'make',
  'status': 'making',
  'title': 'Rainy Afternoon',
  'detail': detail,
  'progress': 0.4,
});

void main() {
  test('a song being made counts as running and active', () {
    final job = making();

    expect(job.isRunning, isTrue);
    expect(job.isActive, isTrue);
    expect(job.isMake, isTrue);
  });

  testWidgets('deck shows the making stage instead of recording time', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Deck(
            api: Api(Uri.parse('http://192.0.2.1:38550')),
            job: making(),
            waiting: 0,
            onCancel: () {},
          ),
        ),
      ),
    );

    expect(find.text('Making 40%'), findsOneWidget);
    expect(find.text('Making the song'), findsOneWidget);
    expect(find.textContaining('Recording'), findsNothing);
  });

  testWidgets('sheet sends the idea and drops lyrics for an instrumental', (
    tester,
  ) async {
    final api = _MakeApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MakeSheet(api: api)),
      ),
    );

    final send = find.byKey(const Key('make-send'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('make-idea')), ' lo-fi rain ');
    await tester.enterText(find.byKey(const Key('make-lyrics')), 'la la');
    await tester.tap(find.byKey(const Key('make-instrumental')));
    await tester.pump();
    await tester.tap(send);
    await tester.pump();

    expect(api.sent, [
      {
        'idea': 'lo-fi rain',
        'theme': '',
        'count': 1,
        'lyrics': '',
        'instrumental': true,
      },
    ]);
  });

  testWidgets('a theme alone can be sent, as several different songs', (
    tester,
  ) async {
    final api = _MakeApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MakeSheet(api: api)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('make-theme-game-battle')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('make-count-3')));
    await tester.tap(find.byKey(const Key('make-count-3')));
    await tester.pump();

    expect(find.text('Make 3 songs'), findsOneWidget);
    expect(find.byKey(const Key('make-lyrics')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('make-send')));
    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pump();

    expect(api.sent, [
      {
        'idea': '',
        'theme': 'game-battle',
        'count': 3,
        'lyrics': '',
        'instrumental': true,
      },
    ]);
  });

  group('library crates', () {
    Track song(String id, String source) => Track(
      id: id,
      title: 'Song $id',
      artist: 'Artist',
      source: source,
      duration: 120,
      hasCover: false,
      liked: false,
    );

    Future<void> show(WidgetTester tester, List<Track> tracks) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LibraryScreen(
              api: _MakeApi(),
              tracks: tracks,
              loading: false,
              error: null,
              onRetry: () {},
              currentId: null,
              onPlay: (_, _) {},
              onMenu: (_, _) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the made crate stays hidden until a made song exists', (
      tester,
    ) async {
      await show(tester, [song('a', 'suno')]);
      expect(find.text('Made'), findsNothing);
    });

    testWidgets('the made crate fits a narrow phone and filters made songs', (
      tester,
    ) async {
      await show(tester, [song('a', 'suno'), song('b', 'ace')]);
      await tester.ensureVisible(find.text('Made'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Made'));
      await tester.pumpAndSettle();
      expect(find.text('Song b'), findsOneWidget);
      expect(find.text('Song a'), findsNothing);
    });
  });

  test('the make check asks again when the first answer is 401', () async {
    var asked = 0;
    final api = Api(
      Uri.parse('http://192.0.2.1:38550'),
      client: MockClient((_) async {
        asked++;
        return asked == 1
            ? http.Response('', 401)
            : http.Response('{"make": true}', 200);
      }),
    );

    expect(await api.canMake(wait: Duration.zero), isTrue);
    expect(asked, 2);
  });
}
