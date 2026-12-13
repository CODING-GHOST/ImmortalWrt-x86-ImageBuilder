# ImageBuilder installs APKs before calling make -s prepare_rootfs.
ifeq ($(MAKECMDGOALS),prepare_rootfs)
.PHONY: homeproxy-compat
prepare_rootfs: homeproxy-compat
homeproxy-compat:
	bash "$(TOPDIR)/shell/homeproxy-compat.sh" "$(TARGET_DIR)"
	touch "$(HOMEPROXY_CHECKED)"
endif
