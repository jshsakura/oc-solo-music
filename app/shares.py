"""로그인 없이 한 곡만 들을 수 있는 공유 링크입니다.

링크의 열쇠는 추측할 수 없는 무작위 글자이고 곡 하나에만 통합니다. 곡마다 링크는 하나이며,
공유를 끄면 지워져서 다시 켜도 옛 링크는 살아나지 않습니다."""

from __future__ import annotations

import html
import json
import re
import secrets
import sqlite3
import time
from contextlib import closing
from collections.abc import Sequence
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS shares (
    track_id TEXT PRIMARY KEY,
    token    TEXT NOT NULL UNIQUE,
    created  REAL NOT NULL
)
"""

PAGE = Path(__file__).with_name("share_page.html")

WORDS = {
    "ko": {"PLAY": "재생", "PAUSE": "멈춤", "SEEK": "재생 위치", "FAILED": "곡을 재생하지 못했습니다. 공유가 끝났을 수 있습니다"},
    "en": {"PLAY": "Play", "PAUSE": "Pause", "SEEK": "Position", "FAILED": "Couldn't play the song. The link may have been turned off"},
    "ja": {"PLAY": "再生", "PAUSE": "一時停止", "SEEK": "再生位置", "FAILED": "再生できませんでした。共有が終了した可能性があります"},
}


def _db(lib: Path) -> closing[sqlite3.Connection]:
    db = sqlite3.connect(lib / "solo.db", timeout=10, isolation_level=None)
    db.executescript(SCHEMA)
    return closing(db)


def share(lib: Path, track_id: str) -> str:
    """이미 공유한 곡이면 쓰던 링크를 그대로 줍니다."""
    with _db(lib) as db:
        db.execute("INSERT OR IGNORE INTO shares (track_id, token, created) VALUES (?, ?, ?)",
                   (track_id, secrets.token_urlsafe(16), time.time()))
        return db.execute("SELECT token FROM shares WHERE track_id=?", (track_id,)).fetchone()[0]


def stop(lib: Path, track_id: str) -> None:
    with _db(lib) as db:
        db.execute("DELETE FROM shares WHERE track_id=?", (track_id,))


def track_of(lib: Path, token: str) -> str | None:
    with _db(lib) as db:
        row = db.execute("SELECT track_id FROM shares WHERE token=?", (token,)).fetchone()
    return row[0] if row else None


def shared_ids(lib: Path) -> set[str]:
    with _db(lib) as db:
        return {r[0] for r in db.execute("SELECT track_id FROM shares")}


def render(*, lang: str, title: str, artist: str, seconds: float, base: str, origin: str, cover: bool,
           genres: Sequence[str] = ()) -> str:
    """제목과 아티스트는 올린 파일에서 온 글이라 모두 이스케이프합니다."""
    length = int(seconds or 0)
    values = {
        "LANG": lang, "TITLE": title, "ARTIST": artist or "Solo", "LETTER": (title.strip() or "?")[0].upper(),
        "SECONDS": str(length), "LENGTH": f"{length // 60}:{length % 60:02d}", "AUDIO": f"{base}/audio",
        "URL": f"{origin}{base}", "ABOUT": " · ".join([artist or "Solo", *genres]),
        "IMAGE": f"{origin}{base}/cover" if cover else f"{origin}{base}/preview", **WORDS.get(lang, WORDS["en"]),
    }
    safe = {k: html.escape(v, quote=True) for k, v in values.items()}
    safe["COVER"] = f'<img src="{html.escape(base, quote=True)}/cover" alt="">' if cover else ""
    safe["GENRES"] = "".join(f"<li>{html.escape(g)}</li>" for g in genres)
    page = PAGE.read_text(encoding="utf-8")
    # 스크립트 안의 글자는 HTML 이 아니라 JS 문자열로 넣어야 작은따옴표가 그대로 보입니다.
    for key in ("PLAY", "PAUSE"):
        page = page.replace(f"'__{key}__'", json.dumps(values[key], ensure_ascii=False))
    # 한 번에 바꿔서, 제목에 든 __ARTIST__ 같은 글자가 다시 바뀌지 않게 합니다.
    return re.sub(r"__([A-Z]+)__", lambda m: safe.get(m[1], m[0]), page)
