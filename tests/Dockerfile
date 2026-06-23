FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    && pip install --no-cache-dir httpx pytest playwright \
    && playwright install --with-deps chromium \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /tests
COPY test_smoke.py test_browser.py ./
CMD ["pytest", "-v", "--tb=short"]
