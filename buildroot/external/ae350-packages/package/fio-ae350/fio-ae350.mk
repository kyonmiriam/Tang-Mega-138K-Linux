# Author: Rosemary_HSN
################################################################################
#
# fio-ae350
#
################################################################################

FIO_AE350_VERSION = 3.38
FIO_AE350_SITE = https://brick.kernel.dk/snaps
FIO_AE350_SOURCE = fio-$(FIO_AE350_VERSION).tar.gz
FIO_AE350_DL_SUBDIR = fio
FIO_AE350_LICENSE = GPL-2.0
FIO_AE350_LICENSE_FILES = COPYING MORAL-LICENSE
FIO_AE350_DEPENDENCIES = ae350-sync zlib
FIO_AE350_OPTS = --disable-native --cc="$(TARGET_CC)" \
	--extra-cflags="$(TARGET_CFLAGS)" --disable-http --disable-libnfs \
	--disable-shm

define FIO_AE350_CONFIGURE_CMDS
	(cd $(@D); $(TARGET_MAKE_ENV) ./configure $(FIO_AE350_OPTS))
endef

define FIO_AE350_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D) fio \
		LDFLAGS="$(TARGET_LDFLAGS) -Wl,--as-needed" \
		EXTLIBS="$(STAGING_DIR)/usr/lib/libae350_sync.a"
endef

define FIO_AE350_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/fio $(TARGET_DIR)/usr/bin/fio
endef

$(eval $(generic-package))
