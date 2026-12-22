import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:solo/api.dart';
import 'package:solo/song/song_page.dart'; // privacy-ok: 패키지 경로

const _track = Track(
  id: 'a',
  title: 'Song a',
  artist: 'Artist',
  source: 'suno',
  duration: 125,
  hasCover: false,
  liked: false,
);

class _FakeApi extends Api {
  _FakeApi(this.result) : super(Uri.parse('http://192.0.2.1:38550'));

  final Future<TrackInfo> Function() result;

  @override
  Future<TrackInfo> info(String id) => result();
}

void main() {
  late List<String> clipboard;

  setUp(() {
    clipboard = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  Future<void> open(WidgetTester t, Api api) async {
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: SongPage(
          api: api,
          track: _track,
          onLike: () async => true,
          onShareChanged: () {},
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('short genres, tempo and sound quality read at a glance', (
    t,
  ) async {
    final style = 'Warm city pop with a long story. ' * 12;
    await open(
      t,
      _FakeApi(
        () async => TrackInfo(
          genre: style,
          genres: const ['City Pop', 'Funk'],
          lyrics: '[Verse 1]\nHello',
          bpm: 104,
          key: 'B♭ minor',
          format: 'MP3',
          bitrate: 320,
          sampleRate: 44100,
          size: 9200000,
        ),
      ),
    );
    for (final text in [
      'City Pop',
      '104 BPM',
      'B♭ minor',
      'MP3 · 320 kbps · 44.1 kHz',
      '9.2 MB',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('[Verse 1]'), findsNothing);
    expect(find.text(style), findsNothing, reason: 'folded');
    await t.tap(find.text('Show more'));
    await t.pump();
    expect(find.text(style), findsOneWidget);
  });

  testWidgets('a suno song shows its style and lyrics, each copyable', (
    t,
  ) async {
    await open(
      t,
      _FakeApi(
        () async => const TrackInfo(
          genre: 'dream pop, female vocals',
          lyrics: '[Verse]\nhello',
          duration: 125,
          sunoUrl: 'https://suno.com/song/x',
          sunoModel: 'chirp-v5',
        ),
      ),
    );

    expect(find.text('Style'), findsOneWidget);
    expect(find.text('chirp-v5'), findsOneWidget);
    expect(find.text('2:05'), findsOneWidget);
    expect(find.text('Open in Suno'), findsOneWidget);

    await t.ensureVisible(find.text('Copy').first);
    await t.tap(find.text('Copy').first);
    await t.pump();
    expect(find.text('Copied'), findsOneWidget);
    await t.ensureVisible(find.text('Copy'));
    await t.tap(find.text('Copy'));
    await t.pump();
    expect(clipboard, ['dream pop, female vocals', '[Verse]\nhello']);
    expect(find.text('Copied'), findsNWidgets(2));

    await t.pump(const Duration(seconds: 3));
    expect(find.text('Copied'), findsNothing);
  });

  testWidgets('a song from elsewhere calls it genre and has no suno link', (
    t,
  ) async {
    await open(
      t,
      _FakeApi(() async => const TrackInfo(genre: 'folk', album: 'Home')),
    );

    expect(find.text('Genre'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Open in Suno'), findsNothing);
  });

  testWidgets('a link that is not suno gets no open button', (t) async {
    await open(
      t,
      _FakeApi(
        () async => const TrackInfo(
          genre: 'folk',
          sunoUrl: 'https://example.com/song/x',
        ),
      ),
    );
    expect(find.text('Open in Suno'), findsNothing);
    expect(find.text('Genre'), findsOneWidget);
  });

  testWidgets('a file with no info says so', (t) async {
    await open(t, _FakeApi(() async => const TrackInfo()));
    expect(find.text('This file has no song info'), findsOneWidget);
  });

  testWidgets('a failed request says it could not load', (t) async {
    await open(t, _FakeApi(() => Future.error(ApiException(ApiFail.info))));
    expect(find.textContaining('Could not load song info'), findsOneWidget);
  });

  testWidgets('the app asks for a ticket to download, and says when it fails', (
    t,
  ) async {
    final asked = <String>[];
    final api = _TicketApi(asked);
    await open(t, api);
    await t.tap(find.byKey(const Key('info-download')));
    await t.pumpAndSettle();
    expect(asked, ['a']);
    expect(find.text('Could not download the file'), findsOneWidget);
  });

  test('the ticket is asked for that song and put in its address', () async {
    final asked = <String>[];
    final api = Api(
      Uri.parse('http://192.0.2.1:38550'),
      client: MockClient((r) async {
        asked.add('${r.method} ${r.url.path}');
        return http.Response('{"ticket": "tk"}', 200);
      }),
    );
    final uri = await api.ticketedDownload('ace-1');
    expect(asked, ['POST /api/download/ace-1/ticket']);
    expect(uri.path, '/api/download/ace-1');
    expect(uri.queryParameters, {'ticket': 'tk'});
  });

  testWidgets('deleting the file asks first, and cancel keeps the song', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SongExit? exit;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => exit = await Navigator.of(context).push(
              MaterialPageRoute<SongExit>(
                builder: (_) => SongPage(
                  api: _FakeApi(() async => const TrackInfo()),
                  track: _track,
                  onLike: () async => true,
                  onShareChanged: () {},
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final erase = find.byKey(const Key('song-erase'));
    await t.scrollUntilVisible(
      erase,
      200,
      scrollable: find.byType(Scrollable).first,
    );

    await t.tap(erase);
    await t.pumpAndSettle();
    expect(exit, isNull);
    await t.tap(find.byKey(const Key('song-erase-no')));
    await t.pumpAndSettle();
    expect(exit, isNull);

    await t.tap(erase);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('song-erase-yes')));
    await t.pumpAndSettle();
    expect(exit, SongExit.erase);
  });
}

class _TicketApi extends _FakeApi {
  _TicketApi(this.asked) : super(() async => throw ApiException(ApiFail.info));

  final List<String> asked;

  @override
  Future<Uri> ticketedDownload(String id) async {
    asked.add(id);
    throw ApiException(ApiFail.download);
  }
}
