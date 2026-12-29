#!/bin/sh
# Verification helper for proxy-install (POSIX sh; runs in Git Bash and on Linux).
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/../../.." && pwd)
ARTIFACT_ROOT="${VERIFY_ARTIFACT_ROOT:-${HOME:-/tmp}/.proxy-install-verify-artifacts}"
SCRATCH_BASE="${TMPDIR:-/tmp}"

usage() {
	cat <<'EOF'
usage: verify.sh <command> [args]

  doctor                 read-only check: repo layout, shells, repo self-check,
                         POSIX syntax, whether this host can run privileged modes
  repo-check             run tests/repo-check.sh + syntax checks, capture evidence
  cli [--] [args...]     run `sh install.sh [args...]` from repo root and capture
                         stdout, stderr and exit code as evidence
  cleanup --run <id>     remove scratch dir for <id>; evidence dir is preserved

Artifacts: ${VERIFY_ARTIFACT_ROOT:-$HOME/.proxy-install-verify-artifacts}/<run-id>/
Set VERIFY_RUN_ID to group several drives under one run id.
Set VERIFY_ALLOW_TARGET=1 only on a disposable Linux target to let `cli` run
anything other than --help.
EOF
}

is_target() {
	[ "$(id -u 2>/dev/null || echo 1)" = "0" ] || return 1
	[ -r /etc/openwrt_release ] && return 0
	[ -r /etc/os-release ] && command -v apt-get >/dev/null 2>&1 && return 0
	return 1
}

new_run() {
	RUN_ID="${VERIFY_RUN_ID:-$(date +%Y%m%d-%H%M%S)-$$}"
	ARTIFACT_DIR="$ARTIFACT_ROOT/$RUN_ID"
	SCRATCH_DIR="$SCRATCH_BASE/proxy-install-verify-$RUN_ID"
	mkdir -p "$ARTIFACT_DIR" "$SCRATCH_DIR" || { echo "cannot create run dirs" >&2; exit 1; }
	echo "run=$RUN_ID"
	echo "artifacts=$ARTIFACT_DIR"
	echo "scratch=$SCRATCH_DIR"
}

cmd_doctor() {
	rc=0
	echo "repo_root=$REPO_ROOT"
	for f in install.sh tests/repo-check.sh config/config.example.json config/merge-template.jq \
		config/mihomo.example.yaml config/merge-mihomo-template.awk \
		assets/rules/proxy-install-mihomo-update-rules assets/init/mihomo.init assets/ui-zashboard/index.html \
		assets/luci/mihomo/main.js assets/luci/mihomo-ctl assets/luci/luci-app-mihomo.menu.json \
		assets/rules/proxy-install-update-rules assets/honk/config.dae assets/yacd/group-icons.json \
		assets/mihomo/group-icons.json assets/mihomo/policy-icons.css; do
		if [ -e "$REPO_ROOT/$f" ]; then
			echo "file[$f]=present"
		else
			echo "file[$f]=MISSING"
			rc=1
		fi
	done

	if is_target; then
		echo "host_target=yes"
	else
		echo "host_target=no (needs root + /etc/openwrt_release or Debian/Ubuntu /etc/os-release with apt-get; privileged modes cannot run here)"
	fi

	for t in sh bash dash jq node; do
		if command -v "$t" >/dev/null 2>&1; then
			echo "tool[$t]=$(command -v "$t")"
		else
			echo "tool[$t]=missing"
		fi
	done

	if out=$(cd "$REPO_ROOT" && sh tests/repo-check.sh 2>&1); then
		echo "repo_check=PASS ($out)"
	else
		echo "repo_check=FAIL"
		printf '%s\n' "$out"
		rc=1
	fi

	for f in assets/rules/proxy-install-update-rules assets/rules/proxy-install-mihomo-update-rules \
		assets/init/sing-box.init assets/init/mihomo.init assets/systemd/singbox-wait-wan \
		assets/systemd/mihomo-wait-wan assets/luci/singbox-ctl assets/luci/mihomo-ctl; do
		orig_bytes=$(wc -c < "$REPO_ROOT/$f" 2>/dev/null || echo 0)
		lf_bytes=$(tr -d '\r' < "$REPO_ROOT/$f" 2>/dev/null | wc -c)
		if [ "$orig_bytes" = "$lf_bytes" ]; then
			echo "eol[$f]=lf"
		else
			echo "eol[$f]=crlf-in-working-tree (normalized before dash -n)"
		fi
	done

	if command -v dash >/dev/null 2>&1; then
		if (cd "$REPO_ROOT" && dash -n install.sh) 2>/dev/null; then
			echo "dash_syntax[install.sh]=PASS"
		else
			echo "dash_syntax[install.sh]=FAIL"
			rc=1
		fi
		for f in assets/rules/proxy-install-update-rules assets/rules/proxy-install-mihomo-update-rules assets/init/sing-box.init \
			assets/init/mihomo.init assets/systemd/singbox-wait-wan \
			assets/systemd/mihomo-wait-wan assets/luci/singbox-ctl assets/luci/mihomo-ctl; do
			if (cd "$REPO_ROOT" && tr -d '\r' < "$f" | dash -n) 2>/dev/null; then
				echo "dash_syntax[$f]=PASS"
			else
				echo "dash_syntax[$f]=FAIL"
				rc=1
			fi
		done
	else
		echo "dash_syntax=SKIPPED (dash missing)"
	fi

	echo "artifacts_root=$ARTIFACT_ROOT"
	if [ "$rc" = 0 ]; then echo "doctor=OK"; else echo "doctor=FAIL"; fi
	return "$rc"
}

cmd_repo_check() {
	new_run
	log="$ARTIFACT_DIR/repo-check.txt"
	rc=0

	out=$(cd "$REPO_ROOT" && sh tests/repo-check.sh 2>&1)
	r=$?
	{
		printf '$ sh tests/repo-check.sh\n%s\nexit=%s\n\n' "$out" "$r"
	} > "$log"
	echo "tests/repo-check.sh exit=$r"
	[ "$r" = 0 ] || rc=1

	if command -v dash >/dev/null 2>&1; then
		r=0
		(cd "$REPO_ROOT" && dash -n install.sh) >/dev/null 2>&1 || r=$?
		printf '$ dash -n install.sh\nexit=%s\n\n' "$r" >> "$log"
		echo "dash -n install.sh exit=$r"
		[ "$r" = 0 ] || rc=1

		for f in assets/rules/proxy-install-update-rules assets/rules/proxy-install-mihomo-update-rules assets/init/sing-box.init \
			assets/init/mihomo.init assets/systemd/singbox-wait-wan \
			assets/systemd/mihomo-wait-wan assets/luci/singbox-ctl assets/luci/mihomo-ctl; do
			r=0
			(cd "$REPO_ROOT" && tr -d '\r' < "$f" | dash -n) >/dev/null 2>&1 || r=$?
			printf '$ tr -d "\\r" < %s | dash -n\nexit=%s\n\n' "$f" "$r" >> "$log"
			echo "dash -n $f (LF normalized) exit=$r"
			[ "$r" = 0 ] || rc=1
		done
	else
		printf 'dash: skipped (not installed)\n\n' >> "$log"
		echo "dash: skipped (not installed)"
	fi

	if command -v bash >/dev/null 2>&1; then
		r=0
		(cd "$REPO_ROOT" && bash -n assets/backup/backup.sh) >/dev/null 2>&1 || r=$?
		printf '$ bash -n assets/backup/backup.sh\nexit=%s\n\n' "$r" >> "$log"
		echo "bash -n assets/backup/backup.sh exit=$r"
		[ "$r" = 0 ] || rc=1
	fi

	if command -v node >/dev/null 2>&1; then
		r=0
		node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))' \
			"$REPO_ROOT/config/config.example.json" >/dev/null 2>&1 || r=$?
		printf '$ node JSON.parse config/config.example.json\nexit=%s\n\n' "$r" >> "$log"
		echo "JSON config/config.example.json exit=$r"
		[ "$r" = 0 ] || rc=1
	else
		printf 'node JSON check: skipped (node not installed)\n\n' >> "$log"
		echo "node JSON check: skipped (node not installed)"
	fi

	echo "artifact=$log"
	echo "exit=$rc"
	return "$rc"
}

cmd_cli() {
	[ "${1:-}" = "--" ] && shift

	if is_target; then
		safe=0
		if [ "$#" -eq 1 ] && { [ "$1" = "--help" ] || [ "$1" = "-h" ]; }; then
			safe=1
		fi
		if [ "$safe" = 0 ] && [ "${VERIFY_ALLOW_TARGET:-0}" != 1 ]; then
			echo "REFUSED: mutating or interactive install.sh invocation on a target host; set VERIFY_ALLOW_TARGET=1 only on a disposable target" >&2
			exit 2
		fi
	fi

	new_run
	base="noargs"
	if [ "$#" -gt 0 ]; then
		base=$(printf '%s' "$1" | sed 's/[^A-Za-z0-9_-]/_/g')
		[ -n "$base" ] || base="arg"
	fi
	if [ -n "${PROXY_INSTALL_MODE:-}" ]; then
		base="env-$(printf '%s' "$PROXY_INSTALL_MODE" | sed 's/[^A-Za-z0-9_-]/_/g')"
	fi
	name="cli-$base.txt"
	i=2
	while [ -e "$ARTIFACT_DIR/$name" ]; do
		name="cli-$base-$i.txt"
		i=$((i + 1))
	done

	out="$SCRATCH_DIR/stdout.txt"
	err="$SCRATCH_DIR/stderr.txt"
	cd "$REPO_ROOT" || exit 1
	rc=0
	if [ "$#" -gt 0 ]; then
		sh install.sh "$@" > "$out" 2> "$err" || rc=$?
	else
		sh install.sh > "$out" 2> "$err" || rc=$?
	fi

	{
		printf 'command: sh install.sh'
		for a in "$@"; do printf ' %s' "$a"; done
		printf '\n'
		printf 'env: PROXY_INSTALL_MODE=%s\n' "${PROXY_INSTALL_MODE:-<unset>}"
		printf 'cwd: %s\n' "$REPO_ROOT"
		printf 'exit: %s\n' "$rc"
		printf '%s\n' '--- stdout ---'
		cat "$out"
		printf '%s\n' '--- stderr ---'
		cat "$err"
	} > "$ARTIFACT_DIR/$name"

	echo "artifact=$ARTIFACT_DIR/$name"
	echo "exit=$rc"
	return "$rc"
}

cmd_cleanup() {
	[ "${1:-}" = "--run" ] && shift
	id="${1:-}"
	case "$id" in
		''|.|..|*[!A-Za-z0-9._-]*)
			echo "usage: verify.sh cleanup --run <run-id>" >&2
			exit 2 ;;
	esac
	scrub="$SCRATCH_BASE/proxy-install-verify-$id"
	if [ -d "$scrub" ]; then
		rm -rf "$scrub"
		echo "removed scratch: $scrub"
	else
		echo "no scratch dir: $scrub"
	fi
	art="$ARTIFACT_ROOT/$id"
	if [ -d "$art" ]; then
		echo "artifacts preserved: $art"
	else
		echo "artifacts dir not present: $art"
	fi
}

cmd="${1:-help}"
[ "$#" -gt 0 ] && shift
case "$cmd" in
	doctor) cmd_doctor ;;
	repo-check) cmd_repo_check ;;
	cli) cmd_cli "$@" ;;
	cleanup) cmd_cleanup "$@" ;;
	-h|--help|help) usage ;;
	*) usage >&2; exit 2 ;;
esac
