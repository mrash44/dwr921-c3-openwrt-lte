#!/bin/bash
# Build a minimal OpenWrt image for the D-Link DWR-921 C3 with the LTE (QMI) fix baked in.
#
# Usage:  ./build.sh [-a APN] [-k /path/to/key.pub] [-w]
#   -a APN   set the APN at first boot (default: none, set it in LuCI or uci)
#   -k FILE  add an SSH public key to /etc/dropbear/authorized_keys
#   -w       enable Wi-Fi at first boot (open SSID "OpenWrt" - set a key afterwards!)
#
# Needs a Linux x86_64 host (WSL is fine) with: make gawk gcc perl python3 rsync unzip zstd wget file
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin   # WSL leaks Windows PATH, which breaks the build

V=25.12.6
PROFILE=dlink_dwr-921-c3
B=https://downloads.openwrt.org/releases/$V/targets/ramips/mt7620
IB=openwrt-imagebuilder-$V-ramips-mt7620.Linux-x86_64
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HOME/owrt}

APN="" PUBKEY="" WIFI=0
while getopts "a:k:w" o; do
  case $o in a) APN=$OPTARG ;; k) PUBKEY=$OPTARG ;; w) WIFI=1 ;; *) exit 1 ;; esac
done

mkdir -p "$WORK" && cd "$WORK"
[ -f sha256sums ] || wget -q "$B/sha256sums"
[ -f "$IB.tar.zst" ] || wget -q "$B/$IB.tar.zst"
grep " \*$IB.tar.zst" sha256sums | sha256sum -c -
[ -d "$IB" ] || tar --zstd -xf "$IB.tar.zst"

F=$WORK/files-$PROFILE
rm -rf "$F"
mkdir -p "$F/etc/uci-defaults"
install -m 755 "$HERE/files/etc/uci-defaults/99-wwan-qmi" "$F/etc/uci-defaults/99-wwan-qmi"

# uci-defaults run in name order: zz-* runs after 99-wwan-qmi has created the interface
[ -n "$APN" ] && printf "uci set network.wwan.apn='%s'\nuci commit network\n" "$APN" > "$F/etc/uci-defaults/zz-wwan-apn"
if [ -n "$PUBKEY" ]; then
  mkdir -p "$F/etc/dropbear" && chmod 700 "$F/etc/dropbear"
  install -m 600 "$PUBKEY" "$F/etc/dropbear/authorized_keys"
fi
[ "$WIFI" = 1 ] && install -m 755 "$HERE/files/extra/97-wifi-open" "$F/etc/uci-defaults/97-wifi-open"

cd "$IB"
make image PROFILE=$PROFILE \
  PACKAGES="luci-light luci-proto-qmi -ppp -ppp-mod-pppoe -procd-ujail" \
  FILES="$F" EXTRA_IMAGE_NAME=lte-fix

mkdir -p "$HERE/bin"
cp bin/targets/ramips/mt7620/*lte-fix*${PROFILE}* "$HERE/bin/"
cd "$HERE/bin" && sha256sum ./*.bin | tee sha256sums.txt
