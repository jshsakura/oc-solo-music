# Solo

수노(Suno)에서 내가 만든 곡은 녹음하고, 내가 만들었거나 산 곡 파일은 올려서 서버에 모아 두고, 폰과 PC 에서 나만 듣는 재생기로 내려주는 셀프호스팅 앱입니다.

A self-hosted personal music player. Paste a link to a Suno song you made, or upload audio files you made or bought. The server keeps them and you listen from your own phone or computer, including iPhone with the screen off.

## 무엇을 하나

- 수노 곡 주소를 넣으면 컨테이너 안의 헤드리스 크롬이 곡을 실시간으로 재생해 녹음하고 MP3 로 저장합니다. 제목, 아티스트, 태그, 길이, 표지도 함께 가져옵니다.
- 가진 곡 파일(mp3, m4a, flac, wav, ogg, opus, aac)을 올리면 mp3 와 m4a 는 그대로, 나머지는 mp3 로 바꿔 둡니다. 제목, 아티스트, 표지는 파일 안의 태그에서 가져옵니다.
- 곡 정보(제목, 장르, 가사, 표지, 수노에서 만든 정보)와 좋아요는 곡 파일 안의 태그에 둡니다. 파일만 다른 보관함으로 옮겨도 정보가 따라갑니다. `solo.db` 는 태그를 빠르게 읽으려고 둔 캐시라서 지워도 파일에서 다시 만듭니다. 앱에서 곡을 빼면 파일은 지우지 않고 `archive/` 폴더로 옮깁니다.
- 재생기는 설치 없이 쓰는 웹앱(PWA)입니다. 아이폰 사파리에서 화면을 꺼도 다음 곡으로 넘어가며 이어 재생되고, 잠금 화면 컨트롤과 표지가 나옵니다.
- 네트워크가 끊기면 다음 곡으로 넘기지 않고 끊긴 자리부터 다시 받습니다.

## 곡 만들기 (선택)

서버에 [ACE Music V1 Flash](https://github.com/ACE-Music/ACE-Music-V1-Flash)와 GLM API 키가 있으면 추가 탭에 **곡 만들기** 카드가 나옵니다. 어떤 곡인지 한두 줄로 적으면 GLM 이 제목, 곡 설명, 가사를 쓰고, 같은 서버의 ACE 가 소리를 만들어 보관함의 "만든 곡" 상자에 넣습니다. 가사를 직접 쓰면 그대로 부르고, 연주곡도 고를 수 있습니다.

- ACE 는 곡을 만들 때만 Solo 가 띄우고 끝나면 끕니다. 컨테이너 안의 루프백에서만 듣고 밖으로 열지 않습니다.
- 그래픽 카드를 ComfyUI 와 함께 쓴다면 `SOLO_COMFY_URL` 을 정합니다. Solo 는 ComfyUI 의 대기열이 빌 때까지 기다렸다가 `/free` 로 모델을 내리게 한 뒤 ACE 를 띄웁니다. ComfyUI 는 다음 작업 때 모델을 다시 올립니다.
- ComfyUI 가 먼저입니다. 곡을 만드는 중이든 켜 둔 채 쉬는 중이든 ComfyUI 에 일이 들어오면 ACE 를 10초 안에 끄고 카드를 통째로 내줍니다. ComfyUI 가 90초 동안 조용해지면 그 곡을 처음부터 다시 만듭니다.
- 곡을 마친 ACE 는 `SOLO_ACE_LINGER` 초(기본 90) 동안 켜 둡니다. 대기열에 쌓인 다음 곡은 모델을 다시 올리지 않고 바로 시작합니다.
- 만들기 창을 열면 모델을 미리 올려(`POST /api/make/warm`) 적는 동안 준비를 마칩니다. ComfyUI 가 일하는 중이면 올리지 않습니다.
- 소리가 나오기 시작하면 다 만들어지기 전에도 `GET /api/audio/ace-<작업 id>` 로 앞부분부터 듣습니다. 작업의 `stage`(writing, preparing, composing, sounding)와 `heard`(초)로 어디까지 왔는지 압니다.
- 길이는 10초에서 10분까지 정할 수 있습니다(`duration`).
- 만든 곡은 곡 메뉴에서 더 길게 늘이거나(`{"mode": "extend", "origin": 곡 id, "duration": 초}`) 리믹스합니다(`{"mode": "remix", "origin": 곡 id, "idea": 글}`). ACE 가 `SOLO_ACE_OUT` 에 남긴 악보를 따라 새로 부르므로 그 폴더를 지우면 할 수 없습니다. 원래 곡은 그대로 둡니다.
- 표지는 GLM 이 적은 장면을 ComfyUI 의 FLUX.2 klein 이 그립니다. ComfyUI 가 없거나 못 그리면 ACE 의 표지를 씁니다. 모델 이름은 `SOLO_COVER_MODEL`, `SOLO_COVER_TEXT_MODEL`, `SOLO_COVER_VAE` 로 바꿉니다.
- 녹음과 곡 만들기는 한 대기열에서 한 곡씩 차례로 돕니다.

| 변수 | 설명 |
|---|---|
| `ZAI_API_KEY` | z.ai GLM API 키. 없으면 곡 만들기가 꺼집니다 |
| `SOLO_GLM_MODEL` | 가사와 곡 설명을 쓸 모델(기본 `glm-5.3`) |
| `SOLO_ACE_BIN` | `acemusic` 프로그램 경로. 없으면 곡 만들기가 꺼집니다 |
| `SOLO_ACE_MODELS`, `SOLO_ACE_OUT` | ACE 모델 폴더와 ACE 가 곡을 남기는 폴더 |
| `SOLO_ACE_UID`, `SOLO_ACE_GID`, `SOLO_ACE_HOME` | ACE 를 띄울 사용자와 그 홈(캐시 위치) |
| `SOLO_COMFY_URL` | 그래픽 카드를 함께 쓰는 ComfyUI 주소 |
| `SOLO_ACE_LINGER` | 곡을 마친 ACE 를 켜 두는 초. 0 이면 곡마다 끕니다 |

### 최근 프롬프트와 스니펫

곡 만들기 창은 최근에 쓴 프롬프트 20개와 직접 저장한 스니펫 40개를 서버에 기억합니다(`GET /api/prompts`). 로그인한 계정별로 나뉘어 남에게 보이지 않고, 작업 목록에서도 남이 부탁한 내용은 빠집니다.
QR 로 연결한 기기는 QR 을 띄운 계정의 것을 같이 씁니다. 이 기능이 생기기 전에 연결한 기기는 따로 기억하므로, 같이 쓰려면 QR 로 다시 연결합니다.
적던 내용은 그 기기에만 남고, 대기열에 넣으면 비웁니다.

### 한 곡만 공유하기

곡 메뉴의 공유로 링크를 만들면, 링크를 아는 사람은 로그인 없이 그 곡 하나를 듣습니다. 다른 곡과 보관함은 열리지 않습니다. 공유를 끄거나 곡을 목록에서 빼면 바로 닫히고, 다시 켜면 새 링크가 나옵니다.
Cloudflare Access 뒤에 두었다면 `/s` 경로만 우회(bypass)하게 합니다. 서버가 링크마다 열쇠를 확인합니다. 브라우저로 들려주는 것이라 듣는 사람이 소리를 저장하는 것까지 막지는 못합니다.

### 테마와 엔진으로 쓰기

곡 만들기에는 테마가 있습니다(`GET /api/themes`). 게임 필드·전투·마을·보스, 카페, 집중, 잠잘 때, 고양이, 비 오는 날, 드라이브, 파티, 발라드, 시티팝입니다.
테마만 골라도 만들 수 있고, 같은 테마로 여러 곡을 한 번에 넣으면 곡마다 빠르기, 이끄는 악기, 분위기를 다르게 골라 서로 다른 곡이 나옵니다.
게임 테마는 기본이 연주곡이고 90초 안팎이라 반복해서 틀기 좋습니다. 테마를 더하려면 `app/themes.py` 의 `THEMES` 에 한 줄을 넣습니다.

다른 앱이나 게임은 Solo 를 곡 엔진으로 씁니다. 기기 토큰(연결 탭의 QR 로 받은 것)을 `Authorization: Bearer` 로 붙입니다.

```sh
# 전투 음악 3곡을 대기열에 넣습니다. 곡마다 작업 id 가 돌아옵니다.
curl -s -X POST https://solo.example.com/api/make -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"theme": "game-battle", "count": 3}'
# {"id": "a1b2c3", "ids": ["a1b2c3", "d4e5f6", "0718293a"]}

# 작업 하나의 상태입니다. status 가 done 이 되면 track 에 곡 id 가 들어갑니다.
curl -s https://solo.example.com/api/jobs/a1b2c3 -H "Authorization: Bearer $TOKEN"

# 곡 파일을 받습니다.
curl -s -o battle.mp3 https://solo.example.com/api/download/ace-a1b2c3 -H "Authorization: Bearer $TOKEN"
```

| 칸 | 뜻 |
|---|---|
| `theme` | 테마 id. 비우면 `idea` 만으로 만듭니다 |
| `idea` | 곡 설명. 테마가 있으면 덧붙이는 바람이고 비워도 됩니다 |
| `count` | 한 번에 넣는 곡 수, 1~8 |
| `instrumental` | 연주곡인지. 빼면 테마의 기본을 따릅니다 |
| `duration` | 길이(초), 10~600. 빼면 테마의 기본이나 모델이 정합니다 |
| `lyrics` | 직접 쓴 가사. 있으면 그대로 부릅니다 |

## 담는 곡의 범위

Solo 는 **내가 만든 곡과 정당하게 가진 곡만** 담는 개인용 재생기입니다.

- 수노 녹음은 본인이 만든 곡에만 씁니다. 로그인 쿠키나 암호화 키를 다루지 않고 비로그인 공개 재생을 한 번에 한 곡씩 녹음합니다. 유료 플랜이라면 수노가 내주는 공식 다운로드 파일을 올리는 쪽을 권합니다.
- 다른 스트리밍 서비스(유튜브 등)에서 음원을 받아 오는 기능은 없습니다. 예전 버전에 있던 유튜브 받기는 서비스 약관과 기술적 보호조치 우회 문제로 뺐습니다.
- 서버는 본인 기기에서만 듣도록 둡니다. 남과 계정을 나눠 스트리밍하는 것은 사적 이용의 범위를 벗어날 수 있습니다.

## 실행

```bash
cp .env.example .env      # 필요하면 값 수정
docker compose up -d
```

`http://<서버 주소>:8000` 으로 엽니다. 이미지는 `ghcr.io/jshsakura/oc-solo-music:latest` 입니다(linux/amd64).

| 변수 | 기본값 | 설명 |
|---|---|---|
| `SOLO_PORT` | `8000` | 호스트에 여는 포트 |
| `SOLO_LIBRARY` | `./library` | 곡과 표지를 두는 폴더. 캐시 `solo.db` 도 여기 생깁니다 |
| `SOLO_PASSWORD` | 비어 있음 | 정하면 모든 요청에 HTTP Basic 인증을 겁니다(사용자 이름은 아무거나) |
| `TZ` | `Asia/Seoul` | 시간대 |
| `SOLO_PUBLIC_URL` | 비어 있음 | 밖에서 여는 주소(예: `https://solo.example.com`). QR 과 공유 링크에 이 주소를 넣습니다. 비우면 요청이 들어온 주소를 씁니다 |
| `SOLO_ACCESS_TEAM`, `SOLO_ACCESS_AUD` | 비어 있음 | Cloudflare Access 뒤에 둘 때의 팀 주소(`<팀>.cloudflareaccess.com`)와 앱의 AUD 태그. 둘 다 정하면 서버가 Access 의 서명을 직접 확인합니다 |

**인터넷에 직접 열 때는 `SOLO_PASSWORD` 를 반드시 정하세요.** 비밀번호가 없으면 주소를 아는 누구나 곡을 지우거나 녹음을 걸 수 있습니다. 앞단에 다른 인증(예: Cloudflare Access, VPN)이 있으면 비워 둬도 됩니다.

비밀번호를 5분 안에 10번 틀린 주소는 남은 시간 동안 비밀번호로 들어올 수 없습니다(응답 429). QR 로 연결한 기기는 그대로 됩니다. 리버스 프록시 뒤에서는 모든 요청이 프록시의 주소로 보이므로, `FORWARDED_ALLOW_IPS` 에 프록시의 주소를 넣어 uvicorn 이 실제 주소를 읽게 합니다.

### 인증은 세 가지입니다

| 길 | 쓰는 곳 | 권한 |
|---|---|---|
| 비밀번호(`SOLO_PASSWORD`) | 집 안이나 VPN 에서 브라우저로 열 때 | 주인 |
| Cloudflare Access | 인터넷에 열 때. 화면은 Access 가 지키고, `/api` 는 Access 를 우회시킨 뒤 서버가 Access 의 JWT 를 확인합니다 | 주인 |
| 기기 토큰 | 연결 탭의 QR 을 앱으로 찍어 받습니다. 서버에는 토큰의 해시만 남습니다 | 듣기, 곡 추가, 곡 만들기. 기기를 연결하거나 끊지는 못합니다 |

아무것도 정하지 않으면 인증 없이 열립니다. 집 안에서만 쓸 때의 기본입니다.

녹음용 크롬이 공유 메모리를 쓰므로 `shm_size: 1gb` 를 유지하세요.

## 아이폰에서

사파리로 연 뒤 공유 → 홈 화면에 추가 하면 주소창 없이 앱처럼 열립니다. 백그라운드 재생은 사파리의 기본 오디오 재생에 맡깁니다.

## 개발

서버는 `app/`(FastAPI), 화면은 `client/`(Flutter, 웹과 안드로이드가 같은 코드)입니다.

```bash
pip install -r requirements.txt -r requirements-dev.txt
python -m pytest -q
SOLO_LIB=./library uvicorn app.main:app --reload

cd client
flutter pub get
flutter analyze && flutter test
flutter run -d chrome          # 서버 주소는 첫 화면에서 넣습니다
```

Flutter 판은 `Dockerfile` 과 `.github/workflows/docker-build.yml` 에 적힌 것과 맞춥니다.

녹음까지 해 보려면 호스트에 Google Chrome 과 ffmpeg 가 있어야 합니다.

## 라이선스

MIT
