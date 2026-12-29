# `pi` shortcut and installed installer copy

Every successful `full`, `honk`, or `mihomo` install leaves a `pi` command on the target
that opens the installer's interactive menu from any terminal, forwards extra arguments
such as `pi --help`, and runs the installed copy of the installer rather than the
original download location.

## Sub-features

- `pi-install` writes `pi` to `/usr/bin/pi` on OpenWrt/ImmortalWrt and `/usr/local/bin/pi` on Debian/Ubuntu as an executable launcher.
- `pi-launcher-copy` copies the installer to `/usr/libexec/proxy-install/install.sh` (mode 0755), which `pi` invokes with `"$@"`.
- `pi-args` forwards arguments, so `pi --help` prints the same usage as `sh install.sh --help` and exits `0`.
- `pi-shortcuts` maps `pi update` → `update-script`, `pi -c` → `update-config`, `pi -s` → `update-subscription`.
- `pi-menu` with no arguments and a real TTY opens the interactive engine menu; without a TTY it exits non-zero with the non-interactive usage message.

## How to get to it (user POV)

- Provided automatically by `sh install.sh full`, `sh install.sh honk`, and `sh install.sh mihomo`.
- After install, type `pi` in a target terminal (interactive menu), `pi --help` (usage), or the shortcuts `pi update` / `pi -c` / `pi -s`.
- Files live at `/usr/bin/pi` (OpenWrt) or `/usr/local/bin/pi` (Debian/Ubuntu) and `/usr/libexec/proxy-install/install.sh`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target where a `full`, `honk`, or `mihomo` install has just completed (`verify.sh doctor` reports `host_target=yes`).
- A real TTY for the no-argument menu drive; do not leave the menu open.
- Record whether the target is OpenWrt/ImmortalWrt (`/etc/openwrt_release` present) to know the expected `pi` path.

- **Launcher files exist.** Run `ls -l /usr/bin/pi /usr/local/bin/pi 2>&1; stat -c '%a %n' /usr/libexec/proxy-install/install.sh`. Exactly the platform's path exists and is executable (`-rwxr-xr-x` or `0755`), and `/usr/libexec/proxy-install/install.sh` prints `755`.
- **Launcher content.** Run `cat /usr/bin/pi` (or `/usr/local/bin/pi` on Debian/Ubuntu). Output starts with `#!/bin/sh`, contains the `case "${1:-}"` shortcuts for `update`, `-c`, `-s`, and ends with `exec sh '/usr/libexec/proxy-install/install.sh' "$@"`.
- **Argument forwarding.** Run `pi --help >/tmp/pi-help.out 2>/tmp/pi-help.err; echo "exit=$?"; grep -c '用法:' /tmp/pi-help.out`. `exit=0` and the `grep -c` prints `1`; stdout matches `sh install.sh --help`.
- **Menu entry with TTY.** In a terminal run `pi`, observe the two-level `proxy-install · 代理管理` menu with entries `1 sing-box`, `2 honk`, `3 mihomo`, `4 切换代理内核`, `5 更新脚本`, `6 GitHub 加速代理`, then press `0` to exit `0`. Engine menus must not open a third-level menu. Record the transcript.
- **Shortcut mapping.** Run `pi --help` vs `pi update --help`; the launcher content shows the three case branches, and on a target `pi -c` / `pi -s` invoke `update-config` / `update-subscription` (verify via `sh -x` or resulting action).
- **No TTY guard.** Run `pi </dev/null`. Exit code is non-zero and stderr contains `非交互环境请指定模式`.
- **Proof.** Capture the `ls`/`stat` output, `cat` of the launcher, the `pi --help` stdout/exit transcript, and (if exercised) the menu transcript under the run's artifact directory.

## Gotchas

- Run `pi` through its installed path, not `sh install.sh`, so the launcher copy is what is proven.
- `pi --help` is safe on any host; a bare `pi` without a TTY exits with the non-interactive error instead of opening the menu.
- The launcher copy is made by the installer itself; after editing the repo's `install.sh`, re-run `full`/`honk`/`mihomo` before verifying `pi`, or `pi` runs the stale copy.
- Uninstall cleanup must remove the `pi` path for the platform plus `/usr/libexec/proxy-install/`; do not leave them behind on a disposable target.
- Target-only: this Windows Git Bash host has no root install, so report these checks as unreachable locally with the unmet precondition.
