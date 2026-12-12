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

# 内核小版本锁定
# 上游 owrt 分支的 target/linux/qualcommax/Makefile 已经是 KERNEL_PATCHVER:=6.18，
# 小版本由 target/linux/generic/kernel-6.18 的 LINUX_VERSION 决定（上游默认 .60）。
# 这里钉到 6.18.58：版本号和 tarball 的 sha256 必须成对改，否则下载校验失败。
# hash 取自 kernel.org 的 sha256sums。
KVER_FILE="./target/linux/generic/kernel-6.18"
KVER_TARGET="6.18.58"
KVER_HASH="069b19f9032c4dac8149ae4b6520c35debca0f42a9f6d52ee55ba6ca9b818013"
if [ -f "$KVER_FILE" ]; then
	sed -i '/^LINUX_VERSION-6\.18[[:space:]]*=/d; /^LINUX_KERNEL_HASH-6\.18\./d' "$KVER_FILE"
	printf 'LINUX_VERSION-6.18 = .58\n' >> "$KVER_FILE"
	printf 'LINUX_KERNEL_HASH-6.18.58 = %s\n' "$KVER_HASH" >> "$KVER_FILE"
	if grep -qx "LINUX_VERSION-6.18 = .58" "$KVER_FILE" &&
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

# 6.18.58 比上游 owrt 的基线（6.18.60）旧两个小版本，两处补丁的上下文行对不上。
# 把全部 728 个内核补丁（backport/pending/hack/platform，按 quilt.mk 的真实顺序：
# backport -> pending -> hack -> platform）对 6.18.58 原始源码回放，只有这两个失败，
# 其余全部干净应用。这是唯一需要的两处适配：
#
#   1) pending-6.18/675-02 netfilter bridge PPPoE/VLAN：
#      .58 里 nf_ct_bridge_pre() 用的是 ntohs(ipv6_hdr(skb)->payload_len)，
#      而补丁写的上下文是 .59 才引入的 skb_ipv6_payload_len()。
#      只改上下文行，补丁新增的代码不依赖该 helper。
#   2) qualcommax/patches-6.18/0305 IPQ5018 pwm groups：
#      .58 的 pwm3_groups 还只有 "gpio45"（gpio13 是 .59 才被上游加进去的），
#      所以上下文和新增行都按 .58 的形态裁掉 gpio13。
# 两条都用 grep 校验，改不动就尽早失败，不要浪费两小时编译。
P675="./target/linux/generic/pending-6.18/675-02-netfilter-bridge-Add-conntrack-double-vlan-and-pppoe.patch"
if [ -f "$P675" ]; then
	sed -i 's|^ \t\tlen = sizeof(struct ipv6hdr) + skb_ipv6_payload_len(skb);| \t\tlen = sizeof(struct ipv6hdr) + ntohs(ipv6_hdr(skb)->payload_len);|' "$P675"
	if grep -q 'skb_ipv6_payload_len' "$P675"; then
		echo "!! kernel: 675-02 context not rebased for 6.18.58"
		exit 1
	fi
	echo "kernel: rebased 675-02 context for 6.18.58"
fi

P0305="./target/linux/qualcommax/patches-6.18/0305-pinctrl-qcom-IPQ5018-update-pwm-groups.patch"
if [ -f "$P0305" ]; then
	sed -i 's|^-\t"gpio45", "gpio13",$|-\t"gpio45",|; s|^+\t"gpio45", "gpio13", "gpio30",$|+\t"gpio45", "gpio30",|' "$P0305"
	if grep -q 'gpio13' "$P0305"; then
		echo "!! kernel: 0305 pwm3 hunk not rebased for 6.18.58"
		exit 1
	fi
	echo "kernel: rebased 0305 pwm3 hunk for 6.18.58"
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
# 只保留 WiFi 采集相关的两个东西：hotplug 脚本 + NSS 字节回填补丁。
# 之前那套 /etc/vnstat 落盘 + vnstatd --sync + MaxBandwidth 的"4G 修补"已全部撤掉，
# vnStat 回到上游默认：DatabaseDir 在 /var（tmpfs），重启清零，不会因为旧基准
# 跨重启存活而把计数器归零误判成 2^32 回绕、凭空补出 4 GiB。
cp -a "$GITHUB_WORKSPACE/files/." ./
# 从 Windows 提交时 git 不记录可执行位，这里强制补回，否则 hotplug / uci-defaults / init 不会执行
chmod 755 ./etc/hotplug.d/net/50-vnstat-wifi \
	./etc/uci-defaults/96-honk-bpffs \
	./etc/init.d/honk-bpffs 2>/dev/null || true

# nft flowtable 走 conntrack 计数（单设备 / 单 IP 速率不再恒为 0）
# ---------------------------------------------------------------------------
# 现象：开了 flow offloading（fw4 的 flow_offloading / flow_offloading_hw，
# 也就是 PPE / NSS 那条快速路径）之后，LuCI 主界面与 nlbwmon 报表里每个 IP
# 的实时速率恒为 0，/proc/net/nf_conntrack 的 bytes= 也不再增长。
#
# 成因在内核里：nf_flow_table_ip.c 和 nf_flow_table_offload.c 只有在
# flow_table->flags 带 NF_FLOWTABLE_COUNTER（= NFT_FLOWTABLE_COUNTER = 0x2）时
# 才把字节数写回 nf_conntrack，而 nftables 用户态从来不设这一位（整个
# nftables 源码里没有 NFT_FLOWTABLE_COUNTER 的引用，只有 act_ct 会设）。
# 于是 flowtable 命中的包一个字节都不进 conntrack，靠 conntrack 采样算速率的
# 上层（nlbwmon / vnstat / LuCI 实时速率）就全是 0。
#
# 补丁在 nft flowtable 创建处补上这一位：软件快路径逐包记、硬件卸载路径
# 由 flow_offload_work_stats() 回填，加速照旧开着，统计能对上。
# 放到 pending-6.18 的最末尾，保证在其它 pending 补丁之后应用。
NF_ACCT_PATCH="$GITHUB_WORKSPACE/patches/nf-flowtable-acct.patch"
NF_ACCT_DIR="./target/linux/generic/pending-6.18"
if [ -f "$NF_ACCT_PATCH" ] && [ -d "$NF_ACCT_DIR" ]; then
	cp -f "$NF_ACCT_PATCH" "$NF_ACCT_DIR/9999-nf-flowtable-counter.patch"
	echo "kernel: queued 9999-nf-flowtable-counter.patch (conntrack counters on the flowtable fast path)"
else
	echo "!! kernel: nf-flowtable-acct patch or pending-6.18 dir missing; per-IP rates may stay 0"
fi

# nlbwmon：只统计 DHCP 静态租约里的终端
# ---------------------------------------------------------------------------
# 现象一：主机表里什么都有——访客随手连上来的设备、休眠后 ARP 过期的终端、
# 路由器自身和上游侧的地址，末尾还有一条归不了类的「其他」。真正要看的其实
# 是自己在「网络 → DHCP/DNS → 静态地址分配」里登记过的那几台。
#
# nlbwmon 本体没有白名单：它的归属键是 MAC，只要 conntrack 里有流量就记账，
# 连 dhcp 配置都不读。能改的只有前端取数这一层——display.js 的 query() 是主机
# 表、协议表、IPv6 表、明细弹窗共用的唯一取数入口，在它循环开头按白名单筛一遍，
# 四处显示和合计就自动是同一个口径。
#
# 白名单取 /etc/config/dhcp 里的 config host：记录的 IP 命中租约的 ip，或者
# MAC 命中租约的 mac 才留下。带上 MAC 是为了让同一台设备走 IPv6 的流量也算在
# 它头上，不至于只绑了 IPv4 地址就把 IPv6 整段丢掉。一条静态租约都没配时不过滤
# （照旧列出全部终端），并在页面上提示一次，免得以为统计坏了。
#
# MAC 这一侧有个坑：一个 host 可以绑多块网卡（option mac 'aa:..' 'bb:..'），
# uci RPC 这时返回的是数组。直接 String() 会被逗号拼成 "aa:..,bb:.." 这么一条
# 假 MAC，白名单里永远匹配不上，于是绑了两块网卡的机器只剩 IPv4 的 IP 命中，
# IPv6 那条全被滤掉（表现为「这台机器没有 IPv6 流量」）。必须 [].concat 摊平。
#
# 现象二：主机表里点任意一行的 MAC，弹窗里是「无数据」，可该行自己明明有连接
# 数和流量。明细表的取数逻辑是拿锚点回查原始记录：
#
#     const key = node.getAttribute('href').substr(1);
#     ... (r[c.mac] === key || r[c.ip] === key) ...
#
# 主机表渲染的是大写 MAC（rec.mac.toUpperCase()），而锚点必须用数据库里的原值
# （nlbwmon 存小写）。拿大写当锚点，r[c.mac] === key 永远不成立，明细自然是空的。
# 所以锚点单独取 ref：有 MAC 用 rec.mac 原值，没有就用 rec.ip。
#
# 现象三：主机表的"IP"列时不时显示成「其他」，点开也只有一堆混在一起的流量。
# nlbwmon 按 MAC 归属终端，ARP / 邻居表查不到就写 00:00:00:00:00:00——设备休眠、
# ARP 过期、NUD 掉到 STALE、路由器自身或上游侧地址都会命中。这类行没有归属，
# 直接整行不显示（表格、两张饼图和合计都吃同一份 hostData，一次全都去掉）。
#
# 主机名再补一层 rDNS 反查（hostNames 以 IP 为键），无 MAC 时也能显示名字。
NLBW_JS=$(find ./feeds/luci -path '*luci-app-nlbwmon/htdocs/luci-static/resources/view/nlbw/display.js' 2>/dev/null | head -n 1)
if [ -n "$NLBW_JS" ]; then
	python3 - "$NLBW_JS" <<'PYEOF'
import sys

p = sys.argv[1]
src = open(p, encoding='utf-8').read()

pairs = [
# 0) 读静态租约需要 uci 模块
("""'require dom';
""",
 """'require dom';
'require uci';
"""),
# 1) 模块级状态 + 白名单判定
("""let hostNames = {};
const hostInfo = {};
""",
 """let hostNames = {};
/* DHCP 静态租约白名单：{ ip: {...}, mac: {...}, count: n }。
 * null 表示一条都没配（或 uci 读不出来），这时不过滤，保持原样列出全部终端。 */
let staticLeases = null;
let leaseHintShown = false;

function isStaticLeaseRecord(columns, record) {
\tif (!staticLeases)
\t\treturn true;

\tconst ip = record[columns.ip] ? String(record[columns.ip]).toLowerCase() : '';
\tconst mac = record[columns.mac] ? String(record[columns.mac]).toLowerCase() : '';

\treturn !!(staticLeases.ip[ip] || staticLeases.mac[mac]);
}

const hostInfo = {};
"""),
# 2) load()：先把租约读进来，再取统计数据
("""\tload() {
\t\treturn Promise.all([
\t\t\tthis.loadHosts(),
\t\t\tthis.loadPeriods(),
\t\t\tthis.loadData(),
\t\t\tthis.loadOUI()
\t\t]);
\t},
""",
 """\tload() {
\t\t/* 先把静态租约读进来，后面所有统计口径都以它为准 */
\t\treturn this.loadStaticLeases().then(L.bind(function() {
\t\t\treturn Promise.all([
\t\t\t\tthis.loadHosts(),
\t\t\t\tthis.loadPeriods(),
\t\t\t\tthis.loadData(),
\t\t\t\tthis.loadOUI()
\t\t\t]);
\t\t}, this));
\t},

\t/* /etc/config/dhcp 里的 config host（网络 → DHCP/DNS → 静态地址分配），
\t * 取 ip 与 mac。一条都没有时置 null，调用方据此不过滤。
\t *
\t * 注意：一个 host 可以绑多个 MAC（option mac 'aa:..' 'bb:..'），uci RPC
\t * 这时返回的是数组，直接 String() 会被逗号拼成一个 "aa:..,bb:.." 的假
\t * MAC，白名单里就永远匹配不上——绑了两块网卡的机器会被当成没有 MAC，
\t * 只剩 IPv4 那条 IP 命中，IPv6 全被滤掉。所以统一用 [].concat 摊平再切。 */
\tloadStaticLeases() {
\t\tconst leases = { ip: {}, mac: {}, count: 0 };

\t\treturn L.resolveDefault(uci.load('dhcp'), null).then(function() {
\t\t\ttry {
\t\t\t\tfor (let s of uci.sections('dhcp', 'host')) {
\t\t\t\t\tfor (let ip of [].concat(s.ip || []).join(' ').toLowerCase().split(/\\s+/))
\t\t\t\t\t\tif (ip) {
\t\t\t\t\t\t\tleases.ip[ip] = true;
\t\t\t\t\t\t\tleases.count++;
\t\t\t\t\t\t}

\t\t\t\t\tfor (let mac of [].concat(s.mac || []).join(' ').toLowerCase().split(/\\s+/))
\t\t\t\t\t\tif (mac) {
\t\t\t\t\t\t\tleases.mac[mac] = true;
\t\t\t\t\t\t\tleases.count++;
\t\t\t\t\t\t}
\t\t\t\t}
\t\t\t}
\t\t\tcatch (e) {
\t\t\t\tleases.count = 0;
\t\t\t}

\t\t\tstaticLeases = leases.count ? leases : null;

\t\t\treturn staticLeases;
\t\t}).catch(function() {
\t\t\tstaticLeases = null;
\t\t\treturn null;
\t\t});
\t},
"""),
# 3) query()：白名单过滤，主机表 / 协议表 / IPv6 表 / 明细弹窗共用
("""\t\tfor (let record of trafficData.data) {

\t\t\tif (typeof(filter) === 'function' && filter(columns, record) !== true)
\t\t\t\tcontinue;
""",
 """\t\tfor (let record of trafficData.data) {

\t\t\t/* 只留 DHCP 静态租约里的终端：IP 命中租约地址，或 MAC 命中租约网卡
\t\t\t * （后者把同一台设备的 IPv6 流量也带上）。放在这里过滤，主机表、
\t\t\t * 协议表、IPv6 表和明细弹窗才是同一个口径。 */
\t\t\tif (!isStaticLeaseRecord(columns, record))
\t\t\t\tcontinue;

\t\t\tif (typeof(filter) === 'function' && filter(columns, record) !== true)
\t\t\t\tcontinue;
"""),
# 4) 没有静态租约时提示一次；顺带屏蔽没有 MAC 的记录（旧版的「其他」）
("""\t\tconst hostData = this.query(
\t\t\tfunction(c, r) {
\t\t\t\treturn (r[c.rx_bytes] > 0 || r[c.tx_bytes] > 0);
\t\t\t},
\t\t\t['mac'],
""",
 """\t\tif (!staticLeases && !leaseHintShown && trafficData.data.length) {
\t\t\tleaseHintShown = true;
\t\t\tui.addNotification(null, E('p', _('No DHCP static lease configured, listing every host.')));
\t\t}

\t\tconst hostData = this.query(
\t\t\tfunction(c, r) {
\t\t\t\t// 屏蔽没有归属到终端的记录（nlbwmon 的 MAC 全零）：这类行就是
\t\t\t\t// 旧版前端里的「其他」，会把休眠设备、路由器自身和上游侧流量
\t\t\t\t// 混成一条，点开也只有一坨分不清的数。
\t\t\t\treturn ((r[c.rx_bytes] > 0 || r[c.tx_bytes] > 0) &&
\t\t\t\t        String(r[c.mac]).toUpperCase() !== '00:00:00:00:00:00');
\t\t\t},
\t\t\t['mac'],
"""),
# 5) key 只留给饼图标签（大写好看），锚点另取 ref 保留数据库原值
("""\t\t\tconst mac = rec.mac.toUpperCase();
\t\t\tconst key = (mac !== '00:00:00:00:00:00') ? mac : rec.ip;
\t\t\tconst dns = hostInfo[mac] ? hostInfo[mac].name : null;
""",
 """\t\t\tconst mac = rec.mac.toUpperCase();
\t\t\tconst hasMac = (mac !== '00:00:00:00:00:00');
\t\t\tconst key = hasMac ? mac : rec.ip;
\t\t\t// 明细表拿 href 里的值去比对原始记录（r[c.mac] === key || r[c.ip] === key），
\t\t\t// 而 nlbwmon 的 MAC 是小写、key 是大写，直接比会全部落空，弹窗就剩「无数据」。
\t\t\t// 锚点单独取 ref，保留数据库原值。
\t\t\tconst ref = hasMac ? rec.mac : rec.ip;
\t\t\tconst dns = (hostInfo[mac] ? hostInfo[mac].name : null) || hostNames[rec.ip] || null;
"""),
# 6) IP 列：锚点用 ref，文案仍用大写 MAC / IP
("""\t\t\t\t\t'href':         '#' + rec.mac,
\t\t\t\t\t'data-col':     'ip',
\t\t\t\t\t'data-tooltip': _('Source IP')
\t\t\t\t}, (mac !== '00:00:00:00:00:00') ? mac : _('other')),
""",
 """\t\t\t\t\t'href':         '#' + ref,
\t\t\t\t\t'data-col':     'ip',
\t\t\t\t\t'data-tooltip': _('Source IP')
\t\t\t\t}, hasMac ? mac : (rec.ip || _('other'))),
"""),
# 7) 协议列：同一个锚点，否则两列点开的明细不一样
("""\t\t\t\t\t'href':         '#' + rec.mac,
\t\t\t\t\t'data-col':     'layer7',
""",
 """\t\t\t\t\t'href':         '#' + ref,
\t\t\t\t\t'data-col':     'layer7',
"""),
]

for old, new in pairs:
	n = src.count(old)
	if n != 1:
		raise SystemExit("ERROR: nlbwmon display.js anchor found %d times, expected 1:\n%s" % (n, old))

for old, new in pairs:
	src = src.replace(old, new)

open(p, 'w', encoding='utf-8', newline='').write(src)

print("nlbwmon: static-lease-only accounting, unknown-MAC rows hidden, detail joins on raw MAC/IP (%s)" % p)
PYEOF
else
	echo "!! nlbwmon: display.js not found under feeds/luci; static-lease filter not applied"
fi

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
