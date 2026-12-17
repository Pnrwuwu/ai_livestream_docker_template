# syntax=docker/dockerfile:1
# Custom RunPod GPU Template v2 for Dr.PONG AI Livestream
# Pre-bakes:
#   - OBS Studio 32.2.2 + XFCE/VNC/noVNC + Mesa Zink + ffmpeg + tmux + uv
#   - Pipeline Python venv (/root/.config/ai-livestream/venv)
#   - Qwen llama.cpp CUDA 12.8 runtime (/root/.config/ai-livestream/llama-b12870)
#   - Avatar API venv (/opt/avatar-venvs/api)
#   - FireRedTTS3 venv (/opt/avatar-venvs/tts) with cu128 PyTorch + SDPA bf16 source
#   - LatentSync 1.5 Turbo venv (/opt/latentsync-venv) with cu128 PyTorch + TensorRT 11.5
# Model weights, code, .env, and sessions stay on your /workspace Network Volume.

FROM runpod/pytorch:1.0.2-cu1281-torch280-ubuntu2404

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    UV_UNMANAGED_INSTALL=/usr/local/bin \
    UV_PYTHON_INSTALL_DIR=/opt/uv-python \
    UV_NO_CACHE=1 \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# 1. Install OBS Studio 32.2.2 + XFCE + TigerVNC + noVNC + Mesa Zink + tmux + ffmpeg
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       build-essential ca-certificates curl ffmpeg git tmux \
       xfce4 xfce4-terminal dbus-x11 \
       tigervnc-standalone-server tigervnc-tools novnc websockify \
       libgl1-mesa-dri libglx-mesa0 mesa-vulkan-drivers \
    && curl -fsSLo /tmp/obs.deb \
       "https://github.com/obsproject/obs-studio/releases/download/32.2.2/OBS-Studio-32.2.2-Ubuntu-24.04-x86_64.deb" \
    && printf '%s  %s\n' b6557ca2059287210332accc94c267094050489cffffc5c832e746e3a418dab0 /tmp/obs.deb | sha256sum --check - \
    && apt-get install -y --no-install-recommends /tmp/obs.deb \
    && rm -f /tmp/obs.deb \
    && rm -rf /var/lib/apt/lists/*

# 2. Install uv globally + pre-build pipeline venv (/root/.config/ai-livestream/venv)
RUN install -d -m 700 /root/.config/ai-livestream /root/.config/ai-livestream/bin \
    && curl -fsSL --retry 3 https://astral.sh/uv/install.sh | sh \
    && ln -sf /usr/local/bin/uv /root/.config/ai-livestream/bin/uv \
    && uv venv /root/.config/ai-livestream/venv \
    && uv pip install --python /root/.config/ai-livestream/venv/bin/python \
       cryptography requests python-dotenv google-genai google-auth Pillow obsws-python \
       'fastapi>=0.115,<1' uvicorn \
    && rm -rf /root/.cache /tmp/*

# 3. Pre-install llama.cpp CUDA 12.8 runtime (b12870) for Qwen comment replies
RUN set -euo pipefail \
    && release=b12870 \
    && runtime="/root/.config/ai-livestream/llama-${release}" \
    && mkdir -p "$runtime" /tmp/llama-dl \
    && curl -fsSL --retry 3 -o /tmp/llama-dl/llama.tar.gz \
       "https://github.com/ggml-org/llama.cpp/releases/download/${release}/llama-${release}-bin-ubuntu-cuda-12.8-x64.tar.gz" \
    && printf '%s  %s\n' 0253a7b54ab47b7e81700cc33a148c445cb99601f4d3ccd3c69018ca0a84fac8 /tmp/llama-dl/llama.tar.gz | sha256sum --check - \
    && tar -xzf /tmp/llama-dl/llama.tar.gz -C "$runtime" --strip-components=1 \
    && curl -fsSL --retry 3 -o /tmp/llama-dl/cudart.tar.gz \
       "https://github.com/ggml-org/llama.cpp/releases/download/${release}/cudart-llama-${release}-bin-ubuntu-cuda-12.8-x64.tar.gz" \
    && printf '%s  %s\n' 4fb3bf7d0137fc728d6b40060023fee5745cb0be64e78e916da0fc27c6a0de42 /tmp/llama-dl/cudart.tar.gz | sha256sum --check - \
    && tar -xzf /tmp/llama-dl/cudart.tar.gz -C "$runtime" --strip-components=1 \
    && rm -rf /tmp/llama-dl \
    && test -x "$runtime/llama-server" \
    && test -s "$runtime/libcublas.so.12"

# 4. Pre-build Avatar API venv (/opt/avatar-venvs/api) & FireRedTTS3 venv (/opt/avatar-venvs/tts)
COPY voice_service_setup.py /tmp/voice_service_setup.py
RUN mkdir -p /opt/avatar-venvs \
    && uv venv --managed-python --allow-existing --python 3.11 /opt/avatar-venvs/api \
    && uv pip install --python /opt/avatar-venvs/api/bin/python \
       'fastapi>=0.115,<1' 'uvicorn>=0.34,<1' 'python-dotenv>=1,<2' \
    && AVATAR_TTS_ENVIRONMENT=/opt/avatar-venvs/tts AVATAR_TTS_CUDA_INDEX=cu128 \
       /opt/avatar-venvs/api/bin/python /tmp/voice_service_setup.py --dependencies-only \
    && rm -rf /tmp/voice_service_setup.py /root/.cache /tmp/*

# 5. Pre-build LatentSync 1.5 Turbo venv (/opt/latentsync-venv) with CUDA 12.8 PyTorch + TensorRT 11.5
RUN uv venv --managed-python --allow-existing --python 3.10 /opt/latentsync-venv \
    && uv pip install --python /opt/latentsync-venv/bin/python \
       torch==2.8.0 torchvision==0.23.0 torchaudio==2.8.0 \
       --index-url https://download.pytorch.org/whl/cu128 \
    && uv pip install --python /opt/latentsync-venv/bin/python \
       diffusers==0.32.2 transformers==4.48.0 accelerate==0.28.0 omegaconf einops kornia==0.7.3 \
       opencv-python-headless mediapipe==0.10.21 insightface==0.7.3 onnxruntime-gpu==1.21.0 \
       tensorrt==11.5.0.63 onnx onnxconverter-common nvidia-modelopt python-dotenv soundfile \
       librosa ffmpeg-python av imageio imageio-ffmpeg DeepCache huggingface_hub decord scenedetect \
    && rm -rf /root/.cache /tmp/*

# 6. Pre-seed default OBS Studio settings (skip First-Run wizard, disable GUI preview & browser HW accel)
RUN mkdir -p /root/.config/obs-studio \
    && printf '[General]\nFirstRun=true\n\n[BasicWindow]\nPreviewEnabled=false\n' > /root/.config/obs-studio/user.ini \
    && printf '[General]\nBrowserHWAccel=false\n' > /root/.config/obs-studio/global.ini

# 7. Wrapper entrypoint: triggers optional /workspace/ops/pod_boot.sh then delegates to RunPod's /start.sh
COPY drpong-entrypoint.sh /usr/local/bin/drpong-entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/drpong-entrypoint.sh && chmod +x /usr/local/bin/drpong-entrypoint.sh

EXPOSE 22 6080 8765 8888
CMD ["/usr/local/bin/drpong-entrypoint.sh"]
