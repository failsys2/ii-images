FROM python:3.10-slim

RUN apt-get update && apt-get install -y \
    git \
    curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN git clone https://github.com/comfyanonymous/ComfyUI.git .

RUN pip3 install --no-cache-dir torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cpu
RUN pip3 install --no-cache-dir -r requirements.txt

# Сразу вшиваем менеджер, чтобы внутри веб-интерфейса появились кнопки скачивания моделей
RUN git clone https://github.com/ltdrdata/ComfyUI-Manager.git custom_nodes/ComfyUI-Manager
RUN pip3 install --no-cache-dir -r custom_nodes/ComfyUI-Manager/requirements.txt
RUN pip3 install --no-cache-dir 'gguf>=0.13.0' sentencepiece protobuf

RUN echo "print('[PATCH] torchaudio disabled successfully')" > /app/comfy/ldm/lightricks/vae/audio_vae.py

EXPOSE 8188

ENTRYPOINT ["python3", "main.py", "--listen", "0.0.0.0", "--port", "8188", "--cpu"]

