import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solo/add/add_screen.dart';
import 'package:solo/add/jobs_watch.dart';
import 'package:solo/add/deck.dart';
import 'package:solo/api.dart';
import 'package:solo/make/make_draft.dart';
import 'package:solo/make/make_page.dart';
import 'package:solo/song/remake_panel.dart';
import 'package:solo/library_screen.dart'; // privacy-ok: 패키지 경로

/// 만들기 요청을 서버로 보내지 않고 받아 둡니다.
class _MakeApi extends Api {
  _MakeApi() : super(Uri.parse('http://192.0.2.1:38550'));

  final sent = <Map<String, Object>>[];
  var shelf = const PromptShelf();
  final removed = <String>[];
  var warmed = 0;

  @override
  Future<PromptShelf> prompts() async => shelf;

  @override
  Future<Snippet> addSnippet(String text) async =>
      Snippet(id: 'new', text: text);

  @override
  Future<void> removeSnippet(String id) async => removed.add(id);

  @override
  Future<void> forgetPrompt(String id) async => removed.add(id);

  @override
  Future<bool> canMake({
    int tries = 3,
    Duration wait = const Duration(milliseconds: 1500),
  }) async => true;

  @override
  Future<void> make({
    String idea = '',
    String theme = '',
    int count = 1,
    String lyrics = '',
    bool? instrumental,
    int seconds = 0,
  }) async {
    sent.add({
      'idea': idea,
      'theme': theme,
      'count': count,
      'lyrics': lyrics,
      'instrumental': ?instrumental,
      if (seconds > 0) 'seconds': seconds,
    });
  }

  @override
  Future<void> warmUp() async => warmed++;

  @override
  Future<void> extend(String id, int seconds) async =>
      sent.add({'extend': id, 'seconds': seconds});

  @override
  Future<void> remix(String id, {String idea = '', String theme = ''}) async =>
      sent.add({'remix': id, 'idea': idea, 'theme': theme});

  @override
  Future<List<MakeTheme>> themes() async => const [
    MakeTheme(id: 'game-battle', name: 'Game battle', instrumental: true),
    MakeTheme(id: 'cafe', name: 'Cafe'),
  ];
}

Job making({
  String detail = 'Making the song',
  String stage = 'sounding',
  double heard = 48,
}) => Job.fromJson({
  'id': 'm1',
  'kind': 'make',
  'status': 'making',
  'title': 'Rainy Afternoon',
  'detail': detail,
  'progress': 0.4,
  'stage': stage,
  'heard': heard,
  'duration': 120,
});

/// 만들기 창은 재킷의 판이 계속 돌아 pumpAndSettle 이 끝나지 않으므로 움직임을 끄고 봅니다.
Future<void> openSheet(
  WidgetTester tester,
  Api api, {
  MakeDraft draft = MakeDraft.empty,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: true),
        child: MakePage(api: api, draft: draft),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

String ideaOf(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('make-idea')),
        matching: find.byType(TextField),
      ),
    )
    .controller!
    .text;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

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

    expect(find.text('Making the sound 40%'), findsOneWidget);
    expect(find.text('0:48 / 2:00'), findsOneWidget);
    expect(find.textContaining('Recording'), findsNothing);
  });

  testWidgets('preparing the model shows no percentage and nothing to hear', (
    tester,
  ) async {
    Job? heard;
    Future<void> deck(Job job) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Deck(
            api: Api(Uri.parse('http://192.0.2.1:38550')),
            job: job,
            waiting: 0,
            onCancel: () {},
            onHear: () => heard = job,
          ),
        ),
      ),
    );

    await deck(making(stage: 'preparing', heard: 0));
    expect(find.text('Getting the music model ready'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.byKey(const Key('job-hear')), findsNothing);

    await deck(making());
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('job-hear')));
    expect(heard?.liveTrack.id, 'ace-m1');
  });

  testWidgets(
    'a chosen length is sent, and opening the sheet warms the model',
    (tester) async {
      final api = _MakeApi();
      await openSheet(
        tester,
        api,
        draft: const MakeDraft(MakePrompt(idea: 'rain', seconds: 300)),
      );
      expect(find.textContaining('5 min'), findsWidgets);
      await tester.tap(find.byKey(const Key('make-send')));
      await tester.pump();

      expect(api.warmed, 1);
      expect(api.sent.single['seconds'], 300);
    },
  );

  testWidgets('a made song can be made longer or remixed', (tester) async {
    const track = Track(
      id: 'ace-x',
      title: 'Rain',
      artist: 'Solo',
      source: 'ace',
      duration: 163,
      hasCover: false,
      liked: false,
    );
    final api = _MakeApi();
    Future<void> open(Remake kind) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: RemakePanel(
                api: api,
                track: track,
                kind: kind,
                onQueued: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open(Remake.extend);
    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pump();
    await open(Remake.remix);
    await tester.tap(find.byKey(const Key('make-send')));
    expect(api.sent, hasLength(1), reason: 'a remix needs a direction');
    await press(tester, 'make-theme-cafe');
    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pump();

    expect(api.sent, [
      {'extend': 'ace-x', 'seconds': 240},
      {'remix': 'ace-x', 'idea': '', 'theme': 'cafe'},
    ]);
  });

  testWidgets('sheet sends the idea and drops lyrics for an instrumental', (
    tester,
  ) async {
    final api = _MakeApi();
    await openSheet(tester, api);
    final send = find.byKey(const Key('make-send'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.enterText(find.byKey(const Key('make-idea')), ' lo-fi rain ');
    await press(tester, 'make-vocals-own');
    await tester.enterText(find.byKey(const Key('make-lyrics')), 'la la');
    await press(tester, 'make-vocals-none');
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
    await openSheet(tester, api);
    await press(tester, 'make-theme-game-battle');
    await press(tester, 'make-count-3');

    expect(find.text('Make 3 songs'), findsOneWidget);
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

  testWidgets('own lyrics are sent for one song and survive a theme change', (
    tester,
  ) async {
    final api = _MakeApi();
    await openSheet(tester, api);
    await press(tester, 'make-count-3');
    await press(tester, 'make-vocals-own');
    await tester.enterText(find.byKey(const Key('make-lyrics')), 'my words');
    await press(tester, 'make-theme-game-battle');
    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pump();

    expect(api.sent.single['lyrics'], 'my words');
    expect(api.sent.single['count'], 1);
    expect(api.sent.single['instrumental'], false);
  });

  testWidgets('a recent prompt fills the whole sheet and can be forgotten', (
    tester,
  ) async {
    final api = _MakeApi()
      ..shelf = const PromptShelf(
        recent: [
          MakePrompt(id: 'p1', idea: 'rain', lyrics: 'drip', theme: 'cafe'),
        ],
      );
    await openSheet(tester, api);
    await press(tester, 'recent-p1');
    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pump();
    expect(api.sent.single, {
      'idea': 'rain',
      'theme': 'cafe',
      'count': 1,
      'lyrics': 'drip',
      'instrumental': false,
    });

    await openSheet(tester, api);
    await press(tester, 'recent-forget-p1');
    expect(api.removed, ['p1']);
    expect(find.byKey(const Key('recent-p1')), findsNothing);
  });

  testWidgets('snippets go in and out of the idea, and can be saved', (
    tester,
  ) async {
    final api = _MakeApi()
      ..shelf = const PromptShelf(
        snippets: [Snippet(id: 's1', text: 'soft piano')],
      );
    await openSheet(tester, api);
    await tester.enterText(find.byKey(const Key('make-idea')), 'rain');
    await press(tester, 'snippet-soft piano');
    expect(ideaOf(tester), 'rain, soft piano');
    await press(tester, 'snippet-soft piano');
    expect(ideaOf(tester), 'rain');

    await press(tester, 'snippet-add');
    await tester.enterText(find.byKey(const Key('snippet-text')), '80s synths');
    await press(tester, 'snippet-save');
    expect(find.byKey(const Key('snippet-80s synths')), findsOneWidget);

    await press(tester, 'snippet-edit');
    await press(tester, 'snippet-remove-s1');
    expect(api.removed, ['s1']);
  });

  testWidgets('what was typed is kept until the song is queued', (
    tester,
  ) async {
    final api = _MakeApi();
    await openSheet(tester, api);
    await tester.enterText(find.byKey(const Key('make-idea')), 'half typed');
    await press(tester, 'make-count-2');
    final kept = await MakeDraft.load();
    expect((kept.prompt.idea, kept.count), ('half typed', 2));

    await tester.tap(find.byKey(const Key('make-send')));
    await tester.pumpAndSettle();
    expect((await MakeDraft.load()).prompt.idea, '');
  });

  testWidgets('the sheet fits a 320 wide phone', (tester) async {
    await openSheet(tester, _MakeApi(), size: const Size(320, 560));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a finished song opens the sheet with what was asked', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _MakeApi();
    final watch = JobsWatch(api, onFinished: () {})
      ..loaded = true
      ..jobs = [
        Job.fromJson({
          'id': 'j1',
          'kind': 'make',
          'status': 'done',
          'title': 'Song',
          'request': {'idea': 'rain again', 'theme': 'cafe'},
        }),
        Job.fromJson({'id': 'j2', 'kind': 'make', 'status': 'done'}),
      ];
    addTearDown(watch.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 1600),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: AddScreen(api: api, watch: watch),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('job-remake-j2')), findsNothing);
    await tester.tap(find.byKey(const Key('job-remake-j1')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(ideaOf(tester), 'rain again');
    await tester.pumpWidget(const SizedBox());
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
