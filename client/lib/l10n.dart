import 'package:flutter/widgets.dart';

import 'api.dart';

/// 화면 문구입니다. 기기 언어가 한국어, 영어, 일본어면 그 말로, 아니면 영어로 보여줍니다.
/// 문구를 더할 때는 [S] 에 선언하고 세 언어 클래스에 모두 채웁니다. 하나라도 빠지면 컴파일이 멈춥니다.
abstract class S {
  const S();

  static const supported = [Locale('ko'), Locale('en'), Locale('ja')];

  static S forLanguage(String code) => switch (code) {
    'ko' => const _Ko(),
    'ja' => const _Ja(),
    _ => const _En(),
  };

  static S of(BuildContext context) =>
      forLanguage(Localizations.localeOf(context).languageCode);

  /// 기기 언어 목록에서 지원하는 첫 언어를 고릅니다. 없으면 영어입니다.
  static Locale resolve(List<Locale>? wanted, Iterable<Locale> _) {
    for (final l in wanted ?? const <Locale>[]) {
      final hit = supported.where((s) => s.languageCode == l.languageCode);
      if (hit.isNotEmpty) return hit.first;
    }
    return const Locale('en');
  }

  // 탭
  String get tabHome;
  String get tabLibrary;
  String get tabPlayer;
  String get tabAdd;
  String get tabConnect;

  // 보관함
  String get crateAll;
  String get crateLiked;
  String get crateSuno;
  String get crateUploaded;
  String libraryCount(int records, int likes);
  String get reload;

  // 로딩
  String get loading;

  String get emptyCrate;

  // 재생
  String get fineLabel;
  String get fineBack;
  String get fineForward;
  String get lyricsLabel;
  String get hintRestart;
  String get hintPrevRecord;
  String get hintNextRecord;
  String get noTrack;
  String get pickFromLibrary;
  String get prevTrack;
  String get nextTrack;
  String get rewinding;
  String get forwarding;
  String get spunFast;
  String get playing;
  String get paused;
  String get tapToPlay;
  String get playFromHere;
  String get offRecord;
  String get playFromStart;
  String get guideStart;
  String get guideEnd;
  String get armLifted;
  String get cannotOpen;

  // 아래 조작 줄
  String get downloadStarted;
  String get downloadFailed;
  String get shuffle;
  String get shuffleOff;
  String get shuffleOnHint;
  String get shuffleOffHint;
  List<String> get repeatLabels;
  List<String> get repeatHints;
  String get like;
  String get saved;
  String get download;
  String get menuPlay;
  String get menuMore;
  String get menuExtend;
  String get menuRemix;
  String get extendNote;
  String get remixNote;
  String get extendTo;
  String get extendSubmit;
  String get remixSubmit;
  String get remixHint;
  String get makeLength;
  String get lengthAuto;
  String get hearNow;
  String lengthOf(int seconds);
  String makeStep(MakeStep step);
  String makeStepShort(MakeStep step);
  String get menuShare;
  String get shareNote;
  String get shareOnNote;
  String get shareOn;
  String get shareCopy;
  String get shareOff;
  String get shareLasts;
  String shareDays(int n);
  String shareLeft(Duration d);
  String get sharesTitle;
  String get sharesNone;
  String get serverOk;
  String get serverOff;
  String serverSongs(int n);
  String get shareFailed;
  String get menuUnlike;
  String get menuRemove;
  String get removedFromList;
  String get eraseFile;
  String get eraseNote;
  String get eraseYes;
  String get erased;
  String get menuInfo;
  String get infoStyle;
  String get infoGenre;
  String get infoAlbum;
  String get infoYear;
  String get infoLength;
  String get infoAdded;
  String get showLess;
  String get showMore;
  String get infoKey;
  String get infoTempo;
  String get infoSize;
  String get infoQuality;
  String get infoModel;
  String get infoOpenSuno;
  String get infoNothing;
  String get copy;
  String get copied;
  String get undo;
  String get sleepTimer;
  String minutesTag(int m);
  String stopsIn(int m);
  String get timerOff;

  // 추가
  String get history;
  String get pageNext;
  String get pagePrevious;
  String get inputHint;
  String get submit;
  String queued(int n);
  String get alreadyHave;
  String pastedFromClipboard(int n);
  String get pasteLabel;
  String pitchHint(String pct);
  String get pitchLabel;
  String get powerLabel;
  String get jobDone;
  String get jobFailed;
  String get jobStopped;
  String get jobWaiting;
  String get suno;
  String get removeFromQueue;
  String get retryJob;
  String get preparingNext;
  String get idle;
  String recordingPct(int p);
  String nextCount(int n);
  String get tapeHint;
  // 만들기
  String get crateMade;
  String get makeTitle;
  String get makeNote;
  String get makeIdeaHint;
  String get makeLyricsHint;
  String get makeInstrumental;
  String get makeSubmit;
  String get makeThemes;
  String get makeCount;
  String get makeIdeaHintTheme;
  String makeSubmitCount(int n);
  String get makeQueued;
  String get makeVocals;
  String get makeVocalsAuto;
  String get makeVocalsOwn;
  String get makeRecent;
  String get makeAgain;
  String get makeSnippets;
  String get snippetAdd;
  String get snippetHint;
  String get snippetSave;
  String get snippetEdit;
  String get snippetDone;
  String get makeForget;
  String get makeClose;
  String get makeUntitled;
  List<String> get snippetStarters;
  String makingPct(int p);
  // 올리기
  String get uploadTitle;
  String get uploadNote;
  String uploading(int done, int total);
  String uploadDone(int added, int skipped);
  String get sunoOwnNote;
  String get uploadedKind;
  String get stopJob;

  // 아직 없는 화면
  String get homeLater;
  String get ownMusicNote;

  // 서버 오류
  String get unreachable;

  // 홈
  String get homeCrateRecent;
  String get homeHint;
  String get homeHintOut;
  String get homeLoad;
  String get homeLoadLabel;
  String get homeEmpty;

  // 홈 보기
  String get homeViewShelf;
  String get jukeboxHint;
  String get homeViewCrate;
  String homeShelfPlay(String title);

  // 서버 연결과 앱 받기
  String get serverTitle;
  String get serverIntro;
  String get serverAddress;
  String get serverPassword;
  String get serverConnect;
  String get serverBadAddress;
  String get serverWrongPassword;
  String get serverChange;
  String get androidApp;
  String get androidAppNote;
  String get androidGet;
  String androidBuild(String version, String size);
  // 기기 연결과 관리
  String get pairScan;
  String get pairScanHint;
  String get pairManual;
  String get pairCameraDenied;
  String get pairBadCode;
  String get pairConnecting;
  String get pairShowTitle;
  String get pairNew;
  String get devicesTitle;
  String get pairCardNote;
  String get devicesNone;
  String get deviceAdd;
  String get deviceRemove;
  String get cancel;
  String get accountTitle;
  String get justNow;
  String get appSection;
  String pairExpiresIn(int secs);
  String pairDone(String name);
  String deviceRemoveAsk(String name);
  String seenAgo(String when);
  String minutesAgo(int n);
  String hoursAgo(int n);
  String daysAgo(int n);
  String signedInAs(String who);
  String apiFail(ApiFail what);

  /// 오류를 한 줄로 바꿉니다. 서버가 화면 언어로 사유를 보냈으면 그 사유를 그대로 씁니다.
  String describe(Object error) {
    if (error is! ApiException) return unreachable;
    final head = apiFail(error.what);
    final detail = error.detail;
    if (detail != null && detail.isNotEmpty) return detail;
    return error.status == null ? head : '$head (${error.status})';
  }
}

class _Ko extends S {
  const _Ko();
  @override
  String get tabHome => '홈';
  @override
  String get tabLibrary => '보관함';
  @override
  String get tabPlayer => '재생';
  @override
  String get tabAdd => '추가';
  @override
  String get tabConnect => '연결';
  @override
  String get crateAll => '전체';
  @override
  String get crateLiked => '좋아요';
  @override
  String get crateSuno => '수노';
  @override
  String get crateUploaded => '올린 곡';
  @override
  String libraryCount(int records, int likes) => '음악 $records곡 · 좋아요 $likes';
  @override
  String get reload => '다시 불러옵니다';

  // 로딩
  @override
  String get loading => '불러오는 중입니다';
  @override
  String get emptyCrate => '이 분류에는 음악이 없습니다';
  @override
  String get fineLabel => '미세 조절';
  @override
  String get fineBack => '1초 뒤로';
  @override
  String get fineForward => '1초 앞으로';
  @override
  String get lyricsLabel => '가사';
  @override
  String get hintRestart => '처음으로 돌렸습니다';
  @override
  String get hintPrevRecord => '이전 곡을 다시 올립니다';
  @override
  String get hintNextRecord => '다음 곡을 올립니다';
  @override
  String get noTrack => '곡이 없습니다';
  @override
  String get pickFromLibrary => '보관함에서 곡을 고르면 여기 올라갑니다';
  @override
  String get prevTrack => '이전 곡';
  @override
  String get nextTrack => '다음 곡';
  @override
  String get rewinding => '뒤로 감는 중';
  @override
  String get forwarding => '앞으로 감는 중';
  @override
  String get spunFast => '빨리 돌렸습니다';
  @override
  String get playing => '재생 중';
  @override
  String get paused => '멈췄습니다';
  @override
  String get tapToPlay => '턴테이블을 톡 치면 재생합니다';
  @override
  String get playFromHere => '여기부터 재생합니다';
  @override
  String get offRecord => '재생 범위 밖입니다';
  @override
  String get playFromStart => '처음부터 재생합니다';
  @override
  String get guideStart => '처음';
  @override
  String get guideEnd => '끝';
  @override
  String get armLifted => '바늘을 올렸습니다';
  @override
  String get cannotOpen => '곡을 열지 못했습니다';
  @override
  String get downloadStarted => '파일을 받습니다';
  @override
  String get downloadFailed => '파일을 받지 못했습니다';
  @override
  String get shuffle => '섞어 듣기';
  @override
  String get shuffleOff => '섞어 듣기 끄기';
  @override
  String get shuffleOnHint => '섞어 듣습니다';
  @override
  String get shuffleOffHint => '순서대로 듣습니다';
  @override
  List<String> get repeatLabels => const ['반복 끔', '전체 반복', '한 곡 반복'];
  @override
  List<String> get repeatHints => const [
    '반복하지 않습니다',
    '전체를 반복합니다',
    '이 곡만 반복합니다',
  ];
  @override
  String get like => '좋아요';
  @override
  String get saved => '받아 두었습니다';
  @override
  String get download => '파일 받기';
  @override
  String get menuPlay => '재생';
  @override
  String get menuMore => '더 보기';
  @override
  String get menuExtend => '더 길게';
  @override
  String get menuRemix => '리믹스';
  @override
  String get extendNote =>
      '같은 가락으로 더 긴 버전을 새로 부릅니다. 늘어난 부분의 가사는 새로 쓰고, 원래 곡은 그대로 둡니다';
  @override
  String get remixNote => '가락과 가사는 두고 장르와 악기를 바꿉니다. 원래 곡은 그대로 둡니다';
  @override
  String get extendTo => '늘릴 길이';
  @override
  String get extendSubmit => '긴 버전 만들기';
  @override
  String get remixSubmit => '리믹스 만들기';
  @override
  String get remixHint => '예: 느린 재즈로, 여자 보컬';
  @override
  String get makeLength => '곡 길이';
  @override
  String get lengthAuto => '알아서';
  @override
  String get hearNow => '듣기';
  @override
  String lengthOf(int seconds) {
    final (m, r) = (seconds ~/ 60, seconds % 60);
    return [if (m > 0) '$m분', if (r > 0 || m == 0) '$r초'].join(' ');
  }

  @override
  String makeStep(MakeStep step) =>
      const ['가사를 쓰는 중', '음악 모델을 준비하는 중', '악보를 쓰는 중', '소리를 만드는 중'][step.index];
  @override
  String makeStepShort(MakeStep step) =>
      const ['가사', '준비', '악보', '소리'][step.index];
  @override
  String get menuShare => '공유';
  @override
  String get shareNote =>
      '링크를 아는 사람은 로그인 없이 이 곡을 들을 수 있습니다. 다른 곡과 보관함은 보이지 않고, 기한이 지나면 저절로 닫힙니다';
  @override
  String get shareOnNote => '공유 중입니다. 링크를 아는 사람은 누구나 이 곡을 들을 수 있습니다';
  @override
  String get shareOn => '공유 링크 만들기';
  @override
  String get shareCopy => '링크 복사';
  @override
  String get shareOff => '공유 끄기';
  @override
  String get shareLasts => '링크를 열어 둘 기간';
  @override
  String shareDays(int n) => '$n일';
  @override
  String shareLeft(Duration d) => d.inHours >= 24
      ? '${(d.inHours / 24).round()}일 남음'
      : d.inHours >= 1
      ? '${d.inHours}시간 남음'
      : '곧 닫힘';
  @override
  String get sharesTitle => '공유 중인 곡';
  @override
  String get sharesNone => '지금 공개된 곡이 없습니다';
  @override
  String get serverOk => '서버에 연결되어 있습니다';
  @override
  String get serverOff => '서버에 연결하지 못했습니다';
  @override
  String serverSongs(int n) => '보관함 $n곡';
  @override
  String get shareFailed => '공유를 바꾸지 못했습니다';
  @override
  String get menuUnlike => '좋아요 취소';
  @override
  String get menuRemove => '목록에서 빼기';
  @override
  String get removedFromList => '목록에서 뺐습니다';
  @override
  String get eraseFile => '파일까지 삭제';
  @override
  String get eraseNote => '서버에서 이 곡의 파일을 지웁니다. 되돌릴 수 없고, 공유 링크도 열리지 않습니다';
  @override
  String get eraseYes => '삭제';
  @override
  String get erased => '파일을 삭제했습니다';
  @override
  String get menuInfo => '곡 정보';
  @override
  String get infoStyle => '스타일';
  @override
  String get infoGenre => '장르';
  @override
  String get infoAlbum => '앨범';
  @override
  String get infoYear => '연도';
  @override
  String get infoLength => '길이';
  @override
  String get infoAdded => '추가한 날';
  @override
  String get showLess => '접기';
  @override
  String get showMore => '더 보기';
  @override
  String get infoKey => '조';
  @override
  String get infoTempo => '빠르기';
  @override
  String get infoSize => '크기';
  @override
  String get infoQuality => '음질';
  @override
  String get infoModel => '수노 모델';
  @override
  String get infoOpenSuno => '수노에서 엽니다';
  @override
  String get infoNothing => '파일에 담긴 곡 정보가 없습니다';
  @override
  String get copy => '복사';
  @override
  String get copied => '복사했습니다';
  @override
  String get undo => '되돌리기';
  @override
  String get sleepTimer => '잠들기 타이머';
  @override
  String minutesTag(int m) => '$m분';
  @override
  String stopsIn(int m) => '$m분 뒤에 멈춥니다';
  @override
  String get timerOff => '타이머를 껐습니다';
  @override
  String get history => '작업 기록';
  @override
  String get pageNext => '다음 쪽';
  @override
  String get pagePrevious => '이전 쪽';
  @override
  String get inputHint => '내가 만든 수노 곡 주소';
  @override
  String get submit => '넣기';
  @override
  String queued(int n) => '$n곡을 대기열에 넣었습니다';
  @override
  String get alreadyHave => '이미 받았거나 대기 중인 곡입니다';
  @override
  String pastedFromClipboard(int n) => '복사해 둔 수노 주소 $n개를 넣었습니다. 추가를 누르면 녹음합니다';
  @override
  String get pasteLabel => '붙여넣기';
  @override
  String pitchHint(String pct) => '빠르기 $pct';
  @override
  String get pitchLabel => '피치. 위아래로 끌어 빠르기를 바꾸고, 두 번 누르면 원래대로 돌아갑니다';
  @override
  String get powerLabel => '시작과 정지';
  @override
  @override
  @override
  @override
  @override
  String get jobDone => '담았습니다';
  @override
  String get jobFailed => '실패했습니다';
  @override
  String get jobStopped => '멈췄습니다';
  @override
  String get jobWaiting => '기다리는 중';
  @override
  @override
  String get suno => '수노';
  @override
  String get removeFromQueue => '대기열에서 빼기';
  @override
  String get retryJob => '다시 녹음';
  @override
  String get preparingNext => '다음 곡을 준비합니다';
  @override
  String get idle => '대기 중';
  @override
  @override
  String recordingPct(int p) => '녹음 중 $p%';
  @override
  String nextCount(int n) => '다음 $n곡';
  @override
  String get tapeHint => '주소를 넣으면 테이프가 들어갑니다';
  // 만들기
  @override
  String get crateMade => '만든 곡';
  @override
  String get makeTitle => '곡 만들기';
  @override
  String get makeNote => '어떤 곡인지 적으면 이 서버가 가사와 소리를 만듭니다';
  @override
  String get makeIdeaHint => '예: 비 오는 오후에 듣는 잔잔한 재즈 피아노, 여자 보컬';
  @override
  String get makeLyricsHint => '가사 (비워 두면 대신 씁니다)';
  @override
  String get makeInstrumental => '연주만';
  @override
  String get makeSubmit => '만들기';
  @override
  String get makeThemes => '테마';
  @override
  String get makeCount => '곡 수';
  @override
  String get makeIdeaHintTheme => '더 바라는 점이 있으면 적습니다. 비워 두어도 됩니다';
  @override
  String makeSubmitCount(int n) => '$n곡 만들기';
  @override
  String get makeQueued => '만들기 대기열에 넣었습니다';
  @override
  String get makeVocals => '보컬';
  @override
  String get makeVocalsAuto => '가사 맡기기';
  @override
  String get makeVocalsOwn => '직접 쓰기';
  @override
  String get makeRecent => '최근 프롬프트';
  @override
  String get makeAgain => '이 설정으로 다시 만들기';
  @override
  String get makeSnippets => '스니펫';
  @override
  String get snippetAdd => '문구 추가';
  @override
  String get snippetHint => '예: 80년대 신스';
  @override
  String get snippetSave => '저장';
  @override
  String get snippetEdit => '스니펫 정리';
  @override
  String get snippetDone => '다 했습니다';
  @override
  String get makeForget => '지우기';
  @override
  String get makeClose => '닫기';
  @override
  String get makeUntitled => '어떤 곡을 만들까요?';
  @override
  List<String> get snippetStarters => const [
    '여자 보컬',
    '남자 보컬',
    '잔잔한 피아노',
    '어쿠스틱 기타',
    '80년대 신스',
    '신나는 박자',
  ];
  @override
  String makingPct(int p) => '소리 만드는 중 $p%';
  // 올리기
  @override
  String get uploadTitle => '파일 올리기';
  @override
  String get uploadNote =>
      '내가 만들었거나 산 곡 파일을 올립니다. mp3, m4a, flac, wav, ogg 를 받습니다';
  @override
  String uploading(int done, int total) => '$done/$total곡 올리는 중';
  @override
  String uploadDone(int added, int skipped) => added > 0
      ? '$added곡을 담았습니다${skipped > 0 ? ', $skipped곡은 이미 있습니다' : ''}'
      : '이미 있는 곡입니다';
  @override
  String get sunoOwnNote => '수노에서 내가 만든 곡만 녹음합니다';
  @override
  String get uploadedKind => '올린 곡';
  @override
  String get stopJob => '이 작업 멈추기';
  @override
  String get homeLater => '음악 상자를 위아래로 넘기는 화면을 다음 단계에서 만듭니다';
  @override
  String get ownMusicNote => 'Solo 에는 내가 만든 곡과 정당하게 가진 곡만 담습니다';
  @override
  String get unreachable => '서버에 닿지 못했습니다';

  // 홈
  @override
  String get homeCrateRecent => '최근';
  @override
  String get homeHint => '위아래로 넘기고, 눌러서 꺼냅니다';
  @override
  String get homeHintOut => '음악을 누르면 턴테이블에 올라갑니다';
  @override
  String get homeLoad => '올리기';
  @override
  String get homeLoadLabel => '턴테이블에 올리기';
  @override
  String get homeEmpty => '상자가 아직 비어 있습니다. 추가 탭에서 곡을 넣으면 여기에 꽂힙니다';

  // 홈 보기
  @override
  String get homeViewShelf => '책장으로 보기';
  @override
  String get jukeboxHint => '휠이나 화살표로 넘기고, 가운데 판을 눌러 재생합니다';
  @override
  String get homeViewCrate => '상자로 보기';
  @override
  String homeShelfPlay(String title) => '$title 재생';

  @override
  String get serverTitle => '서버 연결';
  @override
  String get serverIntro => 'Solo 서버 주소를 넣으면 이 기기에서 보관함을 듣습니다';
  @override
  String get serverAddress => '서버 주소';
  @override
  String get serverPassword => '비밀번호 (없으면 비워 둡니다)';
  @override
  String get serverConnect => '연결';
  @override
  String get serverBadAddress => '주소가 올바르지 않습니다';
  @override
  String get serverWrongPassword => '비밀번호가 맞지 않습니다';
  @override
  String get serverChange => '서버 바꾸기';
  @override
  String get androidApp => '안드로이드 앱';
  @override
  String get androidAppNote => '앱으로 들으면 화면을 꺼도 재생이 이어집니다';
  @override
  String get androidGet => '앱 받기';
  @override
  String androidBuild(String version, String size) => '버전 $version · $size';
  // 기기 연결과 관리
  @override
  String get pairScan => 'QR로 연결';
  @override
  String get pairScanHint => '웹의 연결 탭에 뜬 QR을 비춥니다';
  @override
  String get pairManual => '주소로 직접 연결';
  @override
  String get pairCameraDenied => '카메라를 쓸 수 없습니다. 설정에서 카메라 권한을 켜 주세요';
  @override
  String get pairBadCode => 'Solo 연결 QR이 아닙니다';
  @override
  String get pairConnecting => '연결하는 중입니다';
  @override
  String get pairShowTitle => '앱에서 이 QR을 찍습니다';
  @override
  String get pairNew => '새 QR';
  @override
  String get devicesTitle => '기기';
  @override
  String get pairCardNote => '폰으로 QR을 찍으면 바로 이어집니다';
  @override
  String get devicesNone => '아직 연결한 기기가 없습니다';
  @override
  String get deviceAdd => '새 기기 연결';
  @override
  String get deviceRemove => '연결 끊기';
  @override
  String get cancel => '취소';
  @override
  String get accountTitle => '계정';
  @override
  @override
  @override
  @override
  String get justNow => '방금';
  @override
  String get appSection => '앱';
  @override
  String pairExpiresIn(int secs) => '$secs초 뒤에 사라집니다';
  @override
  String pairDone(String name) => '$name 을(를) 연결했습니다';
  @override
  String deviceRemoveAsk(String name) =>
      '$name 의 연결을 끊습니다. 다시 쓰려면 QR로 새로 연결해야 합니다';
  @override
  String seenAgo(String when) => '마지막 접속 $when';
  @override
  String minutesAgo(int n) => '$n분 전';
  @override
  String hoursAgo(int n) => '$n시간 전';
  @override
  String daysAgo(int n) => '$n일 전';
  @override
  String signedInAs(String who) => '$who 로 들어와 있습니다';
  @override
  String apiFail(ApiFail what) => switch (what) {
    ApiFail.tracks => '곡 목록을 받지 못했습니다',
    ApiFail.like => '좋아요를 바꾸지 못했습니다',
    ApiFail.add => '주소를 넣지 못했습니다',
    ApiFail.upload => '파일을 올리지 못했습니다',
    ApiFail.jobs => '작업 목록을 받지 못했습니다',
    ApiFail.cancel => '작업을 멈추지 못했습니다',
    ApiFail.retry => '다시 녹음하지 못했습니다',
    ApiFail.remove => '곡을 빼지 못했습니다',
    ApiFail.restore => '곡을 되살리지 못했습니다',
    ApiFail.archive => '뺀 곡 목록을 받지 못했습니다',
    ApiFail.app => '앱 정보를 받지 못했습니다',
    ApiFail.me => '로그인 정보를 받지 못했습니다',
    ApiFail.pair => '기기를 연결하지 못했습니다',
    ApiFail.devices => '기기 목록을 받지 못했습니다',
    ApiFail.info => '곡 정보를 불러오지 못했습니다',
    ApiFail.make => '곡 만들기를 넣지 못했습니다',
    ApiFail.snippet => '문구를 저장하거나 지우지 못했습니다',
    ApiFail.download => downloadFailed,
    ApiFail.share => shareFailed,
  };
}

class _En extends S {
  const _En();
  @override
  String get tabHome => 'Home';
  @override
  String get tabLibrary => 'Library';
  @override
  String get tabPlayer => 'Play';
  @override
  String get tabAdd => 'Add';
  @override
  String get tabConnect => 'Connect';
  @override
  String get crateAll => 'All';
  @override
  String get crateLiked => 'Liked';
  @override
  String get crateSuno => 'Suno';
  @override
  String get crateUploaded => 'Uploaded';
  @override
  String libraryCount(int records, int likes) =>
      '$records ${records == 1 ? 'record' : 'records'} · $likes liked';
  @override
  String get reload => 'Try again';

  // 로딩
  @override
  String get loading => 'Loading';
  @override
  String get emptyCrate => 'No records here yet';
  @override
  String get fineLabel => 'Fine position';
  @override
  String get fineBack => 'Back 1 second';
  @override
  String get fineForward => 'Forward 1 second';
  @override
  String get lyricsLabel => 'Lyrics';
  @override
  String get hintRestart => 'Back to the start';
  @override
  String get hintPrevRecord => 'Putting the last record back on';
  @override
  String get hintNextRecord => 'Putting on the next record';
  @override
  String get noTrack => 'Nothing to play';
  @override
  String get pickFromLibrary => 'Pick a song in your library to put it here';
  @override
  String get prevTrack => 'Previous song';
  @override
  String get nextTrack => 'Next song';
  @override
  String get rewinding => 'Rewinding';
  @override
  String get forwarding => 'Fast forwarding';
  @override
  String get spunFast => 'Spun it fast';
  @override
  String get playing => 'Playing';
  @override
  String get paused => 'Paused';
  @override
  String get tapToPlay => 'Tap the record to play';
  @override
  String get playFromHere => 'Playing from here';
  @override
  String get offRecord => 'Off the record';
  @override
  String get playFromStart => 'Playing from the start';
  @override
  String get guideStart => 'Start';
  @override
  String get guideEnd => 'End';
  @override
  String get armLifted => 'Needle lifted';
  @override
  String get cannotOpen => 'Could not open this song';
  @override
  String get downloadStarted => 'Downloading the file';
  @override
  String get downloadFailed => 'Could not download the file';
  @override
  String get shuffle => 'Shuffle';
  @override
  String get shuffleOff => 'Turn off shuffle';
  @override
  String get shuffleOnHint => 'Shuffling';
  @override
  String get shuffleOffHint => 'Playing in order';
  @override
  List<String> get repeatLabels => const [
    'Repeat off',
    'Repeat all',
    'Repeat one',
  ];
  @override
  List<String> get repeatHints => const [
    'Not repeating',
    'Repeating everything',
    'Repeating this song',
  ];
  @override
  String get like => 'Like';
  @override
  String get saved => 'Saved';
  @override
  String get download => 'Download';
  @override
  String get menuPlay => 'Play';
  @override
  String get menuMore => 'More';
  @override
  String get menuExtend => 'Longer';
  @override
  String get menuRemix => 'Remix';
  @override
  String get extendNote =>
      'A longer version is sung again on the same melody, with new words for the added parts. The original stays as it is';
  @override
  String get remixNote =>
      'Keeps the melody and words, and changes the genre and instruments. The original stays as it is';
  @override
  String get extendTo => 'New length';
  @override
  String get extendSubmit => 'Make the longer version';
  @override
  String get remixSubmit => 'Make the remix';
  @override
  String get remixHint => 'e.g. as slow jazz with a female voice';
  @override
  String get makeLength => 'Length';
  @override
  String get lengthAuto => 'Auto';
  @override
  String get hearNow => 'Listen';
  @override
  String lengthOf(int seconds) {
    final (m, r) = (seconds ~/ 60, seconds % 60);
    return [if (m > 0) '$m min', if (r > 0 || m == 0) '$r s'].join(' ');
  }

  @override
  String makeStep(MakeStep step) => const [
    'Writing the lyrics',
    'Getting the music model ready',
    'Writing the score',
    'Making the sound',
  ][step.index];
  @override
  String makeStepShort(MakeStep step) =>
      const ['Lyrics', 'Ready', 'Score', 'Sound'][step.index];
  @override
  String get menuShare => 'Share';
  @override
  String get shareNote =>
      'Anyone with the link can play this song without signing in. Your other songs stay private, and the link closes by itself when time is up';
  @override
  String get shareOnNote =>
      'Sharing is on. Anyone with the link can play this song';
  @override
  String get shareOn => 'Create link';
  @override
  String get shareCopy => 'Copy link';
  @override
  String get shareOff => 'Stop sharing';
  @override
  String get shareLasts => 'How long the link works';
  @override
  String shareDays(int n) => n == 1 ? '1 day' : '$n days';
  @override
  String shareLeft(Duration d) => d.inHours >= 24
      ? '${(d.inHours / 24).round()}d left'
      : d.inHours >= 1
      ? '${d.inHours}h left'
      : 'closing soon';
  @override
  String get sharesTitle => 'Shared songs';
  @override
  String get sharesNone => 'Nothing is shared right now';
  @override
  String get serverOk => 'Connected to your server';
  @override
  String get serverOff => 'Could not reach your server';
  @override
  String serverSongs(int n) => n == 1 ? '1 song' : '$n songs';
  @override
  String get shareFailed => 'Could not change sharing';
  @override
  String get menuUnlike => 'Unlike';
  @override
  String get menuRemove => 'Remove from list';
  @override
  String get removedFromList => 'Removed from the list';
  @override
  String get eraseFile => 'Delete file';
  @override
  String get eraseNote =>
      'This deletes the song file from the server. It cannot be undone, and any shared link stops working';
  @override
  String get eraseYes => 'Delete';
  @override
  String get erased => 'File deleted';
  @override
  String get menuInfo => 'Song info';
  @override
  String get infoStyle => 'Style';
  @override
  String get infoGenre => 'Genre';
  @override
  String get infoAlbum => 'Album';
  @override
  String get infoYear => 'Year';
  @override
  String get infoLength => 'Length';
  @override
  String get infoAdded => 'Added';
  @override
  String get showLess => 'Show less';
  @override
  String get showMore => 'Show more';
  @override
  String get infoKey => 'Key';
  @override
  String get infoTempo => 'Tempo';
  @override
  String get infoSize => 'Size';
  @override
  String get infoQuality => 'Quality';
  @override
  String get infoModel => 'Suno model';
  @override
  String get infoOpenSuno => 'Open in Suno';
  @override
  String get infoNothing => 'This file has no song info';
  @override
  String get copy => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get undo => 'Undo';
  @override
  String get sleepTimer => 'Sleep timer';
  @override
  String minutesTag(int m) => '${m}m';
  @override
  String stopsIn(int m) => 'Stops in $m minutes';
  @override
  String get timerOff => 'Timer off';
  @override
  String get history => 'History';
  @override
  String get pageNext => 'Next page';
  @override
  String get pagePrevious => 'Previous page';
  @override
  String get inputHint => 'Link to a Suno song you made';
  @override
  String get submit => 'Add';
  @override
  String queued(int n) =>
      n == 1 ? 'Added 1 song to the queue' : 'Added $n songs to the queue';
  @override
  String get alreadyHave => 'Already saved or in the queue';
  @override
  String pastedFromClipboard(int n) =>
      'Pasted $n Suno link${n == 1 ? '' : 's'} from your clipboard. Tap add to record';
  @override
  String get pasteLabel => 'Paste';
  @override
  String pitchHint(String pct) => 'Pitch $pct';
  @override
  String get pitchLabel =>
      'Pitch. Drag up or down to change the speed, double tap to reset';
  @override
  String get powerLabel => 'Start and stop';
  @override
  @override
  @override
  @override
  @override
  String get jobDone => 'Saved';
  @override
  String get jobFailed => 'Failed';
  @override
  String get jobStopped => 'Stopped';
  @override
  String get jobWaiting => 'Waiting';
  @override
  @override
  String get suno => 'Suno';
  @override
  String get removeFromQueue => 'Remove from queue';
  @override
  String get retryJob => 'Record again';
  @override
  String get preparingNext => 'Getting the next song ready';
  @override
  String get idle => 'Idle';
  @override
  @override
  String recordingPct(int p) => 'Recording $p%';
  @override
  String nextCount(int n) => '$n up next';
  @override
  String get tapeHint => 'Add a link and a tape goes in';
  // 올리기
  // Make
  @override
  String get crateMade => 'Made';
  @override
  String get makeTitle => 'Make a song';
  @override
  String get makeNote =>
      'Describe a song and this server writes the lyrics and makes the sound';
  @override
  String get makeIdeaHint =>
      'e.g. Calm jazz piano for a rainy afternoon, female vocal';
  @override
  String get makeLyricsHint => 'Lyrics (leave empty to have them written)';
  @override
  String get makeInstrumental => 'No vocals';
  @override
  String get makeSubmit => 'Make';
  @override
  String get makeThemes => 'Theme';
  @override
  String get makeCount => 'Songs';
  @override
  String get makeIdeaHintTheme =>
      'Anything else you want? You can leave this empty';
  @override
  String makeSubmitCount(int n) => 'Make $n songs';
  @override
  String get makeQueued => 'Added to the queue';
  @override
  String get makeVocals => 'Vocals';
  @override
  String get makeVocalsAuto => 'Write for me';
  @override
  String get makeVocalsOwn => 'My lyrics';
  @override
  String get makeRecent => 'Recent prompts';
  @override
  String get makeAgain => 'Make again with these settings';
  @override
  String get makeSnippets => 'Snippets';
  @override
  String get snippetAdd => 'Add phrase';
  @override
  String get snippetHint => 'e.g. 80s synths';
  @override
  String get snippetSave => 'Save';
  @override
  String get snippetEdit => 'Edit snippets';
  @override
  String get snippetDone => 'Done';
  @override
  String get makeForget => 'Remove';
  @override
  String get makeClose => 'Close';
  @override
  String get makeUntitled => 'What should it sound like?';
  @override
  List<String> get snippetStarters => const [
    'female vocal',
    'male vocal',
    'calm piano',
    'acoustic guitar',
    '80s synths',
    'upbeat drums',
  ];
  @override
  String makingPct(int p) => 'Making the sound $p%';
  @override
  String get uploadTitle => 'Upload files';
  @override
  String get uploadNote =>
      'Upload songs you made or bought. mp3, m4a, flac, wav and ogg work';
  @override
  String uploading(int done, int total) => 'Uploading $done of $total';
  @override
  String uploadDone(int added, int skipped) => added > 0
      ? 'Added $added${skipped > 0 ? ', $skipped already here' : ''}'
      : 'Already on your shelf';
  @override
  String get sunoOwnNote => 'Only record Suno songs you made yourself';
  @override
  String get uploadedKind => 'Uploaded';
  @override
  String get stopJob => 'Stop this job';
  @override
  String get homeLater =>
      'The record crate you flip through comes in the next step';
  @override
  String get ownMusicNote => 'Solo only keeps songs you made or rightfully own';
  @override
  String get unreachable => 'Could not reach the server';

  // 홈
  @override
  String get homeCrateRecent => 'Recent';
  @override
  String get homeHint => 'Flip up and down, tap to pull one out';
  @override
  String get homeHintOut => 'Tap the record to put it on the turntable';
  @override
  String get homeLoad => 'Load';
  @override
  String get homeLoadLabel => 'Put it on the turntable';
  @override
  String get homeEmpty =>
      'The crate is empty for now. Songs you add in the Add tab land here.';

  // 홈 보기
  @override
  String get homeViewShelf => 'Shelf view';
  @override
  String get jukeboxHint =>
      'Scroll or use the arrow keys to flip, click the center record to play';
  @override
  String get homeViewCrate => 'Crate view';
  @override
  String homeShelfPlay(String title) => 'Play $title';

  @override
  String get serverTitle => 'Connect to a server';
  @override
  String get serverIntro =>
      'Enter your Solo server address to play your shelf on this device';
  @override
  String get serverAddress => 'Server address';
  @override
  String get serverPassword => 'Password (leave empty if none)';
  @override
  String get serverConnect => 'Connect';
  @override
  String get serverBadAddress => 'That address does not look right';
  @override
  String get serverWrongPassword => 'Wrong password';
  @override
  String get serverChange => 'Change server';
  @override
  String get androidApp => 'Android app';
  @override
  String get androidAppNote => 'The app keeps playing with the screen off';
  @override
  String get androidGet => 'Get the app';
  @override
  String androidBuild(String version, String size) =>
      'Version $version · $size';
  // 기기 연결과 관리
  @override
  String get pairScan => 'Connect with QR';
  @override
  String get pairScanHint => 'Point at the QR on the web Connect tab';
  @override
  String get pairManual => 'Connect by address';
  @override
  String get pairCameraDenied =>
      'Camera is unavailable. Allow camera access in settings';
  @override
  String get pairBadCode => 'This is not a Solo pairing QR';
  @override
  String get pairConnecting => 'Connecting';
  @override
  String get pairShowTitle => 'Scan this QR in the app';
  @override
  String get pairNew => 'New QR';
  @override
  String get devicesTitle => 'Devices';
  @override
  String get pairCardNote => 'Scan the QR with your phone to connect';
  @override
  String get devicesNone => 'No devices paired yet';
  @override
  String get deviceAdd => 'Pair a device';
  @override
  String get deviceRemove => 'Unpair';
  @override
  String get cancel => 'Cancel';
  @override
  String get accountTitle => 'Account';
  @override
  @override
  @override
  @override
  String get justNow => 'just now';
  @override
  String get appSection => 'App';
  @override
  String pairExpiresIn(int secs) => 'Expires in ${secs}s';
  @override
  String pairDone(String name) => 'Paired $name';
  @override
  String deviceRemoveAsk(String name) =>
      'Unpair $name? It will need a new QR to connect again';
  @override
  String seenAgo(String when) => 'Last seen $when';
  @override
  String minutesAgo(int n) => '${n}m ago';
  @override
  String hoursAgo(int n) => '${n}h ago';
  @override
  String daysAgo(int n) => '${n}d ago';
  @override
  String signedInAs(String who) => 'Signed in as $who';
  @override
  String apiFail(ApiFail what) => switch (what) {
    ApiFail.tracks => 'Could not load your songs',
    ApiFail.like => 'Could not change the like',
    ApiFail.add => 'Could not add that link',
    ApiFail.upload => 'Could not upload the file',
    ApiFail.jobs => 'Could not load the jobs',
    ApiFail.cancel => 'Could not stop the job',
    ApiFail.retry => 'Could not record it again',
    ApiFail.remove => 'Could not remove the song',
    ApiFail.restore => 'Could not restore the song',
    ApiFail.archive => 'Could not load removed songs',
    ApiFail.app => 'Could not load the app details',
    ApiFail.me => 'Could not check who is signed in',
    ApiFail.pair => 'Could not pair the device',
    ApiFail.devices => 'Could not load the devices',
    ApiFail.info => 'Could not load song info',
    ApiFail.make => 'Could not start making the song',
    ApiFail.snippet => "Couldn't update your phrases",
    ApiFail.download => downloadFailed,
    ApiFail.share => shareFailed,
  };
}

class _Ja extends S {
  const _Ja();
  @override
  String get tabHome => 'ホーム';
  @override
  String get tabLibrary => 'ライブラリ';
  @override
  String get tabPlayer => '再生';
  @override
  String get tabAdd => '追加';
  @override
  String get tabConnect => '連携';
  @override
  String get crateAll => 'すべて';
  @override
  String get crateLiked => 'いいね';
  @override
  String get crateSuno => 'Suno';
  @override
  String get crateUploaded => 'アップロード';
  @override
  String libraryCount(int records, int likes) => 'レコード $records枚 · いいね $likes';
  @override
  String get reload => 'もう一度読み込む';

  // 로딩
  @override
  String get loading => '読み込んでいます';
  @override
  String get emptyCrate => 'ここにはまだレコードがありません';
  @override
  String get fineLabel => '細かい位置調整';
  @override
  String get fineBack => '1秒戻る';
  @override
  String get fineForward => '1秒進む';
  @override
  String get lyricsLabel => '歌詞';
  @override
  String get hintRestart => '最初に戻しました';
  @override
  String get hintPrevRecord => '前のレコードを戻します';
  @override
  String get hintNextRecord => '次のレコードをのせます';
  @override
  String get noTrack => '曲がありません';
  @override
  String get pickFromLibrary => 'ライブラリで曲を選ぶとここにのります';
  @override
  String get prevTrack => '前の曲';
  @override
  String get nextTrack => '次の曲';
  @override
  String get rewinding => '巻き戻し中';
  @override
  String get forwarding => '早送り中';
  @override
  String get spunFast => '勢いよく回しました';
  @override
  String get playing => '再生中';
  @override
  String get paused => '止めました';
  @override
  String get tapToPlay => 'レコードをタップすると再生します';
  @override
  String get playFromHere => 'ここから再生します';
  @override
  String get offRecord => 'レコードの外です';
  @override
  String get playFromStart => '最初から再生します';
  @override
  String get guideStart => '最初';
  @override
  String get guideEnd => '最後';
  @override
  String get armLifted => '針を上げました';
  @override
  String get cannotOpen => '曲を開けませんでした';
  @override
  String get downloadStarted => 'ファイルを保存します';
  @override
  String get downloadFailed => 'ファイルを保存できませんでした';
  @override
  String get shuffle => 'シャッフル';
  @override
  String get shuffleOff => 'シャッフルをオフ';
  @override
  String get shuffleOnHint => 'シャッフルで再生します';
  @override
  String get shuffleOffHint => '順番に再生します';
  @override
  List<String> get repeatLabels => const ['リピートオフ', '全曲リピート', '1曲リピート'];
  @override
  List<String> get repeatHints => const [
    'リピートしません',
    '全曲をリピートします',
    'この曲だけリピートします',
  ];
  @override
  String get like => 'いいね';
  @override
  String get saved => '保存済み';
  @override
  String get download => 'ファイルを保存';
  @override
  String get menuPlay => '再生';
  @override
  String get menuMore => 'その他';
  @override
  String get menuExtend => 'もっと長く';
  @override
  String get menuRemix => 'リミックス';
  @override
  String get extendNote =>
      '同じメロディーで長いバージョンを新しく歌います。増えた部分の歌詞は新しく書き、元の曲はそのまま残します';
  @override
  String get remixNote => 'メロディーと歌詞はそのままに、ジャンルと楽器を変えます。元の曲はそのまま残します';
  @override
  String get extendTo => '新しい長さ';
  @override
  String get extendSubmit => '長いバージョンを作る';
  @override
  String get remixSubmit => 'リミックスを作る';
  @override
  String get remixHint => '例: ゆっくりしたジャズで、女性ボーカル';
  @override
  String get makeLength => '曲の長さ';
  @override
  String get lengthAuto => 'おまかせ';
  @override
  String get hearNow => '聴く';
  @override
  String lengthOf(int seconds) {
    final (m, r) = (seconds ~/ 60, seconds % 60);
    return [if (m > 0) '$m分', if (r > 0 || m == 0) '$r秒'].join();
  }

  @override
  String makeStep(MakeStep step) =>
      const ['歌詞を書いています', '音楽モデルを準備中', '楽譜を書いています', '音を作っています'][step.index];
  @override
  String makeStepShort(MakeStep step) =>
      const ['歌詞', '準備', '楽譜', '音'][step.index];
  @override
  String get menuShare => '共有';
  @override
  String get shareNote => 'リンクを知っている人は、ログインせずにこの曲を聴けます。ほかの曲は見えず、期限が過ぎると自動で閉じます';
  @override
  String get shareOnNote => '共有中です。リンクを知っている人は誰でもこの曲を聴けます';
  @override
  String get shareOn => '共有リンクを作る';
  @override
  String get shareCopy => 'リンクをコピー';
  @override
  String get shareOff => '共有をやめる';
  @override
  String get shareLasts => 'リンクの有効期間';
  @override
  String shareDays(int n) => '$n 日';
  @override
  String shareLeft(Duration d) => d.inHours >= 24
      ? '残り ${(d.inHours / 24).round()} 日'
      : d.inHours >= 1
      ? '残り ${d.inHours} 時間'
      : 'まもなく終了';
  @override
  String get sharesTitle => '共有中の曲';
  @override
  String get sharesNone => '公開中の曲はありません';
  @override
  String get serverOk => 'サーバーに接続しています';
  @override
  String get serverOff => 'サーバーに接続できませんでした';
  @override
  String serverSongs(int n) => 'ライブラリ $n 曲';
  @override
  String get shareFailed => '共有を変更できませんでした';
  @override
  String get menuUnlike => 'いいね解除';
  @override
  String get menuRemove => 'リストから外す';
  @override
  String get removedFromList => 'リストから外しました';
  @override
  String get eraseFile => 'ファイルごと削除';
  @override
  String get eraseNote => 'サーバーからこの曲のファイルを削除します。元に戻せず、共有リンクも開けなくなります';
  @override
  String get eraseYes => '削除';
  @override
  String get erased => 'ファイルを削除しました';
  @override
  String get menuInfo => '曲の情報';
  @override
  String get infoStyle => 'スタイル';
  @override
  String get infoGenre => 'ジャンル';
  @override
  String get infoAlbum => 'アルバム';
  @override
  String get infoYear => '年';
  @override
  String get infoLength => '長さ';
  @override
  String get infoAdded => '追加した日';
  @override
  String get showLess => '閉じる';
  @override
  String get showMore => 'もっと見る';
  @override
  String get infoKey => 'キー';
  @override
  String get infoTempo => 'テンポ';
  @override
  String get infoSize => 'サイズ';
  @override
  String get infoQuality => '音質';
  @override
  String get infoModel => 'Suno モデル';
  @override
  String get infoOpenSuno => 'Suno で開きます';
  @override
  String get infoNothing => 'このファイルには曲の情報がありません';
  @override
  String get copy => 'コピー';
  @override
  String get copied => 'コピーしました';
  @override
  String get undo => '元に戻す';
  @override
  String get sleepTimer => 'スリープタイマー';
  @override
  String minutesTag(int m) => '$m分';
  @override
  String stopsIn(int m) => '$m分後に止まります';
  @override
  String get timerOff => 'タイマーをオフにしました';
  @override
  String get history => '履歴';
  @override
  String get pageNext => '次のページ';
  @override
  String get pagePrevious => '前のページ';
  @override
  String get inputHint => '自分で作った Suno の曲のリンク';
  @override
  String get submit => '追加';
  @override
  String queued(int n) => '$n曲をキューに入れました';
  @override
  String get alreadyHave => '保存済みか、すでにキューにある曲です';
  @override
  String pastedFromClipboard(int n) => 'コピーしたSunoのリンクを$n件入れました。追加を押すと録音します';
  @override
  String get pasteLabel => '貼り付け';
  @override
  String pitchHint(String pct) => 'ピッチ $pct';
  @override
  String get pitchLabel => 'ピッチ。上下にドラッグして速さを変え、ダブルタップで元に戻します';
  @override
  String get powerLabel => 'スタートとストップ';
  @override
  @override
  @override
  @override
  @override
  String get jobDone => '保存しました';
  @override
  String get jobFailed => '失敗しました';
  @override
  String get jobStopped => '止めました';
  @override
  String get jobWaiting => '待機中';
  @override
  @override
  String get suno => 'Suno';
  @override
  String get removeFromQueue => 'キューから外す';
  @override
  String get retryJob => 'もう一度録音';
  @override
  String get preparingNext => '次の曲を準備しています';
  @override
  String get idle => '待機中';
  @override
  @override
  String recordingPct(int p) => '録音中 $p%';
  @override
  String nextCount(int n) => '次の$n曲';
  @override
  String get tapeHint => 'リンクを入れるとテープが入ります';
  // 올리기
  // 作る
  @override
  String get crateMade => '作った曲';
  @override
  String get makeTitle => '曲を作る';
  @override
  String get makeNote => 'どんな曲か書くと、このサーバーが歌詞と音を作ります';
  @override
  String get makeIdeaHint => '例: 雨の午後に聴く穏やかなジャズピアノ、女性ボーカル';
  @override
  String get makeLyricsHint => '歌詞（空ならこちらで書きます）';
  @override
  String get makeInstrumental => 'ボーカルなし';
  @override
  String get makeSubmit => '作る';
  @override
  String get makeThemes => 'テーマ';
  @override
  String get makeCount => '曲数';
  @override
  String get makeIdeaHintTheme => 'ほかに希望があれば書きます。空のままでも作れます';
  @override
  String makeSubmitCount(int n) => '$n曲作る';
  @override
  String get makeQueued => 'キューに入れました';
  @override
  String get makeVocals => 'ボーカル';
  @override
  String get makeVocalsAuto => '歌詞はおまかせ';
  @override
  String get makeVocalsOwn => '自分で書く';
  @override
  String get makeRecent => '最近のプロンプト';
  @override
  String get makeAgain => 'この設定でもう一度作る';
  @override
  String get makeSnippets => 'スニペット';
  @override
  String get snippetAdd => 'フレーズを追加';
  @override
  String get snippetHint => '例: 80年代シンセ';
  @override
  String get snippetSave => '保存';
  @override
  String get snippetEdit => 'スニペットを整理';
  @override
  String get snippetDone => '完了';
  @override
  String get makeForget => '削除';
  @override
  String get makeClose => '閉じる';
  @override
  String get makeUntitled => 'どんな曲にしますか？';
  @override
  List<String> get snippetStarters => const [
    '女性ボーカル',
    '男性ボーカル',
    '穏やかなピアノ',
    'アコースティックギター',
    '80年代シンセ',
    'ノリのいいビート',
  ];
  @override
  String makingPct(int p) => '音を作っています $p%';
  @override
  String get uploadTitle => 'ファイルをアップロード';
  @override
  String get uploadNote =>
      '自分で作った曲や購入した曲のファイルを入れます。mp3、m4a、flac、wav、ogg に対応しています';
  @override
  String uploading(int done, int total) => '$total曲中 $done曲をアップロード中';
  @override
  String uploadDone(int added, int skipped) => added > 0
      ? '$added曲を追加しました${skipped > 0 ? '、$skipped曲はすでにあります' : ''}'
      : 'すでにある曲です';
  @override
  String get sunoOwnNote => 'Suno で自分が作った曲だけを録音します';
  @override
  String get uploadedKind => 'アップロード';
  @override
  String get stopJob => 'この作業を止める';
  @override
  String get homeLater => 'レコード箱をめくる画面は次の段階で作ります';
  @override
  String get ownMusicNote => 'Solo には自分で作った曲と正当に持っている曲だけを入れます';
  @override
  String get unreachable => 'サーバーにつながりませんでした';

  // 홈
  @override
  String get homeCrateRecent => '最近';
  @override
  String get homeHint => '上下にめくって、タップで取り出します';
  @override
  String get homeHintOut => 'レコードをタップするとターンテーブルにのせます';
  @override
  String get homeLoad => 'のせる';
  @override
  String get homeLoadLabel => 'ターンテーブルにのせる';
  @override
  String get homeEmpty => '箱はまだ空です。追加タブで曲を入れるとここに並びます';

  // 홈 보기
  @override
  String get homeViewShelf => '棚で見る';
  @override
  String get jukeboxHint => 'ホイールか矢印キーでめくり、真ん中のレコードを押すと再生します';
  @override
  String get homeViewCrate => '箱で見る';
  @override
  String homeShelfPlay(String title) => '$titleを再生';

  @override
  String get serverTitle => 'サーバーに接続';
  @override
  String get serverIntro => 'Solo サーバーのアドレスを入れると、この端末でライブラリを聴けます';
  @override
  String get serverAddress => 'サーバーのアドレス';
  @override
  String get serverPassword => 'パスワード (なければ空のまま)';
  @override
  String get serverConnect => '接続';
  @override
  String get serverBadAddress => 'アドレスが正しくありません';
  @override
  String get serverWrongPassword => 'パスワードが違います';
  @override
  String get serverChange => 'サーバーを変える';
  @override
  String get androidApp => 'Android アプリ';
  @override
  String get androidAppNote => 'アプリなら画面を消しても再生が続きます';
  @override
  String get androidGet => 'アプリを入手';
  @override
  String androidBuild(String version, String size) => 'バージョン $version · $size';
  // 기기 연결과 관리
  @override
  String get pairScan => 'QR で接続';
  @override
  String get pairScanHint => 'Web の連携タブに出た QR を映します';
  @override
  String get pairManual => 'アドレスで接続';
  @override
  String get pairCameraDenied => 'カメラを使えません。設定でカメラを許可してください';
  @override
  String get pairBadCode => 'Solo の接続 QR ではありません';
  @override
  String get pairConnecting => '接続しています';
  @override
  String get pairShowTitle => 'アプリでこの QR を読み取ります';
  @override
  String get pairNew => '新しい QR';
  @override
  String get devicesTitle => '端末';
  @override
  String get pairCardNote => 'スマホで QR を読むとすぐにつながります';
  @override
  String get devicesNone => '接続した端末はまだありません';
  @override
  String get deviceAdd => '端末を追加';
  @override
  String get deviceRemove => '接続を解除';
  @override
  String get cancel => 'キャンセル';
  @override
  String get accountTitle => 'アカウント';
  @override
  @override
  @override
  @override
  String get justNow => 'たった今';
  @override
  String get appSection => 'アプリ';
  @override
  String pairExpiresIn(int secs) => '$secs 秒後に消えます';
  @override
  String pairDone(String name) => '$name を接続しました';
  @override
  String deviceRemoveAsk(String name) => '$name の接続を解除します。再び使うには QR で接続し直します';
  @override
  String seenAgo(String when) => '最終接続 $when';
  @override
  String minutesAgo(int n) => '$n 分前';
  @override
  String hoursAgo(int n) => '$n 時間前';
  @override
  String daysAgo(int n) => '$n 日前';
  @override
  String signedInAs(String who) => '$who でログインしています';
  @override
  String apiFail(ApiFail what) => switch (what) {
    ApiFail.tracks => '曲の一覧を読み込めませんでした',
    ApiFail.like => 'いいねを変更できませんでした',
    ApiFail.add => 'リンクを追加できませんでした',
    ApiFail.upload => 'ファイルをアップロードできませんでした',
    ApiFail.jobs => '作業の一覧を読み込めませんでした',
    ApiFail.cancel => '作業を止められませんでした',
    ApiFail.retry => 'もう一度録音できませんでした',
    ApiFail.remove => '曲を外せませんでした',
    ApiFail.restore => '曲を戻せませんでした',
    ApiFail.archive => '外した曲の一覧を読み込めませんでした',
    ApiFail.app => 'アプリの情報を取得できませんでした',
    ApiFail.me => 'ログイン情報を取得できませんでした',
    ApiFail.pair => '端末を接続できませんでした',
    ApiFail.devices => '端末の一覧を取得できませんでした',
    ApiFail.info => '曲の情報を読み込めませんでした',
    ApiFail.make => '曲づくりを始められませんでした',
    ApiFail.snippet => 'フレーズを更新できませんでした',
    ApiFail.download => downloadFailed,
    ApiFail.share => shareFailed,
  };
}
