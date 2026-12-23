// Captures the background of the portfolio hero in Chrome (the orange orb
// behind its ribbed glass) with the photo and all the text taken out.
//
//   node tool/hero/render.mjs <out dir> <name> <css w> <css h> <scale> [url]
//
// Writes <name>_bg.png at css size times scale. Given a local .html file as
// the url instead, it captures that page as is, on transparent, to
// <name>_overlay.png. The glass is drawn by WebGL,
// so Chrome runs with SwiftShader rather than without graphics.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [out, name, w, h, scale, url = 'https://hamza-ali-portfolio-xi.vercel.app/'] = process.argv.slice(2);
const W = +w, H = +h, DSF = +scale;
const CHROME = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const profile = mkdtempSync(join(tmpdir(), 'hero-'));
const port = 9300 + Math.floor(Math.random() * 600);
const chrome = spawn(CHROME, [
  '--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
  '--hide-scrollbars', '--enable-unsafe-swiftshader', '--no-first-run', 'about:blank',
], { stdio: 'ignore' });

try {
  let page;
  for (let i = 0; i < 60 && !page; i++) {
    await sleep(150);
    try {
      page = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find((t) => t.type === 'page');
    } catch {}
  }
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((r) => ws.addEventListener('open', r, { once: true }));
  let id = 0;
  const waiting = new Map();
  ws.addEventListener('message', (e) => {
    const m = JSON.parse(e.data);
    if (m.id && waiting.has(m.id)) {
      waiting.get(m.id)(m);
      waiting.delete(m.id);
    }
  });
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    const n = ++id;
    waiting.set(n, (m) => (m.error ? reject(new Error(`${method}: ${m.error.message}`)) : resolve(m.result)));
    ws.send(JSON.stringify({ id: n, method, params }));
  });
  const run = async (expression) =>
    (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result.value;

  const mobile = W < 1000;
  await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: DSF, mobile });
  if (mobile) await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
  await send('Page.enable');
  await send('Page.navigate', { url });
  await sleep(url.endsWith('.html') ? 800 : 3500);
  await run('document.fonts.ready.then(() => true)');

  if (url.endsWith('.html')) {
    await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
    await sleep(300);
    const { data } = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(out, `${name}_overlay.png`), Buffer.from(data, 'base64'));
    ws.close();
  } else {
  // Only the stage stays: the orb and its glass.
  await run(`(() => {
    const s = document.createElement('style');
    s.textContent = '.hero .me,.hero .title,.hero .head,.hero .pitch,.dock{visibility:hidden!important}' +
      '*{transition:none!important}';
    document.head.append(s);
    scrollTo(0, 0);
    return true;
  })()`);
  await sleep(800);
  const { data } = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
  writeFileSync(join(out, `${name}_bg.png`), Buffer.from(data, 'base64'));
  ws.close();
  }
} finally {
  chrome.kill();
  await sleep(300);
  rmSync(profile, { recursive: true, force: true });
}
