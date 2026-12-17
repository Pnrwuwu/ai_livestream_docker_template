# syntax=docker/dockerfile:1
# Custom RunPod GPU Template for Dr.PONG AI Livestream
# Pre-bakes OBS Studio 32.2.2, XFCE/VNC/noVNC, Mesa Zink, ffmpeg, tmux, uv,
# Python pipeline venv, and llama.cpp CUDA 12.8 runtime so fresh pods boot in seconds.
# Model weights, code, .env, and sessions stay on your /workspace Network Volume.

FROM runpod/pytorch:1.0.2-cu1281-torch280-ubuntu2404

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive \
    CUDA_HOME=/usr/local/cuda-12.8 \
    UV_UNMANAGED_INSTALL=/root/.config/ai-livestream/bin \
    UV_NO_CACHE=1 \
    PIP_NO_CACHE_DIR=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# 1. Install OBS Studio 32.2.2 + XFCE + TigerVNC + noVNC + Mesa Zink + tmux + ffmpeg
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl ffmpeg git tmux \
       xfce4 xfce4-terminal dbus-x11 \
       tigervnc-standalone-server tigervnc-tools novnc websockify \
       libgl1-mesa-dri libglx-mesa0 mesa-vulkan-drivers \
    && curl -fsSLo /tmp/obs.deb \
       "https://github.com/obsproject/obs-studio/releases/download/32.2.2/OBS-Studio-32.2.2-Ubuntu-24.04-x86_64.deb" \
    && printf '%s  %s\n' b6557ca2059287210332accc94c267094050489cffffc5c832e746e3a418dab0 /tmp/obs.deb | sha256sum --check - \
    && apt-get install -y --no-install-recommends /tmp/obs.deb \
    && rm -f /tmp/obs.deb \
    && rm -rf /var/lib/apt/lists/*

# 2. Install uv + pre-build the pipeline Python venv at /root/.config/ai-livestream/venv
RUN install -d -m 700 /root/.config/ai-livestream \
    && curl -fsSL --retry 3 https://astral.sh/uv/install.sh | sh \
    && export PATH="/root/.config/ai-livestream/bin:$PATH" \
    && uv venv /root/.config/ai-livestream/venv \
    && uv pip install --python /root/.config/ai-livestream/venv/bin/python \
       cryptography requests python-dotenv google-genai google-auth Pillow obsws-python \
       'fastapi>=0.115,<1' uvicorn

# 3. Pre-install llama.cpp CUDA 12.8 runtime (b12870) used for Qwen comment replies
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

# 4. Pre-seed default OBS Studio settings (skip First-Run wizard, disable GUI preview & browser HW accel)
RUN mkdir -p /root/.config/obs-studio \
    && printf '[General]\nFirstRun=true\n\n[BasicWindow]\nPreviewEnabled=false\n' > /root/.config/obs-studio/user.ini \
    && printf '[General]\nBrowserHWAccel=false\n' > /root/.config/obs-studio/global.ini

# 5. Wrapper entrypoint: triggers optional /workspace/ops/pod_boot.sh then delegates to RunPod's /start.sh
COPY drpong-entrypoint.sh /usr/local/bin/drpong-entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/drpong-entrypoint.sh && chmod +x /usr/local/bin/drpong-entrypoint.sh

EXPOSE 22 6080 8765 8888
CMD ["/usr/local/bin/drpong-entrypoint.sh"]
