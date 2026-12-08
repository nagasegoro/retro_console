// 悪意のあるカートリッジ(無限ループ)と、NUI の「生きています」の知らせ(beat)の試験。
//  (1) ふつうに遊んでいる間は、beat が 1 秒ごとに届く (2) 無限ループのカートで、ページが固まる(これは TIC-80 の性質で、止められない)
//  (3) 固まったら、beat が止まる(= Lua 側の見張りが、操作を取り戻せる)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }

async function run(browser, base, cartFile) {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + cartFile)).toString('base64');
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  let beats = 0;
  await page.exposeFunction('onBeat', () => { beats++; });
  await page.evaluateOnNewDocument(() => {      // NUI の中のふりをする(GetParentResourceName があると、retro.js は beat を送る)
    window.GetParentResourceName = () => 'retro_console';
    const orig = window.fetch.bind(window);
    window.fetch = (url, opts) => { if (String(url).endsWith('/beat')) { window.onBeat(); return Promise.resolve(); } if (String(url).startsWith('https://retro_console/')) { return Promise.resolve(); } return orig(url, opts); };
  });
  await page.goto(base);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  await sleep(4500);
  const b1 = beats;
  await sleep(4000);
  const b2 = beats;
  let alive = false;
  try { alive = await Promise.race([page.evaluate(() => 1 + 1).then(() => true), sleep(6000).then(() => false)]); } catch (e) {}
  return { page, b1, b2, alive, beatsNow: () => beats };
}

(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;

  console.log('--- ふつうのカート ---');
  let r = await run(browser, base, 'sound_test.tic');
  check('beat が 1 秒ごとに届く(4 秒で 3 回以上)', r.b2 - r.b1 >= 3, `${r.b1} → ${r.b2}`);
  check('ページは応答する', r.alive);
  await r.page.close();

  console.log('--- 無限ループのカート ---');
  r = await run(browser, base, 'loop.tic');
  check('無限ループのカートで、ページが固まる(TIC-80 の性質。止められないので、Lua 側が操作を取り戻す)', !r.alive, 'alive=' + r.alive);
  const frozenAt = r.beatsNow();
  await sleep(5000);
  check('固まると、beat が止まる(5 秒間、増えない)', r.beatsNow() - frozenAt <= 1, `${frozenAt} → ${r.beatsNow()}`);

  try { await Promise.race([browser.close(), sleep(5000)]); } catch (e) {}
  server.close();
  console.log('\n失敗:', fails);
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
