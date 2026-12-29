# CLI entry and guards

The installer explains its modes on request, rejects unknown or duplicated mode
arguments before touching the system, and refuses to proceed when not run as root on a
supported target device.

## Sub-features

- `cli-help`: `--help` / `-h` prints usage and exits 0.
- `cli-unknown-arg`: unknown positional argument exits 2 with usage.
- `cli-bad-mode`: unknown `--mode` value exits 1.
- `cli-dup-mode`: mode supplied twice exits 1.
- `cli-root-guard`: non-root invocation refuses before menu/platform work.
- `cli-mode-alias-env`: `PROXY_INSTALL_MODE` is accepted as the mode source and still enforces root.

## How to get to it (user POV)

- `sh install.sh --help` / `-h`
- `sh install.sh <unknown>` / `sh install.sh --mode <unknown>`
- `sh install.sh full full` / `sh install.sh --mode full full`
- `sh install.sh` or `PROXY_INSTALL_MODE=full sh install.sh`

## Driving it with verify.sh

Preconditions:

- `verify.sh doctor` reports `doctor=OK`; read `host_target=no|yes`.
- No `PROXY_INSTALL_MODE` is exported unless a step sets it.
- `VERIFY_RUN_ID` is exported so transcripts share one artifact directory.

The local help/argument/mode/duplicate/root-guard/alias contract is asserted by
`tests/repo-check.sh`; `sh .claude/skills/verify-proxy-install/verify.sh repo-check` must
exit `0`. Capture transcripts for a run with:

```sh
sh .claude/skills/verify-proxy-install/verify.sh cli -- --help
sh .claude/skills/verify-proxy-install/verify.sh cli -- bogus
sh .claude/skills/verify-proxy-install/verify.sh cli -- --mode bogus
sh .claude/skills/verify-proxy-install/verify.sh cli -- full full
sh .claude/skills/verify-proxy-install/verify.sh cli --
PROXY_INSTALL_MODE=full sh .claude/skills/verify-proxy-install/verify.sh cli --
```

- **Proof.** `cli-*.txt` and `repo-check.txt` under
  `$HOME/.proxy-install-verify-artifacts/$VERIFY_RUN_ID/` hold each command, stdout,
  stderr, and exit code.

## Gotchas

- `--help` is parsed before the root check; a bare `sh install.sh` on a root target is
  interactive and blocks without a TTY.
- The root guard runs before platform detection; `host_target=yes` requires root plus
  OpenWrt/ImmortalWrt `/etc/openwrt_release` (24.10/25.x) or Debian/Ubuntu
  `/etc/os-release` with `apt-get`.
- Windows Git Bash may check out extensionless assets with CRLF; `verify.sh` normalizes
  with `tr -d '\r'` before `dash -n`. `install.sh` itself is LF.
- stderr prefixes contain ANSI color codes; assert on message text (for example
  `未知模式`), not raw leading bytes.
- On the network share `git` reports dubious ownership; this helper avoids `git`.
