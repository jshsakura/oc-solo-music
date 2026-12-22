import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/api.dart';
import 'package:solo/song/song_page.dart'; // privacy-ok: 패키지 경로

class _ShareApi extends Api {
  _ShareApi() : super(Uri.parse('http://192.0.2.1:38550'));

  final calls = <String>[];

  @override
  Future<TrackInfo> info(String id) async => const TrackInfo();

  @override
  Future<String> share(String id) async {
    calls.add('share $id');
    return 'https://solo.example.com/s/tok';
  }

  @override
  Future<void> unshare(String id) async => calls.add('unshare $id');
}

void main() {
  Future<_ShareApi> open(WidgetTester t, {required bool shared}) async {
    final api = _ShareApi();
    final track = Track(
      id: 'a',
      title: 'Song a',
      artist: 'Artist',
      source: 'ace',
      duration: 60,
      hasCover: false,
      liked: false,
      shared: shared,
    );
    await t.pumpWidget(
      MaterialApp(
        home: SongPage(
          api: api,
          track: track,
          onLike: () async => true,
          onShareChanged: () => api.calls.add('changed'),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('song-share')));
    await t.pumpAndSettle();
    return api;
  }

  testWidgets(
    'nothing is public until the link is asked for, and it can stop',
    (t) async {
      final api = await open(t, shared: false);
      expect(api.calls, isEmpty);

      await t.tap(find.byKey(const Key('share-on')));
      await t.pumpAndSettle();
      expect(find.text('https://solo.example.com/s/tok'), findsOneWidget);

      await t.tap(find.byKey(const Key('share-off')));
      await t.pumpAndSettle();
      expect(api.calls, ['share a', 'changed', 'unshare a', 'changed']);
      expect(find.byKey(const Key('share-on')), findsOneWidget);
    },
  );

  testWidgets('a song already shared shows its link right away', (t) async {
    await open(t, shared: true);
    expect(find.byKey(const Key('share-copy')), findsOneWidget);
  });
}
