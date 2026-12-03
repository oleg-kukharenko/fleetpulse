// A sequence of screenshots of one live page via the Chrome DevTools Protocol
// (Node's built-in WebSocket): portfolio and documentation shots.
//
//   node shots.mjs <cdp-port> <scenario.json> <out-dir>
//
// scenario: {url, width, height, scale, steps: [...]}; a step is one of
//   {wait: ms}                         pause
//   {click: selector}                  first match
//   {clickText: [selector, text]}      first match whose text contains text
//   {eval: expression}                 any page script (select a value, ...)
//   {shot: file}                       PNG into out-dir
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

const [port, scenarioPath, outDir] = process.argv.slice(2);
const sc = JSON.parse(await readFile(scenarioPath, 'utf8'));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json();
const ws = new WebSocket(version.webSocketDebuggerUrl);
await new Promise((r) => (ws.onopen = r));
let id = 0;
const pending = new Map();
ws.onmessage = (m) => {
  const msg = JSON.parse(m.data);
  if (msg.id && pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  }
};
const send = (method, params = {}, sessionId) =>
  new Promise((resolve) => {
    const n = ++id;
    pending.set(n, resolve);
    ws.send(JSON.stringify({ id: n, method, params, sessionId }));
  });

const { result: target } = await send('Target.createTarget', { url: 'about:blank' });
const { result: attached } = await send('Target.attachToTarget', { targetId: target.targetId, flatten: true });
const s = attached.sessionId;
await send('Page.enable', {}, s);
await send(
  'Emulation.setDeviceMetricsOverride',
  { width: sc.width, height: sc.height, deviceScaleFactor: sc.scale, mobile: false },
  s,
);
await send('Page.navigate', { url: sc.url }, s);
await mkdir(outDir, { recursive: true });

const run = async (expression) => {
  const r = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true }, s);
  return r.result?.result?.value;
};
let failed = 0;
for (const step of sc.steps) {
  if (step.wait) await sleep(step.wait);
  else if (step.click || step.clickText) {
    const [sel, text] = step.click ? [step.click, ''] : step.clickText;
    const ok = await run(`(() => {
      const el = [...document.querySelectorAll(${JSON.stringify(sel)})].find((e) => e.textContent.includes(${JSON.stringify(text)}));
      if (!el) return false; el.click(); return true; })()`);
    if (!ok) { console.error(`not found: ${sel} ${text}`); failed++; }
  } else if (step.eval) {
    const ok = await run(step.eval);
    if (ok === false) { console.error(`eval returned false: ${step.eval.slice(0, 60)}`); failed++; }
  } else if (step.shot) {
    const shot = await send('Page.captureScreenshot', { format: 'png' }, s);
    await writeFile(join(outDir, step.shot), Buffer.from(shot.result.data, 'base64'));
    console.log(`wrote ${step.shot}`);
  }
}
await send('Target.closeTarget', { targetId: target.targetId });
ws.close();
process.exit(failed ? 1 : 0);
