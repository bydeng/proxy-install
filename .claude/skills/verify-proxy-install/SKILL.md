---
name: verify-proxy-install
description: Drive and prove proxy-install, a root-run POSIX sh transparent-proxy installer (sing-box reF1nd / honk / mihomo) for OpenWrt/ImmortalWrt 24.10, 25.x, Debian, and Ubuntu. Use when verifying its CLI entry and guards locally, or, on a disposable Linux root target, install, subscription, engine-switch, mihomo, pi shortcut, and rule-update behavior.
---

# Verify proxy-install

`proxy-install` is a single POSIX sh installer CLI (`install.sh`). The user surface is
`sh install.sh [mode]` (interactive menus or non-interactive modes), plus web panels the
installed engines serve on the target: Yacd `:9095/ui/`, dashboard `:9090`, mihomo Clash
panel `:9096/ui/`, doona `http://<LAN IP>:9527/ui/`, and OpenWrt LuCI "服务 → sing-box / daehonk".

This checkout lives on a Windows host under Git Bash (MSYS). That host is **not** a
proxy-install target: `id -u` is non-zero and there is no `/etc/openwrt_release` or
`/etc/os-release`, so every privileged mode stops at the root guard before touching the
system. Locally you can prove the real CLI entry (help, argument/mode validation, root
guard, `PROXY_INSTALL_MODE` env handling) and the repo self-check/syntax contract. Full
install, subscription, honk, and rule-update flows need a **disposable Linux target**
(OpenWrt/ImmortalWrt 24.10 or 25.x, or Debian/Ubuntu with systemd, root). Never run them on a real
router, production host, or the network you depend on.

## Launch

There is no server to start; launch means preparing the checkout and confirming the host
class.

- Local (this host): open Git Bash at the repo root (`cd /w/proxy-install`). Run the
  doctor first. Each drive is one-shot `sh install.sh ...` executed from the repo root
  through the helper so stdout, stderr, and exit code are captured.
- Target (only on a disposable Linux root machine): copy or `git clone` the repo to the
  target, `cd` into it, and run `sh install.sh <mode>` directly as root. Ready means the
  command returned and the observable end state for that mode holds (process alive,
  config present and passing `sing-box check`, panel serving) — not merely that the
  script printed a success line. The interactive menu needs a real TTY; non-interactive
  modes need the env variables named in the feature files.
- Teardown: local drives start no background processes; run the cleanup helper to remove
  scratch. On a target there is no automatic uninstall: the installer keeps a pre-change
  backup under `/root/proxy-install-backups/<timestamp>-<pid>/` with a `manifest`
  (`present|原路径|备份名` or `absent|原路径|`); stop the service (`/etc/init.d/sing-box stop`,
  `/etc/init.d/honk stop`, or `systemctl stop ...`) and restore from that backup if you
  must return the target to its prior state.

## Doctor

```sh
sh .claude/skills/verify-proxy-install/verify.sh doctor
```

Read-only. Reports repo file presence, `host_target=yes|no`, available tools (`sh`,
`bash`, `dash`, `jq`, `node`), `tests/repo-check.sh` result, line-ending state of the
extensionless scripts, and `dash -n` syntax results (`install.sh` directly; the other
scripts after stripping CRLF). `doctor=OK` means the checkout is worth driving locally.
If `host_target=no`, do not attempt `full`, `honk`, `sub-add`, `sub-del`, `rules`,
`yacd*`, `template-update`, `proxy`, or `switch-*` here: they cannot pass the root or
platform guard, and reporting them as verified through the CLI guard path would be false.
If `doctor=FAIL`, fix or report the failing check before driving.

## Drive

Helper: `sh .claude/skills/verify-proxy-install/verify.sh <command>` (run from repo root).

- `cli [--] [args...]` — runs `sh install.sh [args...]` from the repo root and writes the
  command, env override, stdout, stderr, and exit code to the artifacts directory. Exits
  with the installer's exit code. On a real target host it refuses anything except
  `--help`/`-h` unless `VERIFY_ALLOW_TARGET=1` is set.
- `repo-check` — runs `sh tests/repo-check.sh`, `dash -n install.sh`, LF-normalized
  `dash -n` on `assets/rules/proxy-install-update-rules`,
  `assets/init/sing-box.init`, `assets/init/mihomo.init`, `assets/systemd/singbox-wait-wan`,
  `assets/systemd/mihomo-wait-wan`, `assets/luci/singbox-ctl`,
  `bash -n assets/backup/backup.sh`, and (when `node` exists)
  JSON-parse of `config/config.example.json`; writes the transcript.
- `cleanup --run <run-id>` — removes the run's scratch directory; leaves artifacts.

Examples for the locally drivable paths (exact commands):

```sh
export VERIFY_RUN_ID=local-cli
sh .claude/skills/verify-proxy-install/verify.sh cli -- --help
sh .claude/skills/verify-proxy-install/verify.sh cli -- bogus
sh .claude/skills/verify-proxy-install/verify.sh cli -- --mode bogus
sh .claude/skills/verify-proxy-install/verify.sh cli -- full full
sh .claude/skills/verify-proxy-install/verify.sh cli --
PROXY_INSTALL_MODE=full sh .claude/skills/verify-proxy-install/verify.sh cli --
sh .claude/skills/verify-proxy-install/verify.sh repo-check
```

Target-only modes (only on a disposable Linux root target, or with
`VERIFY_ALLOW_TARGET=1` through `cli`):

```sh
sh install.sh full            # adds PROXY_INSTALL_API_SECRET / PROXY_INSTALL_SUBSCRIPTION_URL as needed
sh install.sh sub-add
sh install.sh sub-del
sh install.sh honk
sh install.sh mihomo          # adds PROXY_INSTALL_MIHOMO_SECRET / PROXY_INSTALL_SUBSCRIPTION_URL / PROXY_INSTALL_MIHOMO_UI
sh install.sh mihomo-rules
sh install.sh mihomo-template-update
sh install.sh mihomo-sub-add  # PROXY_INSTALL_SUB_TAG / PROXY_INSTALL_SUBSCRIPTION_URL
sh install.sh mihomo-sub-del  # PROXY_INSTALL_SUB_TAG
sh install.sh switch-honk
sh install.sh update-script   # downloads latest install.sh and refreshes the installed copy + pi
sh install.sh switch-singbox
sh install.sh switch-mihomo
sh install.sh rules
sh install.sh template-update
sh install.sh yacd-update
pi --help                     # after full/honk/mihomo installs the shortcut
pi                            # opens the interactive menu (needs a TTY)
```

Per-feature entry points and observable end states are in `features/`.

## Evidence

Artifacts go to `${VERIFY_ARTIFACT_ROOT:-$HOME/.proxy-install-verify-artifacts}/<run-id>/`
and survive cleanup. Set `VERIFY_RUN_ID` to group several drives in one run.

- CLI proof: the `cli-*.txt` transcript must show the command, the env override, stdout,
  stderr, and exit code. Locally expected: `--help` exits 0 and prints the usage header
  containing `proxy-install` and `用法:`; unknown argument exits 2 with `未知参数`;
  `--mode bogus` exits 1 with `未知模式`; `full full` exits 1 with `模式重复指定`;
  no arguments or `PROXY_INSTALL_MODE=full` without root exits 1 with `必须用 root`.
- Static contract proof: `repo-check.txt` records `OK: repo self-check passed` and
  `exit=0` for each syntax step.
- Target proof standards: exercise the real user path (`sh install.sh <mode>`), capture
  the action and the resulting exit code, and verify side effects independently — for
  example `sing-box check -c /etc/singbox/config.json`, `pidof sing-box` or
  `pidof honk-core`, `curl -fsS http://127.0.0.1:9527/ui/`, the files under
  `/etc/singbox` or `/etc/honk`, and the backup directory's `manifest`. Do not report a
  target feature as verified from local exit codes; if a precondition is missing, report
  the attempted command and the unmet precondition. Never weaken a journey to make it
  pass.
- Do not edit repo files, configs, or services while capturing local evidence. The
  local CLI drives are read-only by construction (they stop at argument parsing or the
  root guard).

## Cleanup

```sh
sh .claude/skills/verify-proxy-install/verify.sh cleanup --run "$VERIFY_RUN_ID"
```

Removes `${TMPDIR:-/tmp}/proxy-install-verify-<run-id>` only; the artifacts directory
stays. No processes are started by local drives, so never kill by process name. On a
target, leave or restore services only through the backup created by that run.

## Helpers

`sh .claude/skills/verify-proxy-install/verify.sh <doctor|repo-check|cli|cleanup|help>`
is the only shipped script. It uses only POSIX shell tools plus optional `dash`, `bash`,
`node`; it never uses `git`, so the network-share "dubious ownership" warning does not
affect it. Feature map: `features/README.md`.
