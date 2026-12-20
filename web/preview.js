// The XNRT browser preview: runs the addon's real Lua code (window.XNRT_PREVIEW, built by tools/build-preview.js) in
// fengari inside the stand-in world with the demo raid, and draws the game frames of one player as positioned boxes.
// Clicks, typing, the mouse wheel and Escape go back to the addon. Nothing here is part of the addon.
(function () {
  'use strict';
  var SCREEN_W = 1280, SCREEN_H = 760;
  var F = window.fengari, B = window.XNRT_PREVIEW;
  var lua = F.lua, lauxlib = F.lauxlib, lualib = F.lualib, S = F.to_luastring, J = F.to_jsstring;
  var stage = document.getElementById('stage'), holder = document.getElementById('stage-holder');
  var status = document.getElementById('status');
  var L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);

  function run(code, name) {
    if (lauxlib.luaL_loadbuffer(L, S(code), null, S(name || '=preview')) !== lua.LUA_OK || lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
      var msg = J(lua.lua_tostring(L, -1)); lua.lua_pop(L, 1); throw new Error(msg);
    }
    var v = null;
    if (lua.lua_type(L, -1) === lua.LUA_TSTRING) v = J(lua.lua_tostring(L, -1));
    lua.lua_pop(L, 1);
    return v;
  }
  function setString(name, value) { lua.lua_pushstring(L, S(value)); lua.lua_setglobal(L, S(name)); }
  function q(s) { return JSON.stringify(String(s)); }

  // [[ start the world ]]
  try {
    run(B.world, '@world.lua');
    (B.worldParts || []).forEach(function (w) { run(w.src, '@' + w.name); }); // world-*.lua, in name order
    B.files.forEach(function (f) { setString('__src', B.src[f]); run('W.source(' + q(f) + ', __src)', '=src'); });
    run('W.addonFiles({' + B.files.map(q).join(',') + '})', '=files');
    run(B.render, '@render.lua');
    setString('XNRT_VERSION', B.version || '');
    run(B.demo, '@demo.lua');
  } catch (e) {
    status.textContent = 'The preview could not start: ' + e.message;
    status.hidden = false;
    throw e;
  }
  var viewer = 'xn';
  try { var saved = localStorage.getItem('xnrt-viewer'); if (saved === 'ann' || saved === 'tor') viewer = saved; } catch (e) { /* no storage */ }

  // [[ WoW text markup -> HTML ]]
  var MARKS = { 1: ['★', '#f5d742'], 2: ['●', '#ff8c1a'], 3: ['◆', '#c85ce6'], 4: ['▲', '#3fd93f'],
    5: ['☾', '#aac8e8'], 6: ['■', '#3d8bff'], 7: ['✖', '#ff3b3b'], 8: ['☠', '#f2f2f2'] };
  function esc(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  // a game texture path -> one of WoW's images in web/icons.js (raid marks, item icons), or null
  var ICONS = window.XNRT_ICONS || {};
  function iconFor(path) {
    path = String(path || '');
    var m = /RaidTargetingIcon_(\d)/.exec(path);
    if (m) return ICONS['raidmark_' + m[1]] || null;
    var name = path.split(/[\\/]/).pop().toLowerCase();
    return ICONS[name] || null;
  }
  function markup(text) {
    var out = '', open = 0, i = 0, s = String(text);
    while (i < s.length) {
      var c = s[i];
      if (c === '|' && s[i + 1] === 'c' && /^[0-9a-fA-F]{8}$/.test(s.substr(i + 2, 8))) {
        out += '<span style="color:#' + s.substr(i + 4, 6) + '">'; open++; i += 10; continue;
      }
      if (c === '|' && s[i + 1] === 'r') { if (open > 0) { out += '</span>'; open--; } i += 2; continue; }
      if (c === '|' && s[i + 1] === 'T') {
        var end = s.indexOf('|t', i);
        var tex = s.substring(i + 2, end < 0 ? s.length : end);
        var parts = tex.split(':');
        var size = Number(parts[1]) || 14;
        var img = iconFor(parts[0]);
        var m = /RaidTargetingIcon_(\d)/.exec(parts[0]);
        if (img) out += '<img class="icon" alt="" src="' + img + '" style="width:' + size + 'px;height:' + size + 'px">';
        else if (m && MARKS[m[1]]) out += '<span class="mark" style="color:' + MARKS[m[1]][1] + '">' + MARKS[m[1]][0] + '</span>';
        else if (/ReadyCheck-Ready/.test(parts[0])) out += '<span class="mark" style="color:#3fe03f">✔</span>';
        else if (/ReadyCheck-Waiting/.test(parts[0])) out += '<span class="mark" style="color:#c8b273">…</span>';
        i = end < 0 ? s.length : end + 2; continue;
      }
      if (c === '\n') { out += '<br>'; i++; continue; }
      out += esc(c); i++;
    }
    while (open-- > 0) out += '</span>';
    return out;
  }
  function rgba(c) { return c ? 'rgba(' + Math.round(c[0] * 255) + ',' + Math.round(c[1] * 255) + ',' + Math.round(c[2] * 255) + ',' + c[3] + ')' : ''; }
  var FONT_COLORS = { gold: '#ffd100', white: '#ffffff', grey: '#8c8c8c' };

  // [[ talking to the addon ]]
  function ui(action, id, arg) {
    var a = arg === undefined ? 'nil' : (typeof arg === 'number' ? String(arg) : q(arg));
    try { run('W.ui(DEMO.viewers.' + viewer + ', ' + q(action) + ', ' + (id == null ? 'nil' : id) + ', ' + a + ')', '=ui'); } catch (e) { console.error(e); }
    step(0.05);
  }

  // [[ drawing ]] one element per region, kept between frames
  var els = {};
  function makeEl(it) {
    var el;
    if (it.edit) {
      el = document.createElement(it.multi ? 'textarea' : 'input');
      el.className = 'r inp';
      el.spellcheck = false;
      el.addEventListener('input', function () { ui('text', it.id, el.value); });
      el.addEventListener('focus', function () { ui('focus', it.id); });
      el.addEventListener('blur', function () { ui('blur', it.id); });
      el.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') { e.preventDefault(); el.blur(); ui('escape', it.id); }
        if (e.key === 'Enter' && !el.multi) { e.preventDefault(); ui('enterkey', it.id); }
      });
      el.multi = it.multi;
    } else {
      el = document.createElement('div');
      el.className = 'r';
    }
    el.dataset.id = it.id;
    el.addEventListener('click', function (e) { if (el.clickable) { e.preventDefault(); ui('click', it.id, 'LeftButton'); } });
    el.addEventListener('contextmenu', function (e) { if (el.clickable) { e.preventDefault(); ui('click', it.id, 'RightButton'); } });
    el.addEventListener('wheel', function (e) { e.preventDefault(); ui('wheel', it.id, e.deltaY > 0 ? -1 : 1); }, { passive: false });
    el.addEventListener('mouseenter', function () { if (el.hover) ui('enter', it.id); });
    el.addEventListener('mouseleave', function () { if (el.hover) ui('leave', it.id); });
    stage.appendChild(el);
    return el;
  }
  function draw(it, el) {
    var st = el.style;
    var key = [it.x, it.y, it.w, it.h, it.z].join(',');
    if (el._pos !== key) { el._pos = key; st.left = it.x + 'px'; st.top = it.y + 'px'; st.width = it.w + 'px'; st.height = it.h + 'px'; st.zIndex = Math.floor(it.z / 100); }
    var cls = 'r';
    if (it.edit) cls += ' inp';
    else if (it.k === 'FontString') cls += ' fs';
    else if (it.tpl && it.tpl.indexOf('UIPanelButtonTemplate') >= 0) cls += ' btn';
    else if (it.k === 'CheckButton') cls += ' chk' + (it.checked ? ' on' : '');
    if (it.click) cls += ' click';
    if (it.off) cls += ' off';
    if (it.click || it.edit || it.wheel || it.hover || it.block) cls += ' live';
    if (el.className !== cls) el.className = cls;
    el.clickable = !!it.click;
    el.hover = !!it.hover;
    var bg = it.color ? rgba(it.color) : (it.bg ? rgba(it.bg) : '');
    // a texture with a game picture (boss portraits, icons): one of the downloaded images
    if (!bg && it.k === 'Texture' && it.tex) { var img = iconFor(it.tex); if (img) bg = 'center / 100% 100% no-repeat url("' + img + '")'; }
    if (el._bg !== bg) { el._bg = bg; st.background = bg; }
    var bd = it.bd ? '1px solid ' + rgba(it.bd) : '';
    if (el._bd !== bd) { el._bd = bd; st.border = bd; st.boxSizing = 'border-box'; }
    if (it.edit) {
      if (el.disabled !== !!it.off) el.disabled = !!it.off;
      if (document.activeElement !== el && el.value !== it.value) el.value = it.value;
      if (it.focus && document.activeElement !== el) { el.focus(); }
      return;
    }
    var html = '';
    if (it.k === 'FontString') {
      var jv = it.jv === 'TOP' ? 'flex-start' : it.jv === 'BOTTOM' ? 'flex-end' : 'center';
      var jh = it.jh === 'LEFT' ? 'left' : it.jh === 'RIGHT' ? 'right' : 'center';
      var color = it.tc ? rgba(it.tc) : FONT_COLORS[it.fc] || '#fff';
      var fkey = [it.fs, jv, jh, color, it.nowrap].join(',');
      if (el._f !== fkey) {
        el._f = fkey;
        st.fontSize = it.fs + 'px'; st.alignItems = jv; st.justifyContent = jh === 'left' ? 'flex-start' : jh === 'right' ? 'flex-end' : 'center';
        st.textAlign = jh; st.color = color; st.whiteSpace = it.nowrap ? 'nowrap' : 'normal';
        st.fontFamily = 'var(--game-text)';
      }
      html = '<span>' + markup(it.text || '') + '</span>';
    } else if ((it.k === 'Button') && it.tpl && it.tpl.indexOf('UIPanelButtonTemplate') >= 0) {
      html = '<span>' + markup(it.text || '') + '</span>';
    }
    if (el._html !== html) { el._html = html; el.innerHTML = html; }
  }
  var tipEl = document.createElement('div');
  tipEl.className = 'tip';
  tipEl.hidden = true;
  stage.appendChild(tipEl);

  function render() {
    var data;
    try { data = JSON.parse(run('return W.render(DEMO.viewers.' + viewer + ', ' + SCREEN_W + ', ' + SCREEN_H + ')', '=render')); }
    catch (e) { console.error(e); return; }
    var seen = {};
    data.items.forEach(function (it) {
      seen[it.id] = true;
      var el = els[it.id];
      if (!el || (it.edit && el.tagName !== (it.multi ? 'TEXTAREA' : 'INPUT'))) { if (el) el.remove(); el = els[it.id] = makeEl(it); }
      draw(it, el);
    });
    Object.keys(els).forEach(function (id) { if (!seen[id]) { els[id].remove(); delete els[id]; } });
    if (data.tip) {
      tipEl.hidden = false;
      tipEl.style.left = Math.min(data.tip.x, SCREEN_W - 260) + 'px';
      tipEl.style.top = data.tip.y + 'px';
      tipEl.innerHTML = data.tip.lines.map(function (l, i) { return '<div class="' + (i === 0 ? 'tt' : '') + '">' + markup(l) + '</div>'; }).join('');
    } else tipEl.hidden = true;
  }
  function step(seconds) {
    try { run('W.advance(' + seconds + ')', '=advance'); } catch (e) { console.error(e); }
    render();
    var errs = run('return #W.errors > 0 and W.errors[#W.errors] or nil', '=errors');
    if (errs && errs !== step.last) { step.last = errs; console.warn('XNRT:', errs); }
  }

  // [[ the page around it ]]
  function fit() {
    var scale = Math.min(1, holder.clientWidth / SCREEN_W);
    stage.style.transform = 'scale(' + scale + ')';
    holder.style.height = Math.ceil(SCREEN_H * scale) + 'px';
  }
  window.addEventListener('resize', fit);
  fit();
  document.querySelectorAll('[data-viewer]').forEach(function (b) {
    b.addEventListener('click', function () { setViewer(b.dataset.viewer); });
  });
  function setViewer(v) {
    viewer = v;
    try { localStorage.setItem('xnrt-viewer', v); } catch (e) { /* no storage */ }
    document.querySelectorAll('[data-viewer]').forEach(function (b) { b.setAttribute('aria-pressed', b.dataset.viewer === v ? 'true' : 'false'); });
    Object.keys(els).forEach(function (id) { els[id].remove(); delete els[id]; });
    render();
  }
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && !(document.activeElement && /INPUT|TEXTAREA/.test(document.activeElement.tagName))) ui('escape', null);
  });
  // open a tab of the window from the page (for links like #raid)
  window.XNRT_TAB = function (tab) { run('DEMO.viewers.' + viewer + '.X.UI.Select(' + q(tab) + ')', '=tab'); step(0.05); };
  // the address can pick a person and a tab: #raid, #tor-loot, #ann-history; "~report" clicks the first fight report,
  // "-closed" closes the window (to see the reminder), "-bare" shows only the game screen (for pictures)
  var hash = decodeURIComponent(location.hash.replace(/^#/, '')).split('~');
  var parts = hash[0].split('-');
  parts.forEach(function (p) { if (p === 'xn' || p === 'ann' || p === 'tor') viewer = p; });
  setViewer(viewer);
  parts.forEach(function (p) {
    if (/^(team|raid|loot|history|tools|test)$/.test(p)) window.XNRT_TAB(p);
    if (p === 'bare') document.body.classList.add('bare');
    if (p === 'closed') { run('local f = DEMO.viewers.' + viewer + '.env.XNRTFrame if f then f:Hide() end', '=close'); step(0.05); }
  });
  // each "~text" clicks the first visible button showing [text] or text, in order (a tick box flips, like a mouse click)
  hash.slice(1).forEach(function (text) {
    run('local p = DEMO.viewers.' + viewer + ' local b = W.findButton(p, ' + q('[' + text + ']') + ') or W.findButton(p, ' + q(text) + ') ' +
      'if b then if b.kind == "CheckButton" and not b.disabled then b:SetChecked(not b:GetChecked()) end b:Click() end', '=click');
    step(0.05);
  });
  document.getElementById('version').textContent = B.version;
  setInterval(function () { step(0.25); }, 250);
  status.hidden = true;
})();
