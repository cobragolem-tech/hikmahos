#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"
TAG="v2.0-snapshot-$(date +%Y%m%d-%H%M)"

echo "=== 1. Check .gitignore (GitHub 100MB file limit protection) ==="
if [ -d "$V2_DIR/.git" ]; then
    touch "$V2_DIR/.gitignore"
    for pat in "rootfs/" "*.iso" "*.img" "*.qcow2" "*.squashfs" "out/iso/" "out/img/"; do
        grep -qxF "$pat" "$V2_DIR/.gitignore" || echo "$pat" >> "$V2_DIR/.gitignore"
    done
fi

echo "=== 2. Push hikmahstore & hikmah-v2 (Task Manager + Gallery + Taskbar + All .deb/.hik) ==="
for REPO in "$STORE_DIR" "$V2_DIR"; do
    if [ -d "$REPO/.git" ]; then
        cd "$REPO"
        while IFS= read -r bigf; do
            [ -n "$bigf" ] && git rm --cached -f "$bigf" 2>/dev/null || true
        done < <(find . -maxdepth 4 -not -path './.git/*' -type f -size +95M 2>/dev/null)

        git add -A
        git diff --cached --quiet || git commit -m "EOD Sync $(date '+%Y-%m-%d %H:%M'): Task Manager v1.0.2, Gallery v1.3.3, Taskbar v2.9.1 & OS Updates"
        git pull --rebase origin main || true
        git push -u origin main
        echo "  [OK] $(basename "$REPO") -> $(git log -1 --oneline)"
    fi
done

echo ""
echo "=== 3. Locate Latest Hikmah OS .iso / .img Files ==="
mapfile -t IMAGES < <(find "$V2_DIR" "$HOME" -maxdepth 3 -type f \( -name "*hikmah*.iso" -o -name "*hikmah*.img" -o -name "*.iso" -o -name "*.img" \) ! -path "*/rootfs/*" 2>/dev/null | sort -u)

if [ ${#IMAGES[@]} -eq 0 ]; then
    echo "  [INFO] Koi .iso ya .img file nahi mili. Pehle apni ISO/IMG build script run karo agar fresh image chahiye."
else
    echo "  Mili hui OS images:"
    for img in "${IMAGES[@]}"; do
        ls -lh "$img"
    done

    echo ""
    echo "=== 4. Upload .iso / .img to GitHub Releases (2GB Limit, FREE) ==="
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
        cd "$V2_DIR"
        echo "  GitHub Release create & upload ho raha hai ($TAG)..."
        gh release create "$TAG" "${IMAGES[@]}" \
            --title "Hikmah OS 2.0 Snapshot ($TAG)" \
            --notes "Bootable Hikmah OS 2.0 ISO/IMG snapshot with Task Manager v1.0.2, Gallery v1.3.3, Taskbar v2.9.1, Settings v2.1.4."
        echo "  [OK] Release live on GitHub! Ghar par seedha Releases tab se download kar lena."
    else
        echo "  [NOTE] GitHub CLI ('gh') login nahi hai (normal git push 100MB+ .iso/.img reject karta hai)."
        echo "  1-time setup:"
        echo "    sudo apt install -y gh && gh auth login"
        echo "  Phir direct upload command:"
        echo "    cd ~/hikmah-v2 && gh release create $TAG ${IMAGES[*]} --title \"Hikmah OS 2.0 ($TAG)\""
        echo "  Ya browser mein hikmah-v2 repo -> Releases -> 'Draft a new release' mein drag & drop kar do."
    fi
fi
