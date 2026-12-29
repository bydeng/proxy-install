'use strict';
'require view';
'require fs';
'require ui';
'require rpc';
'require poll';

const CTL = '/usr/libexec/singbox-ctl';
const CONF = '/etc/singbox/config.json';
const CAND = '/etc/singbox/config.json.candidate';
const SERVICE = 'sing-box';
const STYLE_ID = 'proxy-install-singbox-style';

const callServiceList = rpc.declare({
	object: 'service',
	method: 'list',
	params: ['name'],
	expect: { '': {} }
});

const callInitAction = rpc.declare({
	object: 'rc',
	method: 'init',
	params: ['name', 'action']
});

const callLogRead = rpc.declare({
	object: 'log',
	method: 'read',
	params: ['lines', 'stream', 'oneshot'],
	expect: { log: [] }
});

function notify(text, type) {
	return ui.addTimeLimitedNotification(null, E('p', text), 8000, type);
}

function serviceState(name) {
	return L.resolveDefault(callServiceList(name), {}).then(function(res) {
		const instances = Object.values((res && res[name] && res[name].instances) || {});
		const inst = instances.find(function(i) { return i.running; });
		return { running: !!inst, pid: inst ? inst.pid : null };
	});
}

async function waitRunning(name, wanted, tries) {
	let state = await serviceState(name);
	for (let i = 0; i < (tries || 12) && state.running !== wanted; i++) {
		await new Promise(function(resolve) { setTimeout(resolve, 500); });
		state = await serviceState(name);
	}
	return state.running === wanted;
}

function escapeHTML(s) {
	return String(s).replace(/[&<>]/g, function(c) {
		return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c];
	});
}

function span(cls, text) {
	return '<span class="' + cls + '">' + escapeHTML(text) + '</span>';
}

function logIsError(line) {
	return /\b(ERROR|FATAL|PANIC)\b/.test(line) || /level=(?:error|fatal|panic)\b/i.test(line);
}

function logIsWarn(line) {
	return /\bWARN(?:ING)?\b/.test(line) || /level=warning\b/i.test(line);
}

/* ---------------- syntax highlighting ---------------- */

function highlightJSONLine(line) {
	const re = /"(?:\\.|[^"\\])*"|-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b|\b(?:true|false|null)\b|[\[\]{},:]/g;
	let out = '', pos = 0, m;
	while ((m = re.exec(line)) !== null) {
		out += escapeHTML(line.slice(pos, m.index));
		const tok = m[0];
		let cls = '';
		if (tok[0] === '"') {
			cls = /^\s*:/.test(line.slice(re.lastIndex)) ? 'pi-key' : 'pi-str';
		} else if (tok === 'true' || tok === 'false' || tok === 'null') {
			cls = 'pi-lit';
		} else if (/^-?\d/.test(tok)) {
			cls = 'pi-num';
		} else if (/^[{}\[\],:]$/.test(tok)) {
			cls = 'pi-punc';
		}
		out += cls ? span(cls, tok) : escapeHTML(tok);
		pos = re.lastIndex;
	}
	return out + escapeHTML(line.slice(pos));
}

function highlightText(text, lang) {
	if (lang === 'yaml')
		return String(text).split('\n').map(highlightYAMLLine).join('\n');
	return String(text).split('\n').map(highlightJSONLine).join('\n');
}

/* Minimal YAML highlighter (single-line tokenizer; comments, keys, quoted/
 * plain scalars, anchors/aliases, flow collections, numbers, booleans). */
const YAML_BOOL = /^(?:true|false|null|yes|no|on|off|~)$/i;
const YAML_NUM = /^[-+]?(?:0x[0-9a-fA-F]+|0o[0-7]+|\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)$/;

function yamlCommentIndex(line) {
	let single = false, dbl = false;
	for (let i = 0; i < line.length; i++) {
		const ch = line.charAt(i);
		if (dbl) {
			if (ch === '\\') { i++; continue; }
			if (ch === '"') dbl = false;
			continue;
		}
		if (single) {
			if (ch === "'") {
				if (line.charAt(i + 1) === "'") { i++; continue; }
				single = false;
			}
			continue;
		}
		if (ch === '"') { dbl = true; continue; }
		if (ch === "'") { single = true; continue; }
		if (ch === '#' && (i === 0 || /\s/.test(line.charAt(i - 1))))
			return i;
	}
	return -1;
}

function highlightYAMLFlow(text) {
	const re = /"(?:\\.|[^"\\])*"|'(?:''|[^'])*'|&[A-Za-z0-9_.-]+|\*[A-Za-z0-9_.-]+|[-+]?\b\d+(?:\.\d+)?\b|\b(?:true|false|null|yes|no|on|off)\b|[\[\]{},]|[^\s\[\]{},]+/g;
	let out = '', pos = 0, m;
	while ((m = re.exec(text)) !== null) {
		out += escapeHTML(text.slice(pos, m.index));
		const tok = m[0];
		let cls = 'pi-str';
		if (tok.charAt(0) === '"' || tok.charAt(0) === "'") cls = 'pi-str';
		else if (tok.charAt(0) === '&' || tok.charAt(0) === '*') cls = 'pi-anc';
		else if (/^[\[\]{},]$/.test(tok)) cls = 'pi-punc';
		else if (YAML_BOOL.test(tok)) cls = 'pi-lit';
		else if (YAML_NUM.test(tok)) cls = 'pi-num';
		else if (tok.charAt(tok.length - 1) === ':') cls = 'pi-key';
		out += span(cls, tok);
		pos = re.lastIndex;
	}
	return out + escapeHTML(text.slice(pos));
}

function highlightYAMLValue(text) {
	const trimmed = text.trim();
	if (!trimmed) return escapeHTML(text);
	const lead = text.slice(0, text.indexOf(trimmed));
	const rest = text.slice(text.indexOf(trimmed));
	let cls = 'pi-str';
	if (trimmed.charAt(0) === '"' || trimmed.charAt(0) === "'") cls = 'pi-str';
	else if (/^[|>][-+0-9]*$/.test(trimmed)) cls = 'pi-lit';
	else if (trimmed.charAt(0) === '{' || trimmed.charAt(0) === '[') return escapeHTML(lead) + highlightYAMLFlow(rest);
	else if (trimmed.charAt(0) === '&' || trimmed.charAt(0) === '*') return escapeHTML(lead) + highlightYAMLFlow(rest);
	else if (YAML_BOOL.test(trimmed)) cls = 'pi-lit';
	else if (YAML_NUM.test(trimmed)) cls = 'pi-num';
	return escapeHTML(lead) + span(cls, rest);
}

function highlightYAMLLine(line) {
	const cidx = yamlCommentIndex(line);
	const code = cidx >= 0 ? line.slice(0, cidx) : line;
	const comment = cidx >= 0 ? line.slice(cidx) : '';
	if (!code) return comment ? span('pi-com', comment) : '';
	let out = '';
	if (/^[ \t]*(?:---|\.\.\.)[ \t]*$/.test(code)) {
		out = span('pi-punc', code);
	} else {
		const keyRe = /^([ \t]*(?:-[ \t]+)?)(?:"((?:\\.|[^"\\])*)"|'((?:''|[^'])*)'|([^#:@"'\n][^#:\n]*?))([ \t]*:)(?=[ \t]|$)/;
		const km = keyRe.exec(code);
		if (km) {
			out += escapeHTML(km[1]);
			const keyText = km[2] !== undefined ? '"' + km[2] + '"'
				: (km[3] !== undefined ? "'" + km[3] + "'" : km[4]);
			out += span('pi-key', keyText) + span('pi-punc', km[5]);
			out += highlightYAMLValue(code.slice(km[0].length));
		} else {
			const lm = /^([ \t]*)(-[ \t]+)(.*)$/.exec(code);
			if (lm) {
				out += escapeHTML(lm[1]) + span('pi-punc', lm[2]) + highlightYAMLValue(lm[3]);
			} else {
				out += highlightYAMLValue(code);
			}
		}
	}
	if (comment) out += span('pi-com', comment);
	return out;
}

/* ---------------- code editor ---------------- */

function createEditor(text, lang, opts) {
	opts = opts || {};
	const gutter = E('pre', { 'class': 'pi-gutter', 'aria-hidden': 'true' });
	const pre = E('pre', { 'class': 'pi-highlight', 'aria-hidden': 'true' });
	const textarea = E('textarea', {
		'class': 'pi-input',
		'spellcheck': 'false',
		'autocomplete': 'off',
		'autocapitalize': 'off',
		'wrap': 'off'
	});
	const posEl = E('span', { 'class': 'pi-muted' }, '');
	const statsEl = E('span', { 'class': 'pi-muted' }, '');
	const fullButton = E('button', { 'class': 'btn cbi-button', 'type': 'button' }, '全屏');
	const foot = E('div', { 'class': 'pi-editor-foot' }, [
		E('span', {}, [ posEl, ' · ', statsEl ]),
		fullButton
	]);
	const node = E('div', { 'class': 'pi-editor' }, [
		E('div', { 'class': 'pi-editor-body' }, [
			gutter,
			E('div', { 'class': 'pi-editor-code' }, [ pre, textarea ])
		]),
		foot
	]);

	const syncScroll = function() {
		pre.scrollTop = textarea.scrollTop;
		pre.scrollLeft = textarea.scrollLeft;
		gutter.scrollTop = textarea.scrollTop;
	};
	const updatePos = function() {
		const val = textarea.value;
		const start = textarea.selectionStart || 0;
		const before = val.slice(0, start);
		const line = before.split('\n').length;
		const col = start - before.lastIndexOf('\n');
		const lines = val.split('\n').length;
		posEl.textContent = '行 ' + line + '，列 ' + col;
		statsEl.textContent = lines + ' 行 · ' + val.length + ' 字符';
	};
	const paint = function() {
		const val = textarea.value;
		const lines = val.split('\n');
		pre.innerHTML = highlightText(val, lang) + '\n';
		let nums = '';
		for (let i = 1; i <= lines.length; i++)
			nums += (i > 1 ? '\n' : '') + i;
		gutter.textContent = nums + '\n';
		const width = String(lines.length).length;
		gutter.style.minWidth = 'calc(' + (width + 1) + 'ch + 16px)';
		syncScroll();
		updatePos();
	};
	const fireInput = function() {
		paint();
		if (opts.onInput) opts.onInput();
	};
	const insertText = function(str) {
		if (document.execCommand && document.execCommand('insertText', false, str)) {
			paint();
			if (opts.onInput) opts.onInput();
			return;
		}
		textarea.setRangeText(str, textarea.selectionStart, textarea.selectionEnd, 'end');
		fireInput();
	};
	const replaceRange = function(start, end, str, selStart, selEnd) {
		textarea.setRangeText(str, start, end, 'preserve');
		textarea.selectionStart = selStart;
		textarea.selectionEnd = selEnd;
		fireInput();
	};

	textarea.value = text;
	paint();
	textarea.addEventListener('input', fireInput);
	textarea.addEventListener('scroll', syncScroll);
	textarea.addEventListener('click', updatePos);
	textarea.addEventListener('keyup', updatePos);
	textarea.addEventListener('select', updatePos);
	textarea.addEventListener('focus', function() {
		textarea.style.caretColor = getComputedStyle(pre).color || getComputedStyle(document.body).color;
	});
	textarea.addEventListener('keydown', function(ev) {
		const mod = ev.ctrlKey || ev.metaKey;
		if (mod && !ev.altKey && (ev.key === 's' || ev.key === 'S')) {
			ev.preventDefault();
			if (opts.onSave) opts.onSave();
			return;
		}
		if (ev.key === 'Escape' && node.classList.contains('pi-editor-full')) {
			ev.preventDefault();
			setFullscreen(false);
			return;
		}
		const val = textarea.value;
		const start = textarea.selectionStart;
		const end = textarea.selectionEnd;
		if (ev.key === 'Tab' && !ev.ctrlKey && !ev.altKey && !ev.metaKey) {
			ev.preventDefault();
			const lineStart = val.lastIndexOf('\n', start - 1) + 1;
			const multi = val.slice(start, end).indexOf('\n') >= 0;
			if (!multi && !ev.shiftKey) {
				insertText('  ');
				return;
			}
			const blockEnd = val.indexOf('\n', end) === -1 ? val.length : val.indexOf('\n', end);
			const block = val.slice(lineStart, blockEnd);
			const lines = block.split('\n');
			const changed = lines.map(function(l) {
				if (ev.shiftKey) return l.replace(/^ {1,2}/, '');
				return '  ' + l;
			}).join('\n');
			replaceRange(lineStart, blockEnd, changed,
				Math.max(lineStart, start + (changed.length - block.length)),
				Math.max(lineStart, end + (changed.length - block.length)));
			return;
		}
		if (ev.key === 'Enter' && !ev.shiftKey && !ev.ctrlKey && !ev.metaKey && !ev.altKey) {
			ev.preventDefault();
			const lineStart = val.lastIndexOf('\n', start - 1) + 1;
			const curLine = val.slice(lineStart, start);
			let indent = (/^[ \t]*/.exec(curLine) || [ ''])[0];
			const trimmed = curLine.trim();
			if (/[{:\[]$/.test(trimmed)) indent += '  ';
			insertText('\n' + indent);
		}
	});

	let fullscreen = false;
	const setFullscreen = function(on) {
		fullscreen = !!on;
		node.classList.toggle('pi-editor-full', fullscreen);
		document.body.style.overflow = fullscreen ? 'hidden' : '';
		fullButton.textContent = fullscreen ? '退出全屏' : '全屏';
		paint();
		setTimeout(function() { try { textarea.focus(); } catch (e) {} }, 30);
	};
	fullButton.addEventListener('click', function() { setFullscreen(!fullscreen); });

	return {
		node: node,
		textarea: textarea,
		setText: function(value) {
			if (textarea.value !== value) {
				textarea.value = value;
				paint();
			} else {
				updatePos();
			}
		},
		focus: function() { try { textarea.focus(); } catch (e) {} }
	};
}

const STYLE = `
.pi-panes .right { margin: .5em 0; }
body:has(.pi-panes) .cbi-page-actions { display: none !important; }
.pi-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; margin: 0 0 .6em; }
.pi-head h2 { margin: 0; }
.pi-sub { opacity: .7; font-size: .92em; margin-top: 2px; }
.pi-badge { display: inline-flex; align-items: center; gap: 6px; padding: 2px 10px; border-radius: 999px; font-size: .9em; border: 1px solid color-mix(in srgb, currentColor 20%, transparent); background: color-mix(in srgb, currentColor 5%, transparent); }
.pi-badge .dot { width: 8px; height: 8px; border-radius: 50%; background: currentColor; }
.pi-badge .dot.pi-running, .pi-badge .dot.pi-stopped { background: currentColor; }
.pi-badge.pi-running { color: color-mix(in srgb, #2e9e5b 68%, currentColor); border-color: color-mix(in srgb, #2e9e5b 40%, transparent); background: color-mix(in srgb, #2e9e5b 12%, transparent); }
.pi-badge.pi-stopped { color: color-mix(in srgb, #d14d4d 68%, currentColor); border-color: color-mix(in srgb, #d14d4d 40%, transparent); background: color-mix(in srgb, #d14d4d 10%, transparent); }
.pi-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 10px; margin-bottom: 12px; }
.pi-card { border: 1px solid color-mix(in srgb, currentColor 16%, transparent); border-radius: 8px; padding: 10px 12px; background: color-mix(in srgb, currentColor 3%, transparent); min-width: 0; }
.pi-card .k { font-size: .82em; opacity: .65; margin-bottom: 3px; }
.pi-card .v { font-size: 1em; word-break: break-word; line-height: 1.5; }
.pi-toolbar { display: flex; align-items: center; justify-content: space-between; gap: 8px; flex-wrap: wrap; margin: 4px 0 10px; }
.pi-toolbar .group { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
.pi-actions { display: flex; flex-wrap: wrap; gap: 6px; }
.pi-chip { display: inline-flex; align-items: center; padding: 1px 8px; margin: 2px 4px 2px 0; border-radius: 999px; border: 1px solid color-mix(in srgb, currentColor 20%, transparent); background: color-mix(in srgb, currentColor 4%, transparent); font-size: .88em; }
.pi-editor { border: 1px solid color-mix(in srgb, currentColor 22%, transparent); border-radius: 6px; overflow: hidden; background: color-mix(in srgb, currentColor 2%, transparent); }
.pi-editor.pi-editor-full { position: fixed; top: 0; right: 0; bottom: 0; left: 0; z-index: 10000; border-radius: 0; background: var(--background-color, #fff); display: flex; flex-direction: column; }
.pi-editor-body { position: relative; display: flex; height: 62vh; min-height: 300px; }
.pi-editor.pi-editor-full .pi-editor-body { flex: 1 1 auto; height: auto; }
.pi-gutter { flex: 0 0 auto; margin: 0; padding: 8px 6px 8px 8px; text-align: right; color: color-mix(in srgb, currentColor 42%, transparent); user-select: none; -webkit-user-select: none; overflow: hidden; border-right: 1px solid color-mix(in srgb, currentColor 14%, transparent); background: color-mix(in srgb, currentColor 4%, transparent); font: 13px/1.55 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; box-sizing: border-box; min-width: 3em; }
.pi-editor-code { position: relative; flex: 1 1 auto; min-width: 0; }
.pi-editor-code pre, .pi-editor-code textarea {
 position: absolute; top: 0; left: 0; width: 100%; height: 100%; margin: 0; padding: 8px 10px; border: 0; box-sizing: border-box;
 font: 13px/1.55 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; tab-size: 2;
 white-space: pre; overflow: auto; background: transparent; letter-spacing: normal; word-spacing: normal;
}
.pi-highlight { pointer-events: none; overflow: hidden; color: inherit; scrollbar-width: none; }
.pi-highlight::-webkit-scrollbar { display: none; }
.pi-highlight * { background: none; padding: 0; margin: 0; border: 0; font: inherit; }
.pi-input { color: transparent; resize: none; outline: none; max-width: none; min-height: 0; }
.pi-editor-foot { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding: 4px 10px; border-top: 1px solid color-mix(in srgb, currentColor 14%, transparent); font-size: .82em; background: color-mix(in srgb, currentColor 3%, transparent); }
.pi-editor-foot .btn { padding: 1px 8px; font-size: .95em; }
.pi-key { color: color-mix(in srgb, #3d7ed6 65%, currentColor); }
.pi-str, .pi-running { color: color-mix(in srgb, #2e9e5b 60%, currentColor); }
.pi-num { color: color-mix(in srgb, #c4660a 65%, currentColor); }
.pi-lit, .pi-anc { color: color-mix(in srgb, #9a4fd0 65%, currentColor); }
.pi-punc { color: color-mix(in srgb, #8a8a8a 60%, currentColor); }
.pi-com { color: color-mix(in srgb, #8a8a8a 60%, currentColor); font-style: italic; }
.pi-stopped { color: color-mix(in srgb, #d14d4d 60%, currentColor); }
.pi-warn { color: color-mix(in srgb, var(--warn-color-high, var(--warning-heading-color, #c7841a)) 60%, currentColor); }
.pi-error { color: color-mix(in srgb, var(--error-color-high, var(--danger, #d14d4d)) 60%, currentColor); }
.pi-log { max-height: 55vh; min-height: 180px; overflow: auto; white-space: pre-wrap; word-break: break-all; font: 12px/1.45 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; margin: 0; padding: 8px 10px; border: 1px solid color-mix(in srgb, currentColor 16%, transparent); border-radius: 6px; background: color-mix(in srgb, currentColor 2%, transparent); }
.pi-webui { display: flex; flex-wrap: wrap; gap: 6px; }
.pi-update-result .btn { padding: 2px 8px; margin-left: .5em; }
.pi-muted { opacity: .75; }
.pi-code { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }
.pi-select { width: auto; min-width: 7em; }
@media (max-width: 600px) {
 .pi-editor-body { height: 55vh; }
 .pi-head { align-items: flex-start; }
}
`;

function linkButton(url, label) {
	return E('a', {
		'class': 'btn cbi-button',
		'href': url,
		'target': '_blank',
		'rel': 'noopener noreferrer'
	}, label);
}

function webInterfaces(cfg) {
	const out = [];
	if (!cfg || typeof cfg !== 'object') return out;
	const host = window.location.hostname.replace(/^\[|\]$/g, '');
	function usableHost(addr) {
		addr = String(addr || '').trim();
		if (addr === '0.0.0.0' || addr === '::' || addr === '' || addr === '*') return host;
		return addr;
	}
	function fmtURL(h, port, path) {
		const hostPart = h.includes(':') ? '[' + h + ']' : h;
		return 'http://' + hostPart + ':' + port + path;
	}
	if (Array.isArray(cfg.services)) {
		for (const s of cfg.services) {
			if (s && s.type === 'api' && s.listen_port) {
				const h = usableHost(s.listen);
				const url = fmtURL(h, s.listen_port, '/dashboard/');
				out.push({ url: url, label: '打开 Dashboard', local: (h === '127.0.0.1' || h === '::1') });
			}
		}
	}
	const ca = cfg.experimental && cfg.experimental.clash_api;
	if (ca && ca.external_controller) {
		const m = /^(?:\[([^\]]+)\]|([^:]+)):(\d+)$/.exec(ca.external_controller);
		if (m) {
			const h = usableHost(m[1] || m[2]);
			const uiPath = ca.external_ui ? '/ui/' : '';
			if (uiPath) out.push({ url: fmtURL(h, Number(m[3]), uiPath), label: '打开 Clash 面板', local: (h === '127.0.0.1' || h === '::1') });
		}
	}
	return out;
}

function configSummary(cfg) {
	if (!cfg || typeof cfg !== 'object') return '';
	const parts = [];
	if (Array.isArray(cfg.outbounds)) parts.push('出站 ' + cfg.outbounds.length);
	if (cfg.route && Array.isArray(cfg.route.rules)) parts.push('路由规则 ' + cfg.route.rules.length);
	if (cfg.route && Array.isArray(cfg.route.rule_set)) parts.push('规则集 ' + cfg.route.rule_set.length);
	if (cfg.dns && Array.isArray(cfg.dns.rules)) parts.push('DNS 规则 ' + cfg.dns.rules.length);
	if (Array.isArray(cfg.providers)) parts.push('订阅 ' + cfg.providers.length);
	return parts.join(' · ');
}

return view.extend({
	load: async function() {
		let configText = '', version = '', boot = false, error = null;
		try {
			configText = await fs.read(CONF);
		} catch (e) {
			error = e.message || String(e);
		}
		try {
			const r = await fs.exec(CTL, [ 'version' ]);
			if (r && r.code === 0) {
				const m = /^sing-box version\s+(\S+)/m.exec(r.stdout || '');
				version = m ? m[1] : ((r.stdout || '').split('\n')[0] || '');
			}
		} catch (e) {}
		try {
			const r = await fs.exec(CTL, [ 'enabled' ]);
			boot = !!(r && r.code === 0);
		} catch (e) {}
		return { configText: configText, version: version, boot: boot, error: error };
	},

	render: function(data) {
		const self = this;
		if (!document.getElementById(STYLE_ID)) {
			const style = E('style', { 'id': STYLE_ID }, STYLE);
			document.head.appendChild(style);
		}
		this.configText = data.configText || '';
		this.dirty = false;
		this.currentConfig = null;
		try { this.currentConfig = JSON.parse(this.configText); } catch (e) {}
		this.logLines = [];
		this.logFilter = 'all';

		this.statusText = E('span', {}, E('em', {}, '检测中…'));
		this.badgeText = E('span', {}, E('em', {}, '检测中…'));
		this.badge = E('span', { 'class': 'pi-badge' }, [
			E('span', { 'class': 'dot' }), this.badgeText
		]);
		this.toggleButton = E('button', { 'class': 'btn cbi-button', 'type': 'button' }, '检测中…');
		this.restartButton = E('button', { 'class': 'btn cbi-button cbi-button-neutral', 'type': 'button', 'style': 'display:none' }, '重启');
		this.reloadButton = E('button', { 'class': 'btn cbi-button cbi-button-neutral', 'type': 'button', 'style': 'display:none' }, '重载配置');
		this.toggleButton.disabled = true;
		this.restartButton.disabled = true;
		this.reloadButton.disabled = true;
		this.toggleButton.addEventListener('click', function() {
			const running = self.isRunningNow;
			self.handleServiceAction(running ? 'stop' : 'start');
		});
		this.restartButton.addEventListener('click', function() { self.handleServiceAction('restart'); });
		this.reloadButton.addEventListener('click', function() { self.handleServiceAction('reload'); });

		function valueRow(label, content) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, label),
				E('div', { 'class': 'cbi-value-field' }, content)
			]);
		}

		this.versionEl = E('span', {}, data.version || '未知');
		this.updateButton = E('button', { 'class': 'btn cbi-button', 'type': 'button' }, '检查更新');
		this.updateResult = E('span', { 'class': 'pi-update-result pi-muted' }, '点击检查 GitHub 上的最新版本');
		this.updateButton.addEventListener('click', function() { self.handleUpdateCheck(); });
		this.addSubButton = E('button', { 'class': 'btn cbi-button cbi-button-action', 'type': 'button' }, '添加订阅');
		this.deleteSubButton = E('button', { 'class': 'btn cbi-button cbi-button-negative', 'type': 'button' }, '删除订阅');
		this.providersEl = E('span', {});
		this.addSubButton.addEventListener('click', function() { self.openAddSubscription(); });
		this.deleteSubButton.addEventListener('click', function() { self.openDeleteProvider(); });
		this.webUiBox = E('div', { 'class': 'pi-webui' });
		this.bootCheck = E('input', { 'type': 'checkbox' });
		this.bootCheck.checked = !!data.boot;
		this.bootCheck.addEventListener('change', function() { self.handleBootChange(); });
		this.bootLabel = E('span', {}, '开机自动启动');
		this.summaryEl = E('span', { 'class': 'pi-muted' }, '—');

		const cards = E('div', { 'class': 'pi-grid' }, [
			E('div', { 'class': 'pi-card' }, [
				E('div', { 'class': 'k' }, '运行状态'),
				E('div', { 'class': 'v' }, this.statusText)
			]),
			E('div', { 'class': 'pi-card' }, [
				E('div', { 'class': 'k' }, '版本'),
				E('div', { 'class': 'v' }, this.versionEl)
			]),
			E('div', { 'class': 'pi-card' }, [
				E('div', { 'class': 'k' }, '二进制'),
				E('div', { 'class': 'v pi-code' }, '/usr/local/bin/sing-box')
			]),
			E('div', { 'class': 'pi-card' }, [
				E('div', { 'class': 'k' }, '配置'),
				E('div', { 'class': 'v pi-code' }, CONF)
			])
		]);

		const statusPane = E('div', { 'class': 'cbi-section' }, [
			E('div', { 'class': 'pi-toolbar' }, [
				E('div', { 'class': 'pi-actions' }, [ this.toggleButton, this.restartButton, this.reloadButton ]),
				E('span', { 'class': 'pi-muted' }, [ '配置概览：', this.summaryEl ])
			]),
			cards,
			valueRow('软件更新', [ this.updateButton, ' ', this.updateResult ]),
			valueRow('订阅 providers', [ this.addSubButton, ' ', this.deleteSubButton, ' ', this.providersEl ]),
			valueRow('启动', E('label', {}, [ this.bootCheck, ' ', this.bootLabel ])),
			valueRow('Web 界面', this.webUiBox)
		]);
		if (data.error) {
			statusPane.appendChild(E('div', { 'class': 'alert-message warning' }, '读取配置失败：' + data.error));
		}
		self.updateWebUi(self.currentConfig);
		self.updateProvidersInfo(self.currentConfig);

		// Configuration editor.
		this.editor = createEditor(this.configText, 'json', {
			onInput: function() {
				self.dirty = true;
				self.updateEditorButtons();
			},
			onSave: function() { self.handleSave(); }
		});
		this.fileTabLink = E('a', {}, 'config.json');
		this.editorBox = E('div', {}, this.editor.node);
		this.readButton = E('button', { 'class': 'btn cbi-button', 'type': 'button' }, '重新读取');
		this.saveButton = E('button', { 'class': 'btn cbi-button cbi-button-save', 'type': 'button' }, '保存并应用');
		this.readButton.addEventListener('click', function() { self.handleRead(); });
		this.saveButton.addEventListener('click', function() { self.handleSave(); });
		this.updateEditorButtons();

		const configPane = E('div', { 'class': 'cbi-section' }, [
			E('p', { 'class': 'cbi-section-descr' },
				'直接编辑 sing-box 的 config.json（JSON 语法高亮、行号；Ctrl+S 保存）。保存前会执行 sing-box check；校验通过才会替换配置并触发热加载，失败则保留原配置并显示错误。'),
			E('div', { 'class': 'pi-toolbar' }, [
				E('ul', { 'class': 'cbi-tabmenu', 'style': 'margin:0' }, E('li', { 'class': 'cbi-tab' }, this.fileTabLink)),
				E('div', { 'class': 'group' }, [ this.readButton, ' ', this.saveButton ])
			]),
			this.editorBox
		]);

		// Log pane.
		this.logBox = E('pre', { 'class': 'pi-log' }, '加载中…');
		this.logStatusEl = E('span', { 'class': 'pi-muted' }, '');
		const filterSelect = E('select', { 'class': 'cbi-input-select pi-select' }, [
			E('option', { 'value': 'all' }, '全部日志'),
			E('option', { 'value': 'warn' }, '警告与错误'),
			E('option', { 'value': 'error' }, '仅错误')
		]);
		filterSelect.addEventListener('change', function() {
			self.logFilter = filterSelect.value;
			self.renderLogs();
		});
		const autoScroll = E('input', { 'type': 'checkbox' });
		autoScroll.checked = true;
		const logPane = E('div', { 'data-tab': 'log', 'data-tab-title': '服务日志' }, [
			E('div', { 'class': 'cbi-section' }, [
				E('div', { 'class': 'pi-toolbar' }, [
					E('div', { 'class': 'group' }, [
						E('button', {
							'class': 'btn cbi-button',
							'type': 'button',
							'click': function() { self.updateLog(true); }
						}, '刷新'),
						' ', filterSelect,
						' ', E('label', {}, [ autoScroll, ' 自动滚动' ])
					]),
					this.logStatusEl
				]),
				this.logBox
			])
		]);
		this.autoScroll = autoScroll;

		const panes = E('div', { 'class': 'pi-panes' }, [
			E('div', { 'data-tab': 'status', 'data-tab-title': '运行状态' }, statusPane),
			E('div', { 'data-tab': 'config', 'data-tab-title': '配置编辑' }, configPane),
			logPane
		]);

		logPane.addEventListener('cbi-tab-active', function() {
			self.updateLog(true).then(function() { self.autoScrollNow(); });
		});

		poll.add(function() {
			const tasks = [ self.updateStatus() ];
			if (logPane.getAttribute('data-tab-active') === 'true')
				tasks.push(self.updateLog(false));
			return Promise.all(tasks);
		}, 5);

		const head = E('div', { 'class': 'pi-head' }, [
			E('div', {}, [
				E('h2', { 'name': 'content' }, 'sing-box'),
				E('div', { 'class': 'pi-sub' }, 'TUN 透明代理 · 配置与服务管理')
			]),
			this.badge
		]);
		const page = E('div', {}, [ head, panes ]);
		ui.tabs.initTabGroup(panes.childNodes);
		self.updateStatus();
		return page;
	},

	autoScrollNow: function() {
		if (this.autoScroll && this.autoScroll.checked)
			this.logBox.scrollTop = this.logBox.scrollHeight;
	},

	updateWebUi: function(cfg) {
		const nodes = [];
		for (const item of webInterfaces(cfg)) {
			if (item.local) {
				nodes.push(E('div', { 'class': 'cbi-value-description' },
					'面板监听在回环地址 ' + item.url + '，请通过 SSH 隧道访问。'));
			} else {
				nodes.push(linkButton(item.url, item.label));
			}
		}
		if (!nodes.length)
			nodes.push(E('span', { 'class': 'cbi-value-description' },
				'当前配置未启用 Dashboard / Clash API。修改配置并重新加载后此处会自动更新。'));
		this.webUiBox.replaceChildren.apply(this.webUiBox, nodes);
		if (this.summaryEl) {
			const summary = configSummary(cfg);
			this.summaryEl.textContent = summary || '配置无法解析';
		}
	},

	updateProvidersInfo: function(cfg) {
		const providers = (cfg && Array.isArray(cfg.providers)) ? cfg.providers : [];
		if (!providers.length) {
			this.providersEl.replaceChildren(E('span', { 'class': 'pi-muted' }, '未配置 providers'));
			this.deleteSubButton.disabled = true;
			return;
		}
		this.deleteSubButton.disabled = false;
		const chips = providers.map(function(p) {
			const name = (p && p.tag) ? p.tag : '(未命名)';
			return E('span', { 'class': 'pi-chip' }, name);
		});
		this.providersEl.replaceChildren.apply(this.providersEl,
			[ E('span', { 'class': 'pi-muted' }, '已配置 ' + providers.length + ' 个：'), ' ' ].concat(chips));
	},

	openAddSubscription: async function() {
		if (this.dirty) {
			ui.addNotification(null, E('p', '配置编辑器中有未保存的修改，请先保存或重新读取后再添加订阅。'), 'warning');
			return;
		}
		let text, cfg;
		try {
			text = await fs.read(CONF);
			cfg = JSON.parse(text);
		} catch (e) {
			ui.addNotification(null, E('p', '读取当前配置失败：' + (e.message || e)), 'error');
			return;
		}
		this.configText = text;
		this.currentConfig = cfg;
		this.editor.setText(text);
		this.dirty = false;
		this.updateEditorButtons();
		this.updateWebUi(cfg);
		this.updateProvidersInfo(cfg);

		const providers = Array.isArray(cfg.providers) ? cfg.providers : [];
		const existingTags = new Set(providers.map(function(p) { return p && p.tag; }));
		let suggestion = 'sub', n = 2;
		while (existingTags.has(suggestion)) suggestion = 'sub' + n++;

		const tagInput = E('input', {
			'type': 'text', 'class': 'cbi-input-text', 'autocomplete': 'off',
			'spellcheck': 'false', 'style': 'width:100%', 'placeholder': '例如 sub2'
		});
		tagInput.value = suggestion;
		const urlInput = E('input', {
			'type': 'text', 'class': 'cbi-input-text', 'autocomplete': 'off',
			'spellcheck': 'false', 'style': 'width:100%',
			'placeholder': 'https://…（sing-box 格式节点列表）'
		});
		const intervalSelect = E('select', { 'class': 'cbi-input-select' }, [
			'1h', '3h', '6h', '12h', '24h'
		].map(function(v) {
			return E('option', { 'value': v, 'selected': v === '6h' ? 'selected' : null }, v);
		}));
		const addGroups = E('input', { 'type': 'checkbox' });
		addGroups.checked = true;
		const formError = E('div', { 'class': 'alert-message error', 'style': 'display:none' });
		const showError = function(msg) {
			formError.textContent = msg || '';
			formError.style.display = msg ? '' : 'none';
		};
		const self = this;
		const submitButton = E('button', {
			'class': 'btn cbi-button cbi-button-action',
			'type': 'button',
			'click': function() {
				self.applyAddSubscription({
					tag: tagInput.value, url: urlInput.value,
					interval: intervalSelect.value, addGroups: addGroups.checked
				}, showError, submitButton);
			}
		}, '添加并应用');
		const cancelButton = E('button', {
			'class': 'btn', 'type': 'button', 'click': ui.hideModal
		}, '取消');

		ui.showModal('添加订阅（providers）', [
			E('p', { 'class': 'cbi-section-descr' },
				'新增一个 reF1nd sing-box 远程订阅 provider；现有 providers 会保留。节点由 sing-box 自动拉取并按更新间隔刷新。'),
			E('div', { 'class': 'pi-sub-form' }, [
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '标签 tag'),
					E('div', { 'class': 'cbi-value-field' }, tagInput)
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '订阅 URL'),
					E('div', { 'class': 'cbi-value-field' }, urlInput)
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '更新间隔'),
					E('div', { 'class': 'cbi-value-field' }, intervalSelect)
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, '选择组'),
					E('div', { 'class': 'cbi-value-field' },
						E('label', {}, [ addGroups, ' ', '将新订阅加入现有 providers 分组' ]))
				]),
				E('p', { 'class': 'cbi-value-description' },
					'标签仅可用字母、数字、点、下划线和连字符。缓存路径会自动设为 /etc/singbox/{tag}.json（{tag} 替换为所填标签）。'),
				E('p', { 'class': 'cbi-value-description' },
					'勾选“加入现有分组”会把新 provider 的标签追加到现有的 selector / urltest providers 列表，现有节点和已选节点保持不变。')
			]),
			formError,
			E('div', { 'class': 'right' }, [ cancelButton, ' ', submitButton ])
		]);
		setTimeout(function() { try { tagInput.focus(); } catch (e) {} }, 50);
	},

	applyAddSubscription: async function(input, showError, submitButton) {
		const tag = String(input.tag || '').trim();
		const url = String(input.url || '').trim();
		const interval = input.interval || '6h';
		showError('');
		if (!/^[A-Za-z0-9][A-Za-z0-9_.-]{0,31}$/.test(tag)) {
			showError('标签只能使用字母、数字、点、下划线和连字符，须以字母或数字开头，最长 32 个字符。');
			return;
		}
		if (!/^https?:\/\/\S+$/i.test(url)) {
			showError('订阅 URL 必须以 http:// 或 https:// 开头，且不能包含空白字符。');
			return;
		}
		try {
			const parsed = new URL(url);
			if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') throw new Error('bad scheme');
		} catch (e) {
			showError('订阅 URL 格式无效。');
			return;
		}
		if (!/^(1h|3h|6h|12h|24h)$/.test(interval)) {
			showError('更新间隔无效。');
			return;
		}
		submitButton.disabled = true;
		const oldText = submitButton.textContent;
		submitButton.textContent = '校验并应用中…';
		try {
			const text = await fs.read(CONF);
			const cfg = JSON.parse(text);
			const providers = Array.isArray(cfg.providers) ? cfg.providers : [];
			if (providers.some(function(p) { return p && p.tag === tag; })) {
				showError('已存在标签为 “' + tag + '” 的 provider，请换一个标签。');
				return;
			}
			if (Array.isArray(cfg.outbounds) && cfg.outbounds.some(function(o) { return o && o.tag === tag; })) {
				showError('标签 “' + tag + '” 与现有出站组重名，请换一个标签。');
				return;
			}
			const path = '/etc/singbox/' + tag + '.json';
			if (providers.some(function(p) { return p && p.path === path; })) {
				showError('缓存路径 ' + path + ' 已被其他 provider 使用，请换一个标签。');
				return;
			}
			if (!Array.isArray(cfg.providers)) cfg.providers = [];
			cfg.providers.push({
				type: 'remote',
				tag: tag,
				url: url,
				path: path,
				update_interval: interval,
				health_check: {
					enabled: true,
					url: 'https://www.gstatic.com/generate_204',
					interval: '10m',
					timeout: '3s'
				}
			});
			if (input.addGroups && Array.isArray(cfg.outbounds)) {
				for (const out of cfg.outbounds) {
					if (out && Array.isArray(out.providers) && !out.providers.includes(tag))
						out.providers.push(tag);
				}
			}
			const newText = JSON.stringify(cfg, null, 2) + '\n';
			await fs.write(CAND, newText, 0o600);
			const result = await fs.exec(CTL, [ 'apply' ]);
			if (!result || result.code !== 0) {
				const output = [ (result && result.stderr) || '', (result && result.stdout) || '' ].join('\n').trim();
				showError('sing-box check 未通过，原配置未替换：' + (output || '未知错误'));
				return;
			}
			this.configText = newText;
			this.currentConfig = cfg;
			this.editor.setText(newText);
			this.dirty = false;
			this.updateEditorButtons();
			this.updateWebUi(cfg);
			this.updateProvidersInfo(cfg);
			ui.hideModal();
			notify('订阅 “' + tag + '” 已添加到 providers。', 'info');
			const state = await serviceState(SERVICE);
			if (!state.running) {
				notify('配置已保存。sing-box 当前未运行，启动后会拉取新订阅。', 'info');
				return;
			}
			try {
				await callInitAction(SERVICE, 'reload');
				notify('sing-box 已热加载；新订阅节点会在后台拉取，稍后可在面板或日志查看。', 'info');
			} catch (e) {
				ui.addNotification(null, E('p', '订阅已写入，但热加载失败：' + (e.message || e)), 'warning');
			}
		} catch (e) {
			showError('添加订阅失败：' + (e.message || e));
		} finally {
			submitButton.disabled = false;
			submitButton.textContent = oldText;
		}
	},

	openDeleteProvider: async function() {
		if (this.dirty) {
			ui.addNotification(null, E('p', '配置编辑器中有未保存的修改，请先保存或重新读取后再删除订阅。'), 'warning');
			return;
		}
		let text, cfg;
		try {
			text = await fs.read(CONF);
			cfg = JSON.parse(text);
		} catch (e) {
			ui.addNotification(null, E('p', '读取当前配置失败：' + (e.message || e)), 'error');
			return;
		}
		this.configText = text;
		this.currentConfig = cfg;
		this.editor.setText(text);
		this.dirty = false;
		this.updateEditorButtons();
		this.updateWebUi(cfg);
		this.updateProvidersInfo(cfg);

		const providers = Array.isArray(cfg.providers) ? cfg.providers : [];
		if (!providers.length) {
			ui.addNotification(null, E('p', '当前没有配置任何 provider。'), 'info');
			return;
		}
		const canDelete = providers.length > 1;
		const self = this;
		const rows = providers.map(function(p) {
			const tag = (p && p.tag) ? p.tag : '(未命名)';
			const meta = [];
			if (p && p.type) meta.push('类型 ' + p.type);
			if (p && p.update_interval) meta.push('更新间隔 ' + p.update_interval);
			if (p && p.path) meta.push('缓存 ' + p.path);
			const deleteButton = E('button', {
				'class': 'btn cbi-button cbi-button-negative',
				'type': 'button',
				'disabled': canDelete ? null : 'disabled'
			}, '删除');
			deleteButton.addEventListener('click', function() { self.handleDeleteProvider(tag); });
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title pi-code' }, tag),
				E('div', { 'class': 'cbi-value-field' }, [
					E('span', { 'class': 'pi-muted' }, meta.join(' · ')),
					' ',
					deleteButton
				])
			]);
		});
		const children = [
			E('p', { 'class': 'cbi-section-descr' }, canDelete
				? '选择要从 providers 中删除的订阅。删除会同时移除所有策略组中的该 provider 引用，并清理其缓存文件。'
				: '至少需要保留一个 provider；当前只有一个订阅，不能从 LuCI 删除。')
		];
		children.push(E('div', { 'class': 'pi-provider-list' }, rows));
		if (canDelete) {
			children.push(E('p', { 'class': 'cbi-value-description' },
				'删除会立即写入配置并热加载 sing-box，该 provider 的节点将从各策略组中消失。'));
		}
		children.push(E('div', { 'class': 'right' },
			E('button', { 'class': 'btn', 'type': 'button', 'click': ui.hideModal }, '关闭')));
		ui.showModal('删除订阅（providers）', children);
	},

	handleDeleteProvider: function(tag) {
		const self = this;
		const formError = E('div', { 'class': 'alert-message error', 'style': 'display:none' });
		const showError = function(msg) {
			formError.textContent = msg || '';
			formError.style.display = msg ? '' : 'none';
		};
		const confirmButton = E('button', {
			'class': 'btn cbi-button cbi-button-negative', 'type': 'button'
		}, '确认删除');
		confirmButton.addEventListener('click', function() {
			self.applyDeleteProvider(tag, showError, confirmButton);
		});
		ui.showModal('确认删除订阅', [
			E('p', {}, '确定要从 providers 删除订阅 “' + tag + '” 吗？'),
			E('p', { 'class': 'cbi-value-description' },
				'该订阅会从 providers 和所有策略组的 providers 列表中移除，其本地缓存文件也会被删除。操作会立即保存并热加载 sing-box。'),
			formError,
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'type': 'button', 'click': ui.hideModal }, '取消'),
				' ',
				confirmButton
			])
		]);
	},

	applyDeleteProvider: async function(tag, showError, submitButton) {
		showError('');
		submitButton.disabled = true;
		const oldText = submitButton.textContent;
		submitButton.textContent = '校验并应用中…';
		let oldPath = null;
		try {
			const text = await fs.read(CONF);
			const before = JSON.parse(text);
			const providers = Array.isArray(before.providers) ? before.providers : [];
			const target = providers.find(function(p) { return p && p.tag === tag; });
			if (!target) throw new Error('provider “' + tag + '” 已不存在，请关闭窗口后重试。');
			if (providers.length <= 1) throw new Error('至少保留一个 provider，不能删除最后一个。');
			oldPath = (typeof target.path === 'string' && target.path) ? target.path : null;

			// Re-parse to get an independent copy; only providers membership and
			// provider tags in outbound groups are changed.
			const cfg = JSON.parse(text);
			cfg.providers = cfg.providers.filter(function(p) { return p && p.tag !== tag; });
			const blockers = [];
			for (const out of (cfg.outbounds || [])) {
				if (out && Array.isArray(out.providers) && out.providers.includes(tag)) {
					out.providers = out.providers.filter(function(t) { return t !== tag; });
					if (!out.providers.length) blockers.push(out.tag);
				}
			}
			if (blockers.length) {
				throw new Error('删除后以下策略组将没有任何 provider：' + blockers.join('、') +
					'。请先为它们加入其他 provider，或直接编辑配置。');
			}
			const newText = JSON.stringify(cfg, null, 2) + '\n';
			await fs.write(CAND, newText, 0o600);
			const result = await fs.exec(CTL, [ 'apply' ]);
			if (!result || result.code !== 0) {
				const output = [ (result && result.stderr) || '', (result && result.stdout) || '' ].join('\n').trim();
				showError('sing-box check 未通过，原配置未替换：' + (output || '未知错误'));
				return;
			}
			this.configText = newText;
			this.currentConfig = cfg;
			this.editor.setText(newText);
			this.dirty = false;
			this.updateEditorButtons();
			this.updateWebUi(cfg);
			this.updateProvidersInfo(cfg);
			ui.hideModal();
			notify('订阅 “' + tag + '” 已从 providers 移除。', 'info');

			const state = await serviceState(SERVICE);
			let reloadOk = true;
			if (state.running) {
				try {
					await callInitAction(SERVICE, 'reload');
					await new Promise(function(resolve) { setTimeout(resolve, 1500); });
				} catch (e) {
					reloadOk = false;
					ui.addNotification(null, E('p', '订阅已删除，但热加载失败：' + (e.message || e)), 'warning');
				}
			}
			if (oldPath && reloadOk) {
				try {
					const cleaned = await fs.exec(CTL, [ 'forget-cache', oldPath ]);
					if (!cleaned || cleaned.code !== 0)
						throw new Error(((cleaned && (cleaned.stderr || cleaned.stdout)) || '清理命令失败').trim());
				} catch (e) {
					ui.addNotification(null, E('p', '订阅已删除，但缓存文件未清理：' + (e.message || e)), 'warning');
				}
			}
			if (state.running && reloadOk)
				notify('sing-box 已热加载，该订阅的节点已从策略组移除。', 'info');
		} catch (e) {
			showError('删除订阅失败：' + (e.message || e));
		} finally {
			submitButton.disabled = false;
			submitButton.textContent = oldText;
		}
	},

	updateStatus: async function() {
		let state = { running: false, pid: null };
		try { state = await serviceState(SERVICE); } catch (e) {}
		this.isRunningNow = state.running;
		if (state.running) {
			const running = E('em', { 'class': 'pi-running' },
				'运行中' + (state.pid ? '（PID ' + state.pid + '）' : ''));
			this.statusText.replaceChildren(running.cloneNode(true));
			this.badgeText.replaceChildren(running);
			this.badge.className = 'pi-badge pi-running';
		} else {
			this.statusText.replaceChildren(E('em', { 'class': 'pi-stopped' }, '未运行'));
			this.badgeText.replaceChildren(E('em', { 'class': 'pi-stopped' }, '未运行'));
			this.badge.className = 'pi-badge pi-stopped';
		}
		const toggle = this.toggleButton;
		toggle.disabled = false;
		toggle.textContent = state.running ? '停止' : '启动';
		toggle.className = 'btn cbi-button ' + (state.running ? 'cbi-button-negative' : 'cbi-button-action');
		this.restartButton.style.display = state.running ? '' : 'none';
		this.restartButton.disabled = !state.running;
		this.reloadButton.style.display = state.running ? '' : 'none';
		this.reloadButton.disabled = !state.running;
	},

	handleUpdateCheck: async function() {
		const button = this.updateButton, resultEl = this.updateResult;
		button.disabled = true;
		button.textContent = '检查中…';
		resultEl.className = 'pi-update-result pi-muted';
		resultEl.textContent = '正在查询 GitHub 最新版本…';
		try {
			const res = await fs.exec(CTL, [ 'update-check' ]);
			if (!res || res.code !== 0)
				throw new Error(((res && (res.stderr || res.stdout)) || '检查命令执行失败').trim());
			const info = {};
			for (const line of (res.stdout || '').split('\n')) {
				const i = line.indexOf('=');
				if (i > 0) info[line.slice(0, i)] = line.slice(i + 1).trim();
			}
			if (!info.latest) throw new Error('未能解析最新版本信息');
			const nodes = [];
			if (info.available === '1') {
				nodes.push(E('em', { 'class': 'pi-warn' },
					'发现新版本 ' + info.latest + '（当前 ' + info.current + '）'));
				if (info.url) nodes.push(linkButton(info.url, '查看发布'));
			} else {
				nodes.push(E('em', { 'class': 'pi-running' },
					'已是最新版本（' + info.current + '）'));
			}
			resultEl.className = 'pi-update-result';
			resultEl.replaceChildren.apply(resultEl, nodes);
			button.textContent = '重新检查';
		} catch (e) {
			resultEl.className = 'pi-update-result pi-error';
			resultEl.textContent = '检查失败：' + (e.message || e);
			button.textContent = '检查更新';
			ui.addNotification(null, E('p', '检查更新失败：' + (e.message || e)), 'error');
		} finally {
			button.disabled = false;
		}
	},

	updateEditorButtons: function() {
		this.fileTabLink.textContent = 'config.json' + (this.dirty ? ' *' : '');
		this.saveButton.disabled = !this.dirty;
	},

	handleServiceAction: function(action) {
		const self = this;
		if (action === 'reload') {
			this.runServiceAction('reload');
			return;
		}
		const question = {
			stop: '停止服务会中断当前代理连接，继续吗？',
			restart: '重启服务会中断当前连接数秒，继续吗？'
		}[action];
		if (!question) {
			this.runServiceAction(action);
			return;
		}
		const title = action === 'stop' ? '停止 sing-box' : '重启 sing-box';
		ui.showModal(title, [
			E('p', {}, question),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, '取消'),
				' ',
				E('button', {
					'class': 'btn ' + (action === 'stop' ? 'cbi-button-negative' : 'cbi-button-action'),
					'click': function() { self.runServiceAction(action); }
				}, title)
			])
		]);
	},

	runServiceAction: async function(action) {
		ui.hideModal();
		this.toggleButton.disabled = true;
		this.restartButton.disabled = true;
		this.reloadButton.disabled = true;
		try {
			await callInitAction(SERVICE, action);
			if (action === 'reload') {
				notify('已向 sing-box 发送热加载信号。', 'info');
			} else {
				const wanted = action !== 'stop';
				const ok = await waitRunning(SERVICE, wanted, 20);
				if (ok) {
					notify({ start: 'sing-box 已启动', stop: 'sing-box 已停止', restart: 'sing-box 已重启' }[action] || '操作完成', 'info');
				} else {
					notify(wanted ? 'sing-box 未启动，请查看服务日志。' : 'sing-box 未停止。', 'warning');
				}
			}
		} catch (e) {
			ui.addNotification(null, E('p', '服务操作失败：' + (e.message || e)), 'error');
		} finally {
			await this.updateStatus();
		}
	},

	handleBootChange: async function() {
		const self = this;
		const wanted = this.bootCheck.checked;
		this.bootCheck.disabled = true;
		try {
			const r = await fs.exec(CTL, [ wanted ? 'enable' : 'disable' ]);
			if (r.code !== 0)
				throw new Error((r.stderr || r.stdout || '命令失败').trim());
			notify(wanted ? '已设置开机自动启动 sing-box。' : '已取消 sing-box 开机自动启动。', 'info');
		} catch (e) {
			this.bootCheck.checked = !wanted;
			ui.addNotification(null, E('p', '设置开机启动失败：' + (e.message || e)), 'error');
		} finally {
			this.bootCheck.disabled = false;
		}
	},

	handleRead: async function() {
		if (this.dirty && !window.confirm('放弃当前未保存的修改并重新读取磁盘配置？'))
			return;
		try {
			const text = await fs.read(CONF);
			this.editor.setText(text);
			this.configText = text;
			this.dirty = false;
			this.updateEditorButtons();
			try { this.currentConfig = JSON.parse(text); } catch (e) {}
			this.updateWebUi(this.currentConfig);
			this.updateProvidersInfo(this.currentConfig);
			notify('已从磁盘重新读取配置。', 'info');
		} catch (e) {
			ui.addNotification(null, E('p', '读取配置失败：' + (e.message || e)), 'error');
		}
	},

	handleSave: async function() {
		const text = this.editor.textarea.value;
		try {
			JSON.parse(text);
		} catch (e) {
			ui.addNotification('JSON 语法错误', E('p', {}, e.message || String(e)), 'error');
			return;
		}
		this.saveButton.disabled = true;
		this.readButton.disabled = true;
		try {
			await fs.write(CAND, text, 0o600);
			const result = await fs.exec(CTL, [ 'apply' ]);
			if (!result || result.code !== 0) {
				const output = [ (result && result.stderr) || '', (result && result.stdout) || '' ].join('\n').trim();
				ui.addNotification('配置校验失败，未替换当前配置',
					E('pre', { 'class': 'pi-log' }, output || 'sing-box check 未通过'), 'error');
				return;
			}
			this.configText = text;
			this.dirty = false;
			this.updateEditorButtons();
			try { this.currentConfig = JSON.parse(text); } catch (e) {}
			this.updateWebUi(this.currentConfig);
			this.updateProvidersInfo(this.currentConfig);
			const state = await serviceState(SERVICE);
			if (!state.running) {
				notify('配置已保存。sing-box 当前未运行。', 'info');
				return;
			}
			ui.addTimeLimitedNotification(null, E('p', '配置已保存，正在热加载 sing-box…'), 5000, 'info');
			try {
				await callInitAction(SERVICE, 'reload');
			} catch (e) {
				ui.addNotification(null, E('p', '配置已保存，但热加载失败：' + (e.message || e)), 'warning');
			}
		} catch (e) {
			ui.addNotification(null, E('p', '保存失败：' + (e.message || e)), 'error');
		} finally {
			this.readButton.disabled = false;
			this.updateEditorButtons();
		}
	},

	updateLog: async function(scroll) {
		try {
			const entries = await callLogRead(1500, false, true);
			const lines = [];
			for (const entry of (entries || [])) {
				const msg = entry.msg || '';
				if (!/^sing-box(?:\[\d+\])?: /.test(msg))
					continue;
				lines.push(msg.replace(/\x1b\[[0-9;]*m/g, '').replace(/\r/g, ''));
			}
			this.logLines = lines.slice(-500);
			this.logStatusEl.textContent = '最近 ' + this.logLines.length + ' 条（每 5 秒刷新）';
			this.renderLogs(scroll);
			if (scroll) this.autoScrollNow();
		} catch (e) {
			this.logBox.replaceChildren(E('span', { 'class': 'pi-error' }, '读取日志失败：' + (e.message || e)));
		}
	},

	renderLogs: function() {
		const filter = this.logFilter || 'all';
		const lines = this.logLines.filter(function(line) {
			if (filter === 'error') return logIsError(line);
			if (filter === 'warn') return logIsError(line) || logIsWarn(line);
			return true;
		});
		const box = this.logBox;
		box.replaceChildren();
		for (const line of lines) {
			let cls = '';
			if (logIsError(line)) cls = 'pi-error';
			else if (logIsWarn(line)) cls = 'pi-warn';
			box.appendChild(E('span', cls ? { 'class': cls } : {}, line + '\n'));
		}
		if (!lines.length)
			box.appendChild(E('span', { 'class': 'pi-muted' }, '暂无 sing-box 日志'));
	}
});
