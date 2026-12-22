"""곡 만들기에서 쓴 프롬프트와 자주 쓰는 문구(스니펫)를 계정별로 기억합니다.

여러 사람이 한 서버를 같이 쓰므로 모든 읽기와 쓰기에 계정이 들어갑니다. 남의 것은 보이지도 지워지지도 않습니다."""

from __future__ import annotations

import json
import secrets
import sqlite3
import time
from contextlib import closing
from pathlib import Path

RECENT_KEPT = 20
SNIPPETS_KEPT = 40
SNIPPET_MAX = 80

SCHEMA = """
CREATE TABLE IF NOT EXISTS prompts (
    id      TEXT PRIMARY KEY,
    account TEXT NOT NULL,
    used    REAL NOT NULL,
    data    TEXT NOT NULL,                -- {"idea", "lyrics", "theme", "instrumental"} JSON. 같은 내용은 한 줄만 둔다
    UNIQUE (account, data)
);
CREATE TABLE IF NOT EXISTS snippets (
    id      TEXT PRIMARY KEY,
    account TEXT NOT NULL,
    added   REAL NOT NULL,
    text    TEXT NOT NULL,
    UNIQUE (account, text)
);
"""


class Full(Exception):
    """스니펫을 더 담을 수 없습니다."""


def _db(lib: Path) -> closing[sqlite3.Connection]:
    db = sqlite3.connect(lib / "solo.db", timeout=10, isolation_level=None)
    db.row_factory = sqlite3.Row
    db.executescript(SCHEMA)
    return closing(db)


def remember(lib: Path, account: str, *, idea: str, lyrics: str, theme: str, instrumental: bool) -> None:
    """방금 쓴 프롬프트를 맨 앞에 둡니다. 전에 쓴 것과 똑같으면 새로 늘리지 않고 앞으로 옮깁니다."""
    data = json.dumps({"idea": idea, "lyrics": lyrics, "theme": theme, "instrumental": instrumental},
                      ensure_ascii=False, sort_keys=True)
    with _db(lib) as db:
        db.execute("INSERT INTO prompts (id, account, used, data) VALUES (?, ?, ?, ?) "
                   "ON CONFLICT(account, data) DO UPDATE SET used=excluded.used",
                   (secrets.token_hex(6), account, time.time(), data))
        db.execute("DELETE FROM prompts WHERE account=? AND id NOT IN "
                   "(SELECT id FROM prompts WHERE account=? ORDER BY used DESC LIMIT ?)",
                   (account, account, RECENT_KEPT))


def recent(lib: Path, account: str) -> list[dict]:
    with _db(lib) as db:
        rows = db.execute("SELECT id, data FROM prompts WHERE account=? ORDER BY used DESC", (account,))
        return [{"id": r["id"], **json.loads(r["data"])} for r in rows]


def forget(lib: Path, account: str, prompt_id: str) -> bool:
    with _db(lib) as db:
        return db.execute("DELETE FROM prompts WHERE account=? AND id=?", (account, prompt_id)).rowcount > 0


def snippets(lib: Path, account: str) -> list[dict]:
    with _db(lib) as db:
        rows = db.execute("SELECT id, text FROM snippets WHERE account=? ORDER BY added, rowid", (account,))
        return [dict(r) for r in rows]


def add_snippet(lib: Path, account: str, text: str) -> dict:
    """이미 있는 문구면 있던 것을 그대로 돌려줍니다."""
    with _db(lib) as db:
        found = db.execute("SELECT id, text FROM snippets WHERE account=? AND text=?", (account, text)).fetchone()
        if found:
            return dict(found)
        if db.execute("SELECT COUNT(*) FROM snippets WHERE account=?", (account,)).fetchone()[0] >= SNIPPETS_KEPT:
            raise Full
        made = {"id": secrets.token_hex(6), "text": text}
        db.execute("INSERT INTO snippets (id, account, added, text) VALUES (?, ?, ?, ?)",
                   (made["id"], account, time.time(), text))
        return made


def remove_snippet(lib: Path, account: str, snippet_id: str) -> bool:
    with _db(lib) as db:
        return db.execute("DELETE FROM snippets WHERE account=? AND id=?", (account, snippet_id)).rowcount > 0
