# ii-images

Self-hosted image stack on **ComfyUI (CPU)**: text-to-image, portrait background replacement, modular web UI for LAN.

```
┌─────────┐     ┌─────────┐
│   gen   │     │ replace │   ← one ComfyUI at a time on CPU
│  :8188  │     │  :8189  │
└────┬────┘     └────┬────┘
     │    module.yaml │
     └───────┬────────┘
             ▼
        ┌─────────┐
        │   ui    │  :8080 — queue, gallery, guests
        └─────────┘
```

## Requirements

- Linux, Docker, ~16 GB+ RAM (tested on AMD Strix Halo, 24 cores, CPU-only)
- Model weights ~10–15 GB download (not in repo)
- LAN optional; no cloud, no auth on UI (trust your network)

## Quick start

```bash
git clone https://github.com/YOUR_USER/ii-images.git
cd ii-images
./scripts/setup.sh

cp .env.example .env   # optional proxy / HF_TOKEN

cd gen && docker compose up -d
./scripts/download_models.sh

cd ../ui && docker compose up -d --build
# http://127.0.0.1:8080  or  http://<your-lan-ip>:8080
```

**Do not run `gen` and `replace` ComfyUI together** on CPU — pick one module.

## Modules

| Path | Port | What |
|------|------|------|
| `gen/` | 8188 | FLUX schnell GGUF — image from prompt |
| `replace/` | 8189 | Portrait + new background (BiRefNet + FLUX) |
| `ui/` | 8080 | Web UI, shared queue, thermal gate |
| `stack/` | — | `./compose.sh up gen ui` helper |

## Tests

Host stays clean — everything in Docker:

```bash
cd ui && docker compose up -d --build
cd ../tests && ./run.sh
```

## Docs

- [Setup guide](docs/SETUP.md)
- [Models](docs/MODELS.md)
- [UI module contract](ui/MODULE.md)
- [Contributing](docs/GITHUB.md)

## License

MIT — scripts, UI, workflows in this repo.  
ComfyUI and third-party custom nodes have their own licenses.
