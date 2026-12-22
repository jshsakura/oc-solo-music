"""곡 만들기의 테마입니다. 테마마다 어떤 곡인지(brief)와, 곡마다 다르게 고를 거리(axes)를 둡니다.

같은 테마로 여러 곡을 만들면 곡마다 빠르기, 이끄는 악기, 분위기, 짜임을 다르게 골라 GLM 에 넘깁니다.
그래서 한 테마의 곡들이 서로 비슷하게 나오지 않습니다. 테마를 더하려면 THEMES 에 한 줄을 넣습니다.
"""

from __future__ import annotations

import random
from dataclasses import dataclass, field

# 테마가 따로 정하지 않으면 쓰는 고를 거리입니다.
TEMPOS = ("slow, around 70 BPM", "relaxed, around 88 BPM", "steady, around 104 BPM",
          "driving, around 124 BPM", "fast, around 140 BPM")


@dataclass(frozen=True)
class Theme:
    id: str
    names: dict[str, str]
    brief: str
    instrumental: bool = False
    duration: float | None = None
    axes: dict[str, tuple[str, ...]] = field(default_factory=dict)

    def name(self, language: str) -> str:
        return self.names.get(language) or self.names["en"]


GAME_LOOP = ("Game background music: it must loop cleanly, so start and end on the same energy "
             "with no fade-in or fade-out, keep a steady groove, and leave room for sound effects.")

THEMES: tuple[Theme, ...] = (
    Theme("game-field", {"ko": "게임 필드", "en": "Game field", "ja": "ゲームフィールド"},
          f"{GAME_LOOP} Exploring an open world: curious, hopeful, a sense of distance and discovery.",
          instrumental=True, duration=90,
          axes={"tempo": ("relaxed, around 92 BPM", "walking pace, around 104 BPM", "brisk, around 118 BPM"),
                "lead": ("pizzicato strings and flute", "8-bit chiptune square leads", "acoustic guitar and ocarina",
                         "warm synth pads and marimba", "small orchestra with french horn"),
                "mood": ("sunny meadow", "misty forest", "seaside breeze", "snowy mountain path", "desert at dusk")}),
    Theme("game-battle", {"ko": "게임 전투", "en": "Game battle", "ja": "ゲームバトル"},
          f"{GAME_LOOP} A fight: urgent, rhythmic, tense but fun to play over.",
          instrumental=True, duration=90,
          axes={"tempo": ("fast, around 150 BPM", "driving, around 136 BPM", "frantic, around 170 BPM"),
                "lead": ("distorted electric guitar riffs", "chiptune arpeggios and noise drums",
                         "taiko drums and shamisen", "orchestral strings ostinato and brass hits",
                         "aggressive synthwave bass"),
                "mood": ("heroic", "desperate", "playful scramble", "dark and menacing")}),
    Theme("game-town", {"ko": "게임 마을", "en": "Game town", "ja": "ゲームの町"},
          f"{GAME_LOOP} A safe village or shop: cozy, warm, gently bouncy.",
          instrumental=True, duration=90,
          axes={"tempo": ("relaxed, around 90 BPM", "gentle swing, around 100 BPM"),
                "lead": ("accordion and glockenspiel", "harp and recorder", "ukulele and whistling",
                         "music box and soft piano", "bossa nova nylon guitar"),
                "mood": ("morning market", "evening tavern", "festival day", "rainy afternoon indoors")}),
    Theme("game-boss", {"ko": "게임 보스", "en": "Game boss", "ja": "ゲームボス"},
          f"{GAME_LOOP} The final enemy: huge, dramatic, relentless.",
          instrumental=True, duration=120,
          axes={"tempo": ("heavy, around 120 BPM", "fast, around 160 BPM"),
                "lead": ("choir and pipe organ", "full orchestra with timpani", "industrial synths and metal guitar",
                         "epic hybrid trailer percussion"),
                "mood": ("ominous", "tragic", "triumphant last stand")}),
    Theme("cafe", {"ko": "카페", "en": "Cafe", "ja": "カフェ"},
          "Background music for a small cafe: warm, unobtrusive, pleasant to talk over.",
          axes={"lead": ("nylon guitar bossa nova", "jazz piano trio with brushed drums", "acoustic guitar and soft vocal",
                         "vibraphone and upright bass", "lo-fi electric piano"),
                "mood": ("sunday morning", "rainy window seat", "late-night quiet", "spring afternoon")}),
    Theme("focus", {"ko": "집중", "en": "Focus", "ja": "集中"},
          "Music to study or work to: steady, calm, no surprises, nothing that pulls attention.",
          instrumental=True,
          axes={"tempo": ("slow, around 72 BPM", "relaxed, around 84 BPM"),
                "lead": ("lo-fi hip hop with dusty drums and Rhodes", "minimal piano", "ambient synth pads and soft pulses",
                         "gentle acoustic guitar loop", "chill electronic with muted plucks")}),
    Theme("sleep", {"ko": "잠잘 때", "en": "Sleep", "ja": "おやすみ"},
          "Music to fall asleep to: very soft, slow, warm, almost still, no drums.",
          instrumental=True,
          axes={"tempo": ("very slow, around 56 BPM", "slow, around 64 BPM"),
                "lead": ("felt piano", "warm string pads", "music box and soft harp", "ambient drones with distant bells")}),
    Theme("cat", {"ko": "고양이", "en": "Cats", "ja": "ねこ"},
          "A song about cats: playful, cute, curious, with the light steps and naps of a cat.",
          axes={"lead": ("ukulele and pizzicato", "bouncy synth pop", "jazzy walking bass and piano",
                         "acoustic folk with handclaps", "city pop with slap bass"),
                "mood": ("sneaky mischief", "sunbeam nap", "zoomies at midnight", "waiting by the door")}),
    Theme("rainy", {"ko": "비 오는 날", "en": "Rainy day", "ja": "雨の日"},
          "A rainy day: wistful, intimate, soft light through a wet window.",
          axes={"lead": ("piano ballad", "acoustic guitar and cello", "lo-fi R&B", "jazz ballad with muted trumpet")}),
    Theme("drive", {"ko": "드라이브", "en": "Drive", "ja": "ドライブ"},
          "Driving with the windows down: open road, forward motion, freedom.",
          axes={"tempo": ("cruising, around 108 BPM", "driving, around 122 BPM"),
                "lead": ("synthwave with gated drums", "indie rock guitars", "funky disco bass and strings",
                         "city pop with bright brass"),
                "mood": ("coastal highway at sunset", "neon city at night", "early morning empty road")}),
    Theme("party", {"ko": "파티", "en": "Party", "ja": "パーティー"},
          "A party: high energy, danceable, a big catchy hook.",
          axes={"tempo": ("dance, around 124 BPM", "fast, around 128 BPM", "bouncy, around 110 BPM"),
                "lead": ("house piano and four-on-the-floor", "K-pop dance pop", "funk with horn section",
                         "electro pop with big synths")}),
    Theme("ballad", {"ko": "발라드", "en": "Ballad", "ja": "バラード"},
          "An emotional ballad that builds to a big final chorus.",
          axes={"lead": ("piano and strings", "acoustic guitar", "full band with soaring strings"),
                "mood": ("longing", "gratitude", "parting", "first love")}),
    Theme("citypop", {"ko": "시티팝", "en": "City pop", "ja": "シティポップ"},
          "1980s city pop: glossy, groovy, nostalgic night-city romance.",
          axes={"tempo": ("relaxed groove, around 100 BPM", "upbeat, around 116 BPM"),
                "lead": ("slap bass and electric piano", "bright brass section and clean guitar cutting",
                         "lush synth pads and saxophone"),
                "mood": ("summer night drive", "rooftop bar", "rain on neon streets")}),
)

BY_ID = {theme.id: theme for theme in THEMES}


def variations(theme: Theme, count: int, rng: random.Random | None = None) -> list[dict[str, str]]:
    """곡마다 고를 거리를 하나씩 고릅니다. 가능한 조합 안에서는 겹치지 않게 고릅니다."""
    rng = rng or random.Random()
    axes = {"tempo": TEMPOS, **theme.axes}
    names = list(axes)
    picked: list[dict[str, str]] = []
    seen: set[tuple[str, ...]] = set()
    for _ in range(count):
        for _attempt in range(50):
            combo = tuple(rng.choice(axes[name]) for name in names)
            if combo not in seen:
                break
        seen.add(combo)
        picked.append(dict(zip(names, combo)))
    return picked


def brief_text(theme: Theme, variation: dict[str, str], index: int, total: int) -> str:
    """GLM 에 넘길 테마 설명입니다. 여러 곡 중 하나라면 다른 곡과 확실히 다르게 써 달라고 덧붙입니다."""
    lines = [f"Theme: {theme.names['en']}. {theme.brief}",
             "For this song use: " + "; ".join(f"{key} {value}" for key, value in variation.items()) + "."]
    if total > 1:
        lines.append(f"This is song {index + 1} of {total} in the same theme; give it its own title, hook and "
                     "character so it clearly differs from the others.")
    return "\n".join(lines)
