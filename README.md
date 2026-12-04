# E8450_Kernel7

Experimental OpenWrt image for the **Linksys E8450 / Belkin RT3200** (mediatek/mt7622) on **Linux 7.3.7**, built the same way as
`Z240_Kernel7` and `Mt6000_Kernel7`: a pinned OpenWrt commit, vendored patches, `CONFIG_TESTING_KERNEL=y`, GitHub Actions.
Package set and DHCP/DNS layout are those of `E8450_Custom_Build` (v4): luci, USB storage, ksmbd, vsftpd, chrony, adblock, Unbound,
qosmate (v1.9.0, stamped), temp-status, odhcpd without dnsmasq, jq and coreutils-sleep.

| File | Purpose |
|---|---|
| `pins.env` | OpenWrt `899e928` (same base as the Z240/MT6000 7.3 builds), feeds and extra packages pinned to the commits already flashed |
| `patches/01-*` | Linux 7.3 testing kernel for OpenWrt (identical to the Z240_Kernel7 patch) |
| `patches/02-*` | MediaTek 7.3 port taken from Mt6000_Kernel7 (patches-7.3, files-7.3, mac80211 fix) plus a new `mt7622/config-7.3`, **without** the L2 bridge-offload patches (router, not AP) |
| `patches/03-*` | **USB fix**: restores the Linux 6.18 xHCI host driver (`drivers/usb/host/xhci*`, 6.18.64 + OpenWrt backports 856-02/03) over 7.3.7, because the 7.3 xHCI core made xhci-mtk die on the first multi-segment USB disk read. Generated and verified by `.github/workflows/xhci-patch.yml` |
| `e8450.diffconfig` | Packages |
| `check.sh` | Pre / src / cfg / post checks (patch set, kernel sources, E8450 kernel options, manifest, rootfs) |
| `.github/workflows/build-e8450-kernel7.yml` | `dry_run=true`: patches, feeds, defconfig, source download, kernel prepare, config checks, real kernel + dtb + mac80211/mt76 compile; `false`: full build |

Logs of each run are pushed to branches `ci-logs-dry` / `ci-logs-build`.
