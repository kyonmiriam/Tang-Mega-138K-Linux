# Author: Rosemary_HSN
################################################################################
#
# ae350-sync
#
################################################################################

AE350_SYNC_VERSION = 1.0
AE350_SYNC_SITE = $(BR2_EXTERNAL_R106A_PATH)/package/ae350-sync/src
AE350_SYNC_SITE_METHOD = local
AE350_SYNC_LICENSE = MIT
AE350_SYNC_INSTALL_STAGING = YES

define AE350_SYNC_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -fPIC -fno-builtin \
		-march=rv32imfdc_zicsr_zifencei -mabi=ilp32d \
		-c $(@D)/sync_primed.c -o $(@D)/sync_primed.o
	$(TARGET_AR) rcs $(@D)/libae350_sync.a $(@D)/sync_primed.o
endef

define AE350_SYNC_INSTALL_STAGING_CMDS
	$(INSTALL) -D -m 0644 $(@D)/libae350_sync.a \
		$(STAGING_DIR)/usr/lib/libae350_sync.a
endef

$(eval $(generic-package))
