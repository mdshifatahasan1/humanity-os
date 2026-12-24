#!/bin/sh
#
# linux-driver-sync.sh -- compare (and optionally import) the Linux-derived
# LinuxKPI drivers in the Humanity OS tree with a newer Linux kernel release.
#
# FreeBSD/GhostBSD keep copies of Linux driver sources under
# sys/contrib/dev/<driver>; they are compiled against LinuxKPI
# (sys/compat/linuxkpi). This script extracts the same drivers from a Linux
# tarball and reports how far each copy is behind.
#
# Usage:
#   tools/linux-driver-sync.sh <linux-X.Y.Z.tar.xz> report
#   tools/linux-driver-sync.sh <linux-X.Y.Z.tar.xz> import <driver>
#
# "import" replaces sys/contrib/dev/<driver> with the Linux version on a new
# git branch. Importing a driver newer than LINUXKPI_VERSION usually needs
# LinuxKPI changes too: always build and test before merging.
#
set -eu

TARBALL=${1:?linux tarball}
MODE=${2:-report}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/src
STAGE=$ROOT/build/linux-stage

# driver name -> Linux path:FreeBSD contrib path
MAP="
iwlwifi:drivers/net/wireless/intel/iwlwifi:sys/contrib/dev/iwlwifi
rtw88:drivers/net/wireless/realtek/rtw88:sys/contrib/dev/rtw88
rtw89:drivers/net/wireless/realtek/rtw89:sys/contrib/dev/rtw89
mt76:drivers/net/wireless/mediatek/mt76:sys/contrib/dev/mediatek/mt76
ath10k:drivers/net/wireless/ath/ath10k:sys/contrib/dev/athk/ath10k
ath11k:drivers/net/wireless/ath/ath11k:sys/contrib/dev/athk/ath11k
ath12k:drivers/net/wireless/ath/ath12k:sys/contrib/dev/athk/ath12k
"

top=$(tar -tf "$TARBALL" | head -1 | cut -d/ -f1)
mkdir -p "$STAGE"
if [ ! -d "$STAGE/$top" ]; then
	echo "Extracting wireless drivers from $(basename "$TARBALL") ..."
	paths=$(echo "$MAP" | awk -F: -v t="$top" 'NF{print t"/"$2}')
	# shellcheck disable=SC2086
	tar -xf "$TARBALL" -C "$STAGE" $paths "$top/Makefile"
fi
lver=$(awk -F' = ' '/^VERSION/{v=$2}/^PATCHLEVEL/{p=$2}/^SUBLEVEL/{s=$2}END{print v"."p"."s}' "$STAGE/$top/Makefile")
echo "Linux version: $lver"

case $MODE in
report)
	printf '%-8s %-10s %8s %8s %8s\n' DRIVER LINUXKPI CHANGED NEW GONE
	echo "$MAP" | while IFS=: read -r name lpath fpath; do
		[ -n "$name" ] || continue
		kpi=$(grep -ho 'LINUXKPI_VERSION=[0-9]*' "$SRC/sys/modules/$name/Makefile" \
		    "$SRC/sys/modules/$name"/*/Makefile 2>/dev/null | head -1 | cut -d= -f2)
		d=$(diff -rq "$SRC/$fpath" "$STAGE/$top/$lpath" 2>/dev/null || true)
		ch=$(echo "$d" | grep -c ' differ$' || true)
		new=$(echo "$d" | grep -c "^Only in $STAGE" || true)
		gone=$(echo "$d" | grep -c "^Only in $SRC" || true)
		printf '%-8s %-10s %8s %8s %8s\n' "$name" "${kpi:-?}" "$ch" "$new" "$gone"
	done
	echo "(CHANGED/NEW/GONE = files differing from Linux $lver)"
	;;
import)
	drv=${3:?driver name}
	line=$(echo "$MAP" | grep "^$drv:") || { echo "unknown driver $drv"; exit 1; }
	lpath=$(echo "$line" | cut -d: -f2); fpath=$(echo "$line" | cut -d: -f3)
	cd "$SRC"
	git checkout -b "import-$drv-linux-$lver"
	rm -rf "$fpath" && mkdir -p "$fpath"
	cp -R "$STAGE/$top/$lpath/." "$fpath/"
	git add -A "$fpath"
	git -c user.name=humanity -c user.email=humanity@localhost \
	    commit -qm "$drv: import from Linux $lver"
	echo "Imported $drv on branch import-$drv-linux-$lver."
	echo "Now update sys/modules/$drv/Makefile (SRCS, LINUXKPI_VERSION) and build."
	;;
*)
	echo "mode must be report or import"; exit 1 ;;
esac
