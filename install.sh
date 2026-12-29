#!/bin/sh
# proxy-install installer - OpenWrt 24.10 / 25.x / x86_64 and aarch64 / sing-box reF1nd
# BusyBox ash compatible.
set -eu

VERSION_DEFAULT="1.14.6-reF1nd"
REPO_SLUG="${PROXY_INSTALL_REPO:-${SINGBOX_INSTALL_REPO:-${OP_SINGBOX_REPO:-bydeng/proxy-install}}}"
REPO_BRANCH="${PROXY_INSTALL_BRANCH:-${SINGBOX_INSTALL_BRANCH:-${OP_SINGBOX_BRANCH:-main}}}"
REPO_URL_ARCHIVE="https://codeload.github.com/${REPO_SLUG}/tar.gz/refs/heads/${REPO_BRANCH}"
REPO_URL_INSTALL="https://raw.githubusercontent.com/${REPO_SLUG}/${REPO_BRANCH}/install.sh"
RELEASE_REPO="reF1nd/sing-box-releases"
YACD_REPO="${OP_YACD_REPO:-MetaCubeX/Yacd}"
YACD_REF="${OP_YACD_REF:-gh-pages}"
YACD_URL_ARCHIVE="https://codeload.github.com/${YACD_REPO}/tar.gz/refs/heads/${YACD_REF}"
PLATFORM=""
DISTRO_NAME=""

SINGBOX_DIR="/etc/singbox"
SB_BIN="/usr/local/bin/sing-box"
SB_INIT="/etc/init.d/sing-box"
LUCI_BASE="/www/luci-static/resources/view/singbox"
LUCI_CTL="/usr/libexec/singbox-ctl"
RULES_UPDATER="/usr/libexec/proxy-install-update-rules"
MIHOMO_RULES_UPDATER="/usr/libexec/proxy-install-mihomo-update-rules"
# `pi` shortcut installed by full/honk: opens this installer's interactive menu.
PI_BIN="/usr/local/bin/pi"
PI_LAUNCHER_DIR="/usr/libexec/proxy-install"
PI_LAUNCHER_SCRIPT="$PI_LAUNCHER_DIR/install.sh"
# honk (eBPF transparent proxy engine). Kept separate from sing-box: only one
# engine may be enabled/running at a time.
HONK_DIR="/etc/honk"
HONK_CONFIG="$HONK_DIR/config.dae"
HONK_CORE="/usr/bin/honk-core"
HONK_INIT="/etc/init.d/honk"
HONK_API_PORT="9527"
HONK_OPENWRT_FEED="https://openwrt.daeuniverse.org"
HONK_APT_SOURCES_URL="https://daeuniverse.pages.dev/daeuniverse.sources"
HONK_APT_KEY_URL="https://daeuniverse.pages.dev/daeuniverse-archive-goose.gpg"
HONK_APT_SOURCES_FILE="/etc/apt/sources.list.d/daeuniverse.sources"
HONK_APT_KEY_FILE="/usr/share/keyrings/daeuniverse-archive-goose.gpg"
# mihomo (Clash.Meta transparent proxy engine). Only one of sing-box / honk /
# mihomo may be enabled/running at a time. Its API/dashboard port 9096 avoids
# sing-box (9090/9095) and honk (9527).
MIHOMO_DIR="/etc/mihomo"
MIHOMO_CONFIG="$MIHOMO_DIR/config.yaml"
MIHOMO_BIN="/usr/local/bin/mihomo"
MIHOMO_INIT="/etc/init.d/mihomo"
MIHOMO_LUCI_BASE="/www/luci-static/resources/view/mihomo"
MIHOMO_LUCI_CTL="/usr/libexec/mihomo-ctl"
MIHOMO_LUCI_MENU="/usr/share/luci/menu.d/luci-app-mihomo.json"
MIHOMO_LUCI_ACL="/usr/share/rpcd/acl.d/luci-app-mihomo.json"
MIHOMO_SYSTEMD="/etc/systemd/system/mihomo.service"
MIHOMO_WAIT_WAN="/usr/local/libexec/mihomo-wait-wan"
MIHOMO_API_PORT="9096"
MIHOMO_RELEASE_REPO="MetaCubeX/mihomo"
MIHOMO_VERSION_DEFAULT="1.19.36"
MIHOMO_VERSION="${MIHOMO_VERSION:-$MIHOMO_VERSION_DEFAULT}"
MIHOMO_VERSION="${MIHOMO_VERSION#v}"
MIHOMO_UI_DEFAULT="metacubexd"
MIHOMO_UI=""
LUCI_MENU="/usr/share/luci/menu.d/luci-app-singbox.json"
LUCI_ACL="/usr/share/rpcd/acl.d/luci-app-singbox.json"
BACKUP_ROOT="/root/proxy-install-backups"
# Compatibility paths from the earlier repository names (singbox-install and
# op-singbox). They are only read for migration/cleanup and are never used for
# new installs.
LEGACY_RULES_UPDATERS="/usr/libexec/singbox-install-update-rules /usr/libexec/op-singbox-update-rules"
PROXY_STATE_DIR="/etc/proxy-install"
LEGACY_PROXY_STATE_DIR="/etc/singbox-install"
PROXY_SELECTED_FILE="$PROXY_STATE_DIR/github-proxy"
PROXY_CUSTOM_FILE="$PROXY_STATE_DIR/github-proxies.list"
LEGACY_PROXY_SELECTED_FILE="$LEGACY_PROXY_STATE_DIR/github-proxy"
LEGACY_PROXY_CUSTOM_FILE="$LEGACY_PROXY_STATE_DIR/github-proxies.list"
PROXY_DEFAULT_1="https://github.ddyb.cc/"
PROXY_DEFAULT_2="https://ghp.ddyb.cc/"
PROXY_PREFIX=""
if [ "${PROXY_INSTALL_GITHUB_PROXY+x}" = x ]; then
	PROXY_PREFIX="$PROXY_INSTALL_GITHUB_PROXY"
elif [ "${SINGBOX_INSTALL_GITHUB_PROXY+x}" = x ]; then
	PROXY_PREFIX="$SINGBOX_INSTALL_GITHUB_PROXY"
elif [ -r "$PROXY_SELECTED_FILE" ]; then
	IFS= read -r PROXY_PREFIX < "$PROXY_SELECTED_FILE" || true
elif [ -r "$LEGACY_PROXY_SELECTED_FILE" ]; then
	IFS= read -r PROXY_PREFIX < "$LEGACY_PROXY_SELECTED_FILE" || true
fi
if [ -n "$PROXY_PREFIX" ]; then
	case "$PROXY_PREFIX" in
		http://*|https://*)
			case "$PROXY_PREFIX" in
				*/) ;;
				*) PROXY_PREFIX="${PROXY_PREFIX}/" ;;
			esac
			;;
		*) PROXY_PREFIX="" ;;
	esac
fi

MODE="${PROXY_INSTALL_MODE:-${SINGBOX_INSTALL_MODE:-${OP_SINGBOX_MODE:-}}}"
SINGBOX_VERSION="${SINGBOX_VERSION:-$VERSION_DEFAULT}"
CONFIG_PACKAGE="${PROXY_INSTALL_CONFIG:-${SINGBOX_INSTALL_CONFIG:-${OP_SINGBOX_CONFIG:-}}}"
CONFIG_DEPLOYED=0
WAIT_FOR_SUBSCRIPTION=0
API_SECRET=""
WORK_DIR=""
BACKUP_DIR=""
YACD_STAGE=""
ROLLBACK_ARMED=0
WAS_RUNNING=0
WAS_ENABLED=0
HONK_WAS_RUNNING=0
HONK_WAS_ENABLED=0
MIHOMO_WAS_RUNNING=0
MIHOMO_WAS_ENABLED=0
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ASSET_DIR="$SCRIPT_DIR/assets"

say()  { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[proxy-install] WARNING:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[proxy-install] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

read_choice() {
	# Read one line from the terminal into CHOICE (trimmed, lowercased).
	# Returns 1 on EOF so callers can go back safely instead of looping.
	CHOICE=""
	if [ -r /dev/tty ]; then
		IFS= read -r CHOICE < /dev/tty || return 1
	else
		IFS= read -r CHOICE || return 1
	fi
	CHOICE=$(printf '%s' "$CHOICE" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
	return 0
}

pause_enter() {
	printf '  按回车返回...'
	read_choice >/dev/null 2>&1 || true
	printf '\n'
}

tty_available() {
	# /dev/tty exists as a device even without a controlling terminal (e.g.
	# non-interactive `ssh host command`), so verify it can actually be opened.
	[ -r /dev/tty ] && [ -w /dev/tty ] || return 1
	( : >/dev/tty ) 2>/dev/null
}

menu_context_line() {
	printf '  \033[2m系统：%s（%s） · GitHub 加速代理：%s\033[0m\n' \
		"${DISTRO_NAME:-未知}" "${ARCH:-未知}" "${PROXY_PREFIX:-未选择}"
}

usage() {
	cat <<'EOF'
proxy-install - 通用 OpenWrt 24.10 / 25.x / Debian / Ubuntu sing-box (reF1nd) 一键安装器

用法:
  sh install.sh                 交互式选择代理内核（sing-box / honk / mihomo）与管理操作
  sh install.sh full            全量安装/更新 sing-box（默认版本 1.14.6-reF1nd）
  sh install.sh yacd            仅注入/恢复 Yacd 策略组图标
  sh install.sh yacd-update     更新 Yacd 到上游 gh-pages 最新构建并恢复图标
  sh install.sh rules           手动下载、校验并更新规则集（不设定时任务）
  sh install.sh proxy           添加/选择 GitHub 加速代理（也用于 sing-box 菜单第 5 项）
  sh install.sh sub-add         添加订阅 provider（也用于 sing-box 菜单第 6 项）
  sh install.sh sub-del         删除订阅 provider（也用于 sing-box 菜单第 7 项）
  sh install.sh template-update 用新模板更新策略组/规则，保留订阅和密钥（sing-box 菜单第 8 项）
  sh install.sh honk            安装/更新并激活 honk（eBPF 透明代理，标准配置）
  sh install.sh mihomo          安装/更新并激活 mihomo（Clash.Meta 透明代理，可选手动面板）
  sh install.sh mihomo-rules    手动下载、校验并更新 mihomo 规则集缓存（不设定时任务）
  sh install.sh mihomo-sub-add  添加 mihomo 订阅 provider（策略组自动包含新节点）
  sh install.sh mihomo-sub-del  删除 mihomo 订阅 provider（至少保留一个）
  sh install.sh mihomo-template-update
                                用新模板更新 mihomo 策略组/规则，保留订阅、密码和自定义规则
  sh install.sh switch-honk     切换到 honk：停止并禁用其他内核，启用并启动 honk
  sh install.sh switch-singbox  切换到 sing-box：停止并禁用其他内核，启用并启动 sing-box
  sh install.sh switch-mihomo   切换到 mihomo：停止并禁用其他内核，启用并启动 mihomo
  sh install.sh update-script   下载最新 install.sh，更新已安装脚本与 pi 快捷命令
  sh install.sh restart-singbox 重启 sing-box（同样支持 restart-honk / restart-mihomo）
  sh install.sh stop-singbox    停止 sing-box（同样支持 stop-honk / stop-mihomo）
  sh install.sh status-singbox  查看 sing-box 状态与面板地址（同样支持 status-honk / status-mihomo）
  sh install.sh mihomo-ui       切换 mihomo 面板（metacubexd / yacd / zashboard）
  sh install.sh update-config   按当前内核更新配置模板（等价 pi -c）
  sh install.sh update-subscription
                                按当前内核更新订阅 URL（等价 pi -s）

快捷命令 pi:
  pi                            打开两级交互菜单
  pi update                     更新脚本（等价 update-script）
  pi -c                         更新当前内核的配置模板
  pi -s                         更新当前内核的订阅 URL

选项:
  --mode <模式>                 同一作用（可与 install.sh 后直接跟模式）
  --version <版本>              指定 reF1nd 版本，默认 1.14.6-reF1nd
  --config <目录|tar.gz包>      全量安装时导入私有配置包（含 config.json、
                                sub.json 等；真实凭据不会进入本项目）
  --help                        显示本帮助

环境变量:
  PROXY_INSTALL_MODE=<模式>     适合 wget|sh 管道方式（非交互）
  PROXY_INSTALL_CONFIG=<路径>      等同 --config
  PROXY_INSTALL_API_SECRET=<值>    全新配置的 API secret（任意非空值；也可交互输入）
  PROXY_INSTALL_SUBSCRIPTION_URL=<URL>
                                Debian/Ubuntu 全新安装必填订阅地址；honk / mihomo 首次安装的订阅地址
  PROXY_INSTALL_MIHOMO_SECRET=<值>
                                mihomo 的 API 密码（Clash 面板登录用；未设置时用 PROXY_INSTALL_API_SECRET 或交互输入）
  PROXY_INSTALL_MIHOMO_UI=<名称> mihomo 面板：metacubexd（默认）/ yacd / zashboard；交互安装时可选，
                                也用于 mihomo-ui 非交互切换面板
  PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1
                                mihomo 已存在 /etc/mihomo/config.yaml 时，备份后用标准模板重建
  MIHOMO_VERSION=<版本>          指定 mihomo 版本，默认 1.19.36
  MIHOMO_SHA256=<sha256>        非默认版本时提供对应 .gz 的 SHA256
  PROXY_INSTALL_SUB_TAG=<标签>  添加/删除订阅时非交互指定 provider 标签
  PROXY_INSTALL_HONK_LAN_IFACE=<接口名>
                                honk 的 LAN 接口（默认自动探测；多个用英文逗号分隔，
                                如 br-lan,eth1；设为 none 表示仅本机出站）
  PROXY_INSTALL_HONK_REPLACE_CONFIG=1
                                honk 已存在 /etc/honk/config.dae 时，备份后用标准模板重建
  SINGBOX_VERSION=<版本>        等同 --version
  SINGBOX_SHA256=<sha256>       非默认版本时提供对应 .tar.gz 的 SHA256
  PROXY_INSTALL_REPO=<owner/repo>  仓库位置覆盖（默认 bydeng/proxy-install）
  PROXY_INSTALL_GITHUB_PROXY=<前缀> 临时覆盖已选 GitHub 加速代理（空字符串=禁用）
  OP_YACD_REPO=<owner/repo>     Yacd 上游（默认 MetaCubeX/Yacd）
  OP_YACD_REF=<分支/标签>       Yacd 上游构建（默认 gh-pages）
  旧名 SINGBOX_INSTALL_* 与 OP_SINGBOX_* 环境变量仍作为兼容别名接受。

注意（引擎互斥）:
  sing-box、honk、mihomo 都是透明代理内核，不能同时启用/运行；脚本会强制只保留一个。
  被停用的引擎配置保持不变，可随时用 switch-singbox / switch-honk / switch-mihomo 切回。

安装快捷命令: full / honk / mihomo 安装完成后，可在目标机终端直接输入 pi 打开本交互菜单。
支持: OpenWrt/ImmortalWrt 24.10 / 25.x、Debian、Ubuntu；uname -m = x86_64 或 aarch64。
      sing-box: OpenWrt 使用 procd + LuCI；Debian/Ubuntu 使用 systemd + Yacd。
      honk: OpenWrt/ImmortalWrt 25.12+（daeuniverse apk 源）或 Debian/Ubuntu（systemd，
      内核需 ≥ 6.12），安装 honk 并内嵌 doona 面板（端口 9527）。
      mihomo: OpenWrt 使用 procd；Debian/Ubuntu 使用 systemd；TUN 透明代理 + Clash API
      面板（端口 9096，安装时选择 metacubexd / yacd / zashboard）。
必须以 root 在目标路由器本地运行。推荐先保存脚本再运行：
  wget -O /tmp/proxy-install.sh https://raw.githubusercontent.com/bydeng/proxy-install/main/install.sh
  sh /tmp/proxy-install.sh
EOF
}

fetch_file() {
	# fetch_file <url> <destination> [max-seconds]
	local url="$1" dest="$2" max_time="${3:-300}"
	rm -f "$dest"
	if command -v uclient-fetch >/dev/null 2>&1; then
		if command -v timeout >/dev/null 2>&1; then
			if ! timeout "$max_time" uclient-fetch -q -T 30 -O "$dest" "$url"; then rm -f "$dest"; return 1; fi
		else
			if ! uclient-fetch -q -T 30 -O "$dest" "$url"; then rm -f "$dest"; return 1; fi
		fi
	elif command -v curl >/dev/null 2>&1; then
		if ! curl -fsSL --connect-timeout 30 --max-time "$max_time" -o "$dest" "$url"; then rm -f "$dest"; return 1; fi
	elif command -v wget >/dev/null 2>&1; then
		if command -v timeout >/dev/null 2>&1; then
			if ! timeout "$max_time" wget -q -T 30 -O "$dest" "$url"; then rm -f "$dest"; return 1; fi
		else
			if ! wget -q -T 30 -O "$dest" "$url"; then rm -f "$dest"; return 1; fi
		fi
	else
		warn "未找到下载工具（uclient-fetch/curl/wget）"
		return 1
	fi
	if [ ! -s "$dest" ]; then rm -f "$dest"; return 1; fi
	return 0
}

fetch_with_mirror() {
	# fetch_with_mirror <url> <destination> [label] [max-seconds] [prefer-mirror:0|1]
	local url="$1" dest="$2" label="${3:-下载内容}" max_time="${4:-300}" prefer_mirror="${5:-0}"
	local mirror_prefix
	if [ "${PROXY_INSTALL_MIRROR+x}" = x ]; then
		mirror_prefix="$PROXY_INSTALL_MIRROR"
	elif [ "${SINGBOX_INSTALL_MIRROR+x}" = x ]; then
		# Compatibility alias from the earlier project name.
		mirror_prefix="$SINGBOX_INSTALL_MIRROR"
	else
		mirror_prefix="${OP_SINGBOX_MIRROR-https://gh-proxy.com/}"
	fi
	if [ -n "$mirror_prefix" ]; then
		case "$mirror_prefix" in
			*/) ;;
			*) mirror_prefix="${mirror_prefix}/" ;;
		esac
	fi
	local proxy_target=""
	if [ -n "$PROXY_PREFIX" ] && proxy_target=$(github_proxy_download_target "$url"); then
		say "使用已选 GitHub 加速代理：${PROXY_PREFIX}"
		if fetch_file "${PROXY_PREFIX}${proxy_target}" "$dest" "$max_time"; then return 0; fi
		warn "已选加速代理下载失败或超时，回退默认下载方式..."
	fi
	local mirror_tried=0
	if [ "$prefer_mirror" = 1 ] && [ -n "$mirror_prefix" ]; then
		say "尝试通过 GitHub 镜像下载（单次最长 ${max_time}s）..."
		if fetch_file "${mirror_prefix}${url}" "$dest" "$max_time"; then return 0; fi
		mirror_tried=1
		warn "镜像下载失败或超时，回退 GitHub 直连（单次最长 ${max_time}s）..."
	fi
	if fetch_file "$url" "$dest" "$max_time"; then return 0; fi
	if [ "$mirror_tried" = 0 ] && [ -n "$mirror_prefix" ]; then
		warn "GitHub 直连下载失败或超时，尝试镜像：${mirror_prefix}"
		if fetch_file "${mirror_prefix}${url}" "$dest" "$max_time"; then return 0; fi
	fi
	warn "${label}下载失败（直连与镜像均失败）"
	return 1
}

parse_args() {
	while [ $# -gt 0 ]; do
		case "$1" in
			full|yacd|yacd-update|update-yacd|rules|update-rules|proxy|sub-add|sub-del|add-sub|del-sub|template-update|update-template|honk|switch-honk|use-honk|switch-singbox|use-singbox|mihomo|switch-mihomo|use-mihomo|mihomo-rules|update-mihomo-rules|mihomo-template-update|update-mihomo-template|mihomo-sub-add|add-mihomo-sub|mihomo-sub-del|del-mihomo-sub|mihomo-ui|mihomo-panel|update-script|self-update|update-config|update-subscription|restart-singbox|stop-singbox|status-singbox|restart-honk|stop-honk|status-honk|restart-mihomo|stop-mihomo|status-mihomo)
				[ -z "$MODE" ] || die "模式重复指定"
				MODE="$1"; shift ;;
			--mode)
				[ $# -ge 2 ] || die "--mode 缺少参数"
				[ -z "$MODE" ] || die "模式重复指定"
				MODE="$2"; shift 2 ;;
			--mode=*)
				[ -z "$MODE" ] || die "模式重复指定"
				MODE="${1#*=}"; shift ;;
			--version)
				[ $# -ge 2 ] || die "--version 缺少参数"
				SINGBOX_VERSION="$2"; shift 2 ;;
			--version=*)
				SINGBOX_VERSION="${1#*=}"; shift ;;
			--config)
				[ $# -ge 2 ] || die "--config 缺少参数"
				CONFIG_PACKAGE="$2"; shift 2 ;;
			--config=*)
				CONFIG_PACKAGE="${1#*=}"; shift ;;
			-h|--help)
				usage; exit 0 ;;
			*)
				warn "未知参数：$1"; usage; exit 2 ;;
		esac
	done
	if [ "$MODE" = "update-yacd" ]; then MODE="yacd-update"; fi
	if [ "$MODE" = "update-rules" ]; then MODE="rules"; fi
	if [ "$MODE" = "add-sub" ]; then MODE="sub-add"; fi
	if [ "$MODE" = "del-sub" ]; then MODE="sub-del"; fi
	if [ "$MODE" = "update-template" ]; then MODE="template-update"; fi
	if [ "$MODE" = "use-honk" ]; then MODE="switch-honk"; fi
	if [ "$MODE" = "use-singbox" ]; then MODE="switch-singbox"; fi
	if [ "$MODE" = "use-mihomo" ]; then MODE="switch-mihomo"; fi
	if [ "$MODE" = "update-mihomo-rules" ]; then MODE="mihomo-rules"; fi
	if [ "$MODE" = "update-mihomo-template" ]; then MODE="mihomo-template-update"; fi
	if [ "$MODE" = "self-update" ]; then MODE="update-script"; fi
	if [ "$MODE" = "add-mihomo-sub" ]; then MODE="mihomo-sub-add"; fi
	if [ "$MODE" = "del-mihomo-sub" ]; then MODE="mihomo-sub-del"; fi
	if [ "$MODE" = "mihomo-panel" ]; then MODE="mihomo-ui"; fi
	case "$MODE" in
		""|full|yacd|yacd-update|rules|proxy|sub-add|sub-del|template-update|honk|switch-honk|switch-singbox|mihomo|switch-mihomo|mihomo-rules|mihomo-template-update|mihomo-sub-add|mihomo-sub-del|mihomo-ui|update-script|update-config|update-subscription|restart-singbox|stop-singbox|status-singbox|restart-honk|stop-honk|status-honk|restart-mihomo|stop-mihomo|status-mihomo) ;;
		*) die "未知模式：$MODE（仅支持 full、yacd、yacd-update、rules、proxy、sub-add、sub-del、template-update、honk、switch-honk、switch-singbox、mihomo、switch-mihomo、mihomo-rules、mihomo-template-update、mihomo-sub-add、mihomo-sub-del、mihomo-ui、update-script、update-config、update-subscription、restart/stop/status-singbox、restart/stop/status-honk、restart/stop/status-mihomo）" ;;
	esac
	SINGBOX_VERSION="${SINGBOX_VERSION#v}"
}

bootstrap_if_needed() {
	[ -f "$ASSET_DIR/init/sing-box.init" ] && return 0
	[ "${PROXY_INSTALL_BOOTSTRAPPED:-${SINGBOX_INSTALL_BOOTSTRAPPED:-0}}" = "1" ] && die "安装资源缺失：$ASSET_DIR"
	command -v tar >/dev/null 2>&1 || die "缺少 tar"
	local tmp="/tmp/proxy-install-bootstrap.$$"
	rm -rf "$tmp"
	mkdir -p "$tmp" || die "无法创建临时目录"
	say "未检测到本地资源，下载 ${REPO_SLUG}（${REPO_BRANCH}）源码包（约 13 MB）"
	if ! fetch_with_mirror "$REPO_URL_ARCHIVE" "$tmp/repo.tar.gz" "proxy-install 源码" 60 1; then
		rm -rf "$tmp"
		die "下载 proxy-install 资源失败，请检查网络或改用 git clone"
	fi
	say "资源包下载完成，正在解压..."
	if ! tar -xzf "$tmp/repo.tar.gz" -C "$tmp"; then
		rm -rf "$tmp"
		die "解压 proxy-install 资源失败"
	fi
	local top="" d
	for d in "$tmp"/*; do
		if [ -d "$d" ]; then top=${d##*/}; break; fi
	done
	[ -n "$top" ] && [ -f "$tmp/$top/install.sh" ] || { rm -rf "$tmp"; die "资源包结构异常"; }
	say "资源准备完成，启动安装/更新流程..."
	if [ $# -gt 0 ]; then
		# Positional options (including a positional mode) are parsed by the
		# child itself. Do not also inject PROXY_INSTALL_MODE here, otherwise
		# the child sees the same mode twice and rejects it as duplicate.
		# An environment-supplied mode is already inherited by the child.
		PROXY_INSTALL_BOOTSTRAPPED=1 PROXY_INSTALL_REPO="$REPO_SLUG" PROXY_INSTALL_BRANCH="$REPO_BRANCH" \
			sh "$tmp/$top/install.sh" "$@"
	else
		# Interactive menu choices and PROXY_INSTALL_MODE=... have no
		# positional arguments, so pass the resolved mode explicitly.
		PROXY_INSTALL_BOOTSTRAPPED=1 PROXY_INSTALL_REPO="$REPO_SLUG" PROXY_INSTALL_BRANCH="$REPO_BRANCH" PROXY_INSTALL_MODE="$MODE" \
			sh "$tmp/$top/install.sh"
	fi
	local rc=$?
	rm -rf "$tmp"
	exit "$rc"
}

cleanup() {
	local rc=$?
	trap - EXIT INT TERM HUP
	if [ "$rc" -ne 0 ] && [ "$ROLLBACK_ARMED" = 1 ] && [ -n "$BACKUP_DIR" ] && [ -f "$BACKUP_DIR/manifest" ]; then
		ROLLBACK_ARMED=0
		warn "安装失败，正在从 $BACKUP_DIR 回滚..."
		rollback_snapshot || warn "自动回滚存在错误，请检查 $BACKUP_DIR"
	fi
	[ -n "$YACD_STAGE" ] && rm -rf "$YACD_STAGE"
	[ -n "$WORK_DIR" ] && rm -rf "$WORK_DIR"
	exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

singbox_installed() { [ -x "$SB_BIN" ]; }
singbox_running() { command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; }
singbox_enabled() {
	if [ "$PLATFORM" = "openwrt" ]; then
		[ -x "$SB_INIT" ] && "$SB_INIT" enabled >/dev/null 2>&1
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 && systemctl is-enabled --quiet sing-box.service >/dev/null 2>&1
	else
		return 1
	fi
}
honk_installed() { [ -x "$HONK_CORE" ]; }
honk_running() { command -v pidof >/dev/null 2>&1 && pidof honk-core >/dev/null 2>&1; }
honk_enabled() {
	if [ "$PLATFORM" = "openwrt" ]; then
		if [ -x "$HONK_INIT" ] && "$HONK_INIT" enabled >/dev/null 2>&1; then return 0; fi
		command -v uci >/dev/null 2>&1 && [ "$(uci -q get honk.config.enabled 2>/dev/null || true)" = "1" ]
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 && systemctl is-enabled --quiet honk.service >/dev/null 2>&1
	else
		return 1
	fi
}
mihomo_installed() { [ -x "$MIHOMO_BIN" ]; }
mihomo_running() { command -v pidof >/dev/null 2>&1 && pidof mihomo >/dev/null 2>&1; }
mihomo_enabled() {
	if [ "$PLATFORM" = "openwrt" ]; then
		[ -x "$MIHOMO_INIT" ] && "$MIHOMO_INIT" enabled >/dev/null 2>&1
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 && systemctl is-enabled --quiet mihomo.service >/dev/null 2>&1
	else
		return 1
	fi
}
engine_status_label() {
	case "$1" in
		singbox)
			if ! singbox_installed; then printf '未安装'
			elif singbox_running; then printf '运行中'
			elif singbox_enabled; then printf '已启用（未运行）'
			else printf '已安装（未启用）'; fi ;;
		honk)
			if ! honk_installed; then printf '未安装'
			elif honk_running; then printf '运行中'
			elif honk_enabled; then printf '已启用（未运行）'
			else printf '已安装（未启用）'; fi ;;
		mihomo)
			if ! mihomo_installed; then printf '未安装'
			elif mihomo_running; then printf '运行中'
			elif mihomo_enabled; then printf '已启用（未运行）'
			else printf '已安装（未启用）'; fi ;;
	esac
}
explain_engine_conflict() {
	warn "冲突说明：sing-box（TUN）、mihomo（TUN）与 honk（TC eBPF）都是透明代理内核，不能同时运行。"
	warn "它们都会接管系统转发流量、DNS 拦截和路由/内核钩子；同时运行会导致流量重复代理或回环、断网和端口冲突。"
	warn "本脚本始终只保留一个引擎处于启用/运行状态；被停用引擎的配置原样保留，可随时切换回来。"
}

engine_status_colored() {
	local label
	label=$(engine_status_label "$1")
	case "$label" in
		运行中) printf '\033[1;32m%s\033[0m' "$label" ;;
		未安装) printf '\033[2m%s\033[0m' "$label" ;;
		已启用*）) printf '\033[1;33m%s\033[0m' "$label" ;;
		*) printf '\033[2m%s\033[0m' "$label" ;;
	esac
}

menu_rule() {
	printf '\033[1;36m──────────────────────────────────────────────────────────────\033[0m\n'
}

menu_title() {
	local title="$1" sub="${2:-}"
	printf '\n\033[1;36m══════════════════════════════════════════════════════════════\033[0m\n'
	printf ' \033[1;37m%s\033[0m' "$title"
	[ -n "$sub" ] && printf '  \033[2m%s\033[0m' "$sub"
	printf '\n'
	menu_rule
}

menu_section() {
	printf ' \033[1;36m▸ %s\033[0m\n' "$1"
}

menu_item() {
	printf '  \033[1;32m%2s\033[0m  \033[1;37m%s\033[0m' "$1" "$2"
	[ -n "${3:-}" ] && printf '  \033[2m%s\033[0m' "$3"
	printf '\n'
}

menu_engine_item() {
	local st
	st=$(engine_status_colored "$2")
	printf '  \033[1;32m%2s\033[0m  \033[1;37m%-9s\033[0m %s  \033[2m%s\033[0m\n' "$1" "$3" "$st" "$4"
}

menu_prompt() {
	printf '\n  \033[1;36m请选择\033[0m \033[2m[%s]\033[0m: ' "$1"
}

choose_main_menu() {
	if [ ! -t 0 ] && [ ! -r /dev/tty ]; then
		die "非交互环境请指定模式，例如：sh install.sh full（sing-box）或 sh install.sh honk（honk）"
	fi
	menu_title "proxy-install · 代理管理" "两级菜单 · 选择内核或通用操作"
	menu_context_line
	menu_rule
	menu_section "代理内核管理"
	menu_engine_item 1 singbox "sing-box" "TUN 透明代理 · 28 策略组 · Yacd / LuCI"
	menu_engine_item 2 honk "honk" "eBPF 透明代理（实验性）· doona :${HONK_API_PORT}"
	menu_engine_item 3 mihomo "mihomo" "TUN 透明代理 · Clash 面板 · API :${MIHOMO_API_PORT}"
	menu_section "通用操作"
	menu_item 4 "切换代理内核" "sing-box / honk / mihomo（自动停用其他内核）"
	menu_item 5 "更新脚本" "下载最新 install.sh 并刷新 pi"
	menu_item 6 "GitHub 加速代理" "当前：${PROXY_PREFIX:-未选择（默认下载）}"
	menu_item 0 "退出" "也可输入 q"
	menu_rule
	printf '  \033[1;33m提示：三个内核互斥，同一时间只运行一个。\033[0m\n'
	menu_prompt "0-6"
	if ! read_choice; then printf '\n'; exit 0; fi
	case "$CHOICE" in
		1) choose_singbox_menu ;;
		2) choose_honk_menu ;;
		3) choose_mihomo_menu ;;
		4) interactive_switch_engine ;;
		5) MODE=update-script; return 0 ;;
		6) manage_proxy; return 0 ;;
		0|q) exit 0 ;;
		"") warn "请输入 0-6，或 q 退出" ;;
		*) warn "无效选择：$CHOICE（请输入 0-6，或 q 退出）" ;;
	esac
}

choose_singbox_menu() {
	while :; do
		menu_title "sing-box · 管理菜单" "$(engine_status_label singbox)"
		menu_section "安装与更新"
		menu_item 1 "全量安装 / 更新" "二进制 · 配置 · 服务 · 面板"
		menu_item 2 "恢复 Yacd 图标" "仅图标，不动配置与进程"
		menu_item 3 "更新 Yacd 面板" "上游最新构建 + 自动恢复图标"
		menu_section "规则与配置"
		menu_item 4 "手动更新规则集" "/tmp 校验后原子替换，不设定时任务"
		menu_item 5 "更新配置模板" "同步新模板策略组/规则，保留订阅与密钥"
		menu_section "订阅管理"
		menu_item 6 "添加订阅" "新增 provider 并加入现有策略组"
		menu_item 7 "删除订阅" "移除 provider，至少保留一个"
		menu_section "服务控制"
		menu_item 8 "重启 sing-box"
		menu_item 9 "停止 sing-box"
		menu_item 10 "查看状态与面板地址"
		menu_section "内核切换"
		menu_item 11 "切换为 sing-box" "停止并禁用其他内核"
		menu_item 0 "返回主菜单" "也可输入 q"
		menu_rule
		menu_prompt "0-11"
		if ! read_choice; then printf '\n'; return 0; fi
		case "$CHOICE" in
			1) MODE=full; return 0 ;;
			2) MODE=yacd; return 0 ;;
			3) MODE=yacd-update; return 0 ;;
			4) MODE=rules; return 0 ;;
			5) MODE=template-update; return 0 ;;
			6) MODE=sub-add; return 0 ;;
			7) MODE=sub-del; return 0 ;;
			8) MODE=restart-singbox; return 0 ;;
			9) MODE=stop-singbox; return 0 ;;
			10) show_singbox_status; pause_enter; continue ;;
			11)
				if singbox_installed; then
					MODE=switch-singbox; return 0
				else
					warn "尚未安装 sing-box；请先选择 1 全量安装"
				fi ;;
			0|q) return 0 ;;
			"") warn "请输入 0-11，或 q 返回主菜单" ;;
			*) warn "无效选择：$CHOICE（请输入 0-11，或 q 返回主菜单）" ;;
		esac
	done
}

choose_honk_menu() {
	while :; do
		menu_title "honk · 管理菜单" "$(engine_status_label honk)"
		menu_section "安装与服务"
		menu_item 1 "安装 / 更新 honk" "标准配置 · 依赖 · 服务 · doona :${HONK_API_PORT}"
		menu_item 2 "重启 honk"
		menu_item 3 "停止 honk"
		menu_item 4 "查看状态与面板地址"
		menu_section "内核切换"
		menu_item 5 "切换为 honk" "停止并禁用其他内核"
		menu_item 0 "返回主菜单" "也可输入 q"
		menu_rule
		printf '  \033[1;33m注意：honk 与 sing-box / mihomo 互斥；honk 为实验性引擎。\033[0m\n'
		printf '  \033[2mOpenWrt/ImmortalWrt 25.12+ 或 Debian/Ubuntu（systemd，内核 ≥ 6.12）\033[0m\n'
		menu_prompt "0-5"
		if ! read_choice; then printf '\n'; return 0; fi
		case "$CHOICE" in
			1) MODE=honk; return 0 ;;
			2) MODE=restart-honk; return 0 ;;
			3) MODE=stop-honk; return 0 ;;
			4) show_honk_status; pause_enter; continue ;;
			5)
				if honk_installed && [ -f "$HONK_CONFIG" ]; then
					MODE=switch-honk; return 0
				else
					warn "尚未安装 honk（或缺少 $HONK_CONFIG）；请先选择 1 安装"
				fi ;;
			0|q) return 0 ;;
			"") warn "请输入 0-5，或 q 返回主菜单" ;;
			*) warn "无效选择：$CHOICE（请输入 0-5，或 q 返回主菜单）" ;;
		esac
	done
}

choose_mihomo_menu() {
	while :; do
		menu_title "mihomo · 管理菜单" "$(engine_status_label mihomo)"
		menu_section "安装与维护"
		menu_item 1 "安装 / 更新 mihomo" "TUN · 订阅 · API 密码 · 面板 · 服务"
		menu_item 2 "手动更新规则集" "更新本地规则缓存，校验后原子替换"
		menu_item 3 "更新配置模板" "同步新模板策略组/规则，保留订阅与密码"
		menu_section "订阅管理"
		menu_item 4 "添加订阅" "新增 proxy-provider，策略组自动包含新节点"
		menu_item 5 "删除订阅" "移除 proxy-provider，至少保留一个"
		menu_section "面板与服务"
		menu_item 6 "切换面板" "MetaCubeXD / Yacd / Zashboard"
		menu_item 7 "重启 mihomo"
		menu_item 8 "停止 mihomo"
		menu_item 9 "查看状态与面板地址"
		menu_section "内核切换"
		menu_item 10 "切换为 mihomo" "停止并禁用其他内核"
		menu_item 0 "返回主菜单" "也可输入 q"
		menu_rule
		printf '  \033[1;33m注意：mihomo 与 sing-box / honk 互斥。\033[0m\n'
		printf '  \033[2m面板可选：metacubexd / yacd / zashboard；API 端口 %s\033[0m\n' "$MIHOMO_API_PORT"
		menu_prompt "0-10"
		if ! read_choice; then printf '\n'; return 0; fi
		case "$CHOICE" in
			1) MODE=mihomo; return 0 ;;
			2) MODE=mihomo-rules; return 0 ;;
			3) MODE=mihomo-template-update; return 0 ;;
			4) MODE=mihomo-sub-add; return 0 ;;
			5) MODE=mihomo-sub-del; return 0 ;;
			6) MODE=mihomo-ui; return 0 ;;
			7) MODE=restart-mihomo; return 0 ;;
			8) MODE=stop-mihomo; return 0 ;;
			9) show_mihomo_status; pause_enter; continue ;;
			10)
				if mihomo_installed && [ -f "$MIHOMO_CONFIG" ]; then
					MODE=switch-mihomo; return 0
				else
					warn "尚未安装 mihomo（或缺少 $MIHOMO_CONFIG）；请先选择 1 安装"
				fi ;;
			0|q) return 0 ;;
			"") warn "请输入 0-10，或 q 返回主菜单" ;;
			*) warn "无效选择：$CHOICE（请输入 0-10，或 q 返回主菜单）" ;;
		esac
	done
}

interactive_switch_engine() {
	local target="" installed_count=0
	if singbox_installed; then installed_count=$((installed_count + 1)); fi
	if honk_installed; then installed_count=$((installed_count + 1)); fi
	if mihomo_installed; then installed_count=$((installed_count + 1)); fi
	if [ "$installed_count" = 0 ]; then
		warn "尚未安装 sing-box、honk 或 mihomo；请先安装其中一个"
		return 0
	fi
	if [ "$installed_count" = 1 ]; then
		if singbox_installed; then target="singbox"
		elif honk_installed; then target="honk"
		else target="mihomo"; fi
		do_switch_engine "$target"
		return 0
	fi
	while :; do
		printf '\n  请选择要启动的代理内核：\n'
		if singbox_installed; then
			printf '   \033[1;32m1\033[0m) sing-box  \033[2m%s\033[0m\n' "$(engine_status_label singbox)"
		fi
		if honk_installed; then
			printf '   \033[1;32m2\033[0m) honk      \033[2m%s\033[0m\n' "$(engine_status_label honk)"
		fi
		if mihomo_installed; then
			printf '   \033[1;32m3\033[0m) mihomo    \033[2m%s\033[0m\n' "$(engine_status_label mihomo)"
		fi
		printf '   \033[1;32m0\033[0m) 取消\n'
		printf '\n  请选择 [0-3]: '
		if ! read_choice; then printf '\n'; return 0; fi
		case "$CHOICE" in
			1|singbox) if singbox_installed; then target="singbox"; break; else warn "sing-box 未安装"; fi ;;
			2|honk) if honk_installed; then target="honk"; break; else warn "honk 未安装"; fi ;;
			3|mihomo) if mihomo_installed; then target="mihomo"; break; else warn "mihomo 未安装"; fi ;;
			0|q) return 0 ;;
			"") warn "请输入选项（0-3，或 q 取消）" ;;
			*) warn "无效选择：$CHOICE（请输入 0-3，或 q 取消）" ;;
		esac
	done
	do_switch_engine "$target"
}

stop_singbox_engine() {
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
		"$SB_INIT" stop >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl stop sing-box.service >/dev/null 2>&1 || true
	fi
	local n=0 pids
	while pidof sing-box >/dev/null 2>&1 && [ "$n" -lt 15 ]; do sleep 1; n=$((n + 1)); done
	if pidof sing-box >/dev/null 2>&1; then
		warn "sing-box 在 15 秒内没有退出，将终止其 PID"
		pids=$(pidof sing-box 2>/dev/null || true)
		[ -n "$pids" ] && kill $pids >/dev/null 2>&1 || true
		sleep 1
	fi
}

disable_singbox_engine() {
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
		"$SB_INIT" disable >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl disable sing-box.service >/dev/null 2>&1 || true
	fi
}

start_singbox_engine() {
	if [ "$PLATFORM" = "openwrt" ]; then
		[ -x "$SB_INIT" ] || return 1
		"$SB_INIT" enable >/dev/null 2>&1 || return 1
		"$SB_INIT" start >/dev/null 2>&1 || return 1
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || return 1
		systemctl daemon-reload >/dev/null 2>&1 || return 1
		systemctl enable sing-box.service >/dev/null 2>&1 || return 1
		systemctl start sing-box.service >/dev/null 2>&1 || return 1
	else
		return 1
	fi
	return 0
}

wait_for_honk() {
	local n=0
	while ! pidof honk-core >/dev/null 2>&1 && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
	pidof honk-core >/dev/null 2>&1
}

stop_honk_engine() {
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
		"$HONK_INIT" stop >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl stop honk.service >/dev/null 2>&1 || true
	fi
	local n=0 pids
	while pidof honk-core >/dev/null 2>&1 && [ "$n" -lt 15 ]; do sleep 1; n=$((n + 1)); done
	if pidof honk-core >/dev/null 2>&1; then
		warn "honk 在 15 秒内没有退出，将终止其 PID"
		pids=$(pidof honk-core 2>/dev/null || true)
		[ -n "$pids" ] && kill $pids >/dev/null 2>&1 || true
		sleep 1
	fi
}

disable_honk_engine() {
	if [ "$PLATFORM" = "openwrt" ]; then
		if command -v uci >/dev/null 2>&1; then
			uci set honk.config.enabled=0 >/dev/null 2>&1 || true
			uci commit honk >/dev/null 2>&1 || true
		fi
		[ -x "$HONK_INIT" ] && "$HONK_INIT" disable >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl disable honk.service >/dev/null 2>&1 || true
	fi
	return 0
}

enable_start_honk_engine() {
	if [ "$PLATFORM" = "openwrt" ]; then
		[ -x "$HONK_INIT" ] || return 1
		if command -v uci >/dev/null 2>&1; then
			uci set honk.config.enabled=1 >/dev/null 2>&1 || true
			uci commit honk >/dev/null 2>&1 || true
		fi
		"$HONK_INIT" enable >/dev/null 2>&1 || true
		"$HONK_INIT" start >/dev/null 2>&1 || return 1
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || return 1
		systemctl daemon-reload >/dev/null 2>&1 || true
		systemctl enable honk.service >/dev/null 2>&1 || return 1
		systemctl start honk.service >/dev/null 2>&1 || return 1
	else
		return 1
	fi
	wait_for_honk || return 1
	sleep 1
	pidof honk-core >/dev/null 2>&1
}

wait_for_mihomo() {
	local n=0
	while ! pidof mihomo >/dev/null 2>&1 && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
	pidof mihomo >/dev/null 2>&1
}

stop_mihomo_engine() {
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
		"$MIHOMO_INIT" stop >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl stop mihomo.service >/dev/null 2>&1 || true
	fi
	local n=0 pids
	while pidof mihomo >/dev/null 2>&1 && [ "$n" -lt 15 ]; do sleep 1; n=$((n + 1)); done
	if pidof mihomo >/dev/null 2>&1; then
		warn "mihomo 在 15 秒内没有退出，将终止其 PID"
		pids=$(pidof mihomo 2>/dev/null || true)
		[ -n "$pids" ] && kill $pids >/dev/null 2>&1 || true
		sleep 1
	fi
}

disable_mihomo_engine() {
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
		"$MIHOMO_INIT" disable >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl disable mihomo.service >/dev/null 2>&1 || true
	fi
	return 0
}

enable_start_mihomo_engine() {
	if [ "$PLATFORM" = "openwrt" ]; then
		[ -x "$MIHOMO_INIT" ] || return 1
		"$MIHOMO_INIT" enable >/dev/null 2>&1 || true
		"$MIHOMO_INIT" start >/dev/null 2>&1 || return 1
	elif [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || return 1
		systemctl daemon-reload >/dev/null 2>&1 || true
		systemctl enable mihomo.service >/dev/null 2>&1 || return 1
		systemctl start mihomo.service >/dev/null 2>&1 || return 1
	else
		return 1
	fi
	wait_for_mihomo || return 1
	sleep 1
	pidof mihomo >/dev/null 2>&1
}

disable_dae_for_honk() {
	# honk/mihomo and dae attach to the same datapath and cannot run at the same time.
	local by="${1:-honk}"
	if [ "$PLATFORM" = "openwrt" ]; then
		if [ -x /etc/init.d/dae ] && { pidof dae >/dev/null 2>&1 || /etc/init.d/dae enabled >/dev/null 2>&1; }; then
			warn "$by 与 dae 不能同时运行：正在停止并禁用 dae（配置保留）"
			/etc/init.d/dae stop >/dev/null 2>&1 || true
			/etc/init.d/dae disable >/dev/null 2>&1 || true
		fi
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		if systemctl is-active --quiet dae.service 2>/dev/null || systemctl is-enabled --quiet dae.service 2>/dev/null; then
			warn "$by 与 dae 不能同时运行：正在停止并禁用 dae.service（配置保留）"
			systemctl stop dae.service >/dev/null 2>&1 || true
			systemctl disable dae.service >/dev/null 2>&1 || true
		fi
	fi
}

do_switch_engine() {
	local target="$1" prev_singbox=0 prev_honk=0 prev_mihomo=0
	explain_engine_conflict
	case "$target" in
		honk)
			honk_installed || die "尚未安装 honk（$HONK_CORE 不存在）；请先运行：sh install.sh honk"
			[ -f "$HONK_CONFIG" ] || die "未找到 honk 配置 $HONK_CONFIG；请先运行：sh install.sh honk"
			if singbox_running || singbox_enabled; then prev_singbox=1; fi
			if mihomo_running || mihomo_enabled; then prev_mihomo=1; fi
			if [ "$prev_singbox" = 1 ]; then
				say "停止并禁用 sing-box（保留 $SINGBOX_DIR 配置与缓存不变）..."
				stop_singbox_engine
				disable_singbox_engine
			fi
			if [ "$prev_mihomo" = 1 ]; then
				say "停止并禁用 mihomo（保留 $MIHOMO_DIR 配置与面板不变）..."
				stop_mihomo_engine
				disable_mihomo_engine
			fi
			disable_dae_for_honk honk
			say "启用并启动 honk..."
			if ! enable_start_honk_engine; then
				warn "honk 启动失败，正在恢复切换前状态..."
				stop_honk_engine
				disable_honk_engine
				if [ "$prev_singbox" = 1 ]; then
					start_singbox_engine >/dev/null 2>&1 || true
				fi
				if [ "$prev_mihomo" = 1 ]; then
					enable_start_mihomo_engine >/dev/null 2>&1 || true
				fi
				die "honk 启动失败，请检查日志（OpenWrt: logread；Debian/Ubuntu: journalctl -u honk.service）"
			fi
			say "已切换到 honk（其他内核已停止并禁用，配置保留）"
			flush_dnsmasq_cache
			show_honk_access_info
			;;
		singbox)
			[ -x "$SB_BIN" ] && [ -f "$SINGBOX_DIR/config.json" ] || die "尚未安装 sing-box 或缺少 $SINGBOX_DIR/config.json；请先运行：sh install.sh full"
			"$SB_BIN" check -c "$SINGBOX_DIR/config.json" >/dev/null 2>&1 || die "现有 sing-box 配置未通过 sing-box check，已中止切换"
			if honk_running || honk_enabled; then prev_honk=1; fi
			if mihomo_running || mihomo_enabled; then prev_mihomo=1; fi
			if [ "$prev_honk" = 1 ]; then
				say "停止并禁用 honk（保留 $HONK_DIR 配置不变）..."
				stop_honk_engine
				disable_honk_engine
			fi
			if [ "$prev_mihomo" = 1 ]; then
				say "停止并禁用 mihomo（保留 $MIHOMO_DIR 配置与面板不变）..."
				stop_mihomo_engine
				disable_mihomo_engine
			fi
			say "启用并启动 sing-box..."
			if ! start_singbox_engine || ! wait_for_singbox || { sleep 1; ! singbox_running; }; then
				warn "sing-box 启动失败，正在恢复切换前状态..."
				stop_singbox_engine
				if [ "$prev_honk" = 1 ]; then
					enable_start_honk_engine >/dev/null 2>&1 || true
				fi
				if [ "$prev_mihomo" = 1 ]; then
					enable_start_mihomo_engine >/dev/null 2>&1 || true
				fi
				die "sing-box 启动失败，请检查日志（OpenWrt: logread；Debian/Ubuntu: journalctl -u sing-box）"
			fi
			say "已切换到 sing-box（其他内核已停止并禁用，配置保留）"
			flush_dnsmasq_cache
			;;
		mihomo)
			mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
			[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
			"$MIHOMO_BIN" -t -f "$MIHOMO_CONFIG" -d "$MIHOMO_DIR" >/dev/null 2>&1 || die "现有 mihomo 配置未通过 mihomo -t，已中止切换"
			if singbox_running || singbox_enabled; then prev_singbox=1; fi
			if honk_running || honk_enabled; then prev_honk=1; fi
			if [ "$prev_singbox" = 1 ]; then
				say "停止并禁用 sing-box（保留 $SINGBOX_DIR 配置与缓存不变）..."
				stop_singbox_engine
				disable_singbox_engine
			fi
			if [ "$prev_honk" = 1 ]; then
				say "停止并禁用 honk（保留 $HONK_DIR 配置不变）..."
				stop_honk_engine
				disable_honk_engine
			fi
			disable_dae_for_honk mihomo
			say "启用并启动 mihomo..."
			if ! enable_start_mihomo_engine; then
				warn "mihomo 启动失败，正在恢复切换前状态..."
				stop_mihomo_engine
				disable_mihomo_engine
				if [ "$prev_singbox" = 1 ]; then
					start_singbox_engine >/dev/null 2>&1 || true
				fi
				if [ "$prev_honk" = 1 ]; then
					enable_start_honk_engine >/dev/null 2>&1 || true
				fi
				die "mihomo 启动失败，请检查日志（OpenWrt: logread；Debian/Ubuntu: journalctl -u mihomo.service）"
			fi
			say "已切换到 mihomo（其他内核已停止并禁用，配置保留）"
			flush_dnsmasq_cache
			show_mihomo_access_info
			;;
		*) die "未知引擎：$target（仅支持 singbox、honk、mihomo）" ;;
	esac
}

flush_dnsmasq_cache() {
	# sing-box's FakeIP answers (198.19.0.0/16) and mihomo's FakeIP answers
	# (198.18.0.0/16) are cached by dnsmasq with the router's
	# min_cache_ttl/use_stale_cache; after switching engines those cached
	# answers break router-side DNS downloads.
	if [ "$PLATFORM" = "openwrt" ] && [ -x /etc/init.d/dnsmasq ]; then
		/etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
		say "已重启 dnsmasq，清除切换前引擎缓存的 DNS（含 FakeIP）"
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		if systemctl is-active --quiet dnsmasq.service 2>/dev/null; then
			systemctl restart dnsmasq.service >/dev/null 2>&1 || true
			say "已重启 dnsmasq，清除切换前引擎缓存的 DNS"
		elif command -v resolvectl >/dev/null 2>&1; then
			resolvectl flush-caches >/dev/null 2>&1 || true
		fi
	fi
}

lan_ip_list() {
	# Non-virtual IPv4 LAN addresses, primary default-route interface first.
	# Excludes TUN/FakeIP (198.18.0.0/16, 198.19.0.0/16) so access URLs stay
	# correct while sing-box or mihomo TUN owns the default route.
	local primary_dev="" primary_ip="" uip="" addrs=""
	if [ "$PLATFORM" = "openwrt" ] && command -v uci >/dev/null 2>&1; then
		uip=$(uci -q get network.lan.ipaddr 2>/dev/null || true)
		uip="${uip%% *}"
		uip="${uip%%/*}"
	fi
	primary_dev=$(ip -4 route show default 2>/dev/null | awk '$1 == "default" { for (i = 1; i <= NF; i++) if ($i == "dev") { d = $(i + 1); if (d !~ /^(lo|tun|utun|Meta|meta|dae|docker|veth|br-)/) { print d; exit } } }' || true)
	if [ -n "$primary_dev" ]; then
		primary_ip=$(ip -4 -o addr show dev "$primary_dev" scope global 2>/dev/null | awk '{ split($4, a, "/"); if (a[1] !~ /^(198\.18\.|198\.19\.|169\.254\.|127\.)/) { print a[1]; exit } }' || true)
	fi
	addrs=$(ip -4 -o addr show scope global 2>/dev/null | awk '
		$2 ~ /^(lo|tun|utun|Meta|meta|dae|docker|veth|br-)/ { next }
		{ split($4, a, "/"); if (a[1] !~ /^(198\.18\.|198\.19\.|169\.254\.|127\.)/) print a[1] }' || true)
	printf '%s\n' "$uip" "$primary_ip" $addrs | awk 'NF && !seen[$0]++ { printf "%s%s", (n++ ? " " : ""), $0 }'
}

honk_lan_ip() {
	local ip=""
	ip=$(lan_ip_list | awk '{print $1}')
	if [ -z "$ip" ]; then
		ip=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}' || true)
	fi
	printf '%s' "$ip"
}

show_honk_access_info() {
	local ip
	ip=$(honk_lan_ip)
	[ -n "$ip" ] || ip="<路由器LAN IP>"
	say "honk 已运行；doona 面板：http://${ip}:${HONK_API_PORT}/ui/（首次打开创建管理员账户）"
	if [ "$PLATFORM" = "openwrt" ]; then
		say "LuCI 管理页：服务 → daehonk（luci-app-honk）；日志：logread"
	else
		say "服务状态：systemctl status honk.service；日志：journalctl -u honk.service -f"
	fi
	say "切回 sing-box：sh install.sh switch-singbox（或在主菜单选择“切换代理内核”）"
}

show_honk_status() {
	local ip
	ip=$(honk_lan_ip)
	[ -n "$ip" ] || ip="<路由器LAN IP>"
	printf '\n  honk 状态：%s\n' "$(engine_status_label honk)"
	printf '  sing-box 状态：%s\n' "$(engine_status_label singbox)"
	printf '  mihomo 状态：%s\n' "$(engine_status_label mihomo)"
	if [ -f "$HONK_CONFIG" ]; then
		printf '  配置文件：%s\n' "$HONK_CONFIG"
	else
		printf '  配置文件：%s（尚未生成）\n' "$HONK_CONFIG"
	fi
	printf '  doona 面板：http://%s:%s/ui/\n' "$ip" "$HONK_API_PORT"
	if [ "$PLATFORM" = "openwrt" ]; then printf '  LuCI：服务 → daehonk\n'; fi
	printf '  提示：honk 与 sing-box / mihomo 互斥，只有启用/运行的那个引擎生效。\n'
}

mihomo_ui_label() {
	case "$1" in
		metacubexd) printf 'MetaCubeXD' ;;
		zashboard) printf 'Zashboard' ;;
		yacd) printf 'Yacd' ;;
		*) printf '%s' "$1" ;;
	esac
}

show_mihomo_access_info() {
	local a ui_name="" panel_urls="" api_urls=""
	[ -r "$MIHOMO_DIR/ui.name" ] && IFS= read -r ui_name < "$MIHOMO_DIR/ui.name" || true
	for a in $(lan_ip_list); do
		panel_urls="${panel_urls:+$panel_urls 、 }http://${a}:${MIHOMO_API_PORT}/ui/"
		api_urls="${api_urls:+$api_urls 、 }http://${a}:${MIHOMO_API_PORT}"
	done
	[ -n "$panel_urls" ] || { panel_urls="http://<路由器LAN IP>:${MIHOMO_API_PORT}/ui/"; api_urls="http://<路由器LAN IP>:${MIHOMO_API_PORT}"; }
	say "mihomo 已运行；Clash 面板（$(mihomo_ui_label "${ui_name:-$MIHOMO_UI_DEFAULT}")）：$panel_urls"
	say "API 地址：$api_urls（密码为安装时输入的 API 密码）"
	if [ "$PLATFORM" = "openwrt" ]; then
		say "服务日志：logread；服务脚本：$MIHOMO_INIT"
	else
		say "服务状态：systemctl status mihomo.service；日志：journalctl -u mihomo.service -f"
	fi
	say "切回其他内核：sh install.sh switch-singbox 或 switch-honk（或在主菜单选择“切换代理内核”）"
}

show_mihomo_status() {
	local a ui_name="" panel_urls="" api_urls=""
	[ -r "$MIHOMO_DIR/ui.name" ] && IFS= read -r ui_name < "$MIHOMO_DIR/ui.name" || true
	for a in $(lan_ip_list); do
		panel_urls="${panel_urls:+$panel_urls 、 }http://${a}:${MIHOMO_API_PORT}/ui/"
		api_urls="${api_urls:+$api_urls 、 }http://${a}:${MIHOMO_API_PORT}"
	done
	[ -n "$panel_urls" ] || { panel_urls="http://<路由器LAN IP>:${MIHOMO_API_PORT}/ui/"; api_urls="http://<路由器LAN IP>:${MIHOMO_API_PORT}"; }
	printf '\n  mihomo 状态：%s\n' "$(engine_status_label mihomo)"
	printf '  sing-box 状态：%s\n' "$(engine_status_label singbox)"
	printf '  honk 状态：%s\n' "$(engine_status_label honk)"
	if [ -f "$MIHOMO_CONFIG" ]; then
		printf '  配置文件：%s\n' "$MIHOMO_CONFIG"
	else
		printf '  配置文件：%s（尚未生成）\n' "$MIHOMO_CONFIG"
	fi
	printf '  面板（%s）：%s\n' "$(mihomo_ui_label "${ui_name:-$MIHOMO_UI_DEFAULT}")" "$panel_urls"
	printf '  API：%s\n' "$api_urls"
	printf '  提示：mihomo 与 sing-box / honk 互斥，只有启用/运行的那个引擎生效。\n'
}

show_singbox_status() {
	local a panel_urls="" api_urls="" ver=""
	if [ -x "$SB_BIN" ]; then
		ver=$("$SB_BIN" version 2>/dev/null | head -n 1 || true)
	fi
	for a in $(lan_ip_list); do
		panel_urls="${panel_urls:+$panel_urls 、 }http://${a}:9095/ui/"
		api_urls="${api_urls:+$api_urls 、 }http://${a}:9095"
	done
	[ -n "$panel_urls" ] || {
		panel_urls="http://<路由器LAN IP>:9095/ui/"
		api_urls="http://<路由器LAN IP>:9095"
	}
	printf '\n  sing-box 状态：%s\n' "$(engine_status_label singbox)"
	printf '  honk 状态：%s\n' "$(engine_status_label honk)"
	printf '  mihomo 状态：%s\n' "$(engine_status_label mihomo)"
	if [ -f "$SINGBOX_DIR/config.json" ]; then
		printf '  配置文件：%s\n' "$SINGBOX_DIR/config.json"
	else
		printf '  配置文件：%s（尚未生成）\n' "$SINGBOX_DIR/config.json"
	fi
	[ -n "$ver" ] && printf '  版本：%s\n' "$ver"
	printf '  Yacd 面板：%s\n' "$panel_urls"
	printf '  API：%s\n' "$api_urls"
	if [ "$PLATFORM" = "openwrt" ]; then
		printf '  LuCI：服务 → sing-box\n'
	else
		printf '  服务状态：systemctl status sing-box.service\n'
	fi
	printf '  提示：sing-box 与 honk / mihomo 互斥，只有启用/运行的那个引擎生效。\n'
}

clear_proxy_env_override() {
	unset PROXY_INSTALL_GITHUB_PROXY 2>/dev/null || true
	unset SINGBOX_INSTALL_GITHUB_PROXY 2>/dev/null || true
}

save_proxy_selection() {
	mkdir -p "$PROXY_STATE_DIR" || die "无法创建代理配置目录：$PROXY_STATE_DIR"
	chmod 0700 "$PROXY_STATE_DIR" || die "无法设置代理配置目录权限"
	local tmp="${PROXY_SELECTED_FILE}.tmp.$$"
	printf '%s\n' "$1" > "$tmp" || { rm -f "$tmp"; die "保存代理设置失败"; }
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置代理设置权限失败"; }
	mv -f "$tmp" "$PROXY_SELECTED_FILE" || { rm -f "$tmp"; die "写入代理设置失败"; }
}

manage_proxy() {
	# Interactive GitHub acceleration proxy picker. The chosen prefix is saved
	# and prepended to every GitHub download URL used by this installer.
	if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
		die "代理设置需要在交互终端运行：sh install.sh proxy"
	fi
	mkdir -p "$PROXY_STATE_DIR" || die "无法创建代理配置目录：$PROXY_STATE_DIR"
	chmod 0700 "$PROXY_STATE_DIR"
	if [ ! -f "$PROXY_CUSTOM_FILE" ] && [ -r "$LEGACY_PROXY_CUSTOM_FILE" ]; then
		# Migrate the custom proxy list from the earlier state directory.
		cp "$LEGACY_PROXY_CUSTOM_FILE" "$PROXY_CUSTOM_FILE" 2>/dev/null || true
	fi
	[ -f "$PROXY_CUSTOM_FILE" ] || : > "$PROXY_CUSTOM_FILE"
	chmod 0600 "$PROXY_CUSTOM_FILE"
	local list="/tmp/proxy-install-proxy-list.$$" choice custom selected i p mark=0
	for i in 1 2 3 4 5 6 7 8 9 10; do
		rm -f "$list"
		{
			printf '%s\n%s\n' "$PROXY_DEFAULT_1" "$PROXY_DEFAULT_2"
			while IFS= read -r p || [ -n "$p" ]; do
				[ -n "$p" ] || continue
				printf '%s\n' "$p"
			done < "$PROXY_CUSTOM_FILE"
		} | awk '!seen[$0]++' > "$list" || die "无法生成代理列表"
		chmod 0600 "$list"
		printf '\n\033[1;36m══════════════════════════════════════════════════════════════\033[0m\n' > /dev/tty
		printf '  \033[1;37mGitHub 加速代理\033[0m  ·  添加代理\n' > /dev/tty
		printf '\033[1;36m──────────────────────────────────────────────────────────────\033[0m\n' > /dev/tty
		if [ -n "$PROXY_PREFIX" ]; then
			printf '  当前生效：\033[1;32m%s\033[0m\n\n' "$PROXY_PREFIX" > /dev/tty
		else
			printf '  当前生效：\033[2m未选择（默认下载策略）\033[0m\n\n' > /dev/tty
		fi
		printf '  \033[1;36m可用代理\033[0m\n' > /dev/tty
		i=0
		while IFS= read -r p; do
			i=$((i + 1))
			if [ "$p" = "$PROXY_PREFIX" ]; then
				printf '    \033[1;32m%s) %s  ← 当前\033[0m\n' "$i" "$p" > /dev/tty
			else
				printf '    %s) %s\n' "$i" "$p" > /dev/tty
			fi
		done < "$list"
		printf '\n  \033[1;36m操作\033[0m\n' > /dev/tty
		printf '    \033[1;32ma\033[0m) 添加自定义代理地址\n' > /dev/tty
		printf '    \033[1;32mc\033[0m) 清除 / 不使用加速代理\n' > /dev/tty
		printf '    \033[1;32m0\033[0m) 返回主菜单（也可输入 q）\n' > /dev/tty
		printf '\n  \033[2m环境变量 PROXY_INSTALL_GITHUB_PROXY 可临时覆盖当前选择\033[0m\n' > /dev/tty
		printf '  请选择: ' > /dev/tty
		if ! read_choice; then
			printf '\n' > /dev/tty
			rm -f "$list"
			return 0
		fi
		choice="$CHOICE"
		case "$choice" in
			0|q|"")
				rm -f "$list"
				return 0 ;;
			a|A)
				printf '自定义代理前缀（例如 https://example.com/）: ' > /dev/tty
				custom=""
				IFS= read -r custom < /dev/tty || custom=""
				if [ -n "$custom" ]; then
					case "$custom" in
						http://*|https://*) ;;
						*) warn "代理地址必须以 http:// 或 https:// 开头"; continue ;;
					esac
					if printf '%s' "$custom" | grep -q '[[:space:]]'; then
						warn "代理地址不能包含空白字符"
						continue
					fi
					case "$custom" in
						*/) ;;
						*) custom="${custom}/" ;;
					esac
					if ! grep -Fxq "$custom" "$list"; then
						printf '%s\n' "$custom" >> "$PROXY_CUSTOM_FILE" || die "保存自定义代理失败"
					fi
					clear_proxy_env_override
					save_proxy_selection "$custom"
					PROXY_PREFIX="$custom"
					rm -f "$list"
					say "已选择 GitHub 加速代理：$PROXY_PREFIX"
					return 0
				fi
				;;
			c|C)
				clear_proxy_env_override
				rm -f "$PROXY_SELECTED_FILE" "$LEGACY_PROXY_SELECTED_FILE"
				PROXY_PREFIX=""
				rm -f "$list"
				say "已清除 GitHub 加速代理选择；之后的下载使用默认策略"
				return 0 ;;
			*[!0-9]*)
				warn "无效选择：$choice" ;;
			*)
				if [ "$choice" -ge 1 ] && [ "$choice" -le "$i" ]; then
					selected=$(sed -n "${choice}p" "$list")
					clear_proxy_env_override
					save_proxy_selection "$selected"
					PROXY_PREFIX="$selected"
					rm -f "$list"
					say "已选择 GitHub 加速代理：$PROXY_PREFIX（之后的下载立即生效）"
					return 0
				fi
				warn "无效选择：$choice" ;;
		esac
	done
	rm -f "$list"
	warn "输入次数过多，未修改代理设置"
	return 0
}

require_root() {
	[ "$(id -u 2>/dev/null || echo 1)" = "0" ] || die "必须用 root 在目标设备本地运行"
}

is_github_download_url() {
	case "$1" in
		https://github.com/*|https://api.github.com/*|https://codeload.github.com/*|\
		https://raw.githubusercontent.com/*|https://objects.githubusercontent.com/*|\
		https://release-assets.githubusercontent.com/*|https://gist.githubusercontent.com/*)
			return 0 ;;
	esac
	return 1
}

github_proxy_download_target() {
	# The two built-in accelerators proxy github.com but not codeload.github.com.
	# Rewrite source archives to GitHub's equivalent archive URL before
	# prepending the selected accelerator. Other GitHub URLs stay unchanged.
	case "$1" in
		https://codeload.github.com/*/tar.gz/*)
			local rest="${1#https://codeload.github.com/}"
			local repo="${rest%%/tar.gz/*}"
			local ref="${rest#*/tar.gz/}"
			if [ -n "$repo" ] && [ -n "$ref" ]; then
				printf 'https://github.com/%s/archive/%s.tar.gz' "$repo" "$ref"
				return 0
			fi ;;
	esac
	if is_github_download_url "$1"; then
		printf '%s' "$1"
		return 0
	fi
	return 1
}

check_platform() {
	if [ -r /etc/openwrt_release ]; then
		# shellcheck disable=SC1091
		. /etc/openwrt_release
		local rel="${DISTRIB_RELEASE:-}"
		case "$rel" in
			24.10.*|25.*) ;;
			*) die "OpenWrt 仅支持 24.10.x 与 25.x，当前：${DISTRIB_DESCRIPTION:-${rel:-未知}}" ;;
		esac
		PLATFORM="openwrt"
		PI_BIN="/usr/bin/pi"
		DISTRO_NAME="${DISTRIB_DESCRIPTION:-OpenWrt $rel}"
	elif [ -r /etc/os-release ]; then
		# shellcheck disable=SC1091
		. /etc/os-release
		case "${ID:-}" in
			debian|ubuntu)
				PLATFORM="debian"
				PI_BIN="/usr/local/bin/pi"
				DISTRO_NAME="${PRETTY_NAME:-${NAME:-$ID}}"
				command -v apt-get >/dev/null 2>&1 || die "检测到 Debian/Ubuntu 但未找到 apt-get"
				;;
			*) die "不支持的 Linux 发行版：${PRETTY_NAME:-${ID:-未知}}（支持 OpenWrt 24.10/25.x、Debian、Ubuntu）" ;;
		esac
	else
		die "无法识别系统：需要 OpenWrt 24.10/25.x、Debian 或 Ubuntu"
	fi
	local m
	m=$(uname -m 2>/dev/null || echo unknown)
	case "$m" in
		x86_64|amd64) ARCH="amd64" ;;
		aarch64|arm64) ARCH="arm64" ;;
		*) die "不支持的 CPU 架构：$m（仅支持 x86_64 和 aarch64）" ;;
	esac
	say "系统：${DISTRO_NAME}（${PLATFORM}）；架构：$m"
}

check_space() {
	local need_kb="$1" free_kb
	free_kb=$(df -Pk /root 2>/dev/null | awk 'NR==2 {print $4}' || true)
	case "$free_kb" in
		''|*[!0-9]*) warn "无法读取 /root 可用空间"; return 0 ;;
	esac
	if [ "$free_kb" -lt "$need_kb" ]; then
		die "/root 可用空间 ${free_kb}KB 不足，需要至少 ${need_kb}KB"
	fi
	say "/root 可用空间：${free_kb}KB"
}

check_route() {
	if ip route show default 2>/dev/null | grep -q '^default'; then
		return 0
	fi
	warn "当前没有默认路由；下载可能失败（已有本地缓存或离线模式除外）"
}

init_backup() {
	local ts
	ts=$(date +%Y%m%d-%H%M%S)
	BACKUP_DIR="$BACKUP_ROOT/${ts}-$$"
	rm -rf "$BACKUP_DIR"
	mkdir -p "$BACKUP_DIR/files" || die "无法创建备份目录"
	chmod 0700 "$BACKUP_ROOT" "$BACKUP_DIR" "$BACKUP_DIR/files"
	: > "$BACKUP_DIR/manifest"
}

snapshot_path() {
	# snapshot_path <absolute path> <backup basename>
	local src="$1" name="$2"
	if [ -e "$src" ] || [ -L "$src" ]; then
		cp -a "$src" "$BACKUP_DIR/files/$name" || die "备份失败：$src"
		printf 'present|%s|%s\n' "$src" "$name" >> "$BACKUP_DIR/manifest"
	else
		printf 'absent|%s|\n' "$src" >> "$BACKUP_DIR/manifest"
	fi
}

engine_enable_restore() {
	# Re-enable a previously enabled engine during rollback after files are restored.
	local eng="$1"
	case "$eng" in
		singbox)
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
				"$SB_INIT" enable >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1 && [ -f /etc/systemd/system/sing-box.service ]; then
				systemctl enable sing-box.service >/dev/null 2>&1 || true
			fi ;;
		honk)
			if [ "$PLATFORM" = "openwrt" ]; then
				if command -v uci >/dev/null 2>&1; then uci set honk.config.enabled=1 >/dev/null 2>&1 || true; uci commit honk >/dev/null 2>&1 || true; fi
				[ -x "$HONK_INIT" ] && "$HONK_INIT" enable >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1 && [ -f /lib/systemd/system/honk.service ]; then
				systemctl enable honk.service >/dev/null 2>&1 || true
			fi ;;
		mihomo)
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
				"$MIHOMO_INIT" enable >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1 && [ -f "$MIHOMO_SYSTEMD" ]; then
				systemctl enable mihomo.service >/dev/null 2>&1 || true
			fi ;;
	esac
}

engine_start_restore() {
	# Start a previously running engine during rollback after files are restored.
	local eng="$1"
	case "$eng" in
		singbox)
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
				"$SB_INIT" start >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl start sing-box.service >/dev/null 2>&1 || true
			fi ;;
		honk)
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
				"$HONK_INIT" start >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl start honk.service >/dev/null 2>&1 || true
			fi ;;
		mihomo)
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
				"$MIHOMO_INIT" start >/dev/null 2>&1 || true
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl start mihomo.service >/dev/null 2>&1 || true
			fi ;;
	esac
}

rollback_snapshot() {
	set +e
	local kind src name backup_kind="singbox"
	# Full-install and honk snapshots own a state.env and may need to stop the
	# new service before restoring the old binary/config. Yacd-only snapshots
	# never touch sing-box, so a failed UI update must keep the live service untouched.
	if [ -f "$BACKUP_DIR/state.env" ]; then
		backup_kind=$(sed -n 's/^BACKUP_KIND=//p' "$BACKUP_DIR/state.env" | head -n 1)
		[ -n "$backup_kind" ] || backup_kind="singbox"
		if [ "$backup_kind" = "honk" ]; then
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
				"$HONK_INIT" stop >/dev/null 2>&1
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl stop honk.service >/dev/null 2>&1
			fi
			if command -v pidof >/dev/null 2>&1 && pidof honk-core >/dev/null 2>&1; then
				local hpids
				hpids=$(pidof honk-core)
				kill $hpids >/dev/null 2>&1
				sleep 1
			fi
		elif [ "$backup_kind" = "mihomo" ]; then
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
				"$MIHOMO_INIT" stop >/dev/null 2>&1
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl stop mihomo.service >/dev/null 2>&1
			fi
			if command -v pidof >/dev/null 2>&1 && pidof mihomo >/dev/null 2>&1; then
				local mpids
				mpids=$(pidof mihomo)
				kill $mpids >/dev/null 2>&1
				sleep 1
			fi
		else
			if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
				"$SB_INIT" stop >/dev/null 2>&1
			elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
				systemctl stop sing-box.service >/dev/null 2>&1
			fi
			if command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; then
				local pids
				pids=$(pidof sing-box)
				# Only stop processes during rollback of the service we just installed.
				kill $pids >/dev/null 2>&1
				sleep 1
			fi
		fi
	fi
	while IFS='|' read -r kind src name; do
		[ -n "$src" ] || continue
		if [ "$kind" = "present" ] && [ -n "$name" ] && [ -e "$BACKUP_DIR/files/$name" ]; then
			rm -rf "$src"
			cp -a "$BACKUP_DIR/files/$name" "$src" || warn "恢复失败：$src"
		elif [ "$kind" = "absent" ]; then
			rm -rf "$src"
		fi
	done < "$BACKUP_DIR/manifest"
	if [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl daemon-reload >/dev/null 2>&1
	fi
	if [ -f "$BACKUP_DIR/state.env" ]; then
		# shellcheck disable=SC1091
		. "$BACKUP_DIR/state.env"
		if [ "$backup_kind" = "honk" ]; then
			# Restore sing-box first if this honk install stopped/disabled it.
			if [ "${SINGBOX_WAS_ENABLED:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
					"$SB_INIT" enable >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl enable sing-box.service >/dev/null 2>&1
				fi
			fi
			if [ "${SINGBOX_WAS_RUNNING:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
					"$SB_INIT" start >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl start sing-box.service >/dev/null 2>&1
				fi
			fi
			# Restore honk's own previously enabled/running state.
			if [ "${WAS_ENABLED:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
					if command -v uci >/dev/null 2>&1; then uci set honk.config.enabled=1 >/dev/null 2>&1; uci commit honk >/dev/null 2>&1; fi
					"$HONK_INIT" enable >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && [ -f /lib/systemd/system/honk.service ] && command -v systemctl >/dev/null 2>&1; then
					systemctl enable honk.service >/dev/null 2>&1
				fi
			else
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
					if command -v uci >/dev/null 2>&1; then uci set honk.config.enabled=0 >/dev/null 2>&1; uci commit honk >/dev/null 2>&1; fi
					"$HONK_INIT" disable >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && [ -f /lib/systemd/system/honk.service ] && command -v systemctl >/dev/null 2>&1; then
					systemctl disable honk.service >/dev/null 2>&1
				fi
			fi
			if [ "${WAS_RUNNING:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
					"$HONK_INIT" start >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl start honk.service >/dev/null 2>&1
				fi
			fi
			# Restore mihomo if this honk install stopped/disabled it.
			if [ "${MIHOMO_WAS_ENABLED:-0}" = 1 ]; then engine_enable_restore mihomo; fi
			if [ "${MIHOMO_WAS_RUNNING:-0}" = 1 ]; then engine_start_restore mihomo; fi
		elif [ "$backup_kind" = "mihomo" ]; then
			# Restore the other engines if this mihomo install stopped/disabled them.
			if [ "${SINGBOX_WAS_ENABLED:-0}" = 1 ]; then engine_enable_restore singbox; fi
			if [ "${SINGBOX_WAS_RUNNING:-0}" = 1 ]; then engine_start_restore singbox; fi
			if [ "${HONK_WAS_ENABLED:-0}" = 1 ]; then engine_enable_restore honk; fi
			if [ "${HONK_WAS_RUNNING:-0}" = 1 ]; then engine_start_restore honk; fi
			# Restore mihomo's own previously enabled/running state.
			if [ "${WAS_ENABLED:-0}" = 1 ]; then engine_enable_restore mihomo; fi
			if [ "${WAS_RUNNING:-0}" = 1 ]; then engine_start_restore mihomo; fi
		else
			if [ "${WAS_RUNNING:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
					"$SB_INIT" start >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl daemon-reload >/dev/null 2>&1
					systemctl start sing-box.service >/dev/null 2>&1
				fi
			fi
			# Restore honk if this sing-box install stopped/disabled it.
			if [ "${HONK_WAS_ENABLED:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
					"$HONK_INIT" enable >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl enable honk.service >/dev/null 2>&1
				fi
			fi
			if [ "${HONK_WAS_RUNNING:-0}" = 1 ]; then
				if [ "$PLATFORM" = "openwrt" ] && [ -x "$HONK_INIT" ]; then
					"$HONK_INIT" start >/dev/null 2>&1
				elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
					systemctl start honk.service >/dev/null 2>&1
				fi
			fi
			# Restore mihomo if this sing-box install stopped/disabled it.
			if [ "${MIHOMO_WAS_ENABLED:-0}" = 1 ]; then engine_enable_restore mihomo; fi
			if [ "${MIHOMO_WAS_RUNNING:-0}" = 1 ]; then engine_start_restore mihomo; fi
		fi
	fi
	return 0
}

ensure_dependencies_openwrt() {
	local missing="" pkg installed
	if command -v apk >/dev/null 2>&1; then
		for pkg in kmod-tun bash ca-bundle uclient-fetch jq luci-base rpcd uhttpd rpcd-mod-file; do
			if ! apk info -e "$pkg" >/dev/null 2>&1; then
				missing="$missing $pkg"
			fi
		done
		if [ -n "$missing" ]; then
			say "安装缺失依赖：$missing"
			# Intentionally word-split the package list.
			# shellcheck disable=SC2086
			apk add $missing || die "apk 安装依赖失败，请检查 OpenWrt 软件源/网络"
		else
			say "依赖包已齐备"
		fi
	elif command -v opkg >/dev/null 2>&1; then
		# OpenWrt/ImmortalWrt 24.10 still uses opkg.
		installed=$(opkg list-installed 2>/dev/null | awk '{print $1}')
		for pkg in kmod-tun bash ca-bundle uclient-fetch jq luci-base rpcd uhttpd rpcd-mod-file; do
			if ! printf '%s\n' "$installed" | grep -Fxq "$pkg"; then
				missing="$missing $pkg"
			fi
		done
		if [ -n "$missing" ]; then
			say "安装缺失依赖（opkg）：$missing"
			opkg update || die "opkg update 失败，请检查 OpenWrt 软件源/网络"
			# Intentionally word-split the package list.
			# shellcheck disable=SC2086
			opkg install $missing || die "opkg 安装依赖失败，请检查 OpenWrt 软件源/网络"
		else
			say "依赖包已齐备"
		fi
	else
		die "未找到 apk 或 opkg（需要 OpenWrt 24.10/25.x 的包管理器）"
	fi
	command -v uclient-fetch >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || command -v curl >/dev/null 2>&1 || die "没有可用的下载工具"
}

ensure_dependencies_debian() {
	command -v apt-get >/dev/null 2>&1 || die "未找到 apt-get"
	local missing="" pkg status
	for pkg in bash ca-certificates curl iproute2 nftables kmod procps cron tar gzip coreutils jq; do
		status=$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)
		case "$status" in
			*"install ok installed"*) ;;
			*) missing="$missing $pkg" ;;
		esac
	done
	if [ -n "$missing" ]; then
		say "安装缺失依赖（apt）：$missing"
		DEBIAN_FRONTEND=noninteractive apt-get update -qq || die "apt-get update 失败"
		# Intentionally word-split the package list.
		# shellcheck disable=SC2086
		DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $missing || die "apt-get 安装依赖失败"
	else
		say "依赖包已齐备"
	fi
	if [ ! -c /dev/net/tun ]; then
		if command -v modprobe >/dev/null 2>&1; then
			modprobe tun >/dev/null 2>&1 || warn "modprobe tun 失败，请确认内核提供 TUN"
		fi
	fi
	command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || die "没有可用的下载工具"
	command -v awk >/dev/null 2>&1 || die "未找到 awk（Debian/Ubuntu 通常由 mawk 或 gawk 提供）"
}

ensure_dependencies() {
	case "$PLATFORM" in
		openwrt) ensure_dependencies_openwrt ;;
		debian) ensure_dependencies_debian ;;
		*) die "未知平台：$PLATFORM" ;;
	esac
}

checksum_for_version() {
	case "$SINGBOX_VERSION:$ARCH" in
		1.14.6-reF1nd:arm64) echo "adb2bba70b9aed6050d4bb3c4f3852c65e551c81f225af1a58f88b180b366fda" ;;
		1.14.6-reF1nd:amd64) echo "ce4c39d48ae7780dab57891847e2a07f6a19d369fc35867f48d172c7755f08d8" ;;
		*)
			if [ -n "${SINGBOX_SHA256:-}" ]; then
				echo "$SINGBOX_SHA256"
			else
				warn "非默认版本 $SINGBOX_VERSION 没有内置校验和，请设置 SINGBOX_SHA256=<sha256>"
				echo ""
			fi ;;
	esac
}

download_binary() {
	local archive_name="sing-box-${SINGBOX_VERSION}-linux-${ARCH}-musl.tar.gz"
	local url="https://github.com/${RELEASE_REPO}/releases/download/v${SINGBOX_VERSION}/${archive_name}"
	local archive="$WORK_DIR/$archive_name" expected actual
	expected=$(checksum_for_version)
	[ -n "$expected" ] || die "缺少 ${SINGBOX_VERSION} 的 SHA256，未下载"
	say "下载 sing-box ${SINGBOX_VERSION}（${ARCH} musl）"
	fetch_with_mirror "$url" "$archive" "sing-box " || die "sing-box 下载失败：$url"
	actual=$(sha256sum "$archive" | awk '{print $1}')
	[ "$actual" = "$expected" ] || die "SHA256 校验失败：期望 $expected，实际 $actual"
	say "SHA256 校验通过：$actual"
	local list="$WORK_DIR/archive.list"
	tar -tzf "$archive" > "$list" || die "无法读取二进制归档"
	if grep -Eq '(^/|(^|/)\.\.($|/))' "$list"; then die "归档包含不安全路径"; fi
	mkdir -p "$WORK_DIR/new-binary"
	tar -xzf "$archive" -C "$WORK_DIR/new-binary" || die "解压二进制归档失败"
	local extracted_bin
	extracted_bin=$(find "$WORK_DIR/new-binary" -type f -name sing-box | head -n 1 || true)
	[ -n "$extracted_bin" ] && [ -f "$extracted_bin" ] || die "归档中没有 sing-box 可执行文件"
	if [ "$extracted_bin" != "$WORK_DIR/new-binary/sing-box" ]; then
		cp "$extracted_bin" "$WORK_DIR/new-binary/sing-box" || die "准备 sing-box 可执行文件失败"
	fi
	chmod 0755 "$WORK_DIR/new-binary/sing-box"
	if ! "$WORK_DIR/new-binary/sing-box" version 2>/dev/null | grep -Fq "sing-box version ${SINGBOX_VERSION}"; then
		die "解压后的二进制版本不匹配或无法运行"
	fi
}

checksum_for_mihomo_version() {
	case "$MIHOMO_VERSION:$ARCH" in
		1.19.36:amd64) echo "fd5dffb1d8b3a9428fc63b42dc31c7620165cb46a76e0fe313eb1d41ef4d0f69" ;;
		1.19.36:arm64) echo "8ded8c0519e8c10cecdc0e41f1317e798c47947f7337c91a562600ab3ce60925" ;;
		*)
			if [ -n "${MIHOMO_SHA256:-}" ]; then
				echo "$MIHOMO_SHA256"
			else
				warn "非默认版本 $MIHOMO_VERSION 没有内置校验和，请设置 MIHOMO_SHA256=<sha256>"
				echo ""
			fi ;;
	esac
}

download_mihomo_binary() {
	local asset archive url expected actual
	if [ "$ARCH" = "amd64" ]; then
		asset="mihomo-linux-amd64-compatible-v${MIHOMO_VERSION}.gz"
	else
		asset="mihomo-linux-arm64-v${MIHOMO_VERSION}.gz"
	fi
	url="https://github.com/${MIHOMO_RELEASE_REPO}/releases/download/v${MIHOMO_VERSION}/${asset}"
	archive="$WORK_DIR/$asset"
	expected=$(checksum_for_mihomo_version)
	[ -n "$expected" ] || die "缺少 ${MIHOMO_VERSION} 的 SHA256，未下载"
	say "下载 mihomo ${MIHOMO_VERSION}（${ARCH}）"
	fetch_with_mirror "$url" "$archive" "mihomo " || die "mihomo 下载失败：$url"
	actual=$(sha256sum "$archive" | awk '{print $1}')
	[ "$actual" = "$expected" ] || die "SHA256 校验失败：期望 $expected，实际 $actual"
	say "SHA256 校验通过：$actual"
	mkdir -p "$WORK_DIR/new-binary" || die "无法创建临时目录"
	if ! gzip -dc "$archive" > "$WORK_DIR/new-binary/mihomo"; then die "解压 mihomo 失败"; fi
	chmod 0755 "$WORK_DIR/new-binary/mihomo"
	if ! "$WORK_DIR/new-binary/mihomo" -v 2>/dev/null | grep -Fq "v${MIHOMO_VERSION}"; then
		die "解压后的 mihomo 二进制版本不匹配或无法运行"
	fi
}

prompt_for_mihomo_secret() {
	API_SECRET="${PROXY_INSTALL_MIHOMO_SECRET:-${PROXY_INSTALL_API_SECRET:-}}"
	local attempts=0
	if [ -n "$API_SECRET" ]; then
		return 0
	fi
	if ! tty_available; then
		die "mihomo 全新安装需要 API 密码：交互运行会提示输入，非交互请设置 PROXY_INSTALL_MIHOMO_SECRET（任意非空值）"
	fi
	while [ "$attempts" -lt 3 ]; do
		attempts=$((attempts + 1))
		printf '\n[proxy-install] mihomo 全新安装：请设置 API 密码（Clash 面板登录用，任意非空字符，输入会显示以便核对）\n' > /dev/tty
		printf 'API 密码: ' > /dev/tty
		API_SECRET=""
		IFS= read -r API_SECRET < /dev/tty || API_SECRET=""
		if [ -n "$API_SECRET" ]; then
			return 0
		fi
		API_SECRET=""
		warn "API 密码不能为空，请重试"
	done
	die "未设置非空 API 密码，mihomo 安装已中止"
}

prompt_for_mihomo_subscription() {
	local outfile="$1" url="" attempts=0
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-${OP_SINGBOX_SUBSCRIPTION_URL:-}}}"
	if [ -n "$url" ]; then
		honk_subscription_url_ok "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白或单引号）"
		printf '%s\n' "$url" > "$outfile" || die "写入订阅地址临时文件失败"
		chmod 0600 "$outfile" 2>/dev/null || true
		return 0
	fi
	if ! tty_available; then
		die "mihomo 首次安装需要订阅地址：交互运行会提示输入，非交互请设置 PROXY_INSTALL_SUBSCRIPTION_URL"
	fi
	while [ "$attempts" -lt 3 ]; do
		attempts=$((attempts + 1))
		printf '\n[proxy-install] mihomo 首次配置：请输入节点订阅 URL（写入 /etc/mihomo/config.yaml，输入会显示以便核对）\n' > /dev/tty
		printf '订阅 URL: ' > /dev/tty
		url=""
		IFS= read -r url < /dev/tty || url=""
		if honk_subscription_url_ok "$url"; then
			printf '%s\n' "$url" > "$outfile" || die "写入订阅地址临时文件失败"
			chmod 0600 "$outfile" 2>/dev/null || true
			return 0
		fi
		warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白或单引号），请重试"
	done
	die "未输入有效的订阅 URL，mihomo 安装已中止"
}

choose_mihomo_ui() {
	local current=""
	if [ -r "$MIHOMO_DIR/ui.name" ]; then IFS= read -r current < "$MIHOMO_DIR/ui.name" || true; fi
	if [ -n "${PROXY_INSTALL_MIHOMO_UI:-}" ]; then
		case "$PROXY_INSTALL_MIHOMO_UI" in
			metacubexd|yacd|zashboard) MIHOMO_UI="$PROXY_INSTALL_MIHOMO_UI"; return 0 ;;
			*) die "PROXY_INSTALL_MIHOMO_UI 无效：$PROXY_INSTALL_MIHOMO_UI（可选 metacubexd、yacd、zashboard）" ;;
		esac
	fi
	if ! tty_available; then
		MIHOMO_UI="${current:-$MIHOMO_UI_DEFAULT}"
		return 0
	fi
	printf '\n\033[1;36m══════════════════════════════════════════════════════════════\033[0m\n' > /dev/tty
	printf '  \033[1;37mmihomo\033[0m  ·  选择 Clash 面板\n' > /dev/tty
	printf '\033[1;36m──────────────────────────────────────────────────────────────\033[0m\n' > /dev/tty
	printf '   \033[1;32m1\033[0m) MetaCubeXD  \033[2mMetaCubeX 官方面板（GitHub 星标最多）\033[0m\n' > /dev/tty
	printf '   \033[1;32m2\033[0m) Yacd        \033[2m经典 Clash 面板\033[0m\n' > /dev/tty
	printf '   \033[1;32m3\033[0m) Zashboard   \033[2m现代化面板\033[0m\n' > /dev/tty
	printf '   当前/默认：%s\n' "$(mihomo_ui_label "${current:-$MIHOMO_UI_DEFAULT}")" > /dev/tty
	printf '\n  请选择 [1-3]（回车使用默认）: ' > /dev/tty
	if ! read_choice; then
		printf '\n' > /dev/tty
		MIHOMO_UI="${current:-$MIHOMO_UI_DEFAULT}"
		return 0
	fi
	case "$CHOICE" in
		""|1|metacubexd) MIHOMO_UI="metacubexd" ;;
		2|yacd) MIHOMO_UI="yacd" ;;
		3|zashboard) MIHOMO_UI="zashboard" ;;
		q) MIHOMO_UI="${current:-$MIHOMO_UI_DEFAULT}" ;;
		*) warn "无效选择：$CHOICE，使用默认面板 $(mihomo_ui_label "${current:-$MIHOMO_UI_DEFAULT}")"; MIHOMO_UI="${current:-$MIHOMO_UI_DEFAULT}" ;;
	esac
	return 0
}

install_mihomo_ui() {
	local name="$1" src="" stage="$MIHOMO_DIR/.ui-new.$$" old="$MIHOMO_DIR/ui"
	case "$name" in
		metacubexd) src="$ASSET_DIR/ui-base/metacubexd" ;;
		yacd) src="$ASSET_DIR/ui-base" ;;
		zashboard) src="$ASSET_DIR/ui-zashboard" ;;
		*) die "未知 mihomo 面板：$name" ;;
	esac
	[ -f "$src/index.html" ] || die "缺少面板资源：$src/index.html"
	rm -rf "$stage"
	mkdir -p "$stage" || die "无法创建面板暂存目录"
	cp -a "$src/." "$stage/" || die "复制面板资源失败：$name"
	if [ "$name" = "yacd" ]; then
		# assets/ui-base 同时收纳了 metacubexd 子目录，Yacd 面板不需要它。
		rm -rf "$stage/metacubexd"
	fi
	[ -f "$stage/index.html" ] || die "面板资源不完整：$name"
	if [ "$name" = "yacd" ]; then
		inject_mihomo_yacd "$stage"
	fi
	mkdir -p "$MIHOMO_DIR" || die "无法创建 $MIHOMO_DIR"
	rm -rf "$old"
	mv "$stage" "$old" || die "切换面板资源失败"
	printf '%s\n' "$name" > "$MIHOMO_DIR/ui.name.tmp.$$" || die "写入面板选择失败"
	chmod 0644 "$MIHOMO_DIR/ui.name.tmp.$$"
	mv -f "$MIHOMO_DIR/ui.name.tmp.$$" "$MIHOMO_DIR/ui.name" || die "保存面板选择失败"
	say "已安装 mihomo 面板：$(mihomo_ui_label "$name")（$MIHOMO_DIR/ui）"
}

prepare_mihomo_config() {
	local sub_url="" secret_esc="" tmp tpl="$SCRIPT_DIR/config/mihomo.example.yaml"
	if [ -f "$MIHOMO_CONFIG" ]; then
		if [ "${PROXY_INSTALL_MIHOMO_REPLACE_CONFIG:-0}" = "1" ]; then
			say "PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1：备份后将用标准模板重建 $MIHOMO_CONFIG"
		else
			say "检测到现有 mihomo 配置，保留不覆盖：$MIHOMO_CONFIG（如需按标准模板重建请设置 PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1）"
			return 0
		fi
	fi
	[ -f "$tpl" ] || die "缺少 mihomo 配置模板：$tpl"
	prompt_for_mihomo_secret
	prompt_for_mihomo_subscription "$WORK_DIR/mihomo-subscription-url"
	sub_url=$(cat "$WORK_DIR/mihomo-subscription-url" 2>/dev/null || true)
	rm -f "$WORK_DIR/mihomo-subscription-url"
	[ -n "$sub_url" ] || die "未获取到有效的订阅 URL"
	secret_esc=$(printf '%s' "$API_SECRET" | sed 's/\\/\\\\/g; s/"/\\"/g')
	API_SECRET=""
	local sub_esc geo_prefix
	sub_esc=$(printf '%s' "$sub_url" | sed 's/\\/\\\\/g; s/"/\\"/g')
	geo_prefix="${PROXY_PREFIX:-https://gh-proxy.com/}"
	mkdir -p "$MIHOMO_DIR" || die "无法创建 $MIHOMO_DIR"
	tmp="${MIHOMO_CONFIG}.proxy-install.$$"
	SUB_URL="$sub_esc" MI_SECRET="$secret_esc" MI_PORT="$MIHOMO_API_PORT" GEO_PROXY="$geo_prefix" awk '
		function repl(s, key, val,   out, i) {
			out = ""
			while ((i = index(s, key)) > 0) {
				out = out substr(s, 1, i - 1) val
				s = substr(s, i + length(key))
			}
			return out s
		}
		{
			line = $0
			line = repl(line, "__SUBSCRIPTION_URL__", ENVIRON["SUB_URL"])
			line = repl(line, "__MIHOMO_SECRET__", ENVIRON["MI_SECRET"])
			line = repl(line, "__MIHOMO_API_PORT__", ENVIRON["MI_PORT"])
			line = repl(line, "__GEO_PROXY__", ENVIRON["GEO_PROXY"])
			print line
		}
	' "$tpl" > "$tmp" || { rm -f "$tmp"; die "生成 mihomo 配置失败"; }
	if grep -q '__[A-Z_]*__' "$tmp"; then
		rm -f "$tmp"
		die "mihomo 配置模板占位符未完全替换"
	fi
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置 mihomo 配置权限失败"; }
	mv -f "$tmp" "$MIHOMO_CONFIG" || { rm -f "$tmp"; die "写入 mihomo 配置失败"; }
	say "已生成 mihomo 标准配置：$MIHOMO_CONFIG（订阅：sub；URL 不写入脚本日志）"
}

import_mihomo_config_package() {
	local src="$1" tmp="$WORK_DIR/import-mihomo-config"
	mkdir -p "$tmp" || die "无法创建临时配置目录"
	if [ -d "$src" ]; then
		cp -a "$src/." "$tmp/" || die "复制 mihomo 配置目录失败：$src"
	elif [ -f "$src" ]; then
		local list="$WORK_DIR/mihomo-config.list"
		tar -tzf "$src" > "$list" || die "无法读取 mihomo 配置包：$src"
		if grep -Eq '(^/|(^|/)\.\.($|/))' "$list"; then die "mihomo 配置包包含不安全路径"; fi
		tar -xzf "$src" -C "$tmp" || die "解压 mihomo 配置包失败：$src"
	else
		die "配置包不存在：$src"
	fi
	if [ -f "$tmp/mihomo/config.yaml" ] && [ ! -f "$tmp/config.yaml" ]; then tmp="$tmp/mihomo"; fi
	[ -f "$tmp/config.yaml" ] || die "配置包内未找到 config.yaml"
	mkdir -p "$MIHOMO_DIR" || die "无法创建 $MIHOMO_DIR"
	cp -a "$tmp/." "$MIHOMO_DIR/" || die "导入 mihomo 配置失败"
	say "已导入 mihomo 配置包：$src"
}

install_mihomo_files() {
	install_file "$WORK_DIR/new-binary/mihomo" "$MIHOMO_BIN" 0755
	install_file "$ASSET_DIR/rules/proxy-install-mihomo-update-rules" "$MIHOMO_RULES_UPDATER" 0755
	if [ "$PLATFORM" = "openwrt" ]; then
		install_file "$ASSET_DIR/init/mihomo.init" "$MIHOMO_INIT" 0755
		# LuCI management page + constrained backend helper.
		install_file "$ASSET_DIR/luci/mihomo/main.js" "$MIHOMO_LUCI_BASE/main.js" 0644
		install_file "$ASSET_DIR/luci/mihomo-ctl" "$MIHOMO_LUCI_CTL" 0755
		install_file "$ASSET_DIR/luci/luci-app-mihomo.menu.json" "$MIHOMO_LUCI_MENU" 0644
		install_file "$ASSET_DIR/luci/luci-app-mihomo.acl.json" "$MIHOMO_LUCI_ACL" 0644
	elif [ "$PLATFORM" = "debian" ]; then
		install_file "$ASSET_DIR/systemd/mihomo.service" "$MIHOMO_SYSTEMD" 0644
		install_file "$ASSET_DIR/systemd/mihomo-wait-wan" "$MIHOMO_WAIT_WAN" 0755
	else
		die "未知平台：$PLATFORM"
	fi
	install_file "$ASSET_DIR/sysctl/99-singbox.conf" "/etc/sysctl.d/99-singbox.conf" 0644
	if command -v sysctl >/dev/null 2>&1; then
		sysctl -p /etc/sysctl.d/99-singbox.conf >/dev/null 2>&1 || warn "sysctl 设置应用返回非零（当前内核可能已设置）"
	fi
}

verify_mihomo_panel() {
	[ -n "${WORK_DIR:-}" ] || return 1
	fetch_file "http://127.0.0.1:${MIHOMO_API_PORT}/ui/" "$WORK_DIR/mihomo-ui-check.html" 5
}

wait_for_mihomo_panel() {
	local n=0
	while [ "$n" -lt 30 ]; do
		if verify_mihomo_panel; then return 0; fi
		sleep 1
		n=$((n + 1))
	done
	return 1
}

install_file() {
	# install_file <source> <destination> <mode>
	local src="$1" dest="$2" mode="$3" tmp
	mkdir -p "$(dirname "$dest")" || die "无法创建目录：$(dirname "$dest")"
	tmp="${dest}.proxy-install.$$"
	cp "$src" "$tmp" || die "写入失败：$dest"
	chmod "$mode" "$tmp" || die "设置权限失败：$dest"
	mv -f "$tmp" "$dest" || die "替换失败：$dest"
}

install_pi_wrapper() {
	# Write the `pi` shortcut pointing at the installed installer copy.
	local tmp
	[ -n "$PI_BIN" ] || return 0
	mkdir -p "$(dirname "$PI_BIN")" || die "无法创建 $(dirname "$PI_BIN")"
	tmp="${PI_BIN}.proxy-install.$$"
	{
		printf '#!/bin/sh\n'
		printf '# proxy-install interactive launcher: type pi to open the menu.\n'
		printf 'case "${1:-}" in\n'
		printf '  update) shift; exec sh '\''%s'\'' update-script "$@" ;;\n' "$PI_LAUNCHER_SCRIPT"
		printf '  -c) shift; exec sh '\''%s'\'' update-config "$@" ;;\n' "$PI_LAUNCHER_SCRIPT"
		printf '  -s) shift; exec sh '\''%s'\'' update-subscription "$@" ;;\n' "$PI_LAUNCHER_SCRIPT"
		printf 'esac\n'
		printf "exec sh '%s' \"\$@\"\n" "$PI_LAUNCHER_SCRIPT"
	} > "$tmp" || { rm -f "$tmp"; die "写入 pi 快捷命令失败"; }
	chmod 0755 "$tmp" || { rm -f "$tmp"; die "设置 pi 快捷命令权限失败"; }
	mv -f "$tmp" "$PI_BIN" || { rm -f "$tmp"; die "替换 pi 快捷命令失败"; }
	say "已安装快捷命令：在终端输入 pi 直接打开 proxy-install 交互菜单（$PI_BIN）"
}

install_pi_launcher() {
	# Install the `pi` shortcut and persist this installer as the copy pi runs.
	# Only install.sh is persisted; when the local assets/ directory is absent,
	# the install.sh bootstrap step downloads the current repo tarball on demand.
	[ -n "$PI_BIN" ] || return 0
	[ -f "$SCRIPT_DIR/install.sh" ] || { warn "未找到 install.sh，跳过 pi 快捷命令安装"; return 0; }
	install_file "$SCRIPT_DIR/install.sh" "$PI_LAUNCHER_SCRIPT" 0755
	install_pi_wrapper
}

import_config_package() {
	local src="$1" tmp="$WORK_DIR/import-config"
	mkdir -p "$tmp"
	if [ -d "$src" ]; then
		cp -a "$src/." "$tmp/" || die "复制配置目录失败：$src"
	elif [ -f "$src" ]; then
		local list="$WORK_DIR/config-archive.list"
		tar -tzf "$src" > "$list" || die "无法读取配置包：$src"
		if grep -Eq '(^/|(^|/)\.\.($|/))' "$list"; then die "配置包包含不安全路径"; fi
		tar -xzf "$src" -C "$tmp" || die "解压配置包失败：$src"
	else
		die "配置包不存在：$src"
	fi
	if [ -f "$tmp/singbox/config.json" ] && [ ! -f "$tmp/config.json" ]; then
		tmp="$tmp/singbox"
	fi
	[ -f "$tmp/config.json" ] || die "配置包内未找到 config.json"
	mkdir -p "$SINGBOX_DIR"
	cp -a "$tmp/." "$SINGBOX_DIR/" || die "导入私有配置失败"
	say "已导入私有配置包：$src"
}

create_starter_config() {
	# Create a provider-free starter config using the operator-supplied API
	# secret (the same value for the management API and Clash/Yacd API).
	local dest="$1" secret="$2" tmp="${1}.proxy-install.$$"
	jq --arg secret "$secret" '
		.services = ((.services // []) | map(if .type == "api" then .secret = $secret else . end))
		| .experimental.clash_api.secret = $secret
	' "$SCRIPT_DIR/config/config.example.json" > "$tmp" || { rm -f "$tmp"; die "生成初始 config.json 失败（jq）"; }
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置初始配置权限失败"; }
	mv -f "$tmp" "$dest" || { rm -f "$tmp"; die "写入初始 config.json 失败"; }
	say "已生成初始 config.json（providers 为空，API secret 已设置为安装时输入值）"
}

import_subscription_url() {
	# import_subscription_url <config.json> <subscription-url>
	# Never echo the URL. Add provider "sub" to every empty providers array.
	local cfg="$1" url="$2" tmp="${1}.proxy-install-sub.$$"
	case "$url" in
		http://*|https://*) ;;
		*) return 1 ;;
	esac
	if printf '%s' "$url" | grep -q '[[:space:]]'; then return 1; fi
	jq --arg url "$url" '
		.providers = [{
			type: "remote",
			tag: "sub",
			url: $url,
			path: "/etc/singbox/sub.json",
			update_interval: "6h",
			health_check: {
				enabled: true,
				url: "https://www.gstatic.com/generate_204",
				interval: "10m",
				timeout: "3s"
			}
		}]
		| .outbounds |= map(if (.providers | type) == "array" then .providers = ["sub"] else . end)
	' "$cfg" > "$tmp" || { rm -f "$tmp"; die "写入订阅到 config.json 失败（jq）"; }
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置配置权限失败"; }
	mv -f "$tmp" "$cfg" || { rm -f "$tmp"; die "替换 config.json 失败"; }
	say "订阅已写入 provider “sub”；URL 不在终端回显或日志中打印"
}

prompt_for_api_secret() {
	API_SECRET="${PROXY_INSTALL_API_SECRET:-${SINGBOX_INSTALL_API_SECRET:-${OP_SINGBOX_API_SECRET:-}}}"
	local attempts=0
	if [ -n "$API_SECRET" ]; then
		return 0
	fi
	if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
		die "全新安装需要 API secret：交互运行会提示输入，非交互请设置 PROXY_INSTALL_API_SECRET（任意非空值）"
	fi
	while [ "$attempts" -lt 3 ]; do
		attempts=$((attempts + 1))
		printf '\n[proxy-install] 全新安装：请设置 API secret（9090/9095 API 共用，任意非空字符，输入会显示以便核对）\n' > /dev/tty
		printf 'API secret: ' > /dev/tty
		API_SECRET=""
		IFS= read -r API_SECRET < /dev/tty || API_SECRET=""
		if [ -n "$API_SECRET" ]; then
			return 0
		fi
		API_SECRET=""
		warn "API secret 不能为空，请重试"
	done
	die "未设置非空 API secret，安装已中止"
}

prompt_for_subscription() {
	local cfg="$1" url="" attempts=0
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-${OP_SINGBOX_SUBSCRIPTION_URL:-}}}"
	if [ -n "$url" ]; then
		valid_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（http/https，且不含空白）"
		probe_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 预检失败：下载超时、HTTP 错误或未返回有效节点列表"
		import_subscription_url "$cfg" "$url" || die "写入订阅配置失败"
		return 0
	fi
	if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
		die "Debian/Ubuntu 全新安装需要订阅地址：交互运行会提示输入，非交互请设置 PROXY_INSTALL_SUBSCRIPTION_URL，或改用 --config 导入完整配置"
	fi
	while [ "$attempts" -lt 3 ]; do
		attempts=$((attempts + 1))
		printf '\n[proxy-install] Debian/Ubuntu 全新安装：请输入 sing-box 订阅 URL（必填，输入会显示以便核对）\n' > /dev/tty
		printf '订阅 URL: ' > /dev/tty
		url=""
		IFS= read -r url < /dev/tty || url=""
		if [ -z "$url" ]; then
			warn "Debian/Ubuntu 全新安装必须输入订阅 URL，请重试"
			continue
		fi
		if valid_subscription_url "$url" && probe_subscription_url "$url" && import_subscription_url "$cfg" "$url"; then
			return 0
		fi
		warn "订阅 URL 格式无效、下载失败或未返回有效节点列表，请检查后重试"
	done
	die "未输入有效的订阅 URL，安装已中止"
}

ensure_providers_first() {
	# Keep the operator-facing provider list at the very top of config.json.
	# JSON object order has no semantic effect; this only rewrites key order.
	local cfg="$1" first tmp
	[ -f "$cfg" ] || return 0
	jq -e 'type == "object" and has("providers")' "$cfg" >/dev/null 2>&1 || return 0
	first=$(jq -r 'keys_unsorted[0]' "$cfg" 2>/dev/null || true)
	if [ "$first" = "providers" ]; then return 0; fi
	tmp="${cfg}.providers-first.$$"
	jq '{providers: .providers} + del(.providers)' "$cfg" > "$tmp" || { rm -f "$tmp"; die "调整 providers 字段顺序失败"; }
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置配置权限失败"; }
	mv -f "$tmp" "$cfg" || { rm -f "$tmp"; die "保存 providers 字段顺序失败"; }
	say "配置字段顺序已调整：providers 置顶（配置内容与行为不变）"
}

valid_subscription_url() {
	case "$1" in
		http://?*|https://?*) ;;
		*) return 1 ;;
	esac
	if printf '%s' "$1" | grep -q '[[:space:]]'; then return 1; fi
	return 0
}

probe_subscription_url() {
	# Fetch the provider document into the root-only work directory and require a real node list.
	# A syntactically valid config is not enough: sing-box aborts startup when a
	# remote provider returns HTTP 500 or an error object instead of nodes.
	local url="$1" out="${WORK_DIR}/subscription-probe.json"
	[ -n "${WORK_DIR:-}" ] || return 1
	fetch_file "$url" "$out" 60 || return 1
	jq -e '
		if type == "array" then length > 0
		else
			((.outbounds? | type) == "array" and (.outbounds | length) > 0)
			or ((.endpoints? | type) == "array" and (.endpoints | length) > 0)
		end
	' "$out" >/dev/null 2>&1
}

provider_tag_available() {
	local cfg="$1" tag="$2"
	printf '%s' "$tag" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9_.-]{0,31}$' || return 1
	jq -e --arg tag "$tag" '
		(([.providers[]?.tag] | index($tag)) == null)
		and (([.outbounds[]?.tag] | index($tag)) == null)
	' "$cfg" >/dev/null 2>&1 || return 1
	[ ! -e "$SINGBOX_DIR/$tag.json" ]
}

build_add_subscription_candidate() {
	# build_add_subscription_candidate <config> <tag> <url> <candidate>
	local cfg="$1" tag="$2" url="$3" out="$4"
	jq --arg tag "$tag" --arg url "$url" --arg path "$SINGBOX_DIR/$tag.json" '
		.providers = ((.providers // []) + [{
			type: "remote",
			tag: $tag,
			url: $url,
			path: $path,
			update_interval: "6h",
			health_check: {
				enabled: true,
				url: "https://www.gstatic.com/generate_204",
				interval: "10m",
				timeout: "3s"
			}
		}])
		| .outbounds = ((.outbounds // []) | map(
			if (.providers | type) == "array" and ((.providers | index($tag)) == null)
			then .providers += [$tag] else . end
		))
		| .providers as $p | {providers: $p} + del(.providers)
	' "$cfg" > "$out" || die "生成添加订阅候选配置失败（jq）"
}

build_delete_subscription_candidate() {
	# build_delete_subscription_candidate <config> <tag> <candidate>
	local cfg="$1" tag="$2" out="$3"
	jq --arg tag "$tag" '
		.providers = ((.providers // []) | map(select(.tag != $tag)))
		| .outbounds = ((.outbounds // []) | map(
			if (.providers | type) == "array" then .providers = (.providers - [$tag]) else . end
		))
		| .providers as $p | {providers: $p} + del(.providers)
	' "$cfg" > "$out" || die "生成删除订阅候选配置失败（jq）"
}

apply_subscription_candidate() {
	# Validate with the installed sing-box, then atomically replace config.json.
	local candidate="$1" cfg="$SINGBOX_DIR/config.json" tmp="${SINGBOX_DIR}/config.json.subscription-new.$$"
	[ -f "$candidate" ] || die "候选配置不存在"
	"$SB_BIN" check -c "$candidate" > "$WORK_DIR/subscription-check.log" 2>&1 || {
		cat "$WORK_DIR/subscription-check.log" >&2
		die "候选配置未通过 sing-box check，原配置未替换"
	}
	cp "$candidate" "$tmp" || { rm -f "$tmp"; die "写入候选配置失败"; }
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置配置权限失败"; }
	mv -f "$tmp" "$cfg" || { rm -f "$tmp"; die "替换 config.json 失败"; }
	say "配置校验通过并已原子保存"
}

reload_singbox_stable() {
	# Trigger reload and require the process to stay alive for several
	# consecutive samples. Provider fetch failures happen asynchronously after
	# HUP, so a successful reload command alone is not enough.
	local reload_ok=0 pids n=0 stable=0
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
		"$SB_INIT" reload >/dev/null 2>&1 && reload_ok=1
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl reload sing-box.service >/dev/null 2>&1 && reload_ok=1
	fi
	if [ "$reload_ok" = 0 ]; then
		pids=$(pidof sing-box 2>/dev/null || true)
		[ -n "$pids" ] && kill -HUP $pids >/dev/null 2>&1 && reload_ok=1
	fi
	[ "$reload_ok" = 1 ] || return 1
	while [ "$n" -lt 16 ]; do
		sleep 1
		n=$((n + 1))
		if pidof sing-box >/dev/null 2>&1; then
			stable=$((stable + 1))
		else
			stable=0
		fi
		if [ "$stable" -ge 4 ]; then return 0; fi
	done
	return 1
}

recover_failed_subscription_change() {
	# Called while rollback is still armed after sing-box rejected a candidate
	# at runtime. Restore config.json from this operation's backup, then start
	# the previous working configuration again.
	local n=0 stable=0
	ROLLBACK_ARMED=0
	warn "sing-box 热加载后未保持运行，正在恢复原配置..."
	rollback_snapshot >/dev/null 2>&1 || warn "恢复备份时出现错误，请检查 $BACKUP_DIR"
	if [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl reset-failed sing-box.service >/dev/null 2>&1 || true
		systemctl restart sing-box.service >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
		"$SB_INIT" restart >/dev/null 2>&1 || true
	fi
	while [ "$n" -lt 15 ]; do
		sleep 1
		n=$((n + 1))
		if pidof sing-box >/dev/null 2>&1; then stable=$((stable + 1)); else stable=0; fi
		[ "$stable" -ge 2 ] && break
	done
	if [ "$stable" -ge 2 ]; then
		say "已恢复原配置，sing-box 正在运行"
	else
		warn "原配置已恢复，但 sing-box 未恢复运行；请检查服务日志"
	fi
}

reload_mihomo_stable() {
	local reload_ok=0 pids n=0 stable=0
	if [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
		"$MIHOMO_INIT" reload >/dev/null 2>&1 && reload_ok=1
	elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl reload mihomo.service >/dev/null 2>&1 && reload_ok=1
	fi
	if [ "$reload_ok" = 0 ]; then
		pids=$(pidof mihomo 2>/dev/null || true)
		[ -n "$pids" ] && kill -HUP $pids >/dev/null 2>&1 && reload_ok=1
	fi
	[ "$reload_ok" = 1 ] || return 1
	while [ "$n" -lt 16 ]; do
		sleep 1
		n=$((n + 1))
		if pidof mihomo >/dev/null 2>&1; then
			stable=$((stable + 1))
		else
			stable=0
		fi
		if [ "$stable" -ge 4 ]; then return 0; fi
	done
	return 1
}

recover_failed_mihomo_change() {
	local n=0 stable=0
	ROLLBACK_ARMED=0
	warn "mihomo 热加载后未保持运行，正在恢复原配置..."
	rollback_snapshot >/dev/null 2>&1 || warn "恢复备份时出现错误，请检查 $BACKUP_DIR"
	if [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
		systemctl reset-failed mihomo.service >/dev/null 2>&1 || true
		systemctl restart mihomo.service >/dev/null 2>&1 || true
	elif [ "$PLATFORM" = "openwrt" ] && [ -x "$MIHOMO_INIT" ]; then
		"$MIHOMO_INIT" restart >/dev/null 2>&1 || true
	fi
	while [ "$n" -lt 15 ]; do
		sleep 1
		n=$((n + 1))
		if pidof mihomo >/dev/null 2>&1; then stable=$((stable + 1)); else stable=0; fi
		[ "$stable" -ge 2 ] && break
	done
	if [ "$stable" -ge 2 ]; then
		say "已恢复原配置，mihomo 正在运行"
	else
		warn "原配置已恢复，但 mihomo 未恢复运行；请检查服务日志"
	fi
}

check_no_other_engine_active() {
	local target="$1"
	case "$target" in
		singbox)
			if mihomo_running || mihomo_enabled; then
				die "检测到 mihomo 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-mihomo，避免多个内核同时运行"
			fi
			if honk_running || honk_enabled; then
				die "检测到 honk 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-honk，避免多个内核同时运行"
			fi ;;
		honk)
			if singbox_running || singbox_enabled; then
				die "检测到 sing-box 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-singbox，避免多个内核同时运行"
			fi
			if mihomo_running || mihomo_enabled; then
				die "检测到 mihomo 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-mihomo，避免多个内核同时运行"
			fi ;;
		mihomo)
			if singbox_running || singbox_enabled; then
				die "检测到 sing-box 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-singbox，避免多个内核同时运行"
			fi
			if honk_running || honk_enabled; then
				die "检测到 honk 已启用或运行中；请先切换代理内核（主菜单 4）或执行 stop-honk，避免多个内核同时运行"
			fi ;;
	esac
}

do_restart_engine() {
	local eng="$1"
	case "$eng" in
		singbox)
			singbox_installed || die "尚未安装 sing-box（$SB_BIN 不存在）；请先运行：sh install.sh full"
			[ -f "$SINGBOX_DIR/config.json" ] || die "未找到 $SINGBOX_DIR/config.json；请先完成安装或导入配置"
			check_no_other_engine_active singbox
			say "重启 sing-box..."
			if [ "$PLATFORM" = "openwrt" ]; then
				[ -x "$SB_INIT" ] || die "未找到服务脚本 $SB_INIT"
				"$SB_INIT" restart >/dev/null 2>&1 || die "sing-box 重启命令失败，请检查：logread"
			else
				command -v systemctl >/dev/null 2>&1 || die "未找到 systemctl"
				systemctl restart sing-box.service || die "sing-box 重启命令失败，请检查：journalctl -u sing-box"
			fi
			wait_for_singbox || die "sing-box 重启后未运行，请检查日志"
			say "sing-box 已重启，PID: $(pidof sing-box 2>/dev/null || true)"
			;;
		honk)
			honk_installed || die "尚未安装 honk（$HONK_CORE 不存在）；请先运行：sh install.sh honk"
			[ -f "$HONK_CONFIG" ] || die "未找到 $HONK_CONFIG；请先完成 honk 安装"
			check_no_other_engine_active honk
			say "重启 honk..."
			if [ "$PLATFORM" = "openwrt" ]; then
				[ -x "$HONK_INIT" ] || die "未找到服务脚本 $HONK_INIT"
				"$HONK_INIT" restart >/dev/null 2>&1 || die "honk 重启命令失败，请检查：logread"
			else
				command -v systemctl >/dev/null 2>&1 || die "未找到 systemctl"
				systemctl restart honk.service || die "honk 重启命令失败，请检查：journalctl -u honk.service"
			fi
			wait_for_honk || die "honk 重启后未运行，请检查日志"
			say "honk 已重启，PID: $(pidof honk-core 2>/dev/null || true)"
			;;
		mihomo)
			mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
			[ -f "$MIHOMO_CONFIG" ] || die "未找到 $MIHOMO_CONFIG；请先完成 mihomo 安装"
			check_no_other_engine_active mihomo
			say "重启 mihomo..."
			if [ "$PLATFORM" = "openwrt" ]; then
				[ -x "$MIHOMO_INIT" ] || die "未找到服务脚本 $MIHOMO_INIT"
				"$MIHOMO_INIT" restart >/dev/null 2>&1 || die "mihomo 重启命令失败，请检查：logread"
			else
				command -v systemctl >/dev/null 2>&1 || die "未找到 systemctl"
				systemctl restart mihomo.service || die "mihomo 重启命令失败，请检查：journalctl -u mihomo.service"
			fi
			wait_for_mihomo || die "mihomo 重启后未运行，请检查日志"
			say "mihomo 已重启，PID: $(pidof mihomo 2>/dev/null || true)"
			;;
	esac
}

do_stop_engine() {
	local eng="$1"
	case "$eng" in
		singbox)
			singbox_installed || die "尚未安装 sing-box（$SB_BIN 不存在）；请先运行：sh install.sh full"
			say "停止 sing-box..."
			stop_singbox_engine
			if singbox_running; then die "sing-box 停止失败，请检查服务或手动结束进程"; fi
			say "sing-box 已停止（开机自启设置保持不变）"
			;;
		honk)
			honk_installed || die "尚未安装 honk（$HONK_CORE 不存在）；请先运行：sh install.sh honk"
			say "停止 honk..."
			stop_honk_engine
			if honk_running; then die "honk 停止失败，请检查服务或手动结束进程"; fi
			say "honk 已停止（开机自启设置保持不变）"
			;;
		mihomo)
			mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
			say "停止 mihomo..."
			stop_mihomo_engine
			if mihomo_running; then die "mihomo 停止失败，请检查服务或手动结束进程"; fi
			say "mihomo 已停止（开机自启设置保持不变）"
			;;
	esac
}

do_sub_add() {
	[ -z "$CONFIG_PACKAGE" ] || die "sub-add 模式不接受 --config"
	[ -f "$SINGBOX_DIR/config.json" ] || die "未找到 $SINGBOX_DIR/config.json，请先运行 full 安装"
	[ -x "$SB_BIN" ] || die "未找到 sing-box 可执行文件"
	prepare_workdir
	local cfg="$SINGBOX_DIR/config.json" tag="" url="" suggested n attempts=0 was_running=0
	suggested="sub"; n=2
	while ! provider_tag_available "$cfg" "$suggested"; do suggested="sub$n"; n=$((n + 1)); done
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		provider_tag_available "$cfg" "$tag" || die "订阅标签格式无效、已存在，或缓存文件 $tag.json 已存在"
	else
		if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
			die "添加订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG 和 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 添加订阅：标签只允许字母、数字、点、下划线、连字符\n' > /dev/tty
			printf '订阅标签 [%s]: ' "$suggested" > /dev/tty
			tag=""
			IFS= read -r tag < /dev/tty || tag=""
			[ -n "$tag" ] || tag="$suggested"
			if provider_tag_available "$cfg" "$tag"; then break; fi
			warn "标签格式无效、已存在，或缓存文件 $tag.json 已存在，请重试"
			tag=""
		done
		[ -n "$tag" ] || die "未输入有效的订阅标签，操作已取消"
	fi
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-}}"
	if [ -n "$url" ]; then
		valid_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白）"
	else
		attempts=0
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 请输入订阅 “%s” 的 URL（输入会显示以便核对）\n' "$tag" > /dev/tty
			printf '订阅 URL: ' > /dev/tty
			url=""
			IFS= read -r url < /dev/tty || url=""
			if valid_subscription_url "$url"; then break; fi
			url=""
			warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白），请重试"
		done
		[ -n "$url" ] || die "未输入有效的订阅 URL，操作已取消"
	fi
	say "预检订阅地址：下载节点列表到临时目录并验证（终端输入会显示，脚本日志不记录 URL）"
	if ! probe_subscription_url "$url"; then
		rm -f "$WORK_DIR/subscription-probe.json"
		die "订阅预检失败：地址超时、返回 HTTP 错误或没有有效节点列表；未修改配置"
	fi
	rm -f "$WORK_DIR/subscription-probe.json"
	if command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; then was_running=1; fi
	init_backup
	snapshot_path "$cfg" "config.json"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_add_subscription_candidate "$cfg" "$tag" "$url" "$WORK_DIR/subscription-added.json"
	ensure_providers_first "$WORK_DIR/subscription-added.json" >/dev/null 2>&1 || true
	apply_subscription_candidate "$WORK_DIR/subscription-added.json"
	if [ "$was_running" = 1 ]; then
		if ! reload_singbox_stable; then
			rm -f "$SINGBOX_DIR/$tag.json"
			recover_failed_subscription_change
			die "添加订阅失败：热加载后 sing-box 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "sing-box 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "sing-box 当前未运行，配置已保存；请手动执行：systemctl start sing-box"
		else
			say "sing-box 当前未运行，配置已保存；请手动执行：$SB_INIT start"
		fi
	fi
	say "订阅已添加：$tag（URL 输入时显示，不写入脚本日志）；已加入现有策略组的 providers 列表"
}

do_sub_del() {
	[ -z "$CONFIG_PACKAGE" ] || die "sub-del 模式不接受 --config"
	[ -f "$SINGBOX_DIR/config.json" ] || die "未找到 $SINGBOX_DIR/config.json，请先运行 full 安装"
	[ -x "$SB_BIN" ] || die "未找到 sing-box 可执行文件"
	prepare_workdir
	local cfg="$SINGBOX_DIR/config.json" count tag="" choice list="$WORK_DIR/provider-tags.list" cache_path i p was_running=0
	count=$(jq -r '(.providers // []) | length' "$cfg" 2>/dev/null || echo 0)
	if [ "$count" -le 1 ]; then
		die "当前只有 ${count} 个 provider；至少保留一个，不能删除最后一个订阅"
	fi
	jq -r '.providers[]?.tag' "$cfg" > "$list" || die "读取订阅列表失败"
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		jq -e --arg tag "$tag" '[.providers[]? | select(.tag == $tag)] | length == 1' "$cfg" >/dev/null 2>&1 || die "未找到 tag 为 “$tag” 的订阅"
	else
		if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
			die "删除订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG"
		fi
		i=0
		printf '\n[proxy-install] 删除订阅：请选择要移除的 provider\n' > /dev/tty
		while IFS= read -r p; do
			i=$((i + 1))
			printf '  %s) %s\n' "$i" "$p" > /dev/tty
		done < "$list"
		printf '  0) 取消\n  请选择 [0-%s]（q 取消）: ' "$i" > /dev/tty
		if ! read_choice; then
			printf '\n' > /dev/tty
			say "已取消删除订阅"
			return 0
		fi
		choice="$CHOICE"
		case "$choice" in
			0|q|"") say "已取消删除订阅"; return 0 ;;
			*[!0-9]*) die "无效选择：$choice" ;;
		esac
		if [ "$choice" -lt 1 ] || [ "$choice" -gt "$i" ]; then die "无效选择：$choice"; fi
		tag=$(sed -n "${choice}p" "$list")
	fi
	cache_path=$(jq -r --arg tag "$tag" '.providers[]? | select(.tag == $tag) | .path // empty' "$cfg" | head -n 1)
	if command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; then was_running=1; fi
	init_backup
	snapshot_path "$cfg" "config.json"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_delete_subscription_candidate "$cfg" "$tag" "$WORK_DIR/subscription-removed.json"
	apply_subscription_candidate "$WORK_DIR/subscription-removed.json"
	if [ "$was_running" = 1 ]; then
		if ! reload_singbox_stable; then
			recover_failed_subscription_change
			die "删除订阅失败：热加载后 sing-box 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "sing-box 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "sing-box 当前未运行，配置已保存；请手动执行：systemctl start sing-box"
		else
			say "sing-box 当前未运行，配置已保存；请手动执行：$SB_INIT start"
		fi
	fi
	if [ -n "$cache_path" ]; then
		case "$cache_path" in
			"$SINGBOX_DIR"/*.json)
				local rest="${cache_path#"$SINGBOX_DIR"/}"
				case "$rest" in
					*/*|*..*|"") warn "缓存路径异常，已跳过清理：$cache_path" ;;
					*)
						if [ -f "$cache_path" ] && [ ! -L "$cache_path" ]; then
							rm -f "$cache_path" && say "已清理订阅缓存：$cache_path"
						fi ;;
				esac ;;
			*) warn "缓存路径不在 $SINGBOX_DIR 下，已跳过清理" ;;
		esac
	fi
	say "订阅已删除：$tag；已从所有策略组的 providers 引用中移除"
}

cleanup_removed_template_rules() {
	# Remove only rule cache files that were in the previous managed manifest
	# and are neither in the new manifest nor referenced by the new config.
	local candidate="$1" desired="$2" old_manifest="$3"
	[ -f "$old_manifest" ] || return 0
	jq -r --slurpfile new "$desired" '
		.rules[]? | . as $r
		| select(([$new[0].rules[].tag] | index($r.tag)) == null)
		| [.file, .tag] | @tsv
	' "$old_manifest" > "$WORK_DIR/template-obsolete.tsv" || return 0
	local file tag
	while IFS="$(printf '\t')" read -r file tag; do
		[ -n "$file" ] || continue
		case "$file" in */*|*..*|.*) warn "跳过异常缓存名：$file"; continue ;; esac
		grep -Fq "\"$file\"" "$candidate" && continue
		if [ -f "$SINGBOX_DIR/rules/$file" ] && [ ! -L "$SINGBOX_DIR/rules/$file" ]; then
			rm -f "$SINGBOX_DIR/rules/$file" && say "已移除模板不再使用的规则缓存：$file（原 $tag）"
		fi
	done < "$WORK_DIR/template-obsolete.tsv"
}

do_template_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "template-update 模式不接受 --config"
	local cfg="$SINGBOX_DIR/config.json"
	local old_tpl="$SINGBOX_DIR/config.example.json"
	local new_tpl="$SCRIPT_DIR/config/config.example.json"
	local filter="$SCRIPT_DIR/config/merge-template.jq"
	local manifest="$SINGBOX_DIR/rules.sources.json"
	local rules_dir="$SINGBOX_DIR/rules"
	[ -f "$cfg" ] || die "未找到 $cfg，请先运行 full 安装"
	[ -f "$old_tpl" ] || die "未找到已安装的旧模板 $old_tpl，无法识别受管策略组；请勿手工删除该文件"
	[ -f "$new_tpl" ] || die "新配置模板缺失：$new_tpl"
	[ -f "$filter" ] || die "模板合并规则缺失：$filter"
	[ -x "$SB_BIN" ] || die "未找到 sing-box 可执行文件"
	command -v jq >/dev/null 2>&1 || die "未找到 jq"
	jq -e 'type == "object" and (.outbounds | type) == "array" and (.route | type) == "object" and (.dns | type) == "object"' "$old_tpl" "$new_tpl" >/dev/null 2>&1 \
		|| die "旧或新配置模板不是有效 JSON 结构"
	prepare_workdir
	local was_running=0 local_mode=0 need_rules=0
	if command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; then was_running=1; fi
	init_backup
	snapshot_path "$cfg" "config.json"
	snapshot_path "$old_tpl" "config.example.json"
	if [ -e "$manifest" ]; then snapshot_path "$manifest" "rules.sources.json"; fi
	ROLLBACK_ARMED=1
	say "备份原配置、模板和规则清单到 $BACKUP_DIR"
	if [ -s "$manifest" ] && jq -e '([.route.rule_set[]? | select(.type == "remote")] | length) == 0' "$cfg" >/dev/null 2>&1; then
		local_mode=1
	fi

	local desired="$WORK_DIR/template-desired.manifest.json"
	jq '
		{
			version: 1,
			rules: [
				.route.rule_set[]? | select(.type == "remote") | . as $r
				| ($r.tag | if type == "array" then .[] else . end) as $tag
				| ($r.format // (if (($r.url // "") | endswith(".srs")) then "binary" else "source" end)) as $fmt
				| {tag: $tag, format: $fmt, url: $r.url, file: ($tag + (if $fmt == "binary" then ".srs" else ".json" end))}
			]
		}
	' "$new_tpl" > "$desired" || die "无法从新模板生成规则清单"
	jq -e '.version == 1 and ((.rules | length) > 0) and ([.rules[].tag] | unique | length) == (.rules | length)' "$desired" >/dev/null 2>&1 \
		|| die "新模板规则清单为空或存在重复 tag"
	local tab
	tab=$(printf '\t')
	jq -r '.rules[] | [.tag, .format, .url, .file] | @tsv' "$desired" > "$WORK_DIR/template-desired.tsv" \
		|| die "无法枚举新模板规则清单"

	if [ "$local_mode" = 1 ]; then
		local tag _fmt _url file
		while IFS="$tab" read -r tag _fmt _url file; do
			case "$tag/$file" in */*/*|*..*) die "新模板规则清单包含不安全路径" ;; esac
			if [ ! -s "$rules_dir/$file" ]; then need_rules=1; fi
		done < "$WORK_DIR/template-desired.tsv"
		if [ -s "$manifest" ]; then
			jq -en --slurpfile current "$manifest" --slurpfile wanted "$desired" \
				'(($current[0].rules // []) | sort_by(.tag)) == (($wanted[0].rules // []) | sort_by(.tag))' >/dev/null 2>&1 \
				|| need_rules=1
		else
			need_rules=1
		fi
	fi

	if [ "$local_mode" = 1 ] && [ "$need_rules" = 1 ]; then
		[ -x "$RULES_UPDATER" ] || die "新模板需要更新本地规则缓存，但未找到 $RULES_UPDATER"
		local union="$WORK_DIR/template-rule-union.manifest.json"
		if [ -s "$manifest" ]; then
			jq --slurpfile wanted "$desired" '
				($wanted[0].rules) as $new
				| {version: 1, rules: ([.rules[]? | . as $o | select(([$new[].tag] | index($o.tag)) == null)] + $new)}
			' "$manifest" > "$union" || die "无法生成模板规则并集清单"
		else
			cp "$desired" "$union" || die "无法准备模板规则清单"
		fi
		jq -e '.version == 1 and ((.rules | length) > 0)' "$union" >/dev/null 2>&1 || die "模板规则并集清单无效"
		say "新模板需要未缓存规则集：先下载并验证规则缓存（旧配置暂不替换）..."
		install_file "$union" "$manifest" 0600
		if ! "$RULES_UPDATER" > "$WORK_DIR/template-rules-update.log" 2>&1; then
			tail -n 8 "$WORK_DIR/template-rules-update.log" >&2 || true
			die "新模板规则下载/校验失败；已恢复旧模板、旧清单和配置"
		fi
		say "新模板所需规则集已下载并校验"
	fi

	local candidate="$WORK_DIR/template.new.json"
	jq --slurpfile old "$old_tpl" --slurpfile new "$new_tpl" --arg rules_dir "$rules_dir" --argjson local_mode "$local_mode" \
		-f "$filter" "$cfg" > "$candidate" || die "合并新模板策略组和规则失败"
	if [ "$(jq -S -c . "$cfg")" = "$(jq -S -c . "$candidate")" ]; then
		install_file "$new_tpl" "$old_tpl" 0600
		if [ "$local_mode" = 1 ]; then install_file "$desired" "$manifest" 0600; fi
		ROLLBACK_ARMED=0
		say "策略组和规则已是最新模板，无需修改配置或重启服务；已同步已安装模板文件"
		if [ "$local_mode" = 1 ] && [ -f "$BACKUP_DIR/files/rules.sources.json" ]; then
			cleanup_removed_template_rules "$candidate" "$desired" "$BACKUP_DIR/files/rules.sources.json"
		fi
		return 0
	fi

	local added removed changed rules_added rules_removed dns_added dns_removed rs_added rs_removed
	added=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$new[0].outbounds[].tag] - [$old[0].outbounds[].tag]) | join("、")')
	removed=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$old[0].outbounds[].tag] - [$new[0].outbounds[].tag]) | join("、")')
	changed=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '
		[$new[0].outbounds[] as $n
		| select(([$old[0].outbounds[].tag] | index($n.tag)) != null)
		| select(([$old[0].outbounds[] | select(.tag == $n.tag) | del(.providers)][0]) != ($n | del(.providers)))
		| $n.tag] | join("、")')
	rules_added=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$new[0].route.rules[]] - [$old[0].route.rules[]]) | length')
	rules_removed=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$old[0].route.rules[]] - [$new[0].route.rules[]]) | length')
	dns_added=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$new[0].dns.rules[]] - [$old[0].dns.rules[]]) | length')
	dns_removed=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '([$old[0].dns.rules[]] - [$new[0].dns.rules[]]) | length')
	rs_added=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '(([$new[0].route.rule_set[].tag] | flatten) - ([$old[0].route.rule_set[].tag] | flatten)) | unique | join("、")')
	rs_removed=$(jq -nr --slurpfile old "$cfg" --slurpfile new "$candidate" '(([$old[0].route.rule_set[].tag] | flatten) - ([$new[0].route.rule_set[].tag] | flatten)) | unique | join("、")')
	say "模板差异：策略组新增[${added:-无}] 修改[${changed:-无}] 移除[${removed:-无}]"
	say "规则差异：路由 +$rules_added/-$rules_removed，DNS +$dns_added/-$dns_removed，规则集标签新增[${rs_added:-无}] 移除[${rs_removed:-无}]"
	say "保留 providers、订阅/节点、API secret 及自定义 outbounds/rules"
	apply_subscription_candidate "$candidate"
	if [ "$local_mode" = 1 ]; then install_file "$desired" "$manifest" 0600; fi
	install_file "$new_tpl" "$old_tpl" 0600
	if [ "$was_running" = 1 ]; then
		if ! reload_singbox_stable; then
			recover_failed_subscription_change
			die "模板更新失败：热加载后 sing-box 未保持运行，已回滚原配置"
		fi
		say "sing-box 已热加载并保持运行"
	else
		if [ "$PLATFORM" = "debian" ]; then
			say "sing-box 当前未运行，配置已保存；请手动执行：systemctl start sing-box"
		else
			say "sing-box 当前未运行，配置已保存；请手动执行：$SB_INIT start"
		fi
	fi
	ROLLBACK_ARMED=0
	if [ "$local_mode" = 1 ] && [ -f "$BACKUP_DIR/files/rules.sources.json" ]; then
		cleanup_removed_template_rules "$candidate" "$desired" "$BACKUP_DIR/files/rules.sources.json"
	fi
	say "配置模板更新完成；备份在 $BACKUP_DIR"
}

prepare_singbox_dir() {
	mkdir -p "$SINGBOX_DIR" || die "无法创建 $SINGBOX_DIR"
	if [ -n "$CONFIG_PACKAGE" ]; then
		import_config_package "$CONFIG_PACKAGE"
		CONFIG_DEPLOYED=1
	elif [ -f "$SINGBOX_DIR/config.json" ]; then
		say "检测到现有配置，复用并保留：$SINGBOX_DIR/config.json"
		CONFIG_DEPLOYED=1
		if [ "$PLATFORM" = "openwrt" ] && jq -e '((.providers // []) | length == 0) and ([.outbounds[]? | select((.providers | type) == "array" and (.providers | length) == 0)] | length > 0)' "$SINGBOX_DIR/config.json" >/dev/null 2>&1; then
			WAIT_FOR_SUBSCRIPTION=1
			say "现有配置尚未添加订阅（providers 为空）：保持服务未启动，请通过 LuCI 或 sub-add 添加订阅后再启动"
		fi
	else
		say "未检测到现有 config.json，生成初始配置"
		prompt_for_api_secret
		create_starter_config "$SINGBOX_DIR/config.json" "$API_SECRET"
		API_SECRET=""
		CONFIG_DEPLOYED=1
		if [ "$PLATFORM" = "debian" ]; then
			prompt_for_subscription "$SINGBOX_DIR/config.json"
		else
			WAIT_FOR_SUBSCRIPTION=1
			say "OpenWrt 首次安装：请稍后进入 LuCI → 服务 → sing-box → 添加订阅；添加后手动启动服务"
		fi
	fi
	ensure_providers_first "$SINGBOX_DIR/config.json"

	# Base static UIs are only installed when absent. Existing (possibly newer
	# upstream-updated) Yacd/dashboard installations are never overwritten.
	if [ ! -d "$SINGBOX_DIR/ui" ]; then
		[ -d "$ASSET_DIR/ui-base" ] || die "缺少 Yacd 基础资源"
		cp -a "$ASSET_DIR/ui-base" "$SINGBOX_DIR/ui" || die "安装 Yacd 基础资源失败"
	fi
	if [ ! -d "$SINGBOX_DIR/dashboard" ]; then
		[ -d "$ASSET_DIR/dashboard-base" ] || die "缺少 dashboard 基础资源"
		cp -a "$ASSET_DIR/dashboard-base" "$SINGBOX_DIR/dashboard" || die "安装 dashboard 基础资源失败"
	fi
	if [ ! -f "$SINGBOX_DIR/schema.json" ] && [ -f "$ASSET_DIR/schema.json" ]; then
		cp "$ASSET_DIR/schema.json" "$SINGBOX_DIR/schema.json" || die "安装 schema.json 失败"
	fi
	cp "$SCRIPT_DIR/config/config.example.json" "$SINGBOX_DIR/config.example.json" || die "安装脱敏配置模板失败"
	chmod 0600 "$SINGBOX_DIR/config.example.json"
	if [ "$CONFIG_DEPLOYED" = 0 ]; then
		[ ! -f "$SINGBOX_DIR/config.json" ] || CONFIG_DEPLOYED=1
	fi
}

prepare_workdir() {
	WORK_DIR="/root/.proxy-install.$$"
	rm -rf "$WORK_DIR"
	mkdir -p "$WORK_DIR" || die "无法创建临时工作目录"
	chmod 0700 "$WORK_DIR"
}

stop_old_service_if_running() {
	if [ "$WAS_RUNNING" = 1 ]; then
		say "停止正在运行的旧 sing-box 服务..."
		if [ "$PLATFORM" = "openwrt" ] && [ -x "$SB_INIT" ]; then
			"$SB_INIT" stop >/dev/null 2>&1 || true
		elif [ "$PLATFORM" = "debian" ] && command -v systemctl >/dev/null 2>&1; then
			systemctl stop sing-box.service >/dev/null 2>&1 || true
		fi
		local n=0
		while pidof sing-box >/dev/null 2>&1 && [ "$n" -lt 15 ]; do
			sleep 1
			n=$((n + 1))
		done
		if pidof sing-box >/dev/null 2>&1; then
			warn "旧 sing-box 在 15 秒内没有退出，将终止其 PID"
			kill $(pidof sing-box) >/dev/null 2>&1 || true
			sleep 1
		fi
	fi
}

strip_old_style() {
	# strip_old_style <index-file> [style-id]
	local id="${2:-sing-box-policy-icons}"
	awk -v style_id="$id" '
	BEGIN { open_tag="<style id=\"" style_id "\">"; close_tag="</style>"; olen=length(open_tag); clen=length(close_tag); skip=0 }
	{
		if (skip) {
			p=index($0, close_tag)
			if (p == 0) next
			s=substr($0, p + clen); skip=0
			if (length(s) == 0) next
		} else {
			s=$0
		}
		out=""; matched=0
		while (length(s) > 0) {
			p=index(s, open_tag)
			if (p == 0) { out=out s; break }
			matched=1; out=out substr(s, 1, p - 1); s=substr(s, p + olen)
			p=index(s, close_tag)
			if (p == 0) { skip=1; break }
			s=substr(s, p + clen)
		}
		if (matched) {
			if (out ~ /[^ \t\r]/) print out
		} else {
			print out
		}
	}' "$1"
}

insert_style() {
	# insert_style <css-file> <index-file> [style-id] > result
	local cssfile="$1" indexfile="$2" id="${3:-sing-box-policy-icons}"
	awk -v cssfile="$cssfile" -v style_id="$id" '
	FNR==NR { style = style $0 "\n"; next }
	{
		p=index($0, "</head>")
		if (!done && p > 0) {
			prefix=substr($0, 1, p - 1)
			if (prefix ~ /[^ \t\r]/) printf "%s\n", prefix
			printf "%s\n", "<style id=\"" style_id "\">"
			printf "%s", style
			printf "%s\n", "</style>"
			print substr($0, p)
			done=1
		} else print
	}' "$cssfile" "$indexfile"
}

inject_yacd() {
	local yacd="$SINGBOX_DIR/ui" css="$ASSET_DIR/yacd/policy-icons.css" icons="$ASSET_DIR/yacd/policy-icons"
	[ -f "$yacd/index.html" ] || die "未找到 $yacd/index.html，无法注入 Yacd 图标"
	[ -f "$css" ] || die "缺少图标样式：$css"
	[ -d "$icons" ] || die "缺少图标目录：$icons"
	# Legacy Yacd builds use CSS-module prefixes (_cardHeader_/_name_).
	# Current MetaCubeX/Yacd gh-pages builds use a Tailwind
	# "group/card-header" element whose first span carries title=<group>.
	local js found_header=0 found_name=0 found_tailwind=0
	for js in "$yacd"/assets/*.js; do
		[ -f "$js" ] || continue
		grep -q '_cardHeader_' "$js" && found_header=1
		grep -q '_name_' "$js" && found_name=1
		grep -q 'group/card-header' "$js" && found_tailwind=1
	done
	if ! { [ "$found_header" = 1 ] && [ "$found_name" = 1 ]; } && [ "$found_tailwind" != 1 ]; then
		die "当前 Yacd 结构与图标选择器不匹配；已中止，未改动 index.html"
	fi

	mkdir -p "$yacd/assets/policy-icons" || die "无法创建图标目录"
	cp -f "$icons"/*.png "$yacd/assets/policy-icons/" || die "复制图标失败"
	local cleaned="$WORK_DIR/index.cleaned" new="$WORK_DIR/index.new" md5 newmd5
	strip_old_style "$yacd/index.html" > "$cleaned" || die "读取/清理旧图标样式失败"
	grep -q '</head>' "$cleaned" || die "Yacd index.html 缺少 </head>，无法注入"
	insert_style "$css" "$cleaned" > "$new" || die "生成图标样式失败"
	[ "$(grep -c 'id="sing-box-policy-icons"' "$new" || true)" = 1 ] || die "图标样式块数量异常"
	md5=$(md5sum "$new" | awk '{print $1}')
	if [ -f "$yacd/sw.js" ]; then
		local swtmp="$WORK_DIR/sw.new"
		cp "$yacd/sw.js" "$swtmp" || die "无法读取 sw.js"
		if grep -q '"url":"index.html"' "$swtmp"; then
			sed 's/"revision":"[0-9a-fA-F]*","url":"index.html"/"revision":"'"$md5"'","url":"index.html"/g' "$swtmp" > "$WORK_DIR/sw.new2" || die "更新 sw.js 失败"
			mv "$WORK_DIR/sw.new2" "$swtmp"
			grep -q '"revision":"'"$md5"'","url":"index.html"' "$swtmp" || die "sw.js precache revision 更新失败"
			cp "$swtmp" "$yacd/.sw.js.op.$$" && chmod 0644 "$yacd/.sw.js.op.$$" && mv -f "$yacd/.sw.js.op.$$" "$yacd/sw.js" || die "写回 sw.js 失败"
		else
			warn "sw.js 中未找到 index.html 的 precache 项，跳过 revision 更新"
		fi
	fi
	cp "$new" "$yacd/.index.html.op.$$" || die "写入临时 index.html 失败"
	chmod 0644 "$yacd/.index.html.op.$$" || die "设置 index.html 权限失败"
	mv -f "$yacd/.index.html.op.$$" "$yacd/index.html" || die "替换 index.html 失败"
	[ "$(md5sum "$yacd/index.html" | awk '{print $1}')" = "$md5" ] || die "index.html 写入校验失败"
	local count=0 icon
	for icon in "$icons"/*.png; do [ -f "$icon" ] && count=$((count + 1)); done
	say "Yacd 图标已注入：${count} 个 PNG / $(grep -c 'background-image:' "$new" || true) 条映射；index md5=$md5"
}

inject_mihomo_yacd() {
	# inject_mihomo_yacd <ui-dir>: inject local policy-group icons into the
	# mihomo Yacd dashboard (MetaCubeXD/Zashboard already render config icons).
	local ui="$1" css="$ASSET_DIR/mihomo/policy-icons.css" icons="$ASSET_DIR/yacd/policy-icons"
	local style_id="mihomo-policy-icons"
	[ -f "$ui/index.html" ] || die "未找到 $ui/index.html，无法注入 mihomo Yacd 图标"
	[ -f "$css" ] || die "缺少 mihomo 图标样式：$css"
	[ -d "$icons" ] || die "缺少图标目录：$icons"
	local js found_header=0 found_name=0 found_tailwind=0
	for js in "$ui"/assets/*.js; do
		[ -f "$js" ] || continue
		grep -q '_cardHeader_' "$js" && found_header=1
		grep -q '_name_' "$js" && found_name=1
		grep -q 'group/card-header' "$js" && found_tailwind=1
	done
	if ! { [ "$found_header" = 1 ] && [ "$found_name" = 1 ]; } && [ "$found_tailwind" != 1 ]; then
		die "当前 Yacd 结构与图标选择器不匹配；未注入 mihomo 面板图标"
	fi
	mkdir -p "$ui/assets/policy-icons" || die "无法创建图标目录"
	cp -f "$icons"/*.png "$ui/assets/policy-icons/" || die "复制图标失败"
	[ -n "${WORK_DIR:-}" ] || prepare_workdir
	local cleaned="$WORK_DIR/mihomo-index.cleaned" new="$WORK_DIR/mihomo-index.new" md5
	strip_old_style "$ui/index.html" "$style_id" > "$cleaned" || die "读取/清理旧图标样式失败"
	grep -q '</head>' "$cleaned" || die "Yacd index.html 缺少 </head>，无法注入 mihomo 图标"
	insert_style "$css" "$cleaned" "$style_id" > "$new" || die "生成图标样式失败"
	[ "$(grep -c "id=\"$style_id\"" "$new" || true)" = 1 ] || die "图标样式块数量异常"
	md5=$(md5sum "$new" | awk '{print $1}')
	if [ -f "$ui/sw.js" ]; then
		local swtmp="$WORK_DIR/mihomo-sw.new"
		cp "$ui/sw.js" "$swtmp" || die "无法读取 sw.js"
		if grep -q '"url":"index.html"' "$swtmp"; then
			sed 's/"revision":"[0-9a-fA-F]*","url":"index.html"/"revision":"'"$md5"'","url":"index.html"/g' "$swtmp" > "$WORK_DIR/mihomo-sw.new2" || die "更新 sw.js 失败"
			mv "$WORK_DIR/mihomo-sw.new2" "$swtmp"
			grep -q '"revision":"'"$md5"'","url":"index.html"' "$swtmp" || die "sw.js precache revision 更新失败"
			cp "$swtmp" "$ui/.sw.js.op.$$" && chmod 0644 "$ui/.sw.js.op.$$" && mv -f "$ui/.sw.js.op.$$" "$ui/sw.js" || die "写回 sw.js 失败"
		else
			warn "sw.js 中未找到 index.html 的 precache 项，跳过 revision 更新"
		fi
	fi
	cp "$new" "$ui/.index.html.op.$$" || die "写入临时 index.html 失败"
	chmod 0644 "$ui/.index.html.op.$$" || die "设置 index.html 权限失败"
	mv -f "$ui/.index.html.op.$$" "$ui/index.html" || die "替换 index.html 失败"
	[ "$(md5sum "$ui/index.html" | awk '{print $1}')" = "$md5" ] || die "index.html 写入校验失败"
	local count=0 icon
	for icon in "$icons"/*.png; do [ -f "$icon" ] && count=$((count + 1)); done
	say "mihomo Yacd 图标已注入：${count} 个 PNG / $(grep -c 'background-image:' "$new" || true) 条映射；index md5=$md5"
}

download_yacd_archive() {
	local archive="$WORK_DIR/yacd-upstream.tar.gz"
	local list="$WORK_DIR/yacd-archive.list"
	local extract="$WORK_DIR/yacd-extract" top
	say "下载上游 Yacd（${YACD_REPO}@${YACD_REF}）"
	fetch_with_mirror "$YACD_URL_ARCHIVE" "$archive" "Yacd " || die "Yacd 下载失败：$YACD_URL_ARCHIVE"
	tar -tzf "$archive" > "$list" || die "无法读取 Yacd 更新包"
	if grep -Eq '(^/|(^|/)\.\.($|/))' "$list"; then die "Yacd 更新包包含不安全路径"; fi
	top=$(head -n 1 "$list" | cut -d/ -f1)
	[ -n "$top" ] || die "Yacd 更新包为空"
	mkdir -p "$extract" || die "无法创建 Yacd 解压目录"
	tar -xzf "$archive" -C "$extract" || die "解压 Yacd 更新包失败"
	YACD_NEW_SRC="$extract/$top"
	[ -f "$YACD_NEW_SRC/index.html" ] && [ -d "$YACD_NEW_SRC/assets" ] || die "Yacd 更新包缺少 index.html 或 assets"
}

install_full_files() {
	# binary first (replacement is atomic via mv)
	install_file "$WORK_DIR/new-binary/sing-box" "$SB_BIN" 0755
	if [ "$PLATFORM" = "openwrt" ]; then
		install_file "$ASSET_DIR/init/sing-box.init" "$SB_INIT" 0755
	elif [ "$PLATFORM" = "debian" ]; then
		install_file "$ASSET_DIR/systemd/sing-box.service" "/etc/systemd/system/sing-box.service" 0644
		install_file "$ASSET_DIR/systemd/singbox-wait-wan" "/usr/local/libexec/singbox-wait-wan" 0755
	else
		die "未知平台：$PLATFORM"
	fi
	install_file "$ASSET_DIR/sysctl/99-singbox.conf" "/etc/sysctl.d/99-singbox.conf" 0644
	install_file "$ASSET_DIR/backup/backup.sh" "/root/singbox_backup/backup.sh" 0755
	install_file "$ASSET_DIR/rules/proxy-install-update-rules" "$RULES_UPDATER" 0755
	mkdir -p /root/singbox_backup/daily || die "无法创建备份目录"
	chmod 0700 /root/singbox_backup /root/singbox_backup/daily

	if [ "$PLATFORM" = "openwrt" ]; then
		# LuCI management page + constrained backend helper.
		install_file "$ASSET_DIR/luci/main.js" "$LUCI_BASE/main.js" 0644
		install_file "$ASSET_DIR/luci/singbox-ctl" "$LUCI_CTL" 0755
		install_file "$ASSET_DIR/luci/luci-app-singbox.menu.json" "$LUCI_MENU" 0644
		install_file "$ASSET_DIR/luci/luci-app-singbox.acl.json" "$LUCI_ACL" 0644

		# Add the OpenWrt crontab line only when it is not already present.
		mkdir -p /etc/crontabs
		[ -f /etc/crontabs/root ] || : > /etc/crontabs/root
		if ! grep -Fq '/root/singbox_backup/backup.sh' /etc/crontabs/root; then
			{
				printf '\n# proxy-install: sing-box daily backup (keep 30 days)\n'
				printf '30 3 * * * /root/singbox_backup/backup.sh >> /root/singbox_backup/backup.log 2>&1\n'
			} >> /etc/crontabs/root || die "写入 crontab 失败"
		fi
		chmod 0600 /etc/crontabs/root
	else
		# Debian/Ubuntu: a dedicated cron.d file; no OpenWrt LuCI/rpcd files.
		install_file "$ASSET_DIR/debian/proxy-install-backup.cron" "/etc/cron.d/proxy-install-backup" 0644
		systemctl daemon-reload || die "systemctl daemon-reload 失败"
		systemctl enable --now cron.service >/dev/null 2>&1 || warn "cron.service 启用/启动失败，请检查系统 cron"
	fi

	# Apply forwarding settings when available (current source config sets both).
	if command -v sysctl >/dev/null 2>&1; then
		sysctl -p /etc/sysctl.d/99-singbox.conf >/dev/null 2>&1 || warn "sysctl 设置应用返回非零（当前内核可能已设置）"
	fi

	if [ "$PLATFORM" = "openwrt" ]; then
		if [ -x /etc/init.d/rpcd ]; then /etc/init.d/rpcd restart >/dev/null 2>&1 || warn "rpcd 重启失败"; fi
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null || true
		if [ -x /etc/init.d/cron ]; then /etc/init.d/cron restart >/dev/null 2>&1 || warn "cron 重启失败"; fi
	fi
}

remove_legacy_runtime_names() {
	# Only called after the new install has fully succeeded and rollback is no
	# longer armed. Rule updates are manual-only now: remove every previously
	# installed scheduled rule-update entry (current and legacy names). Old
	# backups under /root/op-singbox-backups and /root/singbox-install-backups
	# are intentionally left as recovery history.
	if [ "$PLATFORM" = "openwrt" ] && [ -f /etc/crontabs/root ]; then
		if grep -q -E 'daily rule-set update|/usr/libexec/(op-singbox|singbox-install|proxy-install)-update-rules' /etc/crontabs/root; then
			awk 'index($0,"daily rule-set update")==0 && index($0,"/usr/libexec/op-singbox-update-rules")==0 && index($0,"/usr/libexec/singbox-install-update-rules")==0 && index($0,"/usr/libexec/proxy-install-update-rules")==0 { print }' \
				/etc/crontabs/root > /etc/crontabs/root.proxy-install.$$ || die "取消规则定时任务失败"
			chmod 0600 /etc/crontabs/root.proxy-install.$$ || die "设置新 crontab 权限失败"
			mv -f /etc/crontabs/root.proxy-install.$$ /etc/crontabs/root || die "写入新 crontab 失败"
			if [ -x /etc/init.d/cron ]; then /etc/init.d/cron restart >/dev/null 2>&1 || warn "cron 重启失败，规则定时任务可能仍在内存中运行"; fi
		fi
	fi
	if [ "$PLATFORM" = "debian" ]; then
		rm -f /etc/cron.d/proxy-install-rules /etc/cron.d/singbox-install-rules /etc/cron.d/op-singbox-rules
		rm -f /etc/cron.d/singbox-install-backup /etc/cron.d/op-singbox-backup
	fi
	local legacy
	for legacy in $LEGACY_RULES_UPDATERS; do rm -f "$legacy"; done
}

wait_for_singbox() {
	local n=0
	while ! pidof sing-box >/dev/null 2>&1 && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
	pidof sing-box >/dev/null 2>&1
}

report_multilan_coverage() {
	# auto_route + auto_redirect with no include_interface/exclude_interface is
	# intentionally interface-agnostic: sing-box inserts the local subnet set
	# itself and redirects forwarded traffic from every ingress interface.
	local conf="$1"
	[ -r "$conf" ] || return 0
	command -v jq >/dev/null 2>&1 || return 0
	if jq -e '[.inbounds[]? | select(.type == "tun" and .auto_route == true and .auto_redirect == true)] | length > 0' "$conf" >/dev/null 2>&1; then
		say "多网卡/多网段：TUN 已启用 auto_route + auto_redirect"
	else
		warn "未检测到同时启用 auto_route + auto_redirect 的 TUN 入站；多网段透明代理可能不完整"
	fi
	if jq -e '[.inbounds[]? | select(.type == "tun") | .include_interface[]?, .exclude_interface[]?] | length > 0' "$conf" >/dev/null 2>&1; then
		warn "配置含 include_interface/exclude_interface；透明代理仅覆盖所列入口网卡，请确认每个网段对应网卡均已列入"
	else
		say "透明代理入口接口：未限制（默认覆盖全部网卡/全部网段，无需填写第二网段或接口名）"
	fi
}

check_honk_prerequisites() {
	local krel major rest minor
	krel=$(uname -r 2>/dev/null || echo 0.0)
	major="${krel%%.*}"
	rest="${krel#*.}"
	minor="${rest%%[!0-9]*}"
	case "$major" in ''|*[!0-9]*) major=0 ;; esac
	case "$minor" in ''|*[!0-9]*) minor=0 ;; esac
	if [ "$major" -lt 6 ] || { [ "$major" -eq 6 ] && [ "$minor" -lt 12 ]; }; then
		die "honk 需要 Linux 内核 6.12 及以上，当前内核：$krel（请升级内核或改用 sing-box）"
	fi
	say "内核版本：$krel（满足 honk ≥ 6.12 要求）"
	if [ "$PLATFORM" = "openwrt" ]; then
		# shellcheck disable=SC1091
		. /etc/openwrt_release
		local rel="${DISTRIB_RELEASE:-}" rmaj rrest rmin
		rmaj="${rel%%.*}"
		rrest="${rel#*.}"
		rmin="${rrest%%.*}"
		case "$rmaj" in ''|*[!0-9]*) rmaj=0 ;; esac
		case "$rmin" in ''|*[!0-9]*) rmin=0 ;; esac
		if [ "$rmaj" -lt 25 ] || { [ "$rmaj" -eq 25 ] && [ "$rmin" -lt 12 ]; }; then
			die "honk 的 daeuniverse 软件源仅支持 OpenWrt/ImmortalWrt 25.12 及以上，当前：${DISTRIB_DESCRIPTION:-$rel}"
		fi
		command -v apk >/dev/null 2>&1 || die "未找到 apk（需要 OpenWrt 25.x）"
		case "${DISTRIB_ARCH:-}" in
			aarch64_cortex-a53|aarch64_cortex-a72|aarch64_cortex-a76|aarch64_generic|x86_64) ;;
			*) warn "OpenWrt 软件包架构 ${DISTRIB_ARCH:-未知} 可能不在 honk 软件源支持列表（aarch64_cortex-a53/-a72/-a76、aarch64_generic、x86_64）；继续尝试" ;;
		esac
	else
		command -v apt-get >/dev/null 2>&1 || die "未找到 apt-get"
	fi
}

ensure_honk_dependencies_debian() {
	local missing="" pkg status
	for pkg in curl ca-certificates; do
		status=$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null || true)
		case "$status" in
			*"install ok installed"*) ;;
			*) missing="$missing $pkg" ;;
		esac
	done
	if [ -n "$missing" ]; then
		say "安装缺失依赖（apt）：$missing"
		DEBIAN_FRONTEND=noninteractive apt-get update -qq || die "apt-get update 失败"
		# Intentionally word-split the package list.
		# shellcheck disable=SC2086
		DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends $missing || die "apt-get 安装依赖失败"
	fi
}

install_honk_packages() {
	if [ "$PLATFORM" = "openwrt" ]; then
		# shellcheck disable=SC1091
		. /etc/openwrt_release
		local rel="${DISTRIB_RELEASE:-}" feed_base feed_arch target id desc tmp
		feed_arch="${DISTRIB_ARCH:-}"
		target="${DISTRIB_TARGET:-}"
		id="${DISTRIB_ID:-}"
		desc="${DISTRIB_DESCRIPTION:-}"
		[ -n "$rel" ] && [ -n "$feed_arch" ] || die "无法读取 OpenWrt 版本/架构信息（/etc/openwrt_release）"
		feed_base="${HONK_OPENWRT_FEED}/${rel%.*}"
		mkdir -p /etc/apk/keys /etc/apk/repositories.d || die "无法创建 apk 配置目录"
		say "下载 daeuniverse apk 签名公钥..."
		fetch_file "${HONK_OPENWRT_FEED}/public-key.pem" /etc/apk/keys/daeuniverse.pem 60 || die "下载 daeuniverse 签名公钥失败"
		chmod 0644 /etc/apk/keys/daeuniverse.pem
		tmp="/etc/apk/repositories.d/daeuniverse.list.proxy-install.$$"
		{
			printf '@daeuniverse %s/packages/%s/packages.adb\n' "$feed_base" "$feed_arch"
			case "$id$desc" in
				*ImmortalWrt*) ;;
				*) printf '@daeuniverse %s/kmods/%s/%s/packages.adb\n' "$feed_base" "$rel" "$target" ;;
			esac
		} > "$tmp" || { rm -f "$tmp"; die "写入 daeuniverse 软件源失败"; }
		chmod 0644 "$tmp"
		mv -f "$tmp" /etc/apk/repositories.d/daeuniverse.list || { rm -f "$tmp"; die "替换 daeuniverse 软件源失败"; }
		say "更新 apk 软件源索引..."
		apk update || die "apk update 失败，请检查网络与 daeuniverse 软件源"
		say "安装 honk 与 LuCI 界面（@daeuniverse）..."
		if ! apk add honk@daeuniverse luci-app-honk@daeuniverse luci-i18n-daeuniverse-zh-cn@daeuniverse; then
			warn "包含中文 LuCI 语言包的安装失败，重试仅安装 honk 与 luci-app-honk..."
			apk add honk@daeuniverse luci-app-honk@daeuniverse || die "apk 安装 honk 失败，请检查 daeuniverse 软件源与内核版本"
		fi
		[ -x "$HONK_CORE" ] || die "honk 安装后未找到 $HONK_CORE"
		[ -x "$HONK_INIT" ] || warn "honk 安装后未找到 $HONK_INIT（服务脚本）"
	else
		ensure_honk_dependencies_debian
		mkdir -p /etc/apt/sources.list.d /usr/share/keyrings || die "无法创建 APT 配置目录"
		say "下载 Dae Universe APT 源与签名密钥..."
		fetch_file "$HONK_APT_SOURCES_URL" "$HONK_APT_SOURCES_FILE" 60 || die "下载 Dae Universe APT 源配置失败"
		grep -q 'daeuniverse.pages.dev/apt' "$HONK_APT_SOURCES_FILE" || die "APT 源配置内容异常（未包含 daeuniverse 软件源地址）"
		chmod 0644 "$HONK_APT_SOURCES_FILE"
		fetch_file "$HONK_APT_KEY_URL" "$HONK_APT_KEY_FILE" 60 || die "下载 Dae Universe APT 签名密钥失败"
		chmod 0644 "$HONK_APT_KEY_FILE"
		say "更新 APT 索引并安装 honk..."
		DEBIAN_FRONTEND=noninteractive apt-get update || die "apt-get update 失败，请检查网络与 Dae Universe 软件源"
		DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends honk || die "apt 安装 honk 失败，请检查内核版本（需 ≥ 6.12）与软件源"
		[ -x "$HONK_CORE" ] || die "honk 安装后未找到 $HONK_CORE"
	fi
}

honk_subscription_url_ok() {
	case "$1" in
		http://?*|https://?*) ;;
		*) return 1 ;;
	esac
	if printf '%s' "$1" | grep -q "[[:space:]']"; then return 1; fi
	return 0
}

prompt_for_honk_subscription() {
	# prompt_for_honk_subscription <output-file>; URL is written to a root-only file.
	local outfile="$1" url="" attempts=0
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-${OP_SINGBOX_SUBSCRIPTION_URL:-}}}"
	if [ -n "$url" ]; then
		honk_subscription_url_ok "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白或单引号）"
		printf '%s\n' "$url" > "$outfile" || die "写入订阅地址临时文件失败"
		chmod 0600 "$outfile" 2>/dev/null || true
		return 0
	fi
	if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
		die "首次安装 honk 需要订阅地址：交互运行会提示输入，非交互请设置 PROXY_INSTALL_SUBSCRIPTION_URL"
	fi
	while [ "$attempts" -lt 3 ]; do
		attempts=$((attempts + 1))
		printf '\n[proxy-install] honk 首次配置：请输入订阅 URL（写入 /etc/honk/config.dae，输入会显示以便核对）\n' > /dev/tty
		printf '订阅 URL: ' > /dev/tty
		url=""
		IFS= read -r url < /dev/tty || url=""
		if honk_subscription_url_ok "$url"; then
			printf '%s\n' "$url" > "$outfile" || die "写入订阅地址临时文件失败"
			chmod 0600 "$outfile" 2>/dev/null || true
			return 0
		fi
		warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白或单引号），请重试"
	done
	die "未输入有效的订阅 URL，honk 安装已中止"
}

detect_honk_lan_iface() {
	local iface=""
	if [ -n "${PROXY_INSTALL_HONK_LAN_IFACE+x}" ]; then
		iface="$PROXY_INSTALL_HONK_LAN_IFACE"
		case "$iface" in
			none|direct) iface="" ;;
		esac
		printf '%s' "$iface"
		return 0
	fi
	if [ "$PLATFORM" = "openwrt" ]; then
		if command -v uci >/dev/null 2>&1; then
			iface=$(uci -q get network.lan.device 2>/dev/null || true)
			[ -n "$iface" ] || iface=$(uci -q get network.lan.ifname 2>/dev/null || true)
			iface="${iface%% *}"
		fi
		if [ -z "$iface" ] && [ -d /sys/class/net/br-lan ]; then iface="br-lan"; fi
	else
		if [ -d /sys/class/net/br-lan ]; then
			iface="br-lan"
		elif [ -d /sys/class/net/br0 ]; then
			iface="br0"
		fi
	fi
	if [ -z "$iface" ]; then
		if [ -r /dev/tty ] && [ -w /dev/tty ]; then
			printf '\n[proxy-install] 未能自动识别 honk 的 LAN 接口。当前接口：\n' > /dev/tty
			ip -o link show 2>/dev/null | awk -F': ' '{ sub(/@.*/, "", $2); if ($2 != "lo") print "  " $2 }' > /dev/tty 2>/dev/null || true
			while :; do
				printf '请输入 LAN 接口名（格式：如 br-lan 或 eth0；多个用英文逗号分隔，如 br-lan,eth1；直接回车=仅本机出站）: ' > /dev/tty
				iface=""
				if ! IFS= read -r iface < /dev/tty; then
					printf '\n' > /dev/tty
					iface=""
					break
				fi
				iface=$(printf '%s' "$iface" | tr -d '[:space:]')
				case "$iface" in
					""|none|direct)
						iface=""
						break ;;
				esac
				if printf '%s' "$iface" | grep -Eq '^[A-Za-z0-9_][A-Za-z0-9_.:@-]*(,[A-Za-z0-9_][A-Za-z0-9_.:@-]*)*$'; then
					break
				fi
				warn "LAN 接口格式无效：请输入单个接口名（如 br-lan），或多个用英文逗号分隔（如 br-lan,eth1）；不能包含空格或其它符号"
			done
		else
			warn "未能自动识别 LAN 接口；honk 将采用仅本机出站模式（不拦截 LAN 转发）。可在 /etc/honk/config.dae 填写 lan_interface"
			iface=""
		fi
	fi
	case "$iface" in
		none|direct) iface="" ;;
	esac
	printf '%s' "$iface"
}

prepare_honk_config() {
	local data_dir sub_url="" lan_iface geo_prefix tmp line old_ifs item
	if [ "$PLATFORM" = "openwrt" ]; then data_dir="/etc/honk"; else data_dir="/var/lib/honk"; fi
	if [ -f "$HONK_CONFIG" ]; then
		if [ "${PROXY_INSTALL_HONK_REPLACE_CONFIG:-0}" = "1" ]; then
			say "PROXY_INSTALL_HONK_REPLACE_CONFIG=1：备份后将用标准模板重建 $HONK_CONFIG"
		else
			say "检测到现有 honk 配置，保留不覆盖：$HONK_CONFIG（如需按标准模板重建请设置 PROXY_INSTALL_HONK_REPLACE_CONFIG=1）"
			return 0
		fi
	fi
	[ -f "$ASSET_DIR/honk/config.dae" ] || die "缺少 honk 配置模板：$ASSET_DIR/honk/config.dae"
	prompt_for_honk_subscription "$WORK_DIR/honk-subscription-url"
	sub_url=$(cat "$WORK_DIR/honk-subscription-url" 2>/dev/null || true)
	rm -f "$WORK_DIR/honk-subscription-url"
	[ -n "$sub_url" ] || die "未获取到有效的订阅 URL"
	lan_iface=$(detect_honk_lan_iface)
	if [ -n "$lan_iface" ]; then
		old_ifs="$IFS"
		IFS=","
		for item in $lan_iface; do
			[ -n "$item" ] || continue
			if [ ! -d "/sys/class/net/$item" ]; then
				warn "指定的 LAN 接口 $item 当前不存在；请安装后检查 $HONK_CONFIG 的 lan_interface"
			fi
		done
		IFS="$old_ifs"
	fi
	geo_prefix="${PROXY_PREFIX:-https://gh-proxy.com/}"
	mkdir -p "$HONK_DIR" "$data_dir" || die "无法创建 honk 目录"
	chmod 0700 "$HONK_DIR" "$data_dir" 2>/dev/null || true
	tmp="${HONK_CONFIG}.proxy-install.$$"
	awk -v suburl="$sub_url" -v lan="$lan_iface" -v data="$data_dir" -v geo="$geo_prefix" -v port="$HONK_API_PORT" '
		function repl(s, key, val,   out, i) {
			out = ""
			while ((i = index(s, key)) > 0) {
				out = out substr(s, 1, i - 1) val
				s = substr(s, i + length(key))
			}
			return out s
		}
		{
			if (index($0, "__LAN_IFACE__") > 0) {
				if (lan == "") {
					print "    # lan_interface 未设置：仅拦截本机出站流量（如需拦截 LAN 转发流量，请改为 lan_interface: <接口名>）"
				} else {
					print repl($0, "__LAN_IFACE__", lan)
				}
				next
			}
			line = $0
			line = repl(line, "__SUBSCRIPTION_URL__", suburl)
			line = repl(line, "__DATA_DIR__", data)
			line = repl(line, "__GEO_PROXY__", geo)
			line = repl(line, "__HONK_API_PORT__", port)
			print line
		}
	' "$ASSET_DIR/honk/config.dae" > "$tmp" || { rm -f "$tmp"; die "生成 honk 配置失败"; }
	if grep -q '__[A-Z_]*__' "$tmp"; then
		rm -f "$tmp"
		die "honk 配置模板占位符未完全替换"
	fi
	chmod 0600 "$tmp" || { rm -f "$tmp"; die "设置 honk 配置权限失败"; }
	mv -f "$tmp" "$HONK_CONFIG" || { rm -f "$tmp"; die "写入 honk 配置失败"; }
	if [ -n "$lan_iface" ]; then
		say "已生成 honk 标准配置：$HONK_CONFIG（LAN 接口：$lan_iface；订阅：sub；URL 不写入脚本日志）"
	else
		say "已生成 honk 标准配置：$HONK_CONFIG（未设置 LAN 接口，仅本机出站；订阅：sub；URL 不写入脚本日志）"
	fi
}

honk_data_dir() {
	local d=""
	if [ -r "$HONK_CONFIG" ]; then
		d=$(sed -n "s/^[[:space:]]*data_dir:[[:space:]]*'\\([^']*\\)'.*/\\1/p" "$HONK_CONFIG" | head -n 1)
		if [ -z "$d" ]; then
			d=$(sed -n 's/^[[:space:]]*data_dir:[[:space:]]*"\([^"]*\)".*/\1/p' "$HONK_CONFIG" | head -n 1)
		fi
	fi
	if [ -z "$d" ]; then
		if [ "$PLATFORM" = "openwrt" ]; then d="/etc/honk"; else d="/var/lib/honk"; fi
	fi
	printf '%s' "$d"
}

reset_honk_doona_auth() {
	# doona stores the administrator account, login state and runtime cache in
	# <data_dir>/state/honk.db*. Remove it on install so the first visit to the
	# doona panel requires creating a new administrator account.
	local data_dir state_dir db removed=0
	data_dir=$(honk_data_dir)
	state_dir="${data_dir%/}/state"
	if [ -d "$state_dir" ]; then
		for db in "$state_dir/honk.db" "$state_dir/honk.db-wal" "$state_dir/honk.db-shm"; do
			if [ -e "$db" ] && rm -f "$db"; then removed=1; fi
		done
	fi
	if [ "$removed" = 1 ]; then
		say "已清除 doona 账号与登录状态（$state_dir/honk.db*）：首次访问面板需重新创建管理员"
	fi
}

verify_honk_panel() {
	[ -n "${WORK_DIR:-}" ] || return 1
	fetch_file "http://127.0.0.1:${HONK_API_PORT}/ui/" "$WORK_DIR/doona-check.html" 5
}

wait_for_honk_panel() {
	local n=0
	while [ "$n" -lt 30 ]; do
		if verify_honk_panel; then return 0; fi
		sleep 1
		n=$((n + 1))
	done
	return 1
}

do_mihomo() {
	if [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || die "Debian/Ubuntu 安装 mihomo 需要 systemd（systemctl 未找到）"
		[ -d /run/systemd/system ] || die "当前未由 systemd 启动（如容器/WSL）；无法安装/管理 mihomo 服务"
	fi
	ensure_dependencies
	check_space 180000
	check_route
	prepare_workdir
	init_backup
	say "备份现有文件到 $BACKUP_DIR"
	snapshot_path "$MIHOMO_DIR" "mihomo-etc"
	snapshot_path "$MIHOMO_BIN" "mihomo.bin"
	snapshot_path "$MIHOMO_RULES_UPDATER" "proxy-install-mihomo-update-rules"
	snapshot_path "/etc/sysctl.d/99-singbox.conf" "99-singbox.conf"
	snapshot_path "$PI_LAUNCHER_SCRIPT" "proxy-install-install.sh"
	snapshot_path "$PI_BIN" "proxy-install-pi"
	if [ "$PLATFORM" = "openwrt" ]; then
		snapshot_path "$MIHOMO_INIT" "mihomo.init"
		snapshot_path "/etc/rc.d/S99mihomo" "mihomo.rc.d"
		snapshot_path "$MIHOMO_LUCI_BASE/main.js" "luci-mihomo-main.js"
		snapshot_path "$MIHOMO_LUCI_CTL" "mihomo-ctl"
		snapshot_path "$MIHOMO_LUCI_MENU" "luci-app-mihomo.menu.json"
		snapshot_path "$MIHOMO_LUCI_ACL" "luci-app-mihomo.acl.json"
		if [ -x "$MIHOMO_INIT" ] && "$MIHOMO_INIT" enabled >/dev/null 2>&1; then WAS_ENABLED=1; else WAS_ENABLED=0; fi
	else
		snapshot_path "$MIHOMO_SYSTEMD" "mihomo.service"
		snapshot_path "/etc/systemd/system/multi-user.target.wants/mihomo.service" "mihomo-wants.service"
		snapshot_path "$MIHOMO_WAIT_WAN" "mihomo-wait-wan"
		if systemctl is-enabled --quiet mihomo.service >/dev/null 2>&1; then WAS_ENABLED=1; else WAS_ENABLED=0; fi
	fi
	if mihomo_running; then WAS_RUNNING=1; else WAS_RUNNING=0; fi
	if singbox_running; then SINGBOX_WAS_RUNNING=1; else SINGBOX_WAS_RUNNING=0; fi
	if singbox_enabled; then SINGBOX_WAS_ENABLED=1; else SINGBOX_WAS_ENABLED=0; fi
	if honk_running; then HONK_WAS_RUNNING=1; else HONK_WAS_RUNNING=0; fi
	if honk_enabled; then HONK_WAS_ENABLED=1; else HONK_WAS_ENABLED=0; fi
	printf 'BACKUP_KIND=mihomo\nWAS_RUNNING=%s\nWAS_ENABLED=%s\nSINGBOX_WAS_RUNNING=%s\nSINGBOX_WAS_ENABLED=%s\nHONK_WAS_RUNNING=%s\nHONK_WAS_ENABLED=%s\n' \
		"$WAS_RUNNING" "$WAS_ENABLED" "$SINGBOX_WAS_RUNNING" "$SINGBOX_WAS_ENABLED" "$HONK_WAS_RUNNING" "$HONK_WAS_ENABLED" > "$BACKUP_DIR/state.env"

	download_mihomo_binary

	ROLLBACK_ARMED=1
	if [ -z "$CONFIG_PACKAGE" ] && [ -f "$MIHOMO_CONFIG" ]; then
		"$WORK_DIR/new-binary/mihomo" -t -f "$MIHOMO_CONFIG" -d "$MIHOMO_DIR" >/dev/null 2>&1 || die "现有 mihomo 配置未通过 mihomo -t，已终止，不改动当前服务"
	fi
	choose_mihomo_ui
	if [ "$WAS_RUNNING" = 1 ]; then
		say "停止正在运行的旧 mihomo 服务..."
		stop_mihomo_engine
	fi
	if [ -n "$CONFIG_PACKAGE" ]; then
		import_mihomo_config_package "$CONFIG_PACKAGE"
	else
		prepare_mihomo_config
	fi
	mkdir -p "$MIHOMO_DIR" || die "无法创建 $MIHOMO_DIR"
	install_file "$SCRIPT_DIR/config/mihomo.example.yaml" "$MIHOMO_DIR/config.example.yaml" 0600
	install_mihomo_ui "$MIHOMO_UI"
	install_mihomo_files
	install_pi_launcher
	"$MIHOMO_BIN" -t -f "$MIHOMO_CONFIG" -d "$MIHOMO_DIR" > "$WORK_DIR/mihomo-check.log" 2>&1 || { cat "$WORK_DIR/mihomo-check.log" >&2; die "mihomo 配置校验失败（mihomo -t）"; }

	if [ -f "$MIHOMO_RULES_UPDATER" ]; then
		say "准备 mihomo 规则集缓存：下载到 /tmp → mihomo -t 校验 → 原子替换（失败不会影响当前配置/服务）"
		if ! sh "$MIHOMO_RULES_UPDATER"; then
			warn "首次 mihomo 规则缓存更新失败；保留当前远程规则配置，安装继续；不会自动重试，可稍后手动运行 $MIHOMO_RULES_UPDATER"
		fi
	fi

	explain_engine_conflict
	if singbox_running || singbox_enabled; then
		say "停止并禁用 sing-box（保留 $SINGBOX_DIR 配置与缓存不变）..."
		stop_singbox_engine
		disable_singbox_engine
	fi
	if honk_running || honk_enabled; then
		say "停止并禁用 honk（保留 $HONK_DIR 配置不变）..."
		stop_honk_engine
		disable_honk_engine
	fi
	disable_dae_for_honk mihomo
	say "启用并启动 mihomo..."
	if ! enable_start_mihomo_engine; then
		die "mihomo 启动失败，请检查日志（OpenWrt: logread；Debian/Ubuntu: journalctl -u mihomo.service）"
	fi
	flush_dnsmasq_cache
	if wait_for_mihomo_panel; then
		say "Clash 面板已响应：http://127.0.0.1:${MIHOMO_API_PORT}/ui/"
	else
		warn "mihomo 进程已启动，但本机访问面板 http://127.0.0.1:${MIHOMO_API_PORT}/ui/ 未成功（可能仍在初始化，请稍后手动打开）"
	fi
	if [ "$PLATFORM" = "openwrt" ]; then
		if [ -x /etc/init.d/rpcd ]; then /etc/init.d/rpcd restart >/dev/null 2>&1 || warn "rpcd 重启失败"; fi
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null || true
	fi
	ROLLBACK_ARMED=0
	say "mihomo 安装完成并已激活；备份：$BACKUP_DIR"
	show_mihomo_access_info
}

do_honk() {
	[ -z "$CONFIG_PACKAGE" ] || die "honk 模式不接受 --config"
	if [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || die "Debian/Ubuntu 安装 honk 需要 systemd（systemctl 未找到）"
		[ -d /run/systemd/system ] || die "当前未由 systemd 启动（如容器/WSL）；无法安装/管理 honk 服务"
	fi
	check_honk_prerequisites
	check_space 120000
	check_route
	# Clear stale DNS answers from a previously running engine before downloads.
	if honk_running || singbox_running || mihomo_running; then flush_dnsmasq_cache; fi
	prepare_workdir
	init_backup
	say "备份现有文件到 $BACKUP_DIR"
	if [ "$PLATFORM" = "openwrt" ]; then
		snapshot_path "/etc/apk/keys/daeuniverse.pem" "daeuniverse.pem"
		snapshot_path "/etc/apk/repositories.d/daeuniverse.list" "daeuniverse.list"
		snapshot_path "/etc/config/honk" "uci-honk"
	else
		snapshot_path "$HONK_APT_KEY_FILE" "daeuniverse-archive-goose.gpg"
		snapshot_path "$HONK_APT_SOURCES_FILE" "daeuniverse.sources"
	fi
	snapshot_path "$HONK_CONFIG" "honk-config.dae"
	snapshot_path "/etc/sysctl.d/99-singbox.conf" "99-singbox.conf"
	snapshot_path "$PI_LAUNCHER_SCRIPT" "proxy-install-install.sh"
	snapshot_path "$PI_BIN" "proxy-install-pi"
	if honk_running; then WAS_RUNNING=1; else WAS_RUNNING=0; fi
	if honk_enabled; then WAS_ENABLED=1; else WAS_ENABLED=0; fi
	if singbox_running; then SINGBOX_WAS_RUNNING=1; else SINGBOX_WAS_RUNNING=0; fi
	if singbox_enabled; then SINGBOX_WAS_ENABLED=1; else SINGBOX_WAS_ENABLED=0; fi
	if mihomo_running; then MIHOMO_WAS_RUNNING=1; else MIHOMO_WAS_RUNNING=0; fi
	if mihomo_enabled; then MIHOMO_WAS_ENABLED=1; else MIHOMO_WAS_ENABLED=0; fi
	printf 'BACKUP_KIND=honk\nWAS_RUNNING=%s\nWAS_ENABLED=%s\nSINGBOX_WAS_RUNNING=%s\nSINGBOX_WAS_ENABLED=%s\nMIHOMO_WAS_RUNNING=%s\nMIHOMO_WAS_ENABLED=%s\n' \
		"$WAS_RUNNING" "$WAS_ENABLED" "$SINGBOX_WAS_RUNNING" "$SINGBOX_WAS_ENABLED" "$MIHOMO_WAS_RUNNING" "$MIHOMO_WAS_ENABLED" > "$BACKUP_DIR/state.env"

	ROLLBACK_ARMED=1
	install_honk_packages
	prepare_honk_config
	if honk_running; then
		say "停止正在运行的 honk，以清除旧 doona 登录状态..."
		stop_honk_engine
	fi
	reset_honk_doona_auth
	install_file "$ASSET_DIR/sysctl/99-singbox.conf" "/etc/sysctl.d/99-singbox.conf" 0644
	if command -v sysctl >/dev/null 2>&1; then
		sysctl -p /etc/sysctl.d/99-singbox.conf >/dev/null 2>&1 || warn "sysctl 设置应用返回非零（当前内核可能已设置）"
	fi

	explain_engine_conflict
	if singbox_running || singbox_enabled; then
		say "停止并禁用 sing-box（保留 $SINGBOX_DIR 配置与缓存不变）..."
		stop_singbox_engine
		disable_singbox_engine
	fi
	if mihomo_running || mihomo_enabled; then
		say "停止并禁用 mihomo（保留 $MIHOMO_DIR 配置与面板不变）..."
		stop_mihomo_engine
		disable_mihomo_engine
	fi
	disable_dae_for_honk honk
	say "启用并启动 honk..."
	if ! enable_start_honk_engine; then
		die "honk 启动失败，请检查日志（OpenWrt: logread；Debian/Ubuntu: journalctl -u honk.service）"
	fi
	flush_dnsmasq_cache
	if wait_for_honk_panel; then
		say "doona 面板已响应：http://127.0.0.1:${HONK_API_PORT}/ui/"
	else
		warn "honk 进程已启动，但本机访问 doona 面板 http://127.0.0.1:${HONK_API_PORT}/ui/ 未成功（可能仍在初始化，请稍后手动打开）"
	fi
	if [ "$PLATFORM" = "openwrt" ]; then
		if [ -x /etc/init.d/rpcd ]; then /etc/init.d/rpcd restart >/dev/null 2>&1 || warn "rpcd 重启失败"; fi
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null || true
	fi
	install_pi_launcher
	ROLLBACK_ARMED=0
	say "honk 安装完成并已激活；备份：$BACKUP_DIR"
	show_honk_access_info
}

do_full() {
	if [ "$PLATFORM" = "debian" ]; then
		command -v systemctl >/dev/null 2>&1 || die "Debian/Ubuntu 全量安装需要 systemd（systemctl 未找到）"
		[ -d /run/systemd/system ] || die "当前未由 systemd 启动（如容器/WSL）；请在 systemd 环境运行，或仅使用 Yacd 相关模式"
	fi
	ensure_dependencies
	check_space 180000
	check_route
	prepare_workdir
	init_backup
	say "备份现有文件到 $BACKUP_DIR"
	snapshot_path "/etc/singbox" "singbox-etc"
	snapshot_path "$SB_BIN" "sing-box.bin"
	snapshot_path "/etc/sysctl.d/99-singbox.conf" "99-singbox.conf"
	snapshot_path "/root/singbox_backup/backup.sh" "backup.sh"
	snapshot_path "$RULES_UPDATER" "proxy-install-update-rules"
	snapshot_path "$PI_LAUNCHER_SCRIPT" "proxy-install-install.sh"
	snapshot_path "$PI_BIN" "proxy-install-pi"
	if [ "$PLATFORM" = "openwrt" ]; then
		snapshot_path "$SB_INIT" "sing-box.init"
		snapshot_path "/etc/crontabs/root" "crontab-root"
		snapshot_path "$LUCI_BASE/main.js" "luci-main.js"
		snapshot_path "$LUCI_CTL" "singbox-ctl"
		snapshot_path "$LUCI_MENU" "luci-menu.json"
		snapshot_path "$LUCI_ACL" "luci-acl.json"
		if [ -x "$SB_INIT" ] && "$SB_INIT" enabled >/dev/null 2>&1; then WAS_ENABLED=1; else WAS_ENABLED=0; fi
	else
		snapshot_path "/etc/systemd/system/sing-box.service" "sing-box.service"
		snapshot_path "/etc/systemd/system/multi-user.target.wants/sing-box.service" "sing-box-wants.service"
		snapshot_path "/usr/local/libexec/singbox-wait-wan" "singbox-wait-wan"
		snapshot_path "/etc/cron.d/proxy-install-backup" "proxy-install-backup.cron"
		if systemctl is-enabled --quiet sing-box.service >/dev/null 2>&1; then WAS_ENABLED=1; else WAS_ENABLED=0; fi
	fi
	if pidof sing-box >/dev/null 2>&1; then WAS_RUNNING=1; else WAS_RUNNING=0; fi
	if honk_running; then HONK_WAS_RUNNING=1; else HONK_WAS_RUNNING=0; fi
	if honk_enabled; then HONK_WAS_ENABLED=1; else HONK_WAS_ENABLED=0; fi
	if mihomo_running; then MIHOMO_WAS_RUNNING=1; else MIHOMO_WAS_RUNNING=0; fi
	if mihomo_enabled; then MIHOMO_WAS_ENABLED=1; else MIHOMO_WAS_ENABLED=0; fi
	printf 'BACKUP_KIND=singbox\nWAS_RUNNING=%s\nWAS_ENABLED=%s\nHONK_WAS_RUNNING=%s\nHONK_WAS_ENABLED=%s\nMIHOMO_WAS_RUNNING=%s\nMIHOMO_WAS_ENABLED=%s\n' \
		"$WAS_RUNNING" "$WAS_ENABLED" "$HONK_WAS_RUNNING" "$HONK_WAS_ENABLED" "$MIHOMO_WAS_RUNNING" "$MIHOMO_WAS_ENABLED" > "$BACKUP_DIR/state.env"

	download_binary

	# Install configuration/static UI into a staging attempt only after all
	# downloads passed. Existing config/cache is never rewritten.
	ROLLBACK_ARMED=1
	if [ -z "$CONFIG_PACKAGE" ] && [ -f "$SINGBOX_DIR/config.json" ]; then
		"$WORK_DIR/new-binary/sing-box" check -c "$SINGBOX_DIR/config.json" >/dev/null 2>&1 || die "现有配置未通过 sing-box check，已终止，不改动当前服务"
	fi
	if [ "$HONK_WAS_RUNNING" = 1 ] || [ "$HONK_WAS_ENABLED" = 1 ]; then
		explain_engine_conflict
		say "停止并禁用 honk（保留 $HONK_DIR 配置不变，可随时切回）..."
		stop_honk_engine
		disable_honk_engine
	fi
	if [ "$MIHOMO_WAS_RUNNING" = 1 ] || [ "$MIHOMO_WAS_ENABLED" = 1 ]; then
		explain_engine_conflict
		say "停止并禁用 mihomo（保留 $MIHOMO_DIR 配置与面板不变，可随时切回）..."
		stop_mihomo_engine
		disable_mihomo_engine
	fi
	stop_old_service_if_running

	prepare_singbox_dir
	install_full_files
	install_pi_launcher
	# Full install always (re)applies the icon style; this is idempotent.
	if [ -f "$SINGBOX_DIR/ui/index.html" ]; then
		inject_yacd
	fi
	report_multilan_coverage "$SINGBOX_DIR/config.json"
	if [ -x "$RULES_UPDATER" ]; then
		say "准备规则集缓存：下载到 /tmp → 完整验证 → 原子替换（失败不会影响当前配置/服务）"
		if ! "$RULES_UPDATER"; then
			warn "首次规则缓存更新失败；保留当前 remote/local 规则配置，安装继续；不会自动重试，可稍后手动运行 $RULES_UPDATER"
		fi
	fi

	if [ "$CONFIG_DEPLOYED" = 1 ]; then
		"$SB_BIN" check -c "$SINGBOX_DIR/config.json" > "$WORK_DIR/check.log" 2>&1 || { cat "$WORK_DIR/check.log" >&2; die "sing-box check 失败"; }
	fi
	if [ "$WAIT_FOR_SUBSCRIPTION" = 1 ]; then
		warn "OpenWrt 初始配置已生成，但尚未添加订阅；sing-box 未启用、未启动。"
		warn "请打开 LuCI → 服务 → sing-box → 添加订阅（勾选加入现有 providers 分组），保存后手动点击启动。"
		warn "首次启动前不会拉取订阅；服务启动、保存配置和后续热加载由 LuCI 完成。"
	elif [ "$CONFIG_DEPLOYED" = 1 ]; then
		if [ "$PLATFORM" = "openwrt" ]; then
			"$SB_INIT" enable || die "启用 sing-box 开机自启失败"
			"$SB_INIT" start || die "启动 sing-box 服务失败"
			wait_for_singbox || die "sing-box 启动超时，请检查 logread"
		else
			systemctl daemon-reload || die "systemctl daemon-reload 失败"
			systemctl enable sing-box.service || die "启用 sing-box 开机自启失败"
			systemctl start sing-box.service || die "启动 sing-box 服务失败"
			wait_for_singbox || die "sing-box 启动超时，请检查 journalctl -u sing-box"
		fi
		sleep 1
		if [ "$PLATFORM" = "openwrt" ]; then
			pidof sing-box >/dev/null 2>&1 || die "sing-box 启动后退出，请检查 logread"
		else
			pidof sing-box >/dev/null 2>&1 || die "sing-box 启动后退出，请检查 journalctl -u sing-box"
		fi
		flush_dnsmasq_cache
		say "sing-box 运行中，PID: $(pidof sing-box)"
	else
		warn "全量组件已安装，但未部署真实 config.json；sing-box 服务未启用/未启动。"
		if [ "$PLATFORM" = "openwrt" ]; then
			warn "请用 --config <私有配置包> 重新运行全量安装，或手动放置 $SINGBOX_DIR/config.json 后执行：$SB_INIT enable && $SB_INIT start"
		else
			warn "请用 --config <私有配置包> 重新运行全量安装，或手动放置 $SINGBOX_DIR/config.json 后执行：systemctl enable --now sing-box.service"
		fi
	fi
	ROLLBACK_ARMED=0
	remove_legacy_runtime_names
	say "全量安装完成。备份：$BACKUP_DIR"
}

do_yacd() {
	[ -z "$CONFIG_PACKAGE" ] || die "yacd 模式不接受 --config"
	prepare_workdir
	init_backup
	snapshot_path "$SINGBOX_DIR/ui/index.html" "index.html"
	snapshot_path "$SINGBOX_DIR/ui/sw.js" "sw.js"
	snapshot_path "$SINGBOX_DIR/ui/assets/policy-icons" "policy-icons"
	ROLLBACK_ARMED=1
	inject_yacd
	ROLLBACK_ARMED=0
	say "Yacd 图标注入完成；未修改 sing-box 二进制、配置或运行状态。备份：$BACKUP_DIR"
	say "请刷新/重新打开 Yacd 页面。以后 Yacd 更新只需重新运行：sh install.sh yacd"
}

do_yacd_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "yacd-update 模式不接受 --config"
	[ -d "$SINGBOX_DIR" ] || die "未找到 $SINGBOX_DIR，请先运行 full 安装"
	prepare_workdir
	init_backup
	say "备份现有 Yacd 到 $BACKUP_DIR"
	snapshot_path "$SINGBOX_DIR/ui" "yacd-before-update"
	ROLLBACK_ARMED=1
	download_yacd_archive

	YACD_STAGE="$SINGBOX_DIR/.ui-yacd-new.$$"
	rm -rf "$YACD_STAGE"
	mkdir -p "$YACD_STAGE" || die "无法创建 Yacd 暂存目录"
	cp -a "$YACD_NEW_SRC/." "$YACD_STAGE/" || die "准备新版 Yacd 失败"
	# metacubexd is supplied separately from Yacd. Keep it when replacing the
	# Yacd-managed root files with a fresh upstream gh-pages snapshot.
	if [ -d "$SINGBOX_DIR/ui/metacubexd" ] && [ ! -e "$YACD_STAGE/metacubexd" ]; then
		cp -a "$SINGBOX_DIR/ui/metacubexd" "$YACD_STAGE/metacubexd" || die "保留 metacubexd 失败"
	fi
	say "替换 Yacd 前端文件并恢复策略组图标..."
	rm -rf "$SINGBOX_DIR/ui" || die "移除旧 Yacd 失败"
	mv "$YACD_STAGE" "$SINGBOX_DIR/ui" || die "切换新版 Yacd 失败"
	inject_yacd
	ROLLBACK_ARMED=0
	say "Yacd 更新完成，图标已自动恢复；sing-box 二进制、配置和运行状态均未改动。备份：$BACKUP_DIR"
	say "请刷新/重新打开 Yacd 页面；旧版缓存顽固时清除该站点 Service Worker 后再刷新。"
}

do_rules_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "rules 模式不接受 --config"
	[ -x "$RULES_UPDATER" ] || die "未找到 $RULES_UPDATER；请先运行 full 安装"
	say "手动更新规则集：下载到 /tmp → 完整校验 → 原子替换（不创建定时任务）"
	if "$RULES_UPDATER"; then
		say "规则集更新完成；sing-box 配置字段、服务手动控制方式均未改变"
	else
		die "规则集更新失败；现有配置、规则文件和服务均保持不变"
	fi
}

mihomo_provider_list() {
	awk '
		{ sub(/\r$/, "") }
		/^[A-Za-z0-9_.-]+:/ {
			sec = $0
			sub(/:.*/, "", sec)
			next
		}
		sec == "proxy-providers" && /^  [A-Za-z0-9_.-]+[ \t]*:/ {
			line = $0
			sub(/^  /, "", line)
			sub(/[ \t]*:.*/, "", line)
			print line
		}
	' "$1"
}

mihomo_provider_tag_available() {
	local cfg="$1" tag="$2"
	printf '%s' "$tag" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9_.-]{0,31}$' || return 1
	case "$tag" in
		DIRECT|REJECT|REJECT-DROP|PASS|COMPATIBLE|GLOBAL) return 1 ;;
	esac
	if mihomo_provider_list "$cfg" | grep -Fxq "$tag"; then return 1; fi
	if grep -Fxq "  - name: $tag" "$cfg"; then return 1; fi
	return 0
}

probe_mihomo_subscription_url() {
	# Fetch the subscription into the root-only work directory and require a
	# recognizable Clash YAML or V2Ray share-link list.
	local url="$1" out="${WORK_DIR}/mihomo-subscription-probe.yaml"
	[ -n "${WORK_DIR:-}" ] || return 1
	fetch_file "$url" "$out" 60 || return 1
	[ -s "$out" ] || return 1
	if grep -qiE '<!DOCTYPE|<html' "$out"; then return 1; fi
	if grep -qE '^[[:space:]]*[Pp]roxies[[:space:]]*:' "$out"; then
		if grep -qE '^[[:space:]]*[Pp]roxies[[:space:]]*:[[:space:]]*\[\][[:space:]]*$' "$out"; then return 1; fi
		return 0
	fi
	if grep -qE '^(vmess|vless|trojan|ss|ssr|hysteria2?|tuic|socks5?|http)://' "$out"; then return 0; fi
	if command -v base64 >/dev/null 2>&1; then
		if base64 -d "$out" 2>/dev/null | grep -qE '^(vmess|vless|trojan|ss|ssr|hysteria2?|tuic|socks5?|http)://'; then return 0; fi
	fi
	return 1
}

build_mihomo_add_provider_candidate() {
	# build_mihomo_add_provider_candidate <config> <tag> <yaml-escaped-url> <candidate>
	local cfg="$1" tag="$2" url_esc="$3" out="$4"
	MIHOMO_CFG="$cfg" MIHOMO_TAG="$tag" MIHOMO_URL="$url_esc" awk '
		BEGIN {
			cfg = ENVIRON["MIHOMO_CFG"]
			tag = ENVIRON["MIHOMO_TAG"]
			url = ENVIRON["MIHOMO_URL"]
			n = 0
			while ((getline line < cfg) > 0) {
				sub(/\r$/, "", line)
				lines[++n] = line
			}
			close(cfg)
			block = "  " tag ":\n" \
				"    type: http\n" \
				"    interval: 1800\n" \
				"    health-check:\n" \
				"      enable: true\n" \
				"      url: https://www.gstatic.com/generate_204\n" \
				"      interval: 300\n" \
				"    proxy: DIRECT\n" \
				"    url: \"" url "\"\n"
			idx = 0
			for (i = 1; i <= n; i++) {
				if (lines[i] ~ /^proxy-providers:[ \t]*$/) { idx = i; break }
			}
			if (idx > 0) {
				end = n + 1
				for (i = idx + 1; i <= n; i++) {
					if (lines[i] ~ /^[A-Za-z0-9_.-]+:/) { end = i; break }
				}
				last = end - 1
				while (last > idx && (lines[last] ~ /^[ \t]*$/ || lines[last] ~ /^[ \t]*#/)) last--
				for (i = 1; i <= last; i++) print lines[i]
				printf "%s", block
				for (i = last + 1; i <= n; i++) print lines[i]
			} else {
				ins = n + 1
				for (i = 1; i <= n; i++) {
					if (lines[i] ~ /^proxy-groups:[ \t]*$/) { ins = i; break }
				}
				for (i = 1; i < ins; i++) print lines[i]
				print "proxy-providers:"
				printf "%s", block
				for (i = ins; i <= n; i++) print lines[i]
			}
		}
	' > "$out"
}

build_mihomo_delete_provider_candidate() {
	# build_mihomo_delete_provider_candidate <config> <tag> <candidate>
	local cfg="$1" tag="$2" out="$3"
	MIHOMO_CFG="$cfg" MIHOMO_TAG="$tag" awk '
		BEGIN {
			cfg = ENVIRON["MIHOMO_CFG"]
			tag = ENVIRON["MIHOMO_TAG"]
			n = 0
			while ((getline line < cfg) > 0) {
				sub(/\r$/, "", line)
				lines[++n] = line
			}
			close(cfg)
			start = 0
			end = n + 1
			for (i = 1; i <= n; i++) {
				if (lines[i] ~ /^[A-Za-z0-9_.-]+:/) {
					k = lines[i]
					sub(/:.*/, "", k)
					if (k == "proxy-providers") {
						start = i
						for (j = i + 1; j <= n; j++) {
							if (lines[j] ~ /^[A-Za-z0-9_.-]+:/) { end = j; break }
						}
						break
					}
				}
			}
			in_use = 0
			skip = 0
			for (i = 1; i <= n; i++) {
				line = lines[i]
				if (start > 0 && i > start && i < end) {
					if (line ~ /^  [A-Za-z0-9_.-]+[ \t]*:/) {
						nm = line
						sub(/^  /, "", nm)
						sub(/[ \t]*:.*/, "", nm)
						skip = (nm == tag)
					}
					if (skip) {
						if (line ~ /^  / || line ~ /^[ \t]*$/) continue
						skip = 0
					}
					print line
					continue
				}
				if (line ~ /^[ \t]+use:[ \t]*$/) {
					in_use = 1
					print line
					continue
				}
				if (in_use && line ~ /^[ \t]+- [A-Za-z0-9_.-]+[ \t]*$/) {
					item = line
					sub(/^[ \t]+- /, "", item)
					sub(/[ \t]+$/, "", item)
					if (item == tag) continue
					print line
					continue
				}
				if (in_use) in_use = 0
				print line
			}
		}
	' > "$out"
}

do_mihomo_sub_add() {
	[ -z "$CONFIG_PACKAGE" ] || die "mihomo-sub-add 模式不接受 --config"
	mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
	[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
	[ -x "$MIHOMO_BIN" ] || die "未找到 mihomo 可执行文件"
	prepare_workdir
	local cfg="$MIHOMO_CONFIG" tag="" url="" url_esc suggested n=2 attempts=0 was_running=0 was_enabled=0
	local list="$WORK_DIR/mihomo-providers.list" candidate="$WORK_DIR/mihomo-subscription-added.yaml"
	mihomo_provider_list "$cfg" > "$list" || die "读取 mihomo 订阅列表失败"
	suggested="sub"
	while grep -Fxq "$suggested" "$list" || grep -Fxq "  - name: $suggested" "$cfg"; do suggested="sub$n"; n=$((n + 1)); done
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		mihomo_provider_tag_available "$cfg" "$tag" || die "订阅标签格式无效、已存在、与策略组同名或为保留名"
	else
		if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
			die "添加订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG 和 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 添加 mihomo 订阅：标签只允许字母、数字、点、下划线、连字符\n' > /dev/tty
			printf '订阅标签 [%s]: ' "$suggested" > /dev/tty
			tag=""
			IFS= read -r tag < /dev/tty || tag=""
			[ -n "$tag" ] || tag="$suggested"
			if mihomo_provider_tag_available "$cfg" "$tag"; then break; fi
			warn "标签格式无效、已存在、与策略组同名或为保留名，请重试"
			tag=""
		done
		[ -n "$tag" ] || die "未输入有效的订阅标签，操作已取消"
	fi
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-${OP_SINGBOX_SUBSCRIPTION_URL:-}}}"
	if [ -n "$url" ]; then
		valid_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白）"
	else
		attempts=0
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 请输入订阅 “%s” 的 URL（输入会显示以便核对）\n' "$tag" > /dev/tty
			printf '订阅 URL: ' > /dev/tty
			url=""
			IFS= read -r url < /dev/tty || url=""
			if valid_subscription_url "$url"; then break; fi
			url=""
			warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白），请重试"
		done
		[ -n "$url" ] || die "未输入有效的订阅 URL，操作已取消"
	fi
	say "预检订阅地址：下载节点列表到临时目录并验证（终端输入会显示，脚本日志不记录 URL）"
	if ! probe_mihomo_subscription_url "$url"; then
		rm -f "$WORK_DIR/mihomo-subscription-probe.yaml"
		die "订阅预检失败：地址超时、返回 HTTP 错误或不是有效的 Clash/V2Ray 节点列表；未修改配置"
	fi
	rm -f "$WORK_DIR/mihomo-subscription-probe.yaml"
	url_esc=$(printf '%s' "$url" | sed 's/\\/\\\\/g; s/"/\\"/g')
	if command -v pidof >/dev/null 2>&1 && pidof mihomo >/dev/null 2>&1; then was_running=1; fi
	if mihomo_enabled; then was_enabled=1; fi
	init_backup
	snapshot_path "$cfg" "config.yaml"
	printf 'BACKUP_KIND=mihomo\nWAS_RUNNING=%s\nWAS_ENABLED=%s\n' "$was_running" "$was_enabled" > "$BACKUP_DIR/state.env"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_mihomo_add_provider_candidate "$cfg" "$tag" "$url_esc" "$candidate" || die "生成添加订阅候选配置失败"
	"$MIHOMO_BIN" -t -f "$candidate" -d "$MIHOMO_DIR" > "$WORK_DIR/mihomo-sub-check.log" 2>&1 || {
		cat "$WORK_DIR/mihomo-sub-check.log" >&2
		die "候选配置未通过 mihomo -t，原配置未替换"
	}
	install_file "$candidate" "$cfg" 0600
	say "配置校验通过并已原子保存"
	if [ "$was_running" = 1 ]; then
		if ! reload_mihomo_stable; then
			recover_failed_mihomo_change
			die "添加订阅失败：热加载后 mihomo 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "mihomo 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "mihomo 当前未运行，配置已保存；请手动执行：systemctl start mihomo"
		else
			say "mihomo 当前未运行，配置已保存；请手动执行：$MIHOMO_INIT start"
		fi
	fi
	say "订阅已添加：$tag（URL 输入时显示，不写入脚本日志）；策略组 include-all 会自动包含新节点"
}

do_mihomo_sub_del() {
	[ -z "$CONFIG_PACKAGE" ] || die "mihomo-sub-del 模式不接受 --config"
	mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
	[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
	[ -x "$MIHOMO_BIN" ] || die "未找到 mihomo 可执行文件"
	prepare_workdir
	local cfg="$MIHOMO_CONFIG" count tag="" choice list="$WORK_DIR/mihomo-providers.list" i p was_running=0 was_enabled=0
	local candidate="$WORK_DIR/mihomo-subscription-removed.yaml"
	mihomo_provider_list "$cfg" > "$list" || die "读取 mihomo 订阅列表失败"
	count=$(awk 'END { print NR }' "$list")
	if [ "$count" -le 1 ]; then
		die "当前只有 ${count} 个 proxy-provider；至少保留一个，不能删除最后一个订阅"
	fi
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		grep -Fxq "$tag" "$list" || die "未找到名为 “$tag” 的订阅"
	else
		if [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
			die "删除订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG"
		fi
		i=0
		printf '\n[proxy-install] 删除 mihomo 订阅：请选择要移除的 proxy-provider\n' > /dev/tty
		while IFS= read -r p; do
			i=$((i + 1))
			printf '  %s) %s\n' "$i" "$p" > /dev/tty
		done < "$list"
		printf '  0) 取消\n  请选择 [0-%s]（q 取消）: ' "$i" > /dev/tty
		if ! read_choice; then
			printf '\n' > /dev/tty
			say "已取消删除订阅"
			return 0
		fi
		choice="$CHOICE"
		case "$choice" in
			0|q|"") say "已取消删除订阅"; return 0 ;;
			*[!0-9]*) die "无效选择：$choice" ;;
		esac
		if [ "$choice" -lt 1 ] || [ "$choice" -gt "$i" ]; then die "无效选择：$choice"; fi
		tag=$(sed -n "${choice}p" "$list")
	fi
	if command -v pidof >/dev/null 2>&1 && pidof mihomo >/dev/null 2>&1; then was_running=1; fi
	if mihomo_enabled; then was_enabled=1; fi
	init_backup
	snapshot_path "$cfg" "config.yaml"
	printf 'BACKUP_KIND=mihomo\nWAS_RUNNING=%s\nWAS_ENABLED=%s\n' "$was_running" "$was_enabled" > "$BACKUP_DIR/state.env"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_mihomo_delete_provider_candidate "$cfg" "$tag" "$candidate" || die "生成删除订阅候选配置失败"
	"$MIHOMO_BIN" -t -f "$candidate" -d "$MIHOMO_DIR" > "$WORK_DIR/mihomo-sub-check.log" 2>&1 || {
		cat "$WORK_DIR/mihomo-sub-check.log" >&2
		die "候选配置未通过 mihomo -t，原配置未替换"
	}
	install_file "$candidate" "$cfg" 0600
	say "配置校验通过并已原子保存"
	if [ "$was_running" = 1 ]; then
		if ! reload_mihomo_stable; then
			recover_failed_mihomo_change
			die "删除订阅失败：热加载后 mihomo 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "mihomo 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "mihomo 当前未运行，配置已保存；请手动执行：systemctl start mihomo"
		else
			say "mihomo 当前未运行，配置已保存；请手动执行：$MIHOMO_INIT start"
		fi
	fi
	say "订阅已删除：$tag；已从 proxy-providers 和策略组 use 引用中移除"
}

do_mihomo_ui() {
	[ -z "$CONFIG_PACKAGE" ] || die "mihomo-ui 模式不接受 --config"
	mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
	[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
	if [ -z "${PROXY_INSTALL_MIHOMO_UI:-}" ] && ! tty_available; then
		die "非交互切换 mihomo 面板需要设置 PROXY_INSTALL_MIHOMO_UI=metacubexd|yacd|zashboard"
	fi
	local current="" src=""
	if [ -r "$MIHOMO_DIR/ui.name" ]; then
		IFS= read -r current < "$MIHOMO_DIR/ui.name" || true
	fi
	choose_mihomo_ui
	if [ -z "$MIHOMO_UI" ]; then MIHOMO_UI="${current:-$MIHOMO_UI_DEFAULT}"; fi
	case "$MIHOMO_UI" in
		metacubexd) src="$ASSET_DIR/ui-base/metacubexd" ;;
		yacd) src="$ASSET_DIR/ui-base" ;;
		zashboard) src="$ASSET_DIR/ui-zashboard" ;;
		*) die "未知 mihomo 面板：$MIHOMO_UI" ;;
	esac
	[ -f "$src/index.html" ] || die "缺少面板资源：$src/index.html（请先联网运行 update-script 或重新下载源码包）"
	if [ "$MIHOMO_UI" = "$current" ] && [ -f "$MIHOMO_DIR/ui/index.html" ] && [ -f "$MIHOMO_DIR/ui.name" ]; then
		say "mihomo 面板已是 $(mihomo_ui_label "$MIHOMO_UI")，无需切换"
		return 0
	fi
	prepare_workdir
	init_backup
	snapshot_path "$MIHOMO_DIR/ui" "mihomo-ui"
	snapshot_path "$MIHOMO_DIR/ui.name" "mihomo-ui.name"
	ROLLBACK_ARMED=1
	install_mihomo_ui "$MIHOMO_UI"
	ROLLBACK_ARMED=0
	say "mihomo 面板已切换为 $(mihomo_ui_label "$MIHOMO_UI")；刷新 http://<LAN IP>:${MIHOMO_API_PORT}/ui/ 即可（浏览器缓存请强制刷新）"
}

do_mihomo_rules_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "mihomo-rules 模式不接受 --config"
	mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
	[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
	local updater="$MIHOMO_RULES_UPDATER"
	if [ ! -f "$updater" ] && [ -f "$ASSET_DIR/rules/proxy-install-mihomo-update-rules" ]; then
		updater="$ASSET_DIR/rules/proxy-install-mihomo-update-rules"
		say "未找到已安装的规则更新器，改用源码包自带更新器：$updater"
	fi
	[ -f "$updater" ] || die "未找到 $MIHOMO_RULES_UPDATER；请先运行：sh install.sh mihomo"
	say "手动更新 mihomo 规则集：下载到 /tmp → mihomo -t 校验 → 原子替换（不创建定时任务）"
	if sh "$updater"; then
		say "mihomo 规则集更新完成；服务手动控制方式未改变"
	else
		die "mihomo 规则集更新失败；现有配置、规则文件和服务均保持不变"
	fi
}

cleanup_removed_mihomo_rules() {
	# Remove only rule cache files that were in the previous managed manifest
	# and are neither in the new manifest nor referenced by the new config.
	local candidate="$1" desired="$2" old_manifest="$3"
	[ -f "$old_manifest" ] || return 0
	awk -F '\t' -v OFS='\t' '
		NR == FNR { wanted[$1] = 1; next }
		NF && $0 !~ /^#/ && !($1 in wanted) { print $5 "\t" $1 }
	' "$desired" "$old_manifest" > "$WORK_DIR/template-obsolete.tsv" || return 0
	local file tag
	while IFS="$(printf '\t')" read -r file tag; do
		[ -n "$file" ] || continue
		case "$file" in */*|*..*|.*) warn "跳过异常缓存名：$file"; continue ;; esac
		grep -Fq "./rules/$file" "$candidate" && continue
		if [ -f "$MIHOMO_DIR/rules/$file" ] && [ ! -L "$MIHOMO_DIR/rules/$file" ]; then
			rm -f "$MIHOMO_DIR/rules/$file" && say "已移除模板不再使用的规则缓存：$file（原 $tag）"
		fi
	done < "$WORK_DIR/template-obsolete.tsv"
}

do_mihomo_template_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "mihomo-template-update 模式不接受 --config"
	local cfg="$MIHOMO_CONFIG"
	local old_tpl="$MIHOMO_DIR/config.example.yaml"
	local new_tpl="$SCRIPT_DIR/config/mihomo.example.yaml"
	local filter="$SCRIPT_DIR/config/merge-mihomo-template.awk"
	local manifest="$MIHOMO_DIR/rules.sources.tsv"
	local rules_dir="$MIHOMO_DIR/rules"
	local updater="$MIHOMO_RULES_UPDATER"
	if [ ! -f "$updater" ] && [ -f "$ASSET_DIR/rules/proxy-install-mihomo-update-rules" ]; then
		updater="$ASSET_DIR/rules/proxy-install-mihomo-update-rules"
		say "未找到已安装的规则更新器，改用源码包自带更新器：$updater"
	fi
	[ -f "$cfg" ] || die "未找到 $cfg，请先运行 mihomo 安装"
	[ -f "$old_tpl" ] || die "未找到已安装的旧模板 $old_tpl，无法识别受管策略组；请勿手工删除该文件"
	[ -f "$new_tpl" ] || die "新配置模板缺失：$new_tpl"
	[ -f "$filter" ] || die "模板合并规则缺失：$filter"
	[ -x "$MIHOMO_BIN" ] || die "未找到 mihomo 可执行文件"
	[ -f "$updater" ] || die "未找到 $updater；请先运行 mihomo 安装"
	command -v awk >/dev/null 2>&1 || die "未找到 awk"
	prepare_workdir
	local was_running=0 was_enabled=0 local_mode=0 need_rules=0 geo_prefix tmp
	if pidof mihomo >/dev/null 2>&1; then was_running=1; fi
	if mihomo_enabled; then was_enabled=1; fi
	init_backup
	snapshot_path "$cfg" "config.yaml"
	snapshot_path "$old_tpl" "config.example.yaml"
	if [ -e "$manifest" ]; then snapshot_path "$manifest" "rules.sources.tsv"; fi
	printf 'BACKUP_KIND=mihomo\nWAS_RUNNING=%s\nWAS_ENABLED=%s\n' "$was_running" "$was_enabled" > "$BACKUP_DIR/state.env"
	ROLLBACK_ARMED=1
	say "备份原配置、模板和规则清单到 $BACKUP_DIR"

	geo_prefix="${PROXY_PREFIX:-https://gh-proxy.com/}"
	case "$geo_prefix" in
		*/) ;;
		*) geo_prefix="${geo_prefix}/" ;;
	esac
	local desired="$WORK_DIR/template-desired.tsv"
	sh "$updater" manifest "$new_tpl" "$geo_prefix" > "$desired" || die "无法从新模板生成规则清单"
	[ -s "$desired" ] || die "新模板规则清单为空"
	awk -F "$(printf '\t')" '
		NF != 5 || $1 == "" || $1 ~ /[^A-Za-z0-9_.-]/ || $1 ~ /\.\./ { bad = 1 }
		$5 == "" || $5 !~ /^[A-Za-z0-9_.-]+$/ || $5 ~ /^\./ || $5 ~ /\.\./ { bad = 1 }
		{ if (seen[$1]++) bad = 1 }
		END { exit bad ? 1 : 0 }
	' "$desired" || die "新模板规则清单格式无效或存在重复标签"

	if [ -s "$manifest" ]; then local_mode=1; fi
	if [ "$local_mode" = 1 ]; then
		local tag _beh _fmt _url file
		while IFS="$(printf '\t')" read -r tag _beh _fmt _url file; do
			[ -n "$tag" ] || continue
			[ -s "$rules_dir/$file" ] || need_rules=1
		done < "$desired"
		awk 'NF && $0 !~ /^#/' "$manifest" | LC_ALL=C sort > "$WORK_DIR/template-manifest.current"
		LC_ALL=C sort "$desired" > "$WORK_DIR/template-manifest.desired"
		cmp -s "$WORK_DIR/template-manifest.current" "$WORK_DIR/template-manifest.desired" || need_rules=1
	fi

	if [ "$local_mode" = 1 ] && [ "$need_rules" = 1 ]; then
		local union="$WORK_DIR/template-rule-union.tsv"
		awk -F '\t' '
			NR == FNR { wanted[$1] = 1; next }
			NF && $0 !~ /^#/ && !($1 in wanted) { print }
		' "$desired" "$manifest" > "$union" || die "无法生成模板规则并集清单"
		cat "$desired" >> "$union" || die "无法准备模板规则清单"
		[ -s "$union" ] || die "模板规则并集清单为空"
		say "新模板需要未缓存规则集：先下载并验证规则缓存（旧配置暂不替换）..."
		install_file "$union" "$manifest" 0600
		if ! sh "$updater" > "$WORK_DIR/template-rules-update.log" 2>&1; then
			tail -n 8 "$WORK_DIR/template-rules-update.log" >&2 || true
			die "新模板规则下载/校验失败；已恢复旧模板、旧清单和配置"
		fi
		say "新模板所需规则集已下载并校验"
	fi

	local candidate="$WORK_DIR/template.new.yaml"
	awk -v live="$cfg" -v old="$old_tpl" -v new="$new_tpl" \
		-v geo_prefix="$geo_prefix" -v api_port="$MIHOMO_API_PORT" \
		-v local_mode="$local_mode" -v desired="$desired" \
		-f "$filter" > "$candidate" || die "合并新模板策略组和规则失败"
	if grep -q '__[A-Z_][A-Z0-9_]*__' "$candidate"; then
		die "合并后的 mihomo 配置仍包含未替换占位符"
	fi

	awk '!/^[ \t]*#/ && NF { sub(/\r$/, ""); print }' "$cfg" > "$WORK_DIR/template-live.norm"
	awk '!/^[ \t]*#/ && NF { sub(/\r$/, ""); print }' "$candidate" > "$WORK_DIR/template-new.norm"
	if cmp -s "$WORK_DIR/template-live.norm" "$WORK_DIR/template-new.norm"; then
		install_file "$new_tpl" "$old_tpl" 0600
		if [ "$local_mode" = 1 ]; then install_file "$desired" "$manifest" 0600; fi
		ROLLBACK_ARMED=0
		say "策略组和规则已是最新模板，无需修改配置或重启服务；已同步已安装模板文件"
		if [ "$local_mode" = 1 ] && [ -f "$BACKUP_DIR/files/rules.sources.tsv" ]; then
			cleanup_removed_mihomo_rules "$candidate" "$desired" "$BACKUP_DIR/files/rules.sources.tsv"
		fi
		return 0
	fi

	say "模板差异：策略组、规则、规则集与 DNS 等受管配置将按新模板更新"
	say "保留 proxy-providers（订阅）、API 密码、面板地址及自定义策略组/规则/规则集"
	install_file "$candidate" "$cfg" 0600
	install_file "$new_tpl" "$old_tpl" 0600
	if [ "$local_mode" = 1 ]; then install_file "$desired" "$manifest" 0600; fi
	if [ "$was_running" = 1 ]; then
		if ! reload_mihomo_stable; then
			recover_failed_mihomo_change
			die "模板更新失败：热加载后 mihomo 未保持运行，已回滚原配置"
		fi
		say "mihomo 已热加载并保持运行"
	else
		if [ "$PLATFORM" = "debian" ]; then
			say "mihomo 当前未运行，配置已保存；请手动执行：systemctl start mihomo"
		else
			say "mihomo 当前未运行，配置已保存；请手动执行：$MIHOMO_INIT start"
		fi
	fi
	ROLLBACK_ARMED=0
	if [ "$local_mode" = 1 ] && [ -f "$BACKUP_DIR/files/rules.sources.tsv" ]; then
		cleanup_removed_mihomo_rules "$candidate" "$desired" "$BACKUP_DIR/files/rules.sources.tsv"
	fi
	say "mihomo 配置模板更新完成；备份在 $BACKUP_DIR"
}

detect_active_engine() {
	local running="" count=0 enabled_sb=0 enabled_hk=0 enabled_mh=0 inst_sb=0 inst_hk=0 inst_mh=0
	if singbox_running; then running="singbox"; count=$((count + 1)); fi
	if honk_running; then running="honk"; count=$((count + 1)); fi
	if mihomo_running; then running="mihomo"; count=$((count + 1)); fi
	if [ "$count" -eq 1 ]; then printf '%s' "$running"; return 0; fi
	if [ "$count" -gt 1 ]; then return 1; fi
	if singbox_enabled; then enabled_sb=1; fi
	if honk_enabled; then enabled_hk=1; fi
	if mihomo_enabled; then enabled_mh=1; fi
	count=$((enabled_sb + enabled_hk + enabled_mh))
	if [ "$count" -eq 1 ]; then
		if [ "$enabled_sb" = 1 ]; then printf 'singbox'; fi
		if [ "$enabled_hk" = 1 ]; then printf 'honk'; fi
		if [ "$enabled_mh" = 1 ]; then printf 'mihomo'; fi
		return 0
	fi
	if singbox_installed; then inst_sb=1; fi
	if honk_installed; then inst_hk=1; fi
	if mihomo_installed; then inst_mh=1; fi
	count=$((inst_sb + inst_hk + inst_mh))
	if [ "$count" -eq 1 ]; then
		if [ "$inst_sb" = 1 ]; then printf 'singbox'; fi
		if [ "$inst_hk" = 1 ]; then printf 'honk'; fi
		if [ "$inst_mh" = 1 ]; then printf 'mihomo'; fi
		return 0
	fi
	return 1
}

do_update_config() {
	[ -z "$CONFIG_PACKAGE" ] || die "update-config 模式不接受 --config"
	local eng
	eng=$(detect_active_engine 2>/dev/null || true)
	case "$eng" in
		singbox) do_template_update ;;
		mihomo) do_mihomo_template_update ;;
		honk) die "honk 不支持更新配置模板" ;;
		*) die "无法判断当前代理内核（未运行/未启用或存在多个）；请直接运行 template-update 或 mihomo-template-update" ;;
	esac
}

build_update_subscription_candidate() {
	# build_update_subscription_candidate <config> <tag> <url> <candidate>
	local cfg="$1" tag="$2" url="$3" out="$4"
	jq --arg tag "$tag" --arg url "$url" '
		.providers = ((.providers // []) | map(if .tag == $tag then .url = $url else . end))
	' "$cfg" > "$out" || die "生成更新订阅候选配置失败（jq）"
}

do_sub_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "update-subscription 模式不接受 --config"
	[ -f "$SINGBOX_DIR/config.json" ] || die "未找到 $SINGBOX_DIR/config.json，请先运行 full 安装"
	[ -x "$SB_BIN" ] || die "未找到 sing-box 可执行文件"
	prepare_workdir
	local cfg="$SINGBOX_DIR/config.json" count tag="" url="" choice list="$WORK_DIR/provider-tags.list" i p was_running=0 attempts=0
	count=$(jq -r '(.providers // []) | length' "$cfg" 2>/dev/null || echo 0)
	[ "$count" -gt 0 ] || die "当前没有订阅 provider；请先用 sub-add 添加订阅"
	jq -r '.providers[]?.tag' "$cfg" > "$list" || die "读取订阅列表失败"
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		grep -Fxq "$tag" "$list" || die "未找到 tag 为 “$tag” 的订阅"
	elif [ "$count" = 1 ]; then
		tag=$(sed -n '1p' "$list")
	else
		if ! tty_available; then
			die "更新订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG 和 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		i=0
		printf '\n[proxy-install] 更新 sing-box 订阅：请选择要更新的 provider\n' > /dev/tty
		while IFS= read -r p; do
			i=$((i + 1))
			printf '  %s) %s\n' "$i" "$p" > /dev/tty
		done < "$list"
		printf '  0) 取消\n  请选择 [0-%s]（q 取消）: ' "$i" > /dev/tty
		if ! read_choice; then
			printf '\n' > /dev/tty
			say "已取消更新订阅"
			return 0
		fi
		choice="$CHOICE"
		case "$choice" in
			0|q|"") say "已取消更新订阅"; return 0 ;;
			*[!0-9]*) die "无效选择：$choice" ;;
		esac
		if [ "$choice" -lt 1 ] || [ "$choice" -gt "$i" ]; then die "无效选择：$choice"; fi
		tag=$(sed -n "${choice}p" "$list")
	fi
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-}}"
	if [ -n "$url" ]; then
		valid_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白）"
	else
		if ! tty_available; then
			die "非交互更新订阅需要设置 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		attempts=0
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 请输入订阅 “%s” 的新 URL（输入会显示以便核对）\n' "$tag" > /dev/tty
			printf '订阅 URL: ' > /dev/tty
			url=""
			IFS= read -r url < /dev/tty || url=""
			if valid_subscription_url "$url"; then break; fi
			url=""
			warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白），请重试"
		done
		[ -n "$url" ] || die "未输入有效的订阅 URL，操作已取消"
	fi
	say "预检订阅地址：下载节点列表到临时目录并验证（终端输入会显示，脚本日志不记录 URL）"
	if ! probe_subscription_url "$url"; then
		rm -f "$WORK_DIR/subscription-probe.json"
		die "订阅预检失败：地址超时、返回 HTTP 错误或没有有效节点列表；未修改配置"
	fi
	rm -f "$WORK_DIR/subscription-probe.json"
	if command -v pidof >/dev/null 2>&1 && pidof sing-box >/dev/null 2>&1; then was_running=1; fi
	init_backup
	snapshot_path "$cfg" "config.json"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_update_subscription_candidate "$cfg" "$tag" "$url" "$WORK_DIR/subscription-updated.json"
	apply_subscription_candidate "$WORK_DIR/subscription-updated.json"
	if [ "$was_running" = 1 ]; then
		if ! reload_singbox_stable; then
			recover_failed_subscription_change
			die "更新订阅失败：热加载后 sing-box 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "sing-box 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "sing-box 当前未运行，配置已保存；请手动执行：systemctl start sing-box"
		else
			say "sing-box 当前未运行，配置已保存；请手动执行：$SB_INIT start"
		fi
	fi
	say "订阅已更新：$tag（URL 输入时显示，不写入脚本日志）"
}

build_mihomo_update_provider_candidate() {
	# build_mihomo_update_provider_candidate <config> <tag> <yaml-escaped-url> <candidate>
	local cfg="$1" tag="$2" url_esc="$3" out="$4"
	MIHOMO_CFG="$cfg" MIHOMO_TAG="$tag" MIHOMO_URL="$url_esc" awk '
		function replace_inline(line, url,   p, pre, rest, q) {
			if (!match(line, /url[ \t]*:[ \t]*/)) return line
			pre = substr(line, 1, RSTART + RLENGTH - 1)
			rest = substr(line, RSTART + RLENGTH)
			if (substr(rest, 1, 1) == "\"") {
				rest = substr(rest, 2)
				q = index(rest, "\"")
				if (q > 0) rest = substr(rest, q + 1)
				else rest = ""
			} else if (match(rest, /[,}]/)) {
				rest = substr(rest, RSTART)
			} else {
				rest = ""
			}
			return pre "\"" url "\"" rest
		}
		BEGIN {
			cfg = ENVIRON["MIHOMO_CFG"]
			tag = ENVIRON["MIHOMO_TAG"]
			url = ENVIRON["MIHOMO_URL"]
			n = 0
			while ((getline line < cfg) > 0) {
				sub(/\r$/, "", line)
				lines[++n] = line
			}
			close(cfg)
			start = 0
			end = n + 1
			for (i = 1; i <= n; i++) {
				if (lines[i] ~ /^[A-Za-z0-9_.-]+:/) {
					k = lines[i]
					sub(/:.*/, "", k)
					if (k == "proxy-providers") {
						start = i
						for (j = i + 1; j <= n; j++) {
							if (lines[j] ~ /^[A-Za-z0-9_.-]+:/) { end = j; break }
						}
						break
					}
				}
			}
			if (start == 0) { print "proxy-providers section not found" > "/dev/stderr"; exit 2 }
			in_target = 0
			replaced = 0
			for (i = 1; i <= n; i++) {
				line = lines[i]
				if (i > start && i < end) {
					if (line ~ /^  [A-Za-z0-9_.-]+[ \t]*:/) {
						nm = line
						sub(/^  /, "", nm)
						sub(/[ \t]*:.*/, "", nm)
						in_target = (nm == tag)
						if (in_target && index(line, "{") > 0) {
							newline = replace_inline(line, url)
							if (newline != line) replaced = 1
							print newline
							in_target = 0
							continue
						}
						print line
						continue
					}
					if (in_target && line ~ /^    url[ \t]*:/) {
						p = match(line, /^[ \t]*/)
						print substr(line, 1, RLENGTH) "url: \"" url "\""
						replaced = 1
						continue
					}
				}
				print line
			}
			if (!replaced) { print "provider url not found for " tag > "/dev/stderr"; exit 3 }
		}
	' > "$out"
}

do_mihomo_sub_update() {
	[ -z "$CONFIG_PACKAGE" ] || die "update-subscription 模式不接受 --config"
	mihomo_installed || die "尚未安装 mihomo（$MIHOMO_BIN 不存在）；请先运行：sh install.sh mihomo"
	[ -f "$MIHOMO_CONFIG" ] || die "未找到 mihomo 配置 $MIHOMO_CONFIG；请先运行：sh install.sh mihomo"
	[ -x "$MIHOMO_BIN" ] || die "未找到 mihomo 可执行文件"
	prepare_workdir
	local cfg="$MIHOMO_CONFIG" count tag="" url="" url_esc choice list="$WORK_DIR/mihomo-providers.list" i p
	local was_running=0 was_enabled=0 attempts=0 candidate="$WORK_DIR/mihomo-subscription-updated.yaml"
	mihomo_provider_list "$cfg" > "$list" || die "读取 mihomo 订阅列表失败"
	count=$(awk 'END { print NR }' "$list")
	[ "$count" -gt 0 ] || die "当前没有 proxy-provider；请先用 mihomo-sub-add 添加订阅"
	tag="${PROXY_INSTALL_SUB_TAG:-${SINGBOX_INSTALL_SUB_TAG:-}}"
	if [ -n "$tag" ]; then
		grep -Fxq "$tag" "$list" || die "未找到名为 “$tag” 的订阅"
	elif [ "$count" = 1 ]; then
		tag=$(sed -n '1p' "$list")
	else
		if ! tty_available; then
			die "更新订阅需要交互终端，或设置 PROXY_INSTALL_SUB_TAG 和 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		i=0
		printf '\n[proxy-install] 更新 mihomo 订阅：请选择要更新的 proxy-provider\n' > /dev/tty
		while IFS= read -r p; do
			i=$((i + 1))
			printf '  %s) %s\n' "$i" "$p" > /dev/tty
		done < "$list"
		printf '  0) 取消\n  请选择 [0-%s]（q 取消）: ' "$i" > /dev/tty
		if ! read_choice; then
			printf '\n' > /dev/tty
			say "已取消更新订阅"
			return 0
		fi
		choice="$CHOICE"
		case "$choice" in
			0|q|"") say "已取消更新订阅"; return 0 ;;
			*[!0-9]*) die "无效选择：$choice" ;;
		esac
		if [ "$choice" -lt 1 ] || [ "$choice" -gt "$i" ]; then die "无效选择：$choice"; fi
		tag=$(sed -n "${choice}p" "$list")
	fi
	url="${PROXY_INSTALL_SUBSCRIPTION_URL:-${SINGBOX_INSTALL_SUBSCRIPTION_URL:-${OP_SINGBOX_SUBSCRIPTION_URL:-}}}"
	if [ -n "$url" ]; then
		valid_subscription_url "$url" || die "PROXY_INSTALL_SUBSCRIPTION_URL 格式无效（需要 http:// 或 https://，且不含空白）"
	else
		if ! tty_available; then
			die "非交互更新订阅需要设置 PROXY_INSTALL_SUBSCRIPTION_URL"
		fi
		attempts=0
		while [ "$attempts" -lt 3 ]; do
			attempts=$((attempts + 1))
			printf '\n[proxy-install] 请输入订阅 “%s” 的新 URL（输入会显示以便核对）\n' "$tag" > /dev/tty
			printf '订阅 URL: ' > /dev/tty
			url=""
			IFS= read -r url < /dev/tty || url=""
			if valid_subscription_url "$url"; then break; fi
			url=""
			warn "订阅 URL 格式无效（需要 http:// 或 https://，且不含空白），请重试"
		done
		[ -n "$url" ] || die "未输入有效的订阅 URL，操作已取消"
	fi
	say "预检订阅地址：下载节点列表到临时目录并验证（终端输入会显示，脚本日志不记录 URL）"
	if ! probe_mihomo_subscription_url "$url"; then
		rm -f "$WORK_DIR/mihomo-subscription-probe.yaml"
		die "订阅预检失败：地址超时、返回 HTTP 错误或不是有效的 Clash/V2Ray 节点列表；未修改配置"
	fi
	rm -f "$WORK_DIR/mihomo-subscription-probe.yaml"
	url_esc=$(printf '%s' "$url" | sed 's/\\/\\\\/g; s/"/\\"/g')
	if command -v pidof >/dev/null 2>&1 && pidof mihomo >/dev/null 2>&1; then was_running=1; fi
	if mihomo_enabled; then was_enabled=1; fi
	init_backup
	snapshot_path "$cfg" "config.yaml"
	printf 'BACKUP_KIND=mihomo\nWAS_RUNNING=%s\nWAS_ENABLED=%s\n' "$was_running" "$was_enabled" > "$BACKUP_DIR/state.env"
	ROLLBACK_ARMED=1
	say "备份原配置到 $BACKUP_DIR"
	build_mihomo_update_provider_candidate "$cfg" "$tag" "$url_esc" "$candidate" || die "无法更新订阅 URL（仅支持 proxy-providers 中的 url 字段）"
	"$MIHOMO_BIN" -t -f "$candidate" -d "$MIHOMO_DIR" > "$WORK_DIR/mihomo-sub-check.log" 2>&1 || {
		cat "$WORK_DIR/mihomo-sub-check.log" >&2
		die "候选配置未通过 mihomo -t，原配置未替换"
	}
	install_file "$candidate" "$cfg" 0600
	say "配置校验通过并已原子保存"
	if [ "$was_running" = 1 ]; then
		if ! reload_mihomo_stable; then
			recover_failed_mihomo_change
			die "更新订阅失败：热加载后 mihomo 未保持运行，已回滚到原配置"
		fi
		ROLLBACK_ARMED=0
		say "mihomo 已热加载并保持运行"
	else
		ROLLBACK_ARMED=0
		if [ "$PLATFORM" = "debian" ]; then
			say "mihomo 当前未运行，配置已保存；请手动执行：systemctl start mihomo"
		else
			say "mihomo 当前未运行，配置已保存；请手动执行：$MIHOMO_INIT start"
		fi
	fi
	say "订阅 URL 已更新：$tag；策略组 include-all 会自动包含新节点"
}

do_update_subscription() {
	[ -z "$CONFIG_PACKAGE" ] || die "update-subscription 模式不接受 --config"
	local eng
	eng=$(detect_active_engine 2>/dev/null || true)
	case "$eng" in
		singbox) do_sub_update ;;
		mihomo) do_mihomo_sub_update ;;
		honk) die "honk 不支持更新订阅" ;;
		*) die "无法判断当前代理内核（未运行/未启用或存在多个）；请直接运行 sub-add 或 mihomo-sub-add" ;;
	esac
}

do_update_script() {
	[ -z "$CONFIG_PACKAGE" ] || die "update-script 模式不接受 --config"
	local installed="$PI_LAUNCHER_SCRIPT" tmp same=0 url
	prepare_workdir
	tmp="$WORK_DIR/install.sh.latest"
	url="${REPO_URL_INSTALL}?t=$(date +%s)"
	say "更新脚本：从 ${REPO_SLUG}（${REPO_BRANCH}）下载最新 install.sh..."
	if ! fetch_with_mirror "$url" "$tmp" "最新 install.sh" 60 0; then
		die "更新脚本失败：无法下载最新 install.sh（检查网络或 GitHub 加速代理）"
	fi
	[ -s "$tmp" ] || die "更新脚本失败：下载内容为空"
	grep -q '^# proxy-install installer' "$tmp" || die "更新脚本失败：下载内容不是 proxy-install 的 install.sh"
	grep -q '^parse_args()' "$tmp" || die "更新脚本失败：下载内容不是完整的 install.sh"
	grep -q '^require_root()' "$tmp" || die "更新脚本失败：下载内容不是完整的 install.sh"
	grep -q 'update-script) do_update_script' "$tmp" || die "更新脚本失败：下载内容缺少 update-script 模式（可能是旧缓存或代理返回旧版本）"
	grep -q 'update-config) do_update_config' "$tmp" || die "更新脚本失败：下载内容过旧（缺少 update-config 模式）"
	sh -n "$tmp" >/dev/null 2>&1 || die "更新脚本失败：下载的 install.sh 语法校验未通过（可能下载不完整）"

	if [ -f "$installed" ] && command -v cmp >/dev/null 2>&1 && cmp -s "$tmp" "$installed"; then same=1; fi
	if [ "$same" = 1 ] && [ -x "$PI_BIN" ] && grep -Fq "exec sh '$installed'" "$PI_BIN" 2>/dev/null; then
		say "已安装的脚本副本已是最新版本：$installed（$PI_BIN 已指向该脚本），无需更新"
		return 0
	fi

	init_backup
	snapshot_path "$installed" "proxy-install-install.sh"
	snapshot_path "$PI_BIN" "proxy-install-pi"
	ROLLBACK_ARMED=1
	if [ "$same" = 1 ]; then
		say "脚本副本已是最新版本：$installed；刷新 $PI_BIN 快捷命令"
	else
		install_file "$tmp" "$installed" 0755
		say "已更新脚本副本：$installed（新脚本将在下次运行 pi 或重新执行脚本时生效）"
	fi
	install_pi_wrapper
	ROLLBACK_ARMED=0
	say "脚本更新完成；备份：$BACKUP_DIR"
}

# ---------- entry ----------
parse_args "$@"
require_root
check_platform
# Show the engine-selection menu before bootstrapping when no mode was supplied.
# GitHub proxy selection inside the sing-box menu persists immediately and is
# applied to the source-package download within the same invocation.
if [ -z "$MODE" ]; then
	while [ -z "$MODE" ]; do
		choose_main_menu
	done
fi
if [ "$MODE" = "proxy" ]; then
	manage_proxy
	exit 0
fi
case "$MODE" in
	sub-add|sub-del|switch-singbox|switch-honk|switch-mihomo|mihomo-sub-add|mihomo-sub-del|update-script|update-subscription|\
	restart-singbox|stop-singbox|status-singbox|restart-honk|stop-honk|status-honk|restart-mihomo|stop-mihomo|status-mihomo) ;;
	*) bootstrap_if_needed "$@" ;;
esac
case "$MODE" in
	full) do_full ;;
	yacd) do_yacd ;;
	yacd-update) do_yacd_update ;;
	rules) do_rules_update ;;
	sub-add) do_sub_add ;;
	sub-del) do_sub_del ;;
	template-update) do_template_update ;;
	honk) do_honk ;;
	mihomo) do_mihomo ;;
	mihomo-rules) do_mihomo_rules_update ;;
	mihomo-template-update) do_mihomo_template_update ;;
	mihomo-sub-add) do_mihomo_sub_add ;;
	mihomo-sub-del) do_mihomo_sub_del ;;
	mihomo-ui) do_mihomo_ui ;;
	restart-singbox) do_restart_engine singbox ;;
	stop-singbox) do_stop_engine singbox ;;
	status-singbox) show_singbox_status ;;
	restart-honk) do_restart_engine honk ;;
	stop-honk) do_stop_engine honk ;;
	status-honk) show_honk_status ;;
	restart-mihomo) do_restart_engine mihomo ;;
	stop-mihomo) do_stop_engine mihomo ;;
	status-mihomo) show_mihomo_status ;;
	switch-honk) do_switch_engine honk ;;
	switch-singbox) do_switch_engine singbox ;;
	switch-mihomo) do_switch_engine mihomo ;;
	update-script) do_update_script ;;
	update-config) do_update_config ;;
	update-subscription) do_update_subscription ;;
	*) die "无效模式：$MODE" ;;
esac
