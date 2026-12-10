#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +
#添加编译日期标识
find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js" -exec sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" {} +

#修改默认WIFI账号密码
WIFI_UC="./package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
ROUTER_TOOL="./package/emortal/luci-app-router-tool/root/etc/config/router-tool"
for file in "$ROUTER_TOOL" "$WIFI_UC"; do
	[ -f "$file" ] && sed -i "s/ssid '.*'/ssid '$WRT_SSID'/g; s/key '.*'/key '$WRT_WORD'/g" "$file"
done

CFG_FILE="./package/base-files/files/bin/config_generate"
#修改默认IP地址
sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" $CFG_FILE
#修改默认主机名
sed -i "s/hostname='.*'/hostname='$WRT_NAME'/g" $CFG_FILE

#配置文件修改
echo "CONFIG_PACKAGE_luci=y" >> ./.config
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-theme-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME=y" >> ./.config
echo "CONFIG_PACKAGE_luci-app-$WRT_THEME-config=y" >> ./.config

#引入私有扩展配置
if [ -f "$GITHUB_WORKSPACE/Config/PRIVATE.txt" ]; then
	echo "Applying private configurations from PRIVATE.txt..."
	cat $GITHUB_WORKSPACE/Config/PRIVATE.txt >> ./.config
fi

#手动调整的插件
if [ -n "$WRT_PACKAGE" ]; then
	echo -e "$WRT_PACKAGE" >> ./.config
fi

#高通平台调整
DTS_PATH="./target/linux/qualcommax/dts/"
if [[ "${WRT_TARGET^^}" == *"QUALCOMMAX"* ]]; then
	#无WIFI配置调整Q6大小
	if [[ "$WRT_WIFI" == "WIFI-NO" ]]; then
		find $DTS_PATH -type f ! -iname '*nowifi*' -exec sed -i 's/ipq\(6018\|8074\).dtsi/ipq\1-nowifi.dtsi/g' {} +
		echo "qualcommax set up nowifi successfully!"
	fi
fi

# 保留仓库上游的 NSS 12.5 固件线（不再强制回退 11.4）
# NSS 统计补丁与固件线无关，11.4 / 12.5 均适用。

# 内核小版本锁定
# 上游 owrt 分支的 target/linux/qualcommax/Makefile 已经是 KERNEL_PATCHVER:=6.18，
# 具体小版本由 target/linux/generic/kernel-6.18 里的 LINUX_VERSION 决定（上游是 .60）。
# 这里升到 6.18.66：版本号和 tarball 的 sha256 必须成对改，否则下载校验会对不上。
# hash 取自 kernel.org 的 sha256sums，改版本时请一并更新。
KVER_FILE="./target/linux/generic/kernel-6.18"
KVER_TARGET="6.18.66"
KVER_HASH="ec20b4abccab56c0656ae93aa869d650b3436edb6a88cf557b66fb44911811a9"
if [ -f "$KVER_FILE" ]; then
	sed -i '/^LINUX_VERSION-6\.18[[:space:]]*=/d; /^LINUX_KERNEL_HASH-6\.18\./d' "$KVER_FILE"
	printf 'LINUX_VERSION-6.18 = .66\n' >> "$KVER_FILE"
	printf 'LINUX_KERNEL_HASH-6.18.66 = %s\n' "$KVER_HASH" >> "$KVER_FILE"
	if grep -qx "LINUX_VERSION-6.18 = .66" "$KVER_FILE" &&
		grep -q "^LINUX_KERNEL_HASH-${KVER_TARGET} = ${KVER_HASH}" "$KVER_FILE"; then
		echo "kernel: pinned to ${KVER_TARGET}"
	else
		echo "!! kernel: failed to pin ${KVER_TARGET}"
		exit 1
	fi
else
	echo "!! kernel: ${KVER_FILE} missing, cannot pin ${KVER_TARGET}"
	exit 1
fi

# 6.18.60 -> 6.18.66 期间被 stable 收编的 backport 补丁要剔除
# 这些补丁的内容已经进了 stable 源码，再打一次会因为那几行已存在而 hunk FAILED。
# 上游 owrt 分支里带 Cc: stable 的补丁一共三个（437/439/441），只有这两个进了 stable：
#   439: MX25L12805D 的 .size/.no_sfdp_flags 恢复 —— 6.18.66 的 macronix.c 已包含
#   441: qpic-snand 把 ECC context 发布到 snandc->qspi —— 6.18.66 里 init/cleanup 两处都已包含
# 437（FM25G01B/02B 的 dummy cycles）6.18.66 还没收，必须保留。
BACKPORT_DIR="./target/linux/generic/backport-6.18"
if [ -d "$BACKPORT_DIR" ]; then
	for p in \
		439-v7.4-mtd-spi-nor-macronix-Restore-fallback-parameters-for.patch \
		441-v7.4-spi-spi-qpic-snand-publish-the-ECC-context-to-snandc.patch; do
		if [ -f "$BACKPORT_DIR/$p" ]; then
			rm -f "$BACKPORT_DIR/$p"
			echo "kernel: dropped already-upstreamed backport $p"
		fi
	done
fi

# honk-btf 需要 pahole 从内核 DWARF 里抽 BTF。CONFIG_DWARVES 是隐藏符号
# （只有 CONFIG_KERNEL_DEBUG_INFO_BTF 会 select 它），而本设备内核槽位只有 6 MiB，
# 不能为了拿 pahole 就把 BTF 开进内核 Image。所以直接让 tools 阶段无条件编 dwarves
# （1.31，带 PKG_HASH 校验）；没编出来就让这一步尽早失败，别等到两小时后包编译才炸。
if grep -qx 'CONFIG_PACKAGE_honk-btf=y' ./.config; then
	sed -i 's#^\([[:space:]]*\)tools-$(if $(CONFIG_BUILD_ALL_HOST_TOOLS)$(CONFIG_DWARVES),y) += dwarves$#\1tools-y += dwarves#' tools/Makefile
	if grep -q 'tools-y += dwarves' tools/Makefile; then
		echo "dwarves (pahole) forced into host tools"
	else
		echo "!! tools/Makefile no longer matches; cannot force dwarves, honk-btf will fail"
	fi
fi

# vnstat-wifi 覆盖层：带入自定义文件（无线接口自动纳入 vnStat）
cp -a "$GITHUB_WORKSPACE/files/." ./
# 从 Windows 提交时 git 不记录可执行位，这里强制补回，否则 hotplug / uci-defaults / init 不会执行
chmod 755 ./etc/hotplug.d/net/50-vnstat-wifi \
	./etc/uci-defaults/98-vnstat-tune \
	./etc/uci-defaults/96-honk-bpffs \
	./etc/init.d/honk-bpffs \
	./etc/init.d/vnstat-guard 2>/dev/null || true

# vnstat-wifi NSS 统计补丁：加速字节回填到无线 netdev 计数器
NSS_STATS_PATCH="$GITHUB_WORKSPACE/patches/nss-wifi-vap-stats.patch"
if [ -f "$NSS_STATS_PATCH" ] && [ -d ./package/qca-nss/nss-wifi-drv ]; then
	# 上游该文件为 CRLF，先归一化成 LF，避免补丁 hunk 因换行不一致失配
	sed -i 's/\r$//' ./package/qca-nss/nss-wifi-drv/src/nss_flow.c
	if patch -p1 -l --no-backup-if-mismatch -d ./package/qca-nss/nss-wifi-drv \
		-i "$NSS_STATS_PATCH"; then
		echo "nss-wifi stats patch applied!"
	else
		echo "!! nss-wifi stats patch FAILED (upstream changed); vnStat stays slow-path only"
	fi
fi
