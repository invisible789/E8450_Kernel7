# E8450_Kernel7

Experimental OpenWrt image for the **Linksys E8450 / Belkin RT3200** (mediatek/mt7622) on **Linux 7.3.8**, built the same way as
`Z240_Kernel7` and `Mt6000_Kernel7`: a pinned OpenWrt commit, vendored patches, `CONFIG_TESTING_KERNEL=y`, GitHub Actions.
Package set and DHCP/DNS layout are those of `E8450_Custom_Build` (v4): luci, USB storage, ksmbd, vsftpd, chrony, adblock, Unbound,
qosmate (v1.9.0, stamped), temp-status, odhcpd without dnsmasq, jq and coreutils-sleep.

| File | Purpose |
|---|---|
| `pins.env` | OpenWrt `899e928` (same base as the Z240/MT6000 7.3 builds), feeds and extra packages pinned to the commits already flashed |
| `patches/01-*` | Linux 7.3 testing kernel for OpenWrt: the Z240_Kernel7 7.3.7 patch moved to **7.3.8** (`kernel-7.3` version; backport `791` tg3 dropped because 7.3.8 contains it). The tarball sha256 is a placeholder that the workflow fills from kernel.org's signed `sha256sums.asc` |
| `patches/02-*` | MediaTek 7.3 port taken from Mt6000_Kernel7 (patches-7.3, files-7.3, mac80211 fix) plus a new `mt7622/config-7.3`, **without** the L2 bridge-offload patches (router, not AP) |
| `patches/03-*` | **USB fix**: removes the MT7622 `audsys` power domain that Linux 7.3 added. Its bus protection is `TOP_AXI_PROT_EN_HIF1`, the same as the HIF1 domain the SSUSB/xhci-mtk controller is in; powering it off at boot ("Failed to power off domain audsys") stalls USB DMA and the controller dies ~35 s later |
| `patches/04-*` | From Mt6000_Kernel7 builds 2/3: **mt76** 2026-11-27 (`10be182`, local patches 100/101 dropped as upstream), mac80211 `subsys/515` (accept a repeated ADDBA request when the driver reorders), MediaTek eth/WED fixes `999-9916/9918/9920/9921/9923/9925`. On MT7622 (netsys v1) 9920 and 9925 change nothing; they are kept so the mediatek patch stack is the same as the MT6000 one |
| `patches/05-*` | mt7622 `config-7.3`: kernel timer **HZ=1000** (was 100; NO_HZ_IDLE and preemption unchanged) |
| `patches/06-*` | From OpenWrt main (same pin otherwise): busybox security backports (`7685ee42dc`: udhcpc short-packet crash, udhcp option 119, nslookup overreads, tar symlink/hardlink escape, tar -v control chars, awk overread) and netifd 2026-11-23 (`c783bec5f4`: bridge takeover/restart, VLAN sync on port hotplug del) |
| `patches/07-*` | From Mt6000_Kernel7 build 5: **mt76** master 2026-12-06 (`ddead0a`; mt7615/MT7622: lost first MCU event, OOB read in `mac_add_txs`, NULL deref in `get_status_freq_info`, RX header-gap `BUG()`, patch semaphore on timeout; mt7915: RX header gap, OOB read in `mac_add_txs`; common: first fragment without Ethernet header, NULL check in `mt76_tx`), mac80211 `subsys/520-525` (frames of a key that is not in hardware dropped and decap offload off, upload flag cleared on restart, queues woken on start, AP_VLAN tailroom). The mt76 `pending` branch that OpenWrt main moved to on 2026-12-08 is not taken |
| `patches/08-*` | From Mt6000_Kernel7 build 6: **mt76** `pending-2026-12-08` (`e64dbfa`, the version OpenWrt main ships, same `PKG_MIRROR_HASH`) with three commits reverted that need OpenWrt main (`010` 32 MiB TXQ limit kept, `011` CSA beacon update, `012` mt7996 MSCS). For the E8450 this is mainly the 5 GHz MT7915: power-save buffering and in-flight limit, TWT frame limit, RX PN/key fixes, VoW defaults, reset fixes. The 2.4 GHz mt7615 gets only the IGTK/BIP use-after-free fix, PN fixes and sub-zero temperature (it sets neither `MT_DRV_HW_PS_BUFFERING` nor `MT_DRV_TX_INFLIGHT_LIMIT`) |
| `patches/09-*` | From OpenWrt main (same pin otherwise): **dropbear 2026.95** (CVE-2026-146431) with `8e7c59532f` (root `authorized_keys` permissions checked again), **OpenSSL 3.5.10** (CVE-2026-35190, CVE-2026-84785, CVE-2026-84786), netifd 2026-12-12 and odhcp6c 2026-12-11 (on-link IPv6 prefix routes on point-to-point links such as PPPoE), ubox 2026-12-12 (logread hangs), ucode 2026-11-30 (ubus leaks), uci 2026-03-12, ubus 2026-11-23 |
| `patches/feeds/packages-*` | Applied to the pinned packages feed: expat 2.8.5 (CVE-2026-93990, CVE-2026-47759), adblock 4.5.11, vsftpd 3.0.5-r10 (GCC 15 TLS callback prototype), **unbound 1.26.3** (11 CVEs, CVE-2026-129515 to CVE-2026-137154) with `f291e5138` (each LAN/WAN subnet once; **not** `fc8a036aa`, which needs the newer odhcpd) |
| `patches/feeds/luci-*` | Applied to the pinned LuCI feed: luci-app-adblock synced with adblock 4.5.11 (`8906475d0f`), luci-app-unbound Save & Apply fix on the zone details page (`34bbdaaacc`) and reload instead of stop on zone apply (`208f3a90e8`), luci-app-ksmbd from LuCI master (Users tab for ksmbd-only users, FolderSelect, permissions widget) with the luci-base `widgets.js` it needs |
| `e8450.diffconfig` | Packages, plus **`PKG_ASLR_PIE_ALL`** (every package built as PIE) and **iperf3** |
| `check.sh` | Pre / src / cfg / post checks (patch set, kernel sources, E8450 kernel options, manifest, rootfs) |
| `.github/workflows/build-e8450-kernel7.yml` | `dry_run=true`: patches, feeds, defconfig, source download, kernel prepare, config checks, real kernel + dtb + mac80211/mt76 compile; `false`: full build |

Logs of each run are pushed to branches `ci-logs-dry` / `ci-logs-build`.
