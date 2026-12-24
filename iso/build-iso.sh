#!/bin/sh
#
# build-iso.sh -- build the Humanity OS live/installer ISO (amd64).
#
# Run as root on a GhostBSD (or FreeBSD 15) machine or VM, from the
# humanity-os directory:
#
#     sudo sh iso/build-iso.sh            # everything
#     sudo sh iso/build-iso.sh world      # only buildworld + buildkernel
#     sudo sh iso/build-iso.sh iso        # reuse built world, redo the ISO
#     sudo sh iso/build-iso.sh repack     # after an overlay change outside
#                                         # /usr/local: only /conf and the ISO
#
# Needs ~60 GB free disk, 8+ GB RAM and network access to pkg.ghostbsd.org.
# Result: build/HumanityOS-<version>-amd64.iso
#
set -eu

VERSION=${HUMANITY_VERSION:-1.0}
LABEL=HUMANITY
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/src
OUT=$ROOT/build
ROOTFS=$OUT/rootfs
ISO=$OUT/HumanityOS-$VERSION-amd64.iso
JOBS=$(sysctl -n hw.ncpu)
LIVEUSER=humanity
PKGCACHE=${PKGCACHE:-$OUT/pkgcache}
KERNCONF=HUMANITY
KERNELTAR=$ROOT/kernel-HUMANITY.tar
# Parts a desktop image does not need. (cc and lld stay in.)
WORLDOPTS="-DWITHOUT_TESTS -DWITHOUT_LLDB -DWITHOUT_LIB32 -DWITHOUT_DEBUG_FILES"

[ "$(uname -s)" = FreeBSD ] || { echo "Run this on GhostBSD/FreeBSD."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Run as root."; exit 1; }
STEP=${1:-all}

log() { printf '\n==> %s\n' "$*"; }

build_world() {
	log "buildworld + buildkernel ($KERNCONF), $JOBS jobs"
	cd "$SRC"
	make -j"$JOBS" $WORLDOPTS buildworld
	# A kernel already built on Linux (tools/cross-build-kernel.sh) is reused.
	[ -f "$KERNELTAR" ] || make -j"$JOBS" buildkernel KERNCONF=$KERNCONF
}

install_base() {
	log "Installing base system into $ROOTFS"
	if [ -d "$ROOTFS" ]; then
		umount "$ROOTFS/var/cache/pkg" 2>/dev/null || true
		umount "$ROOTFS/dev" 2>/dev/null || true
		if mount | grep -q " on $ROOTFS/"; then echo "Something is still mounted under $ROOTFS"; exit 1; fi
		chflags -R noschg "$ROOTFS"
		rm -rf "$ROOTFS"
	fi
	mkdir -p "$ROOTFS"
	cd "$SRC"
	make $WORLDOPTS installworld DESTDIR="$ROOTFS"
	if [ -f "$KERNELTAR" ]; then
		tar -xpf "$KERNELTAR" -C "$ROOTFS"
		kldxref "$ROOTFS/boot/kernel"
	else
		make -DWITHOUT_KERNEL_SYMBOLS installkernel KERNCONF=$KERNCONF DESTDIR="$ROOTFS"
	fi
	make $WORLDOPTS distribution DESTDIR="$ROOTFS"
}

install_packages() {
	log "Installing packages from the GhostBSD repository"
	cp /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
	# Repository choices must be in place before the first pkg run.
	mkdir -p "$ROOTFS/usr/local/etc/pkg"
	cp -R "$ROOT/iso/overlay/usr/local/etc/pkg/repos" "$ROOTFS/usr/local/etc/pkg/"
	# linux_base-rl9 refuses to install unless the running kernel has the
	# 64-bit Linux ABI.
	kldload -n linux64
	mount -t devfs devfs "$ROOTFS/dev"
	# Keep downloaded packages outside the image, so a second run is quick.
	mkdir -p "$PKGCACHE" "$ROOTFS/var/cache/pkg"
	mount -t nullfs "$PKGCACHE" "$ROOTFS/var/cache/pkg"
	trap 'umount "$ROOTFS/var/cache/pkg" "$ROOTFS/dev" 2>/dev/null || true' EXIT
	export ASSUME_ALWAYS_YES=yes IGNORE_OSVERSION=yes
	pkg -c "$ROOTFS" bootstrap -f
	pkg -c "$ROOTFS" update -f
	wanted=$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$ROOT/iso/packages.txt" | grep -v '^$')
	found="" missing=""
	for p in $wanted; do
		if pkg -c "$ROOTFS" rquery '%n' "$p" >/dev/null 2>&1; then
			found="$found $p"
		else
			missing="$missing $p"
		fi
	done
	[ -z "$missing" ] || echo "WARNING: not in repository, skipped:$missing" | tee "$OUT/missing-packages.txt"
	pkg -c "$ROOTFS" install -y -r FreeBSD-kmods drm-612-kmod
	# shellcheck disable=SC2086
	pkg -c "$ROOTFS" install -y $found
	umount "$ROOTFS/var/cache/pkg"
	rm -f "$ROOTFS/etc/resolv.conf"
	umount "$ROOTFS/dev"
	trap - EXIT
}

configure_system() {
	log "Configuring Humanity OS"
	cp -R "$ROOT/iso/overlay/." "$ROOTFS/"

	# Live user: no password, member of video/operator/wheel.
	if ! pw -R "$ROOTFS" usershow $LIVEUSER >/dev/null 2>&1; then
		pw -R "$ROOTFS" useradd $LIVEUSER -c "Humanity Live User" \
		    -m -s /usr/local/bin/zsh -G wheel,operator,video -w none
	fi
	# Root's password is empty on the live medium (installer sets a new one).
	pw -R "$ROOTFS" usermod root -w none

	# Xfce (fallback desktop) asks on first start which panel layout to
	# use; give the live user the default layout so no dialog appears.
	ent=$(pw -R "$ROOTFS" usershow $LIVEUSER)
	home=$ROOTFS$(echo "$ent" | cut -d: -f9)
	ids=$(echo "$ent" | cut -d: -f3,4)
	xml=$home/.config/xfce4/xfconf/xfce-perchannel-xml
	if [ -f "$ROOTFS/usr/local/etc/xdg/xfce4/panel/default.xml" ]; then
		mkdir -p "$xml"
		cp "$ROOTFS/usr/local/etc/xdg/xfce4/panel/default.xml" "$xml/xfce4-panel.xml"
		chown -R "$ids" "$home/.config"
	fi

	# Linux-derived firmware/driver modules are picked by the installer per
	# machine; on the live medium try the common GPU drivers in order.
	sysrc -R "$ROOTFS" hostname="humanity-live"
}

make_live_layout() {
	log "Preparing read-only live layout"
	cd "$ROOTFS"
	# /etc/diskless makes rc(8) run rc.initdiskless, which puts writable
	# memory filesystems on /etc, /var, /root and /home, filled from cpio.
	touch etc/diskless
	[ -L home ] && rm home
	mkdir -p home
	if [ -d usr/home/$LIVEUSER ]; then
		mv usr/home/$LIVEUSER home/ && rmdir usr/home 2>/dev/null || true
		pw -R "$ROOTFS" usermod $LIVEUSER -d /home/$LIVEUSER
	fi
	# Compress /usr/local (most of the system) into one image; the
	# humanity_live rc script mounts it early in the boot.
	rm -rf live && mkdir live
	makefs -t ffs -o version=2 -o label=HUMLOCAL -b 2% "$OUT/usr-local.ufs" usr/local
	mkuzip -A zstd -C 9 -s 131072 -j "$JOBS" -o live/usr-local.uzip "$OUT/usr-local.ufs"
	rm -f "$OUT/usr-local.ufs"
	chflags -R noschg usr/local && rm -rf usr/local && mkdir usr/local
	split_live_image
	pack_conf
}

# ISO9660 files must stay under 4 GB: store the image as 2 GB parts, which
# humanity_live joins again with gconcat. Parts must be whole sectors.
split_live_image() {
	cd "$ROOTFS"
	[ -f live/usr-local.uzip ] || return 0
	[ $(($(stat -f %z live/usr-local.uzip) % 512)) = 0 ] ||
	    { echo "usr-local.uzip is not a whole number of sectors"; exit 1; }
	rm -f live/usr-local.uzip.part.*
	split -b 2048m live/usr-local.uzip live/usr-local.uzip.part.
	rm live/usr-local.uzip
	ls -l live
}

# rc.initdiskless fills the memory filesystems from these archives.
pack_conf() {
	cd "$ROOTFS"
	# mkisoimages.sh replaces etc/fstab and then deletes it, so write the
	# live one again every time, just before /etc is archived.
	cat > etc/fstab <<-EOF
		/dev/iso9660/$LABEL	/	cd9660	ro	0	0
		tmpfs			/tmp	tmpfs	rw,mode=1777	0	0
		proc			/proc	procfs	rw	0	0
		fdesc			/dev/fd	fdescfs	rw	0	0
	EOF
	# The overlay's rc.conf says "humanity"; the live medium is "humanity-live".
	sysrc -R "$ROOTFS" hostname="humanity-live" >/dev/null
	# Without a ~/.zshrc, zsh asks the live user setup questions in every
	# new terminal.
	ent=$(pw -R "$ROOTFS" usershow $LIVEUSER)
	zrc=$ROOTFS$(echo "$ent" | cut -d: -f9)/.zshrc
	[ -f "$zrc" ] || { echo "# Humanity OS live user" > "$zrc"; chown "$(echo "$ent" | cut -d: -f3,4)" "$zrc"; }
	rm -rf conf/base && mkdir -p conf/base
	for d in etc var root home; do
		mkdir -p conf/base/$d
		(find $d -print | cpio -o -H newc --quiet | gzip -9) > conf/base/$d.cpio.gz
	done
	echo 409600  > conf/base/etc/md_size	# 200 MB
	echo 2097152 > conf/base/var/md_size	# 1 GB
	echo 102400  > conf/base/root/md_size	# 50 MB
	echo 2097152 > conf/base/home/md_size	# 1 GB
}

# Quick redo after an overlay change outside /usr/local: keep the installed
# tree and the compressed /usr/local, refresh the rest, rewrite the ISO.
repack() {
	[ -d "$ROOTFS/live" ] || { echo "No earlier 'iso' run to reuse."; exit 1; }
	log "Re-applying the overlay (without /usr/local) and repacking"
	(cd "$ROOT/iso/overlay" && tar -cf - --exclude ./usr/local .) |
	    tar -xpf - -C "$ROOTFS"
	split_live_image
	pack_conf
}

make_iso() {
	log "Writing $ISO"
	rm -f "$ISO"
	sh "$SRC/release/amd64/mkisoimages.sh" -b $LABEL "$ISO" "$ROOTFS"
	sha256 "$ISO" > "$ISO.sha256"
	ls -lh "$ISO"
}

mkdir -p "$OUT"
case $STEP in
world)	build_world ;;
iso)	install_base; install_packages; configure_system; make_live_layout; make_iso ;;
repack)	repack; make_iso ;;
all)	build_world; install_base; install_packages; configure_system; make_live_layout; make_iso ;;
*)	echo "usage: $0 [all|world|iso|repack]"; exit 1 ;;
esac
log "Done."
