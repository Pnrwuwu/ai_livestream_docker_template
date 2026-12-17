#!/usr/bin/env bash
set -euo pipefail

# Optional boot hook stored on your /workspace Network Volume.
# Edit /workspace/ops/pod_boot.sh anytime without rebuilding this Docker image!
if [[ -x /workspace/ops/pod_boot.sh ]]; then
    nohup /workspace/ops/pod_boot.sh >/root/pod_boot.log 2>&1 &
fi

# Delegate to RunPod's native /start.sh (starts SSH with PUBLIC_KEY, JupyterLab, web terminal)
if [[ -x /start.sh ]]; then
    exec /start.sh
fi

exec sleep infinity
