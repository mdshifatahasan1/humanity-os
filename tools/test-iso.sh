#!/bin/sh
# test-iso.sh -- boot the Humanity OS ISO in QEMU (needs KVM).
#   tools/test-iso.sh start [uefi|bios]   boot build/HumanityOS-*.iso
#   tools/test-iso.sh show  [uefi|bios]   the same, in a window
#   tools/test-iso.sh shot FILE.png       screenshot
#   tools/test-iso.sh key KEY...          press keys (QEMU names: ret, esc, ctrl-alt-f2)
#   tools/test-iso.sh type TEXT           type text (lower case, digits, " -./|>_")
#   tools/test-iso.sh stop
set -eu
B=$(cd "$(dirname "$0")/../build" && pwd)
T=$B/test; mkdir -p "$T"
MON=$T/monitor.sock
ISO=${ISO:-$(ls -t "$B"/HumanityOS-*-amd64.iso 2>/dev/null | head -1)}
mon() { printf '%s\n' "$1" | socat - "UNIX-CONNECT:$MON" >/dev/null; }
boot() {
	[ -f "$ISO" ] || { echo "No ISO in $B"; exit 1; }
	set -- "$1" "$2"
	fw=
	if [ "$1" = uefi ]; then
		cp /usr/share/OVMF/OVMF_VARS_4M.fd "$T/vars.fd"
		fw="-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$T/vars.fd"
	fi
	# shellcheck disable=SC2086
	exec qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 4 -m "${MEM:-5G}" $fw \
	    -drive file="$ISO",media=cdrom,readonly=on,format=raw -boot d \
	    -vga "${VGA:-std}" -device qemu-xhci -device usb-tablet -device usb-kbd \
	    -audiodev none,id=a -device ich9-intel-hda -device hda-duplex,audiodev=a \
	    -nic user,model=virtio-net-pci \
	    -display "$2" -serial file:"$T/serial.log" \
	    -monitor unix:"$MON",server,nowait -pidfile "$T/qemu.pid" -daemonize
}
cmd=${1:-}; [ $# -gt 0 ] && shift
case $cmd in
start)	boot "${1:-uefi}" none ;;
show)	boot "${1:-uefi}" gtk ;;
shot)	mon "screendump $T/shot.ppm"; sleep 1
	python3 -c 'import sys; from PIL import Image; Image.open(sys.argv[1]).save(sys.argv[2])' "$T/shot.ppm" "$1" ;;
key)	for k in "$@"; do mon "sendkey $k"; sleep 0.1; done ;;
type)	python3 - "$1" "$MON" <<-'E'
	import socket, sys, time
	m = {' ': 'spc', '-': 'minus', '.': 'dot', '/': 'slash', '|': 'shift-backslash',
	     '>': 'shift-dot', '_': 'shift-minus', '=': 'equal', ';': 'semicolon', ':': 'shift-semicolon',
	     ',': 'comma', '&': 'shift-7', '\\': 'backslash', '(': 'shift-9', ')': 'shift-0', '*': 'shift-8', "'": 'apostrophe', '"': 'shift-apostrophe', '$': 'shift-4'}
	s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[2])
	for c in sys.argv[1]:
	    k = m.get(c) or ('shift-' + c.lower() if c.isupper() else c)
	    s.sendall(f'sendkey {k} 20\n'.encode()); time.sleep(0.06)
	time.sleep(0.3)
	E
	;;
stop)	mon quit || true ;;
*)	sed -n '2,9p' "$0"; exit 1 ;;
esac
