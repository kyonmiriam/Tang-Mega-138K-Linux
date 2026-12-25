# Author: Rosemary_HSN
################################################################################
#
# p7zip-full
#
################################################################################

P7ZIP_FULL_VERSION = 17.05
P7ZIP_FULL_SITE = $(call github,p7zip-project,p7zip,v$(P7ZIP_FULL_VERSION))
P7ZIP_FULL_DL_SUBDIR = p7zip
P7ZIP_FULL_LICENSE = LGPL-2.1+ with unRAR restriction
P7ZIP_FULL_LICENSE_FILES = DOC/License.txt
P7ZIP_FULL_DEPENDENCIES = ae350-sync

define P7ZIP_FULL_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D) \
		CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" \
		ALLFLAGS_C="$(TARGET_CFLAGS)" \
		ALLFLAGS_CPP="$(TARGET_CXXFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS) -Wl,--as-needed" \
		LIBS="$(STAGING_DIR)/usr/lib/libae350_sync.a" 7z
endef

define P7ZIP_FULL_INSTALL_TARGET_CMDS
	rm -f $(TARGET_DIR)/usr/bin/7z $(TARGET_DIR)/usr/bin/7z.so
	rm -f $(TARGET_DIR)/usr/bin/Codecs/Rar.so
	$(INSTALL) -D -m 0755 $(@D)/bin/7z $(TARGET_DIR)/usr/libexec/p7zip/7z
	$(INSTALL) -D -m 0755 $(@D)/bin/7z.so $(TARGET_DIR)/usr/libexec/p7zip/7z.so
	$(INSTALL) -D -m 0755 $(@D)/bin/Codecs/Rar.so \
		$(TARGET_DIR)/usr/libexec/p7zip/Codecs/Rar.so
	printf '#!/bin/sh\ncd /usr/libexec/p7zip || exit 1\nexec ./7z "$$@"\n' \
		> $(TARGET_DIR)/usr/bin/7z
	chmod 0755 $(TARGET_DIR)/usr/bin/7z
endef

$(eval $(generic-package))
