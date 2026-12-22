import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'api.dart';
import 'platform/now_playing.dart';
import 'platform/scratch_sound.dart';

/// 서버가 파형을 재는 촘촘함입니다. groove.py 의 PEAKS_PER_SEC 와 같습니다.
const peaksPerSec = 20;

enum Repeat { off, all, one }

/// 재생 대기열과 오디오 엔진을 들고 있습니다. 화면은 이것만 봅니다.
class PlayerController extends ChangeNotifier {
  PlayerController(this.api) {
    _listen();
    if (kIsWeb) {
      bindNowPlayingActions(
        onPlay: play,
        onPause: pause,
        onNext: () => unawaited(skip(1)),
        onPrevious: () => unawaited(shownSecs > 3 ? seekSecs(0) : skip(-1)),
        onSeek: (secs) => unawaited(seekSecs(secs)),
      );
    }
  }

  void _listen() {
    _subs.add(
      _player.positionStream.listen((p) {
        position = p;
        notifyListeners();
      }),
    );
    _subs.add(
      _player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) _onComplete();
        notifyListeners();
      }),
    );
  }

  final Api api;
  AudioPlayer _player = AudioPlayer();
  bool _used = false;
  final List<StreamSubscription<Object?>> _subs = [];
  final Random _rng = Random();
  Timer? _sleepTimer;

  List<Track> queue = const [];
  int index = 0;
  bool shuffle = false;
  Repeat repeat = Repeat.off;

  /// 턴테이블 피치 슬라이더의 빠르기입니다. 실제 턴테이블처럼 ±8% 안에서 움직입니다.
  double pitch = 1.0;
  static const pitchRange = .08;

  void setPitch(double v) {
    final next = v.clamp(1 - pitchRange, 1 + pitchRange);
    if (next == pitch) return;
    pitch = next;
    unawaited(_player.setSpeed(pitch));
    notifyListeners();
  }

  Duration position = Duration.zero;
  int sleepMinutes = 0;

  /// 마지막 실패입니다. 화면이 언어에 맞는 문구로 바꿔 보여줍니다.
  Object? error;

  /// 판을 손으로 돌리는 동안 보여줄 위치(초)입니다. 손을 떼면 그 자리로 옮깁니다.
  double? scrubbing;

  Track? get current => queue.isEmpty ? null : queue[index];

  /// 판을 손으로 쥔 동안에는 엔진이 멈춰 있어도, 놓으면 이어질 상태를 그대로 보여 줍니다.
  bool get playing => _held ? _resume : _player.playing;

  /// 서버가 잰 길이를 먼저 씁니다. 엔진의 길이는 곡을 바꾼 직전엔 앞 곡 값이 남아 있을 수 있습니다.
  double get durationSecs {
    final known = current?.duration ?? 0;
    if (known > 0) return known;
    final d = _player.duration;
    return d != null && d > Duration.zero ? d.inMilliseconds / 1000 : 0;
  }

  /// 곡 전체의 파형입니다. 1초를 [peaksPerSec] 칸으로 나눈 소리의 높이(0~255)이고, 못 받으면 null 입니다.
  Uint8List? peaks;

  Future<void> _loadPeaks(String id) async {
    peaks = null;
    try {
      final got = await api.peaks(id);
      if (current?.id != id || _gone) return;
      peaks = got;
      notifyListeners();
    } on Exception {
      // 파형이 없어도 막대로 자리를 옮길 수 있습니다.
    }
  }

  /// 바늘 둘레를 확대한 파형이 펼쳐져 있습니다. 손을 떼고 잠시 지나면 접힙니다.
  bool fine = false;
  Timer? _fineTimer;
  static const _fineFor = Duration(seconds: 6);

  void openFine() {
    _fineTimer?.cancel();
    _fineTimer = Timer(_fineFor, () {
      if (_held || scrubbing != null) return openFine();
      fine = false;
      notifyListeners();
    });
    if (fine) return;
    fine = true;
    notifyListeners();
  }

  final _sound = ScratchSound();
  bool _held = false, _resume = false, _gone = false;
  int _grip = 0;
  final Set<int> _chunks = {};

  /// 조각 하나의 길이(초)와, 이웃 조각을 미리 받을 거리입니다. 서버의 groove.py 와 같아야 합니다.
  static const _chunkSecs = 10, _chunkAhead = 3.0, _chunksKept = 12;

  /// 판을 손으로 쥡니다. 이제부터 소리는 [turn] 으로 돌린 만큼만 납니다.
  void grab() {
    if (current == null) return;
    // 놓은 판이 재생으로 넘어가는 중에 다시 쥐면, 먼저 하던 넘기기는 없던 일이 됩니다.
    _grip++;
    _resume = playing;
    _held = true;
    scrubbing = shownSecs;
    unawaited(_player.pause());
    _sound.move(scrubbing!, 0);
    _feed(scrubbing!);
    notifyListeners();
  }

  /// 판이 곡의 [secs] 초만큼 돌았습니다. [speed] 는 제 속도의 몇 배인지이고 음수면 거꾸로입니다.
  void turn(double secs, double speed) {
    if (!_held) return;
    final to = (scrubbing! + secs)
        .clamp(0.0, max(0.0, durationSecs - .1))
        .toDouble();
    final stuck = (to - scrubbing! - secs).abs() > .001;
    scrubbing = to;
    _sound.move(to, stuck ? 0 : speed);
    _feed(to);
    notifyListeners();
  }

  /// 손을 뗍니다. 듣던 중이었으면 그 자리부터 이어지고, 엔진이 따라붙을 때까지 판 소리가 틈을 메웁니다.
  Future<void> letGo() async {
    if (!_held) return;
    const catchUp = .12;
    final at = scrubbing!, grip = _grip;
    if (_resume) _sound.move(at, pitch, cruise: true);
    final to = _resume ? at + catchUp : at;
    position = Duration(milliseconds: (to * 1000).round());
    try {
      await _player.seek(position);
      if (_resume && grip == _grip) {
        unawaited(_player.play());
        await _player
            .createPositionStream(
              minPeriod: const Duration(milliseconds: 16),
              maxPeriod: const Duration(milliseconds: 30),
            )
            .firstWhere((p) => p.inMilliseconds > to * 1000 + 20)
            .timeout(
              const Duration(milliseconds: 600),
              onTimeout: () => position,
            );
      }
    } on Exception catch (e) {
      error = e;
    }
    if (grip == _grip) _release();
  }

  /// 바늘이 판에 닿는 소리를 냅니다.
  void needleDown() => _sound.tick();

  void _release() {
    _grip++;
    _sound.end();
    _held = false;
    scrubbing = null;
    if (!_gone) notifyListeners();
  }

  /// 지금 자리의 소리 조각을 받고, 조각 끝에 가까우면 이웃도 받습니다.
  void _feed(double secs) {
    final n = secs ~/ _chunkSecs;
    final inside = secs - n * _chunkSecs;
    final last = durationSecs ~/ _chunkSecs;
    for (final want in [
      n,
      if (inside < _chunkAhead) n - 1,
      if (inside > _chunkSecs - _chunkAhead) n + 1,
    ]) {
      if (want < 0 || want > last || _chunks.contains(want)) continue;
      if (_chunks.length >= _chunksKept) _forgetChunks();
      _chunks.add(want);
      unawaited(_fetch(current!.id, want));
    }
  }

  Future<void> _fetch(String id, int n) async {
    try {
      final pcm = await api.pcm(id, n);
      if (current?.id == id && _chunks.contains(n)) _sound.chunk(n, pcm);
    } on Exception {
      // 못 받은 조각은 판 긁는 소리만 납니다. 다음에 그 자리에 오면 다시 받습니다.
      if (current?.id == id) _chunks.remove(n);
    }
  }

  void _forgetChunks() {
    _chunks.clear();
    _sound.clear();
  }

  double get shownSecs => scrubbing ?? position.inMilliseconds / 1000;

  double get progress {
    final total = durationSecs;
    return total <= 0 ? 0 : (shownSecs / total).clamp(0.0, 1.0);
  }

  /// Dart 의 `%` 는 음수에도 0 이상을 돌려주므로 앞쪽(-1)도 그대로 됩니다.
  Track peek(int offset) => queue[(index + offset) % queue.length];

  Future<void> load(
    List<Track> tracks, {
    int start = 0,
    bool play = false,
  }) async {
    queue = List.unmodifiable(tracks);
    index = tracks.isEmpty ? 0 : start.clamp(0, tracks.length - 1);
    await _open(play: play);
  }

  /// 보관함을 새로 받았을 때 대기열에 든 곡의 정보도 맞춥니다. 순서와 재생은 그대로입니다.
  void refresh(List<Track> tracks) {
    final fresh = {for (final t in tracks) t.id: t};
    queue = List.unmodifiable([for (final t in queue) fresh[t.id] ?? t]);
    notifyListeners();
  }

  /// 파일이 지워진 곡을 대기열에서 뺍니다. 재생 중이던 곡이면 다음 곡으로 넘어갑니다.
  Future<void> drop(String id) async {
    final at = queue.indexWhere((t) => t.id == id);
    if (at < 0) return;
    final wasPlaying = playing;
    final wasCurrent = at == index;
    queue = List.unmodifiable([
      for (final t in queue)
        if (t.id != id) t,
    ]);
    if (at < index) index--;
    if (index >= queue.length) index = 0;
    if (!wasCurrent) return notifyListeners();
    if (queue.isNotEmpty) return _open(play: wasPlaying);
    position = Duration.zero;
    notifyListeners();
    await _player.stop();
  }

  Future<void> _open({required bool play}) async {
    final track = current;
    if (track == null) return;
    if (_held) _release();
    _forgetChunks();
    position = Duration.zero;
    error = null;
    unawaited(_loadPeaks(track.id));
    notifyListeners();
    try {
      if (kIsWeb && _used) await _freshPlayer();
      _used = true;
      final auth = api.headers.isEmpty ? null : api.headers;
      await _player.setAudioSource(
        AudioSource.uri(
          api.audioUri(track.id),
          headers: kIsWeb ? null : auth,
          tag: MediaItem(
            id: track.id,
            title: track.title,
            artist: track.artist,
            album: 'Solo',
            duration: track.duration > 0
                ? Duration(milliseconds: (track.duration * 1000).round())
                : null,
            artUri: track.hasCover ? api.coverUri(track) : null,
            artHeaders: auth,
          ),
        ),
      );
      if (kIsWeb) {
        showNowPlaying(
          title: track.title,
          artist: track.artist,
          artwork: track.hasCover ? api.coverUri(track) : null,
        );
      }
      if (play) unawaited(_player.play());
    } on Exception catch (e) {
      error = e;
      notifyListeners();
    }
  }

  /// 웹 재생 엔진(just_audio_web 0.4.16)은 내부 재생목록을 같은 id 로 캐시해서
  /// 두 번째 곡부터 첫 곡을 그대로 다시 틉니다. 웹에서는 곡마다 엔진을 새로 만듭니다.
  Future<void> _freshPlayer() async {
    final old = _player;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    _player = AudioPlayer();
    _listen();
    if (repeat == Repeat.one) await _player.setLoopMode(LoopMode.one);
    if (pitch != 1) await _player.setSpeed(pitch);
    unawaited(old.dispose());
  }

  void play() => unawaited(_player.play());
  void pause() => unawaited(_player.pause());
  void toggle() => playing ? pause() : play();

  Future<void> seekSecs(double secs) =>
      _player.seek(Duration(milliseconds: (secs * 1000).round()));

  void scrubTo(double? secs) {
    scrubbing = secs?.clamp(0.0, max(0.0, durationSecs - 1));
    notifyListeners();
  }

  int _next(int dir) {
    if (shuffle && queue.length > 1) {
      var n = index;
      while (n == index) {
        n = _rng.nextInt(queue.length);
      }
      return n;
    }
    return (index + dir) % queue.length;
  }

  Future<void> skip(int dir, {bool? play}) async {
    if (queue.isEmpty) return;
    final keepPlaying = play ?? playing;
    index = _next(dir);
    await _open(play: keepPlaying);
  }

  void _onComplete() {
    if (repeat == Repeat.one) {
      unawaited(_player.seek(Duration.zero));
      return;
    }
    final atEnd = !shuffle && index == queue.length - 1;
    if (atEnd && repeat == Repeat.off) {
      unawaited(_player.pause().then((_) => _player.seek(Duration.zero)));
      return;
    }
    unawaited(skip(1, play: true));
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = Repeat.values[(repeat.index + 1) % Repeat.values.length];
    unawaited(
      _player.setLoopMode(repeat == Repeat.one ? LoopMode.one : LoopMode.off),
    );
    notifyListeners();
  }

  static const sleepSteps = [0, 15, 30, 60];

  void cycleSleep() {
    sleepMinutes =
        sleepSteps[(sleepSteps.indexOf(sleepMinutes) + 1) % sleepSteps.length];
    _sleepTimer?.cancel();
    if (sleepMinutes > 0) {
      _sleepTimer = Timer(Duration(minutes: sleepMinutes), () {
        pause();
        sleepMinutes = 0;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> toggleLike() async {
    final track = current;
    if (track == null) return;
    try {
      final liked = await api.toggleLike(track.id);
      queue = List.unmodifiable([
        for (final t in queue) t.id == track.id ? t.withLiked(liked) : t,
      ]);
      notifyListeners();
    } on Exception catch (e) {
      error = e;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _gone = true;
    _sleepTimer?.cancel();
    _fineTimer?.cancel();
    _sound.end();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}
