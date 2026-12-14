# E8450_Kernel7 packaging of qosmate (replaces the repo's Makefile, which still says 0.5.48 and installs only
# /etc/qosmate.sh, the init script, the hotplug script and the config). This installs every backend file the
# init script of the pinned release checks at start (QOSMATE_GEN_FILES_BACKEND), at the paths of that release,
# so the first start finds nothing missing and does not fetch files from GitHub.
include $(TOPDIR)/rules.mk

PKG_NAME:=qosmate
PKG_VERSION:=1.10.0
PKG_RELEASE:=1

PKG_MAINTAINER:=Markus Hütter <mh@hudra.net>
PKG_LICENSE:=GPL-3.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/qosmate
  SECTION:=net
  CATEGORY:=Base system
  TITLE:=QoSmate - Quality of Service management tool
  DEPENDS:=+kmod-sched +ip-full +kmod-veth +tc-full +kmod-netem +kmod-sched-ctinfo +kmod-ifb +kmod-sched-cake +kmod-sched-red
  PKGARCH:=all
endef

define Package/qosmate/description
  QoSmate is a Quality of Service management tool for OpenWrt
endef

define Build/Prepare
endef

define Build/Compile
endef

define Package/qosmate/conffiles
/etc/config/qosmate
endef

define Package/qosmate/install
	$(INSTALL_DIR) $(1)/etc/init.d $(1)/etc/hotplug.d/iface $(1)/etc/config $(1)/etc/uci-defaults $(1)/etc/qosmate.d
	$(INSTALL_DIR) $(1)/usr/lib/qosmate $(1)/usr/lib/tc $(1)/usr/share/qosmate

	$(INSTALL_BIN) ./etc/init.d/qosmate $(1)/etc/init.d/
	$(INSTALL_BIN) ./etc/init.d/qosmate-autorate $(1)/etc/init.d/
	$(INSTALL_CONF) ./etc/hotplug.d/iface/13-qosmateHotplug $(1)/etc/hotplug.d/iface/
	$(INSTALL_CONF) ./etc/config/qosmate $(1)/etc/config/
	$(INSTALL_DATA) ./etc/config/qosmate $(1)/usr/share/qosmate/qosmate-defaults

	$(INSTALL_BIN) ./etc/qosmate.sh $(1)/usr/lib/qosmate/qosmate.sh
	$(INSTALL_BIN) ./etc/qosmate-autorate.sh $(1)/usr/lib/qosmate/qosmate-autorate.sh
	$(INSTALL_DATA) ./etc/qosmate-autorate-tc.sh $(1)/usr/lib/qosmate/qosmate-autorate-tc.sh
	$(INSTALL_DATA) ./usr/lib/qosmate/qosmate-lib-*.sh $(1)/usr/lib/qosmate/
	$(INSTALL_DATA) ./usr/lib/tc/*.dist $(1)/usr/lib/tc/

	$(INSTALL_BIN) ./files/95-qosmate-registry $(1)/etc/uci-defaults/
endef

$(eval $(call BuildPackage,qosmate))
