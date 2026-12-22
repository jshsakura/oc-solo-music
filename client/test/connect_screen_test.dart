import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solo/api.dart';
import 'package:solo/connect/connect_screen.dart';

class _Api extends Api {
  _Api({this.up = true}) : super(Uri.parse('https://solo.example.com'));

  bool up;
  final stopped = <String>[];

  @override
  Future<Me> me() async => up
      ? const Me(via: 'access', owner: true)
      : throw ApiException(ApiFail.me);

  @override
  Future<List<Device>> devices() async => const [];

  @override
  Future<List<ShareLink>> shares() async => [
    if (stopped.isEmpty)
      ShareLink(
        id: 'a',
        title: 'Song a',
        url: 'https://solo.example.com/s/tok',
        expires: DateTime.now().add(const Duration(days: 6, minutes: 1)),
      ),
  ];

  @override
  Future<void> unshare(String id) async => stopped.add(id);
}

void main() {
  Future<void> open(WidgetTester t, _Api api) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConnectScreen(api: api, songs: 42)),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('says it is connected even with no paired device', (t) async {
    await open(t, _Api());
    expect(find.text('Connected to your server'), findsOneWidget);
    expect(find.textContaining('42 songs'), findsOneWidget);
  });

  testWidgets('says so when the server does not answer, and can retry', (
    t,
  ) async {
    final api = _Api(up: false);
    await open(t, api);
    expect(find.text('Could not reach your server'), findsOneWidget);
    api.up = true;
    await t.tap(find.byIcon(Icons.refresh_rounded));
    await t.pumpAndSettle();
    expect(find.text('Connected to your server'), findsOneWidget);
  });

  testWidgets('lists open links with time left and closes one', (t) async {
    final api = _Api();
    await open(t, api);
    expect(find.text('Song a'), findsOneWidget);
    expect(find.text('6d left'), findsOneWidget);
    await t.tap(find.byKey(const Key('shared-off-a')));
    await t.pumpAndSettle();
    expect(api.stopped, ['a']);
    expect(find.text('Nothing is shared right now'), findsOneWidget);
  });
}
