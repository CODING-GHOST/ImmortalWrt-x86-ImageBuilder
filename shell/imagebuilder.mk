# Loaded as GNUmakefile only in the ImageBuilder directory. Explicit -f
# submakes (notably prereq-build.mk) must keep their own MAKEFILE_LIST.
include Makefile

# The 25.12 formatter carries a version forward to subsequent unversioned
# packages. Put local version constraints after all ordinary package names.
ifeq ($(MAKECMDGOALS),package_install)
ifneq ($(HOMEPROXY_CHECKED),)
-include $(TOPDIR)/packages/proxy-versions.mk
endif
endif

ifeq ($(MAKECMDGOALS),prepare_rootfs)
ifneq ($(PASSWALL2_CHECKED),)
include $(TOPDIR)/shell/passwall2.mk
endif
ifneq ($(HOMEPROXY_CHECKED),)
include $(TOPDIR)/shell/homeproxy.mk
endif
ifneq ($(WATCHDOG_CHECKED),)
include $(TOPDIR)/shell/watchdog.mk
endif
endif
