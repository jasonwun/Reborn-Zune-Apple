import { launchChrome } from './cdp.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
// Usage: node check_proto.mjs <path to Flow-Prototype.html> [output dir] [shots]
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const targetPath = path.resolve(process.argv[2] || '../../../../../design/canvas/Flow-Prototype.html');
const outDir = path.resolve(process.argv[3] || __dirname);
const doShots = process.argv[4] === 'shots';
fs.mkdirSync(outDir, { recursive: true });

const c = await launchChrome(9351);
const results = [];
function record(name, ok, detail) { results.push({ name, ok: !!ok, detail }); }

async function rectOf(selOrExpr) {
  return await c.evaluate(`(()=>{const el=${selOrExpr};if(!el)return null;const r=el.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,cx:r.x+r.width/2,cy:r.y+r.height/2};})()`);
}
async function clickAt(x, y, { count = 1, modifiers = 0 } = {}) {
  const clickCount = count === 2 ? 1 : 1;
  await c.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y, modifiers });
  await c.send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1, modifiers });
  await c.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1, modifiers });
  if (count === 2) {
    await new Promise(r => setTimeout(r, 40));
    await c.send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 2, modifiers });
    await c.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 2, modifiers });
  }
  await new Promise(r => setTimeout(r, 90));
}
async function shot(name) {
  const winR = await c.evaluate(`(()=>{const r=document.getElementById('win').getBoundingClientRect();return {x:r.x,y:r.y,width:r.width,height:r.height};})()`);
  const res = await c.send('Page.captureScreenshot', { format: 'png', clip: { ...winR, scale: 1 } });
  fs.writeFileSync(`${outDir}/${name}`, Buffer.from(res.data, 'base64'));
}
async function pauseBaseline() {
  await c.evaluate(`(()=>{ if(playing){ toggle(); } selected=null; window.__playCalls=0; mark(); })()`);
  await new Promise(r => setTimeout(r, 120));
}

try {
  await c.send('Page.navigate', { url: 'file://' + targetPath });
  for (let i = 0; i < 60; i++) { await new Promise(r => setTimeout(r, 200)); try { if (await c.evaluate('!!window.ready')) break; } catch {} }
  await c.evaluate(`(async()=>{ await action('album:0'); await new Promise(r=>setTimeout(r,1100)); window.__playCalls=0; const origPlay=play; window.play=(...a)=>{window.__playCalls++;return origPlay(...a);}; })()`);

  const sizes = [[900,600],[1000,800],[1279,799],[1279,800],[1280,799],[1440,700],[1280,800],[1440,800]];
  const geomReport = [];
  for (const [w, h] of sizes) {
    await c.evaluate(`layout(${w}, ${h})`);
    await new Promise(r => setTimeout(r, 300));
    const m = await c.evaluate(`(()=>{
      const winEl=document.getElementById('win'), wr=winEl.getBoundingClientRect();
      const sc = wr.width / winEl.offsetWidth || 1;
      const W = el => { const r=el.getBoundingClientRect(); return { x:(r.x-wr.x)/sc, y:(r.y-wr.y)/sc, w:r.width/sc, h:r.height/sc, right:(r.right-wr.x)/sc, top:(r.top-wr.y)/sc }; };
      const rows=[...document.querySelectorAll('.song.simple')];
      const r0=rows[0], title=r0.querySelector('.title'), snum=r0.querySelector('.snum');
      const tcs=getComputedStyle(title), tr=W(title), bodyW=W(r0.querySelector('.bodycopy')).w;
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
    if (compact && (m.rowBottoms[4] > m.mpTop + 0.5 || Math.abs(m.rowBottoms[4] - (h - 72)) > 1.0)) issues.push(`compact 5th row bottom ${m.rowBottoms[4]} vs H-72=${h-72} (mpTop ${m.mpTop})`);
    geomReport.push({ size: `${w}x${h}`, ok: issues.length === 0, issues, measured: m });
    record(`layout ${w}x${h}`, issues.length === 0, issues.length ? issues : { rowHeights: m.rowHeights, titleFs: m.titleFs, titleLh: m.titleLh, titleW: m.titleW, snumHint: m.snumHint, firstRowTop: m.rowTops[0], ops: m.ops.map(o => [o.text, o.fs, o.h, Math.round(o.w*10)/10]), fifthBottom: m.rowBottoms[4], mpTop: m.mpTop });
    if (doShots && [[900,600],[1280,799],[1440,700],[1280,800]].some(([a,b])=>a===w&&b===h)) {
      await shot(`prototype-album-${w}x${h}.png`);
    }
  }

  // Reset to 900x600 for interaction tests at 56pt rows
  await c.evaluate(`layout(900, 600)`);
  await new Promise(r => setTimeout(r, 300));

  // Helper to get point on row N
  const rowInfo = async (idx) => c.evaluate(`(()=>{
    const row=document.querySelectorAll('.song.simple')[${idx}];
    const t=row.querySelector('.title'), s=row.querySelector('.snum'), o=row.querySelector('.rowAction');
    const f=e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,w:r.width,h:r.height,cx:r.x+r.width/2,cy:r.y+r.height/2};};
    return { row:f(row), title:f(t), snum:f(s), opt:f(o) };
  })()`);

  // 1. Number single click -> select only
  await pauseBaseline();
  let ri = await rowInfo(1);
  await clickAt(ri.snum.cx, ri.snum.cy);
  let st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing, mark:document.querySelectorAll('.song.simple')[1].classList.contains('mark')})`);
  record('snum single click selects only (0 play)', st.sel === 1 && st.plays === 0 && !st.playing && st.mark, st);

  // 2. Number double click -> plays once
  await pauseBaseline();
  await clickAt(ri.snum.cx, ri.snum.cy, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('snum double click plays exactly once', st.plays === 1 && st.playing, st);

  // 3. Title single click inside text -> plays once
  await pauseBaseline();
  await clickAt(ri.title.x + 6, ri.title.cy);
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('title single click inside text plays once', st.plays === 1 && st.playing, st);

  // 4. Right blank same y -> selects only, 0 play
  await pauseBaseline();
  const blankPt = await c.evaluate(`(()=>{const row=document.querySelectorAll('.song.simple')[2];const tr=row.querySelector('.title').getBoundingClientRect(),rr=row.getBoundingClientRect(),o=row.querySelector('.rowAction').getBoundingClientRect();const y=tr.top+tr.height/2;let x=null;for(let cx=Math.floor(tr.right+8);cx<o.left-8;cx+=4){const h=document.elementFromPoint(cx,y);if(h&&(h===row||h.closest('.bodycopy'))&&!h.closest('button')&&!h.closest('.title')){x=cx;break}}if(x===null)x=(tr.right+o.left)/2;const hitEl=document.elementFromPoint(x,y);return {x,y,hit:hitEl?hitEl.className||hitEl.tagName:null};})()`);
  await clickAt(blankPt.x, blankPt.y);
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('row right blank click selects only, 0 play', st.sel === 2 && st.plays === 0 && !st.playing, st);

  // 5. Title double click -> plays once (not twice)
  await pauseBaseline();
  await clickAt(ri.title.x + 8, ri.title.cy, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('title double click plays exactly once', st.plays === 1 && st.playing, st);

  // 6. Row body double click -> plays once
  await pauseBaseline();
  await clickAt(blankPt.x, blankPt.y, { count: 2 });
  st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing})`);
  record('row body double click plays exactly once', st.plays === 1, st);

  // 7. Command-click and Shift-click on title -> select only, 0 play
  for (const [label, mod] of [['meta', 4], ['shift', 8]]) {
    await pauseBaseline();
    await clickAt(ri.title.x + 8, ri.title.cy, { modifiers: mod });
    st = await c.evaluate(`({sel:selected, plays:window.__playCalls, playing, mark:document.querySelectorAll('.song.simple')[1].classList.contains('mark')})`);
    record(`modifier (${label}) click on title selects only, 0 play`, st.sel === 1 && st.plays === 0 && !st.playing && st.mark, st);
  }
  if (doShots) {
    // Leave a visible selection-only state screenshot after command-click on title while paused
    await shot('prototype-album-modifier-title-select-only.png');
  }
} finally {
  await c.close();
}
const summary = { passed: results.filter(r => r.ok).length, failed: results.filter(r => !r.ok).length, results, geometry: undefined };
fs.writeFileSync(`${outDir}/${doShots ? 'prototype-checks.json' : 'checks-summary.json'}`, JSON.stringify(summary, null, 2));
console.log(`SUMMARY passed=${summary.passed} failed=${summary.failed}`);
for (const r of results) if (!r.ok) console.log('FAIL:', r.name, JSON.stringify(r.detail).slice(0, 500));
