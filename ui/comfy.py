"""ComfyUI submit helpers for gen and replace modules."""
from __future__ import annotations

import json
import random
import re
from pathlib import Path

import os

import httpx

WORKSPACE = Path(os.environ.get("WORKSPACE", "/workspace"))


def slug(s: str, n: int = 40) -> str:
    s = re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")
    return s[:n]


def parse_profiles_env(path: Path) -> dict[str, dict]:
    out: dict[str, dict] = {}
    if not path.exists():
        return out
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        m = re.match(r"PROFILE_(\w+)", key)
        if not m:
            continue
        parts = val.split(":")
        name = m.group(1).lower()
        if len(parts) >= 4:
            out[name] = {
                "w": int(parts[0]),
                "h": int(parts[1]),
                "steps": int(parts[2]),
                "upscale": parts[3] == "yes",
                "mode": parts[4] if len(parts) > 4 else "composite",
            }
            if len(parts) > 5:
                out[name]["denoise"] = float(parts[5])
    return out


def parse_suffix(path: Path, key: str) -> str:
    if not path.exists():
        return ""
    for line in path.read_text().splitlines():
        if line.startswith(f"{key}="):
            return line.split("=", 1)[1].strip().strip('"')
    return ""


def image_size(path: Path) -> tuple[int, int]:
    from PIL import Image

    with Image.open(path) as im:
        return im.size


def load_workflow(module: str, mode: str) -> dict:
    if module == "gen":
        p = WORKSPACE / "gen/workflows/realistic_flux.json"
    elif mode == "balanced":
        p = WORKSPACE / "replace/workflows/bg_replace_balanced.json"
    elif mode == "inpaint":
        p = WORKSPACE / "replace/workflows/bg_replace_inpaint.json"
    else:
        p = WORKSPACE / "replace/workflows/bg_replace_composite.json"
    return json.loads(p.read_text())


def build_gen_payload(prompt: str, profile: str, prefix: str, seed: int) -> dict:
    cfg = WORKSPACE / "gen/config/profiles.env"
    profiles = parse_profiles_env(cfg)
    p = profiles.get(profile, profiles.get("balanced", {"w": 1024, "h": 1024, "steps": 6, "upscale": True}))
    suffix = parse_suffix(cfg, "QUALITY_SUFFIX")
    wf = load_workflow("gen", "")
    wf = json.loads(json.dumps(wf))
    wf["3"]["inputs"]["text"] = prompt + suffix
    wf["4"]["inputs"]["width"] = p["w"]
    wf["4"]["inputs"]["height"] = p["h"]
    wf["5"]["inputs"]["seed"] = seed
    wf["5"]["inputs"]["steps"] = p["steps"]
    wf["5"]["inputs"]["scheduler"] = "sgm_uniform"
    wf["10"]["inputs"]["filename_prefix"] = prefix
    wf["10"]["inputs"]["images"] = ["11", 0] if p["upscale"] else ["7", 0]
    return {"prompt": wf}


def build_replace_payload(
    image_file: str,
    prompt: str,
    profile: str,
    prefix: str,
    seed: int,
    module_dir: str = "replace",
) -> dict:
    cfg = WORKSPACE / module_dir / "config/profiles.env"
    profiles = parse_profiles_env(cfg)
    p = profiles.get(profile, profiles["fast"])
    mode = p["mode"]
    bg = parse_suffix(cfg, "BG_SUFFIX")
    edge = parse_suffix(cfg, "EDGE_SUFFIX")
    full = prompt + bg + (edge if mode == "balanced" else "")
    img_path = WORKSPACE / module_dir / "input" / image_file
    w, h = image_size(img_path)
    wf = load_workflow("replace", mode)
    wf = json.loads(json.dumps(wf))
    wf["3"]["inputs"]["text"] = full
    wf["5"]["inputs"]["seed"] = seed
    wf["5"]["inputs"]["steps"] = p["steps"]
    wf["5"]["inputs"]["scheduler"] = "sgm_uniform"
    wf["10"]["inputs"]["filename_prefix"] = prefix
    wf["20"]["inputs"]["image"] = image_file
    wf["22"]["inputs"]["width"] = p["w"]
    wf["22"]["inputs"]["height"] = p["h"]
    if mode == "composite":
        wf["4"]["inputs"]["width"] = w
        wf["4"]["inputs"]["height"] = h
    if mode == "balanced":
        wf["4"]["inputs"]["width"] = w
        wf["4"]["inputs"]["height"] = h
        wf["28"]["inputs"]["seed"] = seed + 1
        wf["28"]["inputs"]["scheduler"] = "sgm_uniform"
    return {"prompt": wf}


def build_upgrade_payload(
    image_file: str,
    prompt: str,
    profile: str,
    prefix: str,
    seed: int,
    module_dir: str = "upgrade",
) -> dict:
    cfg = WORKSPACE / module_dir / "config/profiles.env"
    profiles = parse_profiles_env(cfg)
    p = profiles.get(profile, profiles.get("balanced", {"w": 1024, "h": 1024, "steps": 6, "denoise": 0.35}))
    base = prompt.strip() or parse_suffix(cfg, "DEFAULT_PROMPT")
    suffix = parse_suffix(cfg, "QUALITY_SUFFIX")
    wf = json.loads((WORKSPACE / module_dir / "workflows/portrait_refine.json").read_text())
    wf = json.loads(json.dumps(wf))
    wf["3"]["inputs"]["text"] = base + suffix
    wf["5"]["inputs"]["seed"] = seed
    wf["5"]["inputs"]["steps"] = p["steps"]
    wf["5"]["inputs"]["denoise"] = p.get("denoise", 0.35)
    wf["5"]["inputs"]["scheduler"] = "sgm_uniform"
    wf["10"]["inputs"]["filename_prefix"] = prefix
    wf["20"]["inputs"]["image"] = image_file
    wf["22"]["inputs"]["width"] = p["w"]
    wf["22"]["inputs"]["height"] = p["h"]
    return {"prompt": wf}


async def interrupt(url: str) -> None:
    try:
        async with httpx.AsyncClient(timeout=5.0) as c:
            await c.post(f"{url}/interrupt")
    except httpx.HTTPError:
        pass


async def comfy_alive(url: str) -> bool:
    try:
        async with httpx.AsyncClient(timeout=3.0) as c:
            r = await c.get(f"{url}/system_stats")
            return r.status_code == 200
    except httpx.HTTPError:
        return False


async def submit(url: str, payload: dict) -> dict:
    async with httpx.AsyncClient(timeout=30.0) as c:
        r = await c.post(f"{url}/api/prompt", json=payload)
        return r.json()


async def queue_running(url: str) -> int:
    try:
        async with httpx.AsyncClient(timeout=3.0) as c:
            r = await c.get(f"{url}/queue")
            return len(r.json().get("queue_running", []))
    except httpx.HTTPError:
        return 0


async def history_outputs(url: str, prompt_id: str) -> list[dict]:
    async with httpx.AsyncClient(timeout=10.0) as c:
        r = await c.get(f"{url}/history/{prompt_id}")
        if r.status_code != 200 or not r.text or r.text == "{}":
            return []
        data = r.json()
        entry = data.get(prompt_id, {})
        outputs = entry.get("outputs", {})
        images = []
        for node_out in outputs.values():
            for img in node_out.get("images", []):
                images.append(img)
        return images


def new_seed() -> int:
    return random.randint(100_000_000_000_000, 999_999_999_999_999)
