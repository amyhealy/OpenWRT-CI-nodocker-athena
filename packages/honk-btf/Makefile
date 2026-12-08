# SPDX-License-Identifier: GPL-2.0-only
#
# honk-btf：给 honk（CO-RE eBPF）准备内核 BTF，但不把 BTF 编进内核 Image。
#
# 背景：honk 运行时需要 BTF。最省事的做法是 CONFIG_KERNEL_DEBUG_INFO_BTF=y，
# 让内核自己产出 /sys/kernel/btf/vmlinux。但 arm64 的 .BTF 段落在 rodata 里，
# objcopy -O binary 会把它一起写进 Image；jdcloud_re-cs-02 的内核槽位被
# KERNEL_SIZE := 6144k 卡死（rootfs 在 eMMC 上从 6 MiB 偏移开始），BTF 一进来
# uImage.itb 就 7.4 MiB，Build/check-size 直接把 itb 删掉，整个镜像生成失败。
#
# 这里改成：内核只开 DEBUG_INFO + 关 REDUCED（完整 DWARF），Image 大小不变；
# 本包在内核编译完成后用 pahole 从 $(LINUX_DIR)/vmlinux 里把 BTF 单独编码出来，
# 装到 /usr/lib/debug/boot/vmlinux。honk-core 与 luci-app-honk 的 control.sh
# 都会回退到这个路径（见 honk/files/control.sh 的 kernel_btf_path）。

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=honk-btf
PKG_VERSION:=$(LINUX_VERSION)
PKG_RELEASE:=1

include $(INCLUDE_DIR)/package.mk

define Package/honk-btf
  SECTION:=kernel
  CATEGORY:=Kernel
  TITLE:=Detached kernel BTF for honk (CO-RE eBPF)
  DEPENDS:=@KERNEL_DEBUG_INFO
endef

define Package/honk-btf/description
  Extracts a detached BTF blob out of the freshly built target kernel and
  installs it as /usr/lib/debug/boot/vmlinux, so CO-RE programs (honk) load
  on kernels that cannot embed CONFIG_DEBUG_INFO_BTF because the device has a
  fixed 6 MiB kernel slot.
endef

define Package/honk-btf/install
	$(INSTALL_DIR) $(1)/usr/lib/debug/boot
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/vmlinux.btf $(1)/usr/lib/debug/boot/vmlinux
	$(LN) vmlinux $(1)/usr/lib/debug/boot/vmlinux-$(LINUX_VERSION)
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Compile
	@test -x $(STAGING_DIR_HOST)/bin/pahole || { \
		echo "honk-btf: pahole missing in $(STAGING_DIR_HOST)/bin"; \
		echo "honk-btf: tools/dwarves must be built (see Scripts/Settings.sh)"; \
		exit 1; }
	@test -f $(LINUX_DIR)/vmlinux || { \
		echo "honk-btf: $(LINUX_DIR)/vmlinux not found"; exit 1; }
	$(STAGING_DIR_HOST)/bin/pahole \
		--jobs=4 \
		--btf_encode_detached=$(PKG_BUILD_DIR)/vmlinux.btf \
		$(LINUX_DIR)/vmlinux
	@test -s $(PKG_BUILD_DIR)/vmlinux.btf || { \
		echo "honk-btf: pahole produced an empty BTF blob"; exit 1; }
	@ls -l $(PKG_BUILD_DIR)/vmlinux.btf
endef

$(eval $(call BuildPackage,honk-btf))
