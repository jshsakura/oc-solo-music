# Solo client

The Solo player screen. One Flutter codebase builds the web app the server hands out and the Android app.

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

- `lib/shell.dart` holds the tabs and the screen switch.
- `lib/player/` is the turntable, `lib/home/` the crates and shelf, `lib/add/` and `lib/make/` adding and making songs, `lib/connect/` devices and share links.
- `lib/theme.dart` has the one dark palette every screen uses.
- `lib/l10n.dart` has every string in Korean, English and Japanese.

The server builds the web app in its `Dockerfile`. CI builds the signed Android APK and puts it in the image as `/solo.apk`.
