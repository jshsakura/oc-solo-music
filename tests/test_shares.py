"""공유 링크: 로그인 없이 그 한 곡만 들리고, 끄면 바로 닫힙니다."""

import sqlite3
import time

import pytest

from app import shares, tags
from tests.conftest import add_song, make_client
from tests.test_auth import basic


@pytest.fixture
def c(lib, monkeypatch):
    add_song(lib, "one")
    add_song(lib, "two")
    with make_client(lib, monkeypatch, password="pw") as client:
        yield client


def share(c, track="one"):
    url = c.post(f"/api/share/{track}", headers=basic("pw")).json()["url"]
    return "/s/" + url.rsplit("/", 1)[1]


def test_a_shared_song_plays_without_a_login_and_nothing_else_opens(c):
    link = share(c)

    assert c.get(link).status_code == 200
    part = c.get(f"{link}/audio", headers={"range": "bytes=0-1"})
    assert part.status_code == 206 and len(part.content) == 2
    for path in ("/api/tracks", "/api/audio/one", "/api/audio/two", "/", f"{link}/../../api/tracks"):
        assert c.get(path).status_code == 401
    assert c.post("/api/share/two").status_code == 401
    assert c.delete("/api/share/one").status_code == 401


def test_stopping_closes_the_link_and_sharing_again_makes_a_new_one(c):
    link = share(c)
    assert share(c) == link
    assert [t["id"] for t in c.get("/api/tracks", headers=basic("pw")).json() if t["shared"]] == ["one"]

    c.delete("/api/share/one", headers=basic("pw"))
    assert c.get(link).status_code == 404 and c.get(f"{link}/audio").status_code == 404
    assert share(c) != link and c.get(link).status_code == 404


def test_a_song_taken_off_the_list_stops_playing_from_its_link(c):
    link = share(c)
    c.delete("/api/tracks/one", headers=basic("pw"))
    assert c.get(link).status_code == 404 and c.get(f"{link}/audio").status_code == 404


def test_made_up_links_and_unknown_songs_are_404(c):
    for path in ("/s/nope", "/s/nope/audio", "/s/nope/cover", "/s/one/audio"):
        assert c.get(path).status_code == 404
    assert c.post("/api/share/nope", headers=basic("pw")).status_code == 404


def test_a_title_cannot_put_markup_or_placeholders_into_the_page(c, monkeypatch):
    link = share(c)
    monkeypatch.setattr(tags, "read", lambda _: {tags.TITLE: "<script>x</script> __ARTIST__", tags.ARTIST: "A\"B"})
    page = c.get(link)
    assert "<script>x" not in page.text and "&lt;script&gt;x&lt;/script&gt; __ARTIST__" in page.text
    assert "A&quot;B" in page.text
    assert "default-src 'none'" in page.headers["content-security-policy"]
    assert "noindex" in page.headers["x-robots-tag"]


def test_erasing_a_song_ends_its_link(c):
    link = share(c)
    assert c.delete("/api/tracks/one/file").status_code == 401
    assert c.get(link).status_code == 200
    assert c.delete("/api/tracks/one/file", headers=basic("pw")).status_code == 200
    assert c.get(link).status_code == 404


def post(c, query=""):
    return c.post(f"/api/share/one{query}", headers=basic("pw"))


def days_left(c, query=""):
    return round((post(c, query).json()["expires"] - time.time()) / shares.DAY, 2)


def test_a_link_lasts_a_week_unless_another_length_is_picked(c):
    link = share(c)
    assert days_left(c) == 7
    assert days_left(c, "?days=30") == 30
    assert days_left(c) == 30, "opening the panel again must not move the deadline"
    assert days_left(c, "?days=1") == 1
    assert share(c) == link
    assert post(c, "?days=3650").status_code == 422


def test_an_expired_link_closes_and_never_comes_back(c, monkeypatch):
    link = share(c)
    real = time.time
    monkeypatch.setattr(shares.time, "time", lambda: real() + 8 * shares.DAY)
    page = c.get(link)
    assert page.status_code == 404 and page.headers["content-type"].startswith("text/html")
    assert c.get(f"{link}/audio").status_code == 404
    assert not any(t["shared"] for t in c.get("/api/tracks", headers=basic("pw")).json())
    assert share(c) != link and c.get(link).status_code == 404


def test_open_links_are_listed_soonest_first_for_the_owner_only(c):
    share(c, "one")
    c.post("/api/share/two?days=1", headers=basic("pw"))
    assert c.get("/api/shares").status_code == 401
    listed = c.get("/api/shares", headers=basic("pw")).json()
    assert [s["id"] for s in listed] == ["two", "one"]
    assert c.get("/s/" + listed[0]["url"].rsplit("/", 1)[1]).status_code == 200
    c.delete("/api/share/two", headers=basic("pw"))
    c.delete("/api/tracks/one", headers=basic("pw"))
    assert c.get("/api/shares", headers=basic("pw")).json() == []


def test_a_link_made_before_deadlines_gets_a_week_from_now(lib):
    db = sqlite3.connect(lib / "solo.db")
    db.execute("CREATE TABLE shares (track_id TEXT PRIMARY KEY, token TEXT NOT NULL UNIQUE, created REAL NOT NULL)")
    db.execute("INSERT INTO shares VALUES ('one', 'old', 1)")
    db.commit()
    db.close()
    token, expires = shares.current(lib)["one"]
    assert token == "old" and round((expires - time.time()) / shares.DAY, 2) == 7
