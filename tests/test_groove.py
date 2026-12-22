"""판을 손으로 돌릴 때 쓰는 파형과 소리 조각입니다."""

import array
import shutil
import subprocess

import pytest

from app import groove
from tests.conftest import make_client

pytestmark = pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="ffmpeg 가 없습니다")


@pytest.fixture
def c(lib, monkeypatch):
    # 앞 6초는 조용하고 뒤 6초는 큰 소리입니다.
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=300:duration=12",
                    "-af", "volume='if(lt(t,6),0.05,1)':eval=frame", str(lib / "tone.mp3")], check=True)
    with make_client(lib, monkeypatch) as client:
        yield client


def test_peaks_follow_the_loudness_of_the_song(c):
    peaks = c.get("/api/peaks/tone").content
    assert abs(len(peaks) - 12 * groove.PEAKS_PER_SEC) <= 3
    assert max(peaks) == 255
    assert max(peaks[20:100]) < 40 < min(peaks[140:220])


def test_the_chunks_are_the_song_cut_into_ten_seconds(c):
    first, second = c.get("/api/pcm/tone/0"), c.get("/api/pcm/tone/1")
    assert len(first.content) == groove.RATE * groove.CHUNK_SECS * 2
    assert 1.9 < len(second.content) / 2 / groove.RATE < 2.2
    assert "max-age" in first.headers["cache-control"]
    loud = array.array("h", first.content[-4000:])
    assert max(loud) > 1000


def test_past_the_end_and_unknown_songs_are_not_found(c):
    for path in ("/api/pcm/tone/9", "/api/pcm/tone/-1", "/api/pcm/none/0", "/api/peaks/none"):
        assert c.get(path).status_code == 404
