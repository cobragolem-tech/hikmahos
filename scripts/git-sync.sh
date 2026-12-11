#!/usr/bin/env bash
# Pull latest changes from GitHub when switching between School PC and Home Laptop
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"
cd "$HOME/hikmah-v2"
if ! git remote get-url origin >/dev/null 2>&1; then
    echo "[ERROR] GitHub remote 'origin' set nahi hai!"
    exit 1
fi
git pull --rebase origin main
echo "[OK] Latest code pull ho gaya! Ab build script run karke local image update kar lo."
