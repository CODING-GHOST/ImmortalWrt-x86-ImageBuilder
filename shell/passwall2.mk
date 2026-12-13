# APKs are installed by the time ImageBuilder invokes prepare_rootfs.
ifeq ($(MAKECMDGOALS),prepare_rootfs)
.PHONY: passwall2-defaults
prepare_rootfs: passwall2-defaults
passwall2-defaults:
	bash "$(TOPDIR)/shell/passwall2-defaults.sh" "$(TARGET_DIR)" "$(PASSWALL2_GEO)"
	touch "$(PASSWALL2_CHECKED)"
endif
