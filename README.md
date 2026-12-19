# Hikmah OS 2.0 (Zahida Edition)

**Hikmah OS 2.0 (Zahida)** is a fast, bloat-free, native **C / GTK3** Linux distribution engineered on a stripped **Debian 13.8 (Trixie) Live XFCE** foundation — combining full out-of-the-box hardware/Wi-Fi compatibility, a custom-compiled low-latency desktop kernel, and an in-house Windows-inspired desktop shell and native application suite.

> **Maintainer:** Mohammed Salim Ahmed ([Cobra Golem Tech](https://github.com/cobragolem-tech))  
> **App Store & Packages Repo:** [cobragolem-tech/hikmahstore](https://github.com/cobragolem-tech/hikmahstore)  
> **Direct Full ISO Mirror (Hugging Face):** [cobragolem/hikmah-os](https://huggingface.co/datasets/cobragolem/hikmah-os/tree/main)

---

## Official Releases

| Release | Tag | Type | Description |
| :--- | :--- | :--- | :--- |
| **[Hikmah OS 2.0 (Zahida) — Beta 1](https://github.com/cobragolem-tech/hikmahos/releases/tag/v2.0-beta1)** | `v2.0-beta1` | **Latest Release** | Bootable Hybrid UEFI + BIOS ISO (2.8 GB) with dual-kernel boot, full Wi-Fi/hardware firmware, Calamares installer, Hikmah Shell & full native C/GTK3 app suite |
| **[Hikmah OS 2.0 Custom Kernel (Zahida)](https://github.com/cobragolem-tech/hikmahos/releases/tag/kernel-v2.0-zahida)** | `kernel-v2.0-zahida` | Kernel `.deb` | Official Debian 13 `linux-source` compiled as `6.12.122-hikmah-zahida` (`PREEMPT` + `1000Hz` desktop timer) |

---

## Download Hikmah OS 2.0 (Zahida) — Beta 1

### Option 1: Direct Full ISO Download — Recommended (Single File, No Merging)
Download the complete **2.8 GB** Hybrid UEFI + BIOS ISO in one click from Hugging Face:

👉 **[Download HikmahOS-2.0-Zahida-Beta1-amd64.iso (2.8 GB — Direct Link)](https://huggingface.co/datasets/cobragolem/hikmah-os/resolve/main/HikmahOS-2.0-Zahida-Beta1-amd64.iso?download=true)**

### Option 2: GitHub Mirror (Split Parts — Merge After Download)
GitHub limits single release files to 2 GB, so the [Beta 1 Release](https://github.com/cobragolem-tech/hikmahos/releases/tag/v2.0-beta1) also hosts the ISO in two parts (`partaa` + `partab`) along with the `.sha256` checksum.

1. Download all 3 files (`partaa`, `partab`, and `.sha256`) into the same folder.
2. Merge both parts into a single `.iso` file:

**Linux / macOS (Terminal):**
```bash
cat HikmahOS-2.0-Zahida-Beta1-amd64.iso.part* > HikmahOS-2.0-Zahida-Beta1-amd64.iso
sha256sum -c HikmahOS-2.0-Zahida-Beta1-amd64.iso.sha256
```

**Windows (Command Prompt / CMD):**
```cmd
copy /b HikmahOS-2.0-Zahida-Beta1-amd64.iso.partaa + HikmahOS-2.0-Zahida-Beta1-amd64.iso.partab HikmahOS-2.0-Zahida-Beta1-amd64.iso
certutil -hashfile HikmahOS-2.0-Zahida-Beta1-amd64.iso SHA256
```

### SHA256 Verification
```text
21ad4e78cee23d39621817cb8b163cc6f8a1eb245847d53474e39915033d1b90  HikmahOS-2.0-Zahida-Beta1-amd64.iso
```
Expected verification output: `HikmahOS-2.0-Zahida-Beta1-amd64.iso: OK`

---

## Architecture & Key Highlights

- **Stripped Debian 13.8 (Trixie) Core:** Built by stripping official Debian 13.8 Live XFCE down to a clean desktop core — removing LibreOffice, Firefox-ESR, GIMP, `xfce4-panel`, `lightdm-gtk-greeter`, KDE System Settings, Fortune, and redundant bloat while keeping **100% of Debian's non-free Wi-Fi firmware, NetworkManager, Bluetooth, PipeWire audio, and hardware drivers** intact.
- **Dual-Kernel Boot Safety:**
  - **Default:** Custom **`6.12.122-hikmah-zahida`** kernel (`PREEMPT` + `1000Hz` timer) for responsive desktop performance.
  - **Fallback Entry:** Stock Debian **`6.12.117+deb13-amd64`** ("Compatibility Kernel — Wi-Fi Safe") built directly into GRUB for maximum hardware compatibility.
- **Boot-to-Desktop Experience:**
  - **Full-HD GRUB2 Dark Theme (`v1.1.0`):** Crisp 16:9 dark sapphire bootloader menu with 3-slice rounded highlight pill and custom PF2 fonts.
  - **Zero-Flash Silent Plymouth Boot (`v1.0.0`):** Pitch-black OEM splash with glowing Hikmah OS animation.
  - **Hikmah Greeter (`v1.0.7`):** Windows 11 style 60fps swipe-up lock & login screen with live Acrylic blur, built-in dark On-Screen Keyboard (OSK), and instant `Super + L` PAM lock.
- **Pure X11 Session (`hikmah-session`):** Powered by `xfwm4` (window edge snapping ON, single workspace) + `xfdesktop` + **Thunar** with pre-configured Home media folders (`Documents`, `Downloads`, `Music`, `Pictures/Screenshots`, `Pictures/Camera`, `Recordings`, `Videos`) and sidebar bookmarks.
- **Clean Start Menu & Settings Routing:** Real apps — including **Hikmah Store (Flatpak)** apps and nested **Wine `.exe`** programs — auto-fetch into the Start Menu, while all system settings categories stay cleanly organized inside **Hikmah Settings**.

---

## Native Hikmah OS Applications

All core desktop components are written in native **C / GTK3** and synced via [`hikmahstore`](https://github.com/cobragolem-tech/hikmahstore):

| Component | Version | Description |
| :--- | :--- | :--- |
| **Hikmah Store** (`hikmah-store`) | `v2.1.0` | Unified App Store with native Hikmah apps + full **Flathub** integration, screenshots, ratings/reviews, and live `%` install progress |
| **Hikmah Settings** (`hikmah-settings`) | `v2.1.10` | One UI style system settings with live lock-wallpaper sync, profile photo/name manager, and integrated Accessibility, Mouse, Keyboard, Power & Desktop controls |
| **Hikmah Taskbar / Start Menu / Control Center** | `v2.9.3+` | Native C/GTK3 desktop shell with Flatpak + recursive Wine `.exe` app discovery, quick toggles, audio/network controls, and keyboard navigation |
| **Hikmah Greeter** (`hikmah-greeter`) | `v1.0.7` | Animated swipe-up LightDM greeter & instant PAM screen locker |
| **Markaz Terminal** (`markaz`) | `v2.1.0` | Native VTE terminal with drag-scroll selection and `neofetch` / `fastfetch` Hikmah OS branding |
| **Hikmah Utilities** | Latest | Gallery, Camera, Voice/Screen Recorder, Snipping Tool, Clipboard & Emoji Manager, Notes, Calculator, Task Manager |

---

## Installation Guide (Ventoy — Recommended)

**Ventoy** is the recommended method because it boots the Hybrid ISO directly without extracting or breaking the Full-HD GRUB2 theme. *(Avoid UNetbootin.)*

### 1. Create Bootable USB
- **Ventoy (Preferred — Windows & Linux):**
  1. Install [Ventoy](https://www.ventoy.net/) onto your USB drive (one-time setup).
  2. Copy `HikmahOS-2.0-Zahida-Beta1-amd64.iso` directly into the Ventoy partition and wait for `sync` / safe eject.
  3. Boot from USB (`F12` / `F8` / `Esc`) → Select the ISO → **Boot in normal mode**.
- **Linux (`dd`):**
  ```bash
  sudo dd if=HikmahOS-2.0-Zahida-Beta1-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync && sync
  ```
- **Windows (Rufus):** Select the ISO → Click **Start** → Choose **"Write in DD Image mode"**.

### 2. Install to Disk
1. In BIOS/UEFI settings, set **Secure Boot = Disabled** (required for the custom `-hikmah-zahida` kernel).
2. Select **Hikmah OS 2.0 (Zahida) — Live & Install** in GRUB *(or Compatibility Kernel if needed for older hardware)*.
3. The Live Desktop opens automatically and launches the **Hikmah OS 2.0 Installer** (Calamares), or double-click **Install Hikmah OS 2.0** on the desktop.
4. Complete Region, Keyboard, Partition (**Erase disk** recommended), and User setup → Click **Install** → Wait for **All done.** → Reboot and remove the USB drive.
5. After installation, Calamares and all live components are automatically cleaned up — your PC boots directly into **Hikmah Greeter** with your new user account.

---

## Windows `.exe` Apps & Games Setup (Wine Guide)

Once Hikmah OS 2.0 is installed and booted, you can run Windows `.exe` programs and games using **Wine**. Any Windows software you install via Wine is **automatically detected by the Hikmah Start Menu** (`~/.local/share/applications/wine/Programs/`).

### 1. Enable 32-bit Support & Install Wine
Open **Markaz** terminal and run:
```bash
sudo dpkg --add-architecture i386
sudo apt update
sudo apt install -y wine wine32:i386 wine64 fonts-wine winetricks
```

### 2. Initialize Wine Prefix (One-Time Setup)
```bash
winecfg
```
- Wait a few seconds for Wine to create `~/.wine`.
- If prompted to install **Wine Mono** (for .NET apps) or **Wine Gecko** (for embedded web views), click **Install**.
- Set **Windows Version** to **Windows 10** and click **OK**.

### 3. Run or Install Any `.exe` File
Run an installer or portable `.exe` from Markaz:
```bash
wine ~/Downloads/setup.exe
```
*(Or right-click any `.exe` in Thunar → **Open With Other Application** → custom command: `wine`.)*

### 4. Optional: Windows Fonts, DirectX & Visual C++ Runtimes (For Games & Heavy Apps)
```bash
winetricks corefonts vcrun2022 dxvk
```
After installing any Windows program or game, open the **Hikmah Start Menu** and search its name — it will show up automatically!

---

## Build From Source & Custom Kernel

- **Custom Kernel Compilation:** Trigger **GitHub Actions** → `Build Hikmah OS 2.0 Custom Kernel (Zahida)` (`.github/workflows/build-kernel.yml`) to compile and publish `linux-image-6.12.x-hikmah-zahida_amd64.deb`.
- **Bootstrap on a Fresh Debian 13 Install:**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/cobragolem-tech/hikmahos/main/scripts/hikmah-bootstrap.sh | bash
  ```

---

## Repository Structure

```text
hikmahos/
├── .github/workflows/   # Automated Debian 13 custom kernel builder (-hikmah-zahida)
├── iso-builder/         # Hybrid ISO builder scripts & Calamares Hikmah branding
├── overlay/             # System configs (LightDM, Plymouth, GRUB2, X11, User Dirs, Neofetch)
├── scripts/             # Bootstrap, polish, packaging & release automation scripts
├── src/                 # Native C/GTK3 source code for Hikmah OS apps & shell
└── HIKMAH-OS-MASTER-NOTES.md
```

---

## Feedback & Bug Reports

Found an issue on real hardware? Open an issue here:  
**[github.com/cobragolem-tech/hikmahos/issues](https://github.com/cobragolem-tech/hikmahos/issues)**

