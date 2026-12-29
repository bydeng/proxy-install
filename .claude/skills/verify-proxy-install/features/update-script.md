# Update installer script

`update-script` downloads the latest `install.sh` for the configured repository/branch,
validates that it looks like a complete installer, backs up and atomically replaces the
installed copy at `/usr/libexec/proxy-install/install.sh`, and refreshes the `pi` shortcut
that points at it. It does not touch engine configs, services, or the running process's
already-loaded script.

## Sub-features

- `update-download` fetches `<REPO_SLUG>/<REPO_BRANCH>` `install.sh` via the selected GitHub accelerator and mirror fallback.
- `update-validate` rejects empty, non-installer, truncated, or syntax-broken downloads before touching installed files.
- `update-install` snapshots both `/usr/libexec/proxy-install/install.sh` and `pi`, installs the new copy with mode `0755`, and rewrites the `pi` wrapper.
- `update-noop` reports already-latest without rewriting when the installed copy matches the download and `pi` already points at it.
- `update-menu` exposes the same action as main menu `5`, CLI alias `self-update`, and `pi update`.

## How to get to it (user POV)

- `sh install.sh update-script` (or `PROXY_INSTALL_MODE=update-script`), alias `sh install.sh self-update`.
- `pi update-script` from the installed launcher.
- Interactive main menu `sh install.sh` → `5` 更新脚本; shortcut `pi update`.
- Env: `PROXY_INSTALL_REPO`, `PROXY_INSTALL_BRANCH`, `PROXY_INSTALL_GITHUB_PROXY`, `PROXY_INSTALL_MIRROR` choose source/accelerator.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target (`verify.sh doctor` reports `host_target=yes`) with network access to the repo or a configured mirror/proxy.
- Never run on a production router; the update replaces the installed installer copy.
- `VERIFY_ALLOW_TARGET=1` is required only when driving through `verify.sh cli` on the target.

- **Update installed copy.** On the target record `sha256sum /usr/libexec/proxy-install/install.sh`; run `VERIFY_ALLOW_TARGET=1 PROXY_INSTALL_MODE=update-script sh .claude/skills/verify-proxy-install/verify.sh cli --` (or `sh install.sh update-script`). Exit `0`; the installed copy starts with `#!/bin/sh` and `# proxy-install installer`, `sh -n /usr/libexec/proxy-install/install.sh` exits `0`, `/usr/local/bin/pi` (or `/usr/bin/pi` on OpenWrt) contains `exec sh '/usr/libexec/proxy-install/install.sh' "$@"`, and a new `/root/proxy-install-backups/<ts>-<pid>/manifest` lists `proxy-install-install.sh` and `proxy-install-pi`.
- **Stale copy is replaced.** On the disposable target append `# stale-marker` to `/usr/libexec/proxy-install/install.sh`, rerun update-script: exit `0`, the marker is gone from the installed copy, and the new content matches the upstream `install.sh`.
- **No-op on repeat.** Run update-script again unchanged. Exit `0`; output contains `已是最新版本` (or `无需更新`), installed copy hash is unchanged, and no new backup directory is required.
- **Bad source leaves files intact.** Record the installed copy hash, then run with `PROXY_INSTALL_REPO=nonexistent/nonexistent PROXY_INSTALL_MIRROR=` in a terminal (or through `verify.sh cli`). Exit non-zero; stderr reports download failure; the installed copy hash and `pi` are unchanged. Use a short timeout/network condition if mirror fallback is slow.
- **Menu entry.** In a TTY on the target run `sh install.sh`, choose `5`; the same download/update output appears and the menu returns/exits after the action.
- **Proof.** Keep the CLI transcript (`command`,`env`,`exit`), before/after hashes, `pi` and installed copy contents, and backup manifest.

## Gotchas

- The update writes the installed copy only; it never modifies a repo checkout or the script file currently executing in another shell. The new logic takes effect the next time `pi` or the script is launched.
- If the installed copy is already identical to upstream and `pi` points to it, the command is a no-op and does not create a backup; that is success, not a skipped verification.
- Validation is structural (`# proxy-install installer` header, `parse_args()`, `require_root()`, `sh -n`); a syntactically valid but behaviorally broken upstream script can still be installed. Keep the printed backup path to restore manually if needed.
- Download uses the existing proxy/mirror fallback chain; on a restricted network set `PROXY_INSTALL_GITHUB_PROXY` or `PROXY_INSTALL_MIRROR` explicitly and capture the selected route in the transcript.
- Target-only: this Windows Git Bash host is non-root and not a target, so report the feature unreachable locally with the unmet precondition.
