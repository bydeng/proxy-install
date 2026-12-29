---
name: verify-proxy-install
description: Drive and prove proxy-install, a root-run POSIX sh transparent-proxy installer (sing-box reF1nd / honk / mihomo) for OpenWrt/ImmortalWrt 24.10, 25.x, Debian, and Ubuntu. Use when verifying its CLI entry and guards locally, or, on a disposable Linux root target, install, subscription, engine-switch, mihomo, pi shortcut, and rule-update behavior.
---

# Verify proxy-install

`proxy-install` is a single POSIX sh installer CLI (`sh install.sh [mode]`, plus menus
and target web panels). This Windows Git Bash checkout is **not** a target: privileged
modes stop at the root guard. Use a **disposable Linux root target**
(OpenWrt/ImmortalWrt 24.10 or 25.x, or Debian/Ubuntu with systemd). Never run mutating
modes on a real router, production host, or the network you depend on.

## Launch

- Local: from repo root run `sh .claude/skills/verify-proxy-install/verify.sh doctor`;
  require `doctor=OK`. Each drive is one-shot `sh install.sh ...` through `verify.sh cli`.
- Target: copy/clone the repo to a disposable Linux root machine and run
  `sh install.sh <mode>` as root (menus need a TTY). Ready means the command returned
  **and** the end state holds (process alive, config check passes, panel serves) — not
  merely that the script printed a success line.
- Teardown: local drives start no background processes. On a target, restore through
  `/root/proxy-install-backups/<ts>-<pid>/manifest` after stopping the service; do not
  kill by process name.

## Doctor

`verify.sh doctor` is read-only. Require `doctor=OK`; otherwise fix or report the failing
check before driving. Read `host_target=no|yes`:

- `host_target=no`: only `verify.sh repo-check` and local CLI guard drives are allowed.
- `host_target=yes`: privileged modes are allowed; use `VERIFY_ALLOW_TARGET=1` only with
  `verify.sh cli` on that disposable machine.

## Drive

Helper: `sh .claude/skills/verify-proxy-install/verify.sh <command>` (run from repo root).
Run `verify.sh help` for command options. `cli [--] [args...]` runs `sh install.sh` from
the repo root, captures command/env/stdout/stderr/exit code, and exits with the
installer's code; on a target it refuses non-help invocations unless
`VERIFY_ALLOW_TARGET=1`.

Available modes: `sh install.sh --help`. Per-feature entry points, commands, and
observable end states are in `features/README.md`; local CLI contract assertions live in
`tests/repo-check.sh` (run via `verify.sh repo-check`).

## Evidence

Artifacts: `${VERIFY_ARTIFACT_ROOT:-$HOME/.proxy-install-verify-artifacts}/<run-id>/`;
export `VERIFY_RUN_ID` to group drives. Artifacts survive cleanup.

- CLI proof: `cli-*.txt` transcript with command, env override, stdout, stderr, exit code.
- Static proof: `repo-check.txt` recording `OK: repo self-check passed` and `exit=0`.
- Target proof: exercise the real user path, capture the action and exit code, and verify
  side effects independently (config check, process, HTTP panel, files, backup manifest).
  Do not report a target feature as verified from local exit codes; report the attempted
  command and unmet precondition instead. Never weaken a journey to make it pass.
- Keep local drives read-only: never edit repo files, configs, or services for local
  evidence.

## Cleanup

`sh .claude/skills/verify-proxy-install/verify.sh cleanup --run "$VERIFY_RUN_ID"` removes
the run's scratch directory only; artifacts remain. On a target, leave or restore
services only through the backup created by that run.

## Helpers

`verify.sh` is the only shipped script; it uses POSIX tools plus optional `dash`/`bash`/
`node` and never uses `git`. Feature map: `features/README.md`.
