# ii-images UI

Модульная веб-морда (LAN, без auth). Порт **8080**.

Конфиг: `config/site.yaml` — какие модули включены.  
Новый модуль: `module.yaml` в папке модуля + строка в `site.yaml`.

```bash
cd /home/whale/TEMP/ii-images/ui
docker compose up -d --build
# браузер: http://127.0.0.1:8080  или http://<IP-ноука>:8080
```

Перед работой подними backend модуля:

```bash
cd ../replace && docker compose up -d && ./scripts/setup_container.sh
# или
cd ../gen && docker compose up -d
```

Или через stack: `../stack/compose.sh up replace ui`

## Тесты

```bash
cd ../tests && ./run.sh
```

## Известное

- LAN (`http://192.168.x.x`) — не secure context; Wake Lock может не работать.
- `crypto.randomUUID` — fallback в `static/app.js` (иначе пустой UI на IP).
