"""곡 만들기 프롬프트와 스니펫 기억: 계정별로 나뉘고, 짝지은 폰은 QR 을 띄운 사람의 것을 봅니다."""

import sqlite3

import pytest

from app import auth, maker, prompts
from tests.conftest import make_client


class ByName:
    """토큰 글자를 그대로 이메일로 보는 가짜 Access 입니다."""

    def email(self, token):
        return f"{token}@example.com"


def as_(name):
    return {"cf-access-jwt-assertion": name}


@pytest.fixture
def c(lib, monkeypatch):
    async def never(song, duration, log_path, on_stage, on_progress):
        raise maker.MakeError("make.gpu_busy")

    monkeypatch.setattr(maker, "ACE_BIN", "ace")
    monkeypatch.setattr(maker, "GLM_KEY", "k")
    monkeypatch.setattr(maker, "write_song", lambda *a: maker.Song("Written title", "Jazz", "", "en"))
    monkeypatch.setattr(maker, "run_ace", never)
    with make_client(lib, monkeypatch) as client:
        import app.main as main
        monkeypatch.setattr(main, "ACCESS", ByName())
        yield client


def recent(c, who):
    return c.get("/api/prompts", headers=who).json()["recent"]


def test_a_used_prompt_comes_back_whole_and_only_to_its_writer(c):
    body = {"idea": "rainy jazz", "lyrics": "[Verse]\nrain", "theme": "cafe", "instrumental": False}
    assert c.post("/api/make", json=body, headers=as_("ann")).status_code == 200

    [mine] = recent(c, as_("ann"))
    assert {k: mine[k] for k in body} == body
    assert recent(c, as_("bob")) == []
    assert c.delete(f"/api/prompts/{mine['id']}", headers=as_("bob")).status_code == 404
    assert c.delete(f"/api/prompts/{mine['id']}", headers=as_("ann")).status_code == 200
    assert recent(c, as_("ann")) == []


def test_using_a_prompt_again_moves_it_to_the_front(c):
    for idea in ("one", "two", "one"):
        c.post("/api/make", json={"idea": idea}, headers=as_("ann"))
    assert [p["idea"] for p in recent(c, as_("ann"))] == ["one", "two"]


def test_old_prompts_drop_off_without_touching_other_people(lib):
    prompts.remember(lib, "bob", idea="keep", lyrics="", theme="", instrumental=False)
    for n in range(prompts.RECENT_KEPT + 3):
        prompts.remember(lib, "ann", idea=str(n), lyrics="", theme="", instrumental=False)
    assert len(prompts.recent(lib, "ann")) == prompts.RECENT_KEPT
    assert [p["idea"] for p in prompts.recent(lib, "bob")] == ["keep"]


def test_the_job_list_hides_what_other_people_asked_for(c):
    made = c.post("/api/make", json={"idea": "secret wish"}, headers=as_("ann")).json()
    for path in ("/api/jobs", f"/api/jobs/{made['id']}"):
        theirs = c.get(path, headers=as_("bob"))
        assert "secret wish" not in theirs.text and "ann@example.com" not in theirs.text
    mine = c.get(f"/api/jobs/{made['id']}", headers=as_("ann"))
    assert mine.json()["mine"] is True and mine.json()["request"]["idea"] == "secret wish"
    assert "ann@example.com" not in mine.text


def test_snippets_are_kept_per_person_without_doubles(c):
    first = c.post("/api/snippets", json={"text": "  female   vocal "}, headers=as_("ann")).json()
    again = c.post("/api/snippets", json={"text": "female vocal"}, headers=as_("ann")).json()
    assert first == again and first["text"] == "female vocal"
    assert c.get("/api/prompts", headers=as_("bob")).json()["snippets"] == []
    assert c.delete(f"/api/snippets/{first['id']}", headers=as_("bob")).status_code == 404
    assert c.delete(f"/api/snippets/{first['id']}", headers=as_("ann")).status_code == 200


def test_empty_long_and_too_many_snippets_are_refused(c, lib):
    for text in ("  ", "x" * (prompts.SNIPPET_MAX + 1)):
        assert c.post("/api/snippets", json={"text": text}, headers=as_("ann")).status_code == 400
    for n in range(prompts.SNIPPETS_KEPT):
        prompts.add_snippet(lib, "ann@example.com", str(n))
    assert c.post("/api/snippets", json={"text": "one more"}, headers=as_("ann")).json()["code"] == "snippet.full"


def test_a_paired_phone_shares_prompts_with_whoever_showed_the_qr(c):
    code = c.post("/api/pair", headers=as_("ann")).json()["code"]
    token = c.post("/api/pair/claim", json={"code": code}).json()["token"]
    phone = {"authorization": f"Bearer {token}"}
    c.post("/api/snippets", json={"text": "soft piano"}, headers=as_("ann"))
    c.post("/api/make", json={"idea": "from the phone"}, headers=phone)
    assert [s["text"] for s in c.get("/api/prompts", headers=phone).json()["snippets"]] == ["soft piano"]
    assert [p["idea"] for p in recent(c, as_("ann"))] == ["from the phone"]


def test_a_phone_paired_before_accounts_still_works_on_its_own(lib):
    with sqlite3.connect(lib / "solo.db") as db:
        db.executescript(auth.DEVICES_SCHEMA)
        db.execute("INSERT INTO devices (id, name, token_hash, created) VALUES ('old', 'Pixel', ?, 0)", (auth._hash("tok"),))
    who = auth.identify(lib=lib, authorization="Bearer tok", access_token="", password="", access=ByName())
    assert who.account == "device:old"
