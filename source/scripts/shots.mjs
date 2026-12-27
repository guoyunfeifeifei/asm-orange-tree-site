// Deterministic gallery capture for ORANGEA (tree-only stage).
// Usage: npm run shots            (expects `npm run preview` on 127.0.0.1:4188, or BASE=...)
// Output: screenshots/hero.png, canopy.png, fruit.png, blossom.png, mobile.png (+ hero-4k.png with SHOT_4K=1)
import { chromium } from 'playwright-core';
import fs from 'node:fs';
import path from 'node:path';

const base = process.env.BASE || 'http://127.0.0.1:4188/';
const outDir = process.env.OUTDIR || path.resolve(process.cwd(), 'screenshots');
fs.mkdirSync(outDir, { recursive: true });
const exe = process.env.EDGE_PATH || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const args = ['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist', '--enable-webgl', '--disable-gpu-sandbox', '--hide-scrollbars', '--mute-audio', '--force-device-scale-factor=1'];

const browser = await chromium.launch({ executablePath: exe, headless: true, args });
const logs = [];
function watch(page) {
  page.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') logs.push(m.type() + ': ' + m.text().slice(0, 400)); });
  page.on('pageerror', (e) => logs.push('PAGEERROR: ' + String(e.stack || e).slice(0, 800)));
  page.on('response', (r) => { if (r.status() >= 400) logs.push('HTTP ' + r.status() + ' ' + r.url()); });
}
const waitReady = (page) => page.waitForFunction(() => window.__orangea && (window.__orangea.ready || window.__orangea.error), null, { timeout: 90000 });
const t0 = Date.now();

try {
  // ---------- desktop ----------
  const desktop = await browser.newContext({ viewport: { width: 1600, height: 1000 }, deviceScaleFactor: 1 });
  const page = await desktop.newPage();
  watch(page);
  await page.goto(base + '?autorotate=0&freeze=1&t=1.4&dpr=1', { waitUntil: 'domcontentloaded', timeout: 90000 });
  await waitReady(page);
  const error = await page.evaluate(() => window.__orangea.error);
  if (error) throw new Error('Desktop init failed: ' + error);
  console.log('STATS', JSON.stringify(await page.evaluate(() => window.__orangea.getStats())));
  console.log('TIMINGS', JSON.stringify(await page.evaluate(() => window.__orangea.timings || null)));
  await page.waitForTimeout(900);
  for (const v of ['hero', 'canopy', 'fruit', 'blossom']) {
    await page.evaluate((v) => window.__orangea.setView(v, { instant: true }), v);
    await page.waitForTimeout(v === 'hero' || v === 'canopy' ? 500 : 800);
    await page.screenshot({ path: path.join(outDir, v + '.png'), timeout: 90000 });
    console.log('SHOT', v + '.png');
  }
  await desktop.close();

  // ---------- 4K hero (optional) ----------
  if (process.env.SHOT_4K === '1') {
    const hd = await browser.newContext({ viewport: { width: 2560, height: 1600 }, deviceScaleFactor: 1 });
    const hp = await hd.newPage();
    watch(hp);
    await hp.goto(base + '?autorotate=0&freeze=1&t=1.4&dpr=1', { waitUntil: 'domcontentloaded', timeout: 90000 });
    await waitReady(hp);
    await hp.waitForTimeout(1100);
    await hp.screenshot({ path: path.join(outDir, 'hero-4k.png'), timeout: 120000 });
    console.log('SHOT hero-4k.png');
    await hd.close();
  }

  // ---------- mobile ----------
  const mobile = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const mp = await mobile.newPage();
  watch(mp);
  await mp.goto(base + '?autorotate=0&freeze=1&t=1.4&dpr=2', { waitUntil: 'domcontentloaded', timeout: 90000 });
  await waitReady(mp);
  await mp.waitForTimeout(1100);
  await mp.screenshot({ path: path.join(outDir, 'mobile.png'), timeout: 90000 });
  console.log('SHOT mobile.png');
  await mobile.close();
} finally {
  await browser.close();
}
console.log('DONE in ' + Math.round((Date.now() - t0) / 1000) + 's · logs=' + logs.length);
if (logs.length) { console.log(JSON.stringify(logs.slice(0, 12), null, 2)); process.exitCode = 1; }
