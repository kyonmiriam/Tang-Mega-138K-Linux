# Author: Rosemary_HSN
################################################################################
#
# gcc-target
#
# Cross-native GCC: built on the x86_64 host with the Buildroot cross
# compiler, but the resulting compiler runs on the riscv32 musl target.
#
################################################################################

GCC_TARGET_VERSION = 13.4.0
GCC_TARGET_SOURCE = gcc-$(GCC_TARGET_VERSION).tar.xz
GCC_TARGET_SITE = $(BR2_GNU_MIRROR:/=)/gcc/gcc-$(GCC_TARGET_VERSION)
GCC_TARGET_DL_SUBDIR = gcc
GCC_TARGET_LICENSE = GPL-2.0, GPL-3.0, LGPL-2.1, LGPL-3.0
GCC_TARGET_LICENSE_FILES = COPYING COPYING3 COPYING.LIB COPYING3.LIB
GCC_TARGET_CPE_ID_VENDOR = gnu
GCC_TARGET_CPE_ID_PRODUCT = gcc

GCC_TARGET_DEPENDENCIES = binutils gmp mpfr mpc

GCC_TARGET_GCC_LIBDIR = /usr/lib/gcc/$(GNU_TARGET_NAME)/$(GCC_TARGET_VERSION)

# The on-target compiler is compiled for rv32imfdc (no A) and links a
# no-A static libstdc++ so the compiler itself contains no hardware LR/SC
# or AMO instructions.  This is required by the AE350 single-hart
# software-atomic policy; the cross toolchain's own libstdc++.a is built
# with the platform default rv32imafdc and must not be used here.
GCC_TARGET_NOA_MARCH = -march=rv32imfdc_zicsr_zifencei

# Wrapper compilers add the no-A march only to target compilations.  The
# GCC build-side generators must keep using the host x86 compiler and must
# not see this flag.
define GCC_TARGET_CREATE_NOA_WRAPPERS
	printf '#!/bin/sh\nexec %s $(GCC_TARGET_NOA_MARCH) "$$@"\n' \
		"$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-gcc" > $(@D)/noa-cc
	printf '#!/bin/sh\nexec %s $(GCC_TARGET_NOA_MARCH) "$$@"\n' \
		"$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-g++" > $(@D)/noa-cxx
	chmod +x $(@D)/noa-cc $(@D)/noa-cxx
endef
GCC_TARGET_PRE_CONFIGURE_HOOKS += GCC_TARGET_CREATE_NOA_WRAPPERS

define GCC_TARGET_BUILD_NOA_LIBSTDCXX
	rm -rf $(@D)/libstdcxx-noa-build $(@D)/libstdcxx-noa-root
	mkdir -p $(@D)/libstdcxx-noa-build
	(cd $(@D)/libstdcxx-noa-build && \
		$(TARGET_CONFIGURE_OPTS) \
		CC="$(@D)/noa-cc" \
		CXX="$(@D)/noa-cxx" \
		CPPFLAGS="-I$(HOST_DIR)/$(GNU_TARGET_NAME)/include/c++/$(GCC_TARGET_VERSION)/$(GNU_TARGET_NAME)/bits" \
		LIBS="-lpthread" \
		$(@D)/libstdc++-v3/configure \
			--host=$(GNU_TARGET_NAME) \
			--target=$(GNU_TARGET_NAME) \
			--build=$(GNU_HOST_NAME) \
			--prefix=/usr \
			--disable-shared \
			--enable-static \
			--disable-multilib \
			--disable-nls \
			--disable-libstdcxx-pch)
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D)/libstdcxx-noa-build
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D)/libstdcxx-noa-build \
		DESTDIR=$(@D)/libstdcxx-noa-root install
endef
GCC_TARGET_PRE_CONFIGURE_HOOKS += GCC_TARGET_BUILD_NOA_LIBSTDCXX

# GCC is written in C++; the Buildroot cross toolchain must provide the
# cross g++ (BR2_TOOLCHAIN_BUILDROOT_CXX selects it in Config.in).
GCC_TARGET_CONF_OPTS = \
	--target=$(GNU_TARGET_NAME) \
	--with-sysroot=/ \
	--with-native-system-header-dir=/usr/include \
	--with-build-sysroot=$(STAGING_DIR) \
	--with-build-time-tools=$(HOST_DIR)/$(GNU_TARGET_NAME)/bin \
	--prefix=/usr \
	--exec-prefix=/usr \
	--bindir=/usr/bin \
	--libdir=/usr/lib \
	--libexecdir=/usr/lib \
	--enable-languages=c,c++ \
	--disable-bootstrap \
	--disable-multilib \
	--disable-fixincludes \
	--disable-lto \
	--disable-libssp \
	--disable-libquadmath \
	--disable-libquadmath-support \
	--disable-libsanitizer \
	--disable-libitm \
	--disable-libgomp \
	--disable-libstdcxx \
	--disable-decimal-float \
	--disable-nls \
	--disable-werror \
	--enable-__cxa_atexit \
	--disable-shared \
	--enable-threads=posix \
	--enable-tls \
	--with-gnu-ld \
	--with-gmp=$(STAGING_DIR)/usr \
	--with-mpfr=$(STAGING_DIR)/usr \
	--with-mpc=$(STAGING_DIR)/usr \
	--without-isl \
	--without-cloog \
	--without-zstd \
	--with-arch=$(GCC_TARGET_ARCH) \
	--with-abi=$(GCC_TARGET_ABI) \
	--with-pkgversion="AE350 on-target GCC $(GCC_TARGET_VERSION)" \
	--with-bugurl="https://gitlab.com/buildroot.org/buildroot/-/issues"

# The AE350 libatomic patches live in the same global patch directory used
# for the cross GCC.  Apply them explicitly: the package is named
# gcc-target, so package/gcc patches are not picked up automatically.
define GCC_TARGET_APPLY_AE350_PATCHES
	$(APPLY_PATCHES) $(@D) \
		$(BR2_EXTERNAL_AE350_ILP32D_PATH)/patches/gcc \*.patch
endef
GCC_TARGET_POST_PATCH_HOOKS += GCC_TARGET_APPLY_AE350_PATCHES

define GCC_TARGET_CONFIGURE_CMDS
	mkdir -p $(@D)/build
	ln -sf ../configure $(@D)/build/configure
	(cd $(@D)/build && rm -rf config.cache; \
		$(TARGET_CONFIGURE_OPTS) \
		$(TARGET_MAKE_ENV) \
		CC_FOR_BUILD="$(HOSTCC)" \
		CXX_FOR_BUILD="$(HOSTCXX)" \
		CFLAGS_FOR_BUILD="$(HOST_CFLAGS)" \
		CXXFLAGS_FOR_BUILD="$(HOST_CXXFLAGS)" \
		LDFLAGS_FOR_BUILD="$(HOST_LDFLAGS)" \
		CC="$(@D)/noa-cc" \
		CXX="$(@D)/noa-cxx" \
		LDFLAGS="$(TARGET_LDFLAGS) -L$(@D)/libstdcxx-noa-root/usr/lib -L$(@D)/build/$(GNU_TARGET_NAME)/libgcc -static-libstdc++ -static-libgcc" \
		./configure \
		--build=$(GNU_HOST_NAME) \
		--host=$(GNU_TARGET_NAME) \
		$(GCC_TARGET_CONF_OPTS) \
	)
endef

# Build the compiler proper, then build a no-A target libgcc with the
# existing cross compiler.  The no-A libgcc is used for both the cc1 link
# and the on-target gcc runtime, so the compiler and its unwinder contain
# no hardware LR/SC or AMO.  The patched libatomic remains available for
# user programs that need atomics.
define GCC_TARGET_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D)/build \
		CC_FOR_TARGET="$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-gcc" \
		AR_FOR_TARGET="$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-gcc-ar" \
		RANLIB_FOR_TARGET="$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-gcc-ranlib" \
		NM_FOR_TARGET="$(HOST_DIR)/bin/$(GNU_TARGET_NAME)-gcc-nm" \
		CFLAGS_FOR_TARGET="$(TARGET_CFLAGS) $(GCC_TARGET_NOA_MARCH)" \
		CXXFLAGS_FOR_TARGET="$(TARGET_CXXFLAGS) $(GCC_TARGET_NOA_MARCH)" \
		all-gcc all-target-libgcc
	# The first cc1/xgcc/collect2 links happened before the no-A libgcc
	# existed in the build tree.  Force a relink now that it does.
	rm -f $(@D)/build/gcc/cc1 $(@D)/build/gcc/xgcc \
		$(@D)/build/gcc/collect2 $(@D)/build/gcc/lto-wrapper \
		$(@D)/build/gcc/cpp $(@D)/build/gcc/gcov \
		$(@D)/build/gcc/gcov-tool $(@D)/build/gcc/gcov-dump
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D)/build all-gcc
endef

define GCC_TARGET_INSTALL_TARGET_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(@D)/build \
		DESTDIR=$(TARGET_DIR) install-gcc

	# Target libgcc/crt objects are the no-A libgcc built above; the
	# compiler proper is the cross-native artifact.
	mkdir -p $(TARGET_DIR)$(GCC_TARGET_GCC_LIBDIR)
	cp -dpf \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtbegin.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtbeginS.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtbeginT.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtend.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtendS.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crti.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/crtn.o \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/libgcc.a \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/libgcov.a \
		$(TARGET_DIR)$(GCC_TARGET_GCC_LIBDIR)/

	# Buildroot's target-finalize deletes usr/include and every *.a from
	# the target.  Keep a staging copy of the no-A gcc runtime so the
	# post-build script can restore it after that removal.
	mkdir -p $(STAGING_DIR)/usr/lib/gcc-target
	cp -dpf $(@D)/build/$(GNU_TARGET_NAME)/libgcc/libgcc.a \
		$(@D)/build/$(GNU_TARGET_NAME)/libgcc/libgcov.a \
		$(STAGING_DIR)/usr/lib/gcc-target/

	# Stable command names: gcc/cc plus the Buildroot triplet aliases.
	ln -sf gcc $(TARGET_DIR)/usr/bin/cc
	ln -sf gcc $(TARGET_DIR)/usr/bin/$(GNU_TARGET_NAME)-gcc
	ln -sf gcc-$(GCC_TARGET_VERSION) \
		$(TARGET_DIR)/usr/bin/$(GNU_TARGET_NAME)-gcc-$(GCC_TARGET_VERSION)
	# C++ driver names (cc1plus is installed by install-gcc).  GCC's
	# install-driver normally creates g++; create it explicitly if the
	# install layout does not.
	if [ ! -e $(TARGET_DIR)/usr/bin/g++ ]; then \
		ln -sf gcc $(TARGET_DIR)/usr/bin/g++; \
	fi
	ln -sf g++ $(TARGET_DIR)/usr/bin/c++
	ln -sf g++ $(TARGET_DIR)/usr/bin/$(GNU_TARGET_NAME)-g++
	if [ -e $(TARGET_DIR)/usr/bin/g++-$(GCC_TARGET_VERSION) ]; then \
		ln -sf g++-$(GCC_TARGET_VERSION) \
			$(TARGET_DIR)/usr/bin/$(GNU_TARGET_NAME)-g++-$(GCC_TARGET_VERSION); \
	fi

	# unversioned binutils names for the compiler driver
	for t in as ld ar ranlib nm objcopy objdump readelf strip strings \
		addr2line size; do \
		if [ ! -e $(TARGET_DIR)/usr/bin/$$t ] && \
		   [ -e $(TARGET_DIR)/usr/bin/$(GNU_TARGET_NAME)-$$t ]; then \
			ln -sf $(GNU_TARGET_NAME)-$$t $(TARGET_DIR)/usr/bin/$$t; \
		fi; \
	done

	# C++ runtime/development files.  The cross toolchain is built with
	# A disabled (BR2_RISCV_ISA_RVA is not set), so its libstdc++ is the
	# no-A library; do not rebuild an A-coded variant here.
	for f in libstdc++.a libstdc++fs.a libstdc++exp.a \
		libstdc++.so libstdc++.so.6 libstdc++.so.6.0.32; do \
		if [ -e $(STAGING_DIR)/usr/lib/$$f ]; then \
			cp -dpf $(STAGING_DIR)/usr/lib/$$f $(TARGET_DIR)/usr/lib/; \
		fi; \
	done

	# C++ standard-library headers live in the cross toolchain include
	# directory (host/<triplet>/include/c++), not in the staging sysroot.
	if [ -d $(HOST_DIR)/$(GNU_TARGET_NAME)/include/c++ ]; then \
		mkdir -p $(TARGET_DIR)/usr/include $(STAGING_DIR)/usr/include; \
		cp -a $(HOST_DIR)/$(GNU_TARGET_NAME)/include/c++ \
			$(TARGET_DIR)/usr/include/; \
		cp -a $(HOST_DIR)/$(GNU_TARGET_NAME)/include/c++ \
			$(STAGING_DIR)/usr/include/; \
	fi

	# musl development files (Buildroot removes them from the target).
	mkdir -p $(TARGET_DIR)/usr/include $(TARGET_DIR)/usr/lib
	cp -a $(STAGING_DIR)/usr/include/. $(TARGET_DIR)/usr/include/
	cp -dpf \
		$(STAGING_DIR)/lib/crt1.o \
		$(STAGING_DIR)/lib/crti.o \
		$(STAGING_DIR)/lib/crtn.o \
		$(STAGING_DIR)/lib/Scrt1.o \
		$(STAGING_DIR)/lib/rcrt1.o \
		$(STAGING_DIR)/lib/libc.a \
		$(STAGING_DIR)/lib/libc.so \
		$(STAGING_DIR)/lib/libm.a \
		$(STAGING_DIR)/lib/libpthread.a \
		$(STAGING_DIR)/lib/libdl.a \
		$(STAGING_DIR)/lib/librt.a \
		$(STAGING_DIR)/lib/libutil.a \
		$(STAGING_DIR)/lib/libxnet.a \
		$(STAGING_DIR)/lib/libcrypt.a \
		$(STAGING_DIR)/lib/libresolv.a \
		$(TARGET_DIR)/usr/lib/
	cp -dpf $(STAGING_DIR)/lib/libatomic.a \
		$(STAGING_DIR)/lib/libatomic.so \
		$(STAGING_DIR)/lib/libatomic.so.1 \
		$(STAGING_DIR)/lib/libatomic.so.1.2.0 \
		$(TARGET_DIR)/usr/lib/
	ln -sf libatomic.so.1.2.0 $(TARGET_DIR)/usr/lib/libatomic.so.1
	ln -sf libatomic.so.1 $(TARGET_DIR)/usr/lib/libatomic.so

	# Native compiler triplet view (some GCC searches use it).
	mkdir -p $(TARGET_DIR)/usr/$(GNU_TARGET_NAME)
	ln -sfn ../lib $(TARGET_DIR)/usr/$(GNU_TARGET_NAME)/lib
	ln -sfn ../include $(TARGET_DIR)/usr/$(GNU_TARGET_NAME)/include
endef

# The target binutils are built as host==target with libtool, which embeds
# the build-tree .libs directories as RPATH.  Those paths do not exist on
# the board; the needed libraries are installed in /usr/lib.  Strip the
# build RPATH so the target loader uses the normal search path.
define GCC_TARGET_FIX_BINUTILS_RPATH
	for t in as ld ld.bfd ar ranlib nm objcopy objdump readelf strip \
		strings addr2line size c++filt elfedit; do \
		if [ -f $(TARGET_DIR)/usr/bin/$$t ]; then \
			$(HOST_DIR)/bin/patchelf --remove-rpath \
				$(TARGET_DIR)/usr/bin/$$t || exit 1; \
		fi; \
	done
endef
GCC_TARGET_POST_INSTALL_TARGET_HOOKS += GCC_TARGET_FIX_BINUTILS_RPATH

$(eval $(generic-package))
