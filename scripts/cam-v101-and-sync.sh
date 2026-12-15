#!/usr/bin/env bash
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

V2_DIR="$HOME/hikmah-v2"
ROOTFS_DIR="$V2_DIR/rootfs"
SRC_CAM="$V2_DIR/src/hikmah-camera"
OVERLAY_DIR="$V2_DIR/overlay"
DEB_OUT_DIR="$V2_DIR/out/debs"
SCRIPTS_DIR="$V2_DIR/scripts"
STORE_DIR="$HOME/hikmahstore"
CAM_VER="1.0.1"

WORK="/tmp/hikmah-cam-v101-$$"
ST_DEB="$WORK/deb"
ST_HIK="$WORK/hik"
cleanup() {
    set +e
    for mp in "$ROOTFS_DIR/dev/pts" "$ROOTFS_DIR/dev" "$ROOTFS_DIR/proc" "$ROOTFS_DIR/sys"; do
        mountpoint -q "$mp" 2>/dev/null && sudo umount -lf "$mp" 2>/dev/null || true
    done
    sudo rm -rf "$ROOTFS_DIR/tmp/cam-build" "$WORK" 2>/dev/null || rm -rf "$WORK" 2>/dev/null || true
}
trap cleanup EXIT

[ -f "$SRC_CAM/hikmah-camera.h" ] && [ -f "$SRC_CAM/hc_v4l2.c" ] || {
    echo "[ERROR] $SRC_CAM source files nahi mile!"; exit 1;
}

# 1. Patch hikmah-camera -> v1.0.1 (Dedicated 20 FPS Writer Thread + Live Preview + Video/Audio Sync)
python3 - "$SRC_CAM" "$CAM_VER" << 'PY_CAM_FIX'
import os, re, sys

d, ver = sys.argv[1], sys.argv[2]
hp = os.path.join(d, "hikmah-camera.h")
vp = os.path.join(d, "hc_v4l2.c")

h = open(hp).read()
h = re.sub(r'#define HCAM_VER\s+"[^"]+"', f'#define HCAM_VER            "{ver}"', h, count=1)
if "pthread_t rec_thread;" not in h:
    h = h.replace(
        "    pthread_mutex_t rec_mtx;",
        "    pthread_mutex_t rec_mtx;\n    pthread_t rec_thread;\n    bool rec_thread_alive;\n    int rec_w, rec_h;",
        1
    )
open(hp, "w").write(h)

v = open(vp).read()

old_cap_write = """            pthread_mutex_lock(&app->rec_mtx);
            if (app->recording && app->rec_pipe_fd >= 0) {
                write_all_fd(app->rec_pipe_fd, work, bytes);
            }
            pthread_mutex_unlock(&app->rec_mtx);"""
if old_cap_write in v:
    v = v.replace(old_cap_write, "            /* Video frames are fed by dedicated 20 FPS rec_thread_fn */", 1)

start_idx = v.find("bool hcam_start_recording(")
end_idx   = v.find("void hcam_open_file(")
assert start_idx != -1 and end_idx != -1, "hcam_start_recording / hcam_open_file anchors not found!"

new_rec_code = r"""static void *rec_thread_fn(void *arg) {
    CamApp *app = (CamApp *)arg;
    size_t bytes = (size_t)app->rec_w * (size_t)app->rec_h * 4;
    unsigned char *fbuf = malloc(bytes);
    if (!fbuf) return NULL;

    while (1) {
        pthread_mutex_lock(&app->rec_mtx);
        bool run = app->recording;
        int fd = app->rec_pipe_fd;
        pthread_mutex_unlock(&app->rec_mtx);
        if (!run || fd < 0) break;

        bool copied = false;
        pthread_mutex_lock(&app->frame_mtx);
        if (app->has_frame && app->frame_bgra && app->frame_w == app->rec_w && app->frame_h == app->rec_h) {
            memcpy(fbuf, app->frame_bgra, bytes);
            copied = true;
        }
        pthread_mutex_unlock(&app->frame_mtx);

        if (copied) {
            size_t off = 0;
            bool broken = false;
            while (off < bytes) {
                ssize_t nw = write(fd, fbuf + off, bytes - off);
                if (nw <= 0) {
                    if (nw < 0 && errno == EINTR) continue;
                    broken = true;
                    break;
                }
                off += (size_t)nw;
            }
            if (broken) break;
        }
        usleep(50000); /* Steady 20 FPS -> zero preview lag, perfect A/V sync */
    }

    free(fbuf);
    return NULL;
}

bool hcam_start_recording(CamApp *app, char *out_err, size_t err_n) {
    if (app->recording) return true;
    signal(SIGPIPE, SIG_IGN);

    if (system("command -v ffmpeg >/dev/null 2>&1") != 0) {
        if (out_err) snprintf(out_err, err_n, "Install ffmpeg for video recording");
        return false;
    }

    pthread_mutex_lock(&app->frame_mtx);
    int w = app->frame_w, h = app->frame_h;
    bool ok_f = app->has_frame && w >= 160 && h >= 120;
    pthread_mutex_unlock(&app->frame_mtx);
    if (!ok_f) {
        if (out_err) snprintf(out_err, err_n, "Camera frame not ready");
        return false;
    }

    char d1[600];
    snprintf(d1, sizeof(d1), "%s/Videos", app->home_dir); mkdir(d1, 0755);
    mkdir(app->vid_dir, 0755);

    time_t now = time(NULL);
    char stamp[64];
    strftime(stamp, sizeof(stamp), "%Y%m%d_%H%M%S", localtime(&now));
    snprintf(app->rec_path, sizeof(app->rec_path), "%s/VID_%s.mp4", app->vid_dir, stamp);

    bool has_pulse = (system("pactl info >/dev/null 2>&1") == 0);
    bool has_x264  = (system("ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libx264") == 0);
    const char *vcodec = has_x264 ? "libx264" : "mpeg4";

    int pfd[2];
    if (pipe(pfd) != 0) return false;

    char sz_arg[32];
    snprintf(sz_arg, sizeof(sz_arg), "%dx%d", w, h);

    pid_t pid = fork();
    if (pid < 0) { close(pfd[0]); close(pfd[1]); return false; }
    if (pid == 0) {
        dup2(pfd[0], STDIN_FILENO);
        close(pfd[0]);
        close(pfd[1]);
        int dn = open("/dev/null", O_WRONLY);
        if (dn >= 0) { dup2(dn, STDOUT_FILENO); dup2(dn, STDERR_FILENO); close(dn); }

        if (has_pulse) {
            if (has_x264) {
                execlp("ffmpeg", "ffmpeg", "-y",
                       "-thread_queue_size", "64",
                       "-f", "rawvideo", "-pix_fmt", "bgra", "-video_size", sz_arg, "-framerate", "20", "-i", "pipe:0",
                       "-thread_queue_size", "64",
                       "-f", "pulse", "-ac", "1", "-i", "default",
                       "-map", "0:v:0", "-map", "1:a:0",
                       "-c:v", "libx264", "-preset", "ultrafast", "-tune", "zerolatency", "-pix_fmt", "yuv420p",
                       "-c:a", "aac", "-b:a", "128k",
                       "-movflags", "+faststart", app->rec_path, (char *)NULL);
            } else {
                execlp("ffmpeg", "ffmpeg", "-y",
                       "-thread_queue_size", "64",
                       "-f", "rawvideo", "-pix_fmt", "bgra", "-video_size", sz_arg, "-framerate", "20", "-i", "pipe:0",
                       "-thread_queue_size", "64",
                       "-f", "pulse", "-ac", "1", "-i", "default",
                       "-map", "0:v:0", "-map", "1:a:0",
                       "-c:v", vcodec, "-q:v", "5", "-pix_fmt", "yuv420p",
                       "-c:a", "aac", "-b:a", "128k",
                       "-movflags", "+faststart", app->rec_path, (char *)NULL);
            }
        } else {
            execlp("ffmpeg", "ffmpeg", "-y",
                   "-thread_queue_size", "64",
                   "-f", "rawvideo", "-pix_fmt", "bgra", "-video_size", sz_arg, "-framerate", "20", "-i", "pipe:0",
                   "-c:v", vcodec, "-preset", "ultrafast", "-pix_fmt", "yuv420p",
                   "-movflags", "+faststart", app->rec_path, (char *)NULL);
        }
        _exit(127);
    }

    close(pfd[0]);
    pthread_mutex_lock(&app->rec_mtx);
    app->rec_pid     = pid;
    app->rec_pipe_fd = pfd[1];
    app->rec_w       = w;
    app->rec_h       = h;
    app->rec_start   = time(NULL);
    app->recording   = true;
    pthread_mutex_unlock(&app->rec_mtx);

    if (pthread_create(&app->rec_thread, NULL, rec_thread_fn, app) == 0) {
        app->rec_thread_alive = true;
    }
    return true;
}

void hcam_stop_recording(CamApp *app) {
    pid_t pid = 0;
    int fd = -1;
    pthread_mutex_lock(&app->rec_mtx);
    if (!app->recording) { pthread_mutex_unlock(&app->rec_mtx); return; }
    app->recording   = false;
    pid              = app->rec_pid;
    fd               = app->rec_pipe_fd;
    app->rec_pid     = 0;
    app->rec_pipe_fd = -1;
    pthread_mutex_unlock(&app->rec_mtx);

    if (app->rec_thread_alive) {
        pthread_join(app->rec_thread, NULL);
        app->rec_thread_alive = false;
    }
    if (fd >= 0) close(fd);
    if (pid > 0) {
        int st = 0;
        for (int i = 0; i < 40; i++) {
            if (waitpid(pid, &st, WNOHANG) == pid) { pid = 0; break; }
            usleep(50000);
        }
        if (pid > 0) {
            kill(pid, SIGTERM);
            waitpid(pid, &st, 0);
        }
    }
    if (app->rec_path[0] && access(app->rec_path, F_OK) == 0) {
        snprintf(app->last_file, sizeof(app->last_file), "%s", app->rec_path);
        app->last_is_video = true;
    }
}

"""

v = v[:start_idx] + new_rec_code + v[end_idx:]
open(vp, "w").write(v)
print("[OK] Patched hikmah-camera -> v" + ver + " (Dedicated 20 FPS Writer Thread + Live Preview + Video+Audio Sync)")
PY_CAM_FIX

sudo -v
mkdir -p "$DEB_OUT_DIR" "$STORE_DIR/deb" "$OVERLAY_DIR/usr/share/hikmah/offline-debs"

# 2. Compile & Install hikmah-camera v1.0.1
echo "[1/4] Compiling hikmah-camera v${CAM_VER}..."
make -C "$SRC_CAM" clean >/dev/null && make -C "$SRC_CAM"
BIN_SRC="$SRC_CAM/hikmah-camera"

echo "[2/4] Building & Installing hikmah-camera_${CAM_VER}_amd64.deb..."
mkdir -p "$ST_DEB/DEBIAN" "$ST_DEB/usr/bin" "$ST_DEB/usr/share/applications" "$ST_DEB/usr/share/icons/hicolor/scalable/apps"
cp -f "$BIN_SRC" "$ST_DEB/usr/bin/hikmah-camera"
cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-camera.desktop" "$ST_DEB/usr/share/applications/"
cp -f "$SRC_CAM/hikmah-camera.svg" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-camera.svg"
chmod 755 "$ST_DEB/usr/bin/hikmah-camera"
chmod 644 "$ST_DEB/usr/share/applications/hikmah-camera.desktop" "$ST_DEB/usr/share/icons/hicolor/scalable/apps/hikmah-camera.svg"

KB=$(du -sk --exclude=DEBIAN "$ST_DEB" | awk '{print $1}')
cat << CTRL_EOF > "$ST_DEB/DEBIAN/control"
Package: hikmah-camera
Version: ${CAM_VER}
Section: video
Priority: optional
Architecture: amd64
Installed-Size: ${KB}
Maintainer: Cobra Golem Tech <linux@cobragolem.in>
Depends: libgtk-3-0t64 | libgtk-3-0
Recommends: ffmpeg, hikmah-gallery
Description: Hikmah Camera (v${CAM_VER}) - Lightweight V4L2 Photo & Video App with 9-Box Grid & Dedicated 20FPS Recorder
CTRL_EOF
printf '#!/bin/sh\nset -e\nupdate-desktop-database /usr/share/applications 2>/dev/null || true\ngtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true\nexit 0\n' > "$ST_DEB/DEBIAN/postinst"
chmod 755 "$ST_DEB/DEBIAN/postinst"

rm -f "$DEB_OUT_DIR"/hikmah-camera_*.deb "$STORE_DIR/deb"/hikmah-camera_*.deb "$OVERLAY_DIR/usr/share/hikmah/offline-debs"/hikmah-camera_*.deb
CAM_DEB="$DEB_OUT_DIR/hikmah-camera_${CAM_VER}_amd64.deb"
sudo dpkg-deb --build --root-owner-group "$ST_DEB" "$CAM_DEB" >/dev/null
sudo chown "$USER:$USER" "$CAM_DEB"
cp -f "$CAM_DEB" "$OVERLAY_DIR/usr/share/hikmah/offline-debs/"
sudo cp -f "$CAM_DEB" /usr/share/hikmah/offline-debs/

pkill -u "$USER" -x hikmah-camera 2>/dev/null || true
cp -f "$CAM_DEB" /tmp/hikmah-camera_install.deb
sudo apt-get install -y --reinstall /tmp/hikmah-camera_install.deb
rm -f /tmp/hikmah-camera_install.deb

# 3. Push hikmah-camera v1.0.1 & Pull Latest School-PC Auto-Hide Taskbar + Store Packages
echo "[3/4] Syncing hikmah-camera v${CAM_VER} to GitHub & Pulling School-PC Taskbar Auto-Hide..."
if [ -d "$STORE_DIR" ]; then
    mkdir -p "$STORE_DIR/deb" "$STORE_DIR/apps/hikmah-camera/src"
    cp -f "$CAM_DEB" "$STORE_DIR/deb/"
    cp -f "$SRC_CAM/Makefile" "$SRC_CAM/hikmah-camera.h" "$SRC_CAM/hc_v4l2.c" "$SRC_CAM/hc_cam_ui.c" "$SRC_CAM/hikmah-camera.svg" "$STORE_DIR/apps/hikmah-camera/src/"
    if [ -x "$SCRIPTS_DIR/store-publish.sh" ]; then
        mkdir -p "$ST_HIK/usr/bin" "$ST_HIK/usr/share/applications" "$ST_HIK/usr/share/icons/hicolor/scalable/apps"
        cp -f "$BIN_SRC" "$ST_HIK/usr/bin/hikmah-camera"
        cp -f "$OVERLAY_DIR/usr/share/applications/hikmah-camera.desktop" "$ST_HIK/usr/share/applications/"
        cp -f "$SRC_CAM/hikmah-camera.svg" "$ST_HIK/usr/share/icons/hicolor/scalable/apps/hikmah-camera.svg"
        bash "$SCRIPTS_DIR/store-publish.sh" "hikmah-camera" "Camera" "${CAM_VER}" "Multimedia" \
            "libgtk-3-0" "Lightweight V4L2 Photo & Video Camera with 9-Box Grid & 20FPS Recorder" "$ST_HIK" --no-push >/dev/null
    fi
fi

if [ -d "$V2_DIR/.git" ]; then
    cd "$V2_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git add -- src/hikmah-camera/hikmah-camera.h src/hikmah-camera/hc_v4l2.c scripts/cam-v101-and-sync.sh 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Camera v${CAM_VER} (Fix Video Recording: Dedicated 20FPS Writer Thread & Live Preview)"
    git push -u origin main
fi
if [ -d "$STORE_DIR/.git" ]; then
    cd "$STORE_DIR"
    git fetch origin main && git pull --rebase --autostash origin main || true
    git rm -q --ignore-unmatch deb/hikmah-camera_1.0.0_amd64.deb 2>/dev/null || true
    git add -- deb/hikmah-camera_${CAM_VER}_amd64.deb apps/hikmah-camera/src/ pool/hikmah-camera_${CAM_VER}_amd64.hik index.json README.md 2>/dev/null || true
    git diff --cached --quiet || git commit -m "Hikmah Camera v${CAM_VER} (Fix Video Recording + Live Preview)"
    git push -u origin main
fi

# 4. Install Latest School-PC Packages (Auto-Hide Taskbar, StartMenu, ControlCenter, Settings) on Laptop!
echo "[4/4] Installing Latest School-PC Packages (Auto-Hide Taskbar + Shell) on Laptop..."
TMP_DEBS="/tmp/hikmah-laptop-sync-$$"
mkdir -p "$TMP_DEBS"
cp -f "$STORE_DIR"/deb/*.deb "$TMP_DEBS/" 2>/dev/null || true
if ls "$TMP_DEBS"/*.deb >/dev/null 2>&1; then
    sudo apt-get install -y --reinstall "$TMP_DEBS"/*.deb
    echo "  [OK] Installed all latest GitHub .deb packages on Laptop!"
fi
rm -rf "$TMP_DEBS"

if command -v hikmah-taskbar >/dev/null 2>&1; then
    pkill -u "$USER" -x hikmah-taskbar 2>/dev/null || true
    sleep 0.4
    nohup env GDK_BACKEND=x11 /usr/bin/hikmah-taskbar >/tmp/hikmah-taskbar.log 2>&1 </dev/null &
    disown
    echo "  [OK] hikmah-taskbar restarted live!"
fi

echo "=================================================================="
echo "  DONE! Camera v${CAM_VER} Video Fixed + Laptop Synced with School PC!"
echo "  - Camera test: hikmah-camera & (Video mode -> Preview live + MP4 with Video & Audio)"
echo "  - Taskbar Auto-Hide: Settings / Taskbar par check karo!"
echo "=================================================================="
