# Контракт module.yaml

Новый модуль = папка + `module.yaml` + строка в `ui/config/site.yaml`.

## Обязательные поля

| поле | смысл |
|------|--------|
| `id` | ключ в site.yaml |
| `title` | вкладка в UI |
| `type` | `comfy_gen` \| `comfy_replace` \| `comfy_upgrade` (другие — дописать в `comfy.py` / `app.py`) |
| `comfy_url` | HTTP ComfyUI |
| `compose_dir` | папка модуля от корня репо |
| `needs_image` | `true` если нужен upload |
| `optional_prompt` | `true` — пустой промпт OK (upgrade) |
| `help` | многострочная инструкция для UI (`<details>`) |
| `profiles` | id → `{label, eta_min}` |
| `exclusive_group: comfy` | если делит CPU с другими Comfy |

## Пример (gen)

См. `gen/module.yaml`.

## Включение

```yaml
# ui/config/site.yaml
modules:
  upscale:
    enabled: true
    manifest: /workspace/upscale/module.yaml
```

Перезапуск UI не обязателен — конфиг читается на каждый запрос.
