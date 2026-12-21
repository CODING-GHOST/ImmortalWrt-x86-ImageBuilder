# 在根文件系统打包前修复看门狗后端。
.PHONY: watchdog-compat
prepare_rootfs: watchdog-compat
watchdog-compat:
	bash "$(TOPDIR)/shell/watchdog-compat.sh" "$(TARGET_DIR)"
	touch "$(WATCHDOG_CHECKED)"
