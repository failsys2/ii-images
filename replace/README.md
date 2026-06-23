# replace — portrait background replacement

```bash
docker compose up -d
./scripts/setup_container.sh   # first time after image build
./replace_bg.sh input/your.png --profile fast "tropical beach at sunset"
```

ComfyUI port **8189**. Do not run together with `gen` on CPU.
