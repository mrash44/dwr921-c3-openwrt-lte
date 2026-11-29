# D-Link DWR-921 C3: OpenWrt with working LTE (QMI)

A minimal OpenWrt 25.12.6 image and build recipe for the **D-Link DWR-921 rev C3** (MT7620N, BroadMobi BM806U-E1 LTE module). It fixes the "wwan stays pending / SIM in illegal state" problem.

Tested on: DWR-921 C3 (AU), OpenWrt 25.12.6 r33311, Coles Mobile (Optus MVNO), APN `connectme`.

> **AI disclosure:** the diagnosis, the fix, the build script and this modified firmware image were produced with the help of AI (Anthropic's Claude), then tested on real hardware. Review before flashing.

## The problem

After flashing stock OpenWrt and setting up `wwan` with `proto qmi` as the [wiki](https://openwrt.org/toh/d-link/dwr-921#g3g_modemalternative_configuration) describes, the interface never comes up. `logread` loops:

```
netifd: wwan (...): Waiting for SIM initialization
netifd: wwan (...): Failed to parse message data
netifd: wwan (...): SIM in illegal state - Power-cycling SIM
netifd: wwan (...): "Failed to connect to service"
netifd: wwan (...): Request timed out
```

Eventually every `uqmi` call times out until a reboot.

The SIM and APN are fine. Over the AT port (`/dev/ttyUSB1`) the modem reports `+CPIN: READY`, `+CEREG: 0,1` and `+COPS: 0,0,"<carrier>",7`.

## The cause

The BM806U answers QMI requests very slowly for roughly the first minute after boot. `/lib/netifd/proto/qmi.sh` uses 1–3 s timeouts, so the UIM state query comes back empty. An empty answer is treated as an **illegal SIM state**, and the script power-cycles the SIM in a loop, which wedges the modem's QMI channel. With `uqmi -t 10000` the same queries answer normally once the modem has settled.

## The fix (no rebuild needed)

On any OpenWrt install, give the qmi interface a long `delay`, and use IPv4 only (the OEM firmware is IPv4-only on this modem too):

```sh
uci set network.wwan=interface
uci set network.wwan.proto='qmi'
uci set network.wwan.device='/dev/cdc-wdm0'
uci set network.wwan.apn='YOUR_APN'
uci set network.wwan.pdptype='ipv4'
uci set network.wwan.autoconnect='1'
uci set network.wwan.delay='40'
uci commit network
uci add_list firewall.@zone[1].network='wwan'
uci commit firewall
reboot
```

If it has already wedged, reboot rather than `ifup`. After the reboot wwan comes up about 1.5 min after boot. You may see one "illegal state" line in the log before it recovers and connects.

## Prebuilt image

See [Releases](../../releases). It's the official 25.12.6 C3 image with:

- **Added:** `luci-light`, `luci-proto-qmi`, and the first-boot script [`files/etc/uci-defaults/99-wwan-qmi`](files/etc/uci-defaults/99-wwan-qmi). The script creates `wwan` with the fix above, adds it to the wan firewall zone and exposes the AT ports.
- **Removed:** `ppp`, `ppp-mod-pppoe`, `procd-ujail`. None of them are needed for LTE-only use, and removing them saves RAM on a 64 MB box.
- **Not set:** an APN, an SSH key or Wi-Fi. Wi-Fi is off and root has no password, the same as stock OpenWrt.

After flashing, connect by Ethernet to `192.168.1.1`, set a root password, then set your APN under Network → Interfaces → wwan, or run:

```sh
uci set network.wwan.apn='YOUR_APN'; uci commit network; ifup wwan
```

Check the image against `sha256sums.txt` on the release before flashing.

### Flashing

You can flash from the **stock D-Link firmware** (Firmware Upgrade page) or from **JBOOT recovery**. For JBOOT recovery: hold reset while powering on, wait about 10 s for the LED to blink, browse to `http://192.168.123.254` (Ethernet only) and upload the `-factory.bin`. If an OpenWrt image is already installed, use `-sysupgrade.bin`.

Download the D-Link C3 stock firmware before you flash, so you can go back through JBOOT.

## Build it yourself

You need a Linux x86_64 host; WSL works. Install `make gawk gcc perl python3 rsync unzip zstd wget file`, then run:

```sh
./build.sh                         # same as the release
./build.sh -a connectme            # bake in an APN
./build.sh -k ~/.ssh/id_ed25519.pub   # bake in your SSH key
./build.sh -w                      # bring up an open "OpenWrt" Wi-Fi AP at first boot (for no-Ethernet setups)
```

The script downloads the official image builder, checks its sha256, and writes the images to `bin/`.

## Useful extras

- AT console: `minicom -D /dev/ttyUSB1 -b 115200`. Try `AT+CSQ`, `AT+COPS?` and `AT+CGDCONT?`.
- Signal: `uqmi -d /dev/cdc-wdm0 -t 10000 --get-signal-info`. Use a long `-t`, for the same reason as the fix.

## Links

- OpenWrt wiki: [D-Link DWR-921](https://openwrt.org/toh/d-link/dwr-921)
- Forum: [Flashed OpenWrt onto DWR-921 (C3) - no internet connectivity?](https://forum.openwrt.org/t/flashed-openwrt-onto-dwr-9121-c3-no-internet-connectivity/76343)
- Upstream bug report: [openwrt/openwrt#27012](https://github.com/openwrt/openwrt/issues/27012) (`qmi.sh` treats a UIM timeout as an illegal SIM state)

Not affiliated with D-Link or OpenWrt. Use at your own risk.
