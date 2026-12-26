#!/bin/sh
# build-vm.sh -- FreeBSD 15.2 build VM for iso/build-iso.sh (Linux host, KVM).
#   tools/build-vm.sh setup         download FreeBSD, make disk, key, cloud-init seed
#   tools/build-vm.sh start         boot the VM in the background
#   tools/build-vm.sh sync          copy src/, iso/ and the kernel tar into it
#   tools/build-vm.sh ssh [command] run a command (or a shell) in it
#   tools/build-vm.sh trim          give the disk's free space back to the host
#   SCRATCH_DISK=file.qcow2 (with start) adds a second disk, e.g. on another
#   drive; in the VM: newfs it, mount on /scratch, run build-iso.sh with SCRATCH=/scratch
#   tools/build-vm.sh stop          shut it down
# SSH listens on 127.0.0.1:2222 only, with the key in build/vm/key.
# Needs qemu-system-x86_64, qemu-img, genisoimage, xz, curl, ssh.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
VM=$ROOT/build/vm
REL=15.2-RELEASE
IMG=FreeBSD-$REL-amd64-BASIC-CLOUDINIT-ufs.qcow2
URL=https://download.freebsd.org/releases/VM-IMAGES/$REL/amd64/Latest
SSH="ssh -q -i $VM/key -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ServerAliveInterval=30 root@127.0.0.1"

setup() {
	mkdir -p "$VM/seed" && cd "$VM"
	[ -f disk.qcow2 ] && { echo "$VM/disk.qcow2 already exists."; exit 1; }
	curl -fLO "$URL/$IMG.xz"
	curl -fL -o CHECKSUM.SHA256 "$URL/CHECKSUM.SHA256"
	want=$(sed -n "s/^SHA256 ($IMG.xz) = //p" CHECKSUM.SHA256)
	echo "$want  $IMG.xz" | sha256sum -c -
	xz -dk "$IMG.xz" && mv "$IMG" disk.qcow2
	qemu-img resize disk.qcow2 90G	# FreeBSD grows the root partition at boot
	[ -f key ] || ssh-keygen -q -t ed25519 -N "" -C humanity-build-vm -f key
	echo '{"instance-id":"humanity-build","local-hostname":"humanity-build"}' > seed/meta-data
	cat > seed/user-data <<-EOF
		#!/bin/sh
		mkdir -p /root/.ssh && chmod 700 /root/.ssh
		echo '$(cat key.pub)' > /root/.ssh/authorized_keys
		chmod 600 /root/.ssh/authorized_keys
		grep -q '^PermitRootLogin prohibit' /etc/ssh/sshd_config || echo 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config
		sysrc sshd_enable=YES
		service sshd restart || service sshd start
	EOF
	genisoimage -quiet -o seed.iso -V cidata -J -r seed
	echo "Done. Next: $0 start; $0 sync"
}

case ${1:-} in
setup)	setup ;;
start)
	exec qemu-system-x86_64 -enable-kvm -cpu host -smp "${CPUS:-8}" -m "${MEM:-7G}" \
	    -drive file="$VM/disk.qcow2",if=virtio,discard=unmap,detect-zeroes=unmap,cache=writeback \
	    -drive file="$VM/seed.iso",if=virtio,format=raw,readonly=on \
	    ${SCRATCH_DISK:+-drive file="$SCRATCH_DISK",if=virtio,discard=unmap,detect-zeroes=unmap,cache=writeback} \
	    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
	    -display none \
	    -chardev socket,id=con,path="$VM/serial.sock",server=on,wait=off,logfile="$VM/console.log" \
	    -serial chardev:con \
	    -monitor unix:"$VM/monitor.sock",server,nowait \
	    -pidfile "$VM/qemu.pid" -daemonize ;;
sync)	cd "$ROOT" && tar --exclude=.git -cf - README.md src iso kernel-HUMANITY.tar |
	    $SSH 'mkdir -p /humanity-os && rm -rf /humanity-os/iso && tar -xof - -C /humanity-os' ;;
ssh)	shift; exec $SSH "$@" ;;
# Zeros written into free space are dropped by QEMU (detect-zeroes=unmap),
# so the qcow2 file shrinks; 2 GB are left free while it runs.
trim)	$SSH 'n=$(($(df -m / | awk "NR==2{print \$4}") - 2048)); [ $n -gt 0 ] &&
	    dd if=/dev/zero of=/zerofill bs=1m count=$n 2>/dev/null; rm -f /zerofill; sync' ;;
stop)	$SSH shutdown -p now ;;
*)	sed -n '2,10p' "$0"; exit 1 ;;
esac
