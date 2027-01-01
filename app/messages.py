"""화면에 나가는 서버 문구입니다. 한국어, 영어, 일본어를 지원하고 나머지 언어는 영어로 답합니다.

문구는 저장할 때 글자로 굳히지 않고 {"code": 키, "args": {...}} 로 남깁니다. 작업 기록처럼
나중에 다른 언어 화면이 읽어도 그 언어로 나가게 하려는 것입니다. 요청마다 [render] 가 글자로 바꿉니다.
"""

from __future__ import annotations

import json

LANGS = ("ko", "en", "ja")
FALLBACK = "en"

CATALOG: dict[str, dict[str, str]] = {
    "track.not_found": {
        "ko": "곡을 찾지 못했습니다",
        "en": "Song not found",
        "ja": "曲が見つかりませんでした",
    },
    "archive.not_found": {
        "ko": "보관한 곡을 찾지 못했습니다",
        "en": "Removed song not found",
        "ja": "外した曲が見つかりませんでした",
    },
    "add.bad_url": {
        "ko": "수노 곡 주소가 아닙니다: {url}",
        "en": "Not a Suno song link: {url}",
        "ja": "Suno の曲のリンクではありません: {url}",
    },
    "upload.bad_type": {
        "ko": "올릴 수 없는 형식입니다: {name}. mp3, m4a, flac, wav, ogg, opus, aac 를 올립니다",
        "en": "Can't upload this type: {name}. Use mp3, m4a, flac, wav, ogg, opus or aac",
        "ja": "この形式はアップロードできません: {name}。mp3、m4a、flac、wav、ogg、opus、aac に対応しています",
    },
    "upload.not_audio": {
        "ko": "소리가 든 파일이 아닙니다",
        "en": "This file has no audio",
        "ja": "音声が入ったファイルではありません",
    },
    "upload.too_big": {
        "ko": "파일이 너무 큽니다. {mb}MB 까지 올립니다",
        "en": "The file is too large. The limit is {mb} MB",
        "ja": "ファイルが大きすぎます。{mb}MB まで対応しています",
    },
    "job.not_found": {
        "ko": "녹음 작업을 찾지 못했습니다",
        "en": "Job not found",
        "ja": "作業が見つかりませんでした",
    },
    "job.already_finished": {
        "ko": "이미 끝난 작업입니다",
        "en": "This job has already finished",
        "ja": "この作業はすでに終わっています",
    },
    "job.not_retryable": {
        "ko": "이미 대기 중이거나 녹음한 곡입니다",
        "en": "This song is already queued or recorded",
        "ja": "この曲はすでに待機中か録音済みです",
    },
    "job.stopped_recording": {
        "ko": "녹음을 멈췄습니다",
        "en": "Recording stopped",
        "ja": "録音を止めました",
    },
    "job.dequeued": {
        "ko": "대기열에서 뺐습니다",
        "en": "Removed from the queue",
        "ja": "キューから外しました",
    },
    "suno.take": {
        "ko": "{actual}초 (원곡 {expected}초), 끊김 {dropouts}, 재생 지연 {stalls}, 잡음 후보 {clicks}",
        "en": "{actual}s (original {expected}s), dropouts {dropouts}, stalls {stalls}, possible clicks {clicks}",
        "ja": "{actual}秒 (原曲 {expected}秒)、途切れ {dropouts}、再生の遅れ {stalls}、ノイズ候補 {clicks}",
    },
    "suno.take_rejected": {
        "ko": "{actual}초 (원곡 {expected}초), 끊김 {dropouts}, 재생 지연 {stalls}, 잡음 후보 {clicks}, 저장하지 않습니다",
        "en": "{actual}s (original {expected}s), dropouts {dropouts}, stalls {stalls}, possible clicks {clicks}; not saved",
        "ja": "{actual}秒 (原曲 {expected}秒)、途切れ {dropouts}、再生の遅れ {stalls}、ノイズ候補 {clicks}。保存しません",
    },
    "suno.exists": {
        "ko": "이미 있습니다. 다시 받으려면 --force 를 씁니다",
        "en": "Already saved. Use --force to record it again",
        "ja": "すでにあります。もう一度録音するには --force を使います",
    },
    "app.no_apk": {
        "ko": "아직 받을 수 있는 안드로이드 앱이 없습니다",
        "en": "No Android app is available yet",
        "ja": "ダウンロードできる Android アプリはまだありません",
    },
    "auth.owner_only": {
        "ko": "관리자만 할 수 있습니다",
        "en": "Only the owner can do this",
        "ja": "管理者だけが操作できます",
    },
    "pair.invalid": {
        "ko": "QR 코드가 맞지 않거나 시간이 지났습니다. 웹에서 새 QR 을 띄워 주세요",
        "en": "This QR code is invalid or expired. Show a new one on the web",
        "ja": "QR コードが正しくないか期限切れです。Web で新しい QR を表示してください",
    },
    "job.stopped_making": {
        "ko": "곡 만들기를 멈췄습니다",
        "en": "Making stopped",
        "ja": "曲づくりを止めました",
    },
    "make.unavailable": {
        "ko": "이 서버에는 곡 만들기가 켜져 있지 않습니다",
        "en": "Making songs isn't set up on this server",
        "ja": "このサーバーでは曲づくりが使えません",
    },
    "make.bad_request": {
        "ko": "어떤 곡을 만들지 {limit}자 안에서 적어 주세요",
        "en": "Describe the song in up to {limit} characters",
        "ja": "どんな曲にするか {limit} 文字以内で書いてください",
    },
    "make.bad_theme": {
        "ko": "없는 테마입니다",
        "en": "There is no such theme",
        "ja": "そのテーマはありません",
    },
    "make.bad_count": {
        "ko": "한 번에 1곡에서 {limit}곡까지 만들 수 있습니다",
        "en": "You can make 1 to {limit} songs at a time",
        "ja": "一度に1曲から{limit}曲まで作れます",
    },
    "make.bad_duration": {
        "ko": "곡 길이는 10초에서 600초 사이로 정합니다",
        "en": "The length must be between 10 and 600 seconds",
        "ja": "曲の長さは 10 秒から 600 秒の間で決めます",
    },
    "prompt.not_found": {
        "ko": "이미 지운 문구입니다",
        "en": "That one is already gone",
        "ja": "すでに削除されています",
    },
    "snippet.bad_text": {
        "ko": "스니펫은 {limit}자 안에서 적어 주세요",
        "en": "Keep a snippet within {limit} characters",
        "ja": "スニペットは {limit} 文字以内で書いてください",
    },
    "snippet.full": {
        "ko": "스니펫은 {limit}개까지 담을 수 있습니다. 안 쓰는 것을 지워 주세요",
        "en": "You can keep {limit} snippets. Remove one you don't use",
        "ja": "スニペットは {limit} 個までです。使わないものを削除してください",
    },
    "make.writing": {
        "ko": "가사와 곡 설명을 쓰는 중입니다",
        "en": "Writing the lyrics and the sound",
        "ja": "歌詞と曲の説明を書いています",
    },
    "make.yielded": {
        "ko": "다른 그래픽 작업에 자리를 비켜 주었습니다. 끝나면 처음부터 다시 만듭니다",
        "en": "Gave the graphics card to another job. The song starts over when it is done",
        "ja": "ほかのグラフィック作業に譲りました。終わったら最初から作り直します",
    },
    "make.waiting_gpu": {
        "ko": "그래픽 카드가 비기를 기다리는 중입니다",
        "en": "Waiting for the graphics card",
        "ja": "グラフィックカードが空くのを待っています",
    },
    "make.loading": {
        "ko": "음악 모델을 올리는 중입니다",
        "en": "Loading the music model",
        "ja": "音楽モデルを読み込んでいます",
    },
    "make.rendering": {
        "ko": "가락과 반주의 악보를 쓰는 중입니다",
        "en": "Writing the melody and the score",
        "ja": "メロディーと伴奏の楽譜を書いています",
    },
    "make.sounding": {
        "ko": "앞부분부터 바로 들을 수 있습니다",
        "en": "You can already listen from the start",
        "ja": "最初の部分からもう聴けます",
    },
    "make.painting": {
        "ko": "곡에 어울리는 표지를 그리는 중입니다",
        "en": "Painting a cover for the song",
        "ja": "曲に合うジャケットを描いています",
    },
    "make.no_origin": {
        "ko": "이 곡의 악보가 서버에 남아 있지 않아 이어 만들거나 리믹스할 수 없습니다",
        "en": "The score of this song is gone from the server, so it can't be extended or remixed",
        "ja": "この曲の楽譜がサーバーに残っていないため、延長やリミックスはできません",
    },
    "make.bad_extend": {
        "ko": "원래 곡보다 10초 이상 길게, 10분 안에서 정해 주세요",
        "en": "Choose a length at least 10 seconds longer than the song, up to 10 minutes",
        "ja": "元の曲より 10 秒以上長く、10 分以内で決めてください",
    },
    "make.glm_failed": {
        "ko": "가사를 쓰지 못했습니다: {reason}",
        "en": "Couldn't write the lyrics: {reason}",
        "ja": "歌詞を書けませんでした: {reason}",
    },
    "make.gpu_busy": {
        "ko": "그래픽 카드가 30분 넘게 다른 일을 하고 있어 멈췄습니다. 다시 시도해 주세요",
        "en": "The graphics card stayed busy for 30 minutes. Try again later",
        "ja": "グラフィックカードが 30 分以上ほかの作業中だったので止めました。もう一度お試しください",
    },
    "make.ace_failed": {
        "ko": "곡을 만들지 못했습니다: {reason}",
        "en": "Couldn't make the song: {reason}",
        "ja": "曲を作れませんでした: {reason}",
    },
    "device.not_found": {
        "ko": "기기를 찾지 못했습니다",
        "en": "Device not found",
        "ja": "端末が見つかりませんでした",
    },
    "auth.too_many": {
        "ko": "비밀번호를 너무 많이 틀렸습니다. 잠시 뒤에 다시 해 주세요",
        "en": "Too many wrong passwords. Try again in a few minutes",
        "ja": "パスワードを何度も間違えました。しばらくしてからもう一度お試しください",
    },
    "auth.required": {
        "ko": "인증이 필요합니다",
        "en": "Authentication required",
        "ja": "認証が必要です",
    },
}

# 녹음기와 다운로더가 결과 줄에 문구 대신 이 표시를 붙여 코드를 넘깁니다.
WIRE_PREFIX = "@"


def msg(code: str, **args) -> dict:
    """나중에 글자로 바꿀 문구 하나입니다."""
    if code not in CATALOG:
        raise KeyError(code)
    return {"code": code, "args": args}


def to_wire(message: dict) -> str:
    return WIRE_PREFIX + json.dumps(message, ensure_ascii=False)


def from_wire(text: str) -> str | dict:
    """결과 줄의 사유를 읽습니다. 코드면 문구로, 아니면 받은 글 그대로 돌려줍니다."""
    if text.startswith(WIRE_PREFIX + "{"):
        try:
            data = json.loads(text[len(WIRE_PREFIX):])
        except ValueError:
            return text
        if isinstance(data, dict) and data.get("code") in CATALOG:
            return {"code": data["code"], "args": data.get("args") or {}}
    return text


def render(message: str | dict | None, lang: str) -> str:
    """문구를 그 언어 글자로 바꿉니다. 이미 글자인 것(예전 기록, yt-dlp 원문)은 그대로 둡니다."""
    if not message:
        return ""
    if isinstance(message, str):
        return message
    table = CATALOG.get(message.get("code", ""))
    if table is None:
        return str(message)
    template = table.get(lang) or table[FALLBACK]
    try:
        return template.format(**(message.get("args") or {}))
    except (KeyError, IndexError):
        return template


def pick_language(query: str | None, accept: str | None) -> str:
    """?lang= 이 있으면 그것을, 없으면 Accept-Language 에서 지원하는 첫 언어를 고릅니다."""
    if query and query[:2].lower() in LANGS:
        return query[:2].lower()
    weighted = []
    for i, part in enumerate((accept or "").split(",")):
        tag, _, params = part.strip().partition(";")
        q = 1.0
        if params.strip().startswith("q="):
            try:
                q = float(params.strip()[2:])
            except ValueError:
                q = 0.0
        weighted.append((-q, i, tag.strip()[:2].lower()))
    for _, _, code in sorted(weighted):
        if code in LANGS:
            return code
    return FALLBACK
