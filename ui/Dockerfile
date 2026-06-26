FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl libimage-exiftool-perl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
    && python3 -c "from huggingface_hub import snapshot_download; snapshot_download('gaudi/opus-mt-ru-en-ctranslate2', local_dir='/app/translate_model')"
COPY app.py comfy.py translate.py ./
COPY config/site.yaml ./config/site.yaml
COPY static ./static
ENV WORKSPACE=/workspace SITE_CONFIG=/app/config/site.yaml TRANSLATE_MODEL=/app/translate_model
EXPOSE 8080
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8080"]
