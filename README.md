# Humanity OS

Humanity OS is an open source operating system. It runs on the BSD kernel, is built from **GhostBSD stable-15** (FreeBSD 15.2), and its desktop is **KDE Plasma 6.8**. On computers where Plasma cannot run (no Intel/AMD GPU, for example a virtual machine), **Xfce** starts instead, automatically.

- **Kernel and base system:** the GhostBSD source (`src/`), renamed to Humanity OS.
- **Package manager:** GhostBSD's `pkg` and its repository (`pkg.ghostbsd.org`). GPU drivers come from FreeBSD's `kmods` repository, which is built for 15.2.
- **Drivers taken from Linux:** these run through **LinuxKPI**, a Linux kernel API layer inside the BSD kernel.
  - GPU: `drm-612-kmod` (Intel i915, AMD amdgpu, radeon). The `humanity_gpu` rc script detects the GPU at boot and loads the right driver.
  - WiFi: iwlwifi (Intel), rtw88/rtw89 (Realtek), ath10k (Qualcomm), mt76 (MediaTek). ath11k and ath12k do not build yet: LinuxKPI lacks some functions they need (`dma_rmb`, `tx_bss_conf` and others).
  - Firmware: `gpu-firmware-kmod`, `wifi-firmware-kmod`, taken from linux-firmware.
  - Webcams and DVB: `webcamd`, which runs Linux V4L drivers in userspace.
  - Running Linux applications: `linux64` and `linux_base-rl9`.

> **Why the Linux drivers are not copied over as they are:** Linux drivers are written against the Linux kernel's own API and are licensed GPLv2. The only practical way to run them on a BSD kernel is LinuxKPI, which is also what FreeBSD and GhostBSD do. `tools/linux-driver-sync.sh` brings in drivers from a newer Linux release.

## At a glance

| | |
|---|---|
| Latest version | 1.1 (experimental) |
| Base | GhostBSD stable-15 (FreeBSD 15.2), `HUMANITY` kernel |
| Desktop | KDE Plasma 6.8 (Wayland); Xfce when there is no Intel/AMD GPU |
| Login | SDDM |
| Packages | about 1,280, managed with `pkg` (GhostBSD repository) |
| Installed file system | ZFS (whole disk or your own partitions), optional GELI encryption |
| Linux drivers | through LinuxKPI: Intel/AMD GPUs; Intel, Realtek, Qualcomm and MediaTek WiFi |
| Linux applications | `linux64` + Rocky Linux 9 base (`linux_base-rl9`) |
| ISO | 7.6 GB as one file (split into parts under 2 GB on the Releases page), boots on UEFI and BIOS |

## System requirements

| | Minimum | Recommended |
|---|---|---|
| CPU | 64-bit Intel or AMD (amd64) | 4 cores or more |
| RAM | 4 GB | 8 GB (for KDE Plasma) |
| Disk (to install) | 20 GB | 40 GB or more |
| USB stick (live/installer) | 8 GB | 16 GB |
| GPU | any (Xfce runs) | Intel or AMD (KDE Plasma runs) |
| Firmware | UEFI or legacy BIOS | UEFI |

Where these numbers come from:

- **Disk:** a fresh install uses 11.2 GB on ZFS, and the installer adds 5 GB of swap by default: about 16 GB in total. With room for your own files and new packages, 20 GB is the minimum. The install was tested on a 40 GB disk.
- **RAM:** in QEMU with 5 GB of RAM, the live system, the installer, the install itself and the installed Xfce desktop all ran. Less RAM has not been tested yet. The live system keeps `/etc`, `/var` and `/home` in RAM, so do not run it with less than 4 GB. KDE Plasma (Wayland) has not been tested on real hardware yet, so 8 GB is assumed for it.
- **USB:** the ISO is 7.6 GB, so it fits on an 8 GB stick.
- **Internet:** not needed to install: the installer copies everything from the USB stick. It is needed later for updates and new packages.

## Screenshots (QEMU)

| Boot menu | Xfce desktop (no GPU) | System information |
|---|---|---|
| ![boot menu](docs/screenshots/boot-menu.png) | ![Xfce desktop](docs/screenshots/xfce-desktop.png) | ![system info](docs/screenshots/system-info.png) |

QEMU has no Intel/AMD GPU, so there is no KDE Plasma screenshot here (see "Known limitations" below).

## Download the ISO

From the [Releases](https://github.com/mdshifatahasan1/humanity-os/releases) page.

The ISO is about 7.6 GB. A file on a GitHub release cannot be larger than 2 GB, so the ISO comes in parts (`HumanityOS-1.1-amd64.iso.part-aa`, `-ab`, …). Download all parts into one folder, join them, then check the checksum.

On Linux or macOS:

```bash
cat HumanityOS-1.1-amd64.iso.part-* > HumanityOS-1.1-amd64.iso
```

```bash
sha256sum -c HumanityOS-1.1-amd64.iso.sha256
```

On Windows (Command Prompt):

```bat
copy /b HumanityOS-1.1-amd64.iso.part-aa + HumanityOS-1.1-amd64.iso.part-ab + HumanityOS-1.1-amd64.iso.part-ac + HumanityOS-1.1-amd64.iso.part-ad HumanityOS-1.1-amd64.iso
```

To write it to a USB stick (8 GB or larger; **everything on the stick is erased**, so give the right device in `of=`):

```bash
sudo dd if=HumanityOS-1.1-amd64.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

On Windows, Rufus (DD mode) or balenaEtcher also work. It boots on both UEFI and legacy BIOS computers.

The live system logs in by itself as the `humanity` user (no password). root's password is empty too.

## Installing to disk

On the live desktop, click **Install Humanity OS** (it is also in the System section of the menu). The installer can erase a whole disk and install Humanity OS on ZFS, or you can choose "Custom" and set up partitions yourself. **All data on the disk you choose is erased.**

After the install, the first boot shows a setup: language, keyboard, time zone, then the admin user's name and password. root gets the same password. Then the login screen appears; choose "Plasma (Wayland)" if you have an Intel/AMD GPU, otherwise "Xfce Session". The admin user can run `sudo` with their own password.

## What has been tested so far

| | Status |
|---|---|
| Kernel (`HUMANITY`) build with clang 20 | ✅ 0 errors, 868 modules |
| Base system (buildworld) | ✅ |
| Installing 1,278 packages | ✅ none left out |
| UEFI and BIOS boot in QEMU, "Welcome to Humanity OS" boot menu | ✅ |
| Live layout (`/etc`, `/var`, `/home` in memory, compressed `/usr/local` joined from parts and mounted) | ✅ |
| Automatic login from SDDM to the Xfce desktop on a machine without a GPU | ✅ (`scfb` on UEFI, `vesa` on BIOS) |
| KDE Plasma (Wayland) on a real Intel/AMD GPU | ⬜ not tested on real hardware yet |
| WiFi drivers on real hardware | ⬜ only compiled |
| Install to disk (whole-disk ZFS, UEFI), first-boot setup, login with password | ✅ in QEMU |

### Known limitations

- **KDE Plasma 6.8 needs an Intel or AMD GPU.** Plasma 6.8 runs only on Wayland, and KWin needs a DRM render device (`/dev/dri/renderD128`) to start. On FreeBSD that comes only from the i915/amdgpu/radeon drivers in `drm-kmod`. So Plasma does not run in virtual machines (QEMU, VirtualBox, VMware) or on NVIDIA cards; Xfce starts there instead.
- KDE's older X11 version (`plasma6lts`) is in the GhostBSD repository, but its files conflict with the libraries of dolphin, okular and others, so it could not be used.
- `uname -s` still shows `FreeBSD`. This is on purpose: changing it would break `pkg`'s ABI match, and GhostBSD packages would no longer install.

## What is in this repository

| Path | What |
|---|---|
| `src/` | GhostBSD source with the Humanity changes (see `git log -- src`) |
| `src/sys/amd64/conf/HUMANITY` | Humanity kernel config |
| `branding/make_images.py` | script that makes the boot logo and brand images |
| `iso/packages.txt` | list of KDE Plasma, Xfce, driver and application packages |
| `iso/overlay/` | rc.conf, loader.conf, SDDM, GPU autodetection, live boot script, the installer's copy script (`humanity-install-copy`) |
| `iso/build-iso.sh` | script that builds the ISO (runs on FreeBSD/GhostBSD) |
| `tools/build-vm.sh` | creates and runs a FreeBSD 15.2 build VM on Linux (KVM) |
| `tools/test-iso.sh` | boots the ISO in QEMU and takes screenshots |
| `tools/cross-build-kernel.sh` | cross-builds the kernel on a Linux machine |
| `tools/linux-driver-sync.sh` | compares WiFi drivers with a Linux tarball and imports them |

## What was changed in the source

1. **Name and branding:** the boot loader logo and menu ("Welcome to Humanity OS"), `/etc/os-release` (`NAME="Humanity OS"`, `ID=humanity`, `ID_LIKE="ghostbsd freebsd"`), and the motd shown at login.
2. **Kernel:** the `HUMANITY` config, based on GENERIC, with LinuxKPI, USB audio and cuse enabled.
3. **Drivers:** ath10k and mt76 are now part of the build; they were in the source before but were not built. A typo in ath12k's Makefile was also fixed, but that driver stays disabled.

## Building it yourself

### 1. Kernel build on a Linux machine (optional)

```bash
sudo apt install clang-20 lld-20 llvm-20 libarchive-dev libbz2-dev flex bison m4 libssl-dev
```

```bash
tools/cross-build-kernel.sh
```

This needs clang 19 or newer; with clang 18 the dtrace module does not build. Result: `kernel-HUMANITY.tar`. When it exists, `build-iso.sh` does not build the kernel again.

### 2. Build VM (on Linux, needs KVM)

Building the ISO needs FreeBSD. On Linux, this script creates a FreeBSD 15.2 VM (a disk that grows up to 90 GB, 7 GB RAM, 8 CPUs; change them with `MEM=` and `CPUS=`):

```bash
tools/build-vm.sh setup
```

```bash
tools/build-vm.sh start
```

```bash
tools/build-vm.sh sync
```

On a GhostBSD or FreeBSD 15 machine no VM is needed; run the next step directly.

### 3. Building the ISO

```bash
tools/build-vm.sh ssh 'cd /humanity-os && sh iso/build-iso.sh all'
```

The steps can also be run separately: `world` (base system build, ~2 hours), `iso` (package install and ISO, ~30 minutes), `repack` (after changing only overlay files outside `/usr/local`, such as `/etc`; ~3 minutes), `relocal` (after changing something inside `/usr/local`: unpacks the compressed image instead of reinstalling the packages, applies the change, compresses again). If the build disk is short of space, the big temporary file and the ISO can go on another disk: start the VM with `SCRATCH_DISK=/other/drive/scratch.qcow2 tools/build-vm.sh start`, `newfs` that disk inside the VM and mount it on `/scratch`, then run `SCRATCH=/scratch sh iso/build-iso.sh ...`. Result: `/humanity-os/build/HumanityOS-1.1-amd64.iso` inside the VM. To copy it to the host:

```bash
tools/build-vm.sh ssh 'cat /humanity-os/build/HumanityOS-1.1-amd64.iso' > build/HumanityOS-1.1-amd64.iso
```

The VM's disk file (`build/vm/disk.qcow2`) does not shrink when files inside are deleted. To give the space back to the host:

```bash
tools/build-vm.sh trim
```

### 4. Testing in QEMU

```bash
tools/test-iso.sh show uefi
```

With `start` it runs without a window; then take screenshots with `tools/test-iso.sh shot picture.png`.

To test an install, add a virtual disk (created if missing); after the install, boot from the disk alone:

```bash
DISK=build/test/disk.qcow2 tools/test-iso.sh show uefi
```

```bash
ISO=none DISK=build/test/disk.qcow2 tools/test-iso.sh show uefi
```

### 5. Bringing in newer drivers from Linux

```bash
tools/linux-driver-sync.sh /path/to/linux-7.3.9.tar.xz report
```

```bash
tools/linux-driver-sync.sh /path/to/linux-7.3.9.tar.xz import rtw89
```

`import` creates a new git branch. LinuxKPI is currently at the Linux 7.0 level (`LINUXKPI_VERSION=70000`), so drivers from 7.3 often need LinuxKPI updates as well. Always build and test after an import.

## License

`iso/`, `tools/`, `branding/` and this README: BSD 2-Clause (see `LICENSE`). Files in `src/` are under their own licenses (`src/COPYRIGHT`). Each package on the ISO is distributed under its own license.
