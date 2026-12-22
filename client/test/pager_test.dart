import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/api.dart';
import 'package:solo/library_screen.dart';
import 'package:solo/widgets/pager.dart';

void main() {
  test('a page past the end falls back to the last page', () {
    final last = PageSlice(List.generate(13, (i) => i), 9, 6);
    expect((last.pages, last.page, last.start), (3, 2, 12));
    expect(last.items, [12]);
    expect(PageSlice(<int>[], 0, 6).pages, 1);
  });

  testWidgets('the library turns pages and still plays the whole crate', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    (int, int)? played;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryScreen(
            api: Api(Uri.parse('http://192.0.2.1:38550')),
            tracks: [
              for (var i = 0; i < 40; i++)
                Track(
                  id: '$i',
                  title: 'Song $i',
                  artist: 'A',
                  source: 'suno',
                  duration: 60,
                  hasCover: false,
                  liked: false,
                ),
            ],
            loading: false,
            error: null,
            onRetry: () {},
            onPlay: (list, i) => played = (list.length, i),
            currentId: null,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Song 14'), findsOneWidget);
    expect(find.text('Song 15'), findsNothing);

    await t.tap(find.byKey(const Key('page-next')));
    await t.pumpAndSettle();
    expect(find.text('Song 0'), findsNothing);
    await t.tap(find.text('Song 16'));
    expect(played, (40, 16));

    await t.tap(find.byKey(const Key('page-3')));
    await t.pumpAndSettle();
    expect(find.text('Song 39'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
