# Loaded as GNUmakefile only in the ImageBuilder directory. Explicit -f
# submakes (notably prereq-build.mk) must keep their own MAKEFILE_LIST.
include Makefile

ifeq ($(MAKECMDGOALS),prepare_rootfs)
ifneq ($(PASSWALL2_CHECKED),)
include $(TOPDIR)/shell/passwall2.mk
endif
ifneq ($(HOMEPROXY_CHECKED),)
include $(TOPDIR)/shell/homeproxy.mk
endif
endif
