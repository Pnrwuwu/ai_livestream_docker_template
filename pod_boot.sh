#!/usr/bin/env bash
# Optional auto-boot script: copy this to /workspace/ops/pod_boot.sh and chmod +x it.
# Runs automatically whenever a pod boots from your custom RunPod Template.
set -euo pipefail

# Wait briefly for /workspace mount if needed
for _ in $(seq 1 30); do
    mountpoint -q /workspace && break
    sleep 1
done

# 1. Restore .env and start OBS + noVNC desktop (takes ~3s because OBS is baked into the image!)
if [[ -f /workspace/ops/start_obs_only.sh ]]; then
    bash /workspace/ops/start_obs_only.sh
fi

echo "[pod_boot] OBS + VNC ready at $(date -Iseconds)"
