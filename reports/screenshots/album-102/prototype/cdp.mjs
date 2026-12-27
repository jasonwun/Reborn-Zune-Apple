import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export async function launchChrome() {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'rz-flow-proto-'));
  const bin = process.env.CHROME_BIN || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
  const proc = spawn(bin, [
    '--headless=new', '--remote-debugging-port=0',
    `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check',
    '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
    '--window-size=1600,1300', 'about:blank',
  ], { stdio: ['ignore', 'pipe', 'pipe'] });
  let wsUrl = null;
  const portFile = path.join(profile, 'DevToolsActivePort');
  for (let i = 0; i < 100; i++) {
    await new Promise(r => setTimeout(r, 100));
    try {
      if (!fs.existsSync(portFile)) continue;
      const port = fs.readFileSync(portFile, 'utf8').split(/\r?\n/)[0].trim();
      if (!port) continue;
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      const page = list.find(t => t.type === 'page');
      if (page?.webSocketDebuggerUrl) { wsUrl = page.webSocketDebuggerUrl; break; }
    } catch {}
  }
  if (!wsUrl) {
    proc.kill('SIGTERM');
    try { fs.rmSync(profile, { recursive: true, force: true }); } catch {}
    throw new Error('Chrome CDP endpoint never appeared');
  }
  const ws = new WebSocket(wsUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
  let id = 0;
  const pending = new Map();
  ws.onmessage = (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      const { res, rej } = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) rej(new Error(JSON.stringify(msg.error))); else res(msg.result);
    }
  };
  const send = (method, params = {}) => new Promise((res, rej) => {
    const mid = ++id;
    pending.set(mid, { res, rej });
    ws.send(JSON.stringify({ id: mid, method, params }));
  });
  await send('Page.enable');
  await send('Runtime.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 1600, height: 1300, deviceScaleFactor: 1, mobile: false });
  const evaluate = async (expression) => {
    const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails));
    return r.result.value;
  };
  const close = async () => {
    try { ws.close(); } catch {}
    proc.kill('SIGTERM');
    await new Promise(r => { proc.on('exit', r); setTimeout(r, 3000); });
    try { fs.rmSync(profile, { recursive: true, force: true }); } catch {}
  };
  return { send, evaluate, close, proc };
}
