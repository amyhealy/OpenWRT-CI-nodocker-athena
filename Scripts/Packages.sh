#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

#安装和更新软件包
UPDATE_PACKAGE() {
	local PKG_NAME=$1
	local PKG_REPO=$2
	local PKG_BRANCH=$3
	local PKG_SPECIAL=$4
	local PKG_LIST=("$PKG_NAME" $5)  # 第5个参数为自定义名称列表
	local REPO_NAME=${PKG_REPO#*/}

	echo " "

	# 删除本地可能存在的不同名称的软件包
	for NAME in "${PKG_LIST[@]}"; do
		# 查找匹配的目录
		echo "Search directory: $NAME"
		local FOUND_DIRS=$(find ../feeds/luci/ ../feeds/packages/ -maxdepth 3 -type d -iname "*$NAME*" 2>/dev/null)

		# 删除找到的目录
		if [ -n "$FOUND_DIRS" ]; then
			while read -r DIR; do
				rm -rf "$DIR"
				echo "Delete directory: $DIR"
			done <<< "$FOUND_DIRS"
		else
			echo "Not fonud directory: $NAME"
		fi
	done

	# 克隆 GitHub 仓库
	git clone --depth=1 --single-branch --branch $PKG_BRANCH "https://github.com/$PKG_REPO.git"

	# 处理克隆的仓库
    if [[ "$PKG_SPECIAL" == "pkg" ]]; then
        local PACKAGE_DIRS
        PACKAGE_DIRS=$(find "./$REPO_NAME" -type d -name "$PKG_NAME" -prune -print)

    if [ -z "$PACKAGE_DIRS" ]; then
        echo "ERROR: package directory '$PKG_NAME' not found in $PKG_REPO"
        return 1
    fi

    mkdir -p ./package
    while IFS= read -r DIR; do
        cp -a "$DIR" ./package/
    done <<< "$PACKAGE_DIRS"

    rm -rf "./$REPO_NAME"


	elif [[ "$PKG_SPECIAL" == "name" ]]; then
		mv -f $REPO_NAME $PKG_NAME
	fi
}

# 调用示例



# UPDATE_PACKAGE "包名" "项目地址" "项目分支" "pkg/name，可选，pkg为从大杂烩中单独提取包名插件；name为重命名为包名"

# UPDATE_PACKAGE "honk" "szwjp/luci-app-honk" "main"   # 见文件末尾的整仓克隆逻辑
# UPDATE_PACKAGE "ddnsto" "linkease/ddnsto-openwrt-package" "main"
# 主题 argon：锁定官方 tag v2.4.8（annotated tag → 提交 9f5d1e7，
# PKG_VERSION 2.4.8 / PKG_RELEASE 20261008）。用 tag 而非分支，上游分支再动也不会漂移。
UPDATE_PACKAGE "argon" "jerrykuku/luci-theme-argon" "v2.4.8"
UPDATE_PACKAGE "argon-config" "jerrykuku/luci-app-argon-config" "v2.5.0-beta.1"
# 让 argon 主题真正替换 feeds 里的版本
# ---------------------------------------------------------------------------
# UPDATE_PACKAGE 只是把仓库 clone 到构建根目录（./luci-theme-argon），而 OpenWrt
# 只扫描 ./package 与 ./package/feeds，所以这些克隆从来没被编译过——固件里的
# luci-theme-argon 一直是 feeds/luci/themes/luci-theme-argon（当前 3.1.4），
# 也就是说上面的 tag 锁定此前只改了克隆、没改固件。
# 这里先删掉 feeds 的同名包（连同 package/feeds 下的符号链接，避免同名冲突），
# 再把克隆移进 ./package，锁定版本才真正生效。
for ARGON_PKG in luci-theme-argon luci-app-argon-config; do
	[ -d "./$ARGON_PKG" ] || continue
	rm -rf "./feeds/luci/themes/$ARGON_PKG" \
		"./feeds/luci/applications/$ARGON_PKG" \
		"./package/feeds/luci/$ARGON_PKG" \
		"./package/$ARGON_PKG"
	mkdir -p ./package
	mv -f "./$ARGON_PKG" "./package/$ARGON_PKG"
	echo "argon: $ARGON_PKG taken from clone -> package/$ARGON_PKG"
done

# UPDATE_PACKAGE "aurora" "eamonxg/luci-theme-aurora" "master"
# UPDATE_PACKAGE "aurora-config" "eamonxg/luci-app-aurora-config" "master"
# UPDATE_PACKAGE "kucat" "sirpdboy/luci-theme-kucat" "master"
# UPDATE_PACKAGE "kucat-config" "sirpdboy/luci-app-kucat-config" "master"
# UPDATE_PACKAGE "noobwrt" "nooblk-98/luci-theme-noobwrt" "master"
# UPDATE_PACKAGE "shadcn" "eamonxg/luci-theme-shadcn" "main"
# UPDATE_PACKAGE "theme-fluent" "LazuliKao/luci-theme-fluent" "main"

UPDATE_PACKAGE "momo" "nikkinikki-org/OpenWrt-momo" "main"
UPDATE_PACKAGE "nikki" "nikkinikki-org/OpenWrt-nikki" "main"
UPDATE_PACKAGE "openclash" "vernesong/OpenClash" "dev" "pkg"
UPDATE_PACKAGE "passwall" "Openwrt-Passwall/openwrt-passwall" "main" "pkg"
UPDATE_PACKAGE "passwall2" "Openwrt-Passwall/openwrt-passwall2" "main" "pkg"

UPDATE_PACKAGE "luci-app-tailscale" "asvow/luci-app-tailscale" "main"

# UPDATE_PACKAGE "athena-led" "unraveloop/JDC-AX6600-Athena-LED-Controller" "main"
UPDATE_PACKAGE "ddns-go" "sirpdboy/luci-app-ddns-go" "main"
UPDATE_PACKAGE "diskman" "sbwml/luci-app-diskman" "main"
UPDATE_PACKAGE "diskmanager" "4IceG/luci-app-mini-diskmanager" "main"
UPDATE_PACKAGE "easytier" "EasyTier/luci-app-easytier" "main"
UPDATE_PACKAGE "mosdns" "sbwml/luci-app-mosdns" "v5" "" "v2dat"
UPDATE_PACKAGE "netspeedtest" "sirpdboy/netspeedtest" "main" "" "homebox ookla-speedtest"
UPDATE_PACKAGE "netwizard" "sirpdboy/luci-app-netwizard" "main"
UPDATE_PACKAGE "openlist2" "sbwml/luci-app-openlist2" "main"
UPDATE_PACKAGE "partexp" "sirpdboy/luci-app-partexp" "main"
UPDATE_PACKAGE "qbittorrent" "sbwml/luci-app-qbittorrent" "master" "" "qt6base qt6tools rblibtorrent"
UPDATE_PACKAGE "qmodem" "FUjr/QModem" "main"
UPDATE_PACKAGE "quickfile" "sbwml/luci-app-quickfile" "main"
UPDATE_PACKAGE "timecontrol" "sirpdboy/luci-app-timecontrol" "main"
UPDATE_PACKAGE "viking" "VIKINGYFY/packages" "main" "" "axonhub gecoosac sing-box luci-app-homeproxy luci-app-timewol luci-app-wolplus luci-app-wolultra"
UPDATE_PACKAGE "vnt" "lmq8267/luci-app-vnt" "main"

# OpenAppFilter（应用过滤）已移除：luci-app-oaf / kmod-oaf / appfilter 三个包不再克隆与编译

#更新软件包版本
UPDATE_VERSION() {
	local PKG_NAME=$1
	local PKG_MARK=${2:-false}
	local PKG_FILES=$(find ./ ../feeds/packages/ -maxdepth 3 -type f -wholename "*/$PKG_NAME/Makefile")

	if [ -z "$PKG_FILES" ]; then
		echo "$PKG_NAME not found!"
		return
	fi

	echo -e "\n$PKG_NAME version update has started!"

	for PKG_FILE in $PKG_FILES; do
		local PKG_REPO=$(grep -Po "PKG_SOURCE_URL:=https://.*github.com/\K[^/]+/[^/]+(?=.*)" $PKG_FILE)
		local PKG_TAG=$(curl -sL "https://api.github.com/repos/$PKG_REPO/releases" | jq -r "map(select(.prerelease == $PKG_MARK)) | first | .tag_name")

		local OLD_VER=$(grep -Po "PKG_VERSION:=\K.*" "$PKG_FILE")
		local OLD_URL=$(grep -Po "PKG_SOURCE_URL:=\K.*" "$PKG_FILE")
		local OLD_FILE=$(grep -Po "PKG_SOURCE:=\K.*" "$PKG_FILE")
		local OLD_HASH=$(grep -Po "PKG_HASH:=\K.*" "$PKG_FILE")

		local PKG_URL=$([[ "$OLD_URL" == *"releases"* ]] && echo "${OLD_URL%/}/$OLD_FILE" || echo "${OLD_URL%/}")

		local NEW_VER=$(echo $PKG_TAG | sed -E 's/[^0-9]+/\./g; s/^\.|\.$//g')
		local NEW_URL=$(echo $PKG_URL | sed "s/\$(PKG_VERSION)/$NEW_VER/g; s/\$(PKG_NAME)/$PKG_NAME/g")
		local NEW_HASH=$(curl -sL "$NEW_URL" | sha256sum | cut -d ' ' -f 1)

		echo "old version: $OLD_VER $OLD_HASH"
		echo "new version: $NEW_VER $NEW_HASH"

		if [[ "$NEW_VER" =~ ^[0-9].* ]] && dpkg --compare-versions "$OLD_VER" lt "$NEW_VER"; then
			sed -i "s/PKG_VERSION:=.*/PKG_VERSION:=$NEW_VER/g" "$PKG_FILE"
			sed -i "s/PKG_HASH:=.*/PKG_HASH:=$NEW_HASH/g" "$PKG_FILE"
			echo "$PKG_FILE version has been updated!"
		else
			echo "$PKG_FILE version is already the latest!"
		fi
	done
}

#UPDATE_VERSION "软件包名" "测试版，true，可选，默认为否"
#UPDATE_VERSION "sing-box"

#引入私有扩展脚本
if [ -f "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh" ]; then
	source "$GITHUB_WORKSPACE/Scripts/PRIVATE.sh"
fi

# Honk（szwjp/luci-app-honk）：仓库内含 honk 核心包与 luci-app-honk 两个包。
# 核心不在这里编译——honk/Makefile 的 Build/Compile 是空的，PKG_SOURCE 直接取发布页
# 上的预编译 honk-core 归档（aarch64 / armv7 / x86_64）。但它默认的 PKG_SOURCE_URL
# 指向 releases/download/staging/，仓库里并没有名为 staging 的 release（实测 404），
# 真正的资产挂在滚动更新的 source-<id> 预发布下面。所以克隆后把该预发布里的
# generated-stage.mk / generated-doona-stage.mk 落到包目录：Makefile 用 -include
# 读取它们，从而拿到真实的下载地址、资产名和 sha256。
HONK_DIR="./package/honk"
HONK_PKG="$HONK_DIR/honk"
if [ ! -d "$HONK_DIR/luci-app-honk" ]; then
	rm -rf "$HONK_DIR"
	git clone --depth=1 --single-branch --branch main \
		https://github.com/szwjp/luci-app-honk.git "$HONK_DIR"

	# 未认证的 GitHub API 每小时只有 60 次，工作流里带了 GITHUB_TOKEN 就用它
	HONK_CURL=()
	if [ -n "${GITHUB_TOKEN:-}" ]; then
		HONK_CURL=(-H "Authorization: Bearer $GITHUB_TOKEN")
	fi
	HONK_TAG="$(curl -fsSL "${HONK_CURL[@]}" \
		"https://api.github.com/repos/szwjp/luci-app-honk/releases?per_page=30" 2>/dev/null \
		| jq -r '[.[] | select(.tag_name | startswith("source-"))][0].tag_name // empty' 2>/dev/null \
		|| true)"

	if [ -n "$HONK_TAG" ] && [ "$HONK_TAG" != "null" ]; then
		for STAGE_FILE in generated-stage.mk generated-doona-stage.mk; do
			if curl -fsSL --retry 3 \
				"https://github.com/szwjp/luci-app-honk/releases/download/$HONK_TAG/$STAGE_FILE" \
				-o "$HONK_PKG/$STAGE_FILE" && [ -s "$HONK_PKG/$STAGE_FILE" ]; then
				echo "honk: $STAGE_FILE pinned from $HONK_TAG"
			else
				rm -f "$HONK_PKG/$STAGE_FILE"
				echo "!! honk: $STAGE_FILE unavailable; core download stays on the broken staging URL"
			fi
		done
	else
		echo "!! honk: no source-* release found; core download will fail"
	fi
else
	echo "$HONK_DIR already exists; skip cloning Honk"
fi

# DDNSTO 仓库包含 ddnsto 后端和 luci-app-ddnsto
DDNSTO_DIR="./package/ddnsto"
if [ ! -d "$DDNSTO_DIR" ]; then
	git clone --depth=1 --single-branch --branch main \
		https://github.com/linkease/ddnsto-openwrt-package.git "$DDNSTO_DIR"
else
	echo "$DDNSTO_DIR already exists; skip cloning DDNSTO"
fi

# vmlinux-btf（QiuSimons）：为没有内核 BTF 的固件现场生成一份 BTF。
# 本仓库已打开 CONFIG_KERNEL_DEBUG_INFO_BTF，内核自己就产出 /sys/kernel/btf/vmlinux，
# 这个包只剩"再编一遍内核头文件"的开销，故停用。要恢复就去掉下面的注释与 GENERAL.txt 里的注释。
#VMLINUX_BTF_DIR="./package/vmlinux-btf"
#
#if [ ! -d "$VMLINUX_BTF_DIR" ]; then
#	git clone --depth=1 --single-branch --branch master \
#		https://github.com/QiuSimons/vmlinux-btf.git "$VMLINUX_BTF_DIR"
#else
#	echo "$VMLINUX_BTF_DIR already exists; skip cloning vmlinux-btf"
#fi

