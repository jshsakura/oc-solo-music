"""긴 스타일 설명에서 장르, 빠르기, 조를 뽑고, 밖으로 내보내는 파일을 음반처럼 꾸밉니다.

보관함의 원본 태그는 그대로 둡니다. 다른 재생기는 장르 칸에 짧은 이름을 기대하므로 받는 사본에만 정리해 적습니다."""

from __future__ import annotations

import re
import shutil
from pathlib import Path

from mutagen import File, MutagenError
from mutagen.id3 import ID3, TBPM, TCON, TKEY, TPE2
from mutagen.mp4 import MP4

from . import tags

_GENRES = """Synthwave|Vaporwave|City Pop|Synth Pop|Dream Pop|Indie Pop|Electropop|K-Pop|J-Pop|Art Pop|Folk Pop|Bedroom Pop
|Hyperpop|Pop Rock|Pop|Post-Rock|Punk Rock|Pop Punk|Hard Rock|Soft Rock|Indie Rock|Folk Rock|Psychedelic Rock|Progressive Rock
|Alternative Rock|Rock|Shoegaze|Grunge|Heavy Metal|Metalcore|Metal|Punk|Lo-fi Hip Hop|Hip Hop|Boom Bap|Trap|Drill|Rap|Lo-fi
|Neo Soul|Contemporary R&B|R&B|Soul|Funk|Disco|Nu Disco|Gospel|Blues|Bossa Nova|Smooth Jazz|Jazz Fusion|Swing|Jazz|Deep House
|Tropical House|Future Bass|Drum and Bass|Dubstep|House|Techno|Trance|EDM|Electronica|Electronic|Ambient|Downtempo|Trip Hop
|Chillwave|Chillout|Chiptune|New Age|Orchestral|Cinematic|Classical|Neoclassical|Soundtrack|Acoustic|Folk|Country|Reggaeton
|Reggae|Ska|Latin|Afrobeat|Ballad|Lullaby|Trot|Enka|Celtic|World""".replace("\n", "").split("|")
_SPELLED = {re.sub(r"[^a-z&]", "", g.lower()): g for g in _GENRES}
# 긴 이름부터 맞춰 "Indie Pop" 이 "Pop" 으로 잘리지 않게 합니다. 붙임표와 띄어쓰기는 가리지 않습니다.
_FIND = re.compile(r"(?<![a-z&])(" + "|".join(
    re.escape(g.lower()).replace(r"\ ", r"[\s-]?").replace(r"\-", r"[\s-]?")
    for g in sorted(_GENRES, key=len, reverse=True)) + r")(?![a-z&])")
_BPM = re.compile(r"\b(\d{2,3})\s*bpm\b", re.I)
_KEY = re.compile(r"\b((?-i:[A-G]))\s?([#♯b♭]|-?(?:sharp|flat))?\s?(major|minor|maj|min)\b", re.I)


def genres(text: str, most: int = 4) -> list[str]:
    """글에 나온 차례대로 장르 이름을 돌려줍니다."""
    found = dict.fromkeys(_SPELLED[re.sub(r"[^a-z&]", "", m[1])] for m in _FIND.finditer(text.lower()))
    names = list(found)
    # "Indie Pop" 이 있으면 따로 나온 "Pop" 은 같은 말입니다.
    return [n for n in names if not any(n != o and o.endswith(" " + n) for o in names)][:most]


def bpm(info: dict[str, str]) -> int:
    said = tags.number(info.get(tags.BPM)) or tags.number((_BPM.search(info.get(tags.GENRE, "")) or [0, ""])[1])
    return round(said) if 30 <= said <= 300 else 0


def key(info: dict[str, str]) -> str:
    """조를 "B♭ minor" 꼴로 돌려줍니다. 모르면 빈 글입니다."""
    m = _KEY.search(info.get(tags.KEY, "")) or _KEY.search(info.get(tags.GENRE, ""))
    if not m:
        return ""
    bend = (m[2] or "").lower()
    sign = "♯" if bend in ("#", "♯") or bend.endswith("sharp") else "♭" if bend else ""
    return f"{m[1].upper()}{sign} {'minor' if m[3].lower().startswith('min') else 'major'}"


def sound(path: Path) -> dict:
    """파일의 형식과 음질입니다."""
    try:
        stream = File(path).info
    except (MutagenError, OSError, AttributeError):
        return {}
    return {"format": "AAC" if path.suffix.lower() == ".m4a" else "MP3", "bitrate": round((stream.bitrate or 0) / 1000),
            "sample_rate": stream.sample_rate or 0, "size": path.stat().st_size}


def dress(path: Path, copy: Path, cover: Path) -> None:
    """곡을 copy 로 옮기고 음반처럼 태그를 채웁니다. 곡마다 표지가 달라서 앨범이 없으면 곡 이름을 앨범으로 씁니다."""
    shutil.copyfile(path, copy)
    info = tags.read(path)
    title, artist = info.get(tags.TITLE) or path.stem, info.get(tags.ARTIST, "")
    try:
        tags.write(copy, {tags.TITLE: title, tags.ALBUM: info.get(tags.ALBUM) or title},
                   cover.read_bytes() if cover.exists() else None)
        short = " / ".join(genres(info.get(tags.GENRE, ""), 2))
        _finish(copy, artist, short, bpm(info), key(info))
    except (MutagenError, OSError, ValueError):
        shutil.copyfile(path, copy)  # 태그를 못 쓰는 파일은 원본 그대로 줍니다


def _finish(copy: Path, artist: str, genre: str, tempo: int, scale: str) -> None:
    if copy.suffix.lower() == ".m4a":
        audio = MP4(copy)
        audio.tags.update({k: v for k, v in {
            "aART": [artist], "\xa9gen": [genre], "tmpo": [tempo]}.items() if v[0]})
        audio.save()
        return
    id3 = ID3(copy)
    if artist:
        id3.setall("TPE2", [TPE2(encoding=3, text=artist)])
    if genre:
        id3.setall("TCON", [TCON(encoding=3, text=genre)])
    if tempo:
        id3.setall("TBPM", [TBPM(encoding=3, text=str(tempo))])
    if scale:
        note = scale.split()[0].replace("♯", "#").replace("♭", "b")
        id3.setall("TKEY", [TKEY(encoding=3, text=note + ("m" if scale.endswith("minor") else ""))])
    id3.save(copy, v2_version=3)
