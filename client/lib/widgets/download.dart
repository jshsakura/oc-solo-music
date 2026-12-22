import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';

/// 곡 파일을 기기에 저장합니다. 웹은 로그인 쿠키로 바로 받고, 앱은 브라우저로 넘기기 전에
/// 잠깐 쓰는 받기 표를 끊습니다. 브라우저는 앱의 기기 토큰을 모르기 때문입니다.
Future<bool> downloadTrack(Api api, String id) async {
  final uri = kIsWeb ? api.downloadUri(id) : await api.ticketedDownload(id);
  return launchUrl(
    uri,
    mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    webOnlyWindowName: '_self',
  );
}
