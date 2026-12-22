"""판을 손으로 돌릴 때 쓰는 소리 재료입니다. 곡을 짧은 PCM 조각으로 내주고, 전체 파형의 높이를 잽니다.

재생기는 손의 빠르기대로 조각을 앞이나 뒤로 읽어 스크래치와 역재생 소리를 냅니다."""

from __future__ import annotations

import array
import subprocess
import sys
from functools import lru_cache
from pathlib import Path

RATE = 22_050         # 조각의 표본 수(초당). 16비트 모노입니다
CHUNK_SECS = 10
PEAKS_PER_SEC = 20
_PEAK_RATE = 8_000
_TIMEOUT = 60


def _decode(path: Path, *seek: str, rate: int) -> bytes:
    """ffmpeg 가 읽지 못한 파일이면 빈 바이트입니다."""
    done = subprocess.run(
        ["ffmpeg", "-nostdin", "-v", "error", *seek, "-i", str(path), "-vn", "-ac", "1", "-ar", str(rate),
         "-f", "s16le", "-"], capture_output=True, timeout=_TIMEOUT, check=False)
    return done.stdout if done.returncode == 0 else b""


def pcm(path: Path, chunk: int) -> bytes:
    """chunk 번째 10초입니다. 곡이 끝난 뒤의 조각은 비어 있습니다."""
    return _decode(path, "-ss", str(chunk * CHUNK_SECS), "-t", str(CHUNK_SECS), rate=RATE)


def peaks(path: Path) -> bytes:
    """1초를 20칸으로 나눠 칸마다 가장 큰 소리를 0~255 로 적습니다. 가장 큰 칸이 255 입니다."""
    return _peaks(path, path.stat().st_mtime_ns)


@lru_cache(maxsize=128)
def _peaks(path: Path, _changed: int) -> bytes:
    samples = array.array("h", _decode(path, rate=_PEAK_RATE))
    if sys.byteorder == "big":
        samples.byteswap()
    step = _PEAK_RATE // PEAKS_PER_SEC
    heights = [max(max(part), -min(part)) for part in (samples[i:i + step] for i in range(0, len(samples), step))]
    top = max(heights, default=0) or 1
    return bytes(h * 255 // top for h in heights)
