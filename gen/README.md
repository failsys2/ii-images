# gen — FLUX image generation

```bash
docker compose up -d
./gen.sh --profile balanced "your prompt"
./batch_gen.sh prompts/tea_run.txt --profile fast
```

Output → `output/`. ComfyUI port **8188**.

Models: `../models/`. Custom nodes: `../custom_nodes/`.
