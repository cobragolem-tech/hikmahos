# Hikmah OS 2.0 (Zahida Edition) — Master Engineering Notes & Issue Tracker

> **Purpose:** Yeh master reference file hai jisme Hikmah OS 2.0 (Zahida) ka poora architecture, Beta 1 mein aaye saare issues ke exact root causes, permanent rules, aur **Beta 2 (Official Debian 13 Live XFCE Remaster)** ka complete blueprint recorded hai. Nayi chat start karte waqt is file ko attach kar dena taaki koi bhi detail ya purana bug repeat na ho.

---

## 1. Project Identity & Core Stack

- **OS Name:** Hikmah OS 2.0 (Zahida Edition)
- **Maintainer:** Mohammed Salim Ahmed (Cobra Golem Tech)
- **GitHub Repo:** `https://github.com/cobragolem-tech/hikmahos`
- **Target Architecture:** `amd64` (UEFI + Legacy BIOS Hybrid ISO, Ventoy-ready)
- **Custom Kernel:** `6.12.122-hikmah-zahida` (PREEMPT, 1000Hz desktop timer — GitHub Releases par hosted)
- **Desktop Session:** Pure X11 (`hikmah-session`) powered by `xfwm4` (edge snapping `tile_on_move` ON, Workspaces = 1) + `xfdesktop` + **Thunar**
- **Native C/GTK3 Ecosystem:**
  - `hikmah-taskbar`, `hikmah-startmenu`, `hikmah-controlcenter` (v2.9.3 — power menu left-gutter fixed)
  - `hikmah-greeter` (v1.0.7 — Windows 11 style swipe-up lock/login screen, shadow avatar, passwordless Live Enter unlock)
  - `hikmah-settings` (v2.1.10 — One UI style, live lock-wallpaper sync, profile photo/name + Mugshot integration)
  - `hikmah-store` (v2.1.0 — official Hikmah apps + Flathub integration)
  - `markaz` (v2.1.0 — native terminal + `neofetch` Hikmah branding)
  - Built-in utilities: Gallery, Camera, Screen Recorder, Snipping Tool, Clipboard Manager, Notes, Calculator, System Monitor
- **Boot Branding:**
  - Full-HD GRUB2 Dark Theme (`v1.1.0`)
  - Zero-Flash Silent Plymouth Neon Splash (`v1.0.0`)
- **UI/Launcher Polish Rules:**
  - Single workspace only (Workspaces removed/hidden)
  - Hide background utility `.desktop` entries from Start Menu (`Hikmah Start Menu`, `mpv Media Player`, `Workspaces`)

---

## 2. Beta 1 (`minbase`) Complete Issue Log — Never Repeat These!

Beta 1 ko `debootstrap --variant=minbase` (180 MB base + `--no-install-recommends`) se scratch par build karne par neeche diye gaye **10 critical issues** aaye the. Har bug ka root cause aur permanent rule yaad rakhna hai:

| # | Issue / Error Faced | Exact Root Cause | Permanent Rule (Beta 2+) |
| :--- | :--- | :--- | :--- |
| **1** | Calamares failed at `Create file system 'fat32' on /dev/nvme0n1p1` | `minbase` chroot mein `dosfstools` (`mkfs.fat`), `e2fsprogs`, `parted`, `squashfs-tools`, `rsync`, `grub2-common` missing the | Official Debian Live ISO base use karo; build check mein `mkfs.fat`, `mkfs.ext4`, `unsquashfs`, `rsync`, `grub-install`, `efibootmgr` mandatory verify karo |
| **2** | `grub-install: error: cannot find a device for /boot/efi (is /dev mounted?)` | Calamares mein `mount.conf` file hi nahi thi, isliye chroot mein `/dev`, `/dev/pts`, `/proc`, `/sys`, `/run/udev`, `efivarfs` bind-mount nahi hue | Debian Live ka working `calamares-settings-debian` `mount.conf` kabhi mat delete/overwrite karo |
| **3** | Installed disk had empty `/boot` (no kernel/initrd/GRUB theme) | `mksquashfs` command mein `-e boot` flag laga tha jisne `/boot` ko squashfs se bahar kar diya | `mksquashfs` mein **kabhi bhi `-e boot` mat lagana** |
| **4** | `grub-install` UEFI Secure Boot / NVRAM exit code 1 | `shim-signed` + `grub-efi-amd64-signed` unsigned custom kernel ke saath clash hue aur kuch motherboards/OVMF par `efibootmgr` NVRAM write fail hua | `installEFIFallback: true` rakho; unsigned custom kernel par `--no-uefi-secure-boot` + `--removable --no-nvram` fallback rakho (ya Secure Boot ON support ke liye signed Debian kernel rakho) |
| **5** | Install ke baad reboot par Calamares dobara khul gaya (`There are no partitions to install on`) | `settings.conf` mein `instances:` block missing tha, isliye `shellprocess@hikmah-postinstall` run hi nahi hua aur live user + autologin + Calamares system mein reh gaye | Debian Live ka built-in `packages` + `removeuser` Calamares flow preserve karo; agar custom `shellprocess@id` use karo to `instances:` mapping mandatory hai |
| **6** | `Missing variables are: pkg,pkg` & `Calamares Initialization Failed` | Calamares `shellprocess` YAML mein bash `$pkg` variable likhne par Calamares usko internal variable samajh kar fail karta hai; inline YAML edits indentation tod dete hain | **GOLDEN RULE:** Calamares YAML ke andar kabhi bash `$variable` ya loop mat likho. Poora script `/usr/local/sbin/hikmah-postinstall` mein rakho aur YAML mein sirf ek line call karo: `- /usr/local/sbin/hikmah-postinstall` |
| **7** | Real PC par `error: invalid magic number` / `you need to load the kernel first` | Manual file manager cut-paste/cancel ya bina `sync` ke pendrive nikalne se ISO corrupt write hui; UNetbootin bootloader tod deta hai | **UNetbootin kabhi use mat karo.** Hamesha **Ventoy** (ya `dd`) use karo, copy ke baad mandatory `sync` + `sha256sum -c` (`OK`) verify karo |
| **8** | Bare-metal laptop par Wi-Fi detect nahi hua + kuch XFCE settings missing | `minbase` mein `wpasupplicant`, `wireless-regdb`, aur complete non-free Wi-Fi firmwares (`atheros`, `mediatek`, `brcm80211`, etc.) missing the; custom kernel mein kuch Wi-Fi modules bhi check karne honge | Official Debian 13 Live XFCE base use karo jisme full NetworkManager + `wpasupplicant` + all `non-free-firmware` + XFCE settings stack pre-configured hai |
| **9** | Manual Partitioning mein `Erase disk` gayab + `Next` button blocked | Pehle ke adhure install ka swap/mount active reh gaya tha; UEFI manual mode mein `/boot/efi` (FAT32 + `boot` flag) aur `/` (ext4) dono set hone zaroori hain | Reinstall se pehle `swapoff -a` aur unmount karo |
| **10** | QEMU testing blind spots (Legacy BIOS pass, UEFI fail; slow TCG + invisible cursor) | QEMU default Legacy BIOS boot karta hai jabki real laptops UEFI hote hain; bina KVM ke `-vga virtio` cursor gayab karta hai | Hamesha **UEFI (`-bios /usr/share/ovmf/OVMF.fd`)** mein test karo; installed disk boot karte waqt `-cdrom` hatao; bina KVM ke `-vga std -usb -device usb-tablet` use karo |

---

## 3. Beta 2 Strategy — Official Debian 13 Live XFCE Remaster

### Why NOT Debian `netinst.iso`?
- `netinst` ISO mein **Live Desktop (`filesystem.squashfs`) aur Calamares nahi hota**.
- Woh purane `debian-installer` (d-i) par chalta hai jo installation ke waqt internet se Debian mirrors ke packages download karta hai — offline custom OS install aur custom branding ke liye wrong base hai.

### Why Official `debian-live-13.x.x-amd64-xfce.iso`?
- **100% Working Calamares Out-of-the-Box:** Partitioning, UEFI/BIOS GRUB, auto-removal of Calamares, aur live user cleanup sab Debian developers dwara pre-tested hai.
- **100% Working Hardware & Wi-Fi:** Full `NetworkManager`, `wpasupplicant`, Bluetooth, PipeWire/Audio, Touchpad, Keyboard, Display, Accessibility, aur saare `non-free-firmware` packages pre-installed.
- **Exact Same Core Stack:** Hikmah OS already `xfwm4`, `xfdesktop`, `thunar`, aur `lightdm` use karta hai — zero wasted effort.

### Remastering Plan (Keep vs Remove vs Inject)

1. **KEEP (Touch mat karo taaki stability 100% rahe):**
   - `NetworkManager`, `wpasupplicant`, `wireless-regdb`, all `firmware-*` packages
   - `calamares` + `calamares-settings-debian` (sirf branding + `allowWeakPasswords` customize karenge, core `mount`/`bootloader`/`packages`/`removeuser` modules intact rakhenge)
   - `xorg`, `lightdm`, `xfwm4`, `xfdesktop`, `thunar`, `xfce4-settings`, PipeWire/PulseAudio, Bluetooth, `cups`/printing basics
2. **REMOVE (Debian XFCE Bloat Cleanup):**
   - `xfce4-panel`, `xfce4-whiskermenu-plugin`, `lightdm-gtk-greeter` (replace with Hikmah Shell & `hikmah-greeter`)
   - Heavy/unwanted default apps: LibreOffice, GIMP, Firefox-ESR (optional), Thunderbird, XFCE games/extras, Debian wallpapers/branding packages
   - Unwanted `.desktop` launcher entries hidden (`NoDisplay=true`)
3. **INJECT (Hikmah OS 2.0 Zahida Identity):**
   - Custom Kernel `6.12.122-hikmah-zahida` (IMPORTANT: Verify Wi-Fi drivers on real laptop; optionally keep Debian stock signed kernel as fallback entry or Secure Boot option!)
   - All native Hikmah C/GTK3 apps from `cobragolem-tech/hikmahos`
   - Full-HD GRUB2 Dark Theme (`v1.1.0`) + Plymouth Neon Splash (`v1.0.0`)
   - `/etc/os-release`, `/etc/lsb-release`, `/etc/issue`, icons, wallpapers, `xfwm4.xml` (1 workspace + snapping ON), `neofetch`/`fastfetch` config
   - Calamares Hikmah Branding (`branding/hikmah/`: logo, welcome screen, dark `stylesheet.qss`, slides)
   - Single clean post-install script `/usr/local/sbin/hikmah-postinstall` (zero `$var` in YAML!)

---

## 4. Mandatory Pre-Release Checklist (Before Any GitHub Release Upload)

- [ ] ISO unpacked/repacked WITHOUT `-e boot`
- [ ] `sha256sum` generated inside ISO folder (relative filename so `sha256sum -c` works on any PC)
- [ ] **QEMU UEFI (OVMF)** Live Boot → GRUB2 HD theme → Plymouth → Live Desktop (passwordless)
- [ ] **QEMU UEFI (OVMF)** Full Calamares "Erase disk" Install → **All done.** (zero errors)
- [ ] **QEMU UEFI (OVMF)** Installed Disk Boot (NO `-cdrom`) → Hikmah GRUB2 → Plymouth → `hikmah-greeter` (new user, NO live user, NO Calamares)
- [ ] **Real Laptop (Ventoy)** → `cp` + `sync` + `sha256sum -c` OK → Wi-Fi scan/connect, Audio, Brightness, Touchpad, `uname -r`, `neofetch`, Hikmah Store check
- [ ] Only AFTER all checks pass → `gh release upload --clobber`
