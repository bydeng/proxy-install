# proxy-install verification map

This directory is the maintained source for verifying user-facing behavior of
proxy-install. Read this index before driving, then use the matching feature file as the
recipe. The primary surface is the installer CLI `sh install.sh [mode]`; secondary
surfaces are the web panels served on the target.

## Baseline preconditions

- Repo root is the current directory (`/w/proxy-install` in Git Bash on this host).
- The helper is invoked as `sh .claude/skills/verify-proxy-install/verify.sh <command>`.
- Export `VERIFY_RUN_ID=<name>` so every drive of one verification session lands in the
  same artifact directory.
- Run `verify.sh doctor` and require `doctor=OK`; read `host_target=yes|no`.
- `host_target=no` (this Windows/Git Bash host): only the CLI entry/guard paths and
  `repo-check` may be driven. Never claim install, subscription, engine-switch, or rule
  behavior from this host.
- `host_target=yes` (a disposable Linux root target): privileged modes are allowed; set
  `VERIFY_ALLOW_TARGET=1` only for `verify.sh cli` on that disposable machine.
- Never drive a shared or production router/host with mutating modes.

## Driving conventions

- Start every recipe from the baseline state unless the feature says otherwise.
- Treat commands literally; keep quoted names and flags unchanged.
- Run CLI drives from the repo root through `verify.sh cli -- <args...>` so stdout,
  stderr, and exit code are captured.
- `verify.sh cli` exits with the installer's exit code; a non-zero code can be the
  expected proof (for example argument errors and root-guard refusal).
- Independent side effects (files, service state, panel HTTP) are checked with the
  commands in each feature file; never infer them from a success message.

## Proof and skip reporting

- Capture the action and the resulting state, not only the final message.
- CLI proof includes the command, stdout, stderr, and exit code in `cli-*.txt`.
- Static proof includes `repo-check.txt` with each command's exit code.
- Target proof includes the exit code plus an independent read of the end state
  (config check, process, HTTP response, files, backup manifest).
- Record the feature ID and entry point used with every artifact.
- Report an unreachable path with the attempted command and the unmet precondition
  (for example "needs root Linux target; host_target=no here").
- Do not report a skipped entry point as verified through a different path.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible
behavior. It then uses exactly four H2 sections in this order.

1. `Sub-features` lists short IDs with one line for each behavior.
2. `How to get to it (user POV)` lists every user entry point.
3. `Driving it with verify.sh` starts with `Preconditions:` and uses labeled bullets that pair each user action with an exact command and observable result.
4. `Gotchas` lists traps that can waste or invalidate a verification run.

## Features

- [CLI entry and guards](./cli-entry-and-guards.md) covers help, argument/mode validation, root and platform guards, and env-supplied mode; drivable on this local host.
- [sing-box full install and updates](./singbox-full-install.md) covers `full`, `yacd`, `yacd-update`, and `rules`; Linux root target only.
- [Subscription management](./subscriptions.md) covers `sub-add` and `sub-del`; Linux root target only.
- [Engine switch and honk](./engine-switch-honk.md) covers `honk`, `switch-honk`, `switch-singbox`, and the interactive engine menu; Linux root target only.
- [mihomo install, dashboard, rules, subscriptions, and template update](./mihomo.md) covers `mihomo`, `mihomo-rules`, `mihomo-template-update`, `mihomo-sub-add`, `mihomo-sub-del`, `switch-mihomo`, API password, dashboard selection, config preservation, and local rule caching; Linux root target only.
- [GitHub proxy, rules, and template update](./github-proxy-rules-template.md) covers `proxy`, manual rule updates, and `template-update`; Linux root target only.
- [`pi` shortcut and installed installer copy](./pi-shortcut.md) covers the post-install `pi` launcher, its installed copy, argument forwarding, and TTY guard; Linux root target only.
- [Update installer script](./update-script.md) covers `update-script` / `self-update` / menu `5`: download, validation, atomic replacement and `pi` refresh; Linux root target only.
