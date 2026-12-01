// Screenshots and clicks on a page in real time via the Chrome DevTools
// Protocol (Node's built-in WebSocket): dashboard checks and demo-video frames.
//
//   node capture.mjs <cdp-port> <url> <out.png> [wait-ms] [click-selector] [after-click-ms]
const [port, url, out, wait = '8000', click, after = '4000'] = process.argv.slice(2);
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
await send('Page.navigate', { url }, s);
await sleep(Number(wait));
if (click) {
  const expr = `(() => { const el = document.querySelector(${JSON.stringify(click)}); if (!el) return false; el.click(); return true; })()`;
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true }, s);
  if (!r.result?.result?.value) console.error(`selector not found: ${click}`);
  await sleep(Number(after));
}
const shot = await send('Page.captureScreenshot', { format: 'png' }, s);
const { writeFile } = await import('node:fs/promises');
await writeFile(out, Buffer.from(shot.result.data, 'base64'));
await send('Target.closeTarget', { targetId: target.targetId });
ws.close();
console.log(`wrote ${out}`);
