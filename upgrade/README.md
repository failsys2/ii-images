# upgrade — улучшение портретов

FLUX img2img: исправление ореолов, дефектов кожи, артефактов после replace.

```bash
cd upgrade && docker compose up -d
# не гонять вместе с gen/replace — один ComfyUI на CPU
```

Порт ComfyUI: **8190**. UI: вкладка «Улучшить портрет».

Модели те же, что у `gen/` и `replace/` (FLUX schnell GGUF + realism LoRA).
