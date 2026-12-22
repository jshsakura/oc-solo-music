"""공유 링크: 로그인 없이 그 한 곡만 들리고, 끄면 바로 닫힙니다."""

import pytest

from app import tags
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
