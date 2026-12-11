#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#移除luci-app-attendedsysupgrade
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "/attendedsysupgrade/d" {} +
#修改默认主题
find ./feeds/luci/collections/ -type f -name "Makefile" -exec sed -i "s/luci-theme-bootstrap/luci-theme-$WRT_THEME/g" {} +
#修改immortalwrt.lan关联IP
find ./feeds/luci/modules/luci-mod-system/ -type f -name "flash.js" -exec sed -i "s/192\.168\.[0-9]*\.[0-9]*/$WRT_IP/g" {} +
#状态页固件版本只保留上游两段，不再拼接 "仓库名-编译日期"
#上游 10_system.js 原行：
#  ... + (luciversion || ''),
#原来这里会 sed 成 (luciversion || '') + (' / $WRT_MARK-$WRT_DATE')，
#于是版本显示成 "ImmortalWRT SNAPSHOT r0-xxxxxx / LuCI Master xxxx / amyhealy-26.12.10-18.53.45"。
#现在不改这一行，版本就是 "ImmortalWRT SNAPSHOT r0-xxxxxx / LuCI Master xxxx"。
#如需恢复日期标识，把下面这一行的 # 去掉即可。
#find ./feeds/luci/modules/luci-mod-status/ -type f -name "10_system.js" -exec sed -i "s/(\(luciversion || ''\))/(\1) + (' \/ $WRT_MARK-$WRT_DATE')/g" {} +

#汉化「自动生成的 IPv6 地址」区块：中文包还没跟上的三条 msgid
#状态页概览（luci-mod-status/40_dhcp.js）：
#  Self-generated IPv6 Addresses / No self-generated addresses found
#网络 → DHCP/DNS（luci-mod-network/dhcp.js）：
#  Self-generated IPv6 Addresses / There are no self-generated addresses
#表头 Interface / Hostname / IPv6 addresses / DUID / Remaining time 在 zh_Hans 里已有译文，
#这里只补这三条。做法是直接替换 js 里的 msgid：_() 查不到译文时原样返回，于是显示中文。
#上游若改名，下面每处都带存在性判断，不会让构建失败。
for SG_JS in \
	"./feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/include/40_dhcp.js" \
	"./feeds/luci/modules/luci-mod-network/htdocs/luci-static/resources/view/network/dhcp.js"; do
	[ -f "$SG_JS" ] || continue
	sed -i \
		-e "s/_('Self-generated IPv6 Addresses')/_('自动生成的 IPv6 地址')/g" \
		-e "s/_('No self-generated addresses found')/_('未找到自动生成的地址')/g" \
		-e "s/_('There are no self-generated addresses')/_('暂无自动生成的地址')/g" \
		"$SG_JS"
	SG_LEFT=$(grep -c "_('Self-generated IPv6 Addresses'\|_('No self-generated addresses found'\|_('There are no self-generated addresses'" "$SG_JS" || true)
	echo "luci: self-generated IPv6 strings localized in $SG_JS (remaining English: ${SG_LEFT:-0})"
done

#去掉概览页每个区块标题右边的「隐藏/显示」标签按钮
#上游 status/index.js 在 cbi-title 里渲染 span[data-indicator=poll-status]，点一下折叠该区块，
#并把状态写进浏览器 localStorage。这里删掉这个 span、h3 还原成普通块级，
#同时强制 hide=false —— 否则以前点过「隐藏」的区块因为没有按钮可点，会永久显示不出来。
OV_JS="./feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/index.js"
if [ -f "$OV_JS" ]; then
	sed -i \
		-e "s/includes\[i\]\.hide = localStorage\.getItem(includes\[i\]\.id) == 'hide';/includes[i].hide = false;/" \
		-e "/E('span', {/,/Show' : 'Hide') \])/d" \
		-e "s/E('h3', { 'style': 'display: flex; justify-content: space-between' }, \[/E('h3', {}, [/" \
		"$OV_JS"
	if grep -q "data-indicator': 'poll-status'" "$OV_JS"; then
		echo "luci: WARN overview hide button still present, upstream index.js changed"
	else
		echo "luci: overview section hide buttons removed"
	fi
fi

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

# 内核版本跟随上游，不再锁定小版本
# target/linux/qualcommax/Makefile 的 KERNEL_PATCHVER 是 6.18，小版本由
# target/linux/generic/kernel-6.18 里的 LINUX_VERSION-6.18 / LINUX_KERNEL_HASH-6.18.x
# 决定。以前这里把两者成对改成 .58，连带要手工 rebase 675-02 / 0305 两个补丁的上下文。
# 现在整段去掉：直接吃 owrt 分支当前的小版本与配套 hash，补丁按上游原样打，
# 上游升到哪个 .x 就是哪个 .x（写这段时是 6.18.60），也由上游负责把已被
# stable 收编的 backport 一起退役，不会再出现"本地补丁与 stable 内容重复导致
# hunk 失败"。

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
# 只保留 WiFi 采集相关的两个东西：hotplug 脚本 + NSS 字节回填补丁。
# 之前那套 /etc/vnstat 落盘 + vnstatd --sync + MaxBandwidth 的"4G 修补"已全部撤掉，
# vnStat 回到上游默认：DatabaseDir 在 /var（tmpfs），重启清零，不会因为旧基准
# 跨重启存活而把计数器归零误判成 2^32 回绕、凭空补出 4 GiB。
cp -a "$GITHUB_WORKSPACE/files/." ./
# 从 Windows 提交时 git 不记录可执行位，这里强制补回，否则 hotplug / uci-defaults / init 不会执行
chmod 755 ./etc/hotplug.d/net/50-vnstat-wifi \
	./etc/uci-defaults/96-honk-bpffs \
	./etc/init.d/honk-bpffs 2>/dev/null || true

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
