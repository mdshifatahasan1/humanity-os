# Humanity OS

Humanity OS একটা open source অপারেটিং সিস্টেম। এটা BSD kernel-এর উপর চলে, তৈরি হয়েছে **GhostBSD stable-15** (FreeBSD 15.2) থেকে, আর এর ডেস্কটপ হলো **KDE Plasma 6.8**। যে কম্পিউটারে Plasma চলতে পারে না (Intel/AMD GPU নেই, যেমন virtual machine), সেখানে নিজে থেকে **Xfce** চালু হয়।

- **Kernel আর base:** GhostBSD-এর সোর্স (`src/`), যার নাম পাল্টে Humanity OS করা হয়েছে।
- **Package manager:** GhostBSD-এর `pkg` আর তার repository (`pkg.ghostbsd.org`)। GPU driver আসে FreeBSD-এর `kmods` repository থেকে, কারণ সেটা 15.2-এর জন্য বানানো।
- **Linux থেকে নেওয়া driver:** এগুলো চলে **LinuxKPI**-এর মাধ্যমে, যেটা BSD kernel-এর ভেতরে Linux kernel API-এর একটা স্তর।
  - GPU: `drm-612-kmod` (Intel i915, AMD amdgpu, radeon)। `humanity_gpu` rc script বুটের সময় GPU চিনে নিজেই ঠিক driver লোড করে।
  - WiFi: iwlwifi (Intel), rtw88/rtw89 (Realtek), ath10k (Qualcomm), mt76 (MediaTek)। ath11k আর ath12k এখনো build হয় না, কারণ LinuxKPI-তে এদের দরকারি কিছু function (`dma_rmb`, `tx_bss_conf` ইত্যাদি) নেই।
  - Firmware: `gpu-firmware-kmod`, `wifi-firmware-kmod`। এগুলো linux-firmware থেকে নেওয়া।
  - Webcam আর DVB: `webcamd`, যেটা Linux-এর V4L driver userspace-এ চালায়।
  - Linux-এর app চালানোর জন্য: `linux64` আর `linux_base-rl9`।

> **কেন Linux-এর পুরো driver সরাসরি নেওয়া হয়নি:** Linux driver লেখা হয় Linux kernel-এর নিজস্ব API দিয়ে, আর সেগুলো GPLv2 লাইসেন্সের। BSD kernel-এ এগুলো চালানোর একমাত্র কার্যকর উপায় হলো LinuxKPI। FreeBSD আর GhostBSD-ও এভাবেই করে। `tools/linux-driver-sync.sh` দিয়ে নতুন Linux release থেকে driver এনে মেলানো যায়।

## এক নজরে

| বিষয় | তথ্য |
|---|---|
| সর্বশেষ version | 1.1 (পরীক্ষামূলক) |
| ভিত্তি | GhostBSD stable-15 (FreeBSD 15.2), `HUMANITY` kernel |
| ডেস্কটপ | KDE Plasma 6.8 (Wayland); Intel/AMD GPU না থাকলে Xfce |
| Login | SDDM |
| প্যাকেজ | প্রায় ১,২৮০টা, `pkg` দিয়ে (GhostBSD repository) |
| ইনস্টলের filesystem | ZFS (পুরো ডিস্ক বা নিজে partition), ইচ্ছে হলে GELI encryption |
| Linux driver | LinuxKPI দিয়ে: Intel/AMD GPU, Intel/Realtek/Qualcomm/MediaTek WiFi |
| Linux app | `linux64` + Rocky Linux 9 base (`linux_base-rl9`) |
| ISO | একটা ফাইলে ৭.৬ GB (Release-এ ২ GB-র টুকরোয়), UEFI আর BIOS দুটোতেই বুট |

## কম্পিউটারে কী লাগবে

| জিনিস | অন্তত | ভালো চলার জন্য |
|---|---|---|
| CPU | 64-bit Intel বা AMD (amd64) | ৪ core বা বেশি |
| RAM | ৪ GB | ৮ GB (KDE Plasma-র জন্য) |
| ডিস্ক (ইনস্টলের জন্য) | ২০ GB | ৪০ GB বা বেশি |
| USB (live/installer) | ৮ GB | ১৬ GB |
| GPU | যেকোনো (তখন Xfce চলে) | Intel বা AMD (KDE Plasma চলে) |
| Firmware | UEFI বা পুরোনো BIOS | UEFI |

এই হিসেব যেভাবে করা:

- **ডিস্ক:** নতুন ইনস্টলের পর সিস্টেম ZFS-এ ১১.২ GB নেয়। Installer নিজে থেকে আরও ৫ GB swap রাখে। তাই সব মিলিয়ে প্রায় ১৬ GB। নিজের ফাইল আর নতুন প্যাকেজের জায়গা ধরে অন্তত ২০ GB লাগে। পরীক্ষা হয়েছে ৪০ GB ডিস্কে।
- **RAM:** QEMU-তে ৫ GB RAM দিয়ে live system, installer, ইনস্টল আর ইনস্টল করা Xfce desktop, সবই চলেছে। এর কম RAM-এ এখনো পরীক্ষা হয়নি। Live system-এ `/etc`, `/var` আর `/home` RAM-এ থাকে, তাই live চালাতে ৪ GB-র কম না হওয়াই ভালো। KDE Plasma (Wayland) আসল হার্ডওয়্যারে এখনো পরীক্ষা হয়নি, তাই তার জন্য ৮ GB ধরা হয়েছে।
- **USB:** ISO ৭.৬ GB, তাই ৮ GB USB-তে ধরে যায়।
- **Internet:** ইনস্টলের জন্য লাগে না, কারণ installer USB থেকেই সব কপি করে। পরে update আর নতুন প্যাকেজের জন্য লাগে।

## Screenshot (QEMU)

| Boot menu | Xfce desktop (GPU ছাড়া) | সিস্টেমের তথ্য |
|---|---|---|
| ![boot menu](docs/screenshots/boot-menu.png) | ![Xfce desktop](docs/screenshots/xfce-desktop.png) | ![system info](docs/screenshots/system-info.png) |

QEMU-তে Intel/AMD GPU থাকে না, তাই এখানে KDE Plasma-র ছবি নেই (নিচে "জানা সীমাবদ্ধতা" দেখুন)।

## ISO ডাউনলোড

[Releases](https://github.com/mdshifatahasan1/humanity-os/releases) পাতা থেকে।

ISO-টা প্রায় ৭.৬ GB। GitHub Release-এ একটা ফাইল ২ GB-র বেশি হতে পারে না, তাই ISO কয়েকটা টুকরোয় দেওয়া আছে (`HumanityOS-1.1-amd64.iso.part-aa`, `-ab`, …)। সবগুলো টুকরো এক ফোল্ডারে নামিয়ে জোড়া লাগান, তারপর checksum মিলিয়ে নিন।

Linux বা macOS-এ:

```bash
cat HumanityOS-1.1-amd64.iso.part-* > HumanityOS-1.1-amd64.iso
```

```bash
sha256sum -c HumanityOS-1.1-amd64.iso.sha256
```

Windows-এ (Command Prompt):

```bat
copy /b HumanityOS-1.1-amd64.iso.part-aa + HumanityOS-1.1-amd64.iso.part-ab + HumanityOS-1.1-amd64.iso.part-ac + HumanityOS-1.1-amd64.iso.part-ad HumanityOS-1.1-amd64.iso
```

USB-তে লিখতে (৮ GB বা বড় USB; **USB-র সব ডেটা মুছে যাবে**, `of=`-এ ঠিক ডিভাইস দিন):

```bash
sudo dd if=HumanityOS-1.1-amd64.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

Windows-এ Rufus (DD mode) বা balenaEtcher দিয়েও লেখা যায়। UEFI আর পুরোনো BIOS, দুই ধরনের কম্পিউটারেই বুট হয়।

Live সিস্টেমে `humanity` user (password নেই) নিজে থেকে লগইন হয়ে যায়। root-এর password-ও খালি।

## ডিস্কে ইনস্টল

Live desktop-এ **Install Humanity OS** আইকনে ক্লিক করুন (মেনুর System অংশেও আছে)। Installer পুরো ডিস্ক মুছে ZFS দিয়ে Humanity OS বসায়, অথবা "Custom" বেছে নিজে partition ঠিক করা যায়। **যে ডিস্ক বাছবেন তার সব ডেটা মুছে যাবে।**

ইনস্টলের পর প্রথম বুটে একটা setup আসে: ভাষা, কিবোর্ড, সময় অঞ্চল, তারপর admin user-এর নাম আর password। root-এর password-ও সেটাই হয়। এরপর login পর্দা আসে; Intel/AMD GPU থাকলে "Plasma (Wayland)", না থাকলে "Xfce Session" বেছে নিন। Admin user `sudo` চালাতে পারে, নিজের password দিয়ে।

## এখন পর্যন্ত কী পরীক্ষা হয়েছে

| বিষয় | অবস্থা |
|---|---|
| Kernel (`HUMANITY`) clang 20 দিয়ে build | ✅ ০ error, ৮৬৮টা module |
| Base system (buildworld) | ✅ |
| ১,২৭৮টা প্যাকেজ ইনস্টল | ✅ কোনোটা বাদ পড়েনি |
| QEMU-তে UEFI আর BIOS বুট, "Welcome to Humanity OS" boot menu | ✅ |
| Live layout (`/etc`, `/var`, `/home` memory-তে, compress করা `/usr/local` টুকরো জুড়ে mount) | ✅ |
| GPU ছাড়া মেশিনে SDDM থেকে নিজে থেকে Xfce desktop-এ লগইন | ✅ (UEFI-তে `scfb`, BIOS-এ `vesa`) |
| আসল Intel/AMD GPU-তে KDE Plasma (Wayland) | ⬜ আসল হার্ডওয়্যারে এখনো পরীক্ষা হয়নি |
| WiFi driver আসল হার্ডওয়্যারে | ⬜ শুধু compile হয়েছে |
| ডিস্কে ইনস্টল (পুরো ডিস্ক ZFS, UEFI), প্রথম বুটের setup, password দিয়ে login | ✅ QEMU-তে |

### জানা সীমাবদ্ধতা

- **KDE Plasma 6.8-এর জন্য Intel বা AMD GPU লাগবে।** Plasma 6.8 শুধু Wayland-এ চলে, আর KWin চালু হতে একটা DRM render device (`/dev/dri/renderD128`) লাগে। FreeBSD-তে এটা আসে শুধু `drm-kmod`-এর i915/amdgpu/radeon driver থেকে। Virtual machine (QEMU, VirtualBox, VMware) আর NVIDIA কার্ডে তাই Plasma চলে না, সেখানে Xfce চালু হয়।
- KDE-র পুরোনো X11 version (`plasma6lts`) GhostBSD repository-তে আছে, কিন্তু dolphin, okular ইত্যাদির লাইব্রেরির সঙ্গে ফাইল-সংঘর্ষ হয়, তাই ব্যবহার করা যায়নি।
- `uname -s` এখনো `FreeBSD` দেখায়। এটা ইচ্ছে করেই রাখা হয়েছে, কারণ বদলালে `pkg`-এর ABI মিলবে না আর GhostBSD-এর প্যাকেজ ইনস্টল হবে না।

## ফোল্ডারে কী আছে

| পথ | কী |
|---|---|
| `src/` | GhostBSD সোর্স, Humanity-র পরিবর্তনসহ (`git log -- src` দেখুন) |
| `src/sys/amd64/conf/HUMANITY` | Humanity kernel config |
| `branding/make_images.py` | boot লোগো আর ব্র্যান্ড ছবি বানানোর স্ক্রিপ্ট |
| `iso/packages.txt` | KDE Plasma, Xfce, driver আর app প্যাকেজের তালিকা |
| `iso/overlay/` | rc.conf, loader.conf, SDDM, GPU autodetect, live boot script, ইনস্টলের কপি script (`humanity-install-copy`) |
| `iso/build-iso.sh` | ISO বানানোর স্ক্রিপ্ট (FreeBSD/GhostBSD-এ চালাতে হয়) |
| `tools/build-vm.sh` | Linux-এ FreeBSD 15.2 build VM বানানো আর চালানো (KVM) |
| `tools/test-iso.sh` | ISO QEMU-তে বুট করে screenshot নেওয়া |
| `tools/cross-build-kernel.sh` | Linux মেশিনে kernel cross-build |
| `tools/linux-driver-sync.sh` | Linux tarball-এর সঙ্গে WiFi driver মেলানো আর import করা |

## সোর্সে কী কী বদলানো হয়েছে

1. **নাম আর ব্র্যান্ডিং:** boot loader-এর লোগো আর মেনু ("Welcome to Humanity OS"), `/etc/os-release` (`NAME="Humanity OS"`, `ID=humanity`, `ID_LIKE="ghostbsd freebsd"`), আর লগইনের সময় দেখানো motd।
2. **Kernel:** `HUMANITY` config, যেটা GENERIC-এর উপর তৈরি। এতে LinuxKPI, USB audio আর cuse চালু করা আছে।
3. **Driver:** ath10k আর mt76 এখন build-এ যোগ হয়েছে। আগে এগুলো সোর্সে থাকলেও build হতো না। ath12k-এর Makefile-এর একটা টাইপোও ঠিক করা হয়েছে, তবে driver-টা বন্ধ আছে।

## নিজে build করার নিয়ম

### ১. Linux মেশিনে kernel build (ঐচ্ছিক)

```bash
sudo apt install clang-20 lld-20 llvm-20 libarchive-dev libbz2-dev flex bison m4 libssl-dev
```

```bash
tools/cross-build-kernel.sh
```

clang 19 বা তার নতুন version লাগবে, clang 18 দিয়ে dtrace module build হয় না। ফল: `kernel-HUMANITY.tar`। এটা থাকলে `build-iso.sh` kernel আবার build করে না।

### ২. Build VM (Linux-এ, KVM লাগবে)

ISO বানাতে FreeBSD লাগে। Linux-এ থাকলে এই স্ক্রিপ্ট একটা FreeBSD 15.2 VM বানিয়ে দেয় (৯০ GB পর্যন্ত বাড়ে এমন ডিস্ক, ৭ GB RAM, ৮ CPU; `MEM=` আর `CPUS=` দিয়ে বদলানো যায়):

```bash
tools/build-vm.sh setup
```

```bash
tools/build-vm.sh start
```

```bash
tools/build-vm.sh sync
```

GhostBSD বা FreeBSD 15 মেশিনে থাকলে VM লাগবে না, সরাসরি নিচের ধাপ চালান।

### ৩. ISO বানানো

```bash
tools/build-vm.sh ssh 'cd /humanity-os && sh iso/build-iso.sh all'
```

ধাপগুলো আলাদাও চালানো যায়: `world` (base system build, ~২ ঘণ্টা), `iso` (প্যাকেজ ইনস্টল আর ISO, ~৩০ মিনিট), `repack` (শুধু `/etc`-এর মতো overlay বদলালে, ~৩ মিনিট), `relocal` (`/usr/local`-এর ভেতরে কিছু বদলালে: প্যাকেজ আবার না বসিয়ে compress করা ছবিটা খুলে, বদলে, আবার compress করে)। Build ডিস্কে জায়গা কম থাকলে বড় অস্থায়ী ফাইল আর ISO অন্য ডিস্কে রাখা যায়: VM `SCRATCH_DISK=/অন্য/drive/scratch.qcow2 tools/build-vm.sh start` দিয়ে চালু করুন, VM-এর ভেতরে সেই ডিস্ক `newfs` করে `/scratch`-এ mount করুন, তারপর `SCRATCH=/scratch sh iso/build-iso.sh ...`। ফল: VM-এর ভেতরে `/humanity-os/build/HumanityOS-1.1-amd64.iso`। Host-এ আনতে:

```bash
tools/build-vm.sh ssh 'cat /humanity-os/build/HumanityOS-1.1-amd64.iso' > build/HumanityOS-1.1-amd64.iso
```

VM-এর ডিস্ক ফাইল (`build/vm/disk.qcow2`) ভেতরে ফাইল মুছলেও ছোট হয় না। Host-এ জায়গা ফেরত পেতে:

```bash
tools/build-vm.sh trim
```

### ৪. QEMU-তে পরীক্ষা

```bash
tools/test-iso.sh show uefi
```

`start` দিলে জানালা ছাড়াই চলে, তখন `tools/test-iso.sh shot ছবি.png` দিয়ে screenshot নেওয়া যায়।

ইনস্টল পরীক্ষা করতে একটা virtual ডিস্ক যোগ করুন (না থাকলে নিজেই বানায়), ইনস্টলের পর শুধু ডিস্ক থেকে বুট করুন:

```bash
DISK=build/test/disk.qcow2 tools/test-iso.sh show uefi
```

```bash
ISO=none DISK=build/test/disk.qcow2 tools/test-iso.sh show uefi
```

### ৫. Linux থেকে নতুন driver আনা

```bash
tools/linux-driver-sync.sh /path/to/linux-7.3.9.tar.xz report
```

```bash
tools/linux-driver-sync.sh /path/to/linux-7.3.9.tar.xz import rtw89
```

`import` নতুন একটা git branch বানায়। তবে LinuxKPI এখন Linux 7.0 লেভেলে আছে (`LINUXKPI_VERSION=70000`), তাই 7.3-এর driver আনলে প্রায়ই LinuxKPI-ও আপডেট করতে হয়। import করার পর অবশ্যই build করে পরীক্ষা করুন।

## লাইসেন্স

`iso/`, `tools/`, `branding/` আর এই README: BSD 2-Clause (`LICENSE` দেখুন)। `src/`-এর ফাইলগুলো তাদের নিজস্ব লাইসেন্সে (`src/COPYRIGHT`)। ISO-র ভেতরের প্রতিটি প্যাকেজ তার নিজের লাইসেন্সে বিতরণ হয়।
