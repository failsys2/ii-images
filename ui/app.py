"""Modular ii-images UI — FastAPI."""
from __future__ import annotations

import asyncio
import os
import subprocess
import time
import uuid
from pathlib import Path
from typing import Any

import httpx
import yaml
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.responses import FileResponse, HTMLResponse, Response
from pydantic import BaseModel

import comfy
import translate

WORKSPACE = Path(os.environ.get("WORKSPACE", "/workspace"))
SITE_CONFIG = Path(os.environ.get("SITE_CONFIG", "/app/config/site.yaml"))
STATIC = Path(__file__).parent / "static"
THUMB_SIZE = 96

app = FastAPI(title="ii-images UI")

_NO_CACHE = {"Cache-Control": "no-cache, no-store, must-revalidate", "Pragma": "no-cache"}


def _static_ver() -> str:
    files = ("app.js", "queue.js", "style.css", "index.html", "queue.html")
    try:
        return str(int(max((STATIC / f).stat().st_mtime for f in files if (STATIC / f).exists())))
    except ValueError:
        return "1"


def _inject_static_ver(html: str) -> str:
    v = _static_ver()
    return (
        html.replace('href="/static/style.css"', f'href="/static/style.css?v={v}"')
        .replace('src="/static/app.js"', f'src="/static/app.js?v={v}"')
        .replace('src="/static/queue.js"', f'src="/static/queue.js?v={v}"')
    )

_jobs: dict[str, dict[str, Any]] = {}
_queue: list[str] = []
_current: str | None = None
_queue_lock = asyncio.Lock()


def load_site() -> dict:
    with open(SITE_CONFIG) as f:
        return yaml.safe_load(f)


def _manifest_path(spec: dict) -> Path:
    mp = Path(spec["manifest"])
    return mp if mp.is_absolute() else WORKSPACE / mp


def load_modules(enabled_only: bool = True) -> dict[str, dict]:
    site = load_site()
    mods = {}
    for mid, spec in site.get("modules", {}).items():
        if enabled_only and not spec.get("enabled", True):
            continue
        mp = _manifest_path(spec)
        if mp.exists():
            with open(mp) as f:
                m = yaml.safe_load(f)
            m["_manifest_path"] = str(mp)
            m["enabled"] = spec.get("enabled", True)
            mods[mid] = m
    return mods


def _output_count(module_dir: str) -> int:
    out = WORKSPACE / module_dir / "output"
    return len(list(out.glob("*.png"))) if out.is_dir() else 0


def _queue_cfg() -> dict:
    return load_site().get("behavior", {}).get("queue", {})


def _max_queue() -> int:
    return int(_queue_cfg().get("max_size", 10))


def _max_recent() -> int:
    return int(_queue_cfg().get("max_recent", 20))


def _max_active_modules() -> int:
    return int(_queue_cfg().get("max_active_modules", 1))


def _gallery_limit() -> int:
    return int(load_site().get("behavior", {}).get("gallery", {}).get("max_items", 20))


def _active_modules() -> set[str]:
    active: set[str] = set()
    for j in _jobs.values():
        if j.get("status") in ("queued", "running", "cooling"):
            active.add(j["module"])
    return active


def _prune_jobs() -> None:
    max_recent = _max_recent()
    terminal = [
        (jid, j)
        for jid, j in _jobs.items()
        if j["status"] in ("done", "cancelled", "error")
    ]
    terminal.sort(
        key=lambda x: x[1].get("finished_at") or x[1].get("created", 0),
        reverse=True,
    )
    keep = {jid for jid, _ in terminal[:max_recent]}
    active = {
        jid
        for jid, j in _jobs.items()
        if j["status"] in ("queued", "running", "cooling")
    }
    for jid in list(_jobs.keys()):
        if jid not in keep and jid not in active and jid != _current:
            del _jobs[jid]


def _thumb_bytes(path: Path) -> bytes | None:
    if not path.is_file():
        return None
    from PIL import Image
    import io

    with Image.open(path) as im:
        im = im.convert("RGB")
        im.thumbnail((THUMB_SIZE, THUMB_SIZE), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        im.save(buf, format="JPEG", quality=75, optimize=True)
        return buf.getvalue()


def _maybe_translate(prompt: str) -> tuple[str, bool]:
    if not load_site().get("behavior", {}).get("translate_prompts", True):
        return prompt, False
    return translate.translate_ru_en(prompt)


def _pending_count() -> int:
    return sum(
        1
        for j in _jobs.values()
        if j.get("status") in ("queued", "running", "cooling")
    )


def _temp_from_sysfs() -> int | None:
    for base in Path("/sys/class/hwmon").glob("hwmon*"):
        p = base / "temp1_input"
        if p.is_file():
            try:
                return int(p.read_text().strip()) // 1000
            except (OSError, ValueError):
                continue
    tz = Path("/sys/class/thermal/thermal_zone0/temp")
    if tz.is_file():
        try:
            return int(tz.read_text().strip()) // 1000
        except (OSError, ValueError):
            pass
    return None


def cpu_temp() -> int | None:
    t = _temp_from_sysfs()
    if t is not None:
        return t
    try:
        out = subprocess.check_output(
            ["sensors", "-u"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        chip = False
        for line in out.splitlines():
            if line.startswith("k10temp-pci"):
                chip = True
            elif chip and "temp1_input:" in line:
                return int(float(line.split(":")[-1].strip()))
    except (subprocess.SubprocessError, FileNotFoundError, ValueError):
        pass
    return None


class JobRequest(BaseModel):
    module: str
    profile: str = "fast"
    prompt: str
    image_name: str | None = None
    client_id: str | None = None


def _job_public(j: dict) -> dict:
    mid = j["module"]
    out = {
        "id": j["id"],
        "module": j["module"],
        "profile": j["profile"],
        "prompt": (j.get("prompt_original") or j.get("prompt", ""))[:120],
        "status": j["status"],
        "created": j["created"],
        "started_at": j.get("started_at"),
        "client_id": j.get("client_id"),
        "position": j.get("position"),
        "temp_c": j.get("temp_c"),
        "error": j.get("error"),
        "translated": j.get("translated", False),
    }
    if j.get("image_name"):
        out["input_thumb_url"] = f"/api/thumb/{mid}/input/{j['image_name']}"
    if j.get("status") == "done" and j.get("images"):
        files = [img.get("filename") for img in j["images"] if img.get("filename")]
        out["result_urls"] = [f"/api/image/{mid}/{fn}" for fn in files]
        if files:
            out["thumb_url"] = f"/api/thumb/{mid}/output/{files[0]}"
    return out


async def _check_exclusive(req_module: str, mods: dict) -> None:
    m = mods[req_module]
    group = m.get("exclusive_group")
    if not group:
        return
    for oid, om in mods.items():
        if oid == req_module or om.get("exclusive_group") != group:
            continue
        if await comfy.comfy_alive(om["comfy_url"]):
            q = await comfy.queue_running(om["comfy_url"])
            if q > 0:
                raise HTTPException(409, f"Сначала останови {oid} (другой ComfyUI занят)")


def _build_payload(m: dict, req: JobRequest, prefix: str, seed: int) -> dict:
    mtype = m.get("type", "")
    if mtype == "comfy_gen":
        return comfy.build_gen_payload(req.prompt, req.profile, prefix, seed)
    if mtype == "comfy_replace":
        if not req.image_name:
            raise HTTPException(400, "нужно фото")
        return comfy.build_replace_payload(
            req.image_name,
            req.prompt,
            req.profile,
            prefix,
            seed,
            module_dir=m.get("compose_dir", "replace"),
        )
    if mtype == "comfy_upgrade":
        if not req.image_name:
            raise HTTPException(400, "нужно фото")
        return comfy.build_upgrade_payload(
            req.image_name,
            req.prompt,
            req.profile,
            prefix,
            seed,
            module_dir=m.get("compose_dir", "upgrade"),
        )
    raise HTTPException(501, f"тип модуля не поддержан: {mtype}")


async def _run_job(job_id: str) -> None:
    job = _jobs[job_id]
    if job.get("cancel_requested"):
        job["status"] = "cancelled"
        return

    mods = load_modules()
    m = mods.get(job["module"])
    if not m:
        job["status"] = "error"
        job["error"] = "модуль выключен"
        return

    url = m["comfy_url"]
    if not await comfy.comfy_alive(url):
        job["status"] = "error"
        job["error"] = "ComfyUI не запущен"
        return

    t = cpu_temp()
    th = load_site().get("thermal", {})
    if t is not None and t > th.get("max_temp", 78):
        job["status"] = "error"
        job["error"] = f"CPU {t}°C — слишком жарко"
        return

    seed = comfy.new_seed()
    work_prompt = job.get("prompt_work", job.get("prompt", ""))
    prefix = f"ui_{comfy.slug(work_prompt or 'auto')}"
    req = JobRequest(
        module=job["module"],
        profile=job["profile"],
        prompt=work_prompt,
        image_name=job.get("image_name"),
    )
    try:
        payload = _build_payload(m, req, prefix, seed)
    except HTTPException as e:
        job["status"] = "error"
        job["error"] = str(e.detail)
        return

    resp = await comfy.submit(url, payload)
    if "error" in resp:
        job["status"] = "error"
        job["error"] = str(resp["error"])
        return
    prompt_id = resp.get("prompt_id")
    if not prompt_id:
        job["status"] = "error"
        job["error"] = str(resp)
        return

    job["prompt_id"] = prompt_id
    job["status"] = "running"
    job["started_at"] = time.time()
    job["comfy_url"] = url
    job["prefix"] = prefix

    while True:
        if job.get("cancel_requested"):
            await comfy.interrupt(url)
            job["status"] = "cancelled"
            return

        t = cpu_temp()
        th = load_site().get("thermal", {})
        if t is not None and t > th.get("max_temp", 78):
            job["status"] = "cooling"
            job["temp_c"] = t
            await asyncio.sleep(th.get("poll_interval", 5))
            continue

        job["status"] = "running"
        job["temp_c"] = t
        imgs = await comfy.history_outputs(url, prompt_id)
        if imgs:
            job["status"] = "done"
            job["images"] = imgs
            job["finished_at"] = time.time()
            _prune_jobs()
            return
        await asyncio.sleep(8)


async def _queue_worker() -> None:
    global _current
    while True:
        job_id = None
        async with _queue_lock:
            if _current is None and _queue:
                job_id = _queue.pop(0)
                _current = job_id
                if job_id in _jobs:
                    _jobs[job_id]["position"] = 0
        if job_id:
            await _run_job(job_id)
            async with _queue_lock:
                _current = None
                for i, qid in enumerate(_queue):
                    if qid in _jobs:
                        _jobs[qid]["position"] = i + 1
        await asyncio.sleep(0.4)


@app.on_event("startup")
async def startup() -> None:
    asyncio.create_task(_queue_worker())


@app.get("/")
async def index():
    html = _inject_static_ver((STATIC / "index.html").read_text())
    return HTMLResponse(html, headers=_NO_CACHE)


@app.get("/queue")
async def queue_page():
    html = _inject_static_ver((STATIC / "queue.html").read_text())
    return HTMLResponse(html, headers=_NO_CACHE)


@app.get("/static/{path:path}")
async def static_file(path: str):
    if ".." in path.split("/"):
        raise HTTPException(400)
    fp = STATIC / path
    if not fp.is_file():
        raise HTTPException(404)
    return FileResponse(fp, headers=_NO_CACHE)


@app.get("/api/config")
async def api_config():
    site = load_site()
    all_specs = site.get("modules", {})
    enriched = {}
    for mid, spec in all_specs.items():
        mp = _manifest_path(spec)
        if not mp.exists():
            continue
        with open(mp) as f:
            m = yaml.safe_load(f)
        enabled = spec.get("enabled", True)
        alive = False
        if enabled:
            alive = await comfy.comfy_alive(m["comfy_url"])
        compose = m.get("compose_dir", mid)
        enriched[mid] = {
            **m,
            "id": mid,
            "enabled": enabled,
            "comfy_alive": alive,
            "images_done": _output_count(compose),
            "profiles_ui": [{"id": k, **v} for k, v in m.get("profiles", {}).items()],
        }
    return {
        "site": site.get("site", {}),
        "behavior": site.get("behavior", {}),
        "thermal": site.get("thermal", {}),
        "queue": {"max_size": _max_queue(), **_queue_cfg()},
        "modules": enriched,
    }


@app.get("/api/thermal")
async def api_thermal():
    site = load_site()
    th = site.get("thermal", {})
    t = cpu_temp()
    status = "ok"
    if t is not None and t > th.get("max_temp", 78):
        status = "hot"
    elif t is not None and t > th.get("cool_threshold", 72):
        status = "warm"
    return {"temp_c": t, "status": status, **th}


@app.get("/api/queue")
async def api_queue_list():
    async with _queue_lock:
        current_id = _current
        queued_ids = list(_queue)
    current = _job_public(_jobs[current_id]) if current_id and current_id in _jobs else None
    queued = [_job_public(_jobs[jid]) for jid in queued_ids if jid in _jobs]
  # ponytail: последние done/cancelled для UI, O(n) по _jobs
    recent = sorted(
        [_job_public(j) for j in _jobs.values() if j["status"] in ("done", "cancelled", "error")],
        key=lambda x: x.get("started_at") or x["created"],
        reverse=True,
    )[:_max_recent()]
    return {
        "max_size": _max_queue(),
        "pending": _pending_count(),
        "current": current,
        "queued": queued,
        "recent": recent,
    }


@app.get("/api/gallery")
async def api_gallery(limit: int | None = None):
    cap = limit if limit is not None else _gallery_limit()
    mods = load_modules()
    items = []
    for mid, m in mods.items():
        out = WORKSPACE / m.get("compose_dir", mid) / "output"
        if not out.is_dir():
            continue
        for p in sorted(out.glob("*.png"), key=lambda x: x.stat().st_mtime, reverse=True):
            items.append(
                {
                    "module": mid,
                    "name": p.name,
                    "mtime": p.stat().st_mtime,
                    "url": f"/api/image/{mid}/{p.name}",
                }
            )
    items.sort(key=lambda x: x["mtime"], reverse=True)
    return items[:cap]


@app.get("/api/thumb/{module_id}/{kind}/{filename}")
async def api_thumb(module_id: str, kind: str, filename: str):
    if kind not in ("input", "output") or ".." in filename or "/" in filename:
        raise HTTPException(400)
    mods = load_modules()
    if module_id not in mods:
        raise HTTPException(404)
    sub = "input" if kind == "input" else "output"
    path = WORKSPACE / mods[module_id].get("compose_dir", module_id) / sub / filename
    data = _thumb_bytes(path)
    if not data:
        raise HTTPException(404)
    return Response(content=data, media_type="image/jpeg", headers=_NO_CACHE)


@app.get("/api/image/{module_id}/{filename}")
async def api_image(module_id: str, filename: str):
    if ".." in filename or "/" in filename:
        raise HTTPException(400)
    mods = load_modules()
    if module_id not in mods:
        raise HTTPException(404)
    path = WORKSPACE / mods[module_id].get("compose_dir", module_id) / "output" / filename
    if not path.is_file():
        raise HTTPException(404)
    return FileResponse(path)


@app.post("/api/upload")
async def api_upload(module: str, file: UploadFile = File(...)):
    mods = load_modules()
    m = mods.get(module)
    if not m or not m.get("needs_image"):
        raise HTTPException(400, "модуль не принимает фото")
    dest = WORKSPACE / m.get("compose_dir", module) / "input"
    dest.mkdir(parents=True, exist_ok=True)
    name = Path(file.filename or "upload.png").name
    if not name.lower().endswith((".png", ".jpg", ".jpeg", ".webp")):
        raise HTTPException(400, "need image file")
    data = await file.read()
    (dest / name).write_bytes(data)
    return {"name": name}


@app.post("/api/job")
async def api_job(req: JobRequest):
    if _pending_count() >= _max_queue():
        raise HTTPException(
            429,
            f"Очередь полна ({_max_queue()}). Дождись или отмени задачи на странице очереди.",
        )

    mods = load_modules()
    m = mods.get(req.module)
    if not m:
        raise HTTPException(404, "модуль не найден или выключен")
    if not m.get("enabled", True):
        raise HTTPException(403, "модуль выключен")

    t = cpu_temp()
    th = load_site().get("thermal", {})
    if t is not None and t > th.get("max_temp", 78):
        raise HTTPException(503, f"CPU {t}°C — слишком жарко, подожди")

    if not await comfy.comfy_alive(m["comfy_url"]):
        raise HTTPException(503, f"ComfyUI не запущен ({req.module})")

    await _check_exclusive(req.module, mods)

    prompt_raw = req.prompt.strip()
    if not prompt_raw and not m.get("optional_prompt"):
        raise HTTPException(400, "нужен промпт")

    active = _active_modules()
    max_mod = _max_active_modules()
    if active and req.module not in active and len(active) >= max_mod:
        raise HTTPException(
            409,
            f"Уже идёт работа в {', '.join(sorted(active))}. "
            f"Одновременно модулей: {max_mod}.",
        )

    if m.get("needs_image") and not req.image_name:
        raise HTTPException(400, "нужно фото")

    prompt_work, translated = _maybe_translate(prompt_raw) if prompt_raw else ("", False)

    job_id = uuid.uuid4().hex[:10]
    async with _queue_lock:
        pos = len(_queue) + (1 if _current else 0) + 1
        _jobs[job_id] = {
            "id": job_id,
            "module": req.module,
            "profile": req.profile,
            "prompt": prompt_raw or "(авто)",
            "prompt_original": prompt_raw or None,
            "prompt_work": prompt_work,
            "translated": translated,
            "image_name": req.image_name,
            "client_id": req.client_id,
            "status": "queued",
            "created": time.time(),
            "position": pos,
        }
        _queue.append(job_id)

    return {"job_id": job_id, "position": pos, "status": "queued"}


@app.get("/api/job/{job_id}")
async def api_job_status(job_id: str):
    j = _jobs.get(job_id)
    if not j:
        raise HTTPException(404)
    return _job_public(j)


@app.delete("/api/queue/{job_id}")
async def api_cancel_job(job_id: str):
    if job_id not in _jobs:
        raise HTTPException(404)
    job = _jobs[job_id]
    if job["status"] in ("done", "cancelled", "error"):
        return _job_public(job)

    async with _queue_lock:
        if job_id in _queue:
            _queue.remove(job_id)
            job["status"] = "cancelled"
            for i, qid in enumerate(_queue):
                if qid in _jobs:
                    _jobs[qid]["position"] = i + 1 + (1 if _current else 0)
            return _job_public(job)

        if _current == job_id:
            job["cancel_requested"] = True
            url = job.get("comfy_url") or load_modules()[job["module"]]["comfy_url"]
            await comfy.interrupt(url)
            return _job_public(job)

    raise HTTPException(409, "задача уже завершена или не в очереди")
