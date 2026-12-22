"""로그인 없이 한 곡만 들을 수 있는 공유 링크입니다.

링크의 열쇠는 추측할 수 없는 무작위 글자이고 곡 하나에만 통합니다. 곡마다 링크는 하나이며 기한이 있습니다.
공유를 끄거나 기한이 지나면 지워져서, 다시 켜도 옛 링크는 살아나지 않습니다."""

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
    created  REAL NOT NULL,
    expires  REAL NOT NULL
)
"""

DAY = 86400
DAYS = (1, 7, 30)  # 고를 수 있는 기한입니다
DEFAULT_DAYS = 7

PAGE = Path(__file__).with_name("share_page.html")

WORDS = {
    "ko": {"PLAY": "재생", "PAUSE": "멈춤", "SEEK": "재생 위치", "FAILED": "곡을 재생하지 못했습니다. 공유가 끝났을 수 있습니다"},
    "en": {"PLAY": "Play", "PAUSE": "Pause", "SEEK": "Position", "FAILED": "Couldn't play the song. The link may have been turned off"},
    "ja": {"PLAY": "再生", "PAUSE": "一時停止", "SEEK": "再生位置", "FAILED": "再生できませんでした。共有が終了した可能性があります"},
}

CLOSED = {
    "ko": ("이 링크로는 들을 수 없습니다", "공유 기한이 지났거나 공유가 끝났습니다"),
    "en": ("This link isn't available", "It has expired or sharing was turned off"),
    "ja": ("このリンクでは聴けません", "期限が切れたか、共有が終了しました"),
}


def _db(lib: Path) -> closing[sqlite3.Connection]:
    db = sqlite3.connect(lib / "solo.db", timeout=10, isolation_level=None)
    db.executescript(SCHEMA)
    if "expires" not in {r[1] for r in db.execute("PRAGMA table_info(shares)")}:
        # 기한이 없던 때 만든 링크에는 만든 날부터가 아니라 지금부터 기본 기한을 줍니다.
        db.execute(f"ALTER TABLE shares ADD COLUMN expires REAL NOT NULL DEFAULT {time.time() + DEFAULT_DAYS * DAY}")
    db.execute("DELETE FROM shares WHERE expires <= ?", (time.time(),))
    return closing(db)


def share(lib: Path, track_id: str, days: int | None = None) -> tuple[str, float]:
    """링크의 열쇠와 닫히는 시각을 줍니다. 이미 공유한 곡이면 쓰던 링크 그대로이고, days 를 줄 때만 기한을 지금부터 다시 셉니다."""
    now = time.time()
    with _db(lib) as db:
        db.execute("INSERT OR IGNORE INTO shares (track_id, token, created, expires) VALUES (?, ?, ?, ?)",
                   (track_id, secrets.token_urlsafe(16), now, now + (days or DEFAULT_DAYS) * DAY))
        if days:
            db.execute("UPDATE shares SET expires=? WHERE track_id=?", (now + days * DAY, track_id))
        return tuple(db.execute("SELECT token, expires FROM shares WHERE track_id=?", (track_id,)).fetchone())


def current(lib: Path) -> dict[str, tuple[str, float]]:
    """지금 열려 있는 링크를 {곡 id: (열쇠, 닫히는 시각)} 로 줍니다. 먼저 닫히는 것이 앞에 옵니다."""
    with _db(lib) as db:
        return {r[0]: (r[1], r[2]) for r in db.execute("SELECT track_id, token, expires FROM shares ORDER BY expires")}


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


def render_closed(lang: str) -> str:
    """닫힌 링크를 연 사람에게 보여 주는 화면입니다. 있던 링크인지 없던 링크인지는 알리지 않습니다."""
    title, note = CLOSED.get(lang, CLOSED["en"])
    return ('<!doctype html><html lang="' + lang + '"><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1"><meta name="theme-color" content="#131316">'
            f"<title>{title}</title><style>body{{margin:0;min-height:100dvh;display:grid;place-content:center;gap:8px;padding:24px;"
            "text-align:center;background:#131316;color:#F6F4EF;font:16px/1.5 system-ui,sans-serif}h1{font-size:22px;margin:0}"
            f"p{{margin:0;color:#A9A7A1}}</style><h1>{title}</h1><p>{note}</p></html>")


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
