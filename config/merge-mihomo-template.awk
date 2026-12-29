# Merge the managed parts of a new mihomo public config template into a live
# config, matching the working model of sing-box's config/merge-template.jq:
#   - private settings (proxy-providers, secret, API controller/UI) stay live
#   - managed sections/scalars come from the new template
#   - managed proxy-groups, rule-providers and rules are replaced by the new
#     template's entries; operator-added groups/providers/rules are appended
#   - in local_mode (rule cache manifest exists), managed rule-providers are
#     emitted as local file providers pointing at ./rules/<file>
#
# Invoked as:
#   awk -v live=... -v old=... -v new=... -v geo_prefix=... -v api_port=... \
#       -v local_mode=0|1 -v desired=<manifest.tsv> -f merge-mihomo-template.awk
# Output goes to stdout.

function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function unquote(s) {
	s = trim(s)
	if (s ~ /^".*"$/ || s ~ /^'".*'$/) s = substr(s, 2, length(s) - 2)
	return s
}
function has(fi, key) { return ((fi, key) in seen) }
function subst(s) {
	gsub(/__GEO_PROXY__/, geo_prefix, s)
	gsub(/__MIHOMO_API_PORT__/, api_port, s)
	return s
}
function parse_file(fi, path,   line, key, cur) {
	cur = ""
	while ((getline line < path) > 0) {
		sub(/\r$/, "", line)
		if (line ~ /^[A-Za-z0-9_.-]+:/) {
			key = line
			sub(/:.*/, "", key)
			cur = key
			if (!has(fi, key)) {
				order[fi, ++ocount[fi]] = key
				seen[fi, key] = 1
			}
			header[fi, key] = line
			body[fi, key] = ""
			continue
		}
		if (cur == "") continue
		if (line ~ /^[ \t]*$/) continue
		if (line ~ /^[ \t]*#/) continue
		body[fi, cur] = body[fi, cur] line "\n"
	}
	close(path)
}
function emit_section(fi, key) {
	if (!has(fi, key)) return
	printf "%s", subst(header[fi, key] "\n" body[fi, key])
}
function parse_groups(fi,   text, lines, n, i, line, cur, nm) {
	text = body[fi, "proxy-groups"]
	n = split(text, lines, "\n")
	cur = 0
	for (i = 1; i <= n; i++) {
		line = lines[i]
		if (line == "") continue
		if (line ~ /^  - /) {
			cur++
			gcount[fi] = cur
			glines[fi, cur] = line "\n"
			nm = ""
			if (line ~ /^  - name[ \t]*:/) {
				nm = line
				sub(/^  - name[ \t]*:[ \t]*/, "", nm)
				nm = unquote(nm)
			}
			gname[fi, cur] = nm
			if (nm != "") {
				gnamed[fi, nm] = cur
				if (!((fi, nm) in gseen)) {
					gorder[fi, ++gn[fi]] = nm
					gseen[fi, nm] = 1
				}
			}
		} else if (cur > 0) {
			glines[fi, cur] = glines[fi, cur] line "\n"
		}
	}
}
function emit_groups(   k, nm, idx, out) {
	print "proxy-groups:"
	for (k = 1; k <= gn[3]; k++) {
		nm = gorder[3, k]
		printf "%s", subst(glines[3, gnamed[3, nm]])
	}
	for (k = 1; k <= gn[1]; k++) {
		nm = gorder[1, k]
		if ((2, nm) in gseen) continue
		if ((3, nm) in gseen) continue
		idx = gnamed[1, nm]
		printf "%s", glines[1, idx]
	}
}
function parse_providers(fi,   text, lines, n, i, line, cur, nm) {
	text = body[fi, "rule-providers"]
	n = split(text, lines, "\n")
	cur = 0
	for (i = 1; i <= n; i++) {
		line = lines[i]
		if (line == "") continue
		if (line ~ /^  [A-Za-z0-9_.-]+[ \t]*:/) {
			cur++
			nm = line
			sub(/^  /, "", nm)
			sub(/[ \t]*:.*/, "", nm)
			pcount[fi] = cur
			pname[fi, cur] = nm
			plines[fi, cur] = line "\n"
			if (!((fi, nm) in pseen)) {
				porder[fi, ++pn[fi]] = nm
				pseen[fi, nm] = 1
			}
			pnamed[fi, nm] = cur
		} else if (cur > 0) {
			plines[fi, cur] = plines[fi, cur] line "\n"
		}
	}
}
function emit_providers(   k, nm, idx) {
	print "rule-providers:"
	for (k = 1; k <= pn[3]; k++) {
		nm = porder[3, k]
		if (local_mode == 1) {
			if (!(nm in desired_file)) {
				printf "merge error: new template rule-provider %s missing from source manifest\n", nm > "/dev/stderr"
				bad = 1
				continue
			}
			printf "  %s: {type: file, behavior: %s, format: %s, path: ./rules/%s}\n", nm, desired_beh[nm], desired_fmt[nm], desired_file[nm]
		} else {
			printf "%s", subst(plines[3, pnamed[3, nm]])
		}
	}
	for (k = 1; k <= pn[1]; k++) {
		nm = porder[1, k]
		if ((2, nm) in pseen) continue
		if ((3, nm) in pseen) continue
		idx = pnamed[1, nm]
		printf "%s", plines[1, idx]
	}
}
function parse_rules(fi,   text, lines, n, i, line, content) {
	text = body[fi, "rules"]
	n = split(text, lines, "\n")
	for (i = 1; i <= n; i++) {
		line = lines[i]
		if (line !~ /^[ \t]*-[ \t]/) continue
		content = line
		sub(/^[ \t]*-[ \t]*/, "", content)
		content = trim(content)
		if (content == "") continue
		rtext[fi, ++rcount[fi]] = content
		rseen[fi, content] = 1
	}
}
function emit_rules(   k, content, match_tail) {
	print "rules:"
	match_tail = ""
	for (k = 1; k <= rcount[3]; k++) {
		content = subst(rtext[3, k])
		# Keep the catch-all MATCH rule last so operator custom rules stay reachable.
		if (content ~ /^MATCH[, \t]/) {
			match_tail = match_tail "  - " content "\n"
			continue
		}
		printf "  - %s\n", content
	}
	for (k = 1; k <= rcount[1]; k++) {
		content = rtext[1, k]
		if (content in rseen_old) continue
		if (content in rseen_new) continue
		printf "  - %s\n", content
	}
	printf "%s", match_tail
}
BEGIN {
	if (local_mode == 1) {
		while ((getline line < desired) > 0) {
			sub(/\r$/, "", line)
			if (line == "") continue
			split(line, a, "\t")
			if (a[1] == "") continue
			desired_beh[a[1]] = a[2]
			desired_fmt[a[1]] = a[3]
			desired_file[a[1]] = a[5]
		}
		close(desired)
	}
	parse_file(1, live)
	parse_file(2, old)
	parse_file(3, new)
	parse_groups(1); parse_groups(2); parse_groups(3)
	parse_providers(1); parse_providers(2); parse_providers(3)
	parse_rules(1); parse_rules(2); parse_rules(3)
	# Build per-file rule sets for custom-rule detection.
	for (k = 1; k <= rcount[2]; k++) rseen_old[rtext[2, k]] = 1
	for (k = 1; k <= rcount[3]; k++) rseen_new[rtext[3, k]] = 1

	print "# 由 proxy-install 合并新模板生成（保留订阅、API 密码与自定义策略组/规则）"
	for (i = 1; i <= ocount[3]; i++) {
		key = order[3, i]
		if (key == "proxy-providers" || key == "secret") {
			if (has(1, key)) { print ""; emit_section(1, key) }
			continue
		}
		if (key == "external-controller" || key == "external-ui") {
			print ""
			if (has(1, key)) emit_section(1, key)
			else emit_section(3, key)
			continue
		}
		if (key == "proxy-groups") { print ""; emit_groups(); continue }
		if (key == "rule-providers") { print ""; emit_providers(); continue }
		if (key == "rules") { print ""; emit_rules(); continue }
		print ""
		emit_section(3, key)
	}
	for (i = 1; i <= ocount[1]; i++) {
		key = order[1, i]
		if (has(3, key)) continue
		if (has(2, key)) continue
		print ""
		emit_section(1, key)
	}
	exit (bad ? 1 : 0)
}
