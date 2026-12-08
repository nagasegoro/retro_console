// 「見ているだけ」「重い」「別のタブに隠れた」ときに、beat(生きています)の間隔がどうなるか。固まった(無限ループ)ときだけ止まるのが望ましい。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }

async function measure(browser, base, cartFile, seconds, hide) {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + cartFile)).toString('base64');
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  const times = [];
  await page.exposeFunction('onBeat', () => { times.push(Date.now()); });
  await page.evaluateOnNewDocument(() => {
    window.GetParentResourceName = () => 'retro_console';
    const orig = window.fetch.bind(window);
    window.fetch = (url, opts) => { if (String(url).endsWith('/beat')) { window.onBeat(); return Promise.resolve(); } if (String(url).startsWith('https://retro_console/')) { return Promise.resolve(); } return orig(url, opts); };
  });
  await page.goto(base);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  let other = null;
  if (hide) { await sleep(3000); other = await browser.newPage(); await other.bringToFront(); }
  const t0 = Date.now();
  await sleep(seconds * 1000);
  const mine = times.filter(t => t >= t0);
  let maxGap = 0;
  for (let i = 1; i < mine.length; i++) { maxGap = Math.max(maxGap, mine[i] - mine[i - 1]); }
  const gapStart = mine.length ? mine[0] - t0 : 99999, gapEnd = mine.length ? Date.now() - mine[mine.length - 1] : 99999;
  if (other) { await other.close(); }
  await page.close();
  return { n: mine.length, maxGap: Math.max(maxGap, gapStart, gapEnd) };
}

(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;
  let r = await measure(browser, base, 'idle.tic', 25, false);
  check('見ているだけ(入力なし 25 秒): beat が途切れない(最大の間隔 3 秒以内)', r.n >= 22 && r.maxGap < 3000, `${r.n} 回・最大の間隔 ${r.maxGap}ms`);
  r = await measure(browser, base, 'heavy.tic', 25, false);
  check('重いゲーム(1 コマ 300ms = 毎秒 3 コマ。かなり重い): beat の最大の間隔が、警告(6 秒)より十分短い(4 秒以内)', r.n >= 8 && r.maxGap < 4000, `${r.n} 回・最大の間隔 ${r.maxGap}ms`);
  r = await measure(browser, base, 'idle.tic', 20, true);
  check('別のタブに隠れて(非表示で)20 秒: beat が途切れない(最大の間隔 3 秒以内。Chromium の場合)', r.n >= 15 && r.maxGap < 3000, `${r.n} 回・最大の間隔 ${r.maxGap}ms`);
  try { await Promise.race([browser.close(), sleep(5000)]); } catch (e) {}
  server.close();
  console.log('\n失敗:', fails);
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
