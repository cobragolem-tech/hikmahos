#!/usr/bin/env bash
# Push clean source/overlay/scripts to GitHub before leaving School PC or Home Laptop
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"
cd "$HOME/hikmah-v2"
MSG="${1:-Update Hikmah OS 2.0 ($(hostname) - $(date '+%Y-%m-%d %H:%M'))}"
git add .gitignore overlay/ src/ scripts/ docs/ 2>/dev/null || git add -A
if git diff --cached --quiet; then
    echo "[Git] Koi naya change nahi hai commit karne ke liye."
else
    git commit -m "$MSG"
fi
if git remote get-url origin >/dev/null 2>&1; then
    git push -u origin main
    echo "[OK] GitHub par push ho gaya!"
else
    echo "[INFO] Abhi 'origin' remote set nahi hai. Ek baar ye chalao:"
    echo "  cd ~/hikmah-v2 && git remote add origin https://github.com/<tumhara-username>/hikmah-os-2.0.git && git push -u origin main"
fi
