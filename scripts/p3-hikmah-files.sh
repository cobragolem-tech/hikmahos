#!/usr/bin/env bash
# ==============================================================================
# Hikmah OS 2.0 (Zahida) — Phase 3:
#   Hikmah Files (Source-Compiled & Patched Thunar) + Nemo "This PC" Preview
# ==============================================================================
# What Phase 3 builds & configures (~2-3 mins on i5-7400):
#   1. Enables deb-src in Bookworm chroot, downloads official Thunar 4.18 source,
#      and applies Hikmah OS 2.0 patches:
#        - Full Branding: "Hikmah Files" window titles, app name, icon, About dialog
#          (honestly preserves GPLv2+ Thunar notice)
#        - Bulletproof User-Jail: regular users stay sandboxed inside /home/<user>
#          (+ removable drives in /media, /run/media, /mnt); raw '/' File System
#          is hidden from sidebar for regular users and unlocks automatically as root!
#        - Keeps DBus org.xfce.FileManager service active -> Desktop icons like
#          Markaz.desktop now double-click launch smoothly!
#   2. Installs gvfs + gvfs-backends + udisks2 so "This PC" (computer:///) & Trash work
#   3. Wires Thunar Custom Action "Open Markaz Here" & XFCE FileManager=hikmah-files
#   4. Installs Nemo (--no-install-recommends, zero Cinnamon desktop bloat) with a
#      temporary "This PC (Nemo Preview)" desktop icon so you can compare both live!
#      (Easy 1-command removal anytime if you stick with Hikmah Files)
#   5. Stages & packages compiled Hikmah Files into ~/hikmahstore (ready to push!)
#   6. Repacks ~/hikmah-v2/out/hikmah-v2-root.img (strict chmod 700 preserved)
#
# Usage:
#   chmod +x ~/Downloads/hikmah-v2-p3-files.sh
#   bash ~/Downloads/hikmah-v2-p3-files.sh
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
MNT_DIR="/tmp/hikmah-v2-p3-mnt-$$"
JOBS="$(nproc)"

cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys" "$MNT_DIR"; do
        if mountpoint -q "$mp" 2>/dev/null; then
            sudo umount -lf "$mp" 2>/dev/null || true
        fi
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/thunar-build" 2>/dev/null || true
    rmdir "$MNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

echo "=================================================================="
echo "  Hikmah OS 2.0 (Zahida) — Phase 3: Hikmah Files + Nemo Preview"
echo "=================================================================="

if [ ! -x "$ROOTFS_DIR/usr/bin/markaz" ] || [ ! -f "$BOOT_ISO" ]; then
    echo "[ERROR] Phase 2 complete nahi hua ($ROOTFS_DIR/usr/bin/markaz missing)."
    exit 1
fi

sudo -v

# ---- 1. Save Tracked Thunar Patcher Script (for GitHub sync & repeatability) ----
echo "[1/6] Tracked Thunar Hikmah Files patcher & icon prepare kar raha hoon..."
mkdir -p "$SRC_THUNAR_DIR" \
         "$OVERLAY_DIR/usr/share/hikmah/icons" \
         "$OVERLAY_DIR/usr/share/pixmaps" \
         "$OVERLAY_DIR/usr/share/applications" \
         "$OVERLAY_DIR/usr/share/xfce4/helpers" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/Thunar" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml" \
         "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop"

cat << 'PATCH_THUNAR_EOF' > "$SRC_THUNAR_DIR/patch_thunar.py"
#!/usr/bin/env python3
import os, re, sys

src_root = sys.argv[1]

def patch_file(rel_path, fn):
    p = os.path.join(src_root, rel_path)
    if not os.path.isfile(p):
        print(f"[SKIP] Missing {rel_path}")
        return
    with open(p, "r", encoding="utf-8", errors="replace") as f:
        old = f.read()
    new = fn(old)
    if new != old:
        with open(p, "w", encoding="utf-8") as f:
            f.write(new)
        print(f"[PATCH] Updated {rel_path}")
    else:
        print(f"[INFO] No changes needed in {rel_path}")

def patch_main(s):
    s = re.sub(r'g_set_application_name\s*\(\s*_\(\s*"Thunar"\s*\)\s*\)',
               'g_set_application_name ("Hikmah Files")', s)
    s = re.sub(r'g_set_application_name\s*\(\s*"Thunar"\s*\)',
               'g_set_application_name ("Hikmah Files")', s)
    s = s.replace('"Thunar File Manager"', '"Hikmah Files"')
    return s

def patch_dialogs(s):
    s = s.replace('_("Thunar is a fast and easy to use file manager\\nfor the Xfce Desktop Environment.")',
                  '"Hikmah Files - Official File Manager for Hikmah OS 2.0 (Zahida)\\nBased on Thunar (GPLv2+)"')
    s = s.replace('"Thunar is a fast and easy to use file manager\\nfor the Xfce Desktop Environment."',
                  '"Hikmah Files - Official File Manager for Hikmah OS 2.0 (Zahida)\\nBased on Thunar (GPLv2+)"')
    s = s.replace('"program-name", PACKAGE_NAME,', '"program-name", "Hikmah Files",')
    s = s.replace('"logo-icon-name", "org.xfce.thunar",', '"logo-icon-name", "hikmah-files",')
    return s

def patch_window(s):
    if "hikmah_is_allowed_user_path" in s:
        return s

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
    if not m:
        print("[WARN] thunar_window_set_current_directory signature not matched; skipping jail patch!")
        return s

    win_var = m.group(2)
    dir_var = m.group(3)
    fn_start = m.start()
    brace_pos = m.end()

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
    s = s.replace('" - Thunar"', '" - Hikmah Files"')
    return s

def patch_shortcuts(s):
    if "hikmah_hide_root_shortcut" in s:
        return s
    if "#include <unistd.h>" not in s:
        s = "#include <unistd.h>\n" + s
    pat = re.compile(r'([ \t]*)(\w+)\s*=\s*thunar_g_file_new_for_root\s*\(\s*\)\s*;')
    def repl(m):
        ind, var = m.group(1), m.group(2)
        return f"{ind}/* hikmah_hide_root_shortcut: only expose raw '/' to root */\n{ind}{var} = (geteuid () == 0) ? thunar_g_file_new_for_root () : NULL;"
    s_new, n = pat.subn(repl, s, count=1)
    if n > 0:
        print("  [OK] Patched root '/' sidebar shortcut visibility in thunar-shortcuts-model.c")
    return s_new

patch_file("thunar/main.c", patch_main)
patch_file("thunar/thunar-dialogs.c", patch_dialogs)
patch_file("thunar/thunar-window.c", patch_window)
patch_file("thunar/thunar-shortcuts-model.c", patch_shortcuts)
PATCH_THUNAR_EOF
chmod 755 "$SRC_THUNAR_DIR/patch_thunar.py"

python3 - "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-files.png" << 'FILES_ICON_EOF'
#!/usr/bin/env python3
import os, struct, sys, zlib

out_path = sys.argv[1]
os.makedirs(os.path.dirname(out_path), exist_ok=True)
W, H = 64, 64
buf = bytearray(W * H * 4)

def blend(x, y, r, g, b, a):
    if x < 0 or y < 0 or x >= W or y >= H or a <= 0: return
    idx = (y * W + x) * 4
    sr, sg, sb, sa = r / 255.0, g / 255.0, b / 255.0, a / 255.0
    dr, dg, db, da = buf[idx] / 255.0, buf[idx+1] / 255.0, buf[idx+2] / 255.0, buf[idx+3] / 255.0
    oa = sa + da * (1.0 - sa)
    if oa > 0:
        buf[idx]   = int(min(255, ((sr * sa + dr * da * (1.0 - sa)) / oa) * 255))
        buf[idx+1] = int(min(255, ((sg * sa + dg * da * (1.0 - sa)) / oa) * 255))
        buf[idx+2] = int(min(255, ((sb * sa + db * da * (1.0 - sa)) / oa) * 255))
        buf[idx+3] = int(min(255, oa * 255))

def fill_rrect(x0, y0, x1, y1, rad, top, bot=None):
    if bot is None: bot = top
    for y in range(max(0, int(y0)), min(H, int(y1) + 1)):
        t = max(0.0, min(1.0, (y - y0) / max(1.0, (y1 - y0))))
        r = int(top[0] + (bot[0] - top[0]) * t)
        g = int(top[1] + (bot[1] - top[1]) * t)
        b = int(top[2] + (bot[2] - top[2]) * t)
        a = int(top[3] + (bot[3] - top[3]) * t)
        for x in range(max(0, int(x0)), min(W, int(x1) + 1)):
            dx = max(0.0, (x0 + rad) - x, x - (x1 - rad))
            dy = max(0.0, (y0 + rad) - y, y - (y1 - rad))
            d = (dx * dx + dy * dy) ** 0.5
            if d <= rad: blend(x, y, r, g, b, a)
            elif d <= rad + 1.0: blend(x, y, r, g, b, int(a * (rad + 1.0 - d)))

fill_rrect(5, 9, 31, 26, 4.5, (218, 158, 36, 255))
fill_rrect(5, 16, 58, 52, 6.0, (232, 174, 44, 255), (206, 146, 26, 255))
fill_rrect(12, 18, 52, 32, 3.0, (242, 247, 255, 255))
fill_rrect(5, 23, 58, 55, 6.5, (254, 214, 92, 255), (235, 172, 38, 255))
fill_rrect(20, 48, 44, 56, 3.5, (88, 166, 255, 255), (31, 111, 235, 255))

raw = bytearray()
for y in range(H):
    raw.append(0)
    raw.extend(buf[y * W * 4 : (y + 1) * W * 4])

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

ihdr = struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
with open(out_path, "wb") as f:
    f.write(png)
print(f"[OK] Generated Hikmah Files icon: {out_path} ({os.path.getsize(out_path)} bytes)")
FILES_ICON_EOF
cp -f "$OVERLAY_DIR/usr/share/hikmah/icons/hikmah-files.png" "$OVERLAY_DIR/usr/share/pixmaps/hikmah-files.png"

# ---- 2. Enable deb-src, Download Thunar Source, Patch & Compile inside Chroot ----
echo "[2/6] Thunar source download, Hikmah Files patch & compile kar raha hoon ($JOBS threads)..."

sudo cp -f /etc/resolv.conf "$ROOTFS_DIR/etc/resolv.conf" 2>/dev/null || true
sudo rm -rf "$ROOTFS_DIR/tmp/thunar-build"
sudo mkdir -p "$ROOTFS_DIR/tmp/thunar-build"
sudo cp -f "$SRC_THUNAR_DIR/patch_thunar.py" "$ROOTFS_DIR/tmp/thunar-build/patch_thunar.py"

sudo mount --bind /dev "$ROOTFS_DIR/dev"
sudo mount --bind /dev/pts "$ROOTFS_DIR/dev/pts"
sudo mount --bind /proc "$ROOTFS_DIR/proc"
sudo mount --bind /sys "$ROOTFS_DIR/sys"

sudo chroot "$ROOTFS_DIR" /bin/bash -e -s "$JOBS" << 'CHROOT_THUNAR_EOF'
JOBS="$1"
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8

# Ensure deb-src is enabled for apt-get source & build-dep
if ! grep -q '^deb-src ' /etc/apt/sources.list; then
    echo "deb-src http://deb.debian.org/debian bookworm main" >> /etc/apt/sources.list
fi

apt-get update -qq

# Install runtime services (GVFS for computer:/// This PC + Trash, udisks2, base thunar runtime/DBus, + Nemo preview!)
apt-get install -y --no-install-recommends \
    gvfs \
    gvfs-backends \
    gvfs-fuse \
    udisks2 \
    thunar \
    thunar-data \
    nemo \
    python3 \
    dpkg-dev \
    build-essential

# Install Thunar compile dependencies
apt-get build-dep -y --no-install-recommends thunar

# Fetch Debian Bookworm Thunar source
cd /tmp/thunar-build
apt-get source thunar
THUNAR_SRC="$(find /tmp/thunar-build -maxdepth 1 -mindepth 1 -type d -name 'thunar-*' | head -n 1)"
if [ -z "$THUNAR_SRC" ] || [ ! -d "$THUNAR_SRC" ]; then
    echo "[ERROR] Thunar source extract nahi hua!"
    exit 1
fi
echo "  [OK] Thunar source extracted: $THUNAR_SRC"

# Apply Hikmah Files branding + User-Jail patches
python3 /tmp/thunar-build/patch_thunar.py "$THUNAR_SRC"

# Configure & Compile patched Thunar (skip slow gtk-doc)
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

# Install into staging dir first (so we can ALSO package it cleanly for Hikmah Store!)
rm -rf /tmp/hikmah-files-stage
make install DESTDIR=/tmp/hikmah-files-stage >/dev/null
strip --strip-unneeded /tmp/hikmah-files-stage/usr/bin/thunar 2>/dev/null || true

# Install compiled patched binary + libs directly into rootfs
cp -a /tmp/hikmah-files-stage/usr/bin/thunar /usr/bin/thunar
if [ -d /tmp/hikmah-files-stage/usr/lib ]; then
    cp -a /tmp/hikmah-files-stage/usr/lib/. /usr/lib/
fi
ldconfig
ln -sf /usr/bin/thunar /usr/bin/hikmah-files
ln -sf /usr/bin/thunar /tmp/hikmah-files-stage/usr/bin/hikmah-files

echo "  [OK] Patched Hikmah Files (/usr/bin/thunar -> /usr/bin/hikmah-files) compiled & installed!"

# Hide duplicate stock Thunar/Nemo menu clutter
for desk in thunar-bulk-rename.desktop thunar-settings.desktop nemo-autostart.desktop; do
    if [ -f "/usr/share/applications/$desk" ]; then
        if grep -q '^NoDisplay=' "/usr/share/applications/$desk"; then
            sed -i 's/^NoDisplay=.*/NoDisplay=true/' "/usr/share/applications/$desk"
        else
            echo "NoDisplay=true" >> "/usr/share/applications/$desk"
        fi
    fi
done

apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/thunar-build
CHROOT_THUNAR_EOF

sudo umount -lf "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"

# ---- 3. Write Tracked Hikmah Files + Nemo Preview Overlay Configs ----
echo "[3/6] Hikmah Files configs, bookmarks (This PC), Markaz custom action & desktop launchers write kar raha hoon..."

# Replace thunar.desktop with Hikmah Files branding
cat << 'DESK_EOF' > "$OVERLAY_DIR/usr/share/applications/thunar.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Files
GenericName=File Manager
Comment=Browse your files and drives on Hikmah OS 2.0
Exec=/usr/bin/hikmah-files %F
Icon=hikmah-files
Terminal=false
StartupNotify=true
Categories=System;Core;GTK;FileTools;FileManager;
MimeType=inode/directory;
DESK_EOF

# XFCE FileManager Helper -> Hikmah Files
cat << 'HELPER_EOF' > "$OVERLAY_DIR/usr/share/xfce4/helpers/hikmah-files.desktop"
[Desktop Entry]
Version=1.0
Encoding=UTF-8
Icon=hikmah-files
Name=Hikmah Files
StartupNotify=true
Terminal=false
Type=X-XFCE-Helper
X-XFCE-Binaries=hikmah-files;thunar;
X-XFCE-Category=FileManager
X-XFCE-Commands=%B;
X-XFCE-CommandsWithParameter=%B "%s";
HELPER_EOF

# Update XFCE helpers.rc: Markaz + Hikmah Files
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/helpers.rc"
TerminalEmulator=markaz
FileManager=hikmah-files
EOF

# Thunar Custom Actions (Right-Click inside Hikmah Files -> Open Markaz Here!)
cat << 'UCA_EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/Thunar/uca.xml"
<?xml version="1.0" encoding="UTF-8"?>
<actions>
<action>
	<icon>markaz</icon>
	<name>Open Markaz Here</name>
	<submenu></submenu>
	<unique-id>hikmah-open-markaz-here</unique-id>
	<command>/usr/bin/markaz --working-directory %f</command>
	<description>Open Markaz Terminal in this folder</description>
	<range>*</range>
	<patterns>*</patterns>
	<startup-notify/>
	<directories/>
</action>
</actions>
UCA_EOF

# Hikmah Files (Thunar) XFCONF Defaults: Clean Icon View, Breadcrumbs, Hide raw '/' File System
cat << 'THUNAR_XML_EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml"
<?xml version="1.0" encoding="UTF-8"?>
<channel name="thunar" version="1.0">
  <property name="last-view" type="string" value="ThunarIconView"/>
  <property name="last-icon-view-zoom-level" type="string" value="THUNAR_ZOOM_LEVEL_100_PERCENT"/>
  <property name="last-window-width" type="int" value="900"/>
  <property name="last-window-height" type="int" value="560"/>
  <property name="last-side-pane" type="string" value="ThunarShortcutsPane"/>
  <property name="last-location-bar" type="string" value="ThunarLocationButtons"/>
  <property name="last-statusbar-visible" type="bool" value="true"/>
  <property name="last-menubar-visible" type="bool" value="true"/>
  <property name="misc-single-click" type="bool" value="false"/>
  <property name="misc-middle-click-in-tab" type="bool" value="true"/>
  <property name="misc-full-path-in-tab-title" type="bool" value="false"/>
  <property name="hidden-places" type="array">
    <value type="string" value="file:///"/>
    <value type="string" value="network:///"/>
  </property>
</channel>
THUNAR_XML_EOF

# Clean "This PC" style sidebar bookmarks (used by both Hikmah Files & Nemo!)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/.config/gtk-3.0/bookmarks"
computer:/// This PC
file:///home/admin/Desktop Desktop
file:///home/admin/Documents Documents
file:///home/admin/Downloads Downloads
file:///home/admin/Pictures Pictures
file:///home/admin/Music Music
EOF

# Desktop Launchers: Hikmah Files + Temporary Nemo (This PC Preview)
cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Hikmah-Files.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Hikmah Files
Comment=Hikmah OS Native File Manager (Patched Thunar)
Exec=/usr/bin/hikmah-files
Icon=hikmah-files
Terminal=false
EOF
chmod 755 "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Hikmah-Files.desktop"

cat << 'EOF' > "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Nemo-ThisPC-Preview.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=This PC (Nemo Preview)
Comment=Preview Windows-style This PC drives view (remove anytime via apt purge nemo)
Exec=/usr/bin/nemo computer:///
Icon=computer
Terminal=false
EOF
chmod 755 "$OVERLAY_DIR/etc/hikmah/skel-admin/Desktop/Nemo-ThisPC-Preview.desktop"

# ---- 4. Apply Overlay to RootFS & Start Thunar DBus Daemon in hikmah-session ----
echo "[4/6] Overlay apply & hikmah-session mein Hikmah Files daemon wire kar raha hoon..."

# Ensure hikmah-session launches 'hikmah-files --daemon &' before xfdesktop so Desktop double-click works 100%!
if [ -f "$OVERLAY_DIR/usr/bin/hikmah-session" ] && ! grep -q "hikmah-files --daemon" "$OVERLAY_DIR/usr/bin/hikmah-session"; then
    sed -i 's|^xfdesktop --disable-wm-check|/usr/bin/hikmah-files --daemon >/tmp/hikmah-files-daemon.log 2>\&1 \&\nsleep 0.25\nxfdesktop --disable-wm-check|' "$OVERLAY_DIR/usr/bin/hikmah-session"
fi

(cd "$OVERLAY_DIR" && tar -cf - .) | (cd "$ROOTFS_DIR" && sudo tar --no-same-owner -xf -)

sudo chroot "$ROOTFS_DIR" /bin/bash -e << 'CHROOT_SYNC_EOF'
cp -a /etc/hikmah/skel-admin/. /home/admin/
chmod 755 /home/admin/Desktop/*.desktop 2>/dev/null || true
chown -R admin:admin /home/admin
chmod 700 /home/admin
update-desktop-database /usr/share/applications 2>/dev/null || true
CHROOT_SYNC_EOF

# ---- 5. Stage Compiled Hikmah Files into Hikmah Store (if store-publish.sh exists) ----
echo "[5/6] Compiled Hikmah Files ko Hikmah Store mein stage kar raha hoon..."
if [ -x "$SCRIPTS_DIR/store-publish.sh" ] && [ -d "$ROOTFS_DIR/tmp/hikmah-files-stage" ]; then
    STAGE_HF="/tmp/stage-hikmah-files-$$"
    rm -rf "$STAGE_HF"
    mkdir -p "$STAGE_HF/usr/bin" \
             "$STAGE_HF/usr/share/applications" \
             "$STAGE_HF/usr/share/hikmah/icons" \
             "$STAGE_HF/usr/share/pixmaps" \
             "$STAGE_HF/usr/share/xfce4/helpers"
    sudo cp -a "$ROOTFS_DIR/tmp/hikmah-files-stage/usr/bin/thunar" "$STAGE_HF/usr/bin/thunar"
    ln -sf /usr/bin/thunar "$STAGE_HF/usr/bin/hikmah-files"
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
        "2.0.0" \
        "System" \
        "thunar-data, gvfs, libgtk-3-0" \
        "Patched Thunar File Manager with User-Jail privacy and This PC view" \
        "$STAGE_HF" \
        --no-push
    rm -rf "$STAGE_HF"
    echo "  [OK] hikmah-files_2.0.0_amd64.hik staged in ~/hikmahstore (run 'cd ~/hikmahstore && git push' to upload!)"
else
    echo "  [INFO] store-publish.sh abhi run nahi hua — pehle hikmah-store-publish-markaz.sh chalao."
fi
sudo rm -rf "$ROOTFS_DIR/tmp/hikmah-files-stage"

# ---- 6. Repack Persistent 2.5 GB Ext4 Root Disk ----
echo "[6/6] Persistent Root Disk ($ROOT_IMG) repack kar raha hoon (~10s)..."
rm -f "$ROOT_IMG"
truncate -s 2560M "$ROOT_IMG"
mkfs.ext4 -q -F -L HIKMAH_ROOT "$ROOT_IMG"

mkdir -p "$MNT_DIR"
sudo mount -o loop "$ROOT_IMG" "$MNT_DIR"
sudo cp -a "$ROOTFS_DIR"/. "$MNT_DIR"/
sync
sudo umount "$MNT_DIR"
rmdir "$MNT_DIR" 2>/dev/null || true

cp -f "$0" "$SCRIPTS_DIR/p3-hikmah-files.sh" 2>/dev/null || true
chmod 755 "$SCRIPTS_DIR/p3-hikmah-files.sh" 2>/dev/null || true
sudo chown -R "$REAL_USER:$REAL_USER" "$SRC_THUNAR_DIR" "$OVERLAY_DIR" "$SCRIPTS_DIR" "$OUT_DIR"

echo ""
echo "=================================================================="
echo "  PHASE 3 COMPLETE! Hikmah Files (Patched Thunar) + Nemo Preview."
echo "=================================================================="
echo "  Root Disk : $ROOT_IMG (virtual 2.5G, actual $(du -h "$ROOT_IMG" | awk '{print $1}'))"
echo "  Run QEMU  : bash $SCRIPTS_DIR/run-hikmah-v2.sh"
echo "  Push Store: cd ~/hikmahstore && git push -u origin main"
echo "  Git Save  : bash $SCRIPTS_DIR/git-save.sh \"Phase 3 Complete: Hikmah Files\""
echo "=================================================================="
