#!/usr/bin/env python3
"""Download model weights into /app/models. Runs inside Docker only."""
import os
import urllib.request

BASE = "https://huggingface.co"
MIN_BYTES = 50 * 1024 * 1024

PROXY = os.environ.get("http_proxy") or os.environ.get("HTTP_PROXY")
if PROXY:
    os.environ.setdefault("http_proxy", PROXY)
    os.environ.setdefault("https_proxy", PROXY)

HF_TOKEN = os.environ.get("HF_TOKEN", "")

TASKS = [
    {
        "path": "/app/models/diffusion_models/FLUX1/flux1-schnell-Q4_0.gguf",
        "repo": "city96/FLUX.1-schnell-gguf",
        "file": "flux1-schnell-Q4_0.gguf",
        "min_bytes": 100 * 1024 * 1024,
    },
    {
        "path": "/app/models/vae/ae.safetensors",
        "repo": "black-forest-labs/FLUX.1-schnell",
        "file": "ae.safetensors",
        "min_bytes": 100 * 1024 * 1024,
    },
    {
        "path": "/app/models/clip/clip_l.safetensors",
        "repo": "comfyanonymous/flux_text_encoders",
        "file": "clip_l.safetensors",
        "min_bytes": 100 * 1024 * 1024,
    },
    {
        "path": "/app/models/clip/t5xxl_fp8_e4m3fn.safetensors",
        "repo": "comfyanonymous/flux_text_encoders",
        "file": "t5xxl_fp8_e4m3fn.safetensors",
        "min_bytes": 100 * 1024 * 1024,
    },
    {
        "path": "/app/models/loras/flux_realism_dark.safetensors",
        "repo": "Shakker-Labs/FLUX.1-dev-LoRA-Realism",
        "file": "FLUX-dev-lora-Realism.safetensors",
        "min_bytes": 10 * 1024 * 1024,
        "gated": True,
    },
    {
        "path": "/app/models/upscale_models/4x-UltraSharp.pth",
        "repo": "Kim2091/UltraSharp",
        "file": "4x-UltraSharp.pth",
        "min_bytes": 10 * 1024 * 1024,
    },
]


def download_file(target_path: str, repo: str, file_path: str, min_bytes: int, gated: bool = False) -> None:
    if os.path.exists(target_path) and os.path.getsize(target_path) >= min_bytes:
        print(f"✅ skip {target_path}")
        return

    if os.path.exists(target_path):
        os.remove(target_path)

    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    url = f"{BASE}/{repo}/resolve/main/{file_path}"
    print(f"📥 {os.path.basename(target_path)} ← {repo}/{file_path}")

    headers = {"User-Agent": "Mozilla/5.0 (ii-images-gen/1.0)"}
    if HF_TOKEN:
        headers["Authorization"] = f"Bearer {HF_TOKEN}"
    elif gated:
        print(f"⚠️  {repo} — нужен HF_TOKEN + лицензия на huggingface.co")

    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req) as resp, open(target_path, "wb") as out:
            out.write(resp.read())
        size = os.path.getsize(target_path)
        if size < min_bytes:
            raise RuntimeError(f"file too small ({size} bytes)")
        print(f"🎯 saved {target_path} ({size} bytes)")
    except Exception as e:
        if os.path.exists(target_path):
            os.remove(target_path)
        print(f"❌ failed {target_path}: {e}")


def main() -> None:
    print("=" * 60)
    print("gen stack — model download")
    print("HF_TOKEN:", "set" if HF_TOKEN else "not set")
    print("=" * 60)
    for t in TASKS:
        download_file(t["path"], t["repo"], t["file"], t.get("min_bytes", MIN_BYTES), t.get("gated", False))
    print("done.")


if __name__ == "__main__":
    main()
