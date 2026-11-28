// Automated self-test of the browser probe in headless Chromium (Playwright).
// Verifies: the probe completes, core capabilities are PASS in a modern Chromium,
// no external network request is made, and the report endpoint works.
// Usage: node tests/browser_probe/run_headless.mjs
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright'); // CJS resolution: works with global installs
import fs from 'node:fs';
import path from 'node:path';
import { startServer } from './dev_server.mjs';

const port = 8799;
const server = await startServer(port);
const base = `http://127.0.0.1:${port}/`;
const browser = await chromium.launch();
const failures = [];
try {
  const ctx = await browser.newContext();
  await ctx.grantPermissions(['notifications'], { origin: base.replace(/\/$/, '') });
  const page = await ctx.newPage();
  const external = [];
  page.on('request', (r) => { if (!r.url().startsWith(base) && !r.url().startsWith(`ws://127.0.0.1:${port}`)) external.push(r.url()); });
  const pageErrors = [];
  page.on('pageerror', (e) => pageErrors.push(e.message));

  await page.goto(base);
  await page.waitForFunction(() => window.__xrProbeDone === true, null, { timeout: 30000 });
  const rep = await page.evaluate(() => window.__xrProbe.report());
  const by = Object.fromEntries(rep.results.map((r) => [r.check, r]));

  const mustPass = [
    'Secure Context', 'ES2020 optional chaining / nullish', 'WebAssembly', 'WebSocket (Echo)', 'localStorage',
    'IndexedDB (write/read/delete)', 'Cache API', 'Service Worker (register + message)', 'Notification API',
    'RTCPeerConnection', 'Loopback DataChannel (DTLS)', 'MediaRecorder (Aufnahme)', 'getUserMedia'
  ];
  for (const c of mustPass) {
    if (!by[c]) failures.push(`missing result: ${c}`);
    else if (by[c].status !== 'PASS') failures.push(`${c}: ${by[c].status} ${by[c].detail}`);
  }
  if (external.length) failures.push(`external requests: ${external.join(', ')}`);
  if (pageErrors.length) failures.push(`page errors: ${pageErrors.join(' | ')}`);

  // Report endpoint round trip
  const before = fs.existsSync('logs') ? fs.readdirSync('logs').length : 0;
  const status = await page.evaluate(async () => (await fetch('report', { method: 'POST', body: JSON.stringify(window.__xrProbe.report()) })).status);
  if (status !== 204) failures.push(`report endpoint HTTP ${status}`);
  const logs = path.resolve('logs');
  const newest = fs.readdirSync(logs).filter((f) => f.startsWith('browser_probe_')).sort().pop();
  if (!newest || fs.readdirSync(logs).length <= before) failures.push('report file not written');
  else fs.unlinkSync(path.join(logs, newest));

  // Notification click path with granted permission
  await page.click('#btnNotify');
  await page.waitForFunction(() => window.__xrProbe.report().results.some((r) => r.check === 'Testbenachrichtigung' && r.status !== 'PENDING'), null, { timeout: 5000 });
  const n = (await page.evaluate(() => window.__xrProbe.report())).results.find((r) => r.check === 'Testbenachrichtigung');
  if (n.status !== 'PASS') failures.push(`Testbenachrichtigung: ${n.status} ${n.detail}`);

  const counts = rep.results.reduce((a, r) => ((a[r.status] = (a[r.status] || 0) + 1), a), {});
  console.log(`Probe finished: ${rep.results.length} checks`, counts);
  console.log(`UA: ${rep.userAgent}`);
} finally {
  await browser.close();
  server.close();
}
if (failures.length) { console.error('FAIL\n - ' + failures.join('\n - ')); process.exit(1); }
console.log('PASS');
