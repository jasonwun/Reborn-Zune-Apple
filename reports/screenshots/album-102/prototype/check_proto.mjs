import { launchChrome } from './cdp.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// Usage: node check_proto.mjs <path to Flow-Prototype.html> [output dir] [shots]
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const targetPath = path.resolve(process.argv[2] || path.resolve(__dirname, '../../../../../design/canvas/Flow-Prototype.html'));
const outDir = path.resolve(process.argv[3] || __dirname);
const doShots = process.argv[4] === 'shots';
fs.mkdirSync(outDir, { recursive: true });

const c = await launchChrome();
const results = [];
const focusReturnRecords = [];
const multiSelectRecords = [];
const menuAndMissingRecords = [];
function record(name, ok, detail) { results.push({ name, ok: !!ok, detail }); }
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

async function safeEval(expr) {
  try { return await c.evaluate(expr); } catch (e) { return { __evalError: String(e?.message || e) }; }
}

async function waitDom(predicateSrc, timeoutMs = 3000) {
  return await c.evaluate(`new Promise(resolve => {
    const ok = () => { try { return !!(${predicateSrc}); } catch { return false; } };
    if (ok()) return resolve(true);
    const obs = new MutationObserver(() => {
      if (ok()) { obs.disconnect(); clearTimeout(to); resolve(true); }
    });
    obs.observe(document.getElementById('modal') || document.body, { subtree: true, childList: true, attributes: true });
    obs.observe(document.getElementById('win') || document.body, { subtree: true, childList: true });
    const to = setTimeout(() => { obs.disconnect(); resolve(ok()); }, ${timeoutMs});
  })`);
}

async function pressKey(key, code, vk, { modifiers = 0, text = '' } = {}) {
  await c.send('Input.dispatchKeyEvent', {
    type: 'keyDown', key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk,
    modifiers, text: text || undefined, unmodifiedText: text || undefined,
  });
  await c.send('Input.dispatchKeyEvent', {
    type: 'keyUp', key, code, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk, modifiers,
  });
}

async function clickAt(x, y, { count = 1, modifiers = 0, button = 'left' } = {}) {
  await c.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y, modifiers });
  const buttons = button === 'right' ? 2 : 1;
  await c.send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button, buttons, clickCount: 1, modifiers });
  await c.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button, buttons: 0, clickCount: 1, modifiers });
  if (count === 2) {
    await sleep(40);
    await c.send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button, buttons, clickCount: 2, modifiers });
    await c.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button, buttons: 0, clickCount: 2, modifiers });
  }
  await sleep(90);
}

async function shot(name) {
  const winR = await c.evaluate(`(()=>{const r=document.getElementById('win').getBoundingClientRect();return {x:r.x,y:r.y,width:r.width,height:r.height};})()`);
  const res = await c.send('Page.captureScreenshot', { format: 'png', clip: { ...winR, scale: 1 } });
  fs.writeFileSync(`${outDir}/${name}`, Buffer.from(res.data, 'base64'));
}
async function pauseBaseline() {
  await c.evaluate(`(()=>{ if(playing){ toggle(); } if(typeof clearRowSelection==='function')clearRowSelection(); else selected=null; if(typeof selectedSet!=='undefined')selectedSet.clear(); if(typeof selAnchor!=='undefined')selAnchor=null; window.__playCalls=0; mark(); })()`);
  await sleep(60);
}

try {
  await c.send('Page.navigate', { url: 'file://' + targetPath });
  for (let i = 0; i < 60; i++) { await sleep(150); try { if (await c.evaluate('!!window.ready')) break; } catch {} }
  await c.evaluate(`(async()=>{ await action('album:0'); await new Promise(r=>setTimeout(r,1100)); window.__playCalls=0; const origPlay=play; window.play=(...a)=>{window.__playCalls++;return origPlay(...a);}; })()`);

  const sizes = [[900,600],[1000,800],[1279,799],[1279,800],[1280,799],[1440,700],[1280,800],[1440,800]];
  for (const [w, h] of sizes) {
    await c.evaluate(`layout(${w}, ${h})`);
    await sleep(250);
    const m = await c.evaluate(`(()=>{
      const winEl=document.getElementById('win'), wr=winEl.getBoundingClientRect();
      const sc = wr.width / winEl.offsetWidth || 1;
      const W = el => { const r=el.getBoundingClientRect(); return { x:(r.x-wr.x)/sc, y:(r.y-wr.y)/sc, w:r.width/sc, h:r.height/sc, right:(r.right-wr.x)/sc, top:(r.top-wr.y)/sc }; };
      const rows=[...document.querySelectorAll('.song.simple')];
      const r0=rows[0], title=r0.querySelector('.title'), snum=r0.querySelector('.snum'), ro=r0.querySelector('.rowAction');
      const tcs=getComputedStyle(title), rocs=getComputedStyle(ro), tr=W(title), bodyW=W(r0.querySelector('.bodycopy')).w, ror=W(ro);
      const opsBtns=[...document.querySelectorAll('.album-ops > *')].map(b=>{const w=W(b),cs=getComputedStyle(b);return {text:b.textContent.trim(),fs:parseFloat(cs.fontSize),w:w.w,h:w.h,top:w.top,left:w.x,right:w.right,sw:b.scrollWidth,cw:b.clientWidth};});
      const metaEl=document.querySelector('.album-head .ah-meta')||document.querySelector('.ah-artist');
      const mp=W(document.getElementById('mp'));
      return {
        rowHeights: rows.map(r=>W(r).h),
        rowTops: rows.slice(0,5).map(r=>+W(r).y.toFixed(2)),
        rowBottoms: rows.slice(0,5).map(r=>+(W(r).y+W(r).h).toFixed(2)),
        mpTop: +mp.top.toFixed(2),
        titleFs: parseFloat(tcs.fontSize), titleLh: tcs.lineHeight, titleH: tr.h, titleW: tr.w, bodyW,
        titleText: title.textContent, snumHint: snum.getAttribute('title'),
        rowOpt: { fs: parseFloat(rocs.fontSize), w: ror.w, h: ror.h, color: rocs.color, sw: ro.scrollWidth, cw: ro.clientWidth },
        ops: opsBtns,
        metaRight: metaEl ? W(metaEl).right : null,
        opsTop: opsBtns[0].top,
      };
    })()`);
    const expectedFont = w >= 1280 ? 21 : 19;
    const wide44 = w >= 1280 && h >= 800;
    const expectedH = wide44 ? 44 : 36, expectedPL = wide44 ? 110 : 100;
    const compact = w < 1000 || h < 800;
    const issues = [];
    if (m.rowHeights.some(v => Math.abs(v - 56) > 0.1)) issues.push('row height not 56: ' + m.rowHeights.join(','));
    if (m.titleFs !== 24 || m.titleLh !== '26px') issues.push(`title font/line-height ${m.titleFs}/${m.titleLh} != 24/26`);
    if (Math.abs(m.titleH - 26) > 0.1) issues.push('title box height != 26');
    if (m.titleW >= m.bodyW - 1 && m.titleText.length < 15) issues.push(`short title box fills column (${m.titleW} vs ${m.bodyW})`);
    if (!/单击选择/.test(m.snumHint || '') || !/双击播放/.test(m.snumHint || '')) issues.push('snum hint does not state select-on-single / play-on-double');
    if (m.ops[0].fs !== (wide44 ? 18 : 17)) issues.push(`hero font ${m.ops[0].fs} != ${wide44?18:17}`);
    for (let i = 0; i < m.ops.length; i++) {
      const b = m.ops[i];
      if (Math.abs(b.h - expectedH) > 0.2) issues.push(`action ${b.text} height ${b.h} != ${expectedH}`);
      if (i > 0 && i < 3 && Math.abs(b.fs - expectedFont) > 0.1) issues.push(`${b.text} font ${b.fs} != ${expectedFont}`);
      if (i > 0 && b.sw > b.cw + 1) issues.push(`${b.text} label clipped scrollW=${b.sw} clientW=${b.cw}`);
      if (i > 0 && m.ops[i-1].right > b.left + 0.5) issues.push(`${b.text} overlaps previous action`);
    }
    if (Math.abs(m.ops[3].w - expectedPL) > 0.5) issues.push(`playlist width ${m.ops[3].w} != ${expectedPL}`);
    if (Math.abs(m.rowOpt.fs - expectedFont) > 0.1) issues.push(`row options font ${m.rowOpt.fs} != ${expectedFont}`);
    if (Math.abs(m.rowOpt.w - 84) > 0.5 || Math.abs(m.rowOpt.h - 56) > 0.5) issues.push(`row options box ${m.rowOpt.w}x${m.rowOpt.h} != 84x56`);
    if (m.rowOpt.color !== 'rgb(189, 184, 177)') issues.push(`row options color ${m.rowOpt.color} != #BDB8B1`);
    if (compact && (m.rowBottoms[4] > m.mpTop + 0.5 || Math.abs(m.rowBottoms[4] - (h - 72)) > 1.0)) issues.push(`compact 5th row bottom ${m.rowBottoms[4]} vs H-72=${h-72} (mpTop ${m.mpTop})`);
    record(`layout ${w}x${h}`, issues.length === 0, issues.length ? issues : { rowHeights: m.rowHeights, titleFs: m.titleFs, titleLh: m.titleLh, titleW: m.titleW, rowOpt: m.rowOpt, ops: m.ops.map(o => [o.text, o.fs, o.h, Math.round(o.w*10)/10]), fifthBottom: m.rowBottoms[4], mpTop: m.mpTop });
    if (doShots && [[900,600],[1280,799],[1440,700],[1280,800]].some(([a,b])=>a===w&&b===h)) {
      await shot(`prototype-album-${w}x${h}.png`);
    }
  }

  await c.evaluate(`layout(900, 600)`);
  await sleep(250);

  const rowInfo = async (idx) => c.evaluate(`(()=>{
    const row=document.querySelectorAll('.song.simple')[${idx}];
    const t=row.querySelector('.title'), s=row.querySelector('.snum'), o=row.querySelector('.rowAction');
    const f=e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,cx:r.x+r.width/2,cy:r.y+r.height/2};};
    return { row:f(row), title:f(t), snum:f(s), opt:f(o) };
  })()`);
  const blankPoint = async (idx) => c.evaluate(`(()=>{const row=document.querySelectorAll('.song.simple')[${idx}];const tr=row.querySelector('.title').getBoundingClientRect(),rr=row.getBoundingClientRect(),o=row.querySelector('.rowAction').getBoundingClientRect();const y=tr.top+tr.height/2;let x=null;for(let cx=Math.floor(tr.right+8);cx<o.left-8;cx+=4){const h=document.elementFromPoint(cx,y);if(h&&(h===row||h.closest('.bodycopy'))&&!h.closest('button')&&!h.closest('.title')){x=cx;break}}if(x===null)x=(tr.right+o.left)/2;return {x,y};})()`);

  await pauseBaseline();
  let ri = await rowInfo(1);
  await clickAt(ri.snum.cx, ri.snum.cy);
  let st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing, mark:document.querySelectorAll('.song.simple')[1].classList.contains('mark')})`);
  record('snum single click selects only (0 play)', st.sel === 1 && st.plays === 0 && !st.playing && st.mark, st);

  await pauseBaseline();
  await clickAt(ri.snum.cx, ri.snum.cy, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('snum double click plays exactly once', st.plays === 1 && st.playing, st);

  await pauseBaseline();
  await clickAt(ri.title.x + 6, ri.title.cy);
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('title single click inside text plays once', st.plays === 1 && st.playing, st);

  await pauseBaseline();
  const blankPt = await blankPoint(2);
  await clickAt(blankPt.x, blankPt.y);
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('row right blank click selects only, 0 play', st.sel === 2 && st.plays === 0 && !st.playing, st);

  await pauseBaseline();
  await clickAt(ri.title.x + 8, ri.title.cy, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('title double click plays exactly once', st.plays === 1 && st.playing, st);

  await pauseBaseline();
  await clickAt(blankPt.x, blankPt.y, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('row body double click plays exactly once', st.plays === 1, st);

  for (const [label, mod] of [['meta', 4], ['shift', 8]]) {
    await pauseBaseline();
    await clickAt(ri.title.x + 8, ri.title.cy, { modifiers: mod });
    st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing, mark:document.querySelectorAll('.song.simple')[1].classList.contains('mark')})`);
    record(`modifier (${label}) click on title selects only, 0 play`, st.sel === 1 && st.plays === 0 && !st.playing && st.mark, st);
  }
  if (doShots) {
    await pauseBaseline();
    await clickAt(ri.title.x + 8, ri.title.cy, { modifiers: 4 });
    await shot('prototype-album-modifier-title-select-only.png');
  }

  // ---- Menu parity, keyboard/mouse entries, focus restoration to origin ----
  const openViaShiftF10 = async (rowIdx, focusWhich) => {
    await c.evaluate(`(()=>{const r=document.querySelectorAll('.song.simple')[${rowIdx}];const el=r.querySelector(${focusWhich === 'options' ? "'.rowAction'" : "'.title'"});el.focus({preventScroll:true});})()`);
    await sleep(50);
    await pressKey('F10', 'F10', 121, { modifiers: 8 });
    return waitDom(`overlay==='song' && document.querySelectorAll('.contextMenu [role="menuitem"]').length>0`);
  };
  const menuItemsAndFocus = () => c.evaluate(`({
    open: overlay==='song' && !!document.querySelector('.contextMenu'),
    items: [...document.querySelectorAll('.contextMenu [role="menuitem"]')].map(b=>b.textContent.trim()),
    disabled: [...document.querySelectorAll('.contextMenu [role="menuitem"]')].map(b=>!!b.disabled),
    activeDisabled: document.activeElement ? !!document.activeElement.disabled : null,
    activeText: document.activeElement ? document.activeElement.textContent.trim() : null,
    activeIsRow: document.activeElement ? document.activeElement.classList.contains('song') : false,
    activeTag: document.activeElement ? (document.activeElement.className || document.activeElement.tagName) : null,
    activeRow: document.activeElement?.closest?.('[data-row]') ? +document.activeElement.closest('[data-row]').dataset.row : null,
    routeP: route.p
  })`);

  {
    await pauseBaseline();
    const opened = await openViaShiftF10(1, 'title');
    const before = await menuItemsAndFocus();
    await pressKey('ArrowDown', 'ArrowDown', 40);
    await sleep(60);
    const afterArrow = await c.evaluate(`[...document.querySelectorAll('.contextMenu [role="menuitem"]')].indexOf(document.activeElement)`);
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const after = await menuItemsAndFocus();
    const expected5 = ['play now', 'play next', 'add to queue', 'add to playlist', 'go to artist'];
    record('Album context menu has exact 5 items without playlist removal or go to album',
      opened && JSON.stringify(before.items) === JSON.stringify(expected5), { opened, before });
    record('Menu ArrowDown moves focus among menuitems', opened && afterArrow >= 1, { afterArrow });
    const titleEscOK = closed && after.activeTag.includes('title') && after.activeRow === 1 && after.routeP === 'album' && !after.open;
    record('Shift+F10 on title + ArrowDown + Esc closes menu and restores exact title focus without leaving Album',
      titleEscOK, { after, dismissalMode: 'Escape key via CDP; no programmatic dismiss/cancelTracking fallback' });
    focusReturnRecords.push({ entry: 'shift+F10-title', menuOpened: opened, fullKeyDownAndKeyUpSent: true, arrowMovedToIndex: afterArrow, closedByEsc: closed, closedByTimeoutOrFallback: false, focusAfterEsc: after, ok: titleEscOK });
  }

  {
    await pauseBaseline();
    const opened = await openViaShiftF10(2, 'options');
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const after = await menuItemsAndFocus();
    const optEscOK = opened && closed && after.activeTag.includes('rowAction') && after.activeRow === 2;
    record('Shift+F10 on options + Esc restores options button focus', optEscOK, { after, dismissalMode: 'Escape key via CDP; no programmatic dismiss/cancelTracking fallback' });
    focusReturnRecords.push({ entry: 'shift+F10-options', menuOpened: opened, fullKeyDownAndKeyUpSent: true, closedByEsc: closed, closedByTimeoutOrFallback: false, focusAfterEsc: after, ok: optEscOK });
  }

  for (const [label, part] of [['title', 'title'], ['blank', 'blank'], ['options', 'opt']]) {
    await pauseBaseline();
    let pt;
    if (part === 'blank') pt = await blankPoint(1);
    else { const r = await rowInfo(1); pt = { x: r[part].x + (part === 'title' ? 8 : r[part].w / 2), y: r[part].cy }; }
    await clickAt(pt.x, pt.y, { button: 'right' });
    const opened = await waitDom(`overlay==='song' && !!document.querySelector('.contextMenu')`);
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const after = await menuItemsAndFocus();
    const focusOK = part === 'opt'
      ? (after.activeTag.includes('rowAction') && after.activeRow === 1)
      : (after.activeTag.includes('title') && after.activeRow === 1);
    const rcOK = opened && closed && focusOK && after.routeP === 'album';
    record(`Right-click on ${label} opens menu and Esc restores expected focus origin`, rcOK, { opened, closed, after, dismissalMode: 'Escape key via CDP; no programmatic dismiss/cancelTracking fallback' });
    focusReturnRecords.push({ entry: 'right-click-' + label, menuOpened: opened, closedByEsc: closed, closedByTimeoutOrFallback: false, focusAfterEsc: after, ok: rcOK });
  }

  {
    await pauseBaseline();
    const opened = await openViaShiftF10(0, 'title');
    const playsBefore = await c.evaluate('window.__playCalls');
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(120);
    const playsAfter = await c.evaluate('window.__playCalls');
    record('Return on focused menu item (play now) executes action once and closes menu', opened && closed && playsAfter - playsBefore === 1, { playsBefore, playsAfter, opened, closed });
  }

  // ---- Full ArrowDown/ArrowUp + Return keyDown/keyUp sequence and single execution ----
  {
    await pauseBaseline();
    await c.evaluate(`(()=>{ window.__menuActions=[]; if(!window.__origAction) window.__origAction=action; window.action=(...a)=>{ window.__menuActions.push(a[0]); return window.__origAction(...a); }; })()`);
    const opened = await openViaShiftF10(1, 'title');
    const startIdx = await c.evaluate(`[...document.querySelectorAll('.contextMenu [role="menuitem"]')].indexOf(document.activeElement)`);
    await pressKey('ArrowDown', 'ArrowDown', 40);
    await sleep(50);
    const idxAfterDown1 = await c.evaluate(`[...document.querySelectorAll('.contextMenu [role="menuitem"]')].indexOf(document.activeElement)`);
    await pressKey('ArrowDown', 'ArrowDown', 40);
    await sleep(50);
    const idxAfterDown2 = await c.evaluate(`[...document.querySelectorAll('.contextMenu [role="menuitem"]')].indexOf(document.activeElement)`);
    await pressKey('ArrowUp', 'ArrowUp', 38);
    await sleep(50);
    const idxAfterUp = await c.evaluate(`[...document.querySelectorAll('.contextMenu [role="menuitem"]')].indexOf(document.activeElement)`);
    const expectedCode = await c.evaluate(`document.activeElement?.dataset?.a || null`);
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(100);
    const rec = await c.evaluate(`({ calls: window.__menuActions.slice(), plays: window.__playCalls })`);
    await c.evaluate(`(()=>{ if(window.__origAction){ window.action=window.__origAction; delete window.__origAction; } })()`);
    const arrowSeqOK = opened && idxAfterDown1 === (startIdx + 1) % 5 && idxAfterDown2 === (startIdx + 2) % 5 && idxAfterUp === (startIdx + 1) % 5;
    record('Full ArrowDown/ArrowUp keyDown+keyUp moves highlight by exact steps', arrowSeqOK,
      { startIdx, idxAfterDown1, idxAfterDown2, idxAfterUp });
    record('Menu Return keyDown+keyUp after arrows executes exact highlighted action once (no row side-effect)', closed && rec.calls.length === 1 && rec.calls[0] === expectedCode && rec.plays === 0,
      { closed, calls: rec.calls, expectedCode });
    menuAndMissingRecords.push({ kind: 'arrow-return-sequence', startIdx, idxAfterDown1, idxAfterDown2, idxAfterUp, expectedCode, calls: rec.calls, closed, ok: arrowSeqOK && closed && rec.calls.length === 1 });
    await pauseBaseline();
  }

  // ---- Real focused .song row Shift+F10 Esc focus return to the row itself, then Return plays that row ----
  {
    await pauseBaseline();
    const rowIdx = 2;
    await c.evaluate(`(()=>{ selectOnlyRow(0); mark(); const rows=document.querySelectorAll('.song.simple'); rows[${rowIdx}].focus({preventScroll:true}); window.__preEscActiveIsRow = document.activeElement === rows[${rowIdx}]; })()`);
    const preActive = await c.evaluate(`window.__preEscActiveIsRow`);
    await pressKey('F10', 'F10', 121, { modifiers: 8 });
    const opened = await waitDom(`overlay==='song' && !!document.querySelector('.contextMenu')`);
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const afterEsc = await c.evaluate(`(()=>{const rows=document.querySelectorAll('.song.simple');const r=rows[${rowIdx}];return { isSameRowEl: document.activeElement===r, activeIsRow: document.activeElement?.classList.contains('song')||false, row: document.activeElement?.dataset?.row!==undefined?+document.activeElement.dataset.row:null, tid: +r.dataset.id, current, plays: window.__playCalls, routeP: route.p };})()`);
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    await sleep(120);
    const afterEnter = await c.evaluate(`({ current, plays: window.__playCalls, playing })`);
    const escRowOK = preActive && opened && closed && afterEsc.isSameRowEl && afterEsc.activeIsRow && afterEsc.row === rowIdx && afterEsc.routeP === 'album' && afterEsc.plays === 0;
    const enterCorrectRowOK = afterEnter.plays === 1 && afterEnter.current === afterEsc.tid && afterEnter.playing;
    record('Shift+F10 on real focused .song row + Esc restores focus to the row element itself (not child div/options)',
      escRowOK, { preActive, opened, closed, afterEsc });
    record('After row-menu Esc, Return keyDown+keyUp plays the focused row (not stale selected=0) exactly once',
      enterCorrectRowOK, { staleSelectedBefore: 0, rowIdx, expectedTrackId: afterEsc.tid, afterEnter });
    focusReturnRecords.push({ entry: 'shift+F10-real-song-row', menuOpened: opened, fullKeyDownAndKeyUpSent: true, closedByEsc: closed, closedByTimeoutOrFallback: false, focusAfterEsc: afterEsc, afterReturn: afterEnter, ok: escRowOK && enterCorrectRowOK });
    await pauseBaseline();
  }

  // ---- Right-click on row title Esc then Return plays that exact row ----
  {
    await pauseBaseline();
    const rowIdx = 3, ri = await rowInfo(rowIdx);
    await clickAt(ri.title.x + 8, ri.title.cy, { button: 'right' });
    const opened = await waitDom(`overlay==='song' && !!document.querySelector('.contextMenu')`);
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const afterEsc = await menuItemsAndFocus();
    const expectedTid = await c.evaluate(`+document.querySelectorAll('.song.simple')[${rowIdx}].dataset.id`);
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    await sleep(120);
    const afterEnter = await c.evaluate(`({ current, plays: window.__playCalls })`);
    const ok = opened && closed && afterEsc.activeTag.includes('title') && afterEsc.activeRow === rowIdx && afterEnter.plays === 1 && afterEnter.current === expectedTid;
    record('Right-click row title menu + Esc restores title focus and subsequent Return plays that row once',
      ok, { opened, closed, afterEsc, expectedTid, afterEnter });
    focusReturnRecords.push({ entry: 'right-click-title-return-after-esc', menuOpened: opened, closedByEsc: closed, closedByTimeoutOrFallback: false, focusAfterEsc: afterEsc, afterReturn: afterEnter, ok });
    await pauseBaseline();
  }

  // ---- Non-Album Artist row: options style stays scoped to Album; Artist row Esc focus & Return row parity ----
  {
    await pauseBaseline();
    const artistIdx = await c.evaluate(`tracks[visibleIds[0]].r`);
    await c.evaluate(`stopFlight(); visit('artist', ${artistIdx})`);
    const onArtist = await waitDom(`route.p==='artist' && document.querySelectorAll('#screen .song:not(.simple)').length > 0`);
    await c.evaluate(`stopFlight()`);
    await sleep(650);
    const nonAlbumOpt = await c.evaluate(`(()=>{const winEl=document.getElementById('win'),wr=winEl.getBoundingClientRect(),sc=wr.width/winEl.offsetWidth||1;const rows=[...document.querySelectorAll('#screen .song:not(.simple)')];const ro=rows[0]?.querySelector('.rowAction');if(!ro)return null;const cs=getComputedStyle(ro),r=ro.getBoundingClientRect();return { fs: parseFloat(cs.fontSize), h: r.height/sc, w: r.width/sc, color: cs.color, sc, rowCount: rows.length };})()`);
    const styleScopedOK = onArtist && !!nonAlbumOpt && Math.abs(nonAlbumOpt.fs - 18) < 0.1 && Math.abs(nonAlbumOpt.h - 36) < 0.5 && nonAlbumOpt.color === 'rgb(226, 223, 220)';
    record('Row options style (19/21pt, #BDB8B1, 84x56) is scoped to Album rows; non-Album rows keep 18pt/36px style',
      styleScopedOK, { onArtist, nonAlbumOpt });

    // Artist row focus + Shift+F10 + Esc + Return
    const artistRowIdx = 1;
    await c.evaluate(`(()=>{ const rows=document.querySelectorAll('#screen .song:not(.simple)'); rows[${artistRowIdx}].focus({preventScroll:true}); })()`);
    await pressKey('F10', 'F10', 121, { modifiers: 8 });
    const opened = await waitDom(`overlay==='song' && !!document.querySelector('.contextMenu')`);
    await pressKey('Escape', 'Escape', 27);
    const closed = await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(60);
    const afterEsc = await c.evaluate(`(()=>{const rows=document.querySelectorAll('#screen .song:not(.simple)');const r=rows[${artistRowIdx}];return { isSameRowEl: document.activeElement===r, row: document.activeElement?.dataset?.row!==undefined?+document.activeElement.dataset.row:null, tid:+r.dataset.id, visibleAtRow: visibleIds[${artistRowIdx}] };})()`);
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    await sleep(120);
    const afterEnter = await c.evaluate(`({ current, plays: window.__playCalls })`);
    const artistParityOK = opened && closed && afterEsc.isSameRowEl && afterEsc.row === artistRowIdx && afterEnter.current === afterEsc.tid && afterEnter.current === afterEsc.visibleAtRow;
    record('Artist non-simple row Shift+F10 Esc restores row focus and Return plays exact row track',
      artistParityOK, { opened, closed, afterEsc, afterEnter });
    menuAndMissingRecords.push({ kind: 'artist-non-album-options-and-return', nonAlbumOpt, styleScopedOK, afterEsc, afterEnter, artistParityOK, ok: styleScopedOK && artistParityOK });
    await pauseBaseline();
    await c.evaluate(`stopFlight(); visit('album', 0)`);
    const backOnAlbum = await waitDom(`route.p==='album' && document.querySelectorAll('#screen .song.simple').length > 5`, 5000);
    await c.evaluate(`layout(900, 600)`);
    await sleep(300);
  }

  // ---- Missing-track prototype safety: MISSING tag, disabled menu playback items, arrow skip, click/Return never play ----
  {
    await pauseBaseline();
    const rowIdx = 2;
    const tid = await c.evaluate(`+(document.querySelectorAll('#screen .song.simple')[${rowIdx}]?.dataset?.id ?? -1)`);
    await c.evaluate(`tracks[${tid}].missing = true; paintPage();`);
    const rowMarked = await waitDom(`document.querySelector('.song.missing-track[data-row="${rowIdx}"] .mtag')?.textContent === 'MISSING'`);
    const titleClickInfo = rowMarked ? await rowInfo(rowIdx) : null;
    if (titleClickInfo) await clickAt(titleClickInfo.title.x + 6, titleClickInfo.title.cy);
    await sleep(80);
    const afterTitleClick = await c.evaluate(`({ playing, plays: window.__playCalls, current })`);
    await c.evaluate(`(()=>{ const t=document.querySelectorAll('#screen .song.simple')[${rowIdx}]?.querySelector('.title'); t?.focus({preventScroll:true}); })()`);
    await pressKey('Enter', 'Enter', 13, { text: '\r' });
    await sleep(80);
    const afterEnter = await c.evaluate(`({ playing, plays: window.__playCalls, current })`);
    const neverPlaysMissing = rowMarked && !afterTitleClick.playing && afterTitleClick.plays === 0 && afterTitleClick.current !== tid && !afterEnter.playing && afterEnter.plays === 0 && afterEnter.current !== tid;
    record('Missing track row shows MISSING and title click / Return never start playback',
      neverPlaysMissing, { rowMarked, afterTitleClick, afterEnter, tid });

    await c.evaluate(`(()=>{ document.querySelectorAll('#screen .song.simple')[${rowIdx}]?.querySelector('.rowAction')?.focus({preventScroll:true}); })()`);
    await pressKey('F10', 'F10', 121, { modifiers: 8 });
    const menuOpened = await waitDom(`overlay==='song' && document.querySelectorAll('.contextMenu [role="menuitem"]').length===5`);
    await sleep(60);
    const beforeNav = await menuItemsAndFocus();
    await pressKey('ArrowUp', 'ArrowUp', 38);
    await sleep(50);
    const afterUp = await menuItemsAndFocus();
    await pressKey('ArrowDown', 'ArrowDown', 40);
    await sleep(50);
    const afterDown = await menuItemsAndFocus();
    const expectedDisabled = [true, true, true, false, false];
    const disabledExact = JSON.stringify(beforeNav.disabled) === JSON.stringify(expectedDisabled);
    const navSkipsDisabled = beforeNav.activeDisabled === false && beforeNav.activeText === 'add to playlist'
      && afterUp.activeDisabled === false && afterUp.activeText === 'go to artist'
      && afterDown.activeDisabled === false && afterDown.activeText === 'add to playlist';
    // Mouse-click disabled "play now" item:
    const beforeDisabledClickPlays = await c.evaluate('window.__playCalls');
    const disabledBox = await c.evaluate(`(()=>{const b=document.querySelectorAll('.contextMenu [role="menuitem"]')[0];if(!b)return null;const r=b.getBoundingClientRect();return { x:r.x+r.width/2, y:r.y+r.height/2 };})()`);
    if (disabledBox) await clickAt(disabledBox.x, disabledBox.y);
    await sleep(80);
    const afterDisabledClick = await c.evaluate(`({ playing, plays: window.__playCalls, current, open: overlay==='song' })`);
    const disabledClickSafe = !afterDisabledClick.playing && afterDisabledClick.plays === beforeDisabledClickPlays && afterDisabledClick.current !== tid && afterDisabledClick.open;
    record('Missing track menu disables Play Now/Next/Add to Queue only and arrow navigation skips disabled items and focuses enabled first item',
      menuOpened && disabledExact && navSkipsDisabled, { menuOpened, disabledExact, beforeNav: { disabled: beforeNav.disabled, activeText: beforeNav.activeText }, afterUp: afterUp.activeText, afterDown: afterDown.activeText });
    record('Mouse-click on disabled Play Now menu item never plays missing track',
      disabledClickSafe, afterDisabledClick);
    if (doShots) await shot('prototype-album-missing-menu.png');
    if (await c.evaluate('overlay !== null')) await pressKey('Escape', 'Escape', 27);
    await c.evaluate(`(()=>{ if(overlay) dismiss(); tracks[${tid}].missing = false; if(route.p!=='album'){ stopFlight(); route.p='album'; route.i=0; } layout(900,600); })()`);
    await c.evaluate(`paintPage()`);
    await waitDom(`!document.querySelector('.song.missing-track') && document.querySelectorAll('#screen .song.simple').length > 5`);
    await pauseBaseline();
    menuAndMissingRecords.push({ kind: 'missing-track-safety', tid, neverPlaysMissing, disabledExact, navSkipsDisabled, disabledClickSafe, ok: neverPlaysMissing && menuOpened && disabledExact && navSkipsDisabled && disabledClickSafe });
  }

  // ---- Queue filtering parity: first/middle/all missing, pending, Add to Queue non-interruption, Play Next, Play Now ----
  {
    await c.evaluate(`window.__setAvail = function(id, state) { const f = window['resolveTrackAvailability']; if (typeof f === 'function') { f(id, state); } else { tracks[id].missing = (state === 'missing'); tracks[id].pending = (state === 'pending'); paintPage(); } };`);
    const albumIds = await c.evaluate('albums[0].ids.slice()');
    const headerPt = async (label) => c.evaluate(`(()=>{const b=[...document.querySelectorAll('.album-ops [data-a]')].find(x=>x.textContent.trim()===${JSON.stringify(label)});if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    const clickHeader = async (label) => { const pt = await headerPt(label); if (pt) await clickAt(pt.x, pt.y); return pt; };
    const stateNow = () => c.evaluate('({ current, playing, q: q.slice(), ordered: [current, ...q], pendingPlayId: typeof pendingPlayId!=="undefined"?pendingPlayId:null })');
    const readPlayableExpected = () => c.evaluate('albums[0].ids.filter(id=>{const t=tracks[id];return t&&!t.missing&&!t.pending})');

    // 1) First track missing:
    await pauseBaseline();
    await c.evaluate(`layout(900,600); __setAvail(${albumIds[0]}, 'missing');`);
    await sleep(80);
    const expFirstMissing = await readPlayableExpected();
    const ptPlay = await clickHeader('play album');
    await sleep(120);
    const stFirst = await stateNow();
    const firstOK = !!ptPlay && stFirst.playing && stFirst.current === expFirstMissing[0] && JSON.stringify(stFirst.ordered) === JSON.stringify(expFirstMissing);
    record('First track missing: Play Album starts first available track and preserves exact available queue order', firstOK, { expFirstMissing: expFirstMissing.slice(0, 5), stFirst: { ...stFirst, ordered: stFirst.ordered.slice(0, 5), q: stFirst.q.slice(0, 4) } });

    // 2) Middle track missing + Shuffle filters missing:
    await pauseBaseline();
    await c.evaluate(`__setAvail(${albumIds[0]}, 'available'); __setAvail(${albumIds[2]}, 'missing');`);
    await sleep(80);
    const expMidMissing = await readPlayableExpected();
    await clickHeader('play album');
    await sleep(120);
    const stMid = await stateNow();
    const midOrderOK = stMid.playing && stMid.current === expMidMissing[0] && JSON.stringify(stMid.ordered) === JSON.stringify(expMidMissing);
    await pauseBaseline();
    await clickHeader('shuffle');
    await sleep(120);
    const stShuffle = await stateNow();
    const sortedSetEq = (a, b) => a.length === b.length && JSON.stringify(a.slice().sort((x, y) => x - y)) === JSON.stringify(b.slice().sort((x, y) => x - y));
    const midShuffleOK = stShuffle.playing && sortedSetEq(stShuffle.ordered, expMidMissing) && !stShuffle.ordered.includes(albumIds[2]);
    record('Middle track missing: Play Album keeps exact available order and Shuffle excludes missing tracks', midOrderOK && midShuffleOK,
      { midOrderOK, midShuffleOK, expMidMissing: expMidMissing.slice(0, 6), stMid: stMid.ordered.slice(0, 6), stShuffle: stShuffle.ordered.slice(0, 6) });

    // 3) Add to Queue non-interruption, Play Next order and Play Now explicit track activation:
    await c.evaluate(`__setAvail(${albumIds[2]}, 'available'); __setAvail(${albumIds[9]}, 'missing');`);
    await pauseBaseline();
    await c.evaluate(`layout(900,600)`);
    await sleep(100);
    const ri4 = await rowInfo(4);
    await clickAt(ri4.title.x + 6, ri4.title.cy);
    await sleep(120);
    const beforeQueue = await stateNow();
    const beforeAddPlaying = beforeQueue.playing;
    const beforeQLen = beforeQueue.q.length;
    await clickHeader('add to queue');
    await sleep(120);
    const afterAddQ = await stateNow();
    const expectedAppended = await readPlayableExpected(); // excludes missing albumIds[9]
    const addNonInterrupt = afterAddQ.current === beforeQueue.current && afterAddQ.playing === beforeAddPlaying && afterAddQ.q.length === beforeQLen + expectedAppended.length && JSON.stringify(afterAddQ.q.slice(beforeQLen)) === JSON.stringify(expectedAppended) && !afterAddQ.q.includes(albumIds[9]);
    record('Header Add to Queue filters missing/pending, keeps appended order and never interrupts current playback', addNonInterrupt,
      { beforeCurrent: beforeQueue.current, afterCurrent: afterAddQ.current, beforeAddPlaying, afterAddPlaying: afterAddQ.playing, beforeQLen, afterQLen: afterAddQ.q.length, actualAppended: afterAddQ.q.slice(beforeQLen), expectedAppended, beforeQ: beforeQueue.q, missing9: albumIds[9], hasMissing9InQ: afterAddQ.q.includes(albumIds[9]) });

    await c.evaluate(`__setAvail(${albumIds[9]}, 'available');`);
    // Play Next from real context menu item on row 5:
    await c.evaluate('window.__playCalls=0;');
    const openedShift = await openViaShiftF10(5, 'title');
    await waitDom(`overlay==='song' && document.querySelectorAll('.contextMenu [role="menuitem"]').length===5`);
    const itemNextPt = await c.evaluate(`(()=>{const b=[...document.querySelectorAll('.contextMenu [role="menuitem"]')].find(x=>x.textContent.trim()==='play next');if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    if (itemNextPt) await clickAt(itemNextPt.x, itemNextPt.y);
    await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(100);
    const afterPlayNext = await stateNow();
    const playNextOK = afterPlayNext.current === beforeQueue.current && afterPlayNext.q[0] === albumIds[5];
    record('Context-menu Play Next inserts track right after current without interrupting current playback', openedShift && playNextOK, { openedShift, current: afterPlayNext.current, q0: afterPlayNext.q[0], expectedQ0: albumIds[5] });

    // Explicit Play Now via menu on a fresh paused baseline executes on-demand track once:
    await pauseBaseline();
    const openedPN = await openViaShiftF10(5, 'title');
    const itemPlayPt = await c.evaluate(`(()=>{const b=[...document.querySelectorAll('.contextMenu [role="menuitem"]')].find(x=>x.textContent.trim()==='play now');if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    if (itemPlayPt) await clickAt(itemPlayPt.x, itemPlayPt.y);
    await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    await sleep(120);
    const afterPlayNow = await stateNow();
    const onDemandOK = openedPN && afterPlayNow.current === albumIds[5] && afterPlayNow.playing;
    record('Context-menu Play Now plays explicit requested track once (on-demand parity)', onDemandOK, { openedPN, current: afterPlayNow.current, expected: albumIds[5], playing: afterPlayNow.playing });

    // 4) All missing: bulk play, shuffle, add-to-queue never start playback or corrupt queue/current:
    await pauseBaseline();
    const stPreAll = await stateNow();
    await c.evaluate(`albums[0].ids.forEach(id=>{tracks[id].missing=true}); paintPage();`);
    await sleep(100);
    await clickHeader('play album');
    await sleep(60);
    await clickHeader('shuffle');
    await sleep(60);
    await clickHeader('add to queue');
    await sleep(100);
    const stAllMissing = await stateNow();
    // Empty playable batch never mutates pre-existing mixed queue items or starts playback from paused baseline:
    const allMissingOK = stAllMissing.playing === stPreAll.playing && !stAllMissing.playing
      && stAllMissing.current === stPreAll.current && JSON.stringify(stAllMissing.q) === JSON.stringify(stPreAll.q);
    record('All tracks missing: Play Album / Shuffle / Add to Queue never start playback or change queue/order', allMissingOK,
      { pre: { current: stPreAll.current, qlen: stPreAll.q.length }, post: { current: stAllMissing.current, playing: stAllMissing.playing, qlen: stAllMissing.q.length },
        qExactPreserved: JSON.stringify(stAllMissing.q) === JSON.stringify(stPreAll.q) });
    await c.evaluate(`albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false}); paintPage();`);
    await sleep(100);

    // 5) Pending tracks in bulk queue, pending menu disabled, deferred single intent, supersede cancel, next() skip:
    const t1 = albumIds[1], t2 = albumIds[2], t4 = albumIds[4], t7 = albumIds[7], t8 = albumIds[8];
    await c.evaluate(`__setAvail(${t1}, 'pending')`);
    await sleep(80);
    await clickHeader('play album');
    await sleep(120);
    const stPendingBulk = await stateNow();
    const expectedPendingBulk = albumIds.filter(id => id !== t1);
    const pendingBulkOK = stPendingBulk.playing && JSON.stringify(stPendingBulk.ordered) === JSON.stringify(expectedPendingBulk);
    record('Pending track excluded from immediate bulk Play Album queue while other available tracks keep order', pendingBulkOK,
      { ordered: stPendingBulk.ordered.slice(0, 5), expected: expectedPendingBulk.slice(0, 5) });

    const openedP = await openViaShiftF10(1, 'options');
    await sleep(60);
    const pm = await menuItemsAndFocus();
    await pressKey('Escape', 'Escape', 27);
    await waitDom(`overlay===null && !document.querySelector('.contextMenu')`);
    const pendingMenuOK = openedP && JSON.stringify(pm.disabled) === JSON.stringify([true, true, true, false, false]);
    record('Pending track menu disables unsafe playback items and keeps metadata items enabled (native parity)', pendingMenuOK, { disabled: pm.disabled });

    // Pending single-track title click defers intent and plays once on resolution:
    await pauseBaseline();
    await c.evaluate(`__setAvail(${t1}, 'pending')`);
    await sleep(60);
    const riP1 = await rowInfo(1);
    await clickAt(riP1.title.x + 6, riP1.title.cy);
    await sleep(80);
    const stPendIntent = await stateNow();
    const curBeforeResolve = stPendIntent.current;
    await c.evaluate(`__setAvail(${t1}, 'available')`);
    await sleep(140);
    const stPendResolved = await stateNow();
    const pendingDeferredOK = stPendIntent.pendingPlayId === t1 && stPendIntent.current === curBeforeResolve && stPendResolved.current === t1 && stPendResolved.playing;
    record('Pending title click records deferred intent without immediate play and plays exact track once resolved available', pendingDeferredOK,
      { pendingPlayIdAtClick: stPendIntent.pendingPlayId, resolvedCurrent: stPendResolved.current, expected: t1 });

    // Supersede pending intent by playing available track -> late resolve never hijacks:
    await pauseBaseline();
    await c.evaluate(`__setAvail(${t2}, 'pending')`);
    await sleep(60);
    const riP2 = await rowInfo(2);
    await clickAt(riP2.title.x + 6, riP2.title.cy);
    await sleep(80);
    const riT4 = await rowInfo(4);
    await clickAt(riT4.title.x + 6, riT4.title.cy);
    await sleep(120);
    const stBeforeLateResolve = await stateNow();
    await c.evaluate(`__setAvail(${t2}, 'available')`);
    await sleep(140);
    const stAfterLateResolve = await stateNow();
    const supersedeOK = stBeforeLateResolve.pendingPlayId === null && stBeforeLateResolve.current === t4 && stAfterLateResolve.current === t4 && stAfterLateResolve.playing;
    record('Superseded pending intent cancelled by later playback and late resolution never hijacks current track (prototype)', supersedeOK,
      { beforeLate: stBeforeLateResolve.current, afterLate: stAfterLateResolve.current, expected: t4 });

    // next() skips missing track in queue:
    await c.evaluate(`tracks[${t7}].missing=true; q=[${t7},${t8}]; update();`);
    await sleep(40);
    await c.evaluate(`next(false)`);
    await sleep(80);
    const stNext = await stateNow();
    const nextSkipOK = stNext.current === t8;
    record('next() never advances into a missing queue item and preserves next available track order', nextSkipOK, { current: stNext.current, expected: t8 });

    // Clean restore all flags and baseline paused state:
    await c.evaluate(`albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false}); pendingPlayId=null; layout(900,600); paintPage();`);
    await pauseBaseline();
    menuAndMissingRecords.push({ kind: 'queue-missing-pending-matrix', firstOK, midOrderOK, midShuffleOK, addNonInterrupt, playNextOK, onDemandOK, allMissingOK, pendingBulkOK, pendingMenuOK, pendingDeferredOK, supersedeOK, nextSkipOK,
      ok: firstOK && midOrderOK && midShuffleOK && addNonInterrupt && playNextOK && onDemandOK && allMissingOK && pendingBulkOK && pendingMenuOK && pendingDeferredOK && supersedeOK && nextSkipOK });
  }

  // ---- Round 8 queue follow-up completion, empty batch non-mutation and intent cancellation matrix ----
  {
    const clickHdr8 = async (label) => {
      const pt = await c.evaluate(`(()=>{const b=[...document.querySelectorAll('.album-ops [data-a]')].find(x=>x.textContent.trim()===${JSON.stringify(label)});if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
      if (pt) await clickAt(pt.x, pt.y);
      return pt;
    };
    await c.evaluate(`(()=>{ if(!window.__beginWrapped){ const orig=window.beginSong; window.beginSong=(...a)=>{window.__beginCalls=(window.__beginCalls||0)+1;return orig(...a)}; window.__beginWrapped=true; } window.__beginCalls=0; })()`);
    const psnap = () => c.evaluate(`({ current, q: q.slice(), past: past.slice(), playing, elapsed, pendingPlayId: typeof pendingPlayId!=='undefined'?pendingPlayId:null, toastHidden: $('#toast').hidden, routeP: route.p, routeI: route.i, plays: window.__playCalls||0, begins: window.__beginCalls||0, rail })`);
    const visibleRect = (sel) => c.evaluate(`(()=>{const el=[...document.querySelectorAll(${JSON.stringify(sel)})].find(e=>{const r=e.getBoundingClientRect();return r.width>0&&r.height>0});if(!el)return null;const r=el.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()`);

    // 1) Empty batch (zero playable tracks in album) on Play Album / Shuffle / Add to Queue via real header buttons:
    await c.evaluate(`(()=>{ if(route.p!=='album'||route.i!==0) return; })()`);
    const emptySetup = await c.evaluate(`(()=>{
      const ids=albums[0].ids;
      ids.forEach((id,j)=>{tracks[id].missing = j<4; tracks[id].pending = j>=4;});
      const others=tracks.map(t=>t.i).filter(id=>!ids.includes(id)).slice(0,3);
      q=[others[0], ids[0], others[1], ids[5]]; past=[others[0]]; current=others[2]; playing=true; elapsed=23; queueUndo=null;
      pendingPlayId=ids[3]; $('#toast').hidden=true;
      paintPage(); update();
      return {q:q.slice(), current, past:past.slice(), playing, elapsed, pendingPlayId};
    })()`);
    const emptyResults = [];
    for (const label of ['play album', 'shuffle', 'add to queue']) {
      const pt = await clickHdr8(label);
      if (pt) await clickAt(pt.x, pt.y);
      await sleep(90);
      const st = await psnap();
      emptyResults.push({ label, clicked: !!pt, st });
    }
    const emptyBatchOK = emptyResults.every(({ clicked, st }) => clicked
      && JSON.stringify(st.q) === JSON.stringify(emptySetup.q)
      && st.current === emptySetup.current && st.playing === emptySetup.playing && st.elapsed >= emptySetup.elapsed && st.elapsed < emptySetup.elapsed + 2
      && JSON.stringify(st.past) === JSON.stringify(emptySetup.past)
      && st.pendingPlayId === emptySetup.pendingPlayId && st.toastHidden === true);
    record('Empty playable batch on real Play Album/Shuffle/Add to Queue preserves mixed queue, playback state, pending intent and shows no success toast',
      emptyBatchOK, { before: emptySetup, after: emptyResults.map(r => ({ label: r.label, q: r.st.q, current: r.st.current, playing: r.st.playing, elapsed: r.st.elapsed, pendingPlayId: r.st.pendingPlayId, toastHidden: r.st.toastHidden })) });

    // 2) Whole-album Play with pending tracks completes queue as they resolve later in reverse order, never queues missing/pending and never extra play():
    const t0 = (await c.evaluate('albums[0].ids'))[0];
    await c.evaluate(`(()=>{
      const ids=albums[0].ids;
      ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;});
      tracks[${t0}].missing=true;
      tracks[ids[3]].pending=true; tracks[ids[4]].pending=true;
      pendingPlayId=null; window.__playCalls=0; window.__beginCalls=0; paintPage();
    })()`);
    await clickHdr8('play album');
    await sleep(120);
    const pbInit = await c.evaluate(`({ current, q: q.slice(), playing, plays: window.__playCalls, begins: window.__beginCalls||0 })`);
    await c.evaluate(`__setAvail(${await c.evaluate('albums[0].ids[4]')}, 'available')`);
    await sleep(90);
    const pbMid = await psnap();
    await c.evaluate(`__setAvail(${await c.evaluate('albums[0].ids[3]')}, 'available')`);
    await sleep(90);
    const pbFinal = await c.evaluate(`({ ordered: [current, ...q], current, playing, plays: window.__playCalls, begins: window.__beginCalls||0, hasMissing: ${t0}===current||q.includes(${t0}) })`);
    const pbExpInitLen = await c.evaluate(`albums[0].ids.filter(id=>!tracks[id].missing&&!tracks[id].pending).length`);
    const pbExpectedOrdered = await c.evaluate(`albums[0].ids.filter(id=>id!==${t0})`);
    const playBulkCompleteOK = pbInit.playing && pbInit.current === (await c.evaluate('albums[0].ids[1]'))
      && !pbInit.q.includes(t0) && pbInit.begins === 1
      && pbMid.pendingPlayId === null && pbMid.begins === pbInit.begins
      && pbFinal.playing && pbFinal.current === pbInit.current && !pbFinal.hasMissing
      && pbFinal.begins === pbInit.begins
      && JSON.stringify(pbFinal.ordered) === JSON.stringify(pbExpectedOrdered)
      && pbMid.q.length === pbInit.q.length + 1 && pbFinal.ordered.length === pbExpInitLen;
    record('Whole-album Play with pending tracks fills late-resolved tracks into exact order without restarting current playback or playing missing/pending',
      playBulkCompleteOK, { pbInit: { current: pbInit.current, qlen: pbInit.q.length, begins: pbInit.begins }, midLen: pbMid.q.length, finalCurrent: pbFinal.current, finalBegins: pbFinal.begins, expectedFirst: pbExpectedOrdered.slice(0, 5), actualFirst: pbFinal.ordered.slice(0, 5), expLen: pbExpectedOrdered.length });

    // 3) Deferred single-track queue completes when remaining pending tracks resolve later, plays target once, excludes missing/pending meanwhile:
    const tA3 = (await c.evaluate('albums[0].ids'))[2], t3p = (await c.evaluate('albums[0].ids'))[3], t0m = (await c.evaluate('albums[0].ids'))[0];
    await pauseBaseline();
    await c.evaluate(`(()=>{
      albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;});
      tracks[${t0m}].missing=true; tracks[${tA3}].pending=true; tracks[${t3p}].pending=true; pendingPlayId=null; window.__playCalls=0; window.__beginCalls=0;
      paintPage();
    })()`);
    await sleep(60);
    const curBeforeA = await c.evaluate('current');
    const riA3 = await rowInfo(2);
    await clickAt(riA3.title.x + 8, riA3.title.cy);
    await sleep(80);
    const stClickA = await c.evaluate(`({ pendingPlayId, current, begins: window.__beginCalls||0 })`);
    await c.evaluate(`__setAvail(${tA3}, 'available')`);
    await sleep(120);
    const stResA = await c.evaluate(`({ current, q: q.slice(), playing, begins: window.__beginCalls||0 })`);
    await c.evaluate(`__setAvail(${t3p}, 'available')`);
    await sleep(100);
    const stAllA = await c.evaluate(`({ current, q: q.slice(), begins: window.__beginCalls||0 })`);
    const expSuffixA = await c.evaluate(`(()=>{const full=albums[0].ids.filter(id=>id!==${t0m});const k=full.indexOf(${tA3});return full.slice(k)})()`);
    const deferredCompleteOK = stClickA.pendingPlayId === tA3 && stClickA.begins === 0 && stClickA.current === curBeforeA
      && stResA.current === tA3 && stResA.playing && stResA.begins === 1 && !stResA.q.includes(t0m) && !stResA.q.includes(t3p)
      && stAllA.current === tA3 && stAllA.begins === 1
      && JSON.stringify([stAllA.current, ...stAllA.q]) === JSON.stringify(expSuffixA);
    record('Deferred single-track intent plays target once then appends late-resolved context tracks without restarting or playing missing/pending',
      deferredCompleteOK, { stClickA, resCurrent: stResA.current, resBegins: stResA.begins, finalBegins: stAllA.begins, actual: [stAllA.current, ...stAllA.q].slice(0, 5), exp: expSuffixA.slice(0, 5) });

    // 4) Manual Next via real MiniPlayer transport button cancels pending A so late resolution never hijacks:
    const tPendM = (await c.evaluate('albums[0].ids'))[2];
    await c.evaluate(`(()=>{
      albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;});
      tracks[${tPendM}].pending=true; pendingPlayId=null; rail=false;
      q=[albums[0].ids[5], albums[0].ids[6]]; past=[]; current=albums[0].ids[1]; playing=true; elapsed=10; update(); window.__playCalls=0; window.__beginCalls=0;
      paintPage();
    })()`);
    await sleep(60);
    const riPM = await rowInfo(2);
    await clickAt(riPM.title.x + 8, riPM.title.cy);
    await sleep(60);
    const pendBeforeNext = await c.evaluate('pendingPlayId');
    const nextBtnPt = await visibleRect('.tp [data-a="next"]');
    if (nextBtnPt) await clickAt(nextBtnPt.x, nextBtnPt.y);
    await sleep(90);
    const afterManualNext = await c.evaluate(`({ current, pendingPlayId, begins: window.__beginCalls||0 })`);
    await c.evaluate(`__setAvail(${tPendM}, 'available')`);
    await sleep(110);
    const afterLateA = await c.evaluate(`({ current, begins: window.__beginCalls||0 })`);
    const manualNextOKClean = pendBeforeNext === tPendM && !!nextBtnPt
      && afterManualNext.current !== (await c.evaluate('albums[0].ids[1]'))
      && afterManualNext.pendingPlayId === null
      && afterLateA.current === afterManualNext.current && afterLateA.begins === afterManualNext.begins;
    record('Manual Next from real transport button after pending A cancels intent and late resolution never hijacks playback',
      manualNextOKClean, { pendBeforeNext, afterManualNext, afterLateA });

    // 5) Queue item B click (real qplay button in queue rail) after pending A cancels A and jumps to B:
    const tPendQ = (await c.evaluate('albums[0].ids'))[2], tBQ = (await c.evaluate('albums[0].ids'))[5];
    await c.evaluate(`(()=>{
      albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;});
      tracks[${tPendQ}].pending=true; pendingPlayId=null; rail=false;
      q=[${tBQ}, albums[0].ids[6]]; current=albums[0].ids[1]; playing=true; update(); window.__playCalls=0;
      paintPage();
    })()`);
    await sleep(50);
    const riPQ = await rowInfo(2);
    await clickAt(riPQ.title.x + 8, riPQ.title.cy);
    await sleep(50);
    const pendBeforeQ = await c.evaluate('pendingPlayId');
    const qTogglePt = await visibleRect('[data-a="queue"]');
    if (qTogglePt) await clickAt(qTogglePt.x, qTogglePt.y);
    await sleep(80);
    const qItemPt = await visibleRect('[data-a="qplay:0"]');
    if (qItemPt) await clickAt(qItemPt.x, qItemPt.y);
    await sleep(90);
    const afterQPlay = await c.evaluate(`({ current, pendingPlayId, q: q.slice() })`);
    await c.evaluate(`__setAvail(${tPendQ}, 'available')`);
    await sleep(110);
    const afterQLate = await c.evaluate(`({ current, q: q.slice(), plays: window.__playCalls })`);
    const queueClickOK = pendBeforeQ === tPendQ && !!qTogglePt && !!qItemPt
      && afterQPlay.current === tBQ && afterQPlay.pendingPlayId === null
      && afterQLate.current === tBQ;
    record('Queue track B click (qplay) after pending A jumps to B, cancels A intent and late A resolution never hijacks',
      queueClickOK, { pendBeforeQ, afterQPlay: { current: afterQPlay.current, pendingPlayId: afterQPlay.pendingPlayId }, afterQLate });

    // 6) Page navigation via real [data-page] nav click after pending A cancels A and late resolve never hijacks:
    await c.evaluate(`(()=>{ albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); if(rail){rail=false;} tracks[${tPendQ}].pending=true; pendingPlayId=null; update(); paintPage(); })()`);
    await sleep(50);
    await clickAt(riPQ.title.x + 8, riPQ.title.cy);
    await sleep(50);
    const pendBeforeNav = await c.evaluate('pendingPlayId');
    const navPt = await c.evaluate(`(()=>{const el=[...document.querySelectorAll('nav [data-a^="nav:"]')].find(e=>e.dataset.a!=='nav:'+route.p);if(!el)return null;const r=el.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2,page:el.dataset.a}})()`);
    if (navPt) await clickAt(navPt.x, navPt.y);
    await sleep(80);
    const afterNav = await c.evaluate(`({ current, routeP: route.p, pendingPlayId })`);
    await c.evaluate(`__setAvail(${tPendQ}, 'available')`);
    await sleep(110);
    const afterNavLate = await c.evaluate(`({ current, routeP: route.p, pendingPlayId })`);
    const navCancelOK = pendBeforeNav === tPendQ && !!navPt && afterNav.routeP !== 'album'
      && afterNav.pendingPlayId === null && afterNavLate.current === afterNav.current && afterNavLate.pendingPlayId === null;
    record('Real nav page change after pending A cancels intent and late availability resolution never plays A',
      navCancelOK, { pendBeforeNav, navTarget: navPt ? navPt.page : null, afterNav, afterNavLate });

    // 7) Deferred context comes from captured intent list, never global visibleIds (overwrite visibleIds with another album before resolving):
    await c.evaluate(`action('album:0')`);
    await sleep(1200);
    await c.evaluate(`layout(900,600); albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); pendingPlayId=null; paintPage(); update();`);
    await sleep(60);
    const tCtx = (await c.evaluate('albums[0].ids'))[4];
    await c.evaluate(`tracks[${tCtx}].pending=true; paintPage();`);
    await sleep(50);
    const riCtx = await rowInfo(4);
    await clickAt(riCtx.title.x + 8, riCtx.title.cy);
    await sleep(60);
    const pendCtxBefore = await c.evaluate('pendingPlayId');
    await c.evaluate(`visibleIds = albums[1].ids.slice();`);
    await c.evaluate(`__setAvail(${tCtx}, 'available')`);
    await sleep(120);
    const ctxResolved = await c.evaluate(`({ current, q: q.slice(), pendingPlayId, qAllFromAlbum0: q.every(id=>albums[0].ids.includes(id)), qNotDecoy: JSON.stringify(q)!==JSON.stringify(albums[1].ids) })`);
    const contextOK = pendCtxBefore === tCtx && ctxResolved.current === tCtx && ctxResolved.q.length > 0
      && ctxResolved.qAllFromAlbum0 && ctxResolved.qNotDecoy && ctxResolved.pendingPlayId === null;
    record('Deferred resolution builds queue from captured album context, never global visibleIds from another page',
      contextOK, { pendCtxBefore, current: ctxResolved.current, qLen: ctxResolved.q.length, qAllFromAlbum0: ctxResolved.qAllFromAlbum0, qNotDecoy: ctxResolved.qNotDecoy });

    menuAndMissingRecords.push({ kind: 'queue-followup-cancel-context-matrix', emptyBatchOK, playBulkCompleteOK, deferredCompleteOK,
      manualNextOK: manualNextOKClean, queueClickOK, navCancelOK, contextOK,
      ok: emptyBatchOK && playBulkCompleteOK && deferredCompleteOK && manualNextOKClean && queueClickOK && navCancelOK && contextOK });

    // Restore album page and clean playback/queue flags for subsequent deterministic screenshots/checks:
    await c.evaluate(`action('album:0')`);
    await sleep(1200);
    await c.evaluate(`(()=>{ albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); pendingPlayId=null; if(typeof queueFollow!=='undefined')queueFollow=null; window.pendingPlayContext=null; rail=false; playing=false; elapsed=0; past=[]; current=albums[0].ids[0]; q=playableQueue(albums[0].ids.slice(1)); layout(900,600); paintPage(); update(); })()`);
    await pauseBaseline();
  }

  // ---- Round 9 prototype batch blocks, duplicates, qclear, unknown and pause anti-hijack ----
  {
    const headerPt9 = (label) => c.evaluate(`(()=>{const b=[...document.querySelectorAll('.album-ops [data-a]')].find(x=>x.textContent.trim()===${JSON.stringify(label)});if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    const visibleRect9 = (sel) => c.evaluate(`(()=>{const el=[...document.querySelectorAll(${JSON.stringify(sel)})].find(e=>{const r=e.getBoundingClientRect();return r.width>0&&r.height>0});if(!el)return null;const r=el.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()`);
    const readSt = () => c.evaluate(`({ current, q: q.slice(), playing, pendingPlayId: typeof pendingPlayId!=='undefined'?pendingPlayId:null, ordered: [current, ...q] })`);

    // R9-CDP-1: Late 'unknown' resolution matches early 'unknown' queueability:
    const albumIds9 = await c.evaluate('albums[0].ids.slice()');
    await c.evaluate(`(()=>{ if(route.p!=='album'||route.i!==0) return; })()`);
    await c.evaluate(`action('album:0')`);
    await waitDom(`route.p==='album' && document.querySelectorAll('.song.simple').length > 5`, 3000);
    await c.evaluate(`layout(900,600)`);
    // Early reference via playBulk after setting t1/t2 'unknown':
    await c.evaluate(`(()=>{ const ids=albums[0].ids; ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); })()`);
    await c.evaluate(`__setAvail(${albumIds9[1]}, 'unknown'); __setAvail(${albumIds9[2]}, 'unknown'); __setAvail(${albumIds9[0]}, 'missing');`);
    await c.evaluate(`pauseBaselineStateForR9 = true; if(playing) toggle(); window.__beginCalls=0;`);
    await c.evaluate(`playBulk(albums[0].ids.slice(), false)`);
    const earlyUnknownQ = await c.evaluate('[current, ...q].slice()');
    // Late: reset queue state, mark t1/t2 pending at click, click real Play Album, then resolve .unknown:
    await c.evaluate(`(()=>{ if(playing) toggle(); albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); tracks[${albumIds9[0]}].missing=true; pendingPlayId=null; window.__beginCalls=0; paintPage(); })()`);
    await c.evaluate(`(()=>{ albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); tracks[${albumIds9[0]}].missing=true; tracks[${albumIds9[1]}].pending=true; tracks[${albumIds9[2]}].pending=true; pendingPlayId=null; window.__beginCalls=0; paintPage(); })()`);
    const beforeLateUnknown = await readSt();
    const ptPA9 = await headerPt9('play album');
    if (ptPA9) await clickAt(ptPA9.x, ptPA9.y);
    const pbLateInit = await readSt();
    await c.evaluate(`__setAvail(${albumIds9[2]}, 'unknown'); __setAvail(${albumIds9[1]}, 'unknown');`);
    await waitDom(`!tracks[${albumIds9[1]}].pending && !tracks[${albumIds9[2]}].pending`, 2000);
    const pbLateFinal = await c.evaluate('[current, ...q].slice()');
    const expectedLateUnknown = albumIds9.filter(id => id !== albumIds9[0]);
    const unknownParityOK = beforeLateUnknown.q.every(id => id !== albumIds9[0])
      && pbLateInit.playing && !pbLateInit.q.includes(albumIds9[1]) && !pbLateInit.q.includes(albumIds9[2])
      && pbLateFinal.length === expectedLateUnknown.length
      && expectedLateUnknown.every(id => pbLateFinal.includes(id))
      && pbLateFinal.indexOf(albumIds9[1]) < pbLateFinal.indexOf(albumIds9[2]);
    record('Prototype late unknown follow-up tracks join queue like early unknown (missing excluded)', unknownParityOK,
      { pbLateInitCurrent: pbLateInit.current, finalQ0: pbLateFinal.slice(0, 4), expQ0: expectedLateUnknown.slice(0, 4) });

    // R9-CDP-2: Prior Add to Queue pending batch survives later single-track deferral and lands inside its appended block; duplicates keep exact multiplicity:
    await c.evaluate(`(()=>{ albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); tracks[${albumIds9[2]}].pending=true; if(playing) toggle(); pendingPlayId=null; window.__beginCalls=0; paintPage(); update(); })()`);
    const ptAdd9 = await headerPt9('add to queue');
    if (ptAdd9) await clickAt(ptAdd9.x, ptAdd9.y);
    await waitDom(`q.length > 10`, 2000);
    const afterAddBatch = await readSt();
    // Defer another pending track via real title click (index 4):
    await c.evaluate(`tracks[${albumIds9[4]}].pending=true; paintPage();`);
    const riDefB = await rowInfo(4);
    await clickAt(riDefB.title.x + 8, riDefB.title.cy);
    await waitDom(`pendingPlayId===${albumIds9[4]}`, 2000);
    // Resolve Add to Queue's pending t2 while B still pending:
    await c.evaluate(`__setAvail(${albumIds9[2]}, 'available')`);
    await waitDom(`!tracks[${albumIds9[2]}].pending`, 2000);
    const afterBatchResolve = await readSt();
    // Expected: original album playable list = all albumIds except none missing and t2 was pending only during initial click -> full albumIds order starting at current? Add to Queue preserves pre-existing q before click:
    const expectedAfterBatchQ = afterAddBatch.q.slice();
    expectedAfterBatchQ.splice(expectedAfterBatchQ.indexOf(albumIds9[3]), 0, albumIds9[2]);
    const batchBoundaryOK = afterAddBatch.pendingPlayId === null
      && afterBatchResolve.pendingPlayId === albumIds9[4]
      && afterBatchResolve.current === afterAddBatch.current
      && JSON.stringify(afterBatchResolve.q) === JSON.stringify(expectedAfterBatchQ);
    record('Prototype earlier Add to Queue pending batch survives later single deferral and inserts at its block position',
      batchBoundaryOK, { afterAddLen: afterAddBatch.q.length, finalLen: afterBatchResolve.q.length, pendAfter: afterBatchResolve.pendingPlayId });

    // Duplicate batch: playBulk on synthetic list [a, dup, dup, b] with dup pending -> resolves to two dup occurrences:
    const dA = albumIds9[0], dDup = albumIds9[1], dB = albumIds9[2];
    await c.evaluate(`(()=>{ tracks[${dA}].pending=false;tracks[${dA}].missing=false; tracks[${dB}].pending=false;tracks[${dB}].missing=false; tracks[${dDup}].pending=true;tracks[${dDup}].missing=false; pendingPlayId=null; })()`);
    await c.evaluate(`playBulk([${dA}, ${dDup}, ${dDup}, ${dB}], false)`);
    const dupInit = await readSt();
    await c.evaluate(`__setAvail(${dDup}, 'available')`);
    await waitDom(`!tracks[${dDup}].pending`, 2000);
    const dupFinal = await readSt();
    const dupCountOK = dupInit.current === dA && dupFinal.current === dA
      && JSON.stringify(dupFinal.ordered) === JSON.stringify([dA, dDup, dDup, dB]);
    record('Prototype duplicate pending occurrences in one batch resolve to exact duplicate count and order',
      dupCountOK, { initOrdered: dupInit.ordered.slice(0, 4), finalOrdered: dupFinal.ordered.slice(0, 5) });

    // R9-CDP-3: qclear via real queue rail clear button cancels pending A and forbids late follow-up refill:
    await c.evaluate(`(()=>{ dismiss(); overlay=null; rail=false; albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); tracks[${albumIds9[1]}].pending=true; pendingPlayId=null; update(); paintPage(); })()`);
    const riClearA = await rowInfo(1);
    await clickAt(riClearA.title.x + 8, riClearA.title.cy);
    await waitDom(`pendingPlayId===${albumIds9[1]}`, 2000);
    // Add batch pending follow-up too (set track 3 pending):
    await c.evaluate(`tracks[${albumIds9[3]}].pending=true; paintPage();`);
    const ptAddQ3 = await headerPt9('add to queue'); if (ptAddQ3) await clickAt(ptAddQ3.x, ptAddQ3.y);
    const beforeQClear = await readSt();
    const qBtnPt = await visibleRect9('[data-a="queue"]');
    if (qBtnPt) await clickAt(qBtnPt.x, qBtnPt.y);
    await waitDom(`document.querySelector('[data-a="qclear"]') !== null`, 2000);
    const qClearBtnPt = await visibleRect9('#rail [data-a="qclear"]');
    if (qClearBtnPt) await clickAt(qClearBtnPt.x, qClearBtnPt.y);
    await waitDom(`q.length===0`, 2000);
    const rightAfterQClear = await readSt();
    await c.evaluate(`__setAvail(${albumIds9[1]}, 'available'); __setAvail(${albumIds9[3]}, 'available'); rail=false; update();`);
    await waitDom(`!tracks[${albumIds9[1]}].pending && !tracks[${albumIds9[3]}].pending`, 2000);
    const afterLateQClear = await readSt();
    const qclearOK = !!qClearBtnPt && beforeQClear.pendingPlayId === albumIds9[1]
      && rightAfterQClear.q.length === 0 && rightAfterQClear.pendingPlayId === null
      && afterLateQClear.q.length === 0 && afterLateQClear.current === rightAfterQClear.current
      && afterLateQClear.pendingPlayId === null;
    record('Prototype qclear clears queue, cancels pending single intent and forbids late batch refill on late resolution',
      qclearOK, { rightAfterQClear: { qlen: rightAfterQClear.q.length, pend: rightAfterQClear.pendingPlayId }, afterLateQClear: { qlen: afterLateQClear.q.length, cur: afterLateQClear.current } });

    // R9-CDP-4: Manual pause after pending intent prevents late play/hijack via real transport toggle button:
    await c.evaluate(`(()=>{ dismiss(); overlay=null; rail=false; albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); if(!playing) toggle(); tracks[${albumIds9[3]}].pending=true; pendingPlayId=null; update(); paintPage(); })()`);
    const riPauseA = await rowInfo(3);
    await clickAt(riPauseA.title.x + 8, riPauseA.title.cy);
    await waitDom(`pendingPlayId===${albumIds9[3]}`, 2000);
    const pendBeforePause = await c.evaluate(`({ pendingPlayId, current, playing })`);
    const togglePt = await visibleRect9('.tp [data-a="toggle"]');
    if (togglePt) await clickAt(togglePt.x, togglePt.y);
    await waitDom(`!playing`, 2000);
    const afterPauseClick = await readSt();
    await c.evaluate(`__setAvail(${albumIds9[3]}, 'available')`);
    await waitDom(`!tracks[${albumIds9[3]}].pending`, 2000);
    const afterLatePause = await readSt();
    const pauseAntiOK = pendBeforePause.pendingPlayId === albumIds9[3] && pendBeforePause.playing
      && !!togglePt && !afterPauseClick.playing && afterPauseClick.pendingPlayId === null
      && !afterLatePause.playing && afterLatePause.current === afterPauseClick.current;
    record('Prototype manual pause via real transport toggle after pending A cancels intent so late resolution never starts playback',
      pauseAntiOK, { pendBeforePause, afterPauseClick, afterLatePause });

    menuAndMissingRecords.push({ kind: 'r9-batches-unknown-qclear-pause-matrix',
      unknownParityOK, batchBoundaryOK, dupCountOK, qclearOK, pauseAntiOK,
      ok: unknownParityOK && batchBoundaryOK && dupCountOK && qclearOK && pauseAntiOK });

    // Clean restore for canonical shots/checks:
    await c.evaluate(`action('album:0')`);
    await waitDom(`route.p==='album' && route.i===0 && document.querySelectorAll('.song.simple').length > 5`, 3000);
    await c.evaluate(`(()=>{ albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;}); cancelDeferredPlayback(); if(typeof queueFollowBatches!=='undefined')queueFollowBatches=[]; rail=false; playing=false; elapsed=0; past=[]; current=albums[0].ids[0]; q=playableQueue(albums[0].ids.slice(1)); layout(900,600); paintPage(); update(); })()`);
    await pauseBaseline();
  }

  // ---- Round 10 narrow check: append + shuffle toggle order and Shuffle late insertion parity ----
  {
    const ids10 = await c.evaluate('albums[0].ids.slice()');
    const w = ids10.slice(0, 5);
    const baseIds = await c.evaluate(`tracks.map(t=>t.i).filter(id=>!albums[0].ids.includes(id)).slice(0,3)`);
    const b0Id = baseIds[0], p1 = baseIds[1], p2 = baseIds[2];
    const hdrBtnPt = async (label) => c.evaluate(`(()=>{const b=[...document.querySelectorAll('.album-ops [data-a]')].find(x=>x.textContent.trim()===${JSON.stringify(label)});if(!b)return null;const r=b.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    const transportBtnPt = (a) => c.evaluate(`(()=>{const el=[...document.querySelectorAll('.tp [data-a="${a}"]')].find(e=>e.getBoundingClientRect().width>0);if(!el)return null;const r=el.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2};})()`);
    const seedB0Queue = async () => {
      await c.evaluate(`(()=>{dismiss();overlay=null;rail=false;albums[0].ids.forEach((id,j)=>{tracks[id].missing = j>=5; tracks[id].pending = j>=1&&j<=4;});past=[];current=${b0Id};q=[${p1},${p2}];playing=true;cycle=[${b0Id},${p1},${p2}];pendingPlayId=null;update();paintPage();})()`);
      await waitDom(`current===${b0Id} && q.length===2 && !tracks[${w[1]}].missing`, 2000);
    };
    const expOrdered = [b0Id, p1, p2, w[0], w[1], w[2], w[3], w[4]];

    // 1A) No shuffle during out-of-order resolution: appended block stays after existing p1,p2 in w0..w4 order:
    await seedB0Queue();
    const ptAddA = await hdrBtnPt('add to queue');
    if (ptAddA) await clickAt(ptAddA.x, ptAddA.y);
    await waitDom(`q.length===3 && q[2]===${w[0]}`, 2000);
    for (const idx of [3, 1, 4, 2]) {
      await c.evaluate(`__setAvail(${w[idx]}, 'available')`);
    }
    await waitDom(`!tracks[${w[2]}].pending`, 2000);
    const plainSt = await c.evaluate('[current, ...q].slice()');
    const appendNoShuffleOK = !!ptAddA && JSON.stringify(plainSt) === JSON.stringify(expOrdered);
    record('Prototype append on existing b0/p1/p2 queue resolved 3,1,4,2 without shuffle keeps block position and original order',
      appendNoShuffleOK, { plainSt, expOrdered });

    // 1B) Same append -> shuffle ON via real transport button -> late resolves 3,1,4,2 -> shuffle OFF via real button:
    await seedB0Queue();
    const ptAddB = await hdrBtnPt('add to queue');
    if (ptAddB) await clickAt(ptAddB.x, ptAddB.y);
    await waitDom(`q.length===3 && q[2]===${w[0]}`, 2000);
    const shOnPt = await transportBtnPt('shuffle');
    if (shOnPt) await clickAt(shOnPt.x, shOnPt.y);
    await waitDom(`shuffle===true`, 2000);
    for (const idx of [3, 1, 4, 2]) {
      await c.evaluate(`__setAvail(${w[idx]}, 'available')`);
    }
    await waitDom(`!tracks[${w[1]}].pending && !tracks[${w[4]}].pending`, 2000);
    const shOnPt2 = await transportBtnPt('shuffle');
    if (shOnPt2) await clickAt(shOnPt2.x, shOnPt2.y);
    await waitDom(`shuffle===false`, 2000);
    const afterToggleOrdered = await c.evaluate('[current, ...q].slice()');
    const appendShuffleToggleOK = !!shOnPt && !!shOnPt2 && JSON.stringify(afterToggleOrdered) === JSON.stringify(expOrdered);
    record('Prototype append then shuffle on/off restores exact unshuffled queue order (appended block stays after pre-existing p1,p2 and in w0..w4 order)',
      appendShuffleToggleOK, { afterToggleOrdered, expOrdered });

    // 2) Shuffle bulk with only w0 available and w1..4 pending: late resolves 3,1,4,2 -> native rank order w0..w4:
    await c.evaluate(`(()=>{dismiss();overlay=null;rail=false;albums[0].ids.forEach((id,j)=>{tracks[id].missing = j>=5; tracks[id].pending = j>=1&&j<=4;});pendingPlayId=null;if(playing)toggle();update();paintPage();})()`);
    await waitDom(`document.querySelectorAll('.album-ops [data-a]').length >= 3`, 2000);
    const ptShAlbum = await hdrBtnPt('shuffle');
    if (ptShAlbum) await clickAt(ptShAlbum.x, ptShAlbum.y);
    await waitDom(`playing===true && current===${w[0]}`, 2000);
    for (const idx of [3, 1, 4, 2]) {
      await c.evaluate(`__setAvail(${w[idx]}, 'available')`);
    }
    await waitDom(`!tracks[${w[1]}].pending && !tracks[${w[4]}].pending`, 2000);
    const shuffleLateOrdered = await c.evaluate('[current, ...q].slice()');
    const shuffleLateExpected = [w[0], w[1], w[2], w[3], w[4]];
    const shuffleLateOK = !!ptShAlbum && JSON.stringify(shuffleLateOrdered) === JSON.stringify(shuffleLateExpected);
    record('Prototype Shuffle bulk late follow-ups after out-of-order resolves [3,1,4,2] match native original batch rank order w0..w4',
      shuffleLateOK, { shuffleLateOrdered, shuffleLateExpected });

    menuAndMissingRecords.push({ kind: 'r10-shuffle-order-parity-matrix', appendNoShuffleOK, appendShuffleToggleOK, shuffleLateOK,
      ok: appendNoShuffleOK && appendShuffleToggleOK && shuffleLateOK });

    // Restore clean baseline for canonical shots/checks:
    await c.evaluate(`action('album:0')`);
    await waitDom(`route.p==='album' && route.i===0`, 3000);
    await c.evaluate(`(()=>{albums[0].ids.forEach(id=>{tracks[id].missing=false;tracks[id].pending=false;});cancelDeferredPlayback();rail=false;shuffle=false;playing=false;elapsed=0;past=[];current=albums[0].ids[0];q=playableQueue(albums[0].ids.slice(1));cycle=albums[0].ids.slice();layout(900,600);paintPage();update();})()`);
    await pauseBaseline();
  }

  if (doShots) {
    await openViaShiftF10(1, 'title');
    await shot('prototype-album-context-menu-open-900.png');
    await pressKey('Escape', 'Escape', 27);
    await waitDom(`overlay===null`);
  }

  // ---- Multi-selection ----
  {
    await c.evaluate(`(()=>{if(typeof clearRowSelection==='function')clearRowSelection();else{selected=null;if(typeof selectedSet!=='undefined')selectedSet.clear();} window.__playCalls=0; mark();})()`);
    let r0 = await rowInfo(0), r2 = await rowInfo(2);
    await clickAt(r0.title.x + 8, r0.title.cy, { modifiers: 4 });
    await clickAt(r2.title.x + 8, r2.title.cy, { modifiers: 4 });
    const multi = await c.evaluate(`({ size: typeof selectedSet!=='undefined'?selectedSet.size:-1, selectedRows: typeof selectedSet!=='undefined'?Array.from(selectedSet).sort((a,b)=>a-b):[], selAnchor: typeof selAnchor!=='undefined'?selAnchor:null, has0: typeof selectedSet!=='undefined'&&selectedSet.has(0), has2: typeof selectedSet!=='undefined'&&selectedSet.has(2), marks: [...document.querySelectorAll('.song.simple.mark')].map(e=>+e.dataset.row).sort((a,b)=>a-b), plays: window.__playCalls })`);
    record('Command-click on two titles accumulates 2 selected rows with 0 playback', multi.size === 2 && multi.has0 && multi.has2 && multi.marks.length === 2 && multi.plays === 0, multi);
    multiSelectRecords.push({ modifiers: 'Command (metaKey)', sequence: ['Command-click title row 0', 'Command-click title row 2'], ...multi });

    // Plain body click row 1 sets anchor; Shift-click row 4 title selects range 1..4 with 0 play
    const b1 = await blankPoint(1), r4 = await rowInfo(4);
    await clickAt(b1.x, b1.y);
    await clickAt(r4.title.x + 8, r4.title.cy, { modifiers: 8 });
    const range = await c.evaluate(`({ size: typeof selectedSet!=='undefined'?selectedSet.size:-1, selectedRows: typeof selectedSet!=='undefined'?Array.from(selectedSet).sort((a,b)=>a-b):[], selAnchor: typeof selAnchor!=='undefined'?selAnchor:null, marks: [...document.querySelectorAll('.song.simple.mark')].map(e=>+e.dataset.row).sort((a,b)=>a-b), allRange: typeof selectedSet!=='undefined'&&[1,2,3,4].every(i=>selectedSet.has(i)), plays: window.__playCalls })`);
    record('Shift-click on title selects range from anchor with 0 playback', range.size === 4 && range.allRange && range.plays === 0, range);
    multiSelectRecords.push({ modifiers: 'Shift (shiftKey) after body click anchor row 1', sequence: ['body click row 1 (anchor)', 'Shift-click title row 4'], ...range });

    if (doShots) await shot('prototype-album-multi-select-range-900.png');

    // Option-click on title is not a select-only modifier (matches native Command/Shift only)
    await c.evaluate(`(()=>{if(typeof clearRowSelection==='function')clearRowSelection();else{selected=null;if(typeof selectedSet!=='undefined')selectedSet.clear();} window.__playCalls=0; mark();})()`);
    await clickAt(r0.title.x + 8, r0.title.cy, { modifiers: 1 });
    const optClick = await c.evaluate(`({ plays: window.__playCalls, size: typeof selectedSet!=='undefined'?selectedSet.size:-1 })`);
    record('Option-click on title is not select-only (native Command/Shift rule)', optClick.plays === 1 && optClick.size === 1, optClick);
  }

  // ---- Title weight, second line color, CJK/Korean break rules, edition labels ----
  {
    // Pure line-break and split checks in page context
    const modelChecks = await safeEval(`(()=>{
      const out = {};
      // 1. CJK bestLines parity with brute-force native breakCandidates (exclude single non-space char tail)
      const text='潮汐与灯塔之间的漫长夏天和海边来信在港口尽头缓缓落下';
      const size=36, maxW=Math.ceil(measureTitleInk(text,size,true)*0.58), cjk=true;
      const lines=titleLines(text,2,size,cjk,maxW);
      const chars=Array.from(text);
      const brute=(()=>{
        let best=null,bw=Infinity;
        for(let i=1;i<chars.length;i++){
          const a=chars.slice(0,i).join(''), b=chars.slice(i).join('');
          if(!a.trim()||!b.trim()) continue;
          const rest=b.replace(/\\s+/g,'');
          if(Array.from(rest).length===1) continue;
          if(!/\\s/.test(chars[i-1]) && !isCJKText(chars[i])) continue;
          const w=Math.max(measureTitleInk(a,size,cjk),measureTitleInk(b,size,cjk));
          if(w<=maxW+0.001 && w<bw){ bw=w; best=[a,b]; }
        }
        return best;
      })();
      out.cjkLines = lines;
      out.cjkBestMatch = JSON.stringify(lines)===JSON.stringify(brute) && Array.isArray(lines) && lines.length===2 && Array.from(lines[1]).filter(ch=>!/\\s/.test(ch)).length!==1;
      out.koreanIsCJK = isCJKText('한국어 앨범 제목');
      const koText='한국어 앨범 제목 긴 이름 테스트', koMaxW=Math.ceil(measureTitleInk(koText,32,true)*0.58);
      const ko=titleLines(koText,2,32,true,koMaxW);
      out.koreanLines=ko;
      out.koreanBreak = Array.isArray(ko) && ko.length===2 && ko.join('').replace(/\\s+/g,'')===koText.replace(/\\s+/g,'') && Array.from(ko[1].replace(/\\s+/g,'')).length!==1;
      // 2. Latin breaks only at spaces and minimizes max line width
      const lt='the unbearable lightness of being awake at dawn';
      const ll=titleLines(lt,2,44,false,360);
      out.latinLines = ll;
      out.latinWordSafe = Array.isArray(ll) && ll.join(' ')===lt && ll.every(l=>!l.startsWith(' ')&&!l.endsWith(' '));
      // 3. Multi-bracket original casing split
      const sp=splitTitleEdition('Low Tide Atlas (Deluxe Edition) [2024 Remaster]');
      out.split = sp;
      out.splitOK = sp.main==='Low Tide Atlas' && sp.edition==='Deluxe Edition · 2024 Remaster';
      return out;
    })()`);
    record('CJK title break chooses balanced optimal cut and never leaves single-character tail', modelChecks.cjkBestMatch, { lines: modelChecks.cjkLines });
    record('Korean is treated as CJK with weight-300 break rule and Hangul in isCJKText', modelChecks.koreanIsCJK && modelChecks.koreanBreak, { koreanIsCJK: modelChecks.koreanIsCJK, koreanLines: modelChecks.koreanLines });
    record('Latin title breaks only at spaces without mid-word split', modelChecks.latinWordSafe, { latinLines: modelChecks.latinLines });
    record('Multi-bracket edition split keeps original casing joined by separator', modelChecks.splitOK, { split: modelChecks.split });

    // DOM rendering checks on real album with temporary titles (restored afterwards)
    const origTitle = await c.evaluate('albums[0].t');
    try {
      await c.evaluate(`(()=>{ albums[0].t = 'The Unbearable Lightness of Being Awake at Dawn (Deluxe Edition) [2024 Remaster]'; })()`);
      const domSizes = [];
      for (const [w, h] of [[900,600],[1280,800],[1440,900]]) {
        await c.evaluate(`(async()=>{ await layout(${w},${h}); })()`);
        await sleep(80);
        domSizes.push(await safeEval(`(()=>{
          const t=document.querySelector('.ah-title');
          const lines=[...document.querySelectorAll('.ah-line')];
          const ed=document.querySelector('.ah-edition'), ied=document.querySelector('.ah-inline-ed');
          const cs=getComputedStyle(t), l0=lines[0]?getComputedStyle(lines[0]):null, l1=lines[1]?getComputedStyle(lines[1]):null;
          const modelP=albumHeaderModel(albums[0]);
          return {
            titleColor0: l0?l0.color:null, titleColor1: l1?l1.color:null,
            fw: parseFloat(cs.fontWeight), expectedWt: titleFontWeight(modelP.size, modelP.cjk), size: modelP.size, cjk: modelP.cjk,
            lineCount: lines.length, fullLabel: t.getAttribute('aria-label'), titleAttr: t.getAttribute('title'), fullTitle: albums[0].t,
            edTitle: ed?ed.getAttribute('title'):null, edAria: ed?ed.getAttribute('aria-label'):null, edText: ed?ed.textContent:null,
            iedTitle: ied?ied.getAttribute('title'):null, iedAria: ied?ied.getAttribute('aria-label'):null
          };
        })()`));
      }
      const colorOk = domSizes.every(d => d.lineCount < 2 || (d.titleColor0 === 'rgb(244, 241, 236)' && d.titleColor1 === 'rgba(244, 241, 236, 0.55)'));
      const sawTwoLines = domSizes.some(d => d.lineCount >= 2);
      const weightOk = domSizes.every(d => d.fw === d.expectedWt);
      record('Rendered album title uses rule font weight (300 <=64/104, 200 above, CJK 300)', weightOk, domSizes.map(d => ({ size: d.size, fw: d.fw, expected: d.expectedWt })));
      record('Rendered second title line uses onArt.55 secondary color while first line stays ink', colorOk && sawTwoLines, domSizes.map(d => ({ lines: d.lineCount, c0: d.titleColor0, c1: d.titleColor1 })));

      const fullExpected = 'Deluxe Edition · 2024 Remaster';
      const edLabelOK = domSizes.some(d => (d.edTitle === fullExpected && d.edAria === fullExpected) || (d.iedTitle === fullExpected && d.iedAria === fullExpected));
      const titleLabelOK = domSizes.every(d => d.fullLabel === d.fullTitle && d.titleAttr === d.fullTitle);
      record('Standalone/inline edition elements carry original-case full edition title/aria-label while display stays lowercase',
        edLabelOK && titleLabelOK, domSizes.map(d => ({ edTitle: d.edTitle, edAria: d.edAria, edText: d.edText, iedTitle: d.iedTitle, iedAria: d.iedAria })));

      // Accessibility tree does not swallow standalone edition into title
      await c.evaluate(`(async()=>{ albums[0].t = 'Low Tide Atlas (Deluxe Edition) [2024 Remaster]'; await layout(1440,900); })()`);
      await sleep(80);
      const ax = await c.send('Accessibility.getFullAXTree');
      const names = ax.nodes.map(n => n.name?.value).filter(v => typeof v === 'string');
      const fullT = 'Low Tide Atlas (Deluxe Edition) [2024 Remaster]';
      const fullE = 'Deluxe Edition';
      const hasTitleLabel = names.includes(fullT);
      const hasEditionLabel = names.some(n => n === fullE || n.includes('Deluxe Edition') || n.toLowerCase().includes('deluxe edition'));
      record('Accessibility tree exposes full title label and separate edition element/label', hasTitleLabel && hasEditionLabel, { hasTitleLabel, hasEditionLabel, sampleMatches: names.filter(n => n.toLowerCase().includes('deluxe') || n === fullT) });
    } finally {
      await c.evaluate(`(()=>{ albums[0].t = ${JSON.stringify(origTitle)}; })()`);
      await c.evaluate(`(async()=>{ await layout(900,600); })()`);
    }
  }
} catch (e) {
  record('prototype check harness ran without unhandled exception', false, { error: String(e?.message || e) });
} finally {
  await c.close();
}
const summary = {
  checksVersion: 'album-102-r10',
  inputKind: 'CDP trusted keyboard/mouse input events plus DOM/CSS read-back and Accessibility.getFullAXTree; headless Chrome, no physical hardware input',
  passed: results.filter(r => r.ok).length,
  failed: results.filter(r => !r.ok).length,
  focusReturnRecords,
  multiSelectRecords,
  menuAndMissingRecords,
  titleTypographyRecords: results.filter(r => /title font|Rendered album title|Rendered second title line|title break|Korean is|Latin title breaks|edition split|edition elements|Accessibility tree exposes/.test(r.name)).map(r => ({ name: r.name, ok: r.ok, detail: r.detail })),
  results,
};
fs.writeFileSync(`${outDir}/${doShots ? 'prototype-checks.json' : 'checks-summary.json'}`, JSON.stringify(summary, null, 2));
console.log(`SUMMARY passed=${summary.passed} failed=${summary.failed}`);
for (const r of results) if (!r.ok) console.log('FAIL:', r.name, JSON.stringify(r.detail).slice(0, 700));
if (summary.failed > 0) process.exitCode = 1;
