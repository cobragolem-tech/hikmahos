# Hikmah OS 2.0 (Zahida) — Beta 1 Release

**Hikmah OS 2.0 (Zahida Edition)** ek ultra-lean, fast, aur native C/GTK3 Linux distribution hai jo **180 MB pure Debian 13 (Trixie) minbase** par build kiya gaya hai — zero bloat, custom-compiled desktop kernel, aur poora in-house app ecosystem ke saath.

---

## Key Highlights & Architecture

- **Pure Minimal Base:** Debian 13 (Trixie) `debootstrap --variant=minbase` (~180 MB base, zero `netinst` bloat, zero third-party clutter).
- **Custom Kernel:** `6.12.122-hikmah-zahida` (`PREEMPT` + `1000Hz` responsive desktop timer + full multi-hardware Wi-Fi/GPU drivers).
- **Boot & Login Experience:**
  - **Full-HD GRUB2 Dark Theme (`v1.1.0`):** Crisp 16:9 dark sapphire bootloader menu.
  - **Zero-Flash Silent Plymouth Boot (`v1.0.0`):** Pitch-black OEM splash with glowing Hikmah OS animation.
  - **Hikmah Greeter (`v1.0.7`):** Windows 11 style 60fps swipe-up lock & login screen with live Acrylic blur, built-in dark OSK, and instant `Super + L` PAM lock.
- **Native Hikmah Desktop & Apps:**
  - **Pure X11 Session (`hikmah-session`):** Powered by `xfwm4` (edge snapping ON, Workspaces removed) + `xfdesktop` + pure **Thunar** file manager.
  - **Hikmah Taskbar, Start Menu & Control Center (`v2.9.3`):** Fast native C/GTK3 shell.
  - **Hikmah Store (`v2.1.0`):** Unified App Store with official Hikmah OS apps + full **Flathub** (~2,800+ apps), developer screenshots, ODRS star ratings/reviews, and real-time `%` install progress.
  - **Hikmah Settings (`v2.1.10`):** Clean One UI style settings with live lock-wallpaper sync, profile photo/name manager, and `485px` responsive layout.
  - **Markaz Terminal (`v2.1.0`):** Custom native terminal with drag-scroll selection and `neofetch` Hikmah branding.
  - **Built-in Native Utilities:** Gallery, Camera, Screen Recorder, Snipping Tool, Clipboard Manager, Notes, Calculator, and System Monitor.

---

## Download & Verify (SHA256)

Release assets se dono files ek hi folder mein download karein:
1. `HikmahOS-2.0-Zahida-Beta1-amd64.iso`
2. `HikmahOS-2.0-Zahida-Beta1-amd64.iso.sha256`

Verify karne ke liye (Linux/macOS terminal):

    sha256sum -c HikmahOS-2.0-Zahida-Beta1-amd64.iso.sha256

Output mein **`HikmahOS-2.0-Zahida-Beta1-amd64.iso: OK`** aana chahiye.

---

## Bootable USB Kaise Banayein (Ventoy — Recommended)

**Ventoy** sabse best aur safe method hai kyunki isme ISO extract nahi hota — Full-HD GRUB2 theme, UEFI/BIOS hybrid boot, aur Live flags 100% intact rehte hain. *(Note: UNetbootin use na karein.)*

### Method 1: Ventoy (Preferred — Windows & Linux)
1. [ventoy.net](https://www.ventoy.net/) se latest **Ventoy** download karke apni pendrive mein install karein (sirf ek baar).
2. Pendrive mein jo **Ventoy** partition show hoga, usme seedha `HikmahOS-2.0-Zahida-Beta1-amd64.iso` file **copy-paste** kar dein.
3. PC restart karein aur Boot Menu (`F12` / `F8` / `Esc`) se apni Ventoy USB select karein.
4. Ventoy menu mein **`HikmahOS-2.0-Zahida-Beta1-amd64.iso`** choose karein -> **Boot in normal mode**.

### Method 2: Alternative (Linux `dd` / Windows Rufus)
- **Linux (`dd`):**

      sudo dd if=HikmahOS-2.0-Zahida-Beta1-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync && sync

  *(Apni pendrive ka exact naam `lsblk` se check karke `sdX` ki jagah daalein.)*
- **Windows (Rufus):** ISO select karke **Start** dabayein aur popup mein **"Write in DD Image mode"** select karein.

---

## Installation Steps (BIOS & Calamares)

1. **BIOS Setting:** Boot karne se pehle BIOS/UEFI mein **Secure Boot = Disabled** kar dein (custom `-hikmah-zahida` kernel ke liye zaroori hai).
2. **Live Boot:** GRUB menu mein **`Try or Install Hikmah OS 2.0 (Zahida)`** select karein. System bina kisi password ke seedha Live Desktop par boot hoga.
3. **Install to Disk:** Desktop par **Calamares Installer** automatically open ho jayega (ya Desktop icon `Install Hikmah OS 2.0` par click karein).
4. Apna Region, Keyboard, Disk Partition, aur Username/Password set karke **Install** click karein.
5. Installation complete hone par **Restart now** tick karein, pendrive nikal lein, aur apne naye **Hikmah OS 2.0 (Zahida)** mein boot karein!

---

## Beta 1 Testing Notes
- Yeh **First Public Beta (`v2.0-beta1`)** hai — real hardware par Wi-Fi, Audio, Touchpad, Brightness, aur Hikmah Store test karein.
- Bug reports aur feedback: https://github.com/cobragolem-tech/hikmahos/issues

*Built with dedication by **Mohammed Salim Ahmed (Cobra Golem Tech)**.*
