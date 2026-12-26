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
#     sudo sh iso/build-iso.sh relocal    # after a change inside /usr/local:
#                                         # unpack, re-apply, recompress
#     sudo sh iso/build-iso.sh recompress # finish a relocal that stopped
#                                         # after unpacking
#     SCRATCH=/other/disk sudo sh iso/build-iso.sh ...
#                                         # big temporary image and ISO there
#
# Needs ~60 GB free disk, 8+ GB RAM and network access to pkg.ghostbsd.org.
# Result: build/HumanityOS-<version>-amd64.iso
#
set -eu

VERSION=${HUMANITY_VERSION:-1.1}
LABEL=HUMANITY
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/src
OUT=$ROOT/build
ROOTFS=$OUT/rootfs
# SCRATCH: where the big temporary image and the ISO go (another disk if
# the build disk is short of space).
SCRATCH=${SCRATCH:-$OUT}
ISO=$SCRATCH/HumanityOS-$VERSION-amd64.iso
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

	# "Install Humanity OS" on the live user's desktop too.
	mkdir -p "$home/Desktop"
	install -m 755 "$ROOTFS/usr/local/share/applications/humanity-install.desktop" "$home/Desktop/"
	chown -R "$ids" "$home/Desktop"

	patch_installer
	sysrc -R "$ROOTFS" hostname="humanity-live"
}

# GhostBSD's installer (Install Station + pc-sysinstall) and first-boot setup
# (Setup Station), adapted to the Humanity OS live layout and name.
patch_installer() {
	log "Adapting the installer to Humanity OS"
	is=$(echo "$ROOTFS"/usr/local/lib/python3.*/site-packages/install_station)
	ss=$(echo "$ROOTFS"/usr/local/lib/python3.*/site-packages/setup_station)
	be=$ROOTFS/usr/local/share/pc-sysinstall/backend
	for d in "$is" "$ss" "$be"; do
		[ -d "$d" ] || { echo "Installer part missing: $d"; exit 1; }
	done
	# The copy step: see usr/local/sbin/humanity-install-copy.
	# shellcheck disable=SC2016
	# rc_halt_echo checks the exit status of its tee, not of the command, so
	# a failed copy would still end in "Installation finished!".
	# shellcheck disable=SC2016
	sed -i '' -e 's|rc_halt_echo "cpdup -i0 -s0 -vvv -X zpool.cache / ${FSMNT}"|COPYSTEP|' \
	    -e 's|rc_halt_echo "/usr/local/sbin/humanity-install-copy ${FSMNT}"|COPYSTEP|' \
	    -e 's|COPYSTEP|/usr/local/sbin/humanity-install-copy "${FSMNT}" >>"${LOGOUT}" 2>\&1 \|\| exit_err "Copying Humanity OS to the disk failed, see ${LOGOUT}"|' \
	    "$be/functions-extractimage.sh"
	grep -q 'humanity-install-copy "${FSMNT}" >>' "$be/functions-extractimage.sh" ||
	    { echo "pc-sysinstall: copy step not found"; exit 1; }
	# UEFI boot menu entry (one word: pc-sysinstall greps for it).
	# shellcheck disable=SC2016
	sed -i '' -e 's/^\([[:space:]]*EFILABEL=\)"*GhostBSD"*/\1"HumanityOS"/' \
	    -e 's/^\([[:space:]]*EFILABEL=\)"\${SYSTEM}"/\1"HumanityOS"/' "$be"/*.sh
	# Names on screen, the live user, host names, where to report problems.
	# installType must stay GhostBSD: pc-sysinstall only knows that value.
	sed -i '' -e 's/GhostBSD/Humanity OS/g' \
	    -e 's/installType=Humanity OS/installType=GhostBSD/' \
	    -e 's|https://github.com/ghostbsd/ghostbsd-src/issues/new/choose|https://github.com/mdshifatahasan1/humanity-os/issues|' \
	    -e 's/userdel -n ghostbsd/userdel -n humanity/' \
	    -e 's|/home/ghostbsd/|/home/humanity/|' \
	    -e "s/hostname='installed'/hostname='humanity'/" -e 's/hostname=installed/hostname=humanity/' \
	    -e 's/-ghostbsd-pc/-humanity-pc/g' -e "s/-ghostbsd'/-humanity'/g" \
	    "$is"/*.py "$ss"/*.py
	grep -q 'installType=GhostBSD' "$is/create_cfg.py" ||
	    { echo "install_station: installType line not found"; exit 1; }
	for d in "$ROOTFS/usr/local/lib/install-station/image" "$ROOTFS/usr/local/lib/setup-station/image"; do
		[ -d "$d" ] || continue
		cp "$ROOTFS/usr/local/share/humanity/installer-logo.gif" "$d/G_logo.gif"
		cp "$ROOTFS/usr/local/share/humanity/installer-logo.png" "$d/logo.png"
	done
	rm -rf "$is/__pycache__" "$ss/__pycache__"
	py=$(ls "$ROOTFS"/usr/local/bin/python3.[0-9]* 2>/dev/null | grep -v config | head -1)
	[ -z "$py" ] || chroot "$ROOTFS" "${py#"$ROOTFS"}" -m compileall -q \
	    "${is#"$ROOTFS"}" "${ss#"$ROOTFS"}" || true
	# Both run in a bare X session as root that expects MATE (not installed);
	# use Xfce's window manager, and start before SDDM.
	for f in initial_setup install_station; do
		f=$ROOTFS/usr/local/etc/rc.d/$f
		[ -f "$f" ] || continue
		sed -i '' -e '/mate-settings-daemon/d' -e '/^feh /d' -e 's/^marco &$/xfwm4 \&/' \
		    -e 's/^# BEFORE: lightdm$/# BEFORE: lightdm sddm/' "$f"
	done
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
	compress_usr_local
	pack_conf
}

# Compress /usr/local (most of the system) into one image; the humanity_live
# rc script mounts it early in the boot.
compress_usr_local() {
	cd "$ROOTFS"
	rm -rf live && mkdir live
	makefs -t ffs -o version=2 -o label=HUMLOCAL -b 2% "$SCRATCH/usr-local.ufs" usr/local
	mkuzip -A zstd -C 9 -s 131072 -j "$JOBS" -o live/usr-local.uzip "$SCRATCH/usr-local.ufs"
	rm -f "$SCRATCH/usr-local.ufs"
	chflags -R noschg usr/local && rm -rf usr/local && mkdir usr/local
	split_live_image
}

# Redo after a change inside /usr/local (overlay or patch_installer) without
# reinstalling the packages: unpack the compressed image, re-apply, repack.
relocal() {
	[ -f "$ROOTFS/live/usr-local.uzip.part.aa" ] || { echo "No earlier 'iso' run to reuse."; exit 1; }
	log "Unpacking /usr/local from the live image"
	cd "$ROOTFS"
	rm -f "$ISO"	# room for the unpacked tree
	kldload -n geom_uzip geom_concat
	mds=""
	for part in live/usr-local.uzip.part.*; do
		mds="$mds $(mdconfig -a -t vnode -o readonly -f "$part")"
	done
	# shellcheck disable=SC2086
	gconcat create humrelocal $mds
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		[ -e /dev/concat/humrelocal.uzip ] && break
		sleep 1
	done
	mkdir -p "$OUT/oldlocal"
	mount -t ufs -o ro /dev/concat/humrelocal.uzip "$OUT/oldlocal"
	chflags -R noschg usr/local && rm -rf usr/local && mkdir usr/local
	(cd "$OUT/oldlocal" && tar -cf - .) | tar -xpf - -C usr/local
	umount "$OUT/oldlocal"
	gconcat destroy humrelocal
	for md in $mds; do mdconfig -d -u "$md"; done
	rm -rf live
	configure_system
	compress_usr_local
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
	# Xfce asks "Untrusted application launcher" for a .desktop file on the
	# desktop unless it carries a checksum mark; set that at login.
	as=$ROOTFS$(echo "$ent" | cut -d: -f9)/.config/autostart
	mkdir -p "$as"
	cat > "$as/humanity-trust-installer.desktop" <<-'EOF'
		[Desktop Entry]
		Type=Application
		Name=Trust the Install Humanity OS launcher
		Exec=/usr/local/libexec/humanity-trust-installer
		NoDisplay=true
	EOF
	chown -R "$(echo "$ent" | cut -d: -f3,4)" "$as/.."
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

# The kernel's cd9660 cannot read directories 8 or more levels deep (they
# give EINVAL), and the installer's copy then fails. Outside /usr/local
# (a UFS image) only a few unneeded ones exist: drop them.
prune_deep_dirs() {
	cd "$ROOTFS"
	find . -mindepth 8 -type d -not -path "./usr/local/*" -not -path "./live/*" -prune |
	while read -r d; do
		echo "Leaving out (too deep for ISO 9660): $d"
		rm -rf "$d"
	done
}

make_iso() {
	prune_deep_dirs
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
relocal) relocal; make_iso ;;
# Resume a relocal that stopped after /usr/local was unpacked and patched.
recompress) configure_system; compress_usr_local; pack_conf; make_iso ;;
all)	build_world; install_base; install_packages; configure_system; make_live_layout; make_iso ;;
*)	echo "usage: $0 [all|world|iso|repack|relocal|recompress]"; exit 1 ;;
esac
log "Done."
