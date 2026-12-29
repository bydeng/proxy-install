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

## How to get to it (user POV)

- `sh install.sh mihomo` (or `PROXY_INSTALL_MODE=mihomo`), with `PROXY_INSTALL_SUBSCRIPTION_URL`, `PROXY_INSTALL_MIHOMO_SECRET`, `PROXY_INSTALL_MIHOMO_UI` for non-interactive runs.
- Interactive main menu → `3` mihomo 管理菜单 → `1` 安装 / 更新.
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
- **Proof.** Capture the CLI transcript plus independent checks of process, config check, HTTP codes, and the backup `manifest` under `/root/proxy-install-backups/`.

## Gotchas

- `PROXY_INSTALL_SUBSCRIPTION_URL` and the API password are visible in the terminal by design; do not put them in shared shell history or logs.
- mihomo downloads its `rule-providers` from the URLs in `config/mihomo.example.yaml` on first start; those URLs are prefixed with the selected GitHub accelerator (default `https://gh-proxy.com/`). An offline target or blocked mirror will leave rules incomplete even though `mihomo -t` passes.
- `mihomo -t` validates syntax and local references only; it does not fetch the proxy provider, so a bad subscription URL is only detected at runtime.
- `external-ui` must be inside the mihomo home directory (`-d /etc/mihomo`); `/etc/mihomo/ui` satisfies this.
- The static UI at `:9096/ui/` is served without the API password; only API endpoints require the `Bearer` secret.
