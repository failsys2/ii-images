# Setup

## 1. Clone and bootstrap

```bash
./scripts/setup.sh
```

Creates `custom_nodes/` clones, builds `ii-images-comfyui-server:latest`, creates `models/` tree.

## 2. Environment

```bash
cp .env.example .env
```

Export vars or use `docker compose` env file if you need proxy or `HF_TOKEN`.

## 3. Models

See [MODELS.md](MODELS.md). Fast path:

```bash
cd gen && docker compose up -d
./scripts/download_models.sh
./scripts/check_models.sh
```

For replace, symlink BiRefNet if needed (setup.sh tries automatically).

## 4. Replace-only extras

```bash
cd replace && docker compose up -d
./scripts/setup_container.sh   # pip: gguf, opencv, timm
./scripts/check_models.sh
```

## 5. UI

```bash
cd ui && docker compose up -d --build
```

Open `http://<lan-ip>:8080`. On plain HTTP over LAN, Wake Lock won't work; generation does.

## 6. Stack helper

```bash
cd stack
./compose.sh up gen ui      # or replace ui
./compose.sh down
```

## Thermal

CPU temp from `/sys` in UI container. Default pause above 78°C. Tune in `ui/config/site.yaml`.
