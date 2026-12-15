#!/usr/bin/env bash
set -euo pipefail

V2_DIR="$HOME/hikmah-v2"
STORE_DIR="$HOME/hikmahstore"

echo "=================================================================="
echo "  HIKMAH OS — SAFE SELECTIVE GITHUB SYNC (HOME PC -> GITHUB)"
echo "  Allowlist: Markaz v2.0.1 | Snip v1.0.2 | Core Assets v1.0.0 | Clipboard v2.0.0"
echo "=================================================================="

V2_PATHS=(
    "src/markaz/markaz.c"
    "src/markaz/markaz.svg"
    "src/markaz/Makefile"
    "src/hikmah-snip/Makefile"
    "src/hikmah-snip/hikmah-snip.h"
    "src/hikmah-snip/hikmah-snip.svg"
    "src/hikmah-snip/hs_x11.c"
    "src/hikmah-snip/hs_ui.c"
    "src/hikmah-clipboard/Makefile"
    "src/hikmah-clipboard/hikmah-clipboard.h"
    "src/hikmah-clipboard/hc_catalog.h"
    "src/hikmah-clipboard/hc_core.c"
    "src/hikmah-clipboard/hc_ui.c"
    "src/hikmah-clipboard/hikmah-clipboard.svg"
    "overlay/usr/share/icons/hicolor/scalable/apps/markaz.svg"
    "overlay/usr/share/applications/markaz.desktop"
    "overlay/usr/share/applications/hikmah-snip.desktop"
    "overlay/usr/share/applications/hikmah-clipboard.desktop"
    "overlay/etc/xdg/autostart/hikmah-clipboard.desktop"
    "overlay/etc/fonts/conf.d/65-hikmah-emoji-symbols.conf"
    "overlay/usr/share/hikmah/core/protected-packages.list"
    "scripts/install-markaz.sh"
    "scripts/markaz-v201-menu.sh"
    "scripts/snip-p1-core.sh"
    "scripts/snip-p2-overlay.sh"
    "scripts/snip-p3-build.sh"
    "scripts/snip-v101-icons.sh"
    "scripts/snip-v101-fix.sh"
    "scripts/snip-v101-clean.sh"
    "scripts/snip-v102-timer.sh"
    "scripts/core-assets-v100.sh"
    "scripts/clip-p1-core.sh"
    "scripts/clip-p2-ui.sh"
    "scripts/clip-p3-build.sh"
    "scripts/clip-v2-catalog.sh"
    "scripts/clip-v2-ui.sh"
    "scripts/clip-v2-build.sh"
    "scripts/safe-github-sync.sh"
)

STORE_PATHS=(
    "deb/markaz_2.0.1_amd64.deb"
    "deb/hikmah-snip_1.0.2_amd64.deb"
    "deb/hikmah-core-assets_1.0.0_all.deb"
    "deb/hikmah-clipboard_2.0.0_amd64.deb"
    "apps/markaz/src/markaz.c"
    "apps/markaz/src/markaz.svg"
    "apps/hikmah-snip/src/Makefile"
    "apps/hikmah-snip/src/hikmah-snip.h"
    "apps/hikmah-snip/src/hikmah-snip.svg"
    "apps/hikmah-snip/src/hs_x11.c"
    "apps/hikmah-snip/src/hs_ui.c"
    "apps/hikmah-clipboard/src/Makefile"
    "apps/hikmah-clipboard/src/hikmah-clipboard.h"
    "apps/hikmah-clipboard/src/hc_catalog.h"
    "apps/hikmah-clipboard/src/hc_core.c"
    "apps/hikmah-clipboard/src/hc_ui.c"
    "apps/hikmah-clipboard/src/hikmah-clipboard.svg"
    "pool/markaz_2.0.1_amd64.hik"
    "pool/hikmah-snip_1.0.2_amd64.hik"
    "pool/hikmah-clipboard_2.0.0_amd64.hik"
)

sync_repo_selective() {
    local REPO="$1"
    local LABEL="$2"
    shift 2
    local ALLOW=("$@")

    if [ ! -d "$REPO/.git" ]; then
        echo "[SKIP] $LABEL ($REPO) git repo nahi hai."
        return 0
    fi

    echo ""
    echo ">>> [$LABEL] Checking $REPO ..."
    cd "$REPO"

    # 1. Backup ONLY our freshly-built allowlisted files to /tmp before touching git
    local BAK="/tmp/hikmah-safe-bak-${LABEL}-$$"
    rm -rf "$BAK" && mkdir -p "$BAK"
    local EXIST_ALLOW=()
    for rel in "${ALLOW[@]}"; do
        if [ -f "$rel" ]; then
            mkdir -p "$BAK/$(dirname "$rel")"
            cp -a "$rel" "$BAK/$rel"
            EXIST_ALLOW+=("$rel")
        fi
    done
    echo "  [BACKUP] Saved ${#EXIST_ALLOW[@]} fresh allowlisted files to $BAK"

    # 2. Fetch latest origin/main cleanly
    git fetch origin main

    # 3. Unstage & discard any outdated local tracked edits so they NEVER get uploaded
    git reset -q HEAD -- . 2>/dev/null || true
    git checkout -- . 2>/dev/null || true

    # 4. Pull latest GitHub/School-PC commits cleanly
    git pull --rebase origin main

    # 5. Restore ONLY our freshly-built allowlisted files on top of latest origin/main
    if [ "${#EXIST_ALLOW[@]}" -gt 0 ]; then
        for rel in "${EXIST_ALLOW[@]}"; do
            mkdir -p "$(dirname "$rel")"
            cp -a "$BAK/$rel" "$rel"
        done
    fi
    rm -rf "$BAK"

    # 6. Stage ONLY allowlisted files (NO 'git add -A')
    if [ "${#EXIST_ALLOW[@]}" -gt 0 ]; then
        for rel in "${EXIST_ALLOW[@]}"; do
            [ -f "$rel" ] && git add -- "$rel"
        done
    fi

    # Clean superseded older .deb versions ONLY for our 4 updated packages in hikmahstore
    if [ "$LABEL" = "hikmahstore" ]; then
        for oldf in deb/markaz_2.0.0_amd64.deb deb/hikmah-snip_1.0.0_amd64.deb deb/hikmah-snip_1.0.1_amd64.deb deb/hikmah-clipboard_1.0.0_amd64.deb; do
            if git ls-files --error-unmatch "$oldf" >/dev/null 2>&1; then
                git rm -q --ignore-unmatch "$oldf"
                echo "  [CLEAN] Removed superseded old package: $oldf"
            fi
        done
    fi

    echo "  [DIFF] Staged changes for $LABEL:"
    if git diff --cached --quiet; then
        echo "    (Koi naya pending change nahi — saari allowlisted files already synced hain!)"
    else
        git diff --cached --stat
        git commit -m "Selective Home-PC Sync: Markaz v2.0.1, Snip v1.0.2, Core Assets v1.0.0 & Clipboard v2.0.0"
    fi

    # 7. Push cleanly to GitHub
    git push -u origin main
    echo "  [OK] $LABEL pushed! HEAD -> $(git log -1 --oneline)"

    # 8. Audit last 5 commits so you can verify zero outdated apps were overwritten
    echo "  [AUDIT] Last 5 commits & touched files in $LABEL:"
    git log -5 --stat --oneline | head -n 45 | sed 's/^/    /'
}

sync_repo_selective "$V2_DIR"    "hikmah-v2"   "${V2_PATHS[@]}"
sync_repo_selective "$STORE_DIR" "hikmahstore" "${STORE_PATHS[@]}"

echo ""
echo "=================================================================="
echo "  SAFE SELECTIVE GITHUB SYNC COMPLETE!"
echo "  - Sirf 4 naye projects sync hue (Markaz, Snip, Core Assets, Clipboard)"
echo "  - School PC / GitHub ki baaki saari files 100% safe hain!"
echo "=================================================================="
