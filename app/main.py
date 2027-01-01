"""내가 만든 수노 곡을 녹음하거나 가진 곡 파일을 올려 쌓고, 폰에서 화면을 꺼도 재생되게 내려주는 서버."""

from __future__ import annotations

import asyncio
import hashlib
import html
import json
import logging
import os
import re
import secrets
import shutil
import signal
import sqlite3
import sys
import tempfile
import time
from contextlib import asynccontextmanager
from dataclasses import replace
from pathlib import Path
from typing import Literal
from urllib.parse import urlencode

from fastapi import FastAPI, HTTPException, Request

from fastapi.responses import FileResponse, JSONResponse, Response, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel
from starlette.background import BackgroundTask

from . import auth, cover_art, credits, groove, library, live, maker, messages, prompts, shares, suno_record, tags, themes, upload
from .messages import msg
from .serving import ranged_file

LIB = Path(os.environ.get("SOLO_LIB", Path.home() / "app" / "suno-music"))
# 화면은 Flutter 웹 빌드입니다. 이미지에서는 /app/web, 개발 중에는 client/build/web 을 씁니다.
WEB = Path(os.environ.get("SOLO_WEB", Path(__file__).resolve().parent.parent / "client" / "build" / "web"))
# 안드로이드 앱입니다. CI 가 빌드한 solo.apk 와 version.txt 를 이미지의 /app/apk 에 넣습니다.
APK_DIR = Path(os.environ.get("SOLO_APK_DIR", Path(__file__).resolve().parent.parent / "apk"))
# 비워 두면 인증 없이 엽니다(LAN 이나 Cloudflare Access 같은 앞단 인증 뒤에 둘 때).
PASSWORD = os.environ.get("SOLO_PASSWORD", "")
# Cloudflare Access(구글 로그인)를 앞에 세울 때 씁니다. 팀 도메인(xxx.cloudflareaccess.com)과 애플리케이션 AUD 태그입니다.
ACCESS = (auth.AccessVerifier(os.environ["SOLO_ACCESS_TEAM"], os.environ["SOLO_ACCESS_AUD"])
          if os.environ.get("SOLO_ACCESS_TEAM") and os.environ.get("SOLO_ACCESS_AUD") else None)
# QR 에 담을 서버 주소입니다. 비우면 요청이 들어온 주소를 씁니다.
PUBLIC_URL = os.environ.get("SOLO_PUBLIC_URL", "").rstrip("/")

UUID = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
SUNO_URL = re.compile(rf"https://(www\.)?suno\.com/(song/{UUID}|hook/{UUID}|s/[A-Za-z0-9]+)/?")
RESULT_LINE = re.compile(r"^\[(\w+)\] (.+?): (.*)$")
PROGRESS_LINE = re.compile(r"^\[progress\] (\d+(?:\.\d+)?)$")
MAX_JOBS_KEPT = 30

ACTIVE = ("queued", "recording", "making")
UPLOAD_MAX = 300 * 1024 * 1024  # 올리는 파일 하나의 상한입니다

jobs: list[dict] = []
# 녹음과 곡 만들기는 한 대기열에서 한 곡씩 차례로 처리합니다. 종류 → 대기열이고, 지금은 모든 종류가 같은 대기열을 씁니다.
queues: dict[str, asyncio.Queue[dict]] = {}
running: dict[str, asyncio.subprocess.Process] = {}  # 진행 중인 작업 id → 녹음기 프로세스
making: dict[str, asyncio.Task] = {}  # 만드는 중인 작업 id → 곡 만들기 작업


def cover_version(track_id: str) -> int:
    """표지는 오래 캐시하므로, 나중에 새로 그린 표지는 주소에 이 숫자를 붙여 새로 받게 합니다. 없으면 0 입니다."""
    try:
        return int((LIB / f"{track_id}.jpg").stat().st_mtime)
    except FileNotFoundError:
        return 0


def track_json(row: sqlite3.Row, shared: frozenset[str] | set[str] = frozenset()) -> dict:
    return {
        "id": row["id"], "title": row["title"], "artist": row["artist"], "tags": row["tags"],
        "duration": row["duration"], "cover": cover_version(row["id"]) > 0, "cover_version": cover_version(row["id"]),
        "liked": bool(row["liked"]), "added": row["added"], "source": row["source"],
        "lyrics": bool(row["lyrics"]), "shared": row["id"] in shared,
    }


def list_tracks() -> list[dict]:
    library.sync(LIB)
    shared = shares.shared_ids(LIB)
    with library.connect(LIB) as db:
        return [track_json(r, shared) for r in db.execute("SELECT * FROM tracks WHERE archived=0 ORDER BY added DESC, id")]


def list_archived() -> list[dict]:
    library.sync(LIB)
    with library.connect(LIB) as db:
        rows = db.execute("SELECT * FROM tracks WHERE archived=1 ORDER BY title")
        return [{**track_json(r), "cover": False} for r in rows]


def find_track_file(track_id: str) -> Path:
    audio = library.find_audio(LIB, track_id)
    if audio is None:
        raise SoloError(404, "track.not_found")
    return audio


def job_command(job: dict) -> list[str]:
    return ["app.suno_record", job["url"], "-o", str(LIB), "--codes"]


async def record(job: dict) -> None:
    """녹음기를 따로 띄웁니다. 곡 정보와 표지는 그쪽이 solo.db 와 폴더에 직접 남깁니다.
    새 프로세스 그룹으로 띄워서, 취소할 때 녹음기가 띄운 크롬까지 한꺼번에 끕니다."""
    persist(job, status="recording", progress=0.0)
    process = await asyncio.create_subprocess_exec(
        sys.executable, "-m", *job_command(job),
        stdin=asyncio.subprocess.DEVNULL, cwd=Path(__file__).parent.parent,
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT, start_new_session=True)
    running[job["id"]] = process
    lines: list[str] = []
    try:
        async for raw in process.stdout:  # 진행률 줄은 오는 대로 반영하고 나머지는 결과를 찾으려고 모아 둡니다
            line = raw.decode(errors="replace").rstrip()
            if progress := PROGRESS_LINE.match(line):
                job["progress"] = round(min(float(progress.group(1)), 1.0), 3)
            else:
                lines.append(line)
        await process.wait()
    finally:
        running.pop(job["id"], None)
    if job["status"] == "canceled":
        return
    match = next((m for m in map(RESULT_LINE.match, lines) if m), None)
    if process.returncode == 0 and match:
        status, name, detail = match.groups()
        persist(job, status="done", detail=messages.from_wire(detail), title=job["title"] or name, progress=1.0)
    else:
        persist(job, status="failed", detail=messages.from_wire(match.group(3)) if match else "\n".join(lines[-3:])[:300])


# 화면이 진행 막대를 단계별로 나눠 보여 주려고 씁니다. 앞의 두 단계는 끝이 언제인지 몰라 퍼센트를 내지 않습니다.
STAGES = {"make.writing": "writing", "make.painting": "preparing", "make.waiting_gpu": "preparing",
          "make.yielded": "preparing", "make.loading": "preparing", "make.rendering": "composing",
          "make.sounding": "sounding"}


def enter(job: dict, code: str) -> None:
    persist(job, detail=msg(code), stage=STAGES[code])


async def compose(job: dict) -> tuple[maker.Song, maker.Origin | None]:
    """만들 곡의 글을 GLM 에게 받습니다. 늘이기와 리믹스는 원래 곡의 가락을 악보로 넘기고 글만 새로 씁니다."""
    request = job["request"]
    if not request.get("mode"):
        song = await asyncio.to_thread(
            maker.write_song, request.get("idea", ""), request.get("lyrics", ""), bool(request.get("instrumental")),
            request.get("brief", ""), request.get("duration"))
        return song, None
    base = tags.read(find_track_file(request["origin"]))
    origin = await asyncio.to_thread(find_origin, request["mode"], request["origin"], request.get("duration"))
    title, caption, lyrics = (base.get(key, "") for key in (tags.TITLE, tags.GENRE, tags.LYRICS))
    if origin.kind == "remix":
        brief = (f'A remix of "{title}". It originally sounded like this: {caption}\n'
                 "Keep the words, and write a caption for a clearly different sound: another genre, other instruments "
                 f"and another energy, following the request. Give it a new title.\n{request.get('brief', '')}")
        return await asyncio.to_thread(maker.write_song, request.get("idea", ""), lyrics, False, brief), origin
    instrumental = not any(line.strip() and not line.strip().startswith("[") for line in lyrics.splitlines())
    brief = (f'A longer version of "{title}". These are its lyrics now:\n{lyrics}\n\n'
             f"Write the lyrics for these sections, in this order: {', '.join(maker.section_names(origin.score))}. "
             "Keep the existing words where they are, and write new words of the same line lengths only for the added "
             "sections; a returning chorus keeps its words. Keep the title and the language.")
    longer = await asyncio.to_thread(maker.write_song, request.get("idea", "") or "Make it longer.", "", instrumental, brief)
    return replace(longer, title=title, caption=caption, scene=""), origin


async def paint_first(job: dict, song: maker.Song) -> bytes | None:
    """ACE 가 카드를 쓰기 전이라면 표지부터 그려, 기다리는 동안 보여 줍니다. 이미 켜져 있으면 곡이 끝난 뒤에 그립니다."""
    if job["request"].get("mode") == "extend":
        old = find_track_file(job["request"]["origin"]).with_suffix(".jpg")
        image = old.read_bytes() if old.exists() else None
    elif maker.card_in_use() or not song.scene:
        return None
    else:
        enter(job, "make.painting")
        painted = await asyncio.to_thread(cover_art.paint, song.scene, secrets.randbelow(2**31))
        image = await asyncio.to_thread(upload.to_jpeg, painted) if painted else None
    if image is not None:
        job_cover(job["id"]).write_bytes(image)
        persist(job, cover=True)
    return image


async def make_song(job: dict) -> None:
    """곡을 쓰고 표지를 그린 뒤 ACE 가 소리를 만들면 보관함에 넣습니다. 소리는 만들어지는 대로 들을 수 있습니다."""
    persist(job, status="making", progress=0.0, heard=0.0, detail=msg("make.writing"), stage="writing")
    song, origin = await compose(job)
    persist(job, title=song.title)
    cover = await paint_first(job, song)

    def progress(heard: float, planned: float) -> None:
        if heard > 0 and job["stage"] != "sounding":
            enter(job, "make.sounding")
        job.update(heard=round(heard, 1), duration=round(planned, 1) or None,
                   progress=round(heard / planned, 3) if planned else 0.0)

    request = job["request"]
    log = Path(maker.ACE_LOG) if maker.ACE_LOG else LIB / ".ace.log"
    rendered = await maker.run_ace(song, request.get("duration"), log, lambda code: enter(job, code), progress,
                                   origin=origin, hear=job_live(job["id"]))
    track_id = f"ace-{job['id']}"
    part = LIB / f".{track_id}.mp3"  # 점으로 시작하면 목록 동기화가 건너뜁니다
    part.write_bytes(rendered.mp3)
    part.replace(LIB / f"{track_id}.mp3")
    unpainted = cover is None and bool(song.scene)
    if cover is None and rendered.cover:
        cover = await asyncio.to_thread(upload.to_jpeg, rendered.cover)
    info = {tags.TITLE: song.title, tags.ARTIST: "Solo", tags.GENRE: song.caption,
            tags.LYRICS: song.lyrics, tags.SOURCE: "ace", tags.DURATION: f"{rendered.duration:.1f}",
            tags.YEAR: time.strftime("%Y"), tags.BPM: str(rendered.bpm or ""), tags.KEY: rendered.key}
    if (theme := themes.BY_ID.get(request.get("theme", ""))) is not None:
        info[tags.ALBUM] = theme.name("ko")  # 같은 테마의 곡이 한 앨범으로 묶입니다
    library.save(LIB, track_id, info, cover)
    persist(job, status="done", progress=1.0, detail="", track=track_id, scene=song.scene if unpainted else "")


async def paint_later() -> None:
    """ACE 가 카드를 돌려주면, 표지를 못 그린 채 끝난 곡들의 표지를 그립니다."""
    for job in [j for j in jobs if j.get("scene") and j["status"] == "done"]:
        painted = await asyncio.to_thread(cover_art.paint, job["scene"], secrets.randbelow(2**31))
        image = await asyncio.to_thread(upload.to_jpeg, painted) if painted else None
        if image is None:
            return  # 카드가 바쁘면 다음에 ACE 가 꺼질 때 다시 해 봅니다
        audio = library.find_audio(LIB, job["track"])
        if audio is not None:
            audio.with_suffix(".jpg").write_bytes(image)
            library.save(LIB, job["track"], {}, image)
        persist(job, scene="")


maker.on_idle = paint_later


def find_origin(mode: str, track_id: str, target: float | None = None) -> maker.Origin:
    found = tags.read(find_track_file(track_id))
    try:
        return maker.find_origin(mode, found.get(tags.GENRE, ""), tags.number(found.get(tags.DURATION)), target)
    except maker.MakeError as error:
        raise SoloError(409, error.code) from error


async def run_job(job: dict) -> None:
    if job["kind"] != "make":
        await record(job)
        return
    task = asyncio.create_task(make_song(job))
    making[job["id"]] = task
    try:
        await task
    except asyncio.CancelledError:
        if job["status"] != "canceled":
            raise
    except maker.MakeError as error:
        persist(job, status="failed", detail=msg(error.code, **error.args_))
    finally:
        making.pop(job["id"], None)


async def worker(queue: asyncio.Queue[dict]) -> None:
    while True:
        job = await queue.get()
        try:
            if job["status"] == "canceled":
                continue
            await run_job(job)
        except Exception as error:
            persist(job, status="failed", detail=f"{type(error).__name__}: {error}"[:300])
        finally:
            queue.task_done()


def persist(job: dict, **changes) -> None:
    job.update(changes)
    library.save_job(LIB, job, MAX_JOBS_KEPT)
    if job["status"] not in ACTIVE:  # 다 끝난 곡은 보관함에 제 표지가 생기므로 미리 받은 표지를 치웁니다
        job_cover(job["id"]).unlink(missing_ok=True)
        job_live(job["id"]).unlink(missing_ok=True)


def job_cover(job_id: str) -> Path:
    return LIB / f".job-{job_id}.jpg"  # 점으로 시작해 목록 동기화가 건너뜁니다


def job_live(job_id: str) -> Path:
    return LIB / f".job-{job_id}.live.mp3"


def making_job(track_id: str) -> dict | None:
    """아직 만드는 중인 곡입니다. 끝난 뒤와 같은 곡 id 로 찾으므로 화면은 주소를 바꾸지 않아도 됩니다."""
    return next((j for j in jobs if j["status"] == "making" and track_id == f"ace-{j['id']}"), None)


peeks: set[asyncio.Task] = set()


async def peek(job: dict) -> None:
    """대기열에 넣자마자 제목과 표지를 받아 데크의 테이프에 붙입니다. 실패해도 녹음은 그대로 합니다."""
    try:
        info = await asyncio.to_thread(suno_record.peek_clip, job["url"], job_cover(job["id"]))
    except Exception:
        return
    if job["status"] in ACTIVE:
        extra = {"duration": info["duration"]} if info.get("duration") else {}
        persist(job, title=job["title"] or info["title"], cover=info["cover"], **extra)


def enqueue(kind: str, key: str, title: str = "", **extra) -> bool:
    """같은 곡이 이미 대기 중이거나 진행 중이면 넣지 않습니다."""
    if any(j["key"] == key and j["status"] in ACTIVE for j in jobs):
        return False
    job = {"id": secrets.token_hex(6), "kind": kind, "key": key, "url": extra.pop("url", ""),
           "status": "queued", "detail": "", "title": title, **extra}
    jobs.append(job)
    persist(job)
    queues[kind].put_nowait(job)
    if kind == "suno":
        task = asyncio.get_running_loop().create_task(peek(job))
        peeks.add(task)
        task.add_done_callback(peeks.discard)
    del jobs[:-MAX_JOBS_KEPT]
    return True


def job_json(job: dict, request: Request) -> dict:
    """화면에 내려줄 작업입니다. 어떤 곡을 부탁했는지는 부탁한 사람에게만 보여 줍니다."""
    mine = job.get("account") == request.state.who.account
    shown = {k: v for k, v in job.items() if k != "account" and (mine or k != "request")}
    if job["kind"] == "make" and not mine and job["title"] == prompt_title(job.get("request", {})):
        shown["title"] = ""  # 제목이 정해지기 전에는 부탁한 글의 앞부분이 제목 자리에 있습니다
    return {**shown, "mine": mine, "detail": messages.render(job.get("detail"), language(request))}


def prompt_title(request: dict) -> str:
    theme = themes.BY_ID.get(request.get("theme", ""))
    return (request.get("idea") or (theme.name("ko") if theme else ""))[:60]


def restore_jobs() -> None:
    """지난 기록을 불러오고, 끝내지 못한 작업은 처음부터 다시 대기열에 넣습니다. 녹음은 이어 붙일 수 없어서입니다."""
    for leftover in LIB.glob(".job-*.live.mp3"):
        leftover.unlink()  # 만들다 만 소리는 처음부터 다시 만듭니다
    # 예전 버전이 남긴 유튜브 받기 기록은 더 다루지 않으므로 불러오지 않습니다.
    jobs[:] = [j for j in library.load_jobs(LIB) if j.get("kind") in queues][-MAX_JOBS_KEPT:]
    for job in jobs:
        if job["status"] in ACTIVE:
            persist(job, status="queued", progress=0.0)
            queues[job["kind"]].put_nowait(job)


@asynccontextmanager
async def lifespan(_: FastAPI):
    LIB.mkdir(parents=True, exist_ok=True)
    shared: asyncio.Queue[dict] = asyncio.Queue()
    queues.update(suno=shared, make=shared)
    restore_jobs()
    tasks = [asyncio.create_task(worker(queue)) for queue in {id(q): q for q in queues.values()}.values()]
    # 수노 곡 정보가 아직 파일에 없는 곡을 뒤에서 천천히 채웁니다. 다 채운 뒤에는 아무것도 묻지 않습니다.
    tasks.append(asyncio.create_task(asyncio.to_thread(suno_record.fill_from_suno, LIB)))
    yield
    # 서버가 꺼질 때 녹음기도 함께 끕니다. 남겨 두면 다음에 켜질 때 같은 곡을 한 번 더 받습니다.
    for job_id, process in list(running.items()):
        stop_recorder(process, next((j for j in jobs if j["id"] == job_id), None))
    for task in list(making.values()):  # 곡 만들기를 멈추면 띄워 둔 ACE 도 함께 꺼집니다
        task.cancel()
    await asyncio.gather(*making.values(), return_exceptions=True)
    await maker.shutdown()  # 곡 사이에 켜 둔 ACE 도 끕니다
    for task in tasks:
        task.cancel()


app = FastAPI(lifespan=lifespan)

events = logging.getLogger("uvicorn.error")  # 서버 로그에 보이는 자리입니다


class SoloError(Exception):
    """화면에 나갈 실패입니다. 응답할 때 요청한 언어로 바꿉니다."""

    def __init__(self, status: int, code: str, **args) -> None:
        super().__init__(code)
        self.status = status
        self.message = msg(code, **args)


def language(request: Request) -> str:
    return messages.pick_language(request.query_params.get("lang"), request.headers.get("accept-language"))


@app.exception_handler(SoloError)
async def solo_error(request: Request, error: SoloError) -> JSONResponse:
    return JSONResponse({"detail": messages.render(error.message, language(request)), "code": error.message["code"]},
                        status_code=error.status)


class AddRequest(BaseModel):
    urls: list[str]


@app.get("/api/tracks")
def api_tracks(request: Request) -> Response:
    """목록이 그대로면 304 만 돌려줍니다. 폰 회선에서 매번 전체를 받지 않게 합니다."""
    body = json.dumps(list_tracks(), ensure_ascii=False, separators=(",", ":")).encode()
    etag = '"' + hashlib.sha1(body).hexdigest()[:16] + '"'
    headers = {"ETag": etag, "Cache-Control": "no-cache"}
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=304, headers=headers)
    return Response(body, media_type="application/json", headers=headers)


@app.get("/api/audio/{track_id}")
def api_audio(track_id: str, request: Request):
    if (job := making_job(track_id)) is not None and job.get("heard"):
        return StreamingResponse(live.follow(job_live(job["id"]), lambda: job["status"] == "making"),
                                 media_type="audio/mpeg", headers={"Cache-Control": "no-store"})
    audio = find_track_file(track_id)
    return ranged_file(audio, request, "audio/mp4" if audio.suffix == ".m4a" else "audio/mpeg")


TICKET_TTL = 120  # 받기 표가 살아 있는 시간(초)
tickets: dict[str, tuple[str, float]] = {}  # 받기 표 → (곡 id, 만료). 서버가 다시 켜지면 사라져도 됩니다


@app.post("/api/download/{track_id}/ticket")
def api_download_ticket(track_id: str) -> dict:
    """앱이 브라우저에 넘길 받기 표입니다. 곡 하나에만, 잠깐만 통합니다.
    폰의 다운로드 관리자가 같은 주소를 두 번 부를 수 있어 한 번 쓰고 버리지 않습니다."""
    find_track_file(track_id)
    now = time.monotonic()
    for old in [t for t, (_, expires) in list(tickets.items()) if expires < now]:
        tickets.pop(old, None)
    ticket = secrets.token_urlsafe(24)
    tickets[ticket] = (track_id, now + TICKET_TTL)
    return {"ticket": ticket}


def has_ticket(request: Request) -> bool:
    track_id, expires = tickets.get(request.query_params.get("ticket", ""), ("", 0.0))
    return (request.method in ("GET", "HEAD") and expires > time.monotonic()
            and request.url.path == f"/api/download/{track_id}")


_UNSAFE_NAME = re.compile(r'[\\/:*?"<>|\x00-\x1f]+')


@app.get("/api/download/{track_id}")
def api_download(track_id: str):
    """곡 파일을 기기에 저장합니다. 파일 이름은 "아티스트 - 제목" 이고, 앨범과 장르, 표지를 채운 사본을 줍니다."""
    audio = find_track_file(track_id)
    with library.connect(LIB) as db:
        row = db.execute("SELECT title, artist FROM tracks WHERE id=?", (track_id,)).fetchone()
    title, artist = (row["title"], row["artist"]) if row else (track_id, "")
    name = " ".join(_UNSAFE_NAME.sub(" ", f"{artist} - {title}" if artist else title).split())[:150] or track_id
    fd, copy = tempfile.mkstemp(prefix="solo-", suffix=audio.suffix)
    os.close(fd)
    credits.dress(audio, Path(copy), audio.with_suffix(".jpg"))
    return FileResponse(copy, filename=name + audio.suffix, background=BackgroundTask(os.unlink, copy),
                        media_type="audio/mp4" if audio.suffix == ".m4a" else "audio/mpeg")


_KEEP = {"Cache-Control": "private, max-age=604800"}  # 곡의 소리는 바뀌지 않습니다


@app.get("/api/peaks/{track_id}")
def api_peaks(track_id: str) -> Response:
    """진행 막대에 그릴 파형입니다."""
    heights = groove.peaks(find_track_file(track_id))
    if not heights:
        raise HTTPException(404)
    return Response(heights, media_type="application/octet-stream", headers=_KEEP)


@app.get("/api/pcm/{track_id}/{chunk}")
def api_pcm(track_id: str, chunk: int) -> Response:
    """판을 손으로 돌릴 때 낼 소리의 10초 조각입니다."""
    if not 0 <= chunk < 24 * 360:
        raise HTTPException(404)
    sound = groove.pcm(find_track_file(track_id), chunk)
    if not sound:
        raise HTTPException(404)
    return Response(sound, media_type="application/octet-stream", headers=_KEEP)


@app.get("/api/lyrics/{track_id}")
def api_lyrics(track_id: str):
    """재생 화면 옆에 띄울 가사입니다. 목록을 가볍게 두려고 곡마다 따로 받습니다."""
    find_track_file(track_id)
    return {"lyrics": library.lyrics(LIB, track_id)}


_INFO_FIELDS = {
    "title": tags.TITLE, "artist": tags.ARTIST, "album": tags.ALBUM, "year": tags.YEAR, "genre": tags.GENRE,
    "lyrics": tags.LYRICS, "source": tags.SOURCE, "suno_url": tags.SUNO_URL, "suno_model": tags.SUNO_MODEL,
    "suno_created": tags.SUNO_CREATED,
}


@app.get("/api/info/{track_id}")
def api_info(track_id: str):
    """곡 정보 화면에 띄울 내용입니다. 정본인 파일 태그에서 바로 읽습니다."""
    audio = find_track_file(track_id)
    found = tags.read(audio)
    info = {name: found.get(key, "") for name, key in _INFO_FIELDS.items()}
    info["duration"] = tags.number(found.get(tags.DURATION))
    info["added"] = int(tags.number(found.get(tags.ADDED)))
    info["genres"] = credits.genres(found.get(tags.GENRE, ""))
    info["bpm"], info["key"] = credits.bpm(found), credits.key(found)
    return info | credits.sound(audio)


@app.get("/api/cover/{track_id}")
def api_cover(track_id: str):
    job = making_job(track_id)
    cover = job_cover(job["id"]) if job else find_track_file(track_id).with_suffix(".jpg")
    if not cover.exists():
        raise HTTPException(404)
    return FileResponse(cover, headers={"Cache-Control": "private, max-age=604800"})


@app.post("/api/add")
async def api_add(body: AddRequest) -> dict:
    """내가 만든 수노 곡 주소를 녹음 대기열에 넣습니다."""
    urls = list(dict.fromkeys(u.strip() for u in body.urls if u.strip()))
    bad = [u for u in urls if not SUNO_URL.fullmatch(u)]
    if bad or not urls:
        raise SoloError(400, "add.bad_url", url=bad[0] if bad else "")
    return {"queued": sum(enqueue("suno", url, url=url) for url in urls)}


class MakeRequest(BaseModel):
    idea: str = ""
    theme: str = ""
    count: int = 1
    lyrics: str = ""
    instrumental: bool | None = None
    duration: float | None = None
    mode: Literal["", "extend", "remix"] = ""
    origin: str = ""  # 이어 만들거나 리믹스할 곡의 id


MAKE_BATCH_MAX = 8  # 한 번에 대기열에 넣는 곡 수의 상한입니다


@app.post("/api/make")
async def api_make(body: MakeRequest, http: Request) -> dict:
    """곡 설명을 받아 만들기 대기열에 넣습니다. 가사를 주면 그 가사로 부르고, 안 주면 GLM 이 씁니다."""
    if not maker.enabled():
        raise SoloError(503, "make.unavailable")
    idea = body.idea.strip()
    theme = themes.BY_ID.get(body.theme) if body.theme else None
    if body.theme and theme is None:
        raise SoloError(400, "make.bad_theme")
    if body.mode:
        return remake(body, idea, http.state.who.account)
    if (not idea and theme is None) or len(idea) > maker.IDEA_MAX or len(body.lyrics) > maker.SONG_TEXT_MAX:
        raise SoloError(400, "make.bad_request", limit=maker.IDEA_MAX)
    if not 1 <= body.count <= MAKE_BATCH_MAX:
        raise SoloError(400, "make.bad_count", limit=MAKE_BATCH_MAX)
    duration = body.duration if body.duration is not None else (theme.duration if theme else None)
    if duration is not None and not 10 <= duration <= 600:
        raise SoloError(400, "make.bad_duration")
    instrumental = body.instrumental if body.instrumental is not None else bool(theme and theme.instrumental)
    picks = themes.variations(theme, body.count) if theme else [{}] * body.count
    account = http.state.who.account
    ids = []
    for index, variation in enumerate(picks):
        brief = themes.brief_text(theme, variation, index, body.count) if theme else ""
        request = {"idea": idea, "lyrics": body.lyrics.strip(), "instrumental": instrumental,
                   "duration": duration, "theme": body.theme, "brief": brief}
        key = "make:" + secrets.token_hex(6)
        enqueue("make", key, prompt_title(request), request=request, account=account)
        ids.append(next(j for j in jobs if j["key"] == key)["id"])
    prompts.remember(LIB, account, idea=idea, lyrics=body.lyrics.strip(), theme=body.theme, instrumental=instrumental)
    return {"id": ids[0], "ids": ids}


def remake(body: MakeRequest, idea: str, account: str) -> dict:
    """만들어 둔 곡을 더 길게 잇거나 다른 소리로 바꿉니다. 원래 곡은 그대로 두고 새 곡을 만듭니다."""
    found = tags.read(find_track_file(body.origin))
    length = tags.number(found.get(tags.DURATION))
    find_origin(body.mode, body.origin)  # ACE 가 원래 곡을 잃었으면 대기열에 넣기 전에 알립니다
    theme = themes.BY_ID.get(body.theme)
    if body.theme and theme is None:
        raise SoloError(400, "make.bad_theme")
    if body.mode == "remix":
        duration = min(max(length, 10), 600)
    elif body.duration is not None and max(length + 10, 10) <= body.duration <= 600:
        duration = body.duration
    else:
        raise SoloError(400, "make.bad_extend")
    if len(idea) > maker.IDEA_MAX or (body.mode == "remix" and not idea and not body.theme):
        raise SoloError(400, "make.bad_request", limit=maker.IDEA_MAX)
    brief = themes.brief_text(theme, themes.variations(theme, 1)[0], 0, 1) if theme else ""
    request = {"idea": idea, "lyrics": "", "instrumental": False, "duration": duration, "theme": body.theme,
               "brief": brief, "mode": body.mode, "origin": body.origin}
    key = "make:" + secrets.token_hex(6)
    enqueue("make", key, found.get(tags.TITLE, ""), request=request, account=account)
    made = next(j for j in jobs if j["key"] == key)["id"]
    return {"id": made, "ids": [made]}


@app.post("/api/make/warm")
async def api_make_warm() -> dict:
    """만들기 창을 열 때 부릅니다. 적는 동안 음악 모델을 미리 올려 둡니다."""
    if not maker.enabled():
        raise SoloError(503, "make.unavailable")
    return {"warming": maker.warm(Path(maker.ACE_LOG) if maker.ACE_LOG else LIB / ".ace.log")}


@app.get("/api/prompts")
def api_prompts(request: Request) -> dict:
    """내가 최근에 쓴 프롬프트와 저장해 둔 스니펫입니다."""
    account = request.state.who.account
    return {"recent": prompts.recent(LIB, account), "snippets": prompts.snippets(LIB, account)}


@app.delete("/api/prompts/{prompt_id}")
def api_prompt_forget(prompt_id: str, request: Request) -> dict:
    if not prompts.forget(LIB, request.state.who.account, prompt_id):
        raise SoloError(404, "prompt.not_found")
    return {"removed": prompt_id}


class SnippetRequest(BaseModel):
    text: str


@app.post("/api/snippets")
def api_snippet_add(body: SnippetRequest, request: Request) -> dict:
    text = " ".join(body.text.split())
    if not text or len(text) > prompts.SNIPPET_MAX:
        raise SoloError(400, "snippet.bad_text", limit=prompts.SNIPPET_MAX)
    try:
        return prompts.add_snippet(LIB, request.state.who.account, text)
    except prompts.Full:
        raise SoloError(409, "snippet.full", limit=prompts.SNIPPETS_KEPT)


@app.delete("/api/snippets/{snippet_id}")
def api_snippet_remove(snippet_id: str, request: Request) -> dict:
    if not prompts.remove_snippet(LIB, request.state.who.account, snippet_id):
        raise SoloError(404, "prompt.not_found")
    return {"removed": snippet_id}


@app.get("/api/themes")
def api_themes(request: Request) -> list[dict]:
    """곡 만들기 테마 목록입니다. 화면과, 솔로를 곡 엔진으로 쓰는 다른 앱이 함께 읽습니다."""
    lang = language(request)
    return [{"id": t.id, "name": t.name(lang), "instrumental": t.instrumental, "duration": t.duration}
            for t in themes.THEMES]


@app.put("/api/upload")
async def api_upload(request: Request, name: str) -> dict:
    """내가 만들었거나 산 곡 파일 하나를 몸통 그대로 받아 보관함에 넣습니다. 같은 파일은 한 번만 들어갑니다."""
    suffix = Path(name).suffix.lower()
    if suffix not in upload.TYPES:
        raise SoloError(400, "upload.bad_type", name=Path(name).name[:100])
    tmp = LIB / f".upload-{secrets.token_hex(6)}{suffix}"
    digest, size = hashlib.sha256(), 0
    try:
        with tmp.open("wb") as out:
            async for chunk in request.stream():
                size += len(chunk)
                if size > UPLOAD_MAX:
                    raise SoloError(413, "upload.too_big", mb=UPLOAD_MAX // 1024 // 1024)
                digest.update(chunk)
                out.write(chunk)
        if size == 0:
            raise SoloError(400, "upload.not_audio")
        track_id = "up-" + digest.hexdigest()[:16]
        if library.find_audio(LIB, track_id):
            return {"id": track_id, "added": False}
        try:
            await asyncio.to_thread(upload.add_file, LIB, tmp, track_id, Path(name).stem)
        except upload.Rejected as error:
            raise SoloError(400, error.code)
    finally:
        tmp.unlink(missing_ok=True)
    return {"id": track_id, "added": True}


def stop_recorder(process: asyncio.subprocess.Process, job: dict | None) -> None:
    """녹음기와 녹음기가 띄운 크롬을 함께 끄고, 녹음이 남긴 임시 폴더를 치웁니다.
    녹음은 한 번에 하나씩만 돌므로 남은 임시 폴더는 지금 끈 작업의 것입니다."""
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    if job is None:
        return
    for leftover in LIB.glob(".recording-*"):
        shutil.rmtree(leftover, ignore_errors=True)


@app.post("/api/jobs/{job_id}/cancel")
async def api_cancel(job_id: str) -> dict:
    """대기 중이면 대기열에서 빼고, 녹음 중이면 녹음을 멈춥니다. 녹음하던 파일은 남기지 않습니다."""
    job = next((j for j in jobs if j["id"] == job_id), None)
    if job is None:
        raise SoloError(404, "job.not_found")
    if job["status"] not in ACTIVE:
        raise SoloError(409, "job.already_finished")
    stopped = msg({"recording": "job.stopped_recording", "making": "job.stopped_making"}.get(job["status"], "job.dequeued"))
    persist(job, status="canceled", detail=stopped)
    process = running.get(job_id)
    if process is not None:
        stop_recorder(process, job)
    if (task := making.get(job_id)) is not None:
        task.cancel()
    return {"canceled": job_id}


@app.post("/api/jobs/{job_id}/retry")
async def api_retry(job_id: str) -> dict:
    """실패했거나 멈춘 녹음을 같은 주소로 다시 대기열에 넣습니다."""
    job = next((j for j in jobs if j["id"] == job_id), None)
    if job is None:
        raise SoloError(404, "job.not_found")
    busy = any(j["key"] == job["key"] and j["status"] in ACTIVE for j in jobs)
    if job["status"] not in ("failed", "canceled") or busy:
        raise SoloError(409, "job.not_retryable")
    persist(job, status="queued", progress=0.0, detail="")
    queues[job["kind"]].put_nowait(job)
    return {"retried": job_id}


@app.get("/api/jobs/{job_id}/cover")
def api_job_cover(job_id: str):
    cover = job_cover(job_id) if re.fullmatch(r"[0-9a-f]{12}", job_id) else None
    if cover is None or not cover.exists():
        raise SoloError(404, "track.not_found")
    return FileResponse(cover, headers={"Cache-Control": "private, max-age=3600"})


@app.get("/api/jobs/{job_id}")
def api_job(job_id: str, request: Request) -> dict:
    """작업 하나의 상태입니다. 곡을 다 만들면 track 에 곡 id 가 들어가 /api/audio/{track} 로 받습니다."""
    job = next((j for j in jobs if j["id"] == job_id), None)
    if job is None:
        raise SoloError(404, "job.not_found")
    return job_json(job, request)


@app.get("/api/jobs")
def api_jobs(request: Request) -> list[dict]:
    return [job_json(j, request) for j in reversed(jobs)]


@app.post("/api/like/{track_id}")
def api_like(track_id: str) -> dict:
    find_track_file(track_id)
    liked = library.toggle_like(LIB, track_id)
    if liked is None:
        raise SoloError(404, "track.not_found")
    return {"liked": liked}


@app.delete("/api/tracks/{track_id}")
def api_delete(track_id: str) -> dict:
    """앱 목록에서만 뺍니다. 파일은 지우지 않고 archive/ 폴더로 옮겨 호스트에 남깁니다."""
    find_track_file(track_id)
    library.archive(LIB, track_id)
    return {"archived": track_id}


@app.delete("/api/tracks/{track_id}/file")
def api_erase(track_id: str) -> dict:
    """곡 파일까지 지웁니다. 공유 링크도 함께 끊어, 같은 이름의 곡이 다시 들어와도 옛 링크로 열리지 않습니다."""
    if library.locate(LIB, track_id) is None:
        raise SoloError(404, "track.not_found")
    shares.stop(LIB, track_id)
    library.erase(LIB, track_id)
    return {"erased": track_id}


@app.get("/api/archive")
def api_archive() -> list[dict]:
    return list_archived()


@app.post("/api/archive/{track_id}/restore")
def api_restore(track_id: str) -> dict:
    if library.find_audio(LIB / library.ARCHIVE, track_id) is None:
        raise SoloError(404, "archive.not_found")
    library.restore(LIB, track_id)
    return {"restored": track_id}


@app.post("/api/share/{track_id}")
def api_share(track_id: str, request: Request, days: Literal["1", "7", "30"] | None = None) -> dict:
    """로그인 없이 이 곡 하나를 들을 수 있는 링크를 만듭니다. 이미 있으면 그 링크이고, days 를 주면 기한을 다시 셉니다."""
    find_track_file(track_id)
    token, expires = shares.share(LIB, track_id, int(days) if days else None)
    return {"url": f"{public_origin(request)}/s/{token}", "expires": expires}


@app.get("/api/shares")
def api_shares(request: Request) -> list[dict]:
    """지금 열려 있는 공유 링크를 모두 줍니다. 목록에서 뺀 곡은 링크도 열리지 않으므로 넣지 않습니다."""
    titles = {t["id"]: t["title"] for t in list_tracks()}
    return [{"id": track_id, "title": titles[track_id], "url": f"{public_origin(request)}/s/{token}", "expires": expires}
            for track_id, (token, expires) in shares.current(LIB).items() if track_id in titles]


@app.delete("/api/share/{track_id}")
def api_unshare(track_id: str) -> dict:
    shares.stop(LIB, track_id)
    return {"stopped": track_id}


def shared_file(token: str) -> Path:
    """공유가 꺼졌거나 보관함에서 뺀 곡은 모두 똑같이 없는 것으로 답합니다."""
    track_id = shares.track_of(LIB, token)
    return find_track_file(track_id or "")


SHARE_HEADERS = {
    "Content-Security-Policy": "default-src 'none'; img-src 'self' data:; media-src 'self'; style-src 'unsafe-inline'; "
                               "script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "Referrer-Policy": "no-referrer", "X-Robots-Tag": "noindex, nofollow", "X-Content-Type-Options": "nosniff",
}


@app.get("/s/{token}", include_in_schema=False)
def share_page(token: str, request: Request) -> Response:
    try:
        audio = shared_file(token)
    except SoloError:
        return Response(shares.render_closed(language(request)), 404, SHARE_HEADERS, "text/html; charset=utf-8")
    found = tags.read(audio)
    page = shares.render(
        genres=credits.genres(found.get(tags.GENRE, ""), 3),
        lang=language(request), title=found.get(tags.TITLE) or "Solo", artist=found.get(tags.ARTIST, ""),
        seconds=tags.number(found.get(tags.DURATION)), base=f"/s/{token}", origin=public_origin(request),
        cover=audio.with_suffix(".jpg").exists())
    return Response(page, media_type="text/html; charset=utf-8", headers=SHARE_HEADERS)


@app.api_route("/s/{token}/audio", methods=["GET", "HEAD"], include_in_schema=False)
def share_audio(token: str, request: Request) -> Response:
    audio = shared_file(token)
    return ranged_file(audio, request, "audio/mp4" if audio.suffix == ".m4a" else "audio/mpeg")


@app.get("/s/{token}/cover", include_in_schema=False)
def share_cover(token: str) -> Response:
    cover = shared_file(token).with_suffix(".jpg")
    if not cover.exists():
        raise SoloError(404, "track.not_found")
    return FileResponse(cover)


@app.get("/s/{token}/preview", include_in_schema=False)
def share_preview(token: str) -> Response:
    """표지가 없는 곡의 링크 미리보기 그림입니다. 앱의 기본 그림은 로그인 뒤에 있어 여기서 내줍니다."""
    shared_file(token)
    image = WEB / "og-image.png"
    if not image.exists():
        raise SoloError(404, "track.not_found")
    return FileResponse(image)


# 인증 없이 열어 두는 길입니다. /s/ 아래는 공유 링크의 열쇠를 따로 확인합니다. 짝짓기 코드 교환은 코드 자체가 열쇠입니다.
OPEN_PATHS = {"/healthz", "/api/pair/claim"}
THROTTLE = auth.Throttle()


@app.middleware("http")
async def require_login(request: Request, call_next):
    """/api 는 늘 확인합니다. 화면 파일은 Access 를 쓸 때 Access 가 지키고, 비밀번호만 쓸 때는 여기서 지킵니다."""
    path = request.url.path
    guarded = path.startswith("/api/") or (PASSWORD and ACCESS is None)
    if path in OPEN_PATHS or not guarded or path.startswith("/s/") or has_ticket(request):
        return await call_next(request)
    authorization = request.headers.get("authorization", "")
    # 비밀번호를 맞혀 보는 쪽만 셉니다. 기기 토큰과 Access 로 들어오는 길은 잠기지 않습니다.
    guessing = bool(PASSWORD) and authorization[:6].lower() == "basic "
    address = request.client.host if request.client else ""
    if guessing and (wait := THROTTLE.wait(address)) > 0:
        return JSONResponse({"detail": messages.render(msg("auth.too_many"), language(request)), "code": "auth.too_many"},
                            status_code=429, headers={"Retry-After": str(int(wait) + 1)})
    who = auth.identify(
        lib=LIB,
        authorization=authorization,
        access_token=request.headers.get("cf-access-jwt-assertion") or request.cookies.get("CF_Authorization", ""),
        password=PASSWORD,
        access=ACCESS,
    )
    if who is None:
        if guessing:
            THROTTLE.fail(address)
        headers = {"WWW-Authenticate": 'Basic realm="Solo", charset="UTF-8"'} if PASSWORD and ACCESS is None else {}
        return JSONResponse({"detail": messages.render(msg("auth.required"), language(request)), "code": "auth.required"},
                            status_code=401, headers=headers)
    request.state.who = who
    return await call_next(request)


def owner_only(request: Request) -> auth.Who:
    who = getattr(request.state, "who", None)
    if who is None or not who.owner:
        raise SoloError(403, "auth.owner_only")
    return who


def public_origin(request: Request) -> str:
    if PUBLIC_URL:
        return PUBLIC_URL
    proto = request.headers.get("x-forwarded-proto", request.url.scheme)
    proto = proto if proto in ("http", "https") else "https"
    return f"{proto}://{request.headers.get('host', request.url.netloc)}"


@app.get("/api/me")
def api_me(request: Request):
    who: auth.Who = request.state.who
    return {"via": who.via, "owner": who.owner, "email": who.email, "device": who.device_id}


@app.post("/api/pair")
def api_pair(request: Request):
    """웹이 QR 로 띄울 짝짓기 주소를 만듭니다. 앱이 찍으면 /api/pair/claim 으로 기기 토큰을 받습니다."""
    who = owner_only(request)
    code, expires = auth.new_pair_code(LIB, account=who.account)
    server = public_origin(request)
    return {"server": server, "code": code, "expires": expires,
            "uri": "solo://pair?" + urlencode({"server": server, "code": code})}


class Claim(BaseModel):
    code: str
    name: str = ""
    platform: str = ""


@app.post("/api/pair/claim")
def api_pair_claim(body: Claim):
    device = auth.claim_pair_code(LIB, body.code, body.name, body.platform)
    if device is None:
        raise SoloError(400, "pair.invalid")
    events.info("device paired: %s", device["id"])
    return device


@app.get("/api/devices")
def api_devices(request: Request):
    owner_only(request)
    return auth.list_devices(LIB)


@app.delete("/api/devices/{device_id}")
def api_device_remove(device_id: str, request: Request):
    owner_only(request)
    if not auth.remove_device(LIB, device_id):
        raise SoloError(404, "device.not_found")
    events.info("device unpaired: %s", device_id)
    return {"removed": device_id}


@app.get("/healthz")
def healthz() -> dict:
    return {"ok": True}


@app.middleware("http")
async def no_stale_shell(request: Request, call_next):
    """화면 파일은 매번 재검증한다. 옛 CSS/JS 와 새 HTML 이 섞이면 화면이 깨진다."""
    resp = await call_next(request)
    if not request.url.path.startswith("/api/"):
        resp.headers["Cache-Control"] = "no-cache"
    # 올린 파일을 다른 형식으로 읽거나 남의 사이트가 화면을 틀 안에 넣지 못하게 합니다.
    resp.headers.setdefault("X-Content-Type-Options", "nosniff")
    resp.headers.setdefault("X-Frame-Options", "SAMEORIGIN")
    resp.headers.setdefault("Referrer-Policy", "same-origin")
    return resp


def apk_info() -> dict | None:
    apk = APK_DIR / "solo.apk"
    if not apk.is_file():
        return None
    version_file = APK_DIR / "version.txt"
    version = version_file.read_text().strip() if version_file.is_file() else ""
    return {"version": version, "size": apk.stat().st_size, "url": "/solo.apk"}


@app.get("/api/app")
def api_app():
    """웹 화면이 앱 받기 버튼을 띄울지 정할 때 씁니다."""
    return {"android": apk_info(), "make": maker.enabled()}


@app.get("/solo.apk", include_in_schema=False)
def solo_apk():
    if apk_info() is None:
        raise SoloError(404, "app.no_apk")
    return FileResponse(APK_DIR / "solo.apk", filename="Solo.apk",
                        media_type="application/vnd.android.package-archive")


@app.get("/", include_in_schema=False)
def index(request: Request) -> Response:
    """링크 미리보기는 절대 주소를 요구하므로, 요청이 들어온 주소를 OG 이미지 경로에 넣습니다."""
    proto = request.headers.get("x-forwarded-proto", request.url.scheme)
    proto = proto if proto in ("http", "https") else "https"
    origin = html.escape(f"{proto}://{request.headers.get('host', request.url.netloc)}", quote=True)
    page = (WEB / "index.html").read_text().replace("__SOLO_ORIGIN__", origin)
    return Response(page, media_type="text/html; charset=utf-8")


if WEB.is_dir():
    app.mount("/", StaticFiles(directory=WEB, html=True), name="web")
