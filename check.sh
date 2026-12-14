#!/usr/bin/env bash
# Checks for the Linksys E8450 / Belkin RT3200 (mediatek/mt7622) OpenWrt + Linux 7.3 (experimental) build.
#   DEVICE=linksys_e8450-ubi check.sh pre <openwrt-dir>   after patches + feeds + make defconfig, before the long build
#   DEVICE=linksys_e8450-ubi check.sh src <openwrt-dir>   after "make target/linux/prepare": the prepared kernel source
#   DEVICE=linksys_e8450-ubi check.sh cfg <openwrt-dir>   after the kernel configure step: the final kernel .config
#   DEVICE=linksys_e8450-ubi check.sh post <openwrt-dir>  after the build (image, manifest, rootfs)
# Exit code 0 only if every hard check passed. "warn" lines (rootfs file probes) never fail the run.
set -u
STAGE="${1:?usage: check.sh pre|src|cfg|post <openwrt-dir>}"
DIR="${2:?usage: check.sh pre|src|cfg|post <openwrt-dir>}"
DEVICE="${DEVICE:-linksys_e8450-ubi}"
cd "$DIR" || { echo "no such dir: $DIR"; exit 2; }

KSERIES=7.3
KVER=7.3.8   # must match target/linux/generic/kernel-7.3 from patches/

# Packages requested by the user (all must end up in .config and in the image manifest).
REQUESTED="luci block-mount e2fsprogs kmod-fs-ext4 kmod-usb-storage-uas kmod-usb2 kmod-usb3 usbutils luci-app-ksmbd vsftpd luci-app-adblock luci-app-unbound unbound-anchor unbound-checkconf unbound-control chrony luci-app-qosmate luci-app-temp-status iperf3"
# Dependencies that must be pulled in automatically by the packages above.
DEPS="jq coreutils-sleep odhcpd ucode ucode-mod-fs ucode-mod-ubus ucode-mod-uci unbound-daemon adblock ksmbd-server kmod-fs-ksmbd qosmate lua luci-lib-jsonc ip-full tc-full kmod-sched-cake kmod-ifb kmod-sched-ctinfo kmod-netem kmod-veth kmod-sched-red kmod-sched libunbound"
# Hardware/boot kernel options the E8450 needs (from target/linux/mediatek/mt7622/config-6.18); all must stay =y in the final 7.3 kernel .config.
KCRIT="ARCH_MEDIATEK COMMON_CLK_MT7622 PINCTRL_MT7622 SERIAL_8250_MT6577 MTK_SCPSYS_PM_DOMAINS MTK_PMIC_WRAP REGULATOR_MT6380 MTK_THERMAL ARM_MEDIATEK_CPUFREQ
 NET_MEDIATEK_SOC NET_MEDIATEK_SOC_WED NET_DSA_MT7530 NET_DSA_MT7530_MDIO MEDIATEK_GE_PHY PCIE_MEDIATEK PHY_MTK_TPHY SPI_MT65XX SPI_MTK_SNFI MTD_SPI_NAND
 MTD_NAND_ECC_MEDIATEK MTD_NAND_MTK_BMT MTD_UBI MTD_UBI_BLOCK MTD_UBI_NVMEM MTD_SPLIT_FIT_FW UIMAGE_FIT_BLK NVMEM_MTK_EFUSE MEDIATEK_WATCHDOG MTK_HSDMA"

fail=0
ok()   { echo "  ok    $*"; }
bad()  { echo "  FAIL  $*"; fail=1; }
warn() { echo "  warn  $*"; }
skip() { echo "  skip  $*"; }
chk()  { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
soft() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else warn "$d"; fi; }
has_glob() { compgen -G "$1" >/dev/null; }

kdir() { ls -d build_dir/target-*/linux-mediatek_mt7622/linux-$KSERIES.* 2>/dev/null | head -1; }

# Checks against the PREPARED kernel source (after "make target/linux/prepare", or after a full build).
kernel_src_checks() {
  local ksrc
  ksrc=$(kdir)
  if [ -z "$ksrc" ]; then bad "prepared kernel source not found (run target/linux/prepare first)"; return; fi
  echo "[src] prepared kernel source ($ksrc)"
  chk "kernel source is $KVER" bash -c '[ "$(sed -n "s/^VERSION = //p;s/^PATCHLEVEL = //p;s/^SUBLEVEL = //p" "$1/Makefile" | head -3 | paste -sd.)" = "$2" ]' _ "$ksrc" "$KVER"
  chk "mt7622 SoC device tree include" test -f "$ksrc/arch/arm64/boot/dts/mediatek/mt7622.dtsi"
  chk "mt6380 PMIC device tree include" test -f "$ksrc/arch/arm64/boot/dts/mediatek/mt6380.dtsi"
  chk "uImage.FIT block driver (fitblk, UBI boot: root=/dev/fit0)" test -f "$ksrc/drivers/block/fitblk.c"
  chk "mtk bad block management (mtk_bmt)" test -f "$ksrc/drivers/mtd/nand/mtk_bmt.c"
  chk "mtk_eth_soc driver" test -f "$ksrc/drivers/net/ethernet/mediatek/mtk_eth_soc.c"
  chk "mtk_wed driver (WED)" test -f "$ksrc/drivers/net/ethernet/mediatek/mtk_wed.c"
  chk "mt7530/mt7531 DSA driver" test -f "$ksrc/drivers/net/dsa/mt7530.c"
  chk "spi-mtk-snfi driver (SPI NAND)" test -f "$ksrc/drivers/spi/spi-mtk-snfi.c"
  chk "mediatek PCIe (gen2) driver" test -f "$ksrc/drivers/pci/controller/pcie-mediatek.c"
  chk "RT3200/E8450 reboot-hang fix: the 300 MHz OPP is not active in mt7622.dtsi (patch 722)" bash -c '! grep -qE "^[[:space:]]*opp-300000000[[:space:]]*\{" "$1/arch/arm64/boot/dts/mediatek/mt7622.dtsi" && grep -qE "^[[:space:]]*opp-437500000[[:space:]]*\{" "$1/arch/arm64/boot/dts/mediatek/mt7622.dtsi"' _ "$ksrc"
  chk "MT7622 audsys power domain is NOT in mtk-scpsys.c (its HIF1 bus protect would gate the USB controller)" bash -c '! grep -q "audsys" "$1/drivers/pmdomain/mediatek/mtk-scpsys.c"' _ "$ksrc"
  chk "xHCI host driver is the upstream 7.3 one (dynamic DCBAA, ctx_array)" bash -c 'grep -q "ctx_array" "$1/drivers/usb/host/xhci.h"' _ "$ksrc"
  chk "L2 bridge offload is NOT in this kernel (router build, flow offload stays as in 7.3.7)" bash -c '! grep -q dev_fill_bridge_path "$1/net/core/dev.c"' _ "$ksrc"
  chk "AN8855 DSA driver left out" bash -c '! test -e "$1/drivers/net/dsa/an8855.c"' _ "$ksrc"
}

# Checks against the FINAL kernel .config (after the kernel configure step).
kernel_cfg_checks() {
  local ksrc cfg s
  ksrc=$(kdir)
  cfg="$ksrc/.config"
  if [ -z "$ksrc" ] || [ ! -f "$cfg" ]; then bad "kernel .config not found (run the kernel configure step first)"; return; fi
  echo "[cfg] final kernel .config ($cfg)"
  chk "kernel .config is for $KSERIES" grep -q "^# Linux/arm64 $KVER Kernel Configuration" "$cfg"
  for s in $KCRIT; do chk "CONFIG_$s=y" grep -q "^CONFIG_$s=y" "$cfg"; done
  chk "CONFIG_MTK_NET_PHYLIB or built-in Mediatek PHY support present" bash -c 'grep -qE "^CONFIG_(MTK_NET_PHYLIB|MEDIATEK_GE_PHY)=(y|m)" "$1"' _ "$cfg"
  chk "kernel timer HZ=1000 (CONFIG_HZ_1000=y, CONFIG_HZ=1000)" bash -c 'grep -q "^CONFIG_HZ_1000=y" "$1" && grep -q "^CONFIG_HZ=1000$" "$1" && ! grep -q "^CONFIG_HZ_100=y" "$1"' _ "$cfg"
  chk "NO_HZ unchanged (NO_HZ_IDLE=y, no NO_HZ_FULL)" bash -c 'grep -q "^CONFIG_NO_HZ_IDLE=y" "$1" && ! grep -q "^CONFIG_NO_HZ_FULL=y" "$1"' _ "$cfg"
  chk "no leftover symbol of the left-out Airoha drivers" bash -c '! grep -qE "^CONFIG_(NET_DSA_AN8855|AIROHA_EN8801SC_PHY|AIR_AN8855_PHY|MFD_AIROHA_AN8855)=" "$1"' _ "$cfg"
}

case "$STAGE" in
pre)
  echo "[pre] patch set is present in the source tree"
  chk "mediatek has the 7.3 testing kernel" grep -q 'KERNEL_TESTING_PATCHVER:=7.3' target/linux/mediatek/Makefile
  chk "kernel-7.3 is $KVER" grep -q "LINUX_VERSION-7.3 = .8" target/linux/generic/kernel-7.3
  chk "mt7622 has a 7.3 kernel config" test -f target/linux/mediatek/mt7622/config-7.3
  chk "mt7622 7.3 config has no Airoha driver lines left over" bash -c '! grep -qE "AN8855|EN8801SC" target/linux/mediatek/mt7622/config-7.3'
  chk "mediatek has patches-7.3 and files-7.3" bash -c 'test -d target/linux/mediatek/patches-7.3 && test -d target/linux/mediatek/files-7.3'
  chk "generic has backport/pending/hack for 7.3" bash -c 'test -d target/linux/generic/backport-7.3 && test -d target/linux/generic/pending-7.3 && test -d target/linux/generic/hack-7.3'
  chk "fitblk kernel patch (pending-7.3/510)" has_glob 'target/linux/generic/pending-7.3/510-block-add-uImage.FIT-subimage-block-driver*'
  chk "mtk-bmt kernel patch (hack-7.3/430)" has_glob 'target/linux/generic/hack-7.3/430-mtk-bmt-support*'
  chk "mac80211 7.3 build fix (wireless_nlevent_flush net namespace)" test -f package/kernel/mac80211/patches/subsys/514-wifi-cfg80211-pass-the-net-namespace-to-wireless_nlevent_flush.patch
  chk "kernel-build.mk: new 7.3 symbols take their Kconfig default (FAIL_ON_UNCONFIGURED not exported)" bash -c '! grep -q "export FAIL_ON_UNCONFIGURED" include/kernel-build.mk'
  chk "linux-7.3.8 hash resolved (no placeholder left)" bash -c 'grep -qE "^LINUX_KERNEL_HASH-7.3.8 = [0-9a-f]{64}$" target/linux/generic/kernel-7.3'
  chk "tg3 backport 791 dropped (in 7.3.8 stable)" bash -c '! ls target/linux/generic/backport-7.3/791-v7.4-tg3-* >/dev/null 2>&1'
  chk "mt76 is pending-2026-12-08 (e64dbfa), hash pinned (same as OpenWrt main a09ffc456d)" bash -c 'grep -q "PKG_SOURCE_VERSION:=e64dbfa64ab35b700e0ebe27f94bcf8392fa0d97" package/kernel/mt76/Makefile && grep -q "PKG_MIRROR_HASH:=3d5fc3419776b31be6b85db83ad4114d7607d49806617e709b6ad55464e2b60a" package/kernel/mt76/Makefile'
  for n in 010 011 012; do chk "mt76 revert patch $n (needs OpenWrt main, not taken)" has_glob "package/kernel/mt76/patches/$n-revert-*"; done
  chk "mt76 mt7615 hex.h patch 001 kept" has_glob "package/kernel/mt76/patches/001-mt7615-include-linux-hex.h-for-mac_pton.patch"
  for n in 520 521 522 523 524 525; do chk "mac80211 key/restart fix subsys/$n" has_glob "package/kernel/mac80211/patches/subsys/$n-wifi-mac80211-*"; done
  chk "mac80211 repeated ADDBA patch (subsys/515)" has_glob 'package/kernel/mac80211/patches/subsys/515-wifi-mac80211-accept-a-repeated-ADDBA-request*'
  for n in 9916 9918 9920 9921 9923 9925; do chk "MediaTek eth/WED fix 999-$n" has_glob "target/linux/mediatek/patches-7.3/999-$n-*"; done
  chk "mt7622 config-7.3 sets HZ_1000" bash -c 'grep -q "^CONFIG_HZ_1000=y" target/linux/mediatek/mt7622/config-7.3 && grep -q "^CONFIG_HZ=1000$" target/linux/mediatek/mt7622/config-7.3'
  chk ".config: all packages PIE (PKG_ASLR_PIE_ALL=y)" bash -c 'grep -q "^CONFIG_PKG_ASLR_PIE_ALL=y" .config && ! grep -q "^CONFIG_PKG_ASLR_PIE_REGULAR=y" .config'
  chk "busybox security backports (patches/010..017)" bash -c 'ls package/utils/busybox/patches/014-tar-protect-against-Symlink-Hardlink-attack.patch package/utils/busybox/patches/010-udhcpc-* >/dev/null'
  chk "netifd 2026-12-12" grep -q "PKG_SOURCE_DATE:=2026-12-12" package/network/config/netifd/Makefile
  chk "dropbear 2026.95 (CVE-2026-146431) with the root authorized_keys check" bash -c 'grep -q "^PKG_VERSION:=2026.95$" package/network/services/dropbear/Makefile && grep -q "authorized_keys" package/network/services/dropbear/patches/100-pubkey_path.patch'
  chk "openssl 3.5.10" grep -q "^PKG_VERSION:=3.5.10$" package/libs/openssl/Makefile
  chk "odhcp6c 2026-12-11" grep -q "PKG_SOURCE_DATE:=2026-12-11" package/network/ipv6/odhcp6c/Makefile
  chk "ubox 2026-12-12" grep -q "PKG_SOURCE_DATE:=2026-12-12" package/system/ubox/Makefile
  chk "ucode 2026-11-30" grep -q "PKG_SOURCE_DATE:=2026-11-30" package/utils/ucode/Makefile
  chk "uci 2026-03-12" grep -q "PKG_SOURCE_DATE:=2026-03-12" package/system/uci/Makefile
  chk "ubus 2026-11-23" grep -q "PKG_SOURCE_DATE:=2026-11-23" package/system/ubus/Makefile
  chk "feed: expat 2.8.5" grep -q "^PKG_VERSION:=2.8.5$" feeds/packages/libs/expat/Makefile
  chk "feed: adblock 4.5.11" grep -q "^PKG_VERSION:=4.5.11$" feeds/packages/net/adblock/Makefile
  chk "feed: vsftpd GCC 15 TLS callback fix" test -f feeds/packages/net/vsftpd/patches/011-declare-setup-bio-callbacks.patch
  chk "feed: unbound 1.26.3 (11 CVEs) with the subnet fix (f291e5138), odhcpd.uc unchanged" bash -c 'grep -q "^PKG_VERSION:=1.26.3$" feeds/packages/net/unbound/Makefile && ! git -C feeds/packages diff --quiet HEAD -- net/unbound/files/unbound.sh && git -C feeds/packages diff --quiet HEAD -- net/unbound/files/odhcpd.uc'
  chk "feed: luci-app-unbound reloads on zone apply" grep -q "reload" feeds/luci/applications/luci-app-unbound/htdocs/luci-static/resources/view/unbound/zone-details.js
  chk "feed: luci-app-ksmbd Users tab (rpcd luci.ksmbd) and luci-base Password widgets" bash -c 'test -f feeds/luci/applications/luci-app-ksmbd/root/usr/share/rpcd/ucode/luci.ksmbd.uc && grep -q PasswordConfirm feeds/luci/modules/luci-base/htdocs/luci-static/resources/tools/widgets.js'
  chk "feed: luci-app-unbound Save & Apply fix" bash -c '! git -C feeds/luci diff --quiet HEAD -- applications/luci-app-unbound'
  chk "feed: luci-app-adblock synced (allowurl)" grep -q allowurl feeds/luci/applications/luci-app-adblock/htdocs/luci-static/resources/view/adblock/overview.js
  chk "mediatek audsys power-domain removal patch (patches-7.3/990)" test -f target/linux/mediatek/patches-7.3/990-pmdomain-mt7622-drop-audsys-domain.patch
  chk "L2 bridge offload kernel patches are NOT in the tree" bash -c '! ls target/linux/generic/pending-7.3/675-* >/dev/null 2>&1 && ! ls target/linux/generic/hack-7.3/651-netfilter-xt_FLOWOFFLOAD* >/dev/null 2>&1'
  echo "[pre] E8450 profile"
  chk "device profile $DEVICE exists" grep -q "^TARGET_DEVICES += $DEVICE\$" target/linux/mediatek/image/mt7622.mk
  chk "device tree linksys e8450 ubi" test -f target/linux/mediatek/dts/mt7622-linksys-e8450-ubi.dts
  chk "device tree linksys e8450 (stock layout)" test -f target/linux/mediatek/dts/mt7622-linksys-e8450.dts
  echo "[pre] feeds and extra packages"
  chk "feed luci installed" test -e package/feeds/luci/luci
  for p in chrony vsftpd usbutils adblock unbound ksmbd-tools luci-app-ksmbd luci-app-adblock luci-app-unbound; do
    chk "feed package $p" has_glob "package/feeds/*/$p"
  done
  chk "base package e2fsprogs" has_glob "package/*/e2fsprogs"
  chk "unbound package ships the ucode odhcpd integration (odhcpd.uc)" test -f feeds/packages/net/unbound/files/odhcpd.uc
  chk "extra package qosmate (pinned) in package/" test -f package/qosmate/Makefile
  chk "extra package luci-app-qosmate (pinned) in package/" test -f package/luci-app-qosmate/Makefile
  chk "qosmate packaged by pkgfiles/ (v1.10 layout, first-boot registry)" bash -c 'grep -q "^PKG_VERSION:=1.10.0$" package/qosmate/Makefile && test -x package/qosmate/files/95-qosmate-registry && test -f package/qosmate/usr/lib/qosmate/qosmate-lib-tc.sh'
  chk "luci-app-qosmate installs luci.qosmate_stats" grep -q "luci.qosmate_stats" package/luci-app-qosmate/Makefile
  chk "qosmate first-boot script: valid sh, lists from /rom, restores /rom copies, PRESERVE_CONFIG_FILES=0, .nft kept" bash -c 'f=package/qosmate/files/95-qosmate-registry; sh -n "$f" && grep -q "^INIT=/rom/etc/init.d/qosmate" "$f" && grep -q "cp -p \"/rom\$f\" \"\$f\"" "$f" && grep -q "qosmate.advanced.PRESERVE_CONFIG_FILES=.0." "$f" && grep -q QOSMATE_CUSTOM_RULES_FILE "$f"'
  chk "qosmate backend stamped VERSION=\"1.10.0\" / release" bash -c 'grep -q "^VERSION=\"1.10.0\"$" package/qosmate/etc/init.d/qosmate && grep -q "^UPD_CHANNEL=\"release\"$" package/qosmate/etc/init.d/qosmate'
  chk "qosmate frontend stamped UI_VERSION 1.10.0 / release" bash -c "grep -q \"^const UI_VERSION = '1.10.0';\$\" package/luci-app-qosmate/htdocs/luci-static/resources/view/settings.js && grep -q \"^const UI_UPD_CHANNEL = 'release';\$\" package/luci-app-qosmate/htdocs/luci-static/resources/view/settings.js"
  chk "extra package luci-app-temp-status (pinned) in package/" test -f package/luci-app-temp-status/Makefile
  if [ -f .config ]; then
    echo "[pre] .config after defconfig"
    chk "testing kernel selected in .config" grep -q "^CONFIG_TESTING_KERNEL=y" .config
    chk "device $DEVICE selected" grep -q "^CONFIG_TARGET_mediatek_mt7622_DEVICE_${DEVICE}=y" .config
    for p in $REQUESTED; do chk "requested package $p selected" grep -q "^CONFIG_PACKAGE_${p}=y" .config; done
    for p in $DEPS; do chk "dependency $p pulled in" grep -q "^CONFIG_PACKAGE_${p}=y" .config; done
    chk "dnsmasq is NOT selected (any variant)" bash -c '! grep -qE "^CONFIG_PACKAGE_dnsmasq[a-z-]*=y" .config'
    chk "odhcpd-ipv6only is NOT selected (full odhcpd instead)" bash -c '! grep -q "^CONFIG_PACKAGE_odhcpd-ipv6only=y" .config'
    chk "ip-tiny not selected alongside ip-full" bash -c '! grep -q "^CONFIG_PACKAGE_ip-tiny=y" .config'
    chk "tc-tiny not selected alongside tc-full" bash -c '! grep -q "^CONFIG_PACKAGE_tc-tiny=y" .config'
    echo "  info  selected packages: $(grep -c '^CONFIG_PACKAGE_.*=y' .config) (incl. defaults); kmod/lib counts are not checked"
  else
    bad ".config missing (run make defconfig first)"
  fi
  ;;
src)
  kernel_src_checks
  ;;
cfg)
  kernel_cfg_checks
  ;;
post)
  echo "[post] build output"
  t=bin/targets/mediatek/mt7622
  img=$(ls $t/*"${DEVICE}"*sysupgrade* 2>/dev/null | head -1)
  if [ -n "$img" ]; then
    ok "sysupgrade image: $img"
    chk "image is larger than 4 MB" test "$(stat -c %s "$img")" -gt 4000000
    (cd "$t" && sha256sum "$(basename "$img")" > SHA256SUMS.e8450 && echo "  info  $(cat SHA256SUMS.e8450)")
  else
    bad "no *${DEVICE}*sysupgrade* in $t"
  fi
  man=$(ls $t/*"${DEVICE}"*.manifest 2>/dev/null | head -1)
  if [ -n "$man" ]; then
    echo "[post] package manifest ($man)"
    for p in $REQUESTED $DEPS; do chk "manifest has $p" grep -q "^${p} - " "$man"; done
    for p in fitblk kmod-mt7915e kmod-mt7915-firmware kmod-mt7622-firmware kmod-usb3 uboot-envtools; do chk "manifest has $p" grep -q "^${p} - " "$man"; done
    chk "manifest has NO dnsmasq" bash -c '! grep -qE "^dnsmasq[a-z-]* - " "'"$man"'"'
    chk "manifest has NO odhcpd-ipv6only" bash -c '! grep -q "^odhcpd-ipv6only - " "'"$man"'"'
    chk "kernel in manifest is 7.3" grep -q '^kernel - 7\.3' "$man"
    echo "  info  $(grep '^kernel - ' "$man")"
    echo "  info  $(grep -c ' - ' "$man") packages in image"
  else
    bad "no manifest file found"
  fi
  kernel_src_checks
  kernel_cfg_checks
  root=$(ls -d build_dir/target-*/root-mediatek 2>/dev/null | head -1)
  if [ -n "$root" ]; then
    echo "[post] PIE: ELF e_type (byte 16) must be 3 (DYN), 2 is EXEC"
    for b in usr/sbin/unbound usr/sbin/vsftpd usr/sbin/chronyd usr/bin/iperf3; do
      et=$(od -An -tu2 -j16 -N2 "$root/$b" 2>/dev/null | tr -d ' ')
      chk "$b is PIE (e_type=${et:-missing})" test "$et" = 3
    done
    echo "  info  non-PIE ELF executables left in the rootfs: $(find "$root"/usr/sbin "$root"/usr/bin "$root"/sbin "$root"/bin -type f 2>/dev/null | while read -r f; do [ "$(head -c4 "$f" | od -An -c | tr -d ' ')" = '177ELF' ] && [ "$(od -An -tu2 -j16 -N2 "$f" | tr -d ' ')" = 2 ] && echo -n "${f#$root/} "; done)"
    echo "[post] rootfs contents ($root) - warnings only"
    soft "kernel modules are $KVER"  has_glob "$root/lib/modules/$KVER"
    soft "unbound odhcpd.uc"         test -x "$root/usr/lib/unbound/odhcpd.uc"
    soft "odhcpd daemon"             test -x "$root/usr/sbin/odhcpd"
    soft "NO dnsmasq binary"         bash -c '! test -e "'"$root"'/usr/sbin/dnsmasq"'
    chk "qosmate init stamped 1.10.0" bash -c 'grep -q "^VERSION=\"1.10.0\"$" "'"$root"'/etc/init.d/qosmate"'
    chk "qosmate frontend stamped 1.10.0" grep -qF "const UI_VERSION = '1.10.0';" "$root/www/luci-static/resources/view/qosmate/settings.js"
    echo "[post] qosmate: every file the start check of the packaged release looks for is in the image (else it fetches from GitHub)"
    qm_files=$( _NL_='
'; eval "$(sed -n '/^### Local paths/,/^# Silence shellcheck/p' "$root/etc/init.d/qosmate")"; for f in $QOSMATE_GEN_FILES_BACKEND $QOSMATE_EXTRA_FILES_BACKEND $QOSMATE_GEN_FILES_FRONTEND $QOSMATE_JS_FILES_FRONTEND $QOSMATE_EXTRA_FILES_FRONTEND; do echo "$f"; done )
    chk "qosmate file list read from the init script ($(echo "$qm_files" | grep -c /) files)" test "$(echo "$qm_files" | grep -c /)" -ge 25
    for f in $qm_files; do chk "qosmate file $f" test -f "$root$f"; done
    chk "qosmate first-boot registry script" test -x "$root/etc/uci-defaults/95-qosmate-registry"
    chk "no old-layout /etc/qosmate.sh in the image" test ! -e "$root/etc/qosmate.sh"
    chk "qosmate default config"    test -f "$root/etc/config/qosmate"
    soft "unbound daemon"            test -x "$root/usr/sbin/unbound"
    soft "unbound-control"           test -x "$root/usr/sbin/unbound-control"
    soft "unbound-checkconf"         test -x "$root/usr/sbin/unbound-checkconf"
    soft "unbound-anchor"            test -x "$root/usr/sbin/unbound-anchor"
    soft "chronyd"                   test -x "$root/usr/sbin/chronyd"
    soft "vsftpd"                    test -x "$root/usr/sbin/vsftpd"
    # ksmbd.mountd and lsusb are symlinks to /usr/libexec (absolute targets), which do not resolve on the build host: test the link itself
    soft "ksmbd.mountd"              bash -c 'test -L "$1" || test -x "$1"' _ "$root/usr/sbin/ksmbd.mountd"
    soft "ksmbd.tools (libexec)"     test -x "$root/usr/libexec/ksmbd.tools"
    soft "lsusb"                     bash -c 'test -L "$1" || test -x "$1"' _ "$root/usr/bin/lsusb"
    soft "lsusb-usbutils (libexec)"  test -x "$root/usr/libexec/lsusb-usbutils"
    soft "e2fsck"                    test -x "$root/usr/sbin/e2fsck"
    soft "block (block-mount)"       test -x "$root/sbin/block"
    soft "fitblk (UBI FIT boot)"     test -x "$root/usr/sbin/fitblk"
    soft "temp-status rpcd script"   test -f "$root/usr/share/rpcd/ucode/luci.temp-status"
    # ext4 is built into the E8450 kernel (CONFIG_EXT4_FS=y), so kmod-fs-ext4 ships no ext4.ko: check the kernel config instead
    soft "ext4 built into the kernel" bash -c 'grep -q "^CONFIG_EXT4_FS=y" "$(ls -d build_dir/target-*/linux-mediatek_mt7622/linux-7.3.*/.config | head -1)"' 
    soft "usb-storage-uas module"    has_glob "$root/lib/modules/*/uas.ko"
    soft "mt7915e module"            has_glob "$root/lib/modules/*/mt7915e.ko"
    soft "sch_cake module"           has_glob "$root/lib/modules/*/sch_cake.ko"
  else
    warn "rootfs dir not found (not fatal; manifest checks above still apply)"
  fi
  ;;
*)
  echo "usage: check.sh pre|src|cfg|post <openwrt-dir>"; exit 2 ;;
esac

echo
if [ "$fail" -eq 0 ]; then echo "ALL CHECKS PASSED ($STAGE)"; else echo "CHECKS FAILED ($STAGE) - do not flash"; fi
exit "$fail"
