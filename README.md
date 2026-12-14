# E8450_Kernel7 — branch `7.4_Rc_Releases`

Experimental OpenWrt image for the **Linksys E8450 / Belkin RT3200** (mediatek/mt7622) on **Linux 7.4-rc7**, everything else at
upstream heads (OpenWrt main, packages, LuCI, mt76 as main ships it). Built like `Z240_Kernel7` branch `7.4_Rc_Releases`.
Branch `main` stays the flashed and verified **7.3.8** build. Package set and DHCP/DNS layout are those of `E8450_Custom_Build` (v4):
luci, USB storage, ksmbd, vsftpd, chrony, adblock, Unbound, qosmate v1.10.0 (stamped, packaged by `pkgfiles/`), temp-status, iperf3,
odhcpd without dnsmasq, all packages PIE.

| File | Purpose |
|---|---|
| `pins.env` | OpenWrt main `14d187f4a3` (head, 2026-12-15), packages `81fa527d6` and LuCI `cd08d9634` (master heads), qosmate / luci-app-qosmate `v1.10.0` |
| `patches/01-*` | **Linux 7.4-rc7 testing kernel for OpenWrt**: the Z240_Kernel7 `7.4_Rc_Releases` patch, unchanged (it applies cleanly to main head). `kernel-7.4` carries a zero hash; the workflow downloads the rc snapshot from git.kernel.org (GitHub tag archive as fallback), validates it and writes its sha256 |
| `patches/02-*` | **MediaTek 7.4 port**: our 7.3 port (patches-7.3, files-7.3, `mt7622/config-7.3` with **HZ=1000**, eth/WED fixes `999-9916/9918/9920/9921/9923/9925`) moved to 7.4. Refreshed for 7.4: `210`/`211` mtk-cci devfreq and `752` mt7987 2.5G PHY (7.4's `devm_kzalloc_obj`). Dropped: `901-arm-add-cmdline-override` and `CONFIG_CMDLINE_OVERRIDE`, as on main (bootargs-override is a generic hack now) |
| `patches/03-*` | **USB fix**: the MT7622 `audsys` power domain is still in 7.4-rc7; its HIF1 bus protection kills xhci-mtk when it is powered off at boot. Same patch as on 7.3 |
| `patches/04-*` | **Generic 7.4, MediaTek parts the x86 port leaves out**, synced with OpenWrt main's 6.18 set: the MediaTek PCS / phylink series `737-01..13` (`737-03` and `737-08` refreshed for 7.4's `phylink_destroy`) and `738-01` (needed by the mt7987 patches), `705` tag_mtk (no transmit of a freed skb after a failed pad), WED as on main (`738-v7.5` double-free backport replaces `798`/`799-01`; `794`, `797-00/01/02` last-use, `799-02` from main), hack `921-of-fdt-add-bootargs-override`. **Fixed Z240-port leftovers that only a MediaTek/SPI-NOR kernel compiles**: dropped hack `967-39` (yt922x checksum, needs the YT922x DSA series the 7.4 set does not have) and pending `795-09` (MxL862xx 802.1Q-tagger flow offload, needs the dropped `760-10` tagger); `482` gd25q512 moved to 7.4's `spi_nor_fixup` table (7.4 removed `flash_info.fixup_flags`). **Dropped `801-v7.4` MxL86211C**: it is in 7.4-rc7, and OpenWrt's patch step re-applies it with fuzz to another PHY entry (the Z240 7.4 dry run log shows `Hunk #1 succeeded ... with fuzz 2`) |
| `patches/05-*` | mac80211 `subsys/990`: accept a repeated ADDBA request when the driver reorders (mt76), and `build/240`: backports-7.2 builds against 7.4 (7.4 renamed `netdev_hw_addr_list.count` to `_count`; use `netdev_hw_addr_list_count()`, as 7.4's own mac80211 does). Checked by compiling 7.3.8's mac80211/cfg80211 against the 7.4-rc7 headers for arm64: this was the only break. Everything else that the 7.3 build added to mac80211 (key/restart fixes, nlevent netns fix) is on main now |
| `pkgfiles/` | Our packaging of **qosmate v1.10.0** and luci-app-qosmate (now also `PKG_VERSION:=1.10.0`): every file the v1.10.0 start check lists, and `95-qosmate-registry` for keep-settings flashes (restores `/rom` copies, cleans `sysupgrade.conf`, `PRESERVE_CONFIG_FILES=0`, md5 registry), so nothing is fetched from GitHub |
| `ref/` | Pristine 7.4-rc7 files that `check.sh` compares the prepared kernel against |
| `e8450.diffconfig` | Packages, `PKG_ASLR_PIE_ALL`, iperf3, testing kernel |
| `check.sh` | Pre / src / cfg / post checks (patch set, kernel sources, E8450 kernel options incl. HZ=1000, manifest, PIE, qosmate files, rootfs) |
| `.github/workflows/build-e8450-kernel7.yml` | `dry_run=true`: patches, rc tarball + hash, feeds, defconfig, source download, kernel prepare, config checks, real kernel + dtb compile, mac80211/mt76 prepare; `false`: full build |

What the 7.3 build vendored and main now has by itself: busybox security backports, netifd / odhcp6c / ubox / ucode / uci / ubus,
dropbear 2026.95, OpenSSL 3.5.10, mt76 (main ships `d51a5f8`, which contains `e64dbfa`, so no reverts), the mac80211 key fixes; feeds:
expat 2.8.5, adblock 4.5.11, vsftpd r10, unbound 1.26.3 with `f291e5138`, luci-app-adblock/unbound/ksmbd fixes.

New 7.4 kernel symbols take their Kconfig default (`FAIL_ON_UNCONFIGURED` removed by the workflow; listed in `new-kernel-symbols.txt`).
Logs of each run are pushed to branches `ci-logs-74rc-dry` / `ci-logs-74rc-build`.
