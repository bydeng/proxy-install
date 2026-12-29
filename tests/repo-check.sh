#!/bin/sh
# Lightweight repository self-check. Run from a checkout: sh tests/repo-check.sh
set -eu
cd "$(dirname "$0")/.."

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

[ -f install.sh ] || fail "install.sh missing"
[ -f assets/yacd/group-icons.json ] || fail "group-icons.json missing"
[ -f assets/yacd/policy-icons.css ] || fail "policy-icons.css missing"
[ -f assets/systemd/sing-box.service ] || fail "systemd unit missing"
[ -f assets/systemd/singbox-wait-wan ] || fail "systemd WAN wait helper missing"
[ -f assets/debian/proxy-install-backup.cron ] || fail "Debian cron file missing"
[ -f assets/rules/proxy-install-update-rules ] || fail "rule updater missing"
[ ! -e assets/debian/proxy-install-rules.cron ] || fail "rule-update cron asset must not exist"
[ ! -e assets/debian/singbox-install-rules.cron ] || fail "legacy rule-update cron asset must not exist"

# Syntax checks (ash is enough for install.sh).
sh -n install.sh || fail "install.sh syntax"
sh -n assets/systemd/singbox-wait-wan || fail "WAN wait helper syntax"
sh -n assets/rules/proxy-install-update-rules || fail "rule updater syntax"
sh -n assets/luci/singbox-ctl || fail "singbox-ctl syntax"
sh -n assets/luci/mihomo-ctl || fail "mihomo-ctl syntax"
sh -n assets/rules/proxy-install-mihomo-update-rules || fail "mihomo rule updater syntax"
bash -n assets/backup/backup.sh || fail "backup script syntax"
grep -q '^ExecStart=/usr/local/bin/sing-box run -c /etc/singbox/config.json$' assets/systemd/sing-box.service || fail "systemd ExecStart"
grep -q 'PLATFORM="debian"' install.sh || fail "Debian platform detection"
grep -q 'ensure_dependencies_debian' install.sh || fail "Debian dependency helper"

# Mapping must contain exactly 28 groups, 28 distinct icons, and all files present.
mapcount=$(grep -c '"tag":' assets/yacd/group-icons.json || true)
[ "$mapcount" = 28 ] || fail "expected 28 mapped groups, got $mapcount"
iconcount=$(grep -c '"icon":' assets/yacd/group-icons.json || true)
[ "$iconcount" = 28 ] || fail "expected 28 icon entries, got $iconcount"
for f in $(sed -n 's/.*"icon": "\([^"]*\)".*/\1/p' assets/yacd/group-icons.json); do
	[ -s "assets/yacd/policy-icons/$f" ] || fail "missing mapped icon: $f"
done

# Critical corrected mappings: automatic regions use code badges; Google uses
# the multicolor G icon, never the old wordmark.
grep -A1 '"tag": "日本自动"' assets/yacd/group-icons.json | grep -q '"icon": "JP.png"' || fail "JP mapping"
grep -A1 '"tag": "美国自动"' assets/yacd/group-icons.json | grep -q '"icon": "US.png"' || fail "US mapping"
grep -A1 '"tag": "Google"' assets/yacd/group-icons.json | grep -q '"icon": "Google_Search.png"' || fail "Google mapping"
grep -A1 '"tag": "游戏平台"' assets/yacd/group-icons.json | grep -q '"icon": "Steam.png"' || fail "game-platform icon mapping"
if grep -q '"tag": "Steam"' assets/yacd/group-icons.json; then fail "legacy Steam group mapping must be merged into game-platform group"; fi
if grep -q '哔哩哔哩\|bilibili' assets/yacd/group-icons.json assets/yacd/policy-icons.css; then fail "Bilibili policy-group UI must be removed"; fi

# Keep both the legacy Yacd CSS-module selector and the current upstream
# Tailwind card-header selector for every mapped group.
legacy_count=$(grep -c '\[class\*="_cardHeader_"\] > span\[class\*="_name_"\]' assets/yacd/policy-icons.css || true)
tailwind_count=$(grep -c '\[class\*="group/card-header"\] > span\[title=' assets/yacd/policy-icons.css || true)
[ "$legacy_count" = 28 ] || fail "expected 28 legacy selectors, got $legacy_count"
[ "$tailwind_count" = 28 ] || fail "expected 28 Tailwind selectors, got $tailwind_count"
grep -q 'YACD_URL_ARCHIVE' install.sh || fail "missing Yacd update source"
grep -q 'yacd-update)' install.sh || fail "missing yacd-update mode"

# Fresh config has empty provider arrays only; it must not contain a hidden
# direct fallback that could win URLTest after a subscription is imported.
[ "$(grep -c '"providers": \[\]' config/config.example.json || true)" = 17 ] || fail "starter config must have empty providers on root + 16 provider groups"
head -n 5 config/config.example.json | grep -q '"providers": \[\]' || fail "providers must be the first top-level field"
if grep -q 'bootstrap-direct' config/config.example.json install.sh assets/luci/main.js; then fail "bootstrap fallback must not be present"; fi
[ -s config/config.example.json ] || fail "starter config missing"
[ -s config/merge-template.jq ] || fail "template merge filter missing"
if grep -q 'geosite-bilibili\|"哔哩哔哩"' config/config.example.json; then fail "dedicated Bilibili policy group/rules must be removed"; fi
grep -q 'PROXY_INSTALL_API_SECRET' install.sh || fail "missing install-time API secret input"
if grep -q 'API_SECRET.*-ge 8' install.sh; then fail "API secret length restriction must not be enforced"; fi
if grep -q 'read_masked_tty\|stty -echo' install.sh; then fail "API secret and subscription input should remain visible"; fi
grep -q 'WAIT_FOR_SUBSCRIPTION=1' install.sh || fail "missing manual-start state for fresh OpenWrt"
grep -q 'ensure_providers_first' install.sh || fail "providers-first migration missing"

# Unified game-platform selector replaces the Steam-only group. Domestic
# download/CDN rules must be direct; foreign platforms route through the group.
grep -q '"tag": "游戏平台"' config/config.example.json || fail "game-platform selector missing"
grep -q '"outbound": "游戏平台"' config/config.example.json || fail "game-platform route missing"
if grep -q '"outbound": "Steam"' config/config.example.json; then fail "legacy Steam outbound must not remain"; fi
[ "$(grep -c '"outbound": "游戏平台"' config/config.example.json)" = 2 ] || fail "expected two game-platform proxy rules"
for rs in 'geosite-steam' 'geosite-steam@cn' 'geosite-category-games@cn' 'geosite-category-games-cn' 'geosite-category-games-!cn' 'geosite-category-game-platforms-download'; do
	grep -q "\"$rs\"" config/config.example.json || fail "game rule-set missing: $rs"
done
for rs in 'geosite-category-game-platforms-download' 'geosite-category-games@cn' 'geosite-category-games-cn'; do
	grep -A1 "\"rule_set\": \"$rs\"" config/config.example.json | grep -q '"outbound": "直连"' || fail "domestic game rule must be direct: $rs"
done
grep -A1 '"rule_set": "geosite-steam"' config/config.example.json | grep -q '"outbound": "游戏平台"' || fail "Steam non-CN rule must use game-platform group"
# CDN exceptions stay inside the maintained SagerNet category; config must not
# grow an inline domain whitelist or retain the now-redundant @cn subset.
[ "$(grep -c '"steamcontent.com"' config/config.example.json)" = 2 ] || fail "Steam cache suffix supplement must be direct in route and DNS"
if grep -q '"geosite-category-game-platforms-download@cn"' config/config.example.json; then fail "redundant download @cn subset must not remain"; fi
grep -q '"geosite-category-game-platforms-download"' config/config.example.json || fail "official download category must be managed in config and manifest"
# Direct download/domestic rules must precede all Steam/game proxy rules.
line_download=$(grep -nF '"rule_set": "geosite-category-game-platforms-download"' config/config.example.json | head -n 1 | cut -d: -f1)
line_games_cn_direct=$(grep -nF '"rule_set": "geosite-category-games@cn"' config/config.example.json | head -n 1 | cut -d: -f1)
line_games_platforms_cn=$(grep -nF '"rule_set": "geosite-category-games-cn"' config/config.example.json | head -n 1 | cut -d: -f1)
line_steam_proxy=$(grep -nF '"rule_set": "geosite-steam"' config/config.example.json | head -n 1 | cut -d: -f1)
line_steam_cache=$(grep -nF '"steamcontent.com"' config/config.example.json | head -n 1 | cut -d: -f1)
[ "$line_steam_cache" -lt "$line_download" ] && [ "$line_download" -lt "$line_games_cn_direct" ] && [ "$line_games_cn_direct" -lt "$line_games_platforms_cn" ] && [ "$line_games_platforms_cn" -lt "$line_steam_proxy" ] || fail "game direct rules must precede Steam proxy rule"

# Multi-NIC/multi-subnet coverage must stay interface-agnostic.
grep -q '"auto_route": true' config/config.example.json || fail "TUN auto_route missing"
grep -q '"auto_redirect": true' config/config.example.json || fail "TUN auto_redirect missing"
if grep -q -E '"include_interface"|"exclude_interface"' config/config.example.json; then fail "template must not restrict TUN ingress interfaces"; fi
grep -q 'report_multilan_coverage' install.sh || fail "multi-LAN coverage report missing"
grep -q '^net.ipv4.conf.default.forwarding = 1$' assets/sysctl/99-singbox.conf || fail "IPv4 default forwarding missing"
grep -q '^net.ipv6.conf.default.forwarding = 1$' assets/sysctl/99-singbox.conf || fail "IPv6 default forwarding missing"

# Rule-set maintenance is manual-only: keep safe /tmp download + validation,
# but do not install or retain a scheduled rule-update task.
if grep -q '^0 5 \* \* \* ' install.sh assets/debian/*.cron; then fail "scheduled rule-update cron must be removed"; fi
grep -q 'cron.d/proxy-install-rules' install.sh || fail "installer must clean previously scheduled rule cron"
grep -q '/etc/cron.d/singbox-install-rules' install.sh || fail "installer must clean legacy singbox-install rule cron"
grep -q '/etc/cron.d/singbox-install-backup' install.sh || fail "installer must clean legacy singbox-install backup cron"
grep -q 'WORK="/tmp/proxy-install-rules.\$\$"' assets/rules/proxy-install-update-rules || fail "rule downloads must use /tmp"
grep -q 'candidate sing-box check failed' assets/rules/proxy-install-update-rules || fail "rule candidate validation missing"
grep -q 'RULES_UPDATER="/usr/libexec/proxy-install-update-rules"' install.sh || fail "rule updater install path missing"
grep -q 'PI_LAUNCHER_SCRIPT="$PI_LAUNCHER_DIR/install.sh"' install.sh || fail "pi launcher script path missing"
grep -q 'PI_BIN="/usr/bin/pi"' install.sh || fail "OpenWrt pi shortcut path missing"
grep -q 'PI_BIN="/usr/local/bin/pi"' install.sh || fail "Debian/Ubuntu pi shortcut path missing"
grep -q 'install_pi_launcher' install.sh || fail "pi shortcut install routine missing"
grep -q '^install_pi_wrapper()' install.sh || fail "pi wrapper helper missing"
grep -q 'REPO_URL_INSTALL="https://raw.githubusercontent.com/' install.sh || fail "install.sh self-update URL missing"
grep -q '^do_update_script()' install.sh || fail "update-script routine missing"
grep -q 'url="${REPO_URL_INSTALL}?t=$(date +%s)"' install.sh || fail "self-update cache-buster missing"
grep -q 'fetch_with_mirror "$url" "$tmp" "最新 install.sh" 60 0' install.sh || fail "self-update must prefer direct raw download"
grep -q '下载内容过旧' install.sh || fail "self-update stale-download validation missing"
grep -q 'update-script) do_update_script' install.sh || fail "update-script mode dispatch missing"
grep -q 'self-update' install.sh || fail "self-update alias missing"
grep -q '5) MODE=update-script' install.sh || fail "main menu update-script option missing"
grep -q 'sh install.sh update-script' install.sh || fail "usage missing update-script"
grep -q 'update-script|self-update' install.sh || fail "update-script arg parsing missing"
grep -q 'mihomo-sub-del|update-script' install.sh || fail "update-script must skip source bootstrap"
grep -q 'restart-singbox|stop-singbox|status-singbox' install.sh || fail "service control modes must skip source bootstrap"
grep -q '^show_singbox_status()' install.sh || fail "sing-box status routine missing"
grep -q '^check_no_other_engine_active()' install.sh || fail "engine conflict guard missing"
grep -q '^do_restart_engine()' install.sh || fail "engine restart routine missing"
grep -q '^do_stop_engine()' install.sh || fail "engine stop routine missing"
grep -q '^do_mihomo_ui()' install.sh || fail "mihomo panel switch routine missing"
for mode in restart-singbox stop-singbox status-singbox restart-honk stop-honk status-honk restart-mihomo stop-mihomo status-mihomo mihomo-ui mihomo-panel; do
	grep -q "$mode" install.sh || fail "service/panel mode missing: $mode"
done
grep -q 'restart-singbox) do_restart_engine singbox' install.sh || fail "restart-singbox dispatch missing"
grep -q 'stop-singbox) do_stop_engine singbox' install.sh || fail "stop-singbox dispatch missing"
grep -q 'status-singbox) show_singbox_status' install.sh || fail "status-singbox dispatch missing"
grep -q 'restart-honk) do_restart_engine honk' install.sh || fail "restart-honk dispatch missing"
grep -q 'stop-honk) do_stop_engine honk' install.sh || fail "stop-honk dispatch missing"
grep -q 'status-honk) show_honk_status' install.sh || fail "status-honk dispatch missing"
grep -q 'restart-mihomo) do_restart_engine mihomo' install.sh || fail "restart-mihomo dispatch missing"
grep -q 'stop-mihomo) do_stop_engine mihomo' install.sh || fail "stop-mihomo dispatch missing"
grep -q 'status-mihomo) show_mihomo_status' install.sh || fail "status-mihomo dispatch missing"
grep -q 'mihomo-ui) do_mihomo_ui' install.sh || fail "mihomo-ui dispatch missing"
grep -q '5) MODE=template-update' install.sh || fail "sing-box menu template-update option missing"
grep -q '6) MODE=sub-add' install.sh || fail "sing-box menu sub-add option missing"
grep -q '7) MODE=sub-del' install.sh || fail "sing-box menu sub-del option missing"
grep -q '8) MODE=restart-singbox' install.sh || fail "sing-box menu restart option missing"
grep -q '9) MODE=stop-singbox' install.sh || fail "sing-box menu stop option missing"
grep -q '10) show_singbox_status' install.sh || fail "sing-box menu status option missing"
grep -q '11)' install.sh || fail "sing-box menu switch option missing"
grep -q '2) MODE=restart-honk' install.sh || fail "honk menu restart option missing"
grep -q '3) MODE=stop-honk' install.sh || fail "honk menu stop option missing"
grep -q '4) show_honk_status' install.sh || fail "honk menu status option missing"
grep -q '5)' install.sh || fail "honk menu switch option missing"
grep -q '6) MODE=mihomo-ui' install.sh || fail "mihomo menu panel switch option missing"
grep -q '7) MODE=restart-mihomo' install.sh || fail "mihomo menu restart option missing"
grep -q '8) MODE=stop-mihomo' install.sh || fail "mihomo menu stop option missing"
grep -q '9) show_mihomo_status' install.sh || fail "mihomo menu status option missing"
grep -q '6) manage_proxy' install.sh || fail "main menu GitHub proxy option missing"
grep -q '^engine_status_colored()' install.sh || fail "menu status color helper missing"
grep -q '^menu_item()' install.sh || fail "menu item helper missing"
if awk '/^choose_singbox_menu\(\)/,/^}/' install.sh | grep -q 'manage_proxy'; then fail "sing-box menu must not open a third-level proxy menu"; fi
if awk '/^choose_honk_menu\(\)/,/^}/' install.sh | grep -q 'manage_proxy'; then fail "honk menu must not open a third-level proxy menu"; fi
if awk '/^choose_mihomo_menu\(\)/,/^}/' install.sh | grep -q 'manage_proxy'; then fail "mihomo menu must not open a third-level proxy menu"; fi
grep -q '6) manage_proxy' install.sh || fail "main menu must own the GitHub proxy action"
grep -q '^detect_active_engine()' install.sh || fail "active engine detection missing"
grep -q '^do_update_config()' install.sh || fail "update-config routine missing"
grep -q '^do_update_subscription()' install.sh || fail "update-subscription routine missing"
grep -q '^build_update_subscription_candidate()' install.sh || fail "sing-box subscription update builder missing"
grep -q '^build_mihomo_update_provider_candidate()' install.sh || fail "mihomo subscription update builder missing"
grep -q 'update-config) do_update_config' install.sh || fail "update-config dispatch missing"
grep -q 'update-subscription) do_update_subscription' install.sh || fail "update-subscription dispatch missing"
grep -q 'update-config|update-subscription' install.sh || fail "update modes arg parsing missing"
grep -q 'update-script|update-subscription|' install.sh || fail "update-subscription must skip source bootstrap"
grep -Fq 'update) shift; exec sh' install.sh || fail "pi update shortcut missing"
grep -Fq -- '-c) shift; exec sh' install.sh || fail "pi -c shortcut missing"
grep -Fq -- '-s) shift; exec sh' install.sh || fail "pi -s shortcut missing"
grep -q '^# proxy-install installer' install.sh || fail "script header marker missing for self-update validation"
grep -q '手动更新规则集' install.sh || fail "interactive menu rule-update option missing"
grep -q 'rules) do_rules_update' install.sh || fail "rules mode dispatch missing"
grep -q 'GitHub 加速代理' install.sh || fail "interactive menu GitHub proxy option missing"
grep -q 'PROXY_DEFAULT_1="https://github.ddyb.cc/"' install.sh || fail "default GitHub proxy 1 missing"
grep -q 'PROXY_DEFAULT_2="https://ghp.ddyb.cc/"' install.sh || fail "default GitHub proxy 2 missing"
grep -q 'manage_proxy' install.sh || fail "proxy menu handler missing"
grep -q 'GITHUB_PROXY_PREFIX' assets/rules/proxy-install-update-rules || fail "rule updater must honor selected GitHub proxy"
grep -q 'github_proxy_download_target' install.sh || fail "codeload-to-github archive proxy rewrite missing"
grep -q 'MODE=sub-add' install.sh || fail "interactive menu add-subscription option missing"
grep -q 'MODE=sub-del' install.sh || fail "interactive menu delete-subscription option missing"
grep -q 'sub-add) do_sub_add' install.sh || fail "add-subscription mode dispatch missing"
grep -q 'sub-del) do_sub_del' install.sh || fail "delete-subscription mode dispatch missing"
grep -q 'probe_subscription_url' install.sh || fail "subscription preflight missing"
grep -q 'reload_singbox_stable' install.sh || fail "post-reload service stability check missing"
grep -q 'recover_failed_subscription_change' install.sh || fail "subscription runtime rollback missing"
grep -q 'MODE=template-update' install.sh || fail "interactive menu template-update option missing"
grep -q 'template-update) do_template_update' install.sh || fail "template-update mode dispatch missing"
grep -q 'merge-template.jq' install.sh || fail "template merge filter not wired into installer"
grep -q 'cleanup_removed_template_rules' install.sh || fail "obsolete template rule cache cleanup missing"

# Bootstrap downloads must be bounded and prefer the mirror to avoid an
# indefinite "downloading from GitHub" state on constrained networks.
grep -q 'timeout "$max_time" uclient-fetch' install.sh || fail "download hard timeout missing"
grep -q 'fetch_with_mirror "$REPO_URL_ARCHIVE" "$tmp/repo.tar.gz" "proxy-install 源码" 60 1' install.sh || fail "bootstrap mirror-first download missing"

# Project rename: proxy-install is canonical, legacy names are kept only as
# compatibility aliases and migration/cleanup paths.
grep -q 'bydeng/proxy-install' install.sh || fail "default repository slug must be bydeng/proxy-install"
grep -q 'Documentation=https://github.com/bydeng/proxy-install' assets/systemd/sing-box.service || fail "systemd documentation URL must use proxy-install"
grep -q 'PROXY_INSTALL_MODE:-${SINGBOX_INSTALL_MODE:-${OP_SINGBOX_MODE' install.sh || fail "legacy env aliases must be accepted"
grep -q 'LEGACY_RULES_UPDATERS="/usr/libexec/singbox-install-update-rules /usr/libexec/op-singbox-update-rules"' install.sh || fail "legacy updater cleanup must cover both old names"
if grep -q 'raw.githubusercontent.com/bydeng/singbox-install' install.sh README.md; then fail "stale repository URL in quick start"; fi
grep -q '^# proxy-install' assets/debian/proxy-install-backup.cron || fail "Debian cron header must use proxy-install"

# honk support: standard template, three-OS package feeds, engine switching,
# and the mutually exclusive relationship with sing-box.
[ -s assets/honk/config.dae ] || fail "honk config template missing"
grep -q "__SUBSCRIPTION_URL__" assets/honk/config.dae || fail "honk subscription placeholder missing"
if grep -q '__INTRANET_SUBSCRIPTION_URL__' assets/honk/config.dae; then fail "honk template must not include the removed optional intranet subscription"; fi
if grep -RIl 'sub\.ddyb\.cc' --exclude='*.png' --exclude='*.ico' --exclude='*.ttf' --exclude='*.woff*' --exclude-dir=.git . >/dev/null 2>&1; then
	fail "private subscription URL must not be committed"
fi
grep -q "__LAN_IFACE__" assets/honk/config.dae || fail "honk lan_interface placeholder missing"
grep -q "__DATA_DIR__" assets/honk/config.dae || fail "honk data_dir placeholder missing"
grep -q "__GEO_PROXY__" assets/honk/config.dae || fail "honk geodata proxy placeholder missing"
grep -q "listen: '0.0.0.0:__HONK_API_PORT__'" assets/honk/config.dae || fail "honk doona port placeholder missing"
grep -q '0.0.0.0:9527' README.md || fail "README must document honk doona port 9527"
if grep -q '0.0.0.0:9090' assets/honk/config.dae; then fail "honk template must not reuse sing-box API port 9090"; fi
grep -q 'policy: score' assets/honk/config.dae || fail "honk standard template Final score policy missing"
grep -q '^    Steam {' assets/honk/config.dae || fail "honk standard template service groups missing"
grep -q 'domain(suffix: steamcontent.com) -> direct' assets/honk/config.dae || fail "Steam download CDN direct rule missing"
grep -q 'domain(suffix: steampipe.akamaized.net) -> direct' assets/honk/config.dae || fail "Steam steampipe direct rule missing"
grep -q 'domain(suffix: edge.steam-dns.top.comcast.net) -> direct' assets/honk/config.dae || fail "Steam edgecast direct rule missing"
grep -q 'qname(suffix: steamcontent.com, suffix: steampipe.akamaized.net.*) -> local' assets/honk/config.dae || fail "Steam CDN domestic DNS rule missing"
line_steam_dl=$(grep -nF 'domain(suffix: steamcontent.com) -> direct' assets/honk/config.dae | head -n 1 | cut -d: -f1)
line_steam_proxy=$(grep -nF 'domain(geosite: steam) -> Steam' assets/honk/config.dae | head -n 1 | cut -d: -f1)
[ -n "$line_steam_dl" ] && [ -n "$line_steam_proxy" ] && [ "$line_steam_dl" -lt "$line_steam_proxy" ] || fail "Steam direct CDN rules must precede steam proxy rule"
grep -q 'HONK_API_PORT="9527"' install.sh || fail "honk API port constant missing"
grep -q '^do_honk()' install.sh || fail "honk install routine missing"
grep -q 'switch-honk) do_switch_engine honk' install.sh || fail "switch-honk dispatch missing"
grep -q 'switch-singbox) do_switch_engine singbox' install.sh || fail "switch-singbox dispatch missing"
grep -q 'choose_main_menu' install.sh || fail "engine-selection main menu missing"
grep -q 'explain_engine_conflict' install.sh || fail "engine conflict explanation missing"
grep -q 'honk@daeuniverse' install.sh || fail "OpenWrt honk package install missing"
grep -q 'kmods/%s/%s/packages.adb' install.sh || fail "OpenWrt BTF kmods feed missing"
grep -q 'daeuniverse.pages.dev' install.sh || fail "Debian/Ubuntu APT source missing"
grep -q 'systemctl start honk.service' install.sh || fail "Debian/Ubuntu honk service start missing"
grep -q 'stop_singbox_engine' install.sh || fail "sing-box stop helper missing"
grep -q 'HONK_WAS_RUNNING' install.sh || fail "honk rollback state missing"
grep -q 'PROXY_INSTALL_HONK_LAN_IFACE' install.sh || fail "honk LAN interface override missing"
grep -q 'PROXY_INSTALL_HONK_REPLACE_CONFIG' install.sh || fail "honk config replace override missing"
grep -q 'flush_dnsmasq_cache' install.sh || fail "dnsmasq FakeIP cache flush missing"
grep -q 'reset_honk_doona_auth' install.sh || fail "honk doona auth reset missing"
grep -q 'honk.db-wal' install.sh || fail "honk doona state db cleanup incomplete"
grep -q '互斥' README.md && grep -q 'honk' README.md || fail "README must document honk/sing-box conflict"

# mihomo support: sanitized config template (no subscription URL or node
# credentials), three bundled Clash dashboards, service files, installer wiring.
[ -s config/mihomo.example.yaml ] || fail "mihomo config template missing"
[ -s config/merge-mihomo-template.awk ] || fail "mihomo template merge filter missing"
[ -x assets/rules/proxy-install-mihomo-update-rules ] || [ -s assets/rules/proxy-install-mihomo-update-rules ] || fail "mihomo rule updater missing"
mihomo_manifest=$(sh assets/rules/proxy-install-mihomo-update-rules manifest config/mihomo.example.yaml https://gh-proxy.com/ 2>/dev/null) || fail "mihomo manifest helper failed"
[ -n "$mihomo_manifest" ] || fail "mihomo manifest helper returned empty output"
printf '%s\n' "$mihomo_manifest" | awk -F '\t' '
	NF != 5 || $1 == "" || $2 == "" || $3 == "" || $4 !~ /^https?:\/\// || $5 == "" { bad = 1 }
	END { exit bad ? 1 : 0 }
' || fail "mihomo manifest rows invalid"
[ "$(printf '%s\n' "$mihomo_manifest" | wc -l | tr -d ' ')" = "$(grep -c '^  [A-Za-z0-9_.-]*: {' config/mihomo.example.yaml)" ] \
	|| fail "mihomo manifest count mismatch"
printf '%s\n' "$mihomo_manifest" | grep -q '__[A-Z_]*__' && fail "mihomo manifest contains unresolved placeholder"
printf '%s\n' "$mihomo_manifest" | grep -q '^Telegram	domain	mrs	https://gh-proxy.com/https://github.com/' \
	|| fail "mihomo manifest anchor/url resolution"
[ -f assets/ui-base/index.html ] || fail "yacd assets missing"
[ -f assets/ui-base/metacubexd/index.html ] || fail "metacubexd assets missing"
[ -f assets/ui-zashboard/index.html ] || fail "zashboard assets missing"
[ -f assets/init/mihomo.init ] || fail "mihomo init script missing"
[ -f assets/systemd/mihomo.service ] || fail "mihomo systemd unit missing"
[ -f assets/systemd/mihomo-wait-wan ] || fail "mihomo WAN wait helper missing"
sh -n assets/init/mihomo.init || fail "mihomo init syntax"
sh -n assets/systemd/mihomo-wait-wan || fail "mihomo wait-wan syntax"
grep -q '^ExecStart=/usr/local/bin/mihomo -d /etc/mihomo -f /etc/mihomo/config.yaml$' assets/systemd/mihomo.service || fail "mihomo systemd ExecStart"
grep -q '^PROG=/usr/local/bin/mihomo$' assets/init/mihomo.init || fail "mihomo init PROG"
grep -q '^CONF=/etc/mihomo/config.yaml$' assets/init/mihomo.init || fail "mihomo init CONF"

grep -q '__SUBSCRIPTION_URL__' config/mihomo.example.yaml || fail "mihomo subscription placeholder missing"
grep -q '__MIHOMO_SECRET__' config/mihomo.example.yaml || fail "mihomo secret placeholder missing"
grep -q '__GEO_PROXY__' config/mihomo.example.yaml || fail "mihomo GitHub proxy placeholder missing"
if grep -qE 'url: "https?://(raw\.githubusercontent\.com|github\.com)/' config/mihomo.example.yaml; then fail "mihomo rule-provider URLs must use the GitHub proxy placeholder"; fi
grep -q 'geo_prefix="${PROXY_PREFIX:-https://gh-proxy.com/}"' install.sh || fail "mihomo rule-provider GitHub proxy default missing"
grep -q '^external-controller: 0.0.0.0:__MIHOMO_API_PORT__$' config/mihomo.example.yaml || fail "mihomo controller placeholder missing"
grep -q '^external-ui: /etc/mihomo/ui$' config/mihomo.example.yaml || fail "mihomo external-ui path missing"
grep -q '^secret: "__MIHOMO_SECRET__"$' config/mihomo.example.yaml || fail "mihomo secret line missing"
if grep -qE 'external-ui-url|external-ui-name' config/mihomo.example.yaml; then fail "mihomo template must not auto-download UI"; fi
if grep -qE '^(port|socks-port|redir-port|tproxy-port):' config/mihomo.example.yaml; then fail "mihomo template must not expose extra proxy ports"; fi
grep -q '^mixed-port: 7893$' config/mihomo.example.yaml || fail "mihomo mixed-port must avoid sing-box 7890"
if grep -qE '0\.0\.0\.0:(9090|9095|9527)' config/mihomo.example.yaml; then fail "mihomo template must not reuse sing-box/honk ports"; fi
grep -q '^  fake-ip-range: 198\.18\.0\.0/16$' config/mihomo.example.yaml || fail "mihomo fake-ip-range must stay in benchmark range"
grep -q '^  stack: mips$' config/mihomo.example.yaml || fail "mihomo tun stack must default to mips"
grep -q '^  route-exclude-address-set:$' config/mihomo.example.yaml || fail "mihomo TUN route-exclude-address-set missing"
grep -A1 '^  route-exclude-address-set:$' config/mihomo.example.yaml | grep -q '^    - cn_ip$' || fail "mihomo TUN must exclude cn_ip from core routing"
if grep -qE 'GEOSITE,|GEOIP,' config/mihomo.example.yaml; then fail "mihomo template must use rule-providers instead of geosite/geoip geodata"; fi
grep -q '^  - name: 谷歌服务$' config/mihomo.example.yaml || fail "mihomo Google group missing"
[ "$(grep -c '^    type: url-test$' config/mihomo.example.yaml)" = 8 ] || fail "mihomo must define 7 region auto groups + 自动选择 url-test groups"
for g in 日本自动 香港自动 台湾自动 狮城自动 韩国自动 德国自动 美国自动 自动选择; do
	grep -q "^  - name: $g$" config/mihomo.example.yaml || fail "mihomo auto group missing: $g"
done
for g in 日本节点 香港节点 台湾节点 狮城节点 韩国节点 德国节点 美国节点; do
	grep -q "^  - name: $g$" config/mihomo.example.yaml || fail "mihomo region group missing: $g"
done
prev=0
for g in 日本节点 香港节点 台湾节点 狮城节点 韩国节点 德国节点 美国节点 \
	日本自动 香港自动 台湾自动 狮城自动 韩国自动 德国自动 美国自动 自动选择 漏网之鱼 GLOBAL; do
	line=$(grep -nF "  - name: $g" config/mihomo.example.yaml | head -n 1 | cut -d: -f1)
	[ -n "$line" ] && [ "$line" -gt "$prev" ] || fail "mihomo group order mismatch at $g"
	prev="$line"
done
grep -q '^      - 日本自动$' config/mihomo.example.yaml || fail "mihomo selectors must include region auto groups"
grep -q '^      - 自动选择$' config/mihomo.example.yaml || fail "mihomo selectors must include 自动选择"
grep -q '^    exclude-filter: (?i)\^(DIRECT|REJECT)\$$' config/mihomo.example.yaml || fail "mihomo auto groups must exclude DIRECT/REJECT"
grep -A1 '^  - name: 谷歌服务$' config/mihomo.example.yaml | grep -q 'IconSet/Color/Google_Search.png$' || fail "mihomo Google group icon must use Google_Search.png"
grep -q '^  - name: GitHub$' config/mihomo.example.yaml || fail "mihomo GitHub group missing"
grep -q '^  - name: 微软服务$' config/mihomo.example.yaml || fail "mihomo Microsoft group missing"
grep -q 'RULE-SET,Steam,游戏平台' config/mihomo.example.yaml || fail "mihomo Steam proxy rule missing"
grep -q 'RULE-SET,AppleCN,DIRECT' config/mihomo.example.yaml || fail "mihomo Apple CN direct rule missing"
grep -q 'RULE-SET,Apple,苹果服务' config/mihomo.example.yaml || fail "mihomo Apple proxy rule missing"
grep -q 'RULE-SET,MicrosoftCN,DIRECT' config/mihomo.example.yaml || fail "mihomo Microsoft CN direct rule missing"
grep -q 'RULE-SET,Microsoft,微软服务' config/mihomo.example.yaml || fail "mihomo Microsoft proxy rule missing"
grep -q 'RULE-SET,GameDownload,DIRECT' config/mihomo.example.yaml || fail "mihomo game download direct rule missing"
grep -q 'RULE-SET,cn_ip,DIRECT,no-resolve' config/mihomo.example.yaml || fail "mihomo cn_ip direct rule missing"
mihomo_steam_dl=$(grep -nF 'DOMAIN-SUFFIX,steamcontent.com,DIRECT' config/mihomo.example.yaml | head -n 1 | cut -d: -f1)
mihomo_steam_proxy=$(grep -nF 'RULE-SET,Steam,游戏平台' config/mihomo.example.yaml | head -n 1 | cut -d: -f1)
[ -n "$mihomo_steam_dl" ] && [ -n "$mihomo_steam_proxy" ] && [ "$mihomo_steam_dl" -lt "$mihomo_steam_proxy" ] || fail "mihomo Steam CDN direct rules must precede Steam proxy rule"
if grep -qE 'sub\.ddyb\.cc|download/collection' config/mihomo.example.yaml; then fail "mihomo template must not embed a private subscription URL"; fi

grep -q '^do_mihomo()' install.sh || fail "mihomo install routine missing"
grep -q 'mihomo) do_mihomo' install.sh || fail "mihomo mode dispatch missing"
grep -q 'MIHOMO_RULES_UPDATER="/usr/libexec/proxy-install-mihomo-update-rules"' install.sh || fail "mihomo rules updater path missing"
grep -q '^do_mihomo_rules_update()' install.sh || fail "mihomo rules mode routine missing"
grep -q 'mihomo-rules) do_mihomo_rules_update' install.sh || fail "mihomo-rules mode dispatch missing"
grep -q '^do_mihomo_template_update()' install.sh || fail "mihomo template-update routine missing"
grep -q 'mihomo-template-update) do_mihomo_template_update' install.sh || fail "mihomo-template-update mode dispatch missing"
grep -q 'update-mihomo-rules' install.sh || fail "mihomo rules alias missing"
grep -q 'update-mihomo-template' install.sh || fail "mihomo template alias missing"
grep -q 'merge-mihomo-template.awk' install.sh || fail "mihomo template merge filter not wired"
grep -q '^do_mihomo_sub_add()' install.sh || fail "mihomo sub-add routine missing"
grep -q '^do_mihomo_sub_del()' install.sh || fail "mihomo sub-del routine missing"
grep -q 'mihomo-sub-add) do_mihomo_sub_add' install.sh || fail "mihomo-sub-add mode dispatch missing"
grep -q 'mihomo-sub-del) do_mihomo_sub_del' install.sh || fail "mihomo-sub-del mode dispatch missing"
grep -q 'add-mihomo-sub' install.sh || fail "mihomo sub-add alias missing"
grep -q 'del-mihomo-sub' install.sh || fail "mihomo sub-del alias missing"
grep -q '4) MODE=mihomo-sub-add' install.sh || fail "mihomo menu sub-add option missing"
grep -q '5) MODE=mihomo-sub-del' install.sh || fail "mihomo menu sub-del option missing"
grep -q 'sh install.sh mihomo-sub-add' install.sh || fail "usage missing mihomo-sub-add"
grep -q 'sh install.sh mihomo-sub-del' install.sh || fail "usage missing mihomo-sub-del"
grep -q 'mihomo-sub-add|mihomo-sub-del' install.sh || fail "mihomo subscription modes must skip source bootstrap"
grep -q '^mihomo_provider_list()' install.sh || fail "mihomo provider list helper missing"
grep -q '^probe_mihomo_subscription_url()' install.sh || fail "mihomo subscription probe missing"
grep -q '^build_mihomo_add_provider_candidate()' install.sh || fail "mihomo add provider builder missing"
grep -q '^build_mihomo_delete_provider_candidate()' install.sh || fail "mihomo delete provider builder missing"
grep -q 'proxy-install-mihomo-update-rules' install.sh || fail "mihomo updater not installed"
grep -q 'sh install.sh mihomo-rules' install.sh || fail "usage missing mihomo-rules"
grep -q 'sh install.sh mihomo-template-update' install.sh || fail "usage missing mihomo-template-update"
grep -q '2) MODE=mihomo-rules' install.sh || fail "mihomo menu rule-update option missing"
grep -q '3) MODE=mihomo-template-update' install.sh || fail "mihomo menu template-update option missing"
grep -q '手动更新规则集' install.sh || fail "mihomo menu rule-update label missing"
grep -q 'rules.sources.tsv' install.sh assets/rules/proxy-install-mihomo-update-rules || fail "mihomo rule manifest missing"
grep -q '未找到已安装的规则更新器' install.sh || fail "mihomo updater source-package fallback missing"
grep -q 'for d in "\$tmp"/\*' install.sh || fail "bootstrap must locate extracted top dir without tar pipe"
grep -Fq '$5 !~ /^[A-Za-z0-9_.-]+$/' install.sh || fail "mihomo manifest filename validation missing"
grep -q 'switch-mihomo) do_switch_engine mihomo' install.sh || fail "mihomo switch dispatch missing"
grep -q 'MIHOMO_API_PORT="9096"' install.sh || fail "mihomo API port constant missing"
grep -q 'PROXY_INSTALL_MIHOMO_SECRET' install.sh || fail "mihomo API secret prompt missing"
grep -q 'PROXY_INSTALL_MIHOMO_UI' install.sh || fail "mihomo dashboard selection missing"
grep -q 'metacubexd|yacd|zashboard' install.sh || fail "mihomo dashboard allowlist missing"
grep -q 'ui-zashboard' install.sh || fail "mihomo zashboard assets not wired"
grep -q 'mihomo-linux-amd64-compatible' install.sh || fail "mihomo amd64 asset naming missing"
grep -q 'fd5dffb1d8b3a9428fc63b42dc31c7620165cb46a76e0fe313eb1d41ef4d0f69' install.sh || fail "mihomo amd64 SHA256 missing"
grep -q '8ded8c0519e8c10cecdc0e41f1317e798c47947f7337c91a562600ab3ce60925' install.sh || fail "mihomo arm64 SHA256 missing"
grep -q 'MIHOMO_SHA256' install.sh || fail "mihomo version override checksum missing"
grep -q 'show_mihomo_access_info' install.sh || fail "mihomo access info missing"
grep -q 'disable_dae_for_honk mihomo' install.sh || fail "mihomo dae conflict handling missing"
grep -q 'PROXY_INSTALL_MIHOMO_REPLACE_CONFIG' install.sh || fail "mihomo config replace override missing"
grep -q 'mihomo' README.md || fail "README must document mihomo"
[ -s assets/mihomo/group-icons.json ] || fail "mihomo icon mapping missing"
[ -s assets/mihomo/policy-icons.css ] || fail "mihomo icon stylesheet missing"
mihomo_mapcount=$(grep -c '"tag":' assets/mihomo/group-icons.json || true)
[ "$mihomo_mapcount" = 28 ] || fail "expected 28 mihomo icon mappings, got $mihomo_mapcount"
for f in $(sed -n 's/.*"icon": "\([^"]*\)".*/\1/p' assets/mihomo/group-icons.json); do
	[ -s "assets/yacd/policy-icons/$f" ] || fail "missing mihomo mapped icon: $f"
done
for tag in $(sed -n 's/.*"tag": "\([^"]*\)".*/\1/p' assets/mihomo/group-icons.json); do
	grep -Fq "  - name: $tag" config/mihomo.example.yaml || fail "mihomo icon tag not in template: $tag"
done
[ "$(grep -c '\[class\*="_cardHeader_"\] > span\[class\*="_name_"\]' assets/mihomo/policy-icons.css || true)" = 28 ] || fail "expected 28 mihomo legacy icon selectors"
[ "$(grep -c '\[class\*="group/card-header"\] > span\[title=' assets/mihomo/policy-icons.css || true)" = 28 ] || fail "expected 28 mihomo Tailwind icon selectors"
grep -q '^inject_mihomo_yacd()' install.sh || fail "mihomo Yacd icon injector missing"
grep -q 'inject_mihomo_yacd "\$stage"' install.sh || fail "mihomo Yacd icon injector not wired"
grep -q 'mihomo-policy-icons' install.sh || fail "mihomo icon style id missing"

# LuCI pages: sing-box (optimized JSON editor) and mihomo (same layout with a
# YAML editor); both need code highlighting, service control and guarded apply.
[ -s assets/luci/main.js ] || fail "sing-box LuCI main.js missing"
[ -s assets/luci/mihomo/main.js ] || fail "mihomo LuCI main.js missing"
[ -x assets/luci/mihomo-ctl ] || [ -s assets/luci/mihomo-ctl ] || fail "mihomo LuCI helper missing"
[ -s assets/luci/luci-app-mihomo.menu.json ] || fail "mihomo LuCI menu missing"
[ -s assets/luci/luci-app-mihomo.acl.json ] || fail "mihomo LuCI ACL missing"
grep -q 'highlightJSONLine' assets/luci/main.js || fail "sing-box LuCI JSON highlighter missing"
grep -q 'pi-gutter' assets/luci/main.js || fail "sing-box LuCI editor gutter missing"
grep -q 'highlightYAMLLine' assets/luci/mihomo/main.js || fail "mihomo LuCI YAML highlighter missing"
grep -q 'pi-gutter' assets/luci/mihomo/main.js || fail "mihomo LuCI editor gutter missing"
grep -q 'pi-key' assets/luci/mihomo/main.js || fail "mihomo YAML key token style missing"
grep -q "const CTL = '/usr/libexec/mihomo-ctl'" assets/luci/mihomo/main.js || fail "mihomo LuCI ctl path missing"
grep -q "const CONF = '/etc/mihomo/config.yaml'" assets/luci/mihomo/main.js || fail "mihomo LuCI config path missing"
grep -q '"path": "mihomo/main"' assets/luci/luci-app-mihomo.menu.json || fail "mihomo LuCI menu view path"
grep -q '"/etc/mihomo/config.yaml.candidate": \[ "write" \]' assets/luci/luci-app-mihomo.acl.json || fail "mihomo LuCI ACL candidate write missing"
grep -q '"/usr/libexec/mihomo-ctl \*": \[ "exec" \]' assets/luci/luci-app-mihomo.acl.json || fail "mihomo LuCI ACL ctl exec missing"
grep -q '"\$BIN" -t -f "\$CAND" -d "\$DIR"' assets/luci/mihomo-ctl || fail "mihomo-ctl validation missing"
grep -q 'mihomo -t' assets/luci/mihomo-ctl || fail "mihomo-ctl must run mihomo -t"
grep -q 'luci/mihomo/main.js' install.sh || fail "mihomo LuCI view not installed"
grep -q 'luci/mihomo-ctl' install.sh || fail "mihomo LuCI ctl not installed"
grep -q 'luci-app-mihomo.menu.json' install.sh || fail "mihomo LuCI menu not installed"
grep -q 'luci-app-mihomo.acl.json' install.sh || fail "mihomo LuCI ACL not installed"
grep -q 'MIHOMO_LUCI_BASE="/www/luci-static/resources/view/mihomo"' install.sh || fail "mihomo LuCI base path missing"
if command -v node >/dev/null 2>&1; then
	node --check assets/luci/main.js || fail "sing-box LuCI JS syntax"
	node --check assets/luci/mihomo/main.js || fail "mihomo LuCI JS syntax"
fi

# A private config or cache must never be present.
for forbidden in config/config.json config/sub.json config/xbsj.json config/cache.db; do
	[ ! -e "$forbidden" ] || fail "private runtime file must not be in repo: $forbidden"
done

# Verification-skill feature map structure.
for f in .claude/skills/verify-proxy-install/features/*.md; do
	case "$f" in
		*/README.md) continue ;;
	esac
	[ "$(grep -c '^## ' "$f")" = 4 ] || fail "feature doc must have exactly four H2 sections: $f"
	for h in '## Sub-features' '## How to get to it (user POV)' '## Driving it with verify.sh' '## Gotchas'; do
		grep -Fqx "$h" "$f" || fail "feature doc $f missing section: $h"
	done
done

# CLI entry contract (safe on any host; root-guard assertions only when non-root).
cli_tmp="${TMPDIR:-/tmp}/proxy-install-cli-check.$$"
rm -rf "$cli_tmp"
mkdir -p "$cli_tmp" || fail "cannot create CLI check temp dir"
cli_rc=0
sh install.sh --help > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
[ "$cli_rc" = 0 ] || fail "--help exit $cli_rc"
grep -q '^proxy-install - 通用 OpenWrt 24.10 / 25.x / Debian / Ubuntu sing-box (reF1nd) 一键安装器$' "$cli_tmp/out" || fail "--help header"
grep -q '用法:' "$cli_tmp/out" || fail "--help usage text"
[ ! -s "$cli_tmp/err" ] || fail "--help wrote to stderr"
cli_rc=0
sh install.sh bogus > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
[ "$cli_rc" = 2 ] || fail "unknown argument exit $cli_rc"
grep -q '未知参数：bogus' "$cli_tmp/err" || fail "unknown argument message missing"
grep -q '用法:' "$cli_tmp/out" || fail "unknown argument must print usage"
cli_rc=0
sh install.sh --mode bogus > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
[ "$cli_rc" = 1 ] || fail "unknown mode exit $cli_rc"
grep -q '未知模式：bogus' "$cli_tmp/err" || fail "unknown mode message missing"
cli_rc=0
sh install.sh full full > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
[ "$cli_rc" = 1 ] || fail "duplicate mode exit $cli_rc"
grep -q '模式重复指定' "$cli_tmp/err" || fail "duplicate mode message missing"
if [ "$(id -u 2>/dev/null || echo 1)" != 0 ]; then
	cli_rc=0
	sh install.sh > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
	[ "$cli_rc" = 1 ] || fail "root guard exit $cli_rc"
	grep -q '必须用 root 在目标设备本地运行' "$cli_tmp/err" || fail "root guard message missing"
	cli_rc=0
	PROXY_INSTALL_MODE=full sh install.sh > "$cli_tmp/out" 2> "$cli_tmp/err" || cli_rc=$?
	[ "$cli_rc" = 1 ] || fail "env mode root guard exit $cli_rc"
	grep -q '必须用 root 在目标设备本地运行' "$cli_tmp/err" || fail "env mode root guard message missing"
	for mode in update-yacd update-rules add-sub del-sub update-template use-honk use-singbox use-mihomo \
		update-mihomo-rules update-mihomo-template add-mihomo-sub del-mihomo-sub mihomo-panel self-update; do
		cli_rc=0
		PROXY_INSTALL_MODE="$mode" sh install.sh > /dev/null 2> "$cli_tmp/err" || cli_rc=$?
		[ "$cli_rc" = 1 ] || fail "mode alias $mode exit $cli_rc"
		grep -q '必须用 root' "$cli_tmp/err" || fail "mode alias not recognized: $mode"
	done
fi
rm -rf "$cli_tmp"

# Minimal secret-looking patterns in text files (strip binary assets first).
if grep -RIlE '(gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]+)' \
	--exclude='*.png' --exclude='*.ico' --exclude='*.ttf' --exclude='*.woff*' --exclude='*.jpg' \
	. >/dev/null 2>&1; then
	fail "possible leaked production token found"
fi

printf 'OK: repo self-check passed (%s mapped groups, %s icons)\n' "$mapcount" "$iconcount"
