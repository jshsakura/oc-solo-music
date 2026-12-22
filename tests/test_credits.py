"""받는 파일과 곡 정보가 음반처럼 채워집니다."""

import shutil
import subprocess

import pytest
from mutagen.id3 import ID3

from app import credits, tags
from tests.conftest import make_client

STYLE = "A shimmering 104 BPM track in B flat minor with Japanese City-Pop roots, funk bass and a hint of indie pop"


def test_short_names_are_found_in_a_long_style():
    assert credits.genres(STYLE) == ["City Pop", "Funk", "Indie Pop"]
    assert credits.genres("lofi hip-hop, popular, housewarming") == ["Lo-fi Hip Hop"]
    assert credits.genres("warm and slow") == []


def test_tempo_and_key_come_from_the_tags_first_and_the_style_second():
    assert credits.bpm({tags.GENRE: STYLE}) == 104 and credits.key({tags.GENRE: STYLE}) == "B♭ minor"
    made = {tags.GENRE: STYLE, tags.BPM: "82", tags.KEY: "F♯ major"}
    assert credits.bpm(made) == 82 and credits.key(made) == "F♯ major"
    assert credits.bpm({tags.BPM: "0"}) == 0 and credits.key({tags.GENRE: "a minor change"}) == ""


@pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="ffmpeg 가 없습니다")
def test_a_download_is_tagged_like_a_release_and_the_library_file_is_left_alone(lib, monkeypatch, tmp_path):
    song = lib / "tone.mp3"
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "lavfi", "-i", "sine=duration=2", str(song)], check=True)
    tags.write(song, {tags.TITLE: "Night Drive", tags.ARTIST: "Solo", tags.GENRE: STYLE})
    (lib / "tone.jpg").write_bytes(b"\xff\xd8cover")
    with make_client(lib, monkeypatch) as c:
        c.get("/api/tracks")
        before = song.read_bytes()
        got = c.get("/api/download/tone")
        info = c.get("/api/info/tone").json()
    out = tmp_path / "out.mp3"
    out.write_bytes(got.content)
    id3 = ID3(out)

    assert {k: str(id3[k]) for k in ("TIT2", "TPE1", "TPE2", "TALB", "TCON", "TBPM", "TKEY")} == {
        "TIT2": "Night Drive", "TPE1": "Solo", "TPE2": "Solo", "TALB": "Night Drive", "TCON": "City Pop / Funk",
        "TBPM": "104", "TKEY": "Bbm"}
    assert id3.getall("APIC")[0].data == b"\xff\xd8cover"
    assert tags.read(out)[tags.GENRE] == STYLE, "다시 올리면 스타일 전체가 돌아옵니다"
    assert song.read_bytes() == before
    assert info["genres"][0] == "City Pop" and info["key"] == "B♭ minor"
    assert info["format"] == "MP3" and info["bitrate"] > 0 and info["size"] == len(before)
