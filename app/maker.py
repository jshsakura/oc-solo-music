"""곡을 새로 만듭니다. 곡 설명과 가사는 GLM 이 쓰고, 소리는 같은 서버의 ACE Music V1 Flash 가 만듭니다.

ACE 는 이 서버 프로세스가 곡을 만들 때만 띄우고 끝나면 내립니다. 그래픽 카드 하나를 ComfyUI 와 나눠 쓰므로
ComfyUI 의 대기열이 빌 때까지 기다렸다가 모델을 내리게 하고, ACE 를 띄워 곡을 만든 뒤 ACE 를 끕니다.
ACE 는 이 컨테이너의 루프백(127.0.0.1)에서만 듣고, 바깥에서는 닿지 않습니다.

곡 하나를 만드는 순서:
    write_song   GLM 이 제목, 곡 설명(영어), 가사, 표지에 그릴 장면을 씁니다
    free_gpu     ComfyUI 가 놀 때까지 기다렸다가 모델을 내립니다
    Ace.start    ACE 를 띄우고 모델이 다 올라올 때까지 기다립니다
    Ace.render   곡을 만듭니다. 만들어진 앞부분은 live.LiveMp3 로 바로 들을 수 있습니다
    Ace.stop     ACE 를 끄고 그래픽 카드 메모리를 돌려줍니다
"""

from __future__ import annotations

import asyncio
import json
import os
import re
import shutil
import signal
import subprocess
import time
import urllib.error
import urllib.request
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from pathlib import Path

from . import live, tags

GLM_URL = os.environ.get("SOLO_GLM_URL", "https://api.z.ai/api/coding/paas/v4/chat/completions")
GLM_MODEL = os.environ.get("SOLO_GLM_MODEL", "glm-5.3")
GLM_KEY = os.environ.get("ZAI_API_KEY", "")
ACE_BIN = os.environ.get("SOLO_ACE_BIN", "")
ACE_MODELS = os.environ.get("SOLO_ACE_MODELS", "")
ACE_OUT = os.environ.get("SOLO_ACE_OUT", "")
ACE_PORT = int(os.environ.get("SOLO_ACE_PORT", "23765"))
COMFY_URL = os.environ.get("SOLO_COMFY_URL", "").rstrip("/")
# 컨테이너는 root 로 돌지만 ACE 폴더는 호스트 사용자 것입니다. ACE 를 그 사용자로 띄워 폴더 주인을 섞지 않습니다.
ACE_UID = int(os.environ["SOLO_ACE_UID"]) if os.environ.get("SOLO_ACE_UID") else None
ACE_GID = int(os.environ["SOLO_ACE_GID"]) if os.environ.get("SOLO_ACE_GID") else None
# ACE 와 그 아래 라이브러리(triton, flashinfer)가 홈 아래에 캐시를 둡니다. 비우면 서버의 홈을 그대로 씁니다.
ACE_HOME = os.environ.get("SOLO_ACE_HOME", "")
ACE_LOG = os.environ.get("SOLO_ACE_LOG", "")
# ACE 의 10GB 모드는 두 모델을 합쳐 8.4GiB 를 씁니다. 여유를 조금 두고 이만큼 비어야 띄웁니다.
NEED_FREE_MIB = int(os.environ.get("SOLO_ACE_NEED_MIB", "9000"))

CAPTION_MAX = 600
SCENE_MAX = 400
SONG_TEXT_MAX = 4000  # ACE 는 곡 설명과 가사를 합쳐 4,096 자까지 읽습니다
IDEA_MAX = 2000
GPU_WAIT_SECONDS = 30 * 60
LOAD_SECONDS = 20 * 60
RENDER_SECONDS = 40 * 60
POLL_SECONDS = 2.0
MAX_YIELDS = 6               # ComfyUI 에 자리를 내준 뒤 다시 시도하는 횟수
YIELD_GRACE_SECONDS = 10     # 자리를 내줄 때는 ACE 가 스스로 꺼지기를 오래 기다리지 않습니다
COMFY_QUIET_SECONDS = 90     # 자리를 내준 뒤에는 ComfyUI 가 이만큼 조용해야 카드를 되찾습니다. 사진은 몇 장씩 이어서 찍습니다
# 곡을 마친 ACE 를 이만큼 켜 둡니다. 대기열의 다음 곡은 모델을 다시 올리지 않고 바로 시작합니다. 0 이면 곡마다 끕니다.
LINGER_SECONDS = float(os.environ.get("SOLO_ACE_LINGER", "90"))
DONE = ("complete", "stopped", "failed", "paused")


class MakeError(Exception):
    """화면에 보여 줄 실패입니다. code 는 messages 의 문구 코드입니다."""

    def __init__(self, code: str, **args) -> None:
        super().__init__(code)
        self.code = code
        self.args_ = args


def enabled() -> bool:
    return bool(ACE_BIN and GLM_KEY)


@dataclass(frozen=True)
class Song:
    title: str
    caption: str
    lyrics: str
    language: str
    scene: str = ""  # 표지에 그릴 장면(영어)


# ---------------------------------------------------------------- GLM 이 곡을 씁니다

SYSTEM = """You write songs for ACE Music V1 Flash, a text-to-music model.
Reply with one JSON object and nothing else:
{"title": "...", "caption": "...", "lyrics": "...", "language": "xx", "cover": "..."}

title: a short song title in the language of the lyrics.
caption: in English, 150 to 500 characters, describing only what a listener hears:
  a specific genre and style, the voice (gender, register, manner), the instruments that carry the song,
  mood and how the energy moves, production, and a tempo such as "96 BPM".
  Describe the sound; never name an artist. Avoid contradictions. For an instrumental say "instrumental".
lyrics: lines grouped into sections, each section starting with a tag in square brackets and a short
  arrangement note after a dash, such as "[Verse 1 - Soft Female Vocal, Piano Only]".
  Use [Intro], [Verse 1], [Pre-Chorus], [Chorus], [Verse 2], [Bridge], [Final Chorus], [Outro] and the like.
  Number repeated verses and write the chorus words out again every time the chorus returns.
  One singable phrase per line, similar line lengths within a section. Background vocals go in parentheses.
  No emoji, no numbering, no stage directions outside tags.
  A three-minute song: two verses, a pre-chorus, two or three choruses and a bridge.
  For an instrumental, write only tags with no sung lines.
language: the two-letter code of the sung language, such as "ko", "en" or "ja".
cover: in English, one sentence describing a photograph for the record sleeve: one concrete subject or place
  drawn from this song's own images, the time of day and light, and a dominant color. No people's faces, no text,
  no musical instruments unless the song is about one.
Unless the request names a language, sing in the language the request is written in.
caption and lyrics together must stay under 3,800 characters."""


def _ask_glm(messages: list[dict]) -> str:
    body = json.dumps({
        "model": GLM_MODEL, "messages": messages, "temperature": 0.9,
        "thinking": {"type": "disabled"},  # 곡 쓰기에는 생각 단계가 필요 없고 기다림만 늘어납니다
    }).encode()
    request = urllib.request.Request(GLM_URL, data=body, headers={
        "Authorization": f"Bearer {GLM_KEY}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=180) as reply:
            data = json.load(reply)
    except (urllib.error.URLError, TimeoutError, ValueError) as error:
        raise MakeError("make.glm_failed", reason=str(error)[:120]) from error
    try:
        return data["choices"][0]["message"]["content"]
    except (KeyError, IndexError, TypeError) as error:
        raise MakeError("make.glm_failed", reason="empty reply") from error


_FENCE = re.compile(r"^```(?:json)?\s*|\s*```$")


def parse_song(text: str, *, given_lyrics: str = "", instrumental: bool = False) -> Song:
    """GLM 의 답을 곡 하나로 읽습니다. 직접 쓴 가사가 있으면 GLM 이 고친 가사 대신 그것을 씁니다."""
    raw = _FENCE.sub("", text.strip())
    start, end = raw.find("{"), raw.rfind("}")
    try:
        data = json.loads(raw[start:end + 1]) if start >= 0 < end else None
    except ValueError:
        data = None
    if not isinstance(data, dict):
        raise MakeError("make.glm_failed", reason="not JSON")
    title = " ".join(str(data.get("title") or "").split())[:120]
    caption = " ".join(str(data.get("caption") or "").split())[:CAPTION_MAX]
    lyrics = given_lyrics.strip() or str(data.get("lyrics") or "").strip()
    if instrumental and not given_lyrics.strip():
        lyrics = "\n\n".join(line for line in lyrics.splitlines() if line.strip().startswith("["))
    language = str(data.get("language") or "").strip().lower()
    if not caption or not title:
        raise MakeError("make.glm_failed", reason="missing title or caption")
    lyrics = lyrics[:max(0, SONG_TEXT_MAX - len(caption))]
    return Song(title, caption, lyrics, language if re.fullmatch(r"[a-z]{2}", language) else "",
                " ".join(str(data.get("cover") or "").split())[:SCENE_MAX])


def request_text(idea: str, lyrics: str, instrumental: bool, brief: str = "", duration: float | None = None) -> str:
    parts = [brief.strip()] if brief.strip() else []
    if idea.strip():
        parts.append(f"Song request:\n{idea.strip()}")
    elif not parts:
        parts.append("Song request:\nA song of your choice.")
    if lyrics.strip():
        parts.append("The lyrics are already written; keep them exactly as they are and write only the title, "
                     f"caption and language for them:\n{lyrics.strip()}")
    if instrumental:
        parts.append("Make it an instrumental: no sung words.")
    if duration and not lyrics.strip():
        parts.append(f"The song lasts {duration / 60:.1f} minutes. Write as many sections as fill that time: about one "
                     "section for every 20 seconds, instead of the usual three-minute form.")
    return "\n\n".join(parts)


def write_song(idea: str, lyrics: str = "", instrumental: bool = False, brief: str = "",
               duration: float | None = None) -> Song:
    reply = _ask_glm([{"role": "system", "content": SYSTEM},
                      {"role": "user", "content": request_text(idea, lyrics, instrumental, brief, duration)}])
    return parse_song(reply, given_lyrics=lyrics, instrumental=instrumental)


# ---------------------------------------------------------------- 그래픽 카드를 비웁니다

def _http(url: str, body: dict | None = None, timeout: float = 30) -> dict:
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=timeout) as reply:
        raw = reply.read()
    return json.loads(raw) if raw else {}


def free_mib() -> int | None:
    """첫 그래픽 카드의 빈 메모리(MiB)입니다. nvidia-smi 가 없으면 모릅니다."""
    if not shutil.which("nvidia-smi"):
        return None
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True, timeout=20, check=False)
    first = out.stdout.strip().splitlines()[:1]
    return int(first[0]) if out.returncode == 0 and first and first[0].strip().isdigit() else None


def comfy_busy() -> bool:
    if not COMFY_URL:
        return False
    queue = _http(f"{COMFY_URL}/queue")
    return bool(queue.get("queue_running") or queue.get("queue_pending"))


class Yielded(Exception):
    """ComfyUI 에 일이 들어와 ACE 가 그래픽 카드를 내주었습니다. ComfyUI 가 끝나면 곡을 처음부터 다시 만듭니다."""


def make_way() -> None:
    """ACE 가 도는 동안 ComfyUI 에 일이 들어오면 그쪽이 먼저입니다. 둘은 한 카드에 같이 들어가지 않습니다."""
    try:
        busy = comfy_busy()
    except (urllib.error.URLError, TimeoutError, ValueError, ConnectionError):
        return
    if busy:
        raise Yielded


def free_gpu(clock: Callable[[], float] = time.monotonic, sleep: Callable[[float], None] = time.sleep,
             quiet: float = 0) -> None:
    """ComfyUI 가 하던 일을 마치고 quiet 초 동안 조용할 때까지 기다리고, 모델을 내리게 한 뒤,
    ACE 가 들어갈 자리가 생기는지 봅니다. ComfyUI 컨테이너는 그대로 둡니다.
    내린 모델은 ComfyUI 가 다음 작업 때 스스로 다시 올립니다."""
    deadline = clock() + GPU_WAIT_SECONDS
    calm_since: float | None = None
    while True:
        try:
            busy = comfy_busy()
        except (urllib.error.URLError, TimeoutError, ValueError, ConnectionError):
            busy = False  # ComfyUI 가 꺼져 있으면 비울 것도 없습니다
        if busy:
            calm_since = None
        else:
            calm_since = clock() if calm_since is None else calm_since
            if clock() - calm_since >= quiet:
                break
        if clock() > deadline:
            raise MakeError("make.gpu_busy")
        sleep(5)
    if COMFY_URL:
        try:
            _http(f"{COMFY_URL}/free", {"unload_models": True, "free_memory": True})
        except (urllib.error.URLError, TimeoutError, ValueError):
            pass
    while (free := free_mib()) is not None and free < NEED_FREE_MIB:
        if clock() > deadline:
            raise MakeError("make.gpu_busy")
        sleep(3)


# ---------------------------------------------------------------- ACE 를 띄우고 곡을 만듭니다

@dataclass
class Rendered:
    mp3: bytes
    cover: bytes | None
    duration: float
    bpm: int = 0
    key: str = ""


@dataclass(frozen=True)
class Origin:
    """더 길게 늘이거나 리믹스할 원래 곡입니다. ACE 가 간직한 악보(ABC)를 따라 새로 부르게 합니다."""

    kind: str  # "extend" 또는 "remix"
    score: str


def find_origin(kind: str, caption: str, seconds: float, target: float | None = None) -> Origin:
    """ACE 의 곡 폴더에서 설명과 길이가 같은 곡을 찾아 악보를 꺼냅니다. 곡 파일의 태그만으로 찾으므로 예전 곡도 됩니다."""
    for folder in Path(ACE_OUT).glob("versions/*") if ACE_OUT else ():
        try:
            saved = json.loads((folder / "session.json").read_text())
            same = (saved["status"] == "complete" and saved["options"]["caption"] == caption
                    and abs(saved["samples"] / live.SAMPLE_RATE - seconds) < 0.2)
            score = _score(folder / "events.jsonl") if same else ""
        except (OSError, ValueError, KeyError, TypeError):
            continue
        if score:
            return Origin(kind, lengthen(score, target / seconds) if kind == "extend" and target else score)
    raise MakeError("make.no_origin")


def _score(events: Path) -> str:
    """ACE 는 악보를 글자 조각으로 흘리다가 마지막에 전체를 한 번 남깁니다."""
    score = ""
    with events.open() as lines:
        for line in lines:
            if '"abc"' in line and (event := json.loads(line)).get("event") == "abc":
                score = event.get("text", "")
    return score.rstrip("\n") + "\n" if score.startswith("X:") else ""


def sections(score: str) -> tuple[str, list[str]]:
    """악보를 머리말과 대목들로 나눕니다. 대목은 "% verse" 같은 줄로 시작합니다."""
    head, *parts = re.split(r"(?m)^(?=% )", score)
    return head, [part if part.endswith("\n") else part + "\n" for part in parts]


def bars(part: str) -> int:
    """한 성부의 마디 수입니다. 두 성부가 나란히 가므로 노래 성부만 셉니다."""
    count, vocal = 0, False
    for line in part.splitlines():
        if line.startswith("V:"):
            vocal = "Vocal" in line
        elif vocal and not line.startswith("%"):
            count += line.count("|")
    return count


def lengthen(score: str, ratio: float) -> str:
    """악보를 ratio 배에 가깝게 늘립니다. 첫 대목과 끝 대목은 한 번씩만 두고, 가운데 대목들을 순서대로 더 넣습니다."""
    head, parts = sections(score)
    middle = parts[1:-1] if len(parts) > 2 else parts
    if not middle or not sum(map(bars, middle)):
        return score
    missing = sum(map(bars, parts)) * (ratio - 1)
    added: list[str] = []
    while missing > 0:
        part = middle[len(added) % len(middle)]
        if added and bars(part) > 2 * missing:
            break  # 더 넣으면 모자란 것보다 더 많이 넘칩니다
        added.append(part)
        missing -= bars(part)
    at = len(parts) - 1 if len(parts) > 2 else len(parts)
    return head + "".join(parts[:at] + added + parts[at:])


def section_names(score: str) -> list[str]:
    return [part[2:].split("\n", 1)[0].strip() for part in sections(score)[1]]


class Ace:
    """곡 하나를 만드는 동안만 사는 ACE 서비스입니다. 새 프로세스 그룹으로 띄워 끌 때 일꾼까지 한꺼번에 끕니다."""

    def __init__(self, log_path: Path) -> None:
        self.base = f"http://127.0.0.1:{ACE_PORT}"
        self.log_path = log_path
        self.process: subprocess.Popen | None = None

    def command(self) -> list[str]:
        cmd = [ACE_BIN, "serve", "--port", str(ACE_PORT)]
        if ACE_MODELS:
            cmd += ["--models", ACE_MODELS]
        if ACE_OUT:
            cmd += ["--out", ACE_OUT]
        return cmd

    def start(self, clock: Callable[[], float] = time.monotonic) -> None:
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        env = {**os.environ, "HOME": ACE_HOME} if ACE_HOME else None
        with self.log_path.open("ab") as log:
            self.process = subprocess.Popen(self.command(), stdin=subprocess.DEVNULL, stdout=log,
                                            stderr=subprocess.STDOUT, start_new_session=True, env=env,
                                            user=ACE_UID, group=ACE_GID, extra_groups=[] if ACE_GID else None)
        deadline = clock() + LOAD_SECONDS
        while clock() < deadline:
            if self.process.poll() is not None:
                raise MakeError("make.ace_failed", reason=self.log_tail())
            try:
                readiness = _http(f"{self.base}/api/info", timeout=5).get("readiness")
            except (urllib.error.URLError, TimeoutError, ValueError, ConnectionError):
                readiness = None
            if readiness == "ready":
                return
            if readiness == "failed":
                raise MakeError("make.ace_failed", reason=self.log_tail())
            make_way()
            time.sleep(POLL_SECONDS)
        raise MakeError("make.ace_failed", reason="the models did not load in time")

    def begin(self, song: Song, duration: float | None, origin: Origin | None) -> str:
        """곡 만들기를 걸고 ACE 의 곡 번호를 돌려줍니다."""
        request = {"caption": song.caption, "lyrics": song.lyrics}
        if song.language:
            request["language"] = song.language
        if duration:
            request["duration"] = duration
        if origin is not None:
            request |= {"score": origin.score, "abc": True, "music": True}
        return _http(f"{self.base}/api/sessions", request)["id"]

    def pcm(self, session: str, start: int, end: int) -> bytes:
        with urllib.request.urlopen(f"{self.base}/api/sessions/{session}/pcm?start={start}&end={end}", timeout=60) as reply:
            return reply.read()

    def render(self, song: Song, duration: float | None, on_progress: Callable[[float, float], None],
               origin: Origin | None = None, hear: Path | None = None,
               clock: Callable[[], float] = time.monotonic) -> Rendered:
        """곡을 만듭니다. on_progress 는 (만들어진 초, 곡 전체의 초)를 받습니다. hear 를 주면 만들어진 데까지를
        그 mp3 파일에 이어 써서 끝나기 전에 들을 수 있게 합니다."""
        session = self.begin(song, duration, origin)
        tape = live.LiveMp3(hear) if hear is not None else None
        try:
            return self._follow(session, duration, on_progress, tape, clock)
        finally:
            if tape is not None:
                tape.close()

    def _follow(self, session: str, duration: float | None, on_progress: Callable[[float, float], None],
                tape: live.LiveMp3 | None, clock: Callable[[], float]) -> Rendered:
        seen, planned, heard, status = 0, duration or 0.0, 0.0, "running"
        plan: dict = {}
        deadline = clock() + RENDER_SECONDS
        while status not in DONE:
            if clock() > deadline:
                raise MakeError("make.ace_failed", reason="the song took too long")
            page = _http(f"{self.base}/api/sessions/{session}/events?since={seen}", timeout=30)
            for event in page.get("events", []):
                seen = max(seen, event.get("seq", seen))
                if event.get("event") == "metadata":
                    plan = event.get("metadata") or {}
                    planned = float(plan.get("duration") or planned)
                elif event.get("event") == "audio":
                    end = event.get("end", 0)
                    heard = end / event.get("sample_rate", live.SAMPLE_RATE)
                    if tape is not None and end > tape.samples:
                        try:
                            tape.feed(self.pcm(session, tape.samples, end), end)
                        except OSError:
                            tape = None  # 미리 듣기만 멈추고 곡은 끝까지 만듭니다
                elif event.get("event") == "error":
                    raise MakeError("make.ace_failed", reason=str(event.get("message", ""))[:200])
            status = page.get("status", status)
            on_progress(heard, max(planned, heard))
            if status not in DONE:
                make_way()
                time.sleep(POLL_SECONDS)
        if status != "complete":
            raise MakeError("make.ace_failed", reason=status)
        with urllib.request.urlopen(f"{self.base}/api/sessions/{session}/mp3", timeout=120) as reply:
            mp3 = reply.read()
        try:
            with urllib.request.urlopen(f"{self.base}/api/sessions/{session}/cover", timeout=30) as reply:
                cover = reply.read() if reply.headers.get_content_maintype() == "image" else None
        except (urllib.error.URLError, TimeoutError):
            cover = None
        return Rendered(mp3, cover, heard or planned, int(tags.number(str(plan.get("bpm") or 0))), str(plan.get("keyscale") or ""))

    def stop(self, grace: float = 60) -> None:
        """ACE 에 끄라고 하고, grace 초 안에 안 꺼지면 일꾼까지 강제로 끕니다."""
        process = self.process
        if process is None or process.poll() is not None:
            return
        try:
            _http(f"{self.base}/api/shutdown", {}, timeout=10)
            process.wait(timeout=grace)
        except (urllib.error.URLError, TimeoutError, ValueError, ConnectionError, subprocess.TimeoutExpired):
            pass
        if process.poll() is None:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait(timeout=30)

    def alive(self) -> bool:
        if self.process is None or self.process.poll() is not None:
            return False
        try:
            return _http(f"{self.base}/api/info", timeout=5).get("readiness") == "ready"
        except (urllib.error.URLError, TimeoutError, ValueError, ConnectionError):
            return False

    def log_tail(self) -> str:
        try:
            lines = self.log_path.read_text(errors="replace").strip().splitlines()
        except OSError:
            return ""
        return " / ".join(lines[-3:])[-300:]


class _Warm:
    """곡 사이에 켜 둔 ACE 입니다. 곡을 만드는 일꾼은 하나라 동시에 둘이 넘겨받지 않습니다."""

    def __init__(self) -> None:
        self.ace: Ace | None = None
        self.watch: asyncio.Task | None = None
        self.stopping: asyncio.Task | None = None
        self.rising: asyncio.Task | None = None
        self.working = False  # 곡을 만드는 중이면 미리 올리지 않습니다


_warm = _Warm()
on_idle: Callable[[], Awaitable[None]] | None = None  # ACE 가 쉬다가 꺼진 뒤에 부릅니다. main 이 표지 그리기를 겁니다


def card_in_use() -> bool:
    """ACE 가 카드를 쓰고 있거나 곧 쓰는지입니다."""
    return any((_warm.ace, _warm.rising, _warm.stopping))


async def _settle() -> None:
    """끄고 있는 ACE 가 있으면 다 꺼질 때까지 기다립니다. 새 ACE 와 포트, 카드를 겹쳐 쓰지 않습니다."""
    if _warm.stopping is not None:
        await asyncio.shield(_warm.stopping)
        _warm.stopping = None


async def _stop(ace: Ace, grace: float) -> None:
    _warm.stopping = asyncio.ensure_future(asyncio.to_thread(ace.stop, grace))
    await _settle()


async def _linger(ace: Ace) -> None:
    """곡을 마친 ACE 를 켜 둡니다. ComfyUI 에 일이 들어오면 바로, 아니면 LINGER_SECONDS 뒤에 끕니다.
    다음 곡이 넘겨받으면 이 작업은 취소되고 ACE 는 그대로 남습니다."""
    grace = 60.0
    try:
        deadline = time.monotonic() + LINGER_SECONDS
        while time.monotonic() < deadline:
            await asyncio.sleep(POLL_SECONDS)
            await asyncio.to_thread(make_way)
    except Yielded:
        grace = YIELD_GRACE_SECONDS
    _warm.ace = _warm.watch = None
    await _stop(ace, grace)
    if on_idle is not None and not _warm.working:
        await on_idle()


async def _take() -> Ace | None:
    """켜 둔 ACE 가 살아 있으면 넘겨받습니다. 미리 올리는 중이면 다 올라올 때까지 기다립니다."""
    while _warm.rising is not None:
        await asyncio.gather(asyncio.shield(_warm.rising), return_exceptions=True)
    ace, watch = _warm.ace, _warm.watch
    _warm.ace = _warm.watch = None
    if watch is not None:
        watch.cancel()
        await asyncio.gather(watch, return_exceptions=True)
    await _settle()
    if ace is None:
        return None
    if await asyncio.to_thread(ace.alive):
        return ace
    await _stop(ace, YIELD_GRACE_SECONDS)
    return None


def _keep(ace: Ace) -> None:
    _warm.ace = ace
    _warm.watch = asyncio.create_task(_linger(ace))


async def _rise(log_path: Path) -> None:
    try:
        if await asyncio.to_thread(comfy_busy):
            return
    except (OSError, ValueError):
        pass  # ComfyUI 가 꺼져 있으면 비울 것도 없습니다
    ace = Ace(log_path)
    try:
        await asyncio.to_thread(free_gpu)
        await asyncio.to_thread(ace.start)
    except BaseException as error:
        await asyncio.shield(_stop(ace, YIELD_GRACE_SECONDS))
        if not isinstance(error, (Yielded, MakeError, OSError)):
            raise
        return
    _keep(ace)


def warm(log_path: Path) -> bool:
    """만들기 창을 열면 부릅니다. 무엇을 만들지 적는 동안 모델을 미리 올려, 만들기를 눌렀을 때 덜 기다리게 합니다.
    ComfyUI 가 일하는 중이면 올리지 않고, 안 쓰면 _linger 가 곧 끕니다."""
    if _warm.working or _warm.rising is not None or _warm.ace is not None or _warm.stopping is not None:
        return False
    _warm.rising = asyncio.create_task(_rise(log_path))
    _warm.rising.add_done_callback(lambda _: setattr(_warm, "rising", None))
    return True


async def shutdown() -> None:
    """서버가 꺼질 때 켜 둔 ACE 도 끕니다."""
    ace = await _take()
    if ace is not None:
        await _stop(ace, YIELD_GRACE_SECONDS)


async def run_ace(song: Song, duration: float | None, log_path: Path,
                  on_stage: Callable[[str], None], on_progress: Callable[[float, float], None],
                  origin: Origin | None = None, hear: Path | None = None) -> Rendered:
    """켜 둔 ACE 가 있으면 그대로, 없으면 그래픽 카드를 비우고 띄워서 곡을 만듭니다.
    도중에 ComfyUI 에 일이 들어오면 ACE 를 바로 끄고 카드를 통째로 내줍니다. ComfyUI 가
    COMFY_QUIET_SECONDS 동안 조용해지면 처음부터 다시 만듭니다. 취소되거나 실패하면 ACE 를 끕니다."""
    _warm.working = True
    try:
        return await _run_ace(song, duration, log_path, on_stage, on_progress, origin, hear)
    finally:
        _warm.working = False


async def _run_ace(song: Song, duration: float | None, log_path: Path, on_stage: Callable[[str], None],
                   on_progress: Callable[[float, float], None], origin: Origin | None, hear: Path | None) -> Rendered:
    quiet = 0.0
    for attempt in range(MAX_YIELDS + 1):
        on_progress(0.0, 0.0)
        if _warm.rising is not None:
            on_stage("make.loading")
        ace = await _take()
        keep, grace = False, 60.0
        try:
            if ace is None:
                on_stage("make.yielded" if attempt else "make.waiting_gpu")
                await asyncio.to_thread(free_gpu, quiet=quiet)
                ace = Ace(log_path)
                on_stage("make.loading")
                await asyncio.to_thread(ace.start)
            on_stage("make.rendering")
            rendered = await asyncio.to_thread(ace.render, song, duration, on_progress, origin, hear)
            keep = LINGER_SECONDS > 0
            return rendered
        except Yielded:
            grace, quiet = YIELD_GRACE_SECONDS, COMFY_QUIET_SECONDS
        finally:
            if ace is not None:
                if keep:
                    _keep(ace)
                else:
                    await asyncio.shield(_stop(ace, grace))
    raise MakeError("make.gpu_busy")
