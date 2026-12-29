# GitHub proxy, rules, and template update

The installer offers a GitHub download accelerator selector, a manual rule-set refresh,
and a template-update mode that syncs new managed policy groups and rules into the live
configuration while preserving subscriptions, secrets, and operator customizations.

## Sub-features

- `github-proxy-select` lists built-in accelerators (`https://github.ddyb.cc/`, `https://ghp.ddyb.cc/`) and custom prefixes, saves the choice, or clears it.
- `github-proxy-env` temporarily overrides the saved choice with `PROXY_INSTALL_GITHUB_PROXY` without changing the saved file.
- `rules-manual` runs the installed updater to download, validate with `sing-box check`, and atomically replace rule caches; no cron or timer is created.
- `template-update` merges managed outbounds, route rules, DNS rules, and rule sets from the new template using the installed old template as baseline.
- `template-preserve` keeps providers, provider-backed group references, secrets, experimental/DNS servers, and custom outbounds/rules untouched.
- `template-noop` makes no config change and no reload when the live config already matches the new template.

## How to get to it (user POV)

- Interactive: `sh install.sh` → `6` GitHub 加速代理; `1` (sing-box) → `4` manual rule-set update, `5` update config template.
- Non-interactive: `sh install.sh proxy`, `sh install.sh rules` (`update-rules`), `sh install.sh template-update` (`update-template`).
- Installed updater directly: `/usr/libexec/proxy-install-update-rules`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target with a working sing-box installation (`/etc/singbox/config.json`, `/usr/libexec/proxy-install-update-rules` present).
- `/etc/singbox/config.example.json` (the previously installed template baseline) exists for `template-update`.
- A real TTY for `proxy` (`/dev/tty` readable/writable).

- **Select GitHub proxy.** In a TTY run `sh install.sh proxy`, choose a listed number, then press Enter. Exit code `0`; `/etc/proxy-install/github-proxy` exists with mode `600` and contains the chosen prefix; `/etc/proxy-install/github-proxies.list` exists. On a custom prefix (`a`), it must start with `http://` or `https://` and gets a trailing `/`.
- **Clear proxy selection.** In the same menu choose `c`. `/etc/proxy-install/github-proxy` and the legacy `/etc/singbox-install/github-proxy` are removed.
- **Proxy needs a terminal.** Run `sh install.sh proxy` without a TTY. Exit code non-zero; stderr contains `代理设置需要在交互终端运行`.
- **Manual rules update.** Run `sh install.sh rules`. Exit code `0`; files listed in `/etc/singbox/rules.sources.json` exist under `/etc/singbox/rules/`; `jq -r '[.route.rule_set[] | select(.type == "remote")] | length' /etc/singbox/config.json` prints `0`; `pidof sing-box` is unchanged from before; no `/etc/cron.d/proxy-install-rules` and no rule-update crontab line is created.
- **Template update.** Run `sh install.sh template-update`. Exit code `0`; a backup at `/root/proxy-install-backups/<ts>-<pid>/manifest` contains `config.json`, `config.example.json`, and `rules.sources.json` snapshots; `sha256sum` of the live provider list and secrets is unchanged (`jq -S '.providers'`, `.services`, `.experimental` before vs after); `/etc/singbox/config.example.json` now matches the repo's `config/config.example.json`; `sing-box check -c /etc/singbox/config.json` exits `0`; if nothing changed, no reload happens and the message says the template is already latest.
- **Proof.** Keep transcripts, before/after `jq -S` extraction of providers/services/experimental, `sing-box check` exit code, backup manifest listing, and `pidof` snapshots.

## Gotchas

- `proxy` requires an interactive terminal; it cannot be driven non-interactively. `PROXY_INSTALL_GITHUB_PROXY` only overrides the current process and does not change saved state.
- `rules`/`template-update` refuse `--config` and require an existing installed sing-box and updater.
- `template-update` requires the old `/etc/singbox/config.example.json`; never delete that file manually or the managed baseline is lost.
- `template-update` treats template changes as managed only for groups/rules that differ between the old and new templates; operator-added items present in live config are appended after managed ones, not overwritten.
- Rule downloads print tags and results, not URLs; subscription URLs and secrets must never appear in committed files or shared logs.
- No scheduled rule update exists by design; verifying that no cron file appears is part of the proof.
- Target-only: this Windows Git Bash host cannot satisfy `/etc/singbox` or root, so mark these modes unreachable locally.
