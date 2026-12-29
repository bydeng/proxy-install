# CLI entry and guards

The installer entrypoint explains its modes and options on request, rejects unknown or
duplicated mode arguments before touching the system, and refuses to proceed when it is
not run as root on the target device or on an unsupported distribution/architecture.

## Sub-features

- `cli-help` prints usage, supported platforms, env variables, and engine-conflict notes and exits 0.
- `cli-unknown-arg` rejects an unknown positional argument and exits 2.
- `cli-bad-mode` rejects an unknown `--mode` value and exits 1.
- `cli-dup-mode` rejects a mode supplied twice and exits 1.
- `cli-root-guard` refuses a non-root invocation (no args or env-supplied mode) before the menu or any platform work.
- `cli-mode-alias-env` accepts `PROXY_INSTALL_MODE` as the non-interactive mode source and still enforces root.

## How to get to it (user POV)

- Run `sh install.sh --help` or `sh install.sh -h`.
- Run `sh install.sh <unknown>` or `sh install.sh --mode <unknown>`.
- Run `sh install.sh full full` or `sh install.sh --mode full full`.
- Run `sh install.sh` with no arguments, or `PROXY_INSTALL_MODE=full sh install.sh`.
- Interactive menus (`sh install.sh` as root on the target) are covered by the other feature files.

## Driving it with verify.sh

Preconditions:

- `verify.sh doctor` reports `doctor=OK` and `host_target=no` (this Windows Git Bash host) or `host_target=yes` on a disposable target.
- No `PROXY_INSTALL_MODE` is exported unless a step explicitly sets it.
- `VERIFY_RUN_ID` is exported so all transcripts share one artifact directory.

- **Help.** Run `sh .claude/skills/verify-proxy-install/verify.sh cli -- --help`. Exit code `0`; stdout starts with `proxy-install - 通用 OpenWrt 24.10 / 25.x / Debian / Ubuntu sing-box (reF1nd) 一键安装器` and contains `用法:`; stderr is empty.
- **Unknown positional argument.** Run `sh .claude/skills/verify-proxy-install/verify.sh cli -- bogus`. Exit code `2`; stderr contains `未知参数：bogus`; stdout contains the usage text.
- **Unknown mode value.** Run `sh .claude/skills/verify-proxy-install/verify.sh cli -- --mode bogus`. Exit code `1`; stderr contains `未知模式：bogus` and the list of supported modes.
- **Duplicate mode.** Run `sh .claude/skills/verify-proxy-install/verify.sh cli -- full full`. Exit code `1`; stderr contains `模式重复指定`; no platform or file work happens.
- **Root guard (no args).** Run `sh .claude/skills/verify-proxy-install/verify.sh cli --`. On a non-root host exit code `1`; stderr contains `必须用 root 在目标设备本地运行`. Do not run this on a root target expecting the same result: there it opens the interactive engine menu and needs a TTY.
- **Env-supplied mode still guarded.** Run `PROXY_INSTALL_MODE=full sh .claude/skills/verify-proxy-install/verify.sh cli --`. On a non-root host exit code `1`; stderr contains `必须用 root 在目标设备本地运行`; the transcript's `env:` line shows `PROXY_INSTALL_MODE=full`.
- **Repo contract check.** Run `sh .claude/skills/verify-proxy-install/verify.sh repo-check`. Exit code `0`; the transcript records `OK: repo self-check passed (28 mapped groups, 28 icons)`; `dash -n install.sh` and each LF-normalized `dash -n` step exit `0`.
- **Proof.** The `cli-*.txt` and `repo-check.txt` files under `$HOME/.proxy-install-verify-artifacts/$VERIFY_RUN_ID/` show each command, stdout, stderr, and exit code.

## Gotchas

- `--help` is parsed before the root check, so it succeeds on any host; a bare `sh install.sh` with no arguments on a root target is interactive and will block without a TTY.
- `full`, `yacd`, `yacd-update`, `rules`, `proxy`, `sub-add`, `sub-del`, `template-update`, `honk`, `switch-honk`, `switch-singbox`, `mihomo`, `switch-mihomo`, `mihomo-rules`, `mihomo-template-update`, `mihomo-sub-add`, `mihomo-sub-del`, `update-script` are valid mode names (plus aliases `update-yacd`, `update-rules`, `add-sub`, `del-sub`, `update-template`, `use-honk`, `use-singbox`, `use-mihomo`, `update-mihomo-rules`, `update-mihomo-template`, `add-mihomo-sub`, `del-mihomo-sub`, `self-update`); an unknown value passed via `--mode` exits 1, while an unknown positional argument is caught earlier as an unknown argument and exits 2.
- The script checks the root guard before platform detection, so on this host you never see the "unsupported Linux distribution" error; `host_target=yes` requires root plus `/etc/openwrt_release` (24.10/25.x) or Debian/Ubuntu `/etc/os-release` with `apt-get`.
- On Windows Git Bash, extensionless assets (`assets/rules/proxy-install-update-rules`, `assets/systemd/singbox-wait-wan`, `assets/luci/singbox-ctl`, `assets/init/sing-box.init`) may be checked out with CRLF; raw `dash -n` fails on them, so normalize with `tr -d '\r'` first (as `verify.sh` does). `install.sh` itself is LF.
- ANSI color codes wrap the prefixes in stderr; assert on the message text (for example `未知模式`), not the raw first bytes.
- The repo lives on a network share where `git` reports "dubious ownership"; the helper avoids `git` entirely for this reason.
