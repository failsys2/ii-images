# Models

Weights are **not** in git. Expected layout under `models/`:

| File | Used by |
|------|---------|
| `diffusion_models/FLUX1/flux1-schnell-Q4_0.gguf` | gen, replace |
| `vae/ae.safetensors` | gen, replace |
| `clip/clip_l.safetensors` | gen, replace |
| `clip/t5xxl_fp8_e4m3fn.safetensors` | gen, replace |
| `loras/flux_realism_dark.safetensors` | replace (realism) |
| `birefnet/birefnet.safetensors` | replace |
| `BiRefNet/General.safetensors` | replace (symlink → above) |

## Auto-download

With gen container running:

```bash
cd gen && ./scripts/download_models.sh
```

Uses `gen/docker/download_models.py` (Hugging Face). Set `HF_TOKEN` if required.

## Manual

- FLUX GGUF: [city96/FLUX.1-schnell-gguf](https://huggingface.co/city96/FLUX.1-schnell-gguf)
- Encoders/VAE: [black-forest-labs/FLUX.1-schnell](https://huggingface.co/black-forest-labs/FLUX.1-schnell), [comfyanonymous/flux_text_encoders](https://huggingface.co/comfyanonymous/flux_text_encoders)
- BiRefNet: see ComfyUI_BiRefNet_ll node docs

## Check

```bash
cd replace && ./scripts/check_models.sh
```
