#!/usr/bin/env bash
# ==============================================================================
# Hikmah Store Reusable App Publisher (.hik package + catalog.json + GitHub push)
# Usage:
#   store-publish.sh <pkg_id> <display_name> <version> <category> <depends> <description> <stage_dir> [--no-push]
# ==============================================================================
set -euo pipefail

PKG_ID="$1"
DISPLAY_NAME="$2"
VERSION="$3"
CATEGORY="$4"
DEPENDS="$5"
DESCRIPTION="$6"
STAGE_DIR="$7"
NO_PUSH="${8:-}"

STORE_DIR="$HOME/hikmahstore"
APP_DIR="$STORE_DIR/apps/$PKG_ID"
HIK_NAME="${PKG_ID}_${VERSION}_amd64.hik"
HIK_OUT="$STORE_DIR/pool/$HIK_NAME"
TMP_BUILD="/tmp/hik-pkg-${PKG_ID}-$$"

trap 'rm -rf "$TMP_BUILD"' EXIT

mkdir -p "$APP_DIR" "$STORE_DIR/pool" "$TMP_BUILD/DEBIAN"
cp -a "$STAGE_DIR"/. "$TMP_BUILD"/

# Calculate Installed-Size in KB
INST_SIZE="$(du -sk "$TMP_BUILD" | awk '{print $1}')"

cat << EOF > "$TMP_BUILD/DEBIAN/control"
Package: $PKG_ID
Version: $VERSION
Section: $CATEGORY
Priority: optional
Architecture: amd64
Maintainer: Hikmah OS Team <cobragolem-tech@users.noreply.github.com>
Installed-Size: $INST_SIZE
Depends: $DEPENDS
Description: $DISPLAY_NAME — $DESCRIPTION
 Official custom application package built for Hikmah OS 2.0 (Zahida).
EOF

# Post-install hook: refresh desktop & icon caches (auto-repo hook ready for Phase 6)
cat << 'EOF' > "$TMP_BUILD/DEBIAN/postinst"
#!/bin/sh
set -e
update-desktop-database /usr/share/applications 2>/dev/null || true
exit 0
EOF
chmod 755 "$TMP_BUILD/DEBIAN/postinst"

# Build standard Debian-compatible .hik package
dpkg-deb --root-owner-group --build "$TMP_BUILD" "$HIK_OUT" >/dev/null
SHA256="$(sha256sum "$HIK_OUT" | awk '{print $1}')"
SIZE_BYTES="$(stat -c%s "$HIK_OUT")"

# Copy clean app preview icon & metadata into apps/<pkg_id>/
ICON_SRC="$(find "$STAGE_DIR" -name "${PKG_ID}.png" 2>/dev/null | head -n 1 || true)"
ICON_REL=""
if [ -n "$ICON_SRC" ] && [ -f "$ICON_SRC" ]; then
    cp -f "$ICON_SRC" "$APP_DIR/icon.png"
    ICON_REL="apps/$PKG_ID/icon.png"
fi

cat << EOF > "$APP_DIR/app.json"
{
  "id": "$PKG_ID",
  "name": "$DISPLAY_NAME",
  "version": "$VERSION",
  "category": "$CATEGORY",
  "arch": "amd64",
  "description": "$DESCRIPTION",
  "package": "pool/$HIK_NAME",
  "icon": "$ICON_REL",
  "size_bytes": $SIZE_BYTES,
  "sha256": "$SHA256"
}
EOF

# Rebuild master catalog.json & README.md from all apps/*/app.json
python3 - "$STORE_DIR" << 'PY_CAT_EOF'
import glob, json, os, sys
from datetime import datetime, timezone

store = sys.argv[1]
apps = []
for p in sorted(glob.glob(os.path.join(store, "apps", "*", "app.json"))):
    with open(p, "r") as f:
        apps.append(json.load(f))

catalog = {
    "store": "Hikmah Store",
    "os": "Hikmah OS 2.0 (Zahida)",
    "repo": "https://github.com/cobragolem-tech/hikmahstore",
    "updated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "apps": apps,
}
with open(os.path.join(store, "catalog.json"), "w") as f:
    json.dump(catalog, f, indent=2)
    f.write("\n")

lines = [
    "# Hikmah Store",
    "",
    "Official custom app repository for **Hikmah OS 2.0 (Zahida)** (`.hik` packages).",
    "",
    "| App | Package ID | Version | Category | Package File | Size |",
    "| :--- | :--- | :--- | :--- | :--- | :--- |",
]
for a in apps:
    kb = max(1, a.get("size_bytes", 0) // 1024)
    lines.append(f"| **{a['name']}** | `{a['id']}` | `{a['version']}` | {a['category']} | `{a['package']}` | {kb} KB |")
lines.append("")
with open(os.path.join(store, "README.md"), "w") as f:
    f.write("\n".join(lines))
print(f"[OK] Updated catalog.json & README.md ({len(apps)} app(s) in Hikmah Store)")
PY_CAT_EOF

echo "  [OK] Built package: $HIK_OUT ($(ls -lh "$HIK_OUT" | awk '{print $5}'))"

# Commit & push to GitHub
cd "$STORE_DIR"
git branch -M main 2>/dev/null || true
git add apps/ pool/ catalog.json README.md
if git diff --cached --quiet; then
    echo "  [Git] No new changes to commit."
else
    git commit -m "Publish $DISPLAY_NAME ($PKG_ID v$VERSION) to Hikmah Store"
fi

if [ "$NO_PUSH" != "--no-push" ]; then
    echo "  [Git] Pushing to https://github.com/cobragolem-tech/hikmahstore ..."
    if git push -u origin main; then
        echo "  [OK] $DISPLAY_NAME live on GitHub Hikmah Store!"
    else
        echo ""
        echo "  [ACTION NEEDED] GitHub login/token chahiye push ke liye!"
        echo "  Ek baar yeh run karo (GitHub username + Personal Access Token):"
        echo "    cd ~/hikmahstore && git push -u origin main"
    fi
fi
