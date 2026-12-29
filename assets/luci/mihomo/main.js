'use strict';
'require view';
'require fs';
'require ui';
'require rpc';
'require poll';

const CTL = '/usr/libexec/mihomo-ctl';
const CONF = '/etc/mihomo/config.yaml';
const CAND = '/etc/mihomo/config.yaml.candidate';
const SERVICE = 'mihomo';
const STYLE_ID = 'proxy-install-mihomo-style';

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

/* ---------------- YAML syntax highlighting ---------------- */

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

function highlightText(text) {
	return String(text).split('\n').map(highlightYAMLLine).join('\n');
}

/* ---------------- code editor ---------------- */

function createEditor(text, opts) {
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
		pre.innerHTML = highlightText(val) + '\n';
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

function yamlScalar(raw) {
	let s = String(raw || '').trim();
	const cidx = yamlCommentIndex(s);
	if (cidx >= 0) s = s.slice(0, cidx).trim();
	if (s.length >= 2 &&
		((s.charAt(0) === '"' && s.charAt(s.length - 1) === '"') ||
		 (s.charAt(0) === "'" && s.charAt(s.length - 1) === "'")))
		s = s.slice(1, -1);
	return s;
}

function maskURL(url) {
	if (!url) return '';
	try {
		const u = new URL(url);
		return u.protocol + '//' + u.host + '/…';
	} catch (e) {
		return '(已配置)';
	}
}

function parseMihomoInfo(text) {
	const info = {
		controller: '', ui: '', providers: [],
		groups: 0, rules: 0, ruleProviders: 0
	};
	const lines = String(text || '').split('\n');
	let section = '', curProvider = null;
	for (let i = 0; i < lines.length; i++) {
		const raw = lines[i];
		const cidx = yamlCommentIndex(raw);
		const line = cidx >= 0 ? raw.slice(0, cidx) : raw;
		if (!line.trim()) continue;
		const top = /^([A-Za-z0-9_.-]+):(.*)$/.exec(line);
		if (top) {
			section = top[1];
			curProvider = null;
			if (section === 'external-controller') info.controller = yamlScalar(top[2]);
			else if (section === 'external-ui') info.ui = yamlScalar(top[2]);
			continue;
		}
		if (section === 'proxy-providers') {
			const m = /^  ([A-Za-z0-9_.-]+):[ \t]*(.*)$/.exec(line);
			if (m) {
				let url = '';
				const um = /url:[ \t]*("[^"]*"|'[^']*'|[^,}\s]+)/.exec(m[2] || '');
				if (um) url = maskURL(yamlScalar(um[1]));
				curProvider = { tag: m[1], url: url };
				info.providers.push(curProvider);
				continue;
			}
			const um2 = /^\s+url:[ \t]*(.+)$/.exec(line);
			if (um2 && curProvider) curProvider.url = maskURL(yamlScalar(um2[1]));
		} else if (section === 'proxy-groups') {
			if (/^\s+-\s+name:[ \t]*/.test(line)) info.groups++;
		} else if (section === 'rule-providers') {
			if (/^  [^\s#]/.test(line)) info.ruleProviders++;
		} else if (section === 'rules') {
			if (/^\s+-\s+/.test(line)) info.rules++;
		}
	}
	return info;
}

function webInterface(info, uiName) {
	if (!info || !info.controller) return null;
	const m = /^(?:\[([^\]]+)\]|([^:]*)):(\d+)$/.exec(String(info.controller).trim());
	if (!m) return null;
	let host = m[1] || m[2] || '';
	if (host === '0.0.0.0' || host === '::' || host === '*' || host === '')
		host = window.location.hostname.replace(/^\[|\]$/g, '');
	const hostPart = host.includes(':') ? '[' + host + ']' : host;
	const port = Number(m[3]);
	const base = 'http://' + hostPart + ':' + port;
	const local = (host === '127.0.0.1' || host === '::1');
	const uiPath = info.ui ? '/ui/' : '';
	return {
		panelURL: uiPath ? base + uiPath : '',
		apiURL: base,
		label: '打开 Clash 面板' + (uiName ? '（' + uiName + '）' : ''),
		local: local
	};
}

return view.extend({
	load: async function() {
		let configText = '', version = '', boot = false, error = null, uiName = '';
		try {
			configText = await fs.read(CONF);
		} catch (e) {
			error = e.message || String(e);
		}
		try {
			const r = await fs.exec(CTL, [ 'version' ]);
			if (r && r.code === 0) {
				const m = /\bv\d+\.\d+\.\d+[^\s]*/.exec(r.stdout || '');
				version = m ? m[0] : ((r.stdout || '').split('\n')[0] || '');
			}
		} catch (e) {}
		try {
			const r = await fs.exec(CTL, [ 'enabled' ]);
			boot = !!(r && r.code === 0);
		} catch (e) {}
		try {
			const r = await fs.exec(CTL, [ 'ui-name' ]);
			if (r && r.code === 0)
				uiName = (r.stdout || '').trim();
		} catch (e) {}
		return { configText: configText, version: version, boot: boot, error: error, uiName: uiName };
	},

	render: function(data) {
		const self = this;
		if (!document.getElementById(STYLE_ID)) {
			const style = E('style', { 'id': STYLE_ID }, STYLE);
			document.head.appendChild(style);
		}
		this.configText = data.configText || '';
		this.dirty = false;
		this.currentInfo = parseMihomoInfo(this.configText);
		this.uiName = data.uiName || '';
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
		this.providersEl = E('span', {});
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
				E('div', { 'class': 'v pi-code' }, '/usr/local/bin/mihomo')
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
			valueRow('订阅 providers', this.providersEl),
			valueRow('启动', E('label', {}, [ this.bootCheck, ' ', this.bootLabel ])),
			valueRow('面板 / API', this.webUiBox)
		]);
		if (data.error) {
			statusPane.appendChild(E('div', { 'class': 'alert-message warning' }, '读取配置失败：' + data.error));
		}
		self.updateInfo(self.currentInfo);

		// Configuration editor.
		this.editor = createEditor(this.configText, {
			onInput: function() {
				self.dirty = true;
				self.updateEditorButtons();
			},
			onSave: function() { self.handleSave(); }
		});
		this.fileTabLink = E('a', {}, 'config.yaml');
		this.editorBox = E('div', {}, this.editor.node);
		this.readButton = E('button', { 'class': 'btn cbi-button', 'type': 'button' }, '重新读取');
		this.saveButton = E('button', { 'class': 'btn cbi-button cbi-button-save', 'type': 'button' }, '保存并应用');
		this.readButton.addEventListener('click', function() { self.handleRead(); });
		this.saveButton.addEventListener('click', function() { self.handleSave(); });
		this.updateEditorButtons();

		const configPane = E('div', { 'class': 'cbi-section' }, [
			E('p', { 'class': 'cbi-section-descr' },
				'直接编辑 mihomo 的 config.yaml（YAML 语法高亮、行号；Ctrl+S 保存）。保存前会执行 mihomo -t 校验；校验通过才会替换配置并触发热加载，失败则保留原配置并显示错误。'),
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
		this.autoScroll = autoScroll;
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
				E('h2', { 'name': 'content' }, 'mihomo'),
				E('div', { 'class': 'pi-sub' }, 'Clash.Meta TUN 透明代理 · 配置与服务管理')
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

	updateInfo: function(info) {
		const nodes = [];
		const web = webInterface(info, this.uiName);
		if (web) {
			if (web.panelURL) {
				if (web.local) {
					nodes.push(E('div', { 'class': 'cbi-value-description' },
						'面板监听在回环地址 ' + web.panelURL + '，请通过 SSH 隧道访问。'));
				} else {
					nodes.push(linkButton(web.panelURL, web.label));
					nodes.push(' ');
				}
			}
			nodes.push(E('span', { 'class': 'pi-muted' }, [ 'API：', E('code', {}, web.apiURL) ]));
		}
		if (!nodes.length)
			nodes.push(E('span', { 'class': 'cbi-value-description' },
				'当前配置未找到 external-controller。修改配置并重新加载后此处会自动更新。'));
		this.webUiBox.replaceChildren.apply(this.webUiBox, nodes);

		const providers = (info && Array.isArray(info.providers)) ? info.providers : [];
		if (!providers.length) {
			this.providersEl.replaceChildren(E('span', { 'class': 'pi-muted' }, '未配置 proxy-providers'));
		} else {
			const chips = providers.map(function(p) {
				const label = p.tag + (p.url ? ' · ' + p.url : '');
				return E('span', { 'class': 'pi-chip' }, label);
			});
			this.providersEl.replaceChildren.apply(this.providersEl,
				[ E('span', { 'class': 'pi-muted' }, '已配置 ' + providers.length + ' 个：'), ' ' ].concat(chips));
		}
		if (this.summaryEl) {
			const parts = [];
			if (info && info.groups) parts.push('代理组 ' + info.groups);
			if (info && info.rules) parts.push('规则 ' + info.rules);
			if (info && info.ruleProviders) parts.push('规则提供者 ' + info.ruleProviders);
			if (providers.length) parts.push('订阅 ' + providers.length);
			this.summaryEl.textContent = parts.join(' · ') || '—';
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
		this.fileTabLink.textContent = 'config.yaml' + (this.dirty ? ' *' : '');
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
		const title = action === 'stop' ? '停止 mihomo' : '重启 mihomo';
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
				notify('已向 mihomo 发送热加载信号。', 'info');
			} else {
				const wanted = action !== 'stop';
				const ok = await waitRunning(SERVICE, wanted, 20);
				if (ok) {
					notify({ start: 'mihomo 已启动', stop: 'mihomo 已停止', restart: 'mihomo 已重启' }[action] || '操作完成', 'info');
				} else {
					notify(wanted ? 'mihomo 未启动，请查看服务日志。' : 'mihomo 未停止。', 'warning');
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
			notify(wanted ? '已设置开机自动启动 mihomo。' : '已取消 mihomo 开机自动启动。', 'info');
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
			this.currentInfo = parseMihomoInfo(text);
			this.updateInfo(this.currentInfo);
			notify('已从磁盘重新读取配置。', 'info');
		} catch (e) {
			ui.addNotification(null, E('p', '读取配置失败：' + (e.message || e)), 'error');
		}
	},

	handleSave: async function() {
		const text = this.editor.textarea.value;
		this.saveButton.disabled = true;
		this.readButton.disabled = true;
		try {
			await fs.write(CAND, text, 0o600);
			const result = await fs.exec(CTL, [ 'apply' ]);
			if (!result || result.code !== 0) {
				const output = [ (result && result.stderr) || '', (result && result.stdout) || '' ].join('\n').trim();
				ui.addNotification('配置校验失败，未替换当前配置',
					E('pre', { 'class': 'pi-log' }, output || 'mihomo -t 未通过'), 'error');
				return;
			}
			this.configText = text;
			this.dirty = false;
			this.updateEditorButtons();
			this.currentInfo = parseMihomoInfo(text);
			this.updateInfo(this.currentInfo);
			const state = await serviceState(SERVICE);
			if (!state.running) {
				notify('配置已保存。mihomo 当前未运行。', 'info');
				return;
			}
			ui.addTimeLimitedNotification(null, E('p', '配置已保存，正在热加载 mihomo…'), 5000, 'info');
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
				if (!/^mihomo(?:\[\d+\])?: /.test(msg))
					continue;
				lines.push(msg.replace(/\x1b\[[0-9;]*m/g, '').replace(/\r/g, ''));
			}
			this.logLines = lines.slice(-500);
			this.logStatusEl.textContent = '最近 ' + this.logLines.length + ' 条（每 5 秒刷新）';
			this.renderLogs();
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
			box.appendChild(E('span', { 'class': 'pi-muted' }, '暂无 mihomo 日志'));
	}
});
