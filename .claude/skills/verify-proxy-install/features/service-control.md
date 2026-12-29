# Service control for the three engines

Each installed engine (sing-box, honk, mihomo) can be restarted, stopped, and queried for
status from the engine menu or non-interactively, without reinstalling or changing
configuration. Restart refuses to start an engine while another engine is enabled or
running, preserving the one-active-engine rule.

## Sub-features

- `svc-restart` restarts one engine via its init script (OpenWrt) or systemd unit (Debian/Ubuntu) and waits for its process to come up.
- `svc-stop` stops one engine and waits for the process to exit; boot enablement is left unchanged.
- `svc-status` prints all three engine states plus config path and panel/API URLs; sing-box also prints its version and Yacd URLs.
- `svc-menu` exposes the actions in each engine menu (`sing-box` 10/11/12, `honk` 4/5, `mihomo` 10/11; status is entry 3 for honk/mihomo).
- `svc-guard` makes restart fail when another engine is enabled or running, pointing to the engine-switch menu.

## How to get to it (user POV)

- `sh install.sh restart-singbox|stop-singbox|status-singbox` and the same `restart-`/`stop-`/`status-` names for `honk` and `mihomo`.
- Interactive: main menu → engine menu → 服务控制 entries (restart/stop/status).
- `pi restart-mihomo`, `pi stop-singbox`, `pi status-honk`, and so on through the installed launcher.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target with at least one engine installed (`verify.sh doctor` reports `host_target=yes`).
- A running service manager (procd on OpenWrt/ImmortalWrt, systemd on Debian/Ubuntu); `VERIFY_ALLOW_TARGET=1` when using `verify.sh cli`.
- Never stop/restart an engine on a host whose network you depend on.

- **Status.** Run `VERIFY_ALLOW_TARGET=1 PROXY_INSTALL_MODE=status-mihomo sh .claude/skills/verify-proxy-install/verify.sh cli --` (repeat for singbox/honk). Exit `0`; stdout includes `mihomo 状态：`, `sing-box 状态：`, `honk 状态：`, the config path, and the panel/API URL for that engine; status changes no process or file.
- **Stop.** With the target engine running, run `... stop-<engine>` (or menu 停止). Exit `0`; `pidof <process>` is empty (`sing-box`, `honk-core`, `mihomo`), the config file is untouched, and `status-<engine>` reports `已启用（未运行）` or `已安装（未启用）`. Enablement state is unchanged.
- **Restart.** With only the target engine enabled, run `... restart-<engine>`. Exit `0`; `pidof <process>` is non-empty, `status-<engine>` reports `运行中`, and when the engine was stopped the restart starts it again. The config file hash is unchanged.
- **Conflict guard.** Configure/enable a second engine (or leave another engine running), then run `restart-<target>`. Exit non-zero; stderr contains `避免多个内核同时运行`; the target is not started and the other engine remains untouched. Stop the other engine or use engine switch instead.
- **Not installed.** On a target without that engine installed, `restart-<engine>` and `stop-<engine>` exit non-zero with `尚未安装`; `status-<engine>` still exits `0` and prints `未安装`.
- **Proof.** Keep CLI transcripts, before/after `pidof` output, `status-*` output, config hashes, and service manager state (`/etc/init.d/<svc> enabled` or `systemctl is-enabled`).

## Gotchas

- `stop-*` only stops the service; it does not disable boot autostart. The engine may start again after reboot.
- Restart refuses when another engine is enabled or running; use main menu `4` (engine switch) or stop the other engine first.
- On OpenWrt `init restart` may return before the process is up; the script waits up to 20s for `pidof` and fails if it never appears.
- `status-singbox` prints the default Yacd/API ports 9095/9090; custom configs with different ports still show the defaults.
- Target-only: this Windows Git Bash host cannot run these modes; report the unmet precondition instead of simulating service control.
