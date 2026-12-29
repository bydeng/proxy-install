# Engine switch and honk

The installer manages three mutually exclusive transparent-proxy engines: sing-box (TUN),
honk (eBPF, experimental), and mihomo (Clash.Meta TUN). Installing honk or switching
engines stops and disables the other engines while keeping their configuration, then
verifies only the chosen engine is running.

## Sub-features

- `honk-install` adds the daeuniverse package source, installs honk (and LuCI on OpenWrt), generates a standard `config.dae`, clears doona admin state, and activates honk.
- `honk-config-keep` re-running the install keeps an existing `/etc/honk/config.dae` unless `PROXY_INSTALL_HONK_REPLACE_CONFIG=1` is set.
- `switch-honk` stops and disables sing-box and starts honk without reinstalling.
- `switch-singbox` stops and disables honk and starts sing-box without reinstalling.
- `honk-status` prints engine states and the doona panel URL from the honk menu.
- `engine-menu` lets the interactive user pick the engine at startup and switch at any time.

## How to get to it (user POV)

- Main menu: `sh install.sh` → `2` honk (install/update, restart, stop, status, switch to honk), `3` mihomo, or `4` switch engine.
- sing-box menu: `11` switch to sing-box.
- Non-interactive: `sh install.sh honk`, `sh install.sh switch-honk` (`use-honk`), `sh install.sh switch-singbox` (`use-singbox`).
- Environment: `PROXY_INSTALL_SUBSCRIPTION_URL`, `PROXY_INSTALL_HONK_LAN_IFACE`, `PROXY_INSTALL_HONK_REPLACE_CONFIG=1`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target with kernel ≥ 6.12; for honk install, OpenWrt/ImmortalWrt 25.12+ (apk) or Debian/Ubuntu with systemd and apt.
- sing-box installed and its `/etc/singbox/config.json` present before switching back.
- A subscription URL for the first honk install.

- **Install and activate honk.** Run `PROXY_INSTALL_SUBSCRIPTION_URL=<url> sh install.sh honk`. Exit code `0`; `pidof honk-core` prints a PID; `pidof sing-box` is empty; `stat -c '%a' /etc/honk/config.dae` prints `600`; `curl -fsS -o /dev/null -w '%{http_code}' http://127.0.0.1:9527/ui/` prints `200` (give it a few seconds); `/etc/singbox/config.json` still exists and its hash is unchanged.
- **Doona admin reset.** After the install, check that `<data_dir>/state/honk.db*` (`/etc/honk/state` on OpenWrt, `/var/lib/honk/state` on Debian/Ubuntu) is absent so the first panel visit asks to create an administrator.
- **Switch back to sing-box.** Run `sh install.sh switch-singbox`. Exit code `0`; `pidof sing-box` prints a PID; `pidof honk-core` is empty; `/etc/honk/config.dae` still exists; `/etc/singbox/config.json` passes `sing-box check`.
- **Switch to honk.** Run `sh install.sh switch-honk`. Exit code `0`; `pidof honk-core` prints a PID; `pidof sing-box` is empty; doona panel still answers `200` on `http://127.0.0.1:9527/ui/`.
- **Only one engine active.** After any switch, assert exactly one of `pidof sing-box`, `pidof honk-core`, and `pidof mihomo` is non-empty.
- **Proof.** Keep the command transcript and independent reads (`pidof` output, HTTP status, config hash before/after, file permissions, state db absence).

## Gotchas

- Never run more than one engine: the script stops/disables the other engines before activating the target, and also disables `dae` on honk activation (honk and dae share the datapath).
- `switch-honk` requires honk to be installed already (`/usr/bin/honk-core` and `/etc/honk/config.dae`); otherwise it exits with an instruction to run `sh install.sh honk` first.
- Installing/updating honk removes doona `honk.db*`; switching engines does not clear the account.
- `honk` needs kernel ≥ 6.12 and OpenWrt ≥ 25.12; lower versions exit with an explicit error.
- honk's doona port is fixed at 9527; never change sing-box's Clash/dashboard APIs to 9527 while both configs coexist.
- Engine switches restart dnsmasq on OpenWrt to clear cached FakeIP answers; that is expected.
- A failed switch restores the previously active engine; verify which process is actually alive instead of trusting the final message.
- Target-only: this Windows Git Bash host cannot run these modes; report the unmet precondition rather than simulating them.
