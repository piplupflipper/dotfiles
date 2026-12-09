// 公開する報告 HTML を headless Chromium で開き、幅 1280 と 390、ライトとダークの 4 通りで表示を確かめる
// 実行: node render_check.mjs <report.html> [<shots のディレクトリ>]
//   PLAYWRIGHT_CORE に playwright-core の index.mjs、CHROME に chromium の実行ファイルを渡す（既定はこの host の配置）
// - body の横スクロールが無いか。overflow-x の容器の中にある要素は、容器の中でスクロールするので数えない
// - 図の SVG: text が viewBox からはみ出さないか、text を含む最小の rect（箱）からはみ出さないか、text どうしが重ならないか
// - 折りたたみ（details.fold）が既定で閉じているか。目次が幅 1280 で開き、幅 390 で閉じているか
// - 目次の先頭、中ほど、末尾のリンクを押すと見出しが上端の近くへ移動し、その項目がハイライトされるか。狭い幅では押した後に目次が閉じるか
// - スクロールだけでハイライトが変わるか（中ほどの h2 へ scrollIntoView する）
// - 幅 390 のライトで abbr をタップしてツールチップが出てビューポートに収まり、もう一度のタップで消えるか
// - pageerror が無いか
// - shots/ に全体と先頭のスクリーンショット（4 通り）と、幅 1280 の図ごとのスクリーンショットを保存する
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { homedir } from 'node:os';

const PW = process.env.PLAYWRIGHT_CORE ?? join(homedir(), '.cache/tuishot/node_modules/playwright-core/index.mjs');
const CHROME = process.env.CHROME ?? join(homedir(), '.cache/ms-playwright/chromium-1234/chrome-linux64/chrome');
const { chromium } = await import(PW);
const [file, shots = 'shots'] = process.argv.slice(2);
if (!file) { console.error('usage: node render_check.mjs <report.html> [shots]'); process.exit(2); }
const url = 'file://' + resolve(file);
mkdirSync(shots, { recursive: true });

const browser = await chromium.launch({ executablePath: CHROME, args: ['--disable-dev-shm-usage', '--no-sandbox'] });
let failed = false;
for (const [width, mobile] of [[1280, false], [390, true]]) {
  for (const scheme of ['light', 'dark']) {
    const ctx = await browser.newContext({ viewport: { width, height: 900 }, hasTouch: mobile, isMobile: mobile, colorScheme: scheme });
    const page = await ctx.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    await page.goto(url);
    const r = await page.evaluate(() => {
      const de = document.documentElement;
      window.scrollTo(10000, 0);
      const scrolledX = window.scrollX;
      window.scrollTo(0, 0);
      const vw = de.clientWidth;
      const insideScroller = (el) => {
        for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) {
          const ox = getComputedStyle(p).overflowX;
          if (ox === 'auto' || ox === 'scroll' || ox === 'hidden') return true;
        }
        return false;
      };
      const over = [];
      for (const el of document.querySelectorAll('body *')) {
        const b = el.getBoundingClientRect();
        if (b.width > 0 && b.right > vw + 1 && !insideScroller(el)) over.push({ tag: el.tagName, right: Math.round(b.right), text: (el.textContent || '').trim().slice(0, 40) });
      }
      const svgBad = [];
      document.querySelectorAll('figure svg').forEach((svg, i) => {
        const vb = svg.viewBox.baseVal;
        const rects = [...svg.querySelectorAll('rect')].map((rc) => rc.getBBox());
        const texts = [...svg.querySelectorAll('text')].map((t) => ({ t, b: t.getBBox() }));
        for (const { t, b } of texts) {
          const label = t.textContent.slice(0, 24);
          if (b.x < -0.5 || b.y < -0.5 || b.x + b.width > vb.width + 0.5 || b.y + b.height > vb.height + 0.5) svgBad.push([i + 1, 'viewBox', label]);
          const cx = b.x + 1, cy = b.y + b.height / 2;
          const owners = rects.filter((rc) => cx >= rc.x && cx <= rc.x + rc.width && cy >= rc.y && cy <= rc.y + rc.height);
          if (owners.length) {
            const rc = owners.reduce((a, c) => (a.width * a.height <= c.width * c.height ? a : c));
            if (b.x + b.width > rc.x + rc.width - 2 || b.y + b.height > rc.y + rc.height + 1 || b.y < rc.y - 1) svgBad.push([i + 1, 'box', label]);
          }
        }
        for (let a = 0; a < texts.length; a++) for (let c = a + 1; c < texts.length; c++) {
          const p = texts[a].b, q = texts[c].b;
          const ox = Math.min(p.x + p.width, q.x + q.width) - Math.max(p.x, q.x);
          const oy = Math.min(p.y + p.height, q.y + q.height) - Math.max(p.y, q.y);
          if (ox > 1 && oy > 2) svgBad.push([i + 1, 'overlap', texts[a].t.textContent.slice(0, 16), texts[c].t.textContent.slice(0, 16)]);
        }
      });
      const folds = [...document.querySelectorAll('details.fold')];
      const links = [...document.querySelectorAll('#toc a[href^="#"]')].map((a) => a.getAttribute('href').slice(1));
      const h2 = [...document.querySelectorAll('main h2[id]')].map((h) => h.id);
      return {
        scrolledX, overCount: over.length, over: over.slice(0, 8), svgBad,
        folds: folds.length, foldsClosed: folds.every((d) => !d.open), tocOpen: document.getElementById('toc').open,
        pick: [...new Set([links[0], links[Math.floor(links.length / 2)], links[links.length - 1]])],
        spyTarget: h2[Math.floor(h2.length / 2)],
        bg: getComputedStyle(document.body).backgroundColor, card: getComputedStyle(document.querySelector('.card')).backgroundColor,
      };
    });
    const tocChecks = [];
    for (const id of r.pick) {
      if (mobile) await page.locator('#toc > summary').click();
      await page.locator(`#toc a[href="#${id}"]`).click();
      await page.waitForTimeout(400);
      tocChecks.push(await page.evaluate((id) => {
        const h = document.getElementById(id);
        const a = document.querySelector(`#toc a[href="#${id}"]`);
        const atEnd = innerHeight + scrollY >= document.documentElement.scrollHeight - 2;
        return { id, top: Math.round(h.getBoundingClientRect().top), atEnd, on: a.classList.contains('on'), tocClosedAfter: !document.getElementById('toc').open };
      }, id));
    }
    await page.evaluate((id) => document.getElementById(id).scrollIntoView(), r.spyTarget);
    await page.waitForTimeout(300);
    const spy = await page.evaluate(() => document.querySelector('#toc a.on')?.getAttribute('href')?.slice(1));
    let tip = null;
    if (mobile && scheme === 'light' && (await page.locator('abbr').count()) > 0) {
      const ab = page.locator('abbr').first();
      await ab.scrollIntoViewIfNeeded();
      await ab.tap();
      tip = await page.evaluate(() => {
        const b = document.getElementById('tipbox'), rc = b.getBoundingClientRect();
        return { shown: b.classList.contains('on'), inView: rc.left >= 0 && rc.right <= innerWidth && rc.top >= 0 && rc.bottom <= innerHeight };
      });
      await ab.tap();
      tip.hiddenOnSecondTap = await page.evaluate(() => !document.getElementById('tipbox').classList.contains('on'));
    }
    // ページの末尾にある見出しは上端まで来ないので、末尾に達していれば位置を問わない
    const maxTop = mobile ? 90 : 40;
    const tocOk = tocChecks.every((c) => c.on && (c.atEnd || (c.top >= 0 && c.top <= maxTop)) && (!mobile || c.tocClosedAfter));
    const ok = r.scrolledX === 0 && r.overCount === 0 && errors.length === 0 && r.svgBad.length === 0 && r.foldsClosed
      && r.tocOpen === !mobile && tocOk && spy === r.spyTarget && r.bg !== r.card && (!tip || (tip.shown && tip.inView && tip.hiddenOnSecondTap));
    if (!ok) failed = true;
    console.log(JSON.stringify({ width, scheme, ...r, tocChecks, spy, tip, errors, ok }));
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.waitForTimeout(200);
    await page.screenshot({ path: `${shots}/full-${width}-${scheme}.png`, fullPage: true });
    await page.screenshot({ path: `${shots}/top-${width}-${scheme}.png` });
    if (!mobile) {
      const figs = page.locator('figure.fig');
      for (let i = 0; i < (await figs.count()); i++) await figs.nth(i).screenshot({ path: `${shots}/fig${i + 1}-${scheme}.png` });
    }
    await ctx.close();
  }
}
await browser.close();
process.exit(failed ? 1 : 0);
