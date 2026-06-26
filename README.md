# ii-images

Модульный стек картинок на ComfyUI (CPU-first): генерация, замена фона, улучшение портретов, веб-UI.

| Модуль | Порт | Назначение |
|--------|------|------------|
| `gen/` | 8188 | FLUX — картинка из текста |
| `replace/` | 8189 | Портрет + новый фон |
| `upgrade/` | 8190 | Улучшение портрета (ореолы, кожа) |
| `ui/` | 8080 | Веб-морда, очередь, LAN |
| `stack/` | — | `compose.sh up gen ui` |

**Не гонять gen, replace и upgrade одновременно** — один ComfyUI на CPU.

## Лицензия

Код репозитория: **GNU AGPLv3** ([LICENSE](LICENSE)). B2B / SaaS без открытия исходников — отдельная коммерческая лицензия у правообладателя.

Модели и custom nodes — свои лицензии (см. ниже).

## Быстрый старт

```bash
# генерация
cd gen && docker compose up -d

# или замена фона
cd replace && docker compose up -d && ./scripts/setup_container.sh

# или улучшение портрета
cd upgrade && docker compose up -d

# UI
cd ui && docker compose up -d --build
# http://127.0.0.1:8080  или  http://<LAN-IP>:8080
```

Модели: `models/` (общие, не в git). Образ: `ii-images-comfyui-server:latest`.

## Модели — соглашения и HF token

Перед первым скачиванием на **новой машине**:

| Модель | Репозиторий | Нужно принять лицензию на HF? |
|--------|-------------|-------------------------------|
| FLUX.1 schnell (VAE, weights) | `black-forest-labs/FLUX.1-schnell` | **Да** — Accept license на странице модели |
| FLUX schnell GGUF | `city96/FLUX.1-schnell-gguf` | Обычно нет (проверь страницу) |
| CLIP/T5 encoders | `comfyanonymous/flux_text_encoders` | Нет |
| Realism LoRA | `Shakker-Labs/FLUX.1-dev-LoRA-Realism` | **Да** — gated, нужен `HF_TOKEN` |
| UltraSharp upscale | `Kim2091/UltraSharp` | Нет |
| BiRefNet (replace) | bundled в `models/BiRefNet/` | См. `ComfyUI_BiRefNet_ll` |

Шаги для gated:

1. Зарегистрироваться на [huggingface.co](https://huggingface.co)
2. На странице модели нажать **Accept license**
3. Settings → Access Tokens → Read token
4. В `gen/.env` или `replace/.env`: `HF_TOKEN=hf_...`
5. `./scripts/download_models.sh` (внутри Docker)

Если модели **уже на диске** в `models/` — token не нужен.

## UI

- Промпты на **русском** переводятся в английский **офлайн** (argostranslate в контейнере UI)
- Миниатюры в очереди (исходное / итоговое фото)
- Инструкция к каждому модулю — блок «Как пользоваться»
- `behavior.queue.max_active_modules` — сколько модулей одновременно в очереди (по умолчанию 1)
- `behavior.queue.max_recent` — сколько завершённых задач хранить в памяти

## Тесты

Только в Docker — на хост ничего не ставим:

```bash
cd tests && ./run.sh
```

## Документация

Obsidian: `ii-images/`, `ii-images-gen/`, `ii-images-replace/`, `ii-images-ui/`.

Контракт модулей для UI: `ui/MODULE.md`.

## LAN и браузер

`http://<LAN-IP>:8080` — не secure context. Wake Lock не работает; `crypto.randomUUID` — с fallback (см. `ui/static/app.js`).
