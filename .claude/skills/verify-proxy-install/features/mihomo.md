# mihomo install, dashboard selection, and engine switch

`sh install.sh mihomo` installs or updates the mihomo (Clash.Meta) TUN transparent-proxy
engine: it downloads a SHA256-pinned static binary, renders `/etc/mihomo/config.yaml`
from `config/mihomo.example.yaml` with the operator's subscription URL and API password,
installs one of three bundled Clash dashboards, and activates mihomo while stopping and
disabling sing-box / honk. `switch-mihomo` and `switch-singbox` / `switch-honk` move
between the three mutually exclusive engines.

## Sub-features

- `mihomo-fresh-install`: `sh install.sh mihomo` on a clean target asks for subscription URL, API password, and dashboard; writes `config.yaml` (0600), installs the pinned binary and service, enables and starts mihomo, and verifies `mihomo -t`.
- `mihomo-secret`: API password is taken from `PROXY_INSTALL_MIHOMO_SECRET` (fallback `PROXY_INSTALL_API_SECRET`) or prompted on a TTY; it is written to `secret` in `config.yaml` and required by `/version` and all API endpoints.
- `mihomo-ui-select`: interactive install offers MetaCubeXD (default), Yacd, Zashboard; `PROXY_INSTALL_MIHOMO_UI=metacubexd|yacd|zashboard` selects non-interactively; the choice is recorded in `/etc/mihomo/ui.name`.
- `mihomo-config-preserve`: existing `/etc/mihomo/config.yaml` is reused and validated with `mihomo -t`; `PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1` rebuilds it from the template after backup.
- `mihomo-config-import`: `--config <dir|tar.gz>` containing `config.yaml` (or `mihomo/config.yaml`) imports a private config instead of prompting.
- `mihomo-luci`: OpenWrt installs `luci-app-mihomo` (服务 → mihomo) with the same layout as the sing-box page: status/start/stop/restart/reload, boot toggle, version check, panel link, a YAML config editor with syntax highlighting and line numbers, `mihomo -t` validation before apply, and filterable service logs.
- `mihomo-switch`: `switch-mihomo` stops and disables sing-box / honk (and `dae`) before starting mihomo; `switch-singbox` and `switch-honk` stop and disable mihomo first; failures restore the previous engine.
- `mihomo-groups`: the template defines 28 groups in sing-box order: 节点选择, 手动切换, service groups, 7 region manual groups (日本/香港/台湾/狮城/韩国/德国/美国节点), 7 region url-test auto groups (…自动), 自动选择, 漏网之鱼, GLOBAL; selectors list manual groups then auto groups then 手动切换/自动选择, with DIRECT last where sing-box has 直连.
- `mihomo-sub-add`: `mihomo-sub-add` (alias `add-mihomo-sub`) validates tag/URL, preflights the subscription (Clash YAML or V2Ray links), appends a `proxy-providers.<tag>` block, validates with `mihomo -t`, atomically saves, and hot-reloads with rollback on failure.
- `mihomo-sub-del`: `mihomo-sub-del` (alias `del-mihomo-sub`) removes a chosen `proxy-provider` and its `use:` references, refuses to remove the last provider, validates and hot-reloads with rollback.
- `mihomo-ui`: `mihomo-ui` (alias `mihomo-panel`, menu `9`, or `PROXY_INSTALL_MIHOMO_UI=metacubexd|yacd|zashboard`) replaces `/etc/mihomo/ui` and `ui.name` from bundled assets, backs up the previous panel, and is a no-op when already selected.
- `mihomo-icons`: installing/switching to Yacd injects 28 local policy-group icons (`<style id="mihomo-policy-icons">`, PNGs under `/etc/mihomo/ui/assets/policy-icons/`, `sw.js` revision updated); MetaCubeXD/Zashboard render the config `icon` URLs natively.
- `mihomo-rules`: `mihomo-rules` (alias `update-mihomo-rules`) downloads rule-providers to `/tmp`, validates a candidate config with `mihomo -t`, atomically replaces `/etc/mihomo/rules/`, migrates `rule-providers` to `type: file` on first run with manifest `/etc/mihomo/rules.sources.tsv`, and never creates a cron/timer.
- `mihomo-template-update`: `mihomo-template-update` (alias `update-mihomo-template`) merges the repo template into `/etc/mihomo/config.yaml` using the installed `/etc/mihomo/config.example.yaml` baseline, preserving `proxy-providers`, `secret`, `external-controller`/`external-ui`, and custom groups/providers/rules; downloads missing local rules first, is a no-op when unchanged, and rolls back if reload does not stay alive.
- `mihomo-install-cache`: a fresh/updated `sh install.sh mihomo` installs `/usr/libexec/proxy-install-mihomo-update-rules` and prepares the local rule cache; failure only warns and leaves remote rule-providers working.

## How to get to it (user POV)

- `sh install.sh mihomo` (or `PROXY_INSTALL_MODE=mihomo`), with `PROXY_INSTALL_SUBSCRIPTION_URL`, `PROXY_INSTALL_MIHOMO_SECRET`, `PROXY_INSTALL_MIHOMO_UI` for non-interactive runs.
- `sh install.sh mihomo-rules` (alias `update-mihomo-rules`) and `sh install.sh mihomo-template-update` (alias `update-mihomo-template`).
- `sh install.sh mihomo-sub-add` (alias `add-mihomo-sub`) and `sh install.sh mihomo-sub-del` (alias `del-mihomo-sub`).
- `sh install.sh mihomo-ui` (alias `mihomo-panel`) switches the bundled panel; `PROXY_INSTALL_MIHOMO_UI=metacubexd|yacd|zashboard` selects it non-interactively.
- Interactive main menu → `3` mihomo 管理菜单 → `1` 安装 / 更新, `4` 手动更新规则集, `5` 更新配置模板, `6` 添加代理, `7` 添加订阅, `8` 删除订阅, `9` 切换面板, `10` 重启 mihomo, `11` 停止 mihomo.
- `sh install.sh switch-mihomo` (alias `use-mihomo`), or main menu → `4` 切换代理内核.
- Panel: `http://<LAN IP>:9096/ui/`; API: `http://<LAN IP>:9096/version` with `Authorization: Bearer <API 密码>`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target only (`verify.sh doctor` reports `host_target=yes`); never run on a shared router or production host.
- Target has network access to GitHub (or a configured GitHub accelerator) and the subscription URL returns a valid Clash/mihomo provider document.
- Start from a clean target or record the existing `/root/proxy-install-backups/<ts>-<pid>/manifest` so the prior state can be restored.

- **Fresh install.** Run `PROXY_INSTALL_SUBSCRIPTION_URL=<url> PROXY_INSTALL_MIHOMO_SECRET=<secret> PROXY_INSTALL_MIHOMO_UI=metacubexd VERIFY_ALLOW_TARGET=1 sh .claude/skills/verify-proxy-install/verify.sh cli -- mihomo`. Exit `0`; verify `/etc/mihomo/config.yaml` exists with mode `600`, `/usr/local/bin/mihomo -v` reports `v1.19.36`, `pidof mihomo` is non-empty, `mihomo -t -f /etc/mihomo/config.yaml -d /etc/mihomo` exits `0`, `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:9096/ui/` returns `200`, and `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:9096/version` returns `401` without the secret and `200` with `-H 'Authorization: Bearer <secret>'`.
- **Engine exclusivity.** After the fresh install check `pidof sing-box` and `pidof honk-core` are empty and the other services are disabled; then `sh install.sh switch-singbox` exits `0` with `pidof sing-box` non-empty and `pidof mihomo` empty.
- **Dashboard selection.** Run `PROXY_INSTALL_MIHOMO_UI=zashboard ... sh install.sh mihomo` on the same target and check `/etc/mihomo/ui.name` contains `zashboard` and `/etc/mihomo/ui/index.html` was replaced; the response body of `/ui/` changes.
- **Config preservation.** Add a marker line to `/etc/mihomo/config.yaml`, rerun `sh install.sh mihomo`, and verify the marker survives and no subscription/secret prompt appears; with `PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1 PROXY_INSTALL_SUBSCRIPTION_URL=<url> PROXY_INSTALL_MIHOMO_SECRET=<secret>` the file is rebuilt from the template.
- **Rule cache prepared / manual rule update.** After a fresh install check `/etc/mihomo/rules.sources.tsv` exists, managed `rule-providers` entries use `type: file` and `path: ./rules/...`, files listed in the manifest exist under `/etc/mihomo/rules/`, and `/usr/local/bin/mihomo -t -f /etc/mihomo/config.yaml -d /etc/mihomo` exits `0`. Then run `VERIFY_ALLOW_TARGET=1 PROXY_INSTALL_MODE=mihomo-rules sh .claude/skills/verify-proxy-install/verify.sh cli --` (or `sh install.sh mihomo-rules`). Exit `0`; rule file mtimes change, `pidof mihomo` remains non-empty, `mihomo -t` still exits `0`, and no `/etc/cron.d/*mihomo*` or crontab line for the updater is created. If the initial cache step warned and left remote rule-providers, running `mihomo-rules` must migrate them to local files.
- **Template update no-op and merge.** Add a custom proxy-group, rule-provider, and rule to `/etc/mihomo/config.yaml`, plus keep the subscription URL and secret; run `sh install.sh mihomo-template-update`. Exit `0`; output shows kept `proxy-providers`, secret and custom items; `mihomo -t` passes; `/etc/mihomo/config.example.yaml` matches the repo template; `pidof mihomo` when previously running is still non-empty; a backup directory with `config.yaml`, `config.example.yaml`, and (local mode) `rules.sources.tsv` exists. Run it a second time with the template unchanged: exit `0`, message says already latest, config hash is unchanged, and no reload happens. If template changes add a rule-provider in local mode, the missing rule file is downloaded and validated before the config is replaced; a failed download leaves live config and manifest unchanged.
- **Add subscription.** Run `PROXY_INSTALL_SUB_TAG=sub2 PROXY_INSTALL_SUBSCRIPTION_URL=<clash-or-v2ray-url> VERIFY_ALLOW_TARGET=1 sh .claude/skills/verify-proxy-install/verify.sh cli -- mihomo-sub-add`. Exit `0`; `/etc/mihomo/config.yaml` contains `proxy-providers.sub2` with `type: http` and the URL, `mihomo -t -f /etc/mihomo/config.yaml -d /etc/mihomo` exits `0`, `pidof mihomo` when previously running stays non-empty, and a backup manifest with `config.yaml` exists. A duplicate tag or a URL returning HTML/404 exits non-zero with the config hash unchanged.
- **Delete subscription.** With at least two providers, run `PROXY_INSTALL_SUB_TAG=sub2 ... mihomo-sub-del`. Exit `0`; `sub2` is gone from `proxy-providers` and from any group `use:` list, `mihomo -t` exits `0`, and the service stays running. With only one provider, `mihomo-sub-del` exits `1` with `至少保留一个` and the config hash is unchanged.
- **Switch panel.** Run `PROXY_INSTALL_MIHOMO_UI=zashboard VERIFY_ALLOW_TARGET=1 sh .claude/skills/verify-proxy-install/verify.sh cli -- mihomo-ui`. Exit `0`; `/etc/mihomo/ui.name` is `zashboard`, `/etc/mihomo/ui/index.html` and assets come from the Zashboard bundle, `mihomo -t` and `pidof mihomo` are unaffected, and the backup manifest lists `mihomo-ui` and `mihomo-ui.name`. Running it again with the same value exits `0` with `无需切换` and no new backup. Interactive menu `9` prompts MetaCubeXD / Yacd / Zashboard.
- **Yacd icon injection.** Run `PROXY_INSTALL_MIHOMO_UI=yacd ... mihomo-ui` (or install mihomo with Yacd selected). Exit `0`; `/etc/mihomo/ui/index.html` contains exactly one `<style id="mihomo-policy-icons">` block, `/etc/mihomo/ui/assets/policy-icons/` contains the PNGs, `/etc/mihomo/ui/sw.js` has the `index.html` revision equal to `md5sum /etc/mihomo/ui/index.html`, and the Yacd response loads the icon CSS. Switching to MetaCubeXD/Zashboard afterwards removes the style block with the old panel directory.
- **Proof.** Capture the CLI transcript plus independent checks of process, `mihomo -t`, config/manifest/marker content, rule file mtimes, HTTP codes, panel files, and the backup `manifest` under `/root/proxy-install-backups/`.

## Gotchas

- `PROXY_INSTALL_SUBSCRIPTION_URL` and the API password are visible in the terminal by design; do not put them in shared shell history or logs.
- mihomo downloads its `rule-providers` from the URLs in `config/mihomo.example.yaml` on first start; those URLs are prefixed with the selected GitHub accelerator (default `https://gh-proxy.com/`). An offline target or blocked mirror will leave rules incomplete even though `mihomo -t` passes.
- `mihomo -t` validates syntax and local references only; it does not fetch the proxy provider, so `mihomo-sub-add` preflights the URL separately by downloading it and requiring Clash YAML (`proxies:`) or V2Ray share links (plain or base64).
- `mihomo-sub-del` refuses to remove the last `proxy-provider`; add the replacement provider first, then delete the old one. The mihomo provider cache file (hash-named under `/etc/mihomo/`) is not deleted automatically.
- `external-ui` must be inside the mihomo home directory (`-d /etc/mihomo`); `/etc/mihomo/ui` satisfies this.
- The static UI at `:9096/ui/` is served without the API password; only API endpoints require the `Bearer` secret.
- `mihomo-rules` migrates every HTTP `rule-providers` entry on first run (including operator-added ones) to local files; mihomo requires local provider paths to stay under `/etc/mihomo` (safe-path rule), so keep `path: ./rules/<file>`.
- `mihomo-template-update` requires the installed `/etc/mihomo/config.example.yaml` as the old-template baseline; never delete it manually. Custom providers that rely on anchors defined only in the live `rule-anchor` section may need explicit behavior/format after template update.
- If the installed `/usr/libexec/proxy-install-mihomo-update-rules` is missing (for example after updating only the script via `update-script` without re-running `sh install.sh mihomo`), both `mihomo-rules` and `mihomo-template-update` fall back to the updater in the source package (`assets/`) and run it with `sh`; no manual reinstall is required.
- Template merge appends operator custom rules before `MATCH` so they stay reachable; custom groups are appended after managed groups. `mihomo -t` validates syntax and local files but does not fetch provider URLs.
