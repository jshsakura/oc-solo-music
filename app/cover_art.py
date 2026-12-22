"""곡에 어울리는 표지를 그립니다. 장면은 GLM 이 곡을 쓸 때 함께 적고, 그림은 ComfyUI 의 FLUX.2 klein 이 그립니다.

테마 재킷(client/assets/themes)도 같은 STYLE 로 그린 것이라 보관함과 만들기 화면이 한 벌로 보입니다.
표지는 있으면 좋은 것이라, 그리지 못해도 곡은 그대로 둡니다."""

from __future__ import annotations

import json
import os
import time
import urllib.parse
import urllib.request

COMFY_URL = os.environ.get("SOLO_COMFY_URL", "").rstrip("/")
MODEL = os.environ.get("SOLO_COVER_MODEL", "flux-2-klein-4b.safetensors")
TEXT_MODEL = os.environ.get("SOLO_COVER_TEXT_MODEL", "qwen_3_4b_fp4_flux2.safetensors")
VAE = os.environ.get("SOLO_COVER_VAE", "flux2-vae.safetensors")
SIZE = 768
STEPS = 4
SECONDS = 90
STYLE = ("Album cover photograph on 35mm Kodak Portra film, cinematic, one clear subject, bold color, "
         "soft grain and halation, full-bleed square. No text, no letters, no border.")


def graph(scene: str, seed: int) -> dict:
    def node(kind: str, **inputs) -> dict:
        return {"class_type": kind, "inputs": inputs}

    return {
        "model": node("UNETLoader", unet_name=MODEL, weight_dtype="default"),
        "clip": node("CLIPLoader", clip_name=TEXT_MODEL, type="flux2"),
        "vae": node("VAELoader", vae_name=VAE),
        "text": node("CLIPTextEncode", text=f"{scene.rstrip('. ')}. {STYLE}", clip=["clip", 0]),
        "blank": node("EmptyFlux2LatentImage", width=SIZE, height=SIZE, batch_size=1),
        "sigmas": node("Flux2Scheduler", steps=STEPS, width=SIZE, height=SIZE),
        "sampler": node("KSamplerSelect", sampler_name="euler"),
        "noise": node("RandomNoise", noise_seed=seed),
        "guider": node("BasicGuider", model=["model", 0], conditioning=["text", 0]),
        "sample": node("SamplerCustomAdvanced", noise=["noise", 0], guider=["guider", 0], sampler=["sampler", 0],
                       sigmas=["sigmas", 0], latent_image=["blank", 0]),
        "decode": node("VAEDecode", samples=["sample", 0], vae=["vae", 0]),
        "out": node("PreviewImage", images=["decode", 0]),
    }


def _call(path: str, body: dict | None = None) -> bytes:
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(COMFY_URL + path, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=30) as reply:
        return reply.read()


def paint(scene: str, seed: int) -> bytes | None:
    """그림(png)을 돌려줍니다. ComfyUI 가 없거나 다른 일을 하고 있거나 실패하면 None 입니다."""
    if not COMFY_URL or not scene.strip():
        return None
    try:
        queue = json.loads(_call("/queue"))
        if queue.get("queue_running") or queue.get("queue_pending"):
            return None  # 고양이 사진관이 먼저입니다
        job = json.loads(_call("/prompt", {"prompt": graph(scene, seed)}))["prompt_id"]
        deadline = time.monotonic() + SECONDS
        while time.monotonic() < deadline:
            if done := json.loads(_call(f"/history/{job}")).get(job):
                image = done["outputs"]["out"]["images"][0]
                return _call("/view?" + urllib.parse.urlencode(image))
            time.sleep(0.5)
    except (OSError, ValueError, KeyError, IndexError):
        return None
    return None
