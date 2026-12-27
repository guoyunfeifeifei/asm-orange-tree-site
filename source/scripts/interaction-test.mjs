// Functional + visual-contract checks for the tree-only ORANGEA stage.
// Usage: npm test          (expects `npm run preview` on 127.0.0.1:4188, or BASE=...)
import { chromium } from 'playwright-core';

const base = process.env.BASE || 'http://127.0.0.1:4188/';
const exe = process.env.EDGE_PATH || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const args = ['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist', '--enable-webgl', '--disable-gpu-sandbox', '--hide-scrollbars', '--mute-audio', '--force-device-scale-factor=1'];
const browser = await chromium.launch({ executablePath: exe, headless: true, args });
const results = [];
const errors = [];
let failed = 0;
function check(name, ok, detail = '') {
  results.push({ name, ok, detail });
  if (!ok) failed++;
  console.log((ok ? 'PASS' : 'FAIL') + '  ' + name + (detail ? '  — ' + detail : ''));
}
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);

try {
  const ctx = await browser.newContext({ viewport: { width: 1600, height: 1000 }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text().slice(0, 300)); });
  page.on('pageerror', (e) => errors.push('PAGEERROR: ' + e.message));

  // --- live load: default page, no params (auto-rotate + wind on) ---
  await page.goto(base, { waitUntil: 'domcontentloaded', timeout: 90000 });
  await page.waitForFunction(() => window.__orangea && (window.__orangea.ready || window.__orangea.error), null, { timeout: 90000 });
  check('stage initialises without error', await page.evaluate(() => !window.__orangea.error && window.__orangea.ready === true), await page.evaluate(() => window.__orangea.error || 'ok'));

  // --- tree-only DOM: nothing rendered except the canvas ---
  const dom = await page.evaluate(() => ({
    text: (document.body.innerText || '').trim(),
    canvases: document.querySelectorAll('canvas').length,
    imgs: document.querySelectorAll('img,svg,video,button,a,h1,h2,p').length,
    canvasVisible: (() => { const c = document.getElementById('stage'); const r = c.getBoundingClientRect(); return r.width === window.innerWidth && r.height === window.innerHeight; })(),
  }));
  check('only the tree canvas is visible (no UI, no text, no other elements)', dom.text === '' && dom.canvases === 1 && dom.imgs === 0 && dom.canvasVisible, JSON.stringify(dom));

  // --- statistics from the assembly stream ---
  const st = await page.evaluate(() => window.__orangea.getStats());
  check('assembly statistics match the generated tree', st.branches === 1370 && st.leaves === 10542 && st.fruits === 83 && st.blossoms === 95 && st.buds === 116 && st.calyx === 83, JSON.stringify(st));
  check('geometry budget is the full-resolution tree', st.tris === 1033954 && st.verts === 716223 && st.bytes === 58246000, 'tris=' + st.tris + ' verts=' + st.verts + ' bytes=' + st.bytes);
  check('stream seed is reproducible (0x5EED2E55)', (st.seed >>> 0) === 0x5EED2E55, '0x' + (st.seed >>> 0).toString(16));
  check('wind and slow orbit are alive by default', st.wind === true && st.orbit === true, 'wind=' + st.wind + ' orbit=' + st.orbit);

  // --- tree-only chunk list: no grass, wildflowers, far orchard or ground extras ---
  const dbg = await page.evaluate(() => window.__orangea.debug());
  const ids = dbg.chunks.map((c) => c.id).join(',');
  check('stream contains only tree parts (wood, leaf, calyx, fruit, blossom, bud)', ids === 'WOOD,LEAF,CALX,FRUT,BLOS,BUDD', ids);

  // --- public controls ---
  await page.evaluate(() => { window.__orangea.setAutoRotate(false); window.__orangea.setWind(false); });
  await page.waitForTimeout(150);
  const st2 = await page.evaluate(() => window.__orangea.getStats());
  check('auto-rotate can be frozen', st2.orbit === false);
  check('wind can be calmed', st2.wind === false);

  // --- camera views & drag/wheel orbit ---
  await page.evaluate(() => window.__orangea.setView('hero', { instant: true }));
  const heroCam = await page.evaluate(() => window.__orangea.getCamera());
  await page.evaluate(() => window.__orangea.setView('fruit', { instant: true }));
  const fruitCam = await page.evaluate(() => window.__orangea.getCamera());
  const anchors = await page.evaluate(() => window.__orangea.getAnchors());
  check('fruit close-up reaches the assembly-chosen anchor', dist(fruitCam.pos, fruitCam.target) < 1.2 && dist(fruitCam.target, anchors.fruit) < 0.02, 'd=' + dist(fruitCam.pos, fruitCam.target).toFixed(2));
  await page.evaluate(() => window.__orangea.setView('blossom', { instant: true }));
  const blosCam = await page.evaluate(() => window.__orangea.getCamera());
  check('blossom close-up reaches the assembly-chosen anchor', dist(blosCam.pos, blosCam.target) < 0.8 && dist(blosCam.target, anchors.blossom) < 0.02, 'd=' + dist(blosCam.pos, blosCam.target).toFixed(2));
  await page.evaluate(() => window.__orangea.setView('hero', { instant: true }));
  await page.waitForTimeout(200);
  const beforeDrag = await page.evaluate(() => window.__orangea.getCamera());
  await page.mouse.move(800, 500);
  await page.mouse.down();
  await page.mouse.move(985, 490, { steps: 12 });
  await page.mouse.up();
  await page.waitForTimeout(650);
  const afterDrag = await page.evaluate(() => window.__orangea.getCamera());
  check('dragging orbits the camera around the tree', dist(beforeDrag.pos, afterDrag.pos) > 0.8, 'moved=' + dist(beforeDrag.pos, afterDrag.pos).toFixed(2));
  const beforeWheel = await page.evaluate(() => window.__orangea.getCamera());
  await page.mouse.move(800, 500);
  await page.mouse.wheel(0, -420);
  await page.waitForTimeout(650);
  const afterWheel = await page.evaluate(() => window.__orangea.getCamera());
  check('wheel zooms toward the tree', dist(afterWheel.pos, afterWheel.target) < dist(beforeWheel.pos, beforeWheel.target) - 0.1, 'd ' + dist(beforeWheel.pos, beforeWheel.target).toFixed(2) + ' → ' + dist(afterWheel.pos, afterWheel.target).toFixed(2));
  check('target stays the heart of the tree (no panning away)', dist(afterWheel.target, [0.06, 2.46, 0]) < 0.02);

  // --- portrait refit ---
  await page.setViewportSize({ width: 390, height: 844 });
  await page.waitForTimeout(400);
  await page.evaluate(() => window.__orangea.setView('hero', { instant: true }));
  const mob = await page.evaluate(() => ({ cam: window.__orangea.getCamera(), w: document.getElementById('stage').clientWidth, h: document.getElementById('stage').clientHeight }));
  check('portrait viewport refits the whole tree inside the frame', mob.w === 390 && mob.h === 844 && mob.cam.fov === 46 && dist(mob.cam.pos, mob.cam.target) > 12, JSON.stringify({ fov: mob.cam.fov, d: +dist(mob.cam.pos, mob.cam.target).toFixed(2) }));

  // --- rendered pixels: the frame is not blank and contains green foliage + orange fruit ---
  await page.setViewportSize({ width: 1600, height: 1000 });
  await page.waitForTimeout(300);
  await page.evaluate(() => window.__orangea.setView('hero', { instant: true }));
  await page.waitForTimeout(500);
  const png = await page.screenshot({ timeout: 90000 });
  const probe = await page.evaluate(async (b64) => {
    const img = new Image();
    img.src = 'data:image/png;base64,' + b64;
    await img.decode();
    const c = document.createElement('canvas'); c.width = 200; c.height = 125;
    const g = c.getContext('2d'); g.drawImage(img, 0, 0, 200, 125);
    const d = g.getImageData(0, 0, 200, 125).data;
    let green = 0, orange = 0, dark = 0, total = 200 * 125;
    for (let i = 0; i < d.length; i += 4) {
      const r = d[i], gg = d[i + 1], b = d[i + 2];
      if (gg > r * 1.08 && gg > b * 1.15 && gg > 60) green++;
      if (r > 150 && r > gg * 1.5 && b < 100) orange++;
      if (r < 80 && gg < 80 && b < 80) dark++;
    }
    return { green: green / total, orange: orange / total, dark: dark / total };
  }, png.toString('base64'));
  check('rendered frame shows foliage, oranges and shadow (not blank)', probe.green > 0.06 && probe.orange > 0.001 && probe.dark > 0.01, JSON.stringify(Object.fromEntries(Object.entries(probe).map(([k, v]) => [k, +(v * 100).toFixed(1) + '%']))));

  check('no console errors during the whole session', errors.length === 0, errors.slice(0, 3).join(' | '));
} finally {
  await browser.close();
}
const passed = results.filter((r) => r.ok).length;
console.log('\n' + passed + '/' + results.length + ' checks passed · ' + (failed ? failed + ' FAILED' : 'all good'));
if (failed) process.exitCode = 1;
