import { defineConfig } from 'vite';
import fs from 'node:fs';
import path from 'node:path';

// The site loads tree.bin.gz; the raw tree.bin stays outside the published bundle.
const dropRawTree = {
  name: 'orangEA-drop-raw-tree',
  closeBundle() {
    const raw = path.resolve(process.cwd(), 'dist', 'tree.bin');
    if (fs.existsSync(raw)) fs.unlinkSync(raw);
  },
};

export default defineConfig({
  base: './',
  plugins: [dropRawTree],
  server: { host: '127.0.0.1', port: 5188, strictPort: true },
  preview: { host: '127.0.0.1', port: 4188, strictPort: true },
  build: { outDir: 'dist', assetsInlineLimit: 0, chunkSizeWarningLimit: 6000 },
});
