#!/bin/sh
#
# cross-build-kernel.sh -- build the HUMANITY kernel and its modules
# (including the LinuxKPI WiFi drivers) on a Linux machine, to check that
# the tree compiles before going to a GhostBSD/FreeBSD build host.
#
# Needs (Ubuntu/Debian/Mint):
#   sudo apt install clang-20 lld-20 llvm-20 libarchive-dev libbz2-dev \
#       flex bison m4 libssl-dev
#
# Usage: tools/cross-build-kernel.sh [jobs]
#
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
JOBS=${1:-$(nproc)}
OBJ=$ROOT/build/obj
mkdir -p "$OBJ"
export MAKEOBJDIRPREFIX=$OBJ

# clang 19+ is required: clang 18 does not know the "erets" instruction used
# in sys/cddl/dev/dtrace/amd64/dtrace_asm.S. Order: $LLVMBIN, the copy
# unpacked in build/toolchain, then the system's /usr/lib/llvm-*.
if [ -z "${LLVMBIN:-}" ]; then
	for d in "$ROOT"/build/toolchain/usr/lib/llvm-*/bin \
	    $(ls -d /usr/lib/llvm-*/bin 2>/dev/null | sort -rV); do
		[ -x "$d/clang" ] && [ -x "$d/ld.lld" ] && { LLVMBIN=$d; break; }
	done
fi
if [ -z "${LLVMBIN:-}" ] || ! echo erets | "$LLVMBIN/clang" \
    -target x86_64-unknown-freebsd15 -c -x assembler - -o /dev/null 2>/dev/null; then
	echo "Need clang/lld 19 or newer: sudo apt install clang-20 lld-20 llvm-20"
	exit 1
fi
echo "Using $LLVMBIN"

# The FreeBSD build is incremental and does not notice a compiler change, so
# start from an empty kernel directory. KEEP=1 reuses the previous objects.
KOBJ=$OBJ$ROOT/src/amd64.amd64/sys/HUMANITY
[ -n "${KEEP:-}" ] || rm -rf "$KOBJ"

cd "$ROOT/src"
python3 tools/build/make.py --cross-bindir="$LLVMBIN" \
    TARGET=amd64 TARGET_ARCH=amd64 -j"$JOBS" \
    kernel-toolchain
python3 tools/build/make.py --cross-bindir="$LLVMBIN" \
    TARGET=amd64 TARGET_ARCH=amd64 -j"$JOBS" \
    -DWITH_REPRODUCIBLE_BUILD buildkernel KERNCONF=HUMANITY
echo "Kernel and modules: $KOBJ"

# Pack /boot/kernel for iso/build-iso.sh.
KROOT=$ROOT/build/kroot
rm -rf "$KROOT"; mkdir -p "$KROOT"
python3 tools/build/make.py --cross-bindir="$LLVMBIN" \
    TARGET=amd64 TARGET_ARCH=amd64 -j"$JOBS" -DNO_ROOT -DWITHOUT_KERNEL_SYMBOLS \
    installkernel KERNCONF=HUMANITY DESTDIR="$KROOT"
tar -C "$KROOT" --owner=0 --group=0 --numeric-owner -cf "$ROOT/kernel-HUMANITY.tar" boot
echo "Packed: $ROOT/kernel-HUMANITY.tar"
