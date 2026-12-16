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
