// file:// の HTML を開き、body の実寸で PNG に撮る。playwright-core は $TUISHOT_CACHE/node_modules から解決する。
import { createRequire } from 'node:module';
import { existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
const cache = process.env.TUISHOT_CACHE || `${process.env.HOME}/.cache/tuishot`;
const require = createRequire(`${cache}/`);
const { chromium } = require('playwright-core');
const [html, png] = process.argv.slice(2);
if (!existsSync(chromium.executablePath())) {
  console.error(`[tuishot] chromium が無いので取得: ${chromium.executablePath()}`);
  execFileSync(process.execPath, [require.resolve('playwright-core/cli'), 'install', 'chromium'], { stdio: 'inherit' });
}
const b = await chromium.launch();
const p = await b.newPage({ deviceScaleFactor: Number(process.env.SCALE || 2) });
await p.goto('file://' + html);
await p.evaluate(() => document.fonts.ready);
await p.locator('body').screenshot({ path: png });
await b.close();
