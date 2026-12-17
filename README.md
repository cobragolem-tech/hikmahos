# Hikmah OS 2.0 (Zahida Edition)

**Hikmah OS 2.0 (Zahida)** is an ultra-lean, fast, and native C/GTK3 Linux distribution built from scratch on a **~180 MB pure Debian 13 (Trixie) `minbase`** foundation — featuring a custom-compiled desktop kernel, zero bloat, and a complete in-house desktop shell and application suite.

> **Maintainer:** Mohammed Salim Ahmed ([Cobra Golem Tech](https://github.com/cobragolem-tech))  
> **App Store & Packages Repo:** [cobragolem-tech/hikmahstore](https://github.com/cobragolem-tech/hikmahstore)

---

## Official Releases

| Release | Tag | Type | Description |
| :--- | :--- | :--- | :--- |
| **[Hikmah OS 2.0 (Zahida) — Beta 1](https://github.com/cobragolem-tech/hikmahos/releases/tag/v2.0-beta1)** | `v2.0-beta1` | Pre-release | First public bootable Hybrid UEFI/BIOS ISO (~1 GB) with custom kernel, HD GRUB2, Calamares installer & full native app suite |
| **[Hikmah OS 2.0 Custom Kernel (Zahida)](https://github.com/cobragolem-tech/hikmahos/releases/tag/kernel-v2.0-zahida)** | `kernel-v2.0-zahida` | Kernel `.deb` | Official Debian 13 `linux-source` compiled as `6.12.122-hikmah-zahida` (`PREEMPT` + `1000Hz` desktop timer) |
| **[Hikmah OS 2.0 Snapshot (2026-12-15)](https://github.com/cobragolem-tech/hikmahos/releases)** | `v2.0-snapshot-20261215-1703` | Snapshot | Pre-beta development snapshot |
| **[Hikmah OS 2.0 (Zahida) — Phase 6 Snapshot](https://github.com/cobragolem-tech/hikmahos/releases)** | Phase 6 | Snapshot | Core desktop & shell milestone snapshot |

---

## Architecture & Key Highlights

* **180 MB Pure Minimal Base:** Built using `debootstrap --variant=minbase trixie` — zero `netinst` branding, zero `desktop-base`, zero XFCE bloat (`xfce4-panel`, `xfce4-session`, `xfce4-terminal`, `nm-applet` all purged).
* **Custom Kernel (`6.12.122-hikmah-zahida`):** Compiled via GitHub Actions with `PREEMPT` and `1000Hz` timer for snappy desktop responsiveness plus full multi-hardware Wi-Fi, GPU, and NVMe drivers.
* **Boot-to-Desktop Experience:**
  * **Full-HD GRUB2 Dark Theme (`v1.1.0`):** Crisp 16:9 dark sapphire bootloader menu with 3-slice rounded highlight pill and custom PF2 fonts.
  * **Zero-Flash Silent Plymouth Boot (`v1.0.0`):** Pitch-black OEM splash with glowing Hikmah OS animation.
  * **Hikmah Greeter (`v1.0.7`):** Windows 11 style 60fps swipe-up lock & login screen with live Acrylic blur, built-in dark On-Screen Keyboard (OSK), and instant `Super + L` PAM lock.
* **Pure X11 Session (`hikmah-session`):** Powered by `xfwm4` (window edge snapping ON, Workspaces removed) + `xfdesktop` + pure **Thunar** file manager.

---

## Native Hikmah OS Applications

All core desktop components are written in native **C / GTK3** and synced via [`hikmahstore`](https://github.com/cobragolem-tech/hikmahstore):

| Component | Version | Description |
| :--- | :--- | :--- |
| **Hikmah Store** (`hikmah-store`) | `v2.1.0` | Unified App Store with native Hikmah apps + full **Flathub** (~2,800+ apps), screenshots, ODRS star ratings/reviews, and real-time `%` PTY install progress |
| **Hikmah Settings** (`hikmah-settings`) | `v2.1.10` | One UI style system settings with live lock-wallpaper sync, profile photo/name manager, and bloat-free hardware controls |
| **Hikmah Taskbar / Start Menu / Control Center** | `v2.9.3` | Native C/GTK3 desktop shell with quick toggles, audio/network controls, and clean app launcher |
| **Hikmah Greeter** (`hikmah-greeter`) | `v1.0.7` | Animated swipe-up LightDM greeter & instant PAM screen locker |
| **Markaz Terminal** (`markaz`) | `v2.1.0` | Native VTE terminal with drag-scroll selection and `neofetch` Hikmah OS branding |
| **Hikmah Utilities** | Latest | Gallery, Camera, Screen Recorder, Snipping Tool, Clipboard Manager, Notes, Calculator, System Monitor |

---

## Installation Guide (Ventoy — Recommended)

**Ventoy** is the recommended method because it boots the ISO directly without extracting or breaking the Full-HD GRUB2 theme and live boot parameters. *(Avoid UNetbootin.)*

### 1. Download & Verify (SHA256)
Download both `HikmahOS-2.0-Zahida-Beta1-amd64.iso` and `HikmahOS-2.0-Zahida-Beta1-amd64.iso.sha256` from the [Beta 1 Release](https://github.com/cobragolem-tech/hikmahos/releases/tag/v2.0-beta1) into the same folder, then verify:

```bash
sha256sum -c HikmahOS-2.0-Zahida-Beta1-amd64.iso.sha256
```
Expected output: `HikmahOS-2.0-Zahida-Beta1-amd64.iso: OK`

### 2. Create Bootable USB
* **Ventoy (Preferred — Windows & Linux):**
  1. Install [Ventoy](https://www.ventoy.net/) onto your USB drive (one-time setup).
  2. Copy-paste `HikmahOS-2.0-Zahida-Beta1-amd64.iso` directly into the Ventoy partition.
  3. Boot from USB (`F12` / `F8` / `Esc`) → Select the ISO → **Boot in normal mode**.
* **Linux (`dd`):**
  ```bash
  sudo dd if=HikmahOS-2.0-Zahida-Beta1-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync && sync
  ```
* **Windows (Rufus):** Select the ISO → Click **Start** → Choose **"Write in DD Image mode"**.

### 3. Install to Disk
1. In BIOS/UEFI settings, set **Secure Boot = Disabled** (required for the unsigned custom `-hikmah-zahida` kernel).
2. Select **Try or Install Hikmah OS 2.0 (Zahida)** in GRUB.
3. The Live Desktop opens automatically and launches the **Calamares Installer** (or double-click `Install Hikmah OS 2.0` on the desktop).
4. Complete Region, Keyboard, Partition, and User setup → Click **Install** → Reboot and remove the USB drive.

---

## Build From Source (100% Pure GitHub Pipeline)

### Build the Complete Hybrid ISO (1 Command)
Pulls fresh clones of `hikmahos`, `hikmahstore`, and the custom `-hikmah-zahida` kernel directly from GitHub with zero local host dependencies:

```bash
curl -fsSL https://raw.githubusercontent.com/cobragolem-tech/hikmahos/main/iso-builder/build-hikmah-iso.sh -o /tmp/build-hikmah-iso.sh && sudo bash /tmp/build-hikmah-iso.sh
```

### Bootstrap on a Fresh Debian 13 Minimal Install (1 Command)
```bash
curl -fsSL https://raw.githubusercontent.com/cobragolem-tech/hikmahos/main/scripts/hikmah-bootstrap.sh | bash
```

### Custom Kernel Compilation
Trigger the automated cloud build in **GitHub Actions** → `Build Hikmah OS 2.0 Custom Kernel (Zahida)` (`.github/workflows/build-kernel.yml`) to compile and publish `linux-image-6.12.x-hikmah-zahida_amd64.deb` directly to GitHub Releases.

---

## Repository Structure

```text
hikmahos/
├── .github/workflows/   # Automated Debian 13 custom kernel builder (-hikmah-zahida)
├── iso-builder/         # Pure 180MB debootstrap hybrid ISO builder & Calamares branding
├── overlay/             # System configs (LightDM, Plymouth, GRUB2, X11, Neofetch, xfconf)
├── scripts/             # Bootstrap, polish, packaging & release automation scripts
├── src/                 # Native C/GTK3 source code for Hikmah OS apps & shell
└── RELEASE-NOTES-*.md   # Official release changelogs
```

---

## Feedback & Bug Reports

Found an issue on real hardware during Beta 1 testing? Open an issue here:  
**[github.com/cobragolem-tech/hikmahos/issues](https://github.com/cobragolem-tech/hikmahos/issues)**