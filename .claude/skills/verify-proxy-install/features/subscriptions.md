# Subscription management

Subscription management lets the operator add a remote provider to the live sing-box
configuration (and to every provider-backed policy group) or remove one, with the
configuration validated and atomically replaced before the running service reloads.

## Sub-features

- `sub-add` adds a provider with a chosen tag and URL, validates the downloaded node list, and appends the tag to existing provider-backed groups.
- `sub-del` removes a provider and its references, cleans its cache file, and refuses to remove the last provider.
- `sub-preflight` rejects URLs that are unreachable, return HTTP errors, or contain no outbounds/endpoints before modifying anything.
- `sub-rollback` restores the previous config and restarts the old configuration if the reload does not keep the service alive.
- `sub-noninteractive` accepts `PROXY_INSTALL_SUB_TAG` and `PROXY_INSTALL_SUBSCRIPTION_URL` for scripted use.

## How to get to it (user POV)

- Interactive: `sh install.sh` → `1` (sing-box) → `6` add subscription, `7` delete subscription.
- Non-interactive: `sh install.sh sub-add` (`add-sub`) and `sh install.sh sub-del` (`del-sub`).
- Environment: `PROXY_INSTALL_SUB_TAG=<tag>`, `PROXY_INSTALL_SUBSCRIPTION_URL=<url>`.

## Driving it with verify.sh

Preconditions:

- Disposable Linux root target with an installed sing-box (`/etc/singbox/config.json` and `/usr/local/bin/sing-box` present).
- A subscription URL that returns a JSON node list with a non-empty `outbounds` or `endpoints` array.
- At least one existing provider in `config.json` before testing deletion.

- **Add a provider.** Run `PROXY_INSTALL_SUB_TAG=sub2 PROXY_INSTALL_SUBSCRIPTION_URL=<url> sh install.sh sub-add`. Exit code `0`; `jq -r '.providers[].tag' /etc/singbox/config.json` includes `sub2`; `jq -r 'keys_unsorted[0]' /etc/singbox/config.json` prints `providers`; `sing-box check -c /etc/singbox/config.json` exits `0`; if sing-box was running, `pidof sing-box` still prints a PID after the roughly 16-second stability window; a new `/root/proxy-install-backups/<ts>-<pid>/manifest` exists.
- **Reject a bad URL.** Run `PROXY_INSTALL_SUB_TAG=bad PROXY_INSTALL_SUBSCRIPTION_URL=http://127.0.0.1:9/nope sh install.sh sub-add`. Exit code non-zero; `sha256sum /etc/singbox/config.json` equals the hash taken before the run; no `bad` provider and no `bad.json` cache appear.
- **Delete a provider.** Run `PROXY_INSTALL_SUB_TAG=sub2 sh install.sh sub-del`. Exit code `0`; `jq -r '.providers[].tag' /etc/singbox/config.json` no longer contains `sub2`; `/etc/singbox/sub2.json` is gone; the other provider tags remain.
- **Refuse deleting the last provider.** With exactly one provider configured, run `PROXY_INSTALL_SUB_TAG=<only-tag> sh install.sh sub-del`. Exit code `1`; stderr contains `至少保留一个`; `config.json` hash is unchanged.
- **Proof.** Capture the command transcript, the before/after `config.json` hashes, `jq` reads, `sing-box check` exit code, `pidof` state, and backup manifest.

## Gotchas

- The subscription URL is echoed on the terminal for confirmation by design; do not paste it into shared artifacts beyond the transcript, and never commit it.
- `sub-add`/`sub-del` require a real TTY for interactive input; without one, set the env variables or the script exits with a usage error.
- If sing-box is not running, the config is saved but the service is not started; do not report running-state proof in that case.
- A provider whose URL returns HTTP 500, times out, or has an empty node list is rejected before backup and write.
- `sub-del` refuses to remove the last provider; there is always at least one.
- Target-only: this Windows Git Bash host cannot satisfy `/etc/singbox/config.json` or root, so mark this feature unreachable here.
