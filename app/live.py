"""만들어지고 있는 곡을 끝나기 전에 들려줍니다.

ACE 가 소리를 앞에서부터 조각으로 내놓으면 그대로 mp3 파일 하나에 이어 붙이고, 듣는 쪽에는
파일이 자라는 대로 흘려보냅니다. ACE 는 재생보다 빨리 만들므로 첫 조각 뒤로는 끊기지 않습니다."""

from __future__ import annotations

import os
import subprocess
import time
from collections.abc import Callable, Iterator
from pathlib import Path

SAMPLE_RATE = 48000
CHUNK = 64 * 1024
WAIT_SECONDS = 0.4
# 형식을 이미 아는데도 ffmpeg 는 살펴보느라 처음 5초쯤을 모아 둡니다. 살펴보지 않게 해야 첫 조각이 바로 나옵니다.
EAGER = ("-probesize", "32", "-analyzeduration", "0")


class LiveMp3:
    """앞에서부터 들어오는 PCM(스테레오 f32)을 자라는 mp3 로 씁니다. 새로 만들면 앞서 쓰던 파일은 버립니다."""

    def __init__(self, path: Path) -> None:
        path.unlink(missing_ok=True)  # 듣고 있던 사람은 지운 파일을 끝까지 읽고 멈춥니다
        path.touch()
        self.path = path
        self.samples = 0
        self._ffmpeg = subprocess.Popen(
            ["ffmpeg", "-nostdin", "-v", "error", "-y", *EAGER, "-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", "2", "-i", "pipe:0",
             "-codec:a", "libmp3lame", "-b:a", "192k", "-write_xing", "0", "-id3v2_version", "0",
             "-flush_packets", "1", "-f", "mp3", str(path)],
            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def feed(self, pcm: bytes, end: int) -> None:
        self._ffmpeg.stdin.write(pcm)
        self._ffmpeg.stdin.flush()
        self.samples = end

    def close(self) -> None:
        try:
            self._ffmpeg.stdin.close()
            self._ffmpeg.wait(timeout=20)
        except (OSError, subprocess.TimeoutExpired):
            self._ffmpeg.kill()
            self._ffmpeg.wait()


def _inode(path: Path) -> int | None:
    try:
        return path.stat().st_ino
    except FileNotFoundError:
        return None


def follow(path: Path, growing: Callable[[], bool], sleep: Callable[[float], None] = time.sleep) -> Iterator[bytes]:
    """파일을 처음부터 읽고, 아직 자라는 중이면 더 쓰일 때까지 기다렸다가 이어 읽습니다."""
    with path.open("rb") as audio:
        mine = os.fstat(audio.fileno()).st_ino
        while True:
            more = growing() and _inode(path) == mine  # 읽기 전에 봐야 마지막 조각을 놓치지 않습니다
            if data := audio.read(CHUNK):
                yield data
            elif not more:
                return
            else:
                sleep(WAIT_SECONDS)
