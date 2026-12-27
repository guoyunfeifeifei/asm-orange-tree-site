// Pack the assembly-generated tree stream for static hosting:
//   tree.bin (58.2 MB) → gzip → tree.bin.gz.p1 / tree.bin.gz.p2 + tree.manifest.json
// Two ~10.7 MB parts stay below jsDelivr's 20 MB per-file limit and let any static
// CDN (GitHub Pages, jsDelivr, …) host the site without special MIME types.
// Runs automatically before `npm run dev` and `npm run build`.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const pub = path.join(process.cwd(), 'public');
const src = path.join(pub, 'tree.bin');
const manifestPath = path.join(pub, 'tree.manifest.json');
const partNames = ['tree.bin.gz.p1', 'tree.bin.gz.p2'];

if (!fs.existsSync(src)) {
  if (fs.existsSync(manifestPath) && partNames.every((n) => fs.existsSync(path.join(pub, n)))) {
    console.log('[pack] public/tree.manifest.json + parts already present');
    process.exit(0);
  }
  console.error('[pack] public/tree.bin is missing — run .\\build.ps1 first');
  process.exit(1);
}

const raw = fs.readFileSync(src);
const gz = zlib.gzipSync(raw, { level: 9 });
const half = Math.ceil(gz.length / 2);
const a = gz.subarray(0, half);
const b = gz.subarray(half);
fs.writeFileSync(path.join(pub, partNames[0]), a);
fs.writeFileSync(path.join(pub, partNames[1]), b);
const manifest = {
  format: 'ORANGEA1',
  encoding: 'gzip-parts',
  rawBytes: raw.length,
  gzBytes: gz.length,
  parts: [
    { file: partNames[0], bytes: a.length },
    { file: partNames[1], bytes: b.length },
  ],
};
fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
// remove legacy single-file outputs that would duplicate ~21 MB in the bundle
for (const stale of ['tree.bin.gz']) {
  const p = path.join(pub, stale);
  if (fs.existsSync(p)) fs.unlinkSync(p);
}
console.log('[pack] tree.bin ' + raw.length.toLocaleString('en-US') + ' B → gzip ' + gz.length.toLocaleString('en-US') + ' B → ' +
  partNames[0] + ' (' + a.length.toLocaleString('en-US') + ' B) + ' + partNames[1] + ' (' + b.length.toLocaleString('en-US') + ' B)');
