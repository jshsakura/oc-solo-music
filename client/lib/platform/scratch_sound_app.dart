import 'dart:async';

import 'package:flutter/services.dart';

/// 판을 손으로 돌릴 때 나는 소리입니다. 소리를 만드는 일은 안드로이드 쪽 코드(Scratch.kt)가 합니다.
class ScratchSound {
  static const _channel = MethodChannel('solo/scratch');

  /// 소리를 못 내는 기기에서도 판은 그대로 돌아가야 하므로 실패는 넘깁니다.
  void _send(String method, [Object? args]) => unawaited(
    _channel
        .invokeMethod<void>(method, args)
        .catchError(
          (Object _) {},
          test: (e) => e is MissingPluginException || e is PlatformException,
        ),
  );

  void chunk(int n, Uint8List pcm) => _send('chunk', {'n': n, 'pcm': pcm});
  void clear() => _send('clear');

  /// 손이 [secs] 자리를 [speed] 배로 지나고 있습니다. 음수면 거꾸로입니다.
  /// [cruise] 면 다음 소식이 없어도 그 빠르기로 계속 돕니다.
  void move(double secs, double speed, {bool cruise = false}) =>
      _send('move', {'secs': secs, 'speed': speed, 'cruise': cruise});

  /// 바늘이 판에 닿는 소리입니다.
  void tick() => _send('tick');
  void end() => _send('end');
}
