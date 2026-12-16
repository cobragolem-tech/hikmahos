#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
OVERLAY_DIR="$V2_DIR/overlay"
SRC_TW="$V2_DIR/src/hikmah-trash-watcher"

sudo -v
mkdir -p \
    "$SRC_TW" \
    "$HOME/Desktop" \
    "$HOME/.local/share/icons/hicolor/scalable/apps" \
    "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps" \
    "$OVERLAY_DIR/etc/skel/Desktop" \
    "$OVERLAY_DIR/usr/local/bin" \
    "$OVERLAY_DIR/etc/xdg/autostart"

echo "=================================================================="
echo "  HIKMAH OS 2.0 — WINDOWS 11 FLUENT 'My PC' & LIVE 'Trash' SETUP"
echo "=================================================================="

# 1. Clean Frameless Windows 11 Fluent SVG Icons (My PC, Trash Empty, Trash Full)
echo "[1/5] Installing Windows 11 Fluent icons (My PC + Trash Empty/Full)..."

cat << 'SVG_PC_EOF' > "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="scrGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#38e8ff"/>
      <stop offset="50%" stop-color="#19a8f5"/>
      <stop offset="100%" stop-color="#0b6bcb"/>
    </linearGradient>
    <linearGradient id="bezelGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#606875"/>
      <stop offset="100%" stop-color="#3c434f"/>
    </linearGradient>
    <linearGradient id="neckGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#8b95a5"/>
      <stop offset="100%" stop-color="#b8c0cc"/>
    </linearGradient>
    <linearGradient id="baseGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#667080"/>
      <stop offset="50%" stop-color="#474f5c"/>
      <stop offset="100%" stop-color="#343b46"/>
    </linearGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ffffff" stop-opacity="0.22"/>
      <stop offset="45%" stop-color="#ffffff" stop-opacity="0.0"/>
    </linearGradient>
  </defs>
  <rect x="10" y="18" width="108" height="4" rx="2" fill="#9aa4b2" opacity="0.7"/>
  <rect x="10" y="20" width="108" height="74" rx="5" fill="url(#bezelGrad)"/>
  <rect x="15" y="25" width="98" height="64" rx="2" fill="url(#scrGrad)"/>
  <polygon points="15,25 82,25 46,89 15,89" fill="url(#gloss)"/>
  <rect x="52" y="94" width="24" height="14" fill="url(#neckGrad)"/>
  <rect x="52" y="94" width="24" height="3" fill="#47505e" opacity="0.45"/>
  <rect x="36" y="106" width="56" height="8" rx="2.5" fill="url(#baseGrad)"/>
  <rect x="36" y="106" width="56" height="2" rx="1" fill="#c7d0dc" opacity="0.8"/>
</svg>
SVG_PC_EOF

cat << 'SVG_TE_EOF' > "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash-empty.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="lidTop" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#48d4ff"/>
      <stop offset="100%" stop-color="#2bb8f2"/>
    </linearGradient>
    <linearGradient id="rimGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#7ce0ff"/>
      <stop offset="100%" stop-color="#58c7f5"/>
    </linearGradient>
    <linearGradient id="binBody" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#3a9ae6"/>
      <stop offset="100%" stop-color="#236ec4"/>
    </linearGradient>
    <filter id="arrShadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="2" stdDeviation="1.8" flood-color="#0f3668" flood-opacity="0.35"/>
    </filter>
  </defs>
  <path d="M35 12 H93 C96 12 98 14 99 17 L103 26 H25 L29 17 C30 14 32 12 35 12 Z" fill="url(#lidTop)"/>
  <path d="M25 34 H103 L98 110 C97.6 114.5 94 118 89.5 118 H38.5 C34 118 30.4 114.5 30 110 Z" fill="url(#binBody)"/>
  <path d="M25.3 34 H102.7 L102.3 39 H25.7 Z" fill="#174d91" opacity="0.28"/>
  <path d="M26 24 H102 C105.5 24 108 26.5 108 30 V34 H20 V30 C20 26.5 22.5 24 26 24 Z" fill="url(#rimGrad)"/>
  <g transform="translate(64,76)" filter="url(#arrShadow)">
    <g transform="rotate(0)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
    <g transform="rotate(120)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
    <g transform="rotate(240)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
  </g>
</svg>
SVG_TE_EOF

cat << 'SVG_TF_EOF' > "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash-full.svg"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128">
  <defs>
    <linearGradient id="paperBack" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#e5a010"/>
      <stop offset="100%" stop-color="#b87606"/>
    </linearGradient>
    <linearGradient id="paperFront" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ffd54a"/>
      <stop offset="100%" stop-color="#f2b622"/>
    </linearGradient>
    <linearGradient id="rimGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#7ce0ff"/>
      <stop offset="100%" stop-color="#58c7f5"/>
    </linearGradient>
    <linearGradient id="binBody" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#3a9ae6"/>
      <stop offset="100%" stop-color="#236ec4"/>
    </linearGradient>
    <filter id="arrShadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="2" stdDeviation="1.8" flood-color="#0f3668" flood-opacity="0.35"/>
    </filter>
  </defs>
  <path d="M56 28 L76 9 C78.5 6.5 82.5 6.5 85 9 L101 27 Z" fill="url(#paperBack)"/>
  <path d="M28 28 L52 4.5 C54.8 2 59.2 2 62 4.5 L85 28 Z" fill="url(#paperFront)"/>
  <path d="M25 36 H103 L98 110 C97.6 114.5 94 118 89.5 118 H38.5 C34 118 30.4 114.5 30 110 Z" fill="url(#binBody)"/>
  <path d="M25.3 36 H102.7 L102.3 41 H25.7 Z" fill="#174d91" opacity="0.28"/>
  <path d="M26 26 H102 C105.5 26 108 28.5 108 32 V36 H20 V32 C20 28.5 22.5 26 26 26 Z" fill="url(#rimGrad)"/>
  <g transform="translate(64,77)" filter="url(#arrShadow)">
    <g transform="rotate(0)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
    <g transform="rotate(120)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
    <g transform="rotate(240)"><path d="M -9.0,-8.4 L -3.5,-17.9 Q 0,-24.2 3.5,-17.9 L 8.0,-10.1" fill="none" stroke="#ffffff" stroke-width="7.4" stroke-linecap="round" stroke-linejoin="round"/><polygon points="12.2,-2.8 14.9,-15.3 0.1,-6.8" fill="#ffffff" stroke="#ffffff" stroke-width="2.2" stroke-linejoin="round"/></g>
  </g>
</svg>
SVG_TF_EOF

cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash-empty.svg" \
      "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg"

for ic in hikmah-mycomputer.svg hikmah-trash-empty.svg hikmah-trash-full.svg hikmah-trash.svg; do
    sudo cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" /usr/share/icons/hicolor/scalable/apps/
    cp -f "$OVERLAY_DIR/usr/share/icons/hicolor/scalable/apps/$ic" "$HOME/.local/share/icons/hicolor/scalable/apps/"
done
sudo gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
gtk-update-icon-cache -f "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

# 2. Helper script for Trash: Double-click -> Nautilus Trash | Drag-and-Drop -> Move to Trash
echo "[2/5] Installing Trash Drag-and-Drop / Open helper..."
cat << 'OPEN_TR_EOF' > "$OVERLAY_DIR/usr/local/bin/hikmah-trash-open"
#!/bin/sh
if [ "$#" -gt 0 ]; then
    exec gio trash "$@"
else
    exec nautilus --new-window trash:///
fi
OPEN_TR_EOF
chmod 755 "$OVERLAY_DIR/usr/local/bin/hikmah-trash-open"
sudo cp -f "$OVERLAY_DIR/usr/local/bin/hikmah-trash-open" /usr/local/bin/hikmah-trash-open

# 3. Pure-C Zero-CPU Live Trash Watcher (inotify -> auto-switches Trash Empty <-> Full icon)
echo "[3/5] Compiling Pure-C Live Trash Empty/Full Watcher (0% CPU inotify)..."
cat << 'TW_C_EOF' > "$SRC_TW/hikmah-trash-watcher.c"
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <unistd.h>

static volatile sig_atomic_t g_quit = 0;
static void on_sig(int s) { (void)s; g_quit = 1; }

static bool trash_has_items(const char *trash_files_dir) {
    DIR *d = opendir(trash_files_dir);
    if (!d) return false;
    struct dirent *de;
    bool has = false;
    while ((de = readdir(d)) != NULL) {
        if (strcmp(de->d_name, ".") == 0 || strcmp(de->d_name, "..") == 0) continue;
        has = true;
        break;
    }
    closedir(d);
    return has;
}

static void write_trash_desktop(const char *desk_path, bool full) {
    FILE *f = fopen(desk_path, "w");
    if (!f) return;
    fprintf(f,
        "[Desktop Entry]\n"
        "Version=1.0\n"
        "Type=Application\n"
        "Name=Trash\n"
        "GenericName=Recycle Bin\n"
        "Comment=%s\n"
        "Exec=/usr/local/bin/hikmah-trash-open %%U\n"
        "Icon=%s\n"
        "Terminal=false\n"
        "StartupNotify=true\n"
        "Actions=EmptyTrash;\n"
        "\n"
        "[Desktop Action EmptyTrash]\n"
        "Name=Empty Trash\n"
        "Exec=gio trash --empty\n",
        full ? "Trash contains deleted items" : "Trash is empty",
        full ? "hikmah-trash-full" : "hikmah-trash-empty"
    );
    fclose(f);
    chmod(desk_path, 0755);
}

static bool desktop_matches_state(const char *desk_path, bool full) {
    FILE *f = fopen(desk_path, "r");
    if (!f) return false;
    const char *want = full ? "Icon=hikmah-trash-full" : "Icon=hikmah-trash-empty";
    char ln[256];
    bool ok = false;
    while (fgets(ln, sizeof(ln), f)) {
        ln[strcspn(ln, "\r\n")] = '\0';
        if (strcmp(ln, want) == 0) { ok = true; break; }
    }
    fclose(f);
    return ok;
}

static void ensure_dir(const char *p) {
    struct stat st;
    if (stat(p, &st) != 0) mkdir(p, 0700);
}

int main(void) {
    signal(SIGTERM, on_sig);
    signal(SIGINT,  on_sig);

    const char *home = getenv("HOME");
    if (!home || !home[0]) return 1;

    char pid_path[256];
    snprintf(pid_path, sizeof(pid_path), "/tmp/hikmah-trash-watcher-%d.pid", (int)getuid());
    FILE *pf = fopen(pid_path, "r");
    if (pf) {
        long oldp = 0;
        if (fscanf(pf, "%ld", &oldp) == 1 && oldp > 1 && kill((pid_t)oldp, 0) == 0) {
            fclose(pf);
            return 0;
        }
        fclose(pf);
    }
    pf = fopen(pid_path, "w");
    if (pf) { fprintf(pf, "%d\n", (int)getpid()); fclose(pf); }

    char d1[600], d2[620], d3[640], trash_files[680], desk_file[680];
    snprintf(d1, sizeof(d1), "%s/.local", home);                ensure_dir(d1);
    snprintf(d2, sizeof(d2), "%s/.local/share", home);          ensure_dir(d2);
    snprintf(d3, sizeof(d3), "%s/.local/share/Trash", home);    ensure_dir(d3);
    snprintf(trash_files, sizeof(trash_files), "%s/files", d3); ensure_dir(trash_files);
    snprintf(desk_file,   sizeof(desk_file),   "%s/Desktop/Trash.desktop", home);

    int last_state = -1;
    bool cur = trash_has_items(trash_files);
    if (access(desk_file, F_OK) == 0 && !desktop_matches_state(desk_file, cur)) {
        write_trash_desktop(desk_file, cur);
    }
    last_state = cur ? 1 : 0;

    int ifd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    int wd  = (ifd >= 0) ? inotify_add_watch(ifd, trash_files,
                IN_CREATE | IN_DELETE | IN_MOVED_TO | IN_MOVED_FROM | IN_DELETE_SELF) : -1;

    char evbuf[4096] __attribute__((aligned(__alignof__(struct inotify_event))));
    while (!g_quit) {
        if (ifd >= 0 && wd >= 0) {
            struct pollfd pfd = { .fd = ifd, .events = POLLIN };
            int r = poll(&pfd, 1, 3000);
            if (r > 0) {
                while (read(ifd, evbuf, sizeof(evbuf)) > 0) {}
                usleep(120000);
                while (read(ifd, evbuf, sizeof(evbuf)) > 0) {}
            }
            if (access(trash_files, F_OK) != 0) {
                ensure_dir(d3);
                ensure_dir(trash_files);
                inotify_rm_watch(ifd, wd);
                wd = inotify_add_watch(ifd, trash_files,
                    IN_CREATE | IN_DELETE | IN_MOVED_TO | IN_MOVED_FROM | IN_DELETE_SELF);
            }
        } else {
            sleep(2);
        }

        if (access(desk_file, F_OK) == 0) {
            bool now_full = trash_has_items(trash_files);
            int st = now_full ? 1 : 0;
            if (st != last_state || !desktop_matches_state(desk_file, now_full)) {
                write_trash_desktop(desk_file, now_full);
                last_state = st;
            }
        }
    }

    if (ifd >= 0) close(ifd);
    unlink(pid_path);
    return 0;
}
TW_C_EOF

gcc -O2 -Wall -Wextra "$SRC_TW/hikmah-trash-watcher.c" -o "$SRC_TW/hikmah-trash-watcher"
strip --strip-unneeded "$SRC_TW/hikmah-trash-watcher" 2>/dev/null || true
cp -f "$SRC_TW/hikmah-trash-watcher" "$OVERLAY_DIR/usr/local/bin/hikmah-trash-watcher"
sudo cp -f "$SRC_TW/hikmah-trash-watcher" /usr/local/bin/hikmah-trash-watcher
sudo chmod 755 /usr/local/bin/hikmah-trash-watcher

cat << 'AUTO_TW_EOF' > "$OVERLAY_DIR/etc/xdg/autostart/hikmah-trash-watcher.desktop"
[Desktop Entry]
Type=Application
Name=Hikmah Trash Icon Watcher
Comment=Automatically switches Desktop Trash icon between Empty and Full
Exec=/usr/local/bin/hikmah-trash-watcher
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
AUTO_TW_EOF
sudo cp -f "$OVERLAY_DIR/etc/xdg/autostart/hikmah-trash-watcher.desktop" /etc/xdg/autostart/

# 4. Replace Clipped Shortcuts with Clean Short Names: 'My PC' & 'Trash'
echo "[4/5] Updating Desktop shortcuts -> 'My PC' & 'Trash' (zero clipping!)..."
rm -f "$HOME/Desktop/My Hikmah.desktop" "$HOME/Desktop/Recycle Bin.desktop" \
      "$OVERLAY_DIR/etc/skel/Desktop/My Hikmah.desktop" "$OVERLAY_DIR/etc/skel/Desktop/Recycle Bin.desktop"

cat << 'DESK_PC_EOF' > "$OVERLAY_DIR/etc/skel/Desktop/My PC.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=My PC
GenericName=This PC
Comment=Open Drives, Storage & Folders
Exec=nautilus --new-window computer:///
Icon=hikmah-mycomputer
Terminal=false
StartupNotify=true
DESK_PC_EOF

cat << 'DESK_TR_EOF' > "$OVERLAY_DIR/etc/skel/Desktop/Trash.desktop"
[Desktop Entry]
Version=1.0
Type=Application
Name=Trash
GenericName=Recycle Bin
Comment=Trash is empty
Exec=/usr/local/bin/hikmah-trash-open %U
Icon=hikmah-trash-empty
Terminal=false
StartupNotify=true
Actions=EmptyTrash;

[Desktop Action EmptyTrash]
Name=Empty Trash
Exec=gio trash --empty
DESK_TR_EOF

chmod 755 "$OVERLAY_DIR/etc/skel/Desktop/My PC.desktop" "$OVERLAY_DIR/etc/skel/Desktop/Trash.desktop"
cp -f "$OVERLAY_DIR/etc/skel/Desktop/My PC.desktop" "$HOME/Desktop/My PC.desktop"
cp -f "$OVERLAY_DIR/etc/skel/Desktop/Trash.desktop" "$HOME/Desktop/Trash.desktop"
chmod 755 "$HOME/Desktop/My PC.desktop" "$HOME/Desktop/Trash.desktop"

if command -v gio >/dev/null 2>&1; then
    gio set -t string "$HOME/Desktop/My PC.desktop" metadata::trusted true 2>/dev/null || true
    gio set -t string "$HOME/Desktop/Trash.desktop" metadata::trusted true 2>/dev/null || true
fi

# Start live Trash watcher right now (will immediately switch to Full if Trash has files)
pkill -u "$USER" -x hikmah-trash-watcher 2>/dev/null || true
rm -f "/tmp/hikmah-trash-watcher-$(id -u).pid"
nohup /usr/local/bin/hikmah-trash-watcher >/dev/null 2>&1 </dev/null &
disown
sleep 0.3

# Refresh XFCE desktop icons cleanly
xfdesktop --reload 2>/dev/null || true

# 5. Safe Selective GitHub Sync (ONLY My PC & Trash icons, shortcuts & watcher)
echo "[5/5] Syncing 'My PC', Live 'Trash' & Windows 11 Icons to GitHub..."
if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch "overlay/etc/skel/Desktop/My Hikmah.desktop" "overlay/etc/skel/Desktop/Recycle Bin.desktop" 2>/dev/null || true
    git add -- \
        src/hikmah-trash-watcher/hikmah-trash-watcher.c \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-mycomputer.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-empty.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash-full.svg \
        overlay/usr/share/icons/hicolor/scalable/apps/hikmah-trash.svg \
        "overlay/etc/skel/Desktop/My PC.desktop" \
        "overlay/etc/skel/Desktop/Trash.desktop" \
        overlay/usr/local/bin/hikmah-trash-open \
        overlay/etc/xdg/autostart/hikmah-trash-watcher.desktop \
        scripts/win11-mypc-trash-setup.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Windows 11 Fluent My PC & Live Empty/Full Trash Icons + Pure-C Trash Watcher"
    git push -u origin main
    echo "  [OK] hikmah-v2 -> $(git log -1 --oneline)"
fi

echo "=================================================================="
echo "  DONE! Windows 11 'My PC' & Live Empty/Full 'Trash' Ready!"
echo "  - Double-click 'My PC' -> computer:/// (Nautilus)"
echo "  - Double-click 'Trash' -> trash:/// (Nautilus)"
echo "  - Drag any file onto 'Trash' -> moves to Trash & icon turns FULL!"
echo "  - Right-click 'Trash' -> 'Empty Trash' -> icon turns EMPTY!"
echo "=================================================================="
