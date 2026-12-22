import 'dart:js_interop';
import 'dart:typed_data';

@JS('soloScratch')
external _Scratch? get _scratch;

extension type _Scratch(JSObject _) implements JSObject {
  external void chunk(int n, JSArrayBuffer pcm);
  external void clear();
  external void move(double secs, double speed, bool cruise);
  external void tick();
  external void end();
}

/// 판을 손으로 돌릴 때 나는 소리입니다. 소리를 만드는 일은 web/scratch.js 가 합니다.
class ScratchSound {
  /// 조각의 버퍼는 소리 스레드로 넘어가 비워지므로 사본을 보냅니다.
  void chunk(int n, Uint8List pcm) =>
      _scratch?.chunk(n, Uint8List.fromList(pcm).buffer.toJS);
  void clear() => _scratch?.clear();

  /// 손이 [secs] 자리를 [speed] 배로 지나고 있습니다. 음수면 거꾸로입니다.
  /// [cruise] 면 다음 소식이 없어도 그 빠르기로 계속 돕니다.
  void move(double secs, double speed, {bool cruise = false}) =>
      _scratch?.move(secs, speed, cruise);

  /// 바늘이 판에 닿는 소리입니다.
  void tick() => _scratch?.tick();
  void end() => _scratch?.end();
}
