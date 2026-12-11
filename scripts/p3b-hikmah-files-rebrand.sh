#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 3B Fix (Hikmah Files) + Native Hikmah Neofetch
# ==============================================================================
# Fixes the main.c:57 nested-paren bug + adds built-in Hikmah OS ASCII logo to
# neofetch (exact same way Ubuntu & Kali work — zero user config hacks!):
#   1. Re-enables deb-src safely & compiles 100% UI-rebranded Hikmah Files
#   2. Installs neofetch & patches native "Hikmah"* ASCII logo directly into
#      /usr/local/bin/neofetch (immune to future apt upgrades!)
#   3. Packages Hikmah Files v2.0.1 into ~/hikmahstore
#   4. Repacks ~/hikmah-v2/out/hikmah-v2-root.img (strict chmod 700 preserved)
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-p3b-fix-and-neofetch.sh
#   bash ~/Downloads/hikmah-v2-p3b-fix-and-neofetch.sh
# ==============================================================================

set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

REAL_USER="${SUDO_USER:-$USER}"
REAL_HOME="$(eval echo "~$REAL_USER")"
V2_DIR="$REAL_HOME/hikmah-v2"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_THUNAR_DIR="$V2_DIR/src/hikmah-files"
ROOTFS_DIR="$V2_DIR/rootfs"
OUT_DIR="$V2_DIR/out"
SCRIPTS_DIR="$V2_DIR/scripts"

ROOT_IMG="$OUT_DIR/hikmah-v2-root.img"
BOOT_ISO="$OUT_DIR/hikmah-v2-boot.iso"
MNT_DIR="/tmp/hikmah-v2-p3bfix-mnt-$$"
JOBS="$(nproc)"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/thunar-build" "$ROOTFS_DIR/tmp/hikmah-files-stage" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Hikmah Files Fix + Native Neofetch Logo"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/bin/bash" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Phase 3 workspace nahi mila ($V2_DIR)."
    exit 1
fi

sudo -v

# ---- 1. Save Fixed Patchers in Tracked Source & Scripts Dirs ----
echo "[1/5] Fixed Hikmah Files patcher & native Neofetch logo patcher write kar raha hoon..."
mkdir -p "$SRC_THUNAR_DIR" "$SCRIPTS_DIR"

cat << 'DEEP_PATCH_EOF' > "$SRC_THUNAR_DIR/patch_thunar.py"
#!/usr/bin/env python3
import os, re, sys

src_root = sys.argv[1]
thunar_dir = os.path.join(src_root, "thunar")

def read_file(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()

def write_file(path, data):
    with open(path, "w", encoding="utf-8") as f:
        f.write(data)

def patch_main_c(s):
    # Match full statement including nested _("Thunar") parentheses up to semicolon!
    s = re.sub(r'g_set_application_name\s*\([^;]*\)\s*;',
               'g_set_application_name ("Hikmah Files");', s)
    s = re.sub(r'(g_print\s*\(\s*"%s %s[^"]*"\s*,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    return s

def patch_dialogs_c(s):
    s = re.sub(r'("program-name"\s*,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    s = re.sub(r'("program-name"\s*,\s*)_\(\s*"[^"]*"\s*\)', r'\1"Hikmah Files"', s)
    s = re.sub(r'("logo-icon-name"\s*,\s*)"[^"]*"', r'\1"hikmah-files"', s)
    s = re.sub(r'("website"\s*,\s*)"[^"]*"', r'\1"https://github.com/cobragolem-tech/hikmahstore"', s)
    s = re.sub(
        r'("comments"\s*,\s*)_?\(\s*(?:"[^"]*"\s*)+\)',
        r'\1"Hikmah Files - Official File Manager for Hikmah OS 2.0 (Zahida)\\nBased on Thunar (GPLv2+)"',
        s,
        flags=re.S
    )
    return s

def patch_window_c(s):
    s = re.sub(r'_\(\s*"Thunar"\s*\)', '"Hikmah Files"', s)
    s = re.sub(r'_\(\s*" - Thunar"\s*\)', '" - Hikmah Files"', s)
    s = re.sub(r'_\(\s*"%s - Thunar"\s*\)', '"%s - Hikmah Files"', s)
    s = s.replace('" - Thunar"', '" - Hikmah Files"')
    s = s.replace('"%s - Thunar"', '"%s - Hikmah Files"')
    s = s.replace('"Thunar File Manager"', '"Hikmah Files"')
    s = re.sub(r'(\bgtk_window_set_title\s*\([^;]*?)"Thunar"', r'\1"Hikmah Files"', s)
    s = re.sub(r'(-\s*%s"\s*,\s*[^,]+,\s*)PACKAGE_NAME\b', r'\1"Hikmah Files"', s)
    s = re.sub(r'(g_string_append\s*\([^,]+,\s*)" - Thunar"', r'\1" - Hikmah Files"', s)
    s = re.sub(r'(g_strdup_printf\s*\([^;]*?)"Thunar"', r'\1"Hikmah Files"', s)

    if "hikmah_is_allowed_user_path" not in s:
        if "#include <unistd.h>" not in s:
            s = "#include <unistd.h>\n" + s

        jail_helper = '''
/* ==========================================================================
 * Hikmah OS 2.0 (Zahida) - Bulletproof User-Jail Guard
 * Regular users stay inside /home/<user> (+ mounted removable drives).
 * Root (euid == 0) automatically unlocks full '/' filesystem access.
 * ========================================================================== */
static gboolean
hikmah_is_allowed_user_path (const gchar *path)
{
  const gchar *home;
  gsize        hlen;

  if (geteuid () == 0 || path == NULL)
    return TRUE;

  home = g_get_home_dir ();
  if (home != NULL && home[0] != '\\0')
    {
      hlen = strlen (home);
      if (strcmp (path, home) == 0 ||
          (strncmp (path, home, hlen) == 0 && path[hlen] == '/'))
        return TRUE;
    }

  if (strncmp (path, "/media/", 7) == 0 ||
      strncmp (path, "/run/media/", 11) == 0 ||
      strncmp (path, "/mnt/", 5) == 0)
    return TRUE;

  return FALSE;
}

'''
        m = re.search(
            r'(void\s+thunar_window_set_current_directory\s*\(\s*ThunarWindow\s*\*\s*(\w+)\s*,\s*ThunarFile\s*\*\s*(\w+)\s*\)\s*\{)',
            s
        )
        if m:
            win_var, dir_var = m.group(2), m.group(3)
            fn_start, brace_pos = m.start(), m.end()
            body_slice = s[brace_pos : brace_pos + 1200]
            insert_rel = 0
            for rm in re.finditer(r'^[ \t]*_?thunar_return_if_fail\s*\([^;]*;\s*\n', body_slice, re.M):
                insert_rel = rm.end()

            jail_check = f'''
  /* Hikmah OS 2.0 User-Jail: clamp non-root navigation to user home + removable media */
  if ({dir_var} != NULL && geteuid () != 0)
    {{
      GFile *h_gfile = thunar_file_get_file ({dir_var});
      gchar *h_path  = (h_gfile != NULL) ? g_file_get_path (h_gfile) : NULL;
      if (h_path != NULL && !hikmah_is_allowed_user_path (h_path))
        {{
          GFile      *home_gf = g_file_new_for_path (g_get_home_dir ());
          ThunarFile *home_tf = thunar_file_get (home_gf, NULL);
          g_object_unref (home_gf);
          g_free (h_path);
          if (home_tf != NULL)
            {{
              if (home_tf != {dir_var})
                thunar_window_set_current_directory ({win_var}, home_tf);
              g_object_unref (home_tf);
            }}
          return;
        }}
      g_free (h_path);
    }}
'''
            ins_abs = brace_pos + insert_rel
            s = s[:fn_start] + jail_helper + s[fn_start:ins_abs] + jail_check + s[ins_abs:]
            print("  [OK] User-Jail injected in thunar/thunar-window.c")
    return s

def patch_shortcuts_c(s):
    if "hikmah_hide_root_shortcut" not in s:
        if "#include <unistd.h>" not in s:
            s = "#include <unistd.h>\n" + s
        pat = re.compile(r'([ \t]*)(\w+)\s*=\s*thunar_g_file_new_for_root\s*\(\s*\)\s*;')
        def repl(m):
            ind, var = m.group(1), m.group(2)
            return f"{ind}/* hikmah_hide_root_shortcut */\n{ind}{var} = (geteuid () == 0) ? thunar_g_file_new_for_root () : NULL;"
        s, n = pat.subn(repl, s, count=1)
        if n > 0:
            print("  [OK] Hidden raw '/' shortcut for non-root in thunar-shortcuts-model.c")
    return s

def patch_generic_ui_strings(s):
    def repl_trans(m):
        prefix, inner = m.group(1), m.group(2)
        inner = inner.replace("Thunar File Manager", "Hikmah Files")
        inner = inner.replace("Thunar", "Hikmah Files")
        return f'{prefix}("{inner}")'
    s = re.sub(r'(N?_)\("([^"]*Thunar[^"]*)"\)', repl_trans, s)
    s = s.replace('"org.xfce.thunar"', '"hikmah-files"')
    return s

patched_count = 0
for fname in sorted(os.listdir(thunar_dir)):
    if not fname.endswith(".c"):
        continue
    fpath = os.path.join(thunar_dir, fname)
    old = read_file(fpath)
    new = old
    if fname == "main.c":
        new = patch_main_c(new)
    elif fname == "thunar-dialogs.c":
        new = patch_dialogs_c(new)
    elif fname == "thunar-window.c":
        new = patch_window_c(new)
    elif fname == "thunar-shortcuts-model.c":
        new = patch_shortcuts_c(new)
    new = patch_generic_ui_strings(new)
    if new != old:
        write_file(fpath, new)
        patched_count += 1
        print(f"[PATCH] {fname}")

print(f"[SUMMARY] Patched {patched_count} Thunar source files cleanly!")
DEEP_PATCH_EOF
chmod 755 "$SRC_THUNAR_DIR/patch_thunar.py"

cat << 'NF_PATCH_EOF' > "$SCRIPTS_DIR/patch-neofetch.py"
#!/usr/bin/env python3
import os, re, sys

src_nf = sys.argv[1]
dst_nf = sys.argv[2]

with open(src_nf, "r", encoding="utf-8", errors="replace") as f:
    s = f.read()

hikmah_case = r'''
        "Hikmah"*|"hikmah"*)
            set_colors 6 4 7
            read -rd '' ascii_data <<'EOF'
${c1}       _____         _____
${c1}      /#####\       /#####\
${c1}      |#####|       |#####|
${c1}      |#####|       |#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|   ${c3}*${c1}   |#####|
${c1}      |#####|  ${c3}/#${c1}   |#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|       |#####|
${c1}      |#####|       |#####|
${c1}      \#####/       \#####/
${c2}       H I K M A H   O S 2
EOF
        ;;

'''

if '"Hikmah"*|"hikmah"*)' not in s:
    # Insert right before the "Debian"*) branch inside get_distro_ascii()
    m = re.search(r'^([ \t]*"Debian"\*\))', s, re.M)
    assert m, "Could not locate Debian ASCII block in neofetch!"
    s = s[:m.start()] + hikmah_case + s[m.start():]
    print("[PATCH] Injected native 'Hikmah' ASCII logo block into neofetch!")
else:
    print("[INFO] neofetch already contains native Hikmah ASCII logo.")

os.makedirs(os.path.dirname(dst_nf), exist_ok=True)
with open(dst_nf, "w", encoding="utf-8") as f:
    f.write(s)
os.chmod(dst_nf, 0o755)
NF_PATCH_EOF
chmod 755 "$SCRIPTS_DIR/patch-neofetch.py"

rm -f "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Nemo-ThisPC-Preview.desktop" \
      "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Terminal-Test.desktop"

# ---- 2. Compile Hikmah Files + Install & Patch Native Hikmah Neofetch ----
echo "[2/5] Hikmah Files compile & Neofetch native Hikmah logo patch kar raha hoon ($JOBS threads)..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo rm -rf "$ROOTFS_DIR/tmp/thunar-build" "$ROOTFS_DIR/tmp/hikmah-files-stage"
sudo mkdir -p "$ROOTFS_DIR/tmp/thunar-build"
sudo cp -f "$SRC_THUNAR_DIR/patch_thunar.py" "$ROOTFS_DIR/tmp/thunar-build/patch_thunar.py"
sudo cp -f "$SCRIPTS_DIR/patch-neofetch.py" "$ROOTFS_DIR/tmp/thunar-build/patch-neofetch.py"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e -s "$JOBS" << 'CHROOT_FIX_EOF'
JOBS="$1"
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

# Ensure deb-src exists
if ! grep -q '^deb-src ' /etc/apt/sources.list; then
    echo "deb-src http://deb.debian.org/debian bookworm main" >> /etc/apt/sources.list
fi

apt-get update -qq

# Install neofetch + ensure build deps are present
apt-get install -y --no-install-recommends neofetch

# Patch neofetch directly with native "Hikmah"* ASCII logo into /usr/local/bin/neofetch
# (Priority over /usr/bin/neofetch AND never overwritten by apt upgrade!)
python3 /tmp/thunar-build/patch-neofetch.py /usr/bin/neofetch /usr/local/bin/neofetch
bash -n /usr/local/bin/neofetch

# Clean Nemo remnants if any
apt-get purge -y nemo nemo-data nemo-fileroller 2>/dev/null || true
apt-get autoremove -y --purge -qq || true
rm -f /usr/share/applications/nemo*.desktop \
      /home/admin/Desktop/Nemo-ThisPC-Preview.desktop \
      /home/admin/Desktop/Terminal-Test.desktop

# Fetch Thunar source & apply fixed Hikmah Files patcher
cd /tmp/thunar-build
apt-get source thunar
THUNAR_SRC="$(find /tmp/thunar-build -maxdepth 1 -mindepth 1 -type d -name 'thunar-*' | head -n 1)"
python3 /tmp/thunar-build/patch_thunar.py "$THUNAR_SRC"

echo "  [VERIFY] main.c g_set_application_name line:"
grep -n "g_set_application_name" "$THUNAR_SRC/thunar/main.c"

cd "$THUNAR_SRC"
./configure \
    --prefix=/usr \
    --sysconfdir=/etc \
    --libexecdir=/usr/lib/x86_64-linux-gnu \
    --libdir=/usr/lib/x86_64-linux-gnu \
    --disable-gtk-doc \
    --disable-gtk-doc-html \
    --disable-gtk-doc-pdf \
    --disable-debug

make -j"$JOBS"
make install DESTDIR=/tmp/hikmah-files-stage >/dev/null
strip --strip-unneeded /tmp/hikmah-files-stage/usr/bin/thunar 2>/dev/null || true

# Install REAL binary as /usr/bin/hikmah-files + compatibility symlink /usr/bin/thunar
rm -f /usr/bin/thunar /usr/bin/hikmah-files
cp -a /tmp/hikmah-files-stage/usr/bin/thunar /usr/bin/hikmah-files
chmod 755 /usr/bin/hikmah-files
ln -sf /usr/bin/hikmah-files /usr/bin/thunar
if [ -d /tmp/hikmah-files-stage/usr/lib ]; then
    cp -a /tmp/hikmah-files-stage/usr/lib/. /usr/lib/
fi
ldconfig

rm -f /tmp/hikmah-files-stage/usr/bin/hikmah-files
mv /tmp/hikmah-files-stage/usr/bin/thunar /tmp/hikmah-files-stage/usr/bin/hikmah-files
ln -sf /usr/bin/hikmah-files /tmp/hikmah-files-stage/usr/bin/thunar

for svc in /usr/share/dbus-1/services/org.xfce.FileManager.service /usr/share/dbus-1/services/org.xfce.Thunar.FileManager1.service; do
    if [ -f "$svc" ]; then
        sed -i 's|/usr/bin/Thunar|/usr/bin/hikmah-files|g; s|/usr/bin/thunar|/usr/bin/hikmah-files|g' "$svc"
    fi
done

apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/thunar-build
CHROOT_FIX_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Sync Admin Desktop & Strict chmod 700 Privacy ----
echo "[3/5] /home/admin permissions (chmod 700) & desktop database update kar raha hoon..."
sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_SYNC_EOF'
rm -f /home/admin/Desktop/Nemo-ThisPC-Preview.desktop /home/admin/Desktop/Terminal-Test.desktop
chown -R admin:admin /home/admin
chmod 700 /home/admin
update-desktop-database /usr/share/applications 2>/dev/null || true
CHROOT_SYNC_EOF

# ---- 4. Update hikmah-files v2.0.1 in ~/hikmahstore ----
echo "[4/5] Rebranded Hikmah Files v2.0.1 ko ~/hikmahstore mein package kar raha hoon..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$ROOTFS_DIR/tmp/hikmah-files-stage" ]; then
    STAGE_HF="/tmp/stage-hikmah-files-fix-$$"
    rm -rf "$STAGE_HF"
    mkdir -p "$STAGE_HF/usr/bin" \
             "$STAGE_HF/usr/share/applications" \
             "$STAGE_HF/usr/share/hikmah/icons" \
             "$STAGE_HF/usr/share/pixmaps" \
             "$STAGE_HF/usr/share/xfce4/helpers"
    sudo cp -a "$ROOTFS_DIR/tmp/hikmah-files-stage/usr/bin/hikmah-files" "$STAGE_HF/usr/bin/hikmah-files"
    ln -sf /usr/bin/hikmah-files "$STAGE_HF/usr/bin/thunar"
    if [ -d "$ROOTFS_DIR/tmp/hikmah-files-stage/usr/lib" ]; then
        mkdir -p "$STAGE_HF/usr/lib"
        sudo cp -a "$ROOTFS_DIR/tmp/hikmah-files-stage/usr/lib/." "$STAGE_HF/usr/lib/"
    fi
    cp -f "$OVERLAY_DIR/usr/share/applications/thunar.desktop" "$STAGE_HF/usr/share/applications/"
    cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-files.png" "$STAGE_HF/usr/share/hikmah/icons/"
    cp -f "$OVERLAY_DIR/usr/share/pixmaps/hikmah-files.png" "$STAGE_HF/usr/share/pixmaps/"
    cp -f "$OVERLAY_DIR/usr/share/xfce4/helpers/hikmah-files.desktop" "$STAGE_HF/usr/share/xfce4/helpers/"
    sudo chown -R "$REAL_USER:$REAL_USER" "$STAGE_HF"

    bash "$SCRIPTS_DIR/store-publish.sh" \
        "hikmah-files" \
        "Hikmah Files" \
        "2.0.1" \
        "System" \
        "thunar-data, gvfs, libgtk-3-0" \
        "Fully rebranded Hikmah Files Manager with User-Jail privacy and This PC view" \
        "$STAGE_HF" \
        --no-push
    rm -rf "$STAGE_HF"
fi
sudo rm -rf "$ROOTFS_DIR/tmp/hikmah-files-stage"

# ---- 5. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[5/5] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p3b-hikmah-files-rebrand.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p3b-hikmah-files-rebrand.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_THUNAR_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 3B COMPLETE! 100% Hikmah Files + Native Hikmah Neofetch."
echo "=================================================================="
echo "  Test CLI  : 'neofetch' (Hikmah OS logo!) & 'hikmah-files'"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Push Store: cd ~/hikmahstore && git push -u origin main"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 3 Locked: Hikmah Files + Neofetch\""
echo "  Next      : Phase 4 (Hikmah Panel + 3-Theme Start Menu)"
echo "=================================================================="
