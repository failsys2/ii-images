# ii-images UI

Modular web UI (LAN, no auth). Port **8080**.

```bash
docker compose up -d --build
```

Config: `config/site.yaml`. Module manifests: `../gen/module.yaml`, etc.

```bash
cd ../tests && ./run.sh
```

See [docs/SETUP.md](../docs/SETUP.md) for LAN / Wake Lock notes.
