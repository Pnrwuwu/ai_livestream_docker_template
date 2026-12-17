# Dr.PONG AI Livestream — Custom RunPod Docker Template

Pre-bakes OBS Studio 32.2.2, XFCE + TigerVNC + noVNC + Mesa Zink, `ffmpeg`, `tmux`, `uv`, the pipeline Python venv (`/root/.config/ai-livestream/venv`), and the `llama.cpp` CUDA 12.8 runtime (`b12870`) on top of RunPod's official PyTorch 2.8 + CUDA 12.8 + Ubuntu 24.04 image.

All secrets (`.env`), model weights, and sessions stay on your `/workspace` Network Volume.

## 1. Push to GitHub (builds & publishes to `ghcr.io` automatically)

1. Create a new empty GitHub repo (e.g., `drpong-runpod-template`).
2. Push this folder:
   ```powershell
   cd C:\Users\THSP10989\Desktop\drpong-runpod-template
   git init -b main
   git add .
   git commit -m "Initial RunPod template image"
   git remote add origin https://github.com/<YOUR_GITHUB_USER>/drpong-runpod-template.git
   git push -u origin main
   ```
3. Open the **Actions** tab on GitHub and watch **Build and Push RunPod Image to GHCR** finish (~4–6 min first time).
4. **Make the package accessible to RunPod:**
   - Either make the GHCR package **Public** (safe — zero secrets/models are inside the image):
     GitHub repo → **Packages** (right sidebar) → click `drpong-runpod-template` → **Package settings** → **Change visibility → Public**.
   - Or keep it Private and add a GitHub PAT (`read:packages`) under **RunPod → Settings → Container Registry Credentials**.

## 2. Create the Template in RunPod

Go to **RunPod Console → Templates → New Template**:
- **Template Name:** `DrPONG AI Livestream`
- **Container Image:** `ghcr.io/<your_github_user>/drpong-runpod-template:latest` *(all lowercase!)*
- **Container Disk:** `30 GB`
- **Volume Disk:** `0 GB` *(you will attach Network Volume `e06zcm9xfh` at deploy time)*
- **Volume Mount Path:** `/workspace`
- **Expose HTTP Ports:** `8888, 6080, 8765`
- **Expose TCP Ports:** `22`
- **Start Jupyter Notebook:** checked (optional)

Save and copy your **Template ID**!

## 3. Test Deploy

1. Go to **Pods → Deploy** → attach Network Volume **`e06zcm9xfh` (EU-RO-1)** → select template **`DrPONG AI Livestream`** → deploy GPU pod.
2. SSH in and run `bash /workspace/ops/start_obs_only.sh` — OBS + noVNC starts in **~3 seconds** instead of 3.5 minutes!
3. *(Optional)* Copy `pod_boot.sh` to `/workspace/ops/pod_boot.sh` and `chmod +x /workspace/ops/pod_boot.sh` on your Network Volume so OBS auto-starts on every future pod boot without touching Docker again.
