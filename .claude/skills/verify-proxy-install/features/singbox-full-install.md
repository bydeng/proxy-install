# sing-box full install and updates

Full install deploys or upgrades the reF1nd sing-box binary, service integration, base
web UIs, backup task and sysctl settings on a target device while preserving existing
configuration; the companion modes restore Yacd icons, update Yacd upstream, and refresh
local rule-set caches.

## Sub-features

- `full-install` installs or updates binary, config structure, dependencies, service, backup cron, and initial rule cache.
- `full-existing` reuses an existing `/etc/singbox/config.json` and keeps provider caches, outbounds and panel choices.
- `yacd-icons` restores policy-group icons in the existing Yacd panel without touching binary, config, or the running process.
- `yacd-update` replaces Yacd with the upstream `MetaCubeX/Yacd` build and re-injects icons.
- `rules-update` downloads, validates, and atomically replaces local rule-set caches on demand (no scheduled task is created).

## How to get to it (user POV)

- Interactive: `sh install.sh` → `1` (sing-box) → `1` full, `2` Yacd icons, `3` update Yacd, `4` manual rule-set update.
- Non-interactive: `sh install.sh full`, `sh install.sh yacd`, `sh install.sh yacd-update`, `sh install.sh rules` (aliases `update-yacd`, `update-rules`).
- Environment: `PROXY_INSTALL_MODE=full` (same for the other modes), `PROXY_INSTALL_API_SECRET`, `PROXY_INSTALL_SUBSCRIPTION_URL`, `--config <dir|tar.gz>`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux target: OpenWrt/ImmortalWrt 25.x as root, or Debian/Ubuntu with systemd (`/run/systemd/system`) and `apt-get`. `verify.sh doctor` reports `host_target=yes` there.
- Never run on a production router or a host whose network you need.
- `/root` has free space (about 180MB) and the target has working package feeds and GitHub/mirror reachability.

- **Fresh full install (Debian/Ubuntu).** Run `PROXY_INSTALL_API_SECRET=<secret> PROXY_INSTALL_SUBSCRIPTION_URL=<url> sh install.sh full` (or through `VERIFY_ALLOW_TARGET=1 sh .claude/skills/verify-proxy-install/verify.sh cli -- full`). Exit code `0`; `/etc/singbox/config.json` exists; `/usr/local/bin/sing-box check -c /etc/singbox/config.json` exits `0`; `pidof sing-box` prints a PID and `systemctl is-active sing-box.service` prints `active`; `/root/proxy-install-backups/<ts>-<pid>/manifest` exists.
- **Fresh full install (OpenWrt).** Run `PROXY_INSTALL_API_SECRET=<secret> sh install.sh full`. Exit code `0`; config exists and passes `sing-box check`; the script warns that no subscription was added, so `/etc/init.d/sing-box enabled` is false and `pidof sing-box` is empty until a subscription is added via LuCI (`服务 → sing-box → 添加订阅`) and the service is started manually.
- **Existing install re-run.** Run `sh install.sh full` again. Exit code `0`; `/usr/local/bin/sing-box version` reports `1.14.6-reF1nd`; `/etc/singbox/config.json` content is unchanged (compare `sha256sum` before and after); provider cache files remain; the service is still running.
- **Yacd icons only.** Run `sh install.sh yacd`. Exit code `0`; `grep -c 'id="sing-box-policy-icons"' /etc/singbox/ui/index.html` prints `1`; `pidof sing-box` is unchanged from before the run.
- **Yacd update.** Run `sh install.sh yacd-update`. Exit code `0`; the icon style block is present again in `/etc/singbox/ui/index.html`; `/etc/singbox/ui/metacubexd` still exists if it existed before; `pidof sing-box` and `sha256sum /etc/singbox/config.json` are unchanged.
- **Rule-set update.** Run `sh install.sh rules`. Exit code `0`; `/etc/singbox/rules/` contains `.srs`/`.json` files listed in `/etc/singbox/rules.sources.json`; `jq -r '[.route.rule_set[] | select(.type == "remote")] | length' /etc/singbox/config.json` prints `0`; `pidof sing-box` is unchanged when the service was running; no rule-update cron line exists in `/etc/crontabs/root` or `/etc/cron.d/proxy-install-rules`.
- **Proof.** Keep the command transcript plus the independent reads above (config check exit code, `pidof` output, file hashes, backup `manifest`) as the evidence.

## Gotchas

- A fresh OpenWrt install intentionally does not enable or start sing-box; waiting for a running process there is a false failure.
- `full` stops and disables honk if it was running; roll back by re-running engine switching if needed.
- `yacd-update` replaces the `ui/` directory; it never touches `config.json` or the binary. If the upstream DOM no longer matches either known card-header selector, the update aborts and restores the previous `ui/`.
- `rules` refuses to run when `/usr/libexec/proxy-install-update-rules` is absent (run `full` first). A failed download or `sing-box check` leaves live config and rule files untouched.
- Package installation by `apk`/`apt-get` is not rolled back on failure.
- These modes cannot be driven from this Windows Git Bash host; report them as unreachable with the unmet precondition instead of substituting local checks.
