"""곡 만들기: GLM 의 답 읽기, 그래픽 카드 비우기, ACE 진행률, 그리고 대기열을 거쳐 보관함에 들어가는 흐름입니다."""

import asyncio
import json
import subprocess
import time

import pytest

from app import maker


@pytest.fixture(autouse=True)
def cold_ace(monkeypatch):
    """테스트마다 켜 둔 ACE 없이 시작하고, 따로 정하지 않으면 곡마다 ACE 를 끕니다."""
    monkeypatch.setattr(maker, "_warm", maker._Warm())
    monkeypatch.setattr(maker, "LINGER_SECONDS", 0)


class CountingAce:
    """띄운 횟수와 끈 횟수만 세는 가짜 ACE 입니다."""
    started = stopped = 0

    def __init__(self, log_path):
        self.up = False

    def start(self):
        CountingAce.started += 1
        self.up = True

    def alive(self):
        return self.up

    def render(self, song, duration, on_progress, origin=None, hear=None):
        return maker.Rendered(b"MP3", None, 30.0)

    def stop(self, grace=60):
        CountingAce.stopped += 1
        self.up = False


def sine_mp3(tmp_path) -> bytes:
    out = tmp_path / "_tone" / "tone.mp3"  # tmp_path 는 보관함 폴더이기도 해서 곡으로 잡히지 않게 따로 둡니다
    out.parent.mkdir(exist_ok=True)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                    "-codec:a", "libmp3lame", str(out)], check=True)
    return out.read_bytes()


def test_reply_in_a_code_fence_is_read_as_a_song():
    reply = '```json\n{"title": "새벽 버스", "caption": "Indie folk, soft male vocal, 92 BPM", ' \
            '"lyrics": "[Verse 1]\\n창밖에 불빛", "language": "KO"}\n```'

    song = maker.parse_song(reply)

    assert (song.title, song.language) == ("새벽 버스", "ko")
    assert song.lyrics.startswith("[Verse 1]")


def test_lyrics_the_user_wrote_are_sung_as_written():
    reply = '{"title": "T", "caption": "Synth pop", "lyrics": "[Verse]\\nGLM rewrote this", "language": "en"}'

    song = maker.parse_song(reply, given_lyrics="[Chorus]\nmy own words")

    assert song.lyrics == "[Chorus]\nmy own words"


def test_instrumental_keeps_only_the_section_tags():
    reply = '{"title": "T", "caption": "Lo-fi, instrumental", "lyrics": "[Intro]\\nla la\\n[Outro]", "language": "en"}'

    song = maker.parse_song(reply, instrumental=True)

    assert song.lyrics == "[Intro]\n\n[Outro]"


@pytest.mark.parametrize("reply", ["not json at all", '{"title": "", "caption": "x"}', '{"title": "x"}'])
def test_reply_without_a_title_and_caption_is_a_failure(reply):
    with pytest.raises(maker.MakeError) as caught:
        maker.parse_song(reply)
    assert caught.value.code == "make.glm_failed"


def test_song_text_is_cut_to_what_ace_reads():
    reply = '{"title": "T", "caption": "Rock", "lyrics": "' + "가" * 5000 + '", "language": "zz9"}'

    song = maker.parse_song(reply)

    assert len(song.caption) + len(song.lyrics) == maker.SONG_TEXT_MAX
    assert song.language == ""


def test_gpu_is_freed_only_after_comfyui_finishes_its_queue(monkeypatch):
    queue_answers = iter([{"queue_running": [["x"]], "queue_pending": []}, {"queue_running": [], "queue_pending": []}])
    calls = []

    def fake_http(url, body=None, timeout=30):
        calls.append(url.rsplit("/", 1)[-1])
        return next(queue_answers) if url.endswith("/queue") else {}

    monkeypatch.setattr(maker, "COMFY_URL", "http://comfy")
    monkeypatch.setattr(maker, "_http", fake_http)
    monkeypatch.setattr(maker, "free_mib", lambda: 11000)

    maker.free_gpu(sleep=lambda _: None)

    assert calls == ["queue", "queue", "free"]


def test_gpu_that_never_frees_up_gives_up(monkeypatch):
    now = [0.0]

    def clock():
        return now[0]

    def sleep(seconds):
        now[0] += seconds

    monkeypatch.setattr(maker, "COMFY_URL", "")
    monkeypatch.setattr(maker, "free_mib", lambda: 3000)

    with pytest.raises(maker.MakeError) as caught:
        maker.free_gpu(clock=clock, sleep=sleep)
    assert caught.value.code == "make.gpu_busy"


def test_render_reports_progress_by_audio_heard_and_fetches_the_mp3(monkeypatch, tmp_path):
    pages = iter([
        {"status": "running", "events": [{"seq": 1, "event": "metadata", "metadata": {"duration": 10}},
                                         {"seq": 2, "event": "audio", "start": 0, "end": 240000, "sample_rate": 48000}]},
        {"status": "complete", "events": [{"seq": 3, "event": "audio", "start": 0, "end": 480000, "sample_rate": 48000}]},
    ])

    def fake_http(url, body=None, timeout=30):
        return {"id": "s1"} if url.endswith("/api/sessions") else next(pages)

    class Reply:
        def __init__(self, data, kind):
            self.data, self.headers = data, type("H", (), {"get_content_maintype": lambda _: kind})()

        def __enter__(self):
            return self

        def __exit__(self, *exc):
            return False

        def read(self):
            return self.data

    monkeypatch.setattr(maker, "_http", fake_http)
    monkeypatch.setattr(maker.urllib.request, "urlopen",
                        lambda url, timeout=0: Reply(b"MP3", "audio") if url.endswith("/mp3") else Reply(b"PNG", "image"))
    monkeypatch.setattr(maker, "POLL_SECONDS", 0)
    seen = []

    rendered = maker.Ace(tmp_path / "ace.log").render(maker.Song("T", "Rock", "", "en"), None, lambda *at: seen.append(at))

    assert seen == [(5.0, 10.0), (10.0, 10.0)]
    assert (rendered.mp3, rendered.cover, rendered.duration) == (b"MP3", b"PNG", 10.0)


def test_render_gives_way_when_comfyui_gets_a_job(monkeypatch, tmp_path):
    def fake_http(url, body=None, timeout=30):
        if url.endswith("/queue"):
            return {"queue_running": [], "queue_pending": [["cat photo"]]}
        if url.endswith("/api/sessions"):
            return {"id": "s1"}
        return {"status": "running", "events": []}

    monkeypatch.setattr(maker, "COMFY_URL", "http://comfy")
    monkeypatch.setattr(maker, "_http", fake_http)
    monkeypatch.setattr(maker, "POLL_SECONDS", 0)

    with pytest.raises(maker.Yielded):
        maker.Ace(tmp_path / "ace.log").render(maker.Song("T", "Rock", "", "en"), None, lambda *_: None)


def test_a_song_that_gave_way_starts_over_after_comfyui_is_done(monkeypatch, tmp_path):
    renders = iter([maker.Yielded(), maker.Rendered(b"MP3", None, 30.0)])
    stops = []

    class FakeAce:
        def __init__(self, log_path):
            pass

        def start(self):
            pass

        def render(self, song, duration, on_progress, origin=None, hear=None):
            outcome = next(renders)
            if isinstance(outcome, Exception):
                raise outcome
            return outcome

        def stop(self, grace=60):
            stops.append(grace)

    monkeypatch.setattr(maker, "Ace", FakeAce)
    monkeypatch.setattr(maker, "free_gpu", lambda quiet=0: None)
    stages = []

    rendered = asyncio.run(maker.run_ace(maker.Song("T", "Rock", "", "en"), None, tmp_path / "ace.log",
                                         stages.append, lambda *_: None))

    assert rendered.mp3 == b"MP3"
    assert stages == ["make.waiting_gpu", "make.loading", "make.rendering",
                      "make.yielded", "make.loading", "make.rendering"]
    assert stops == [maker.YIELD_GRACE_SECONDS, 60.0]


def test_a_song_that_keeps_giving_way_gives_up(monkeypatch, tmp_path):
    class AlwaysYields:
        def __init__(self, log_path):
            pass

        def start(self):
            raise maker.Yielded

        def stop(self, grace=60):
            pass

    monkeypatch.setattr(maker, "Ace", AlwaysYields)
    monkeypatch.setattr(maker, "free_gpu", lambda quiet=0: None)

    with pytest.raises(maker.MakeError) as failure:
        asyncio.run(maker.run_ace(maker.Song("T", "Rock", "", "en"), None, tmp_path / "ace.log",
                                  lambda _: None, lambda *_: None))
    assert failure.value.code == "make.gpu_busy"


def test_make_endpoint_is_closed_until_ace_and_glm_are_configured(client):
    response = client.post("/api/make", json={"idea": "a quiet piano song"})

    assert response.status_code == 503
    assert response.json()["code"] == "make.unavailable"


def wait_for(client, predicate, seconds=10.0):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        jobs = client.get("/api/jobs").json()
        if jobs and predicate(jobs[0]):
            return jobs[0]
        time.sleep(0.05)
    raise AssertionError(client.get("/api/jobs").json())


@pytest.fixture
def make_client(lib, monkeypatch):
    from tests.conftest import make_client as build

    monkeypatch.setattr(maker, "enabled", lambda: True)
    monkeypatch.setattr(maker, "write_song", lambda idea, lyrics="", instrumental=False, brief="", duration=None:
                        maker.Song("비 오는 오후", "Jazz piano, brushed drums", "[Verse 1]\n빗소리", "ko"))
    return lambda: build(lib, monkeypatch)


def test_made_song_lands_in_the_library_with_its_lyrics_and_style(make_client, monkeypatch, tmp_path):
    mp3 = sine_mp3(tmp_path)
    stages = []

    async def fake_ace(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        on_stage("make.waiting_gpu")
        on_stage("make.rendering")
        stages.append(song.title)
        on_progress(0.5, 1.0)
        return maker.Rendered(mp3, None, 1.0)

    monkeypatch.setattr(maker, "run_ace", fake_ace)
    with make_client() as c:
        made = c.post("/api/make", json={"idea": "비 오는 날 듣는 재즈"})
        assert made.status_code == 200

        job = wait_for(c, lambda j: j["status"] == "done")
        tracks = c.get("/api/tracks").json()
        info = c.get(f"/api/info/ace-{job['id']}").json()

    assert stages == ["비 오는 오후"]
    assert job["kind"] == "make" and job["title"] == "비 오는 오후"
    assert [(t["id"], t["source"]) for t in tracks] == [(f"ace-{job['id']}", "ace")]
    assert (info["genre"], info["lyrics"]) == ("Jazz piano, brushed drums", "[Verse 1]\n빗소리")


def test_failed_making_shows_the_reason_and_can_be_retried(make_client, monkeypatch):
    async def broken_ace(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        raise maker.MakeError("make.gpu_busy")

    monkeypatch.setattr(maker, "run_ace", broken_ace)
    with make_client() as c:
        c.post("/api/make", json={"idea": "x"}, headers={"accept-language": "en"})
        job = wait_for(c, lambda j: j["status"] == "failed")
        detail = c.get("/api/jobs?lang=en").json()[0]["detail"]
        retried = c.post(f"/api/jobs/{job['id']}/retry")

    assert "30 minutes" in detail
    assert retried.status_code == 200


def test_cancelling_a_song_being_made_stops_ace(make_client, monkeypatch):
    stopped = []

    async def slow_ace(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        on_stage("make.rendering")
        try:
            await asyncio.sleep(60)
        finally:
            stopped.append(True)

    monkeypatch.setattr(maker, "run_ace", slow_ace)
    with make_client() as c:
        c.post("/api/make", json={"idea": "x"})
        job = wait_for(c, lambda j: j["status"] == "making" and j["detail"])
        assert c.post(f"/api/jobs/{job['id']}/cancel").status_code == 200
        wait_for(c, lambda j: j["status"] == "canceled")
        deadline = time.monotonic() + 5
        while not stopped and time.monotonic() < deadline:
            time.sleep(0.05)

    assert stopped == [True]


@pytest.mark.parametrize("body", [{"idea": "   "}, {"idea": "x" * 2001}, {"idea": "x", "duration": 5}])
def test_make_request_out_of_bounds_is_refused(make_client, body):
    with make_client() as c:
        assert c.post("/api/make", json=body).status_code == 400


def test_queued_songs_reuse_the_running_ace_and_it_stops_when_idle(monkeypatch, tmp_path):
    monkeypatch.setattr(maker, "Ace", CountingAce)
    monkeypatch.setattr(CountingAce, "started", 0)
    monkeypatch.setattr(CountingAce, "stopped", 0)
    monkeypatch.setattr(maker, "free_gpu", lambda quiet=0: None)
    monkeypatch.setattr(maker, "LINGER_SECONDS", 0.05)
    monkeypatch.setattr(maker, "POLL_SECONDS", 0.01)
    monkeypatch.setattr(maker, "COMFY_URL", "")
    song = maker.Song("T", "Rock", "", "en")

    async def two_songs_then_idle():
        for _ in range(2):
            await maker.run_ace(song, None, tmp_path / "ace.log", lambda _: None, lambda *_: None)
        warm_between = CountingAce.stopped
        await asyncio.sleep(0.2)
        return warm_between

    stopped_between = asyncio.run(two_songs_then_idle())

    assert (CountingAce.started, stopped_between, CountingAce.stopped) == (1, 0, 1)


def test_an_idle_ace_gives_the_card_to_comfyui_at_once(monkeypatch, tmp_path):
    monkeypatch.setattr(maker, "Ace", CountingAce)
    monkeypatch.setattr(CountingAce, "stopped", 0)
    monkeypatch.setattr(maker, "free_gpu", lambda quiet=0: None)
    monkeypatch.setattr(maker, "LINGER_SECONDS", 60)
    monkeypatch.setattr(maker, "POLL_SECONDS", 0.01)
    monkeypatch.setattr(maker, "COMFY_URL", "http://comfy")
    monkeypatch.setattr(maker, "_http", lambda url, body=None, timeout=30: {"queue_pending": [["cat photo"]]})

    async def one_song_then_a_photo():
        await maker.run_ace(maker.Song("T", "Rock", "", "en"), None, tmp_path / "ace.log",
                            lambda _: None, lambda *_: None)
        await asyncio.sleep(0.2)

    asyncio.run(one_song_then_a_photo())

    assert CountingAce.stopped == 1
    assert maker._warm.ace is None


def test_after_giving_way_the_card_is_taken_back_only_once_comfyui_stays_quiet(monkeypatch):
    busy = iter([True, False, True, False, False, False])
    now = [0.0]

    def sleep(seconds):
        now[0] += seconds

    monkeypatch.setattr(maker, "COMFY_URL", "")
    monkeypatch.setattr(maker, "comfy_busy", lambda: next(busy))
    monkeypatch.setattr(maker, "free_mib", lambda: 11000)

    maker.free_gpu(clock=lambda: now[0], sleep=sleep, quiet=10)

    assert now[0] == 25.0  # 두 번째 사진이 끝난 15초부터 10초를 더 조용히 기다렸습니다


# ---------------------------------------------------------------- 테마와 엔진

def test_every_theme_has_three_languages_and_something_to_vary():
    from app import themes

    assert len({t.id for t in themes.THEMES}) == len(themes.THEMES)
    for theme in themes.THEMES:
        assert {"ko", "en", "ja"} <= set(theme.names), theme.id
        assert theme.brief and theme.axes, theme.id


def test_songs_of_one_theme_each_get_a_different_variation():
    import random

    from app import themes

    picks = themes.variations(themes.BY_ID["game-field"], 4, random.Random(7))

    assert len({tuple(sorted(p.items())) for p in picks}) == 4
    assert all({"tempo", "lead", "mood"} <= set(p) for p in picks)


def test_brief_asks_each_song_of_a_batch_to_stand_apart():
    from app import themes

    theme = themes.BY_ID["cafe"]
    one = themes.brief_text(theme, {"lead": "jazz piano"}, 0, 1)
    batch = themes.brief_text(theme, {"lead": "jazz piano"}, 1, 3)

    assert "Theme: Cafe" in one and "jazz piano" in one and "song 2 of 3" not in one
    assert "song 2 of 3" in batch


def test_a_theme_alone_is_enough_and_fills_in_its_defaults(make_client, monkeypatch):
    async def never_done(*_, **__):
        await asyncio.Event().wait()

    monkeypatch.setattr(maker, "run_ace", never_done)
    with make_client() as c:
        made = c.post("/api/make", json={"theme": "game-battle", "count": 3})
        queued = [c.get(f"/api/jobs/{job_id}").json() for job_id in made.json()["ids"]]

    assert made.status_code == 200 and len(queued) == 3
    requests = [job["request"] for job in queued]
    assert all(r["instrumental"] and r["duration"] == 90 and r["theme"] == "game-battle" for r in requests)
    assert len({r["brief"] for r in requests}) == 3
    waiting = [job for job in queued if job["status"] == "queued"]
    assert len(waiting) >= 2 and all(job["title"] == "게임 전투" for job in waiting)


def test_a_made_song_reports_its_track_and_joins_its_theme_album(make_client, monkeypatch, tmp_path):
    mp3 = sine_mp3(tmp_path)

    async def fake_ace(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        return maker.Rendered(mp3, None, 1.0)

    monkeypatch.setattr(maker, "run_ace", fake_ace)
    with make_client() as c:
        job_id = c.post("/api/make", json={"theme": "cat", "idea": "치즈 고양이"}).json()["id"]
        wait_for(c, lambda j: j["status"] == "done")
        job = c.get(f"/api/jobs/{job_id}").json()
        info = c.get(f"/api/info/{job['track']}").json()

    assert job["track"] == f"ace-{job_id}"
    assert info["album"] == "고양이"


def test_themes_are_listed_in_the_reader_language(make_client):
    with make_client() as c:
        ko = c.get("/api/themes", headers={"Accept-Language": "ko"}).json()
        ja = c.get("/api/themes?lang=ja").json()

    assert ko[0]["id"] == ja[0]["id"] == "game-field"
    assert (ko[0]["name"], ja[0]["name"]) == ("게임 필드", "ゲームフィールド")


@pytest.mark.parametrize("body, code", [
    ({"theme": "polka-on-mars"}, "make.bad_theme"),
    ({"theme": "cafe", "count": 0}, "make.bad_count"),
    ({"theme": "cafe", "count": 9}, "make.bad_count"),
    ({"count": 2}, "make.bad_request"),
])
def test_bad_theme_requests_are_refused(make_client, body, code):
    with make_client() as c:
        reply = c.post("/api/make", json=body)

    assert (reply.status_code, reply.json()["code"]) == (400, code)


def test_unknown_job_is_404(make_client):
    with make_client() as c:
        assert c.get("/api/jobs/nope").status_code == 404


# ---------------------------------------------------------------- 단계, 미리 듣기, 늘이기와 리믹스

SCORE = """X:1
M:4/4
V: Vocal clef=treble
V: Ins clef=treble
K:C
% intro
V: Vocal
z32|z32|
V: Ins
Z|Z|
% verse
V: Vocal
c32|c32|c32|c32|
V: Ins
Z|Z|Z|Z|
% chorus
V: Vocal
g32|g32|g32|g32|
V: Ins
Z|Z|Z|Z|
% outro
V: Vocal
z32|z32|
V: Ins
Z|Z|
"""


def test_a_longer_score_keeps_its_opening_and_ending_and_repeats_the_middle():
    longer = maker.lengthen(SCORE, 2)

    assert maker.section_names(longer) == ["intro", "verse", "chorus", "verse", "chorus", "verse", "outro"]
    assert longer.startswith("X:1\nM:4/4\n")
    assert maker.lengthen(SCORE, 1) == SCORE


def ace_library(tmp_path, monkeypatch, caption, seconds):
    folder = tmp_path / "_ace" / "versions" / "abc"
    folder.mkdir(parents=True)
    (folder / "session.json").write_text(json.dumps(
        {"id": "abc", "status": "complete", "options": {"caption": caption}, "samples": int(seconds * 48000)}))
    (folder / "events.jsonl").write_text(
        json.dumps({"event": "abc", "text": "X:1\n% in"}) + "\n" + json.dumps({"event": "abc", "text": SCORE}) + "\n")
    monkeypatch.setattr(maker, "ACE_OUT", str(tmp_path / "_ace"))


def test_the_score_of_a_song_is_found_by_its_style_and_length(tmp_path, monkeypatch):
    ace_library(tmp_path, monkeypatch, "Jazz", 30)

    assert maker.find_origin("remix", "Jazz", 30.1).score == SCORE
    with pytest.raises(maker.MakeError) as missing:
        maker.find_origin("remix", "Jazz", 45)
    assert missing.value.code == "make.no_origin"


def make_one(c, mp3, monkeypatch):
    async def fake_ace(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        fake_ace.asked = (song, duration, origin)
        return maker.Rendered(mp3, None, 1.0)

    monkeypatch.setattr(maker, "run_ace", fake_ace)
    made = c.post("/api/make", json={"idea": "비 오는 날"}).json()["id"]
    wait_for(c, lambda j: j["status"] == "done")
    return f"ace-{made}", fake_ace


def test_a_remix_keeps_the_score_and_a_longer_version_stretches_it(make_client, monkeypatch, tmp_path):
    ace_library(tmp_path, monkeypatch, "Jazz piano, brushed drums", 1.0)
    with make_client() as c:
        track, ace = make_one(c, sine_mp3(tmp_path), monkeypatch)

        assert c.post("/api/make", json={"mode": "remix", "origin": track, "idea": "로파이로"}).status_code == 200
        wait_for(c, lambda j: j["status"] == "done" and j["request"].get("mode") == "remix")
        remix = ace.asked
        assert c.post("/api/make", json={"mode": "extend", "origin": track, "duration": 20}).status_code == 200
        wait_for(c, lambda j: j["status"] == "done" and j["request"].get("mode") == "extend")
        longer = ace.asked
        count = len(c.get("/api/tracks").json())

    assert (remix[1], remix[2].kind, remix[2].score) == (10, "remix", SCORE)
    assert (longer[1], longer[2].kind) == (20, "extend")
    assert len(maker.section_names(longer[2].score)) > len(maker.section_names(SCORE))
    assert count == 3  # 원래 곡은 그대로 있습니다


@pytest.mark.parametrize("body, code", [
    ({"mode": "extend", "duration": 5}, "make.bad_extend"),
    ({"mode": "extend", "duration": 700}, "make.bad_extend"),
    ({"mode": "extend"}, "make.bad_extend"),
    ({"mode": "remix"}, "make.bad_request"),
])
def test_remakes_out_of_bounds_are_refused(make_client, monkeypatch, tmp_path, body, code):
    ace_library(tmp_path, monkeypatch, "Jazz piano, brushed drums", 1.0)
    with make_client() as c:
        track, _ = make_one(c, sine_mp3(tmp_path), monkeypatch)
        reply = c.post("/api/make", json={**body, "origin": track})

    assert reply.json()["code"] == code


def test_a_song_without_its_score_can_not_be_remixed(make_client, monkeypatch, tmp_path):
    monkeypatch.setattr(maker, "ACE_OUT", str(tmp_path / "_nothing"))
    with make_client() as c:
        track, _ = make_one(c, sine_mp3(tmp_path), monkeypatch)
        reply = c.post("/api/make", json={"mode": "remix", "origin": track, "idea": "x"})

    assert (reply.status_code, reply.json()["code"]) == (409, "make.no_origin")


def test_the_part_already_made_can_be_heard_before_the_song_is_done(make_client, monkeypatch, tmp_path):
    mp3 = sine_mp3(tmp_path)

    async def two_halves(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        on_stage("make.rendering")
        hear.write_bytes(b"first half ")
        on_progress(4.0, 10.0)
        await asyncio.sleep(0.6)
        with hear.open("ab") as live:
            live.write(b"second half")
        await asyncio.sleep(0.6)
        return maker.Rendered(mp3, None, 1.0)

    monkeypatch.setattr(maker, "run_ace", two_halves)
    with make_client() as c:
        made = c.post("/api/make", json={"idea": "x"}).json()["id"]
        job = wait_for(c, lambda j: j["heard"] > 0)
        live = c.get(f"/api/audio/ace-{made}")
        wait_for(c, lambda j: j["status"] == "done")
        whole = c.get(f"/api/audio/ace-{made}")

    assert (job["stage"], job["heard"], job["duration"], job["progress"]) == ("sounding", 4.0, 10.0, 0.4)
    assert live.content == b"first half second half"
    assert live.headers["cache-control"] == "no-store"
    assert len(whole.content) >= len(mp3) // 2 and whole.content != live.content
    assert not list(tmp_path.rglob("*.live.mp3"))


def test_live_audio_becomes_a_playable_mp3_while_it_grows(tmp_path):
    from app import live

    tape = live.LiveMp3(tmp_path / "live.mp3")
    tape.feed(b"\0" * 48000 * 8 * 3, 48000 * 3)
    deadline = time.monotonic() + 5
    while (tmp_path / "live.mp3").stat().st_size < 48000 and time.monotonic() < deadline:
        time.sleep(0.05)
    before_the_end = (tmp_path / "live.mp3").stat().st_size
    tape.close()

    assert before_the_end >= 48000  # 192kbps 로 2초가 넘습니다
    length = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                             str(tmp_path / "live.mp3")], capture_output=True, text=True, check=True).stdout
    assert 2.8 < float(length) < 3.3


def test_the_cover_is_painted_before_the_model_loads(make_client, monkeypatch, tmp_path):
    from app import cover_art

    painted = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "lavfi", "-i", "color=red:s=64x64", "-frames:v", "1",
                              "-f", "image2pipe", "-c:v", "png", "-"], capture_output=True, check=True).stdout
    monkeypatch.setattr(maker, "write_song", lambda *_: maker.Song("T", "Rock", "la", "en", "a red door"))
    monkeypatch.setattr(cover_art, "paint", lambda scene, seed: painted if scene == "a red door" else None)
    seen = {}

    async def look(song, duration, log_path, on_stage, on_progress, origin=None, hear=None):
        await asyncio.sleep(0.4)
        return maker.Rendered(sine_mp3(tmp_path), b"ace cover", 1.0)

    monkeypatch.setattr(maker, "run_ace", look)
    with make_client() as c:
        made = c.post("/api/make", json={"idea": "x"}).json()["id"]
        wait_for(c, lambda j: j.get("cover"))
        seen["early"] = c.get(f"/api/cover/ace-{made}").status_code
        wait_for(c, lambda j: j["status"] == "done")
        seen["track"] = c.get("/api/tracks").json()[0]

    assert seen["early"] == 200
    assert seen["track"]["cover"] and seen["track"]["cover_version"] > 0


def test_opening_the_make_sheet_loads_the_model_once(monkeypatch, tmp_path):
    monkeypatch.setattr(maker, "Ace", CountingAce)
    monkeypatch.setattr(CountingAce, "started", 0)
    monkeypatch.setattr(maker, "free_gpu", lambda quiet=0: None)
    monkeypatch.setattr(maker, "comfy_busy", lambda: False)
    monkeypatch.setattr(maker, "LINGER_SECONDS", 60)
    monkeypatch.setattr(maker, "COMFY_URL", "")

    async def open_twice_then_make():
        first, second = maker.warm(tmp_path / "ace.log"), maker.warm(tmp_path / "ace.log")
        await maker.run_ace(maker.Song("T", "Rock", "", "en"), None, tmp_path / "ace.log", lambda _: None, lambda *_: None)
        await maker.shutdown()
        return first, second

    assert asyncio.run(open_twice_then_make()) == (True, False)
    assert CountingAce.started == 1


def test_the_model_is_not_loaded_ahead_while_comfyui_works(monkeypatch, tmp_path):
    monkeypatch.setattr(maker, "Ace", CountingAce)
    monkeypatch.setattr(CountingAce, "started", 0)
    monkeypatch.setattr(maker, "comfy_busy", lambda: True)

    async def open_sheet():
        maker.warm(tmp_path / "ace.log")
        await maker._warm.rising

    asyncio.run(open_sheet())
    assert CountingAce.started == 0


def test_a_song_is_finished_even_if_listening_ahead_breaks(monkeypatch, tmp_path):
    pages = iter([{"status": "running", "events": [{"seq": 1, "event": "audio", "end": 48000}]},
                  {"status": "complete", "events": [{"seq": 2, "event": "audio", "end": 96000}]}])

    def no_pcm(self, session, start, end):
        raise OSError("gone")

    class Reply:
        headers = type("H", (), {"get_content_maintype": lambda _: "image"})()

        def __enter__(self):
            return self

        def __exit__(self, *exc):
            return False

        def read(self):
            return b"DATA"

    monkeypatch.setattr(maker, "_http", lambda url, body=None, timeout=30: {"id": "s1"} if body else next(pages))
    monkeypatch.setattr(maker, "make_way", lambda: None)
    monkeypatch.setattr(maker, "POLL_SECONDS", 0)
    monkeypatch.setattr(maker.Ace, "pcm", no_pcm)
    monkeypatch.setattr(maker.urllib.request, "urlopen", lambda url, timeout=0: Reply())

    rendered = maker.Ace(tmp_path / "ace.log").render(maker.Song("T", "Rock", "", "en"), 2, lambda *_: None,
                                                      hear=tmp_path / "live.mp3")

    assert (rendered.mp3, rendered.duration) == (b"DATA", 2.0)
