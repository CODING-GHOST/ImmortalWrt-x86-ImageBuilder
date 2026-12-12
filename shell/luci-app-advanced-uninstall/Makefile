# SPDX-License-Identifier: Apache-2.0

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-advanced-uninstall
PKG_VERSION:=2.0.2
PKG_RELEASE:=2
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/$(PKG_NAME)
  SECTION:=luci
  CATEGORY:=LuCI
  TITLE:=LuCI Advanced Uninstall Manager
  DEPENDS:=+luci-app-package-manager
  PKGARCH:=all
endef

define Package/$(PKG_NAME)/description
  Search installed APKs and remove multiple packages through LuCI's package manager.
endef

define Build/Prepare
	$(INSTALL_DIR) $(PKG_BUILD_DIR)
	$(CP) ./LICENSE $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

define Package/$(PKG_NAME)/install
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/uninstall $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./main.js $(1)/www/luci-static/resources/view/uninstall/main.js
	$(INSTALL_DATA) ./root/usr/share/luci/menu.d/luci-app-advanced-uninstall.json $(1)/usr/share/luci/menu.d/
endef

$(eval $(call BuildPackage,$(PKG_NAME)))
