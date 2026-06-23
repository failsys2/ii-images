# Тесты (только в Docker)

На хосте **не ставим** npm, playwright, pytest. Всё живёт в образе `tests/`.

**Нужно:** UI уже запущен (`cd ui && docker compose up -d`).

```bash
cd tests
chmod +x run.sh
./run.sh
```

Проверяет:
- `/api/config` одинаков на `127.0.0.1` и LAN IP
- HTML с cache-bust
- в Chromium: вкладки модулей на обоих URL (регрессия `crypto.randomUUID` на HTTP/LAN)

Переопределить IP:

```bash
UI_URL_LAN=http://192.168.1.100:8080 ./run.sh
```
