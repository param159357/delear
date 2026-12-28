// Bundles the viewer into a single HTML file that works offline in the app.
import { build } from 'esbuild';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

const out = await build({ entryPoints: ['src/main.js'], bundle: true, minify: true, format: 'iife', target: 'chrome90', write: false, legalComments: 'none' });
const js = out.outputFiles[0].text.replaceAll('</script', '<\\/script');
const page = await readFile('src/index.html', 'utf8');
await mkdir('../assets/engine', { recursive: true });
await writeFile('../assets/engine/index.html', page.replace('/*BUNDLE*/', () => js));
console.log(`assets/engine/index.html ${(js.length / 1024).toFixed(0)} KB`);
