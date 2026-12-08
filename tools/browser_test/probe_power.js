// 電源スイッチ(携帯機の枠 / 作業端末の操作バー): 押すと、Lua に close を送り、ページを読み直して(ゲームを止めて)画面を閉じる。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }

(async () => {
  const data = fs.readFileSync(path.resolve(__dirname, '../../work/carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;

  for (const [label, opener, btn, lang] of [
    ['携帯機(遊ぶ)', () => window.retro.open({ mode: 'picker', cartridges: [{ cartId: 'r1', title: 'テスト', author: 'x', slot: 1 }] }), '#power-btn', 'ja'],
    ['携帯機(英語)', () => window.retro.open({ mode: 'picker', lang: 'en', cartridges: [] }), '#power-btn', 'en'],
    ['作業端末', () => window.retro.open({ mode: 'dev', project: { id: 1, name: 'x', file: 'f1.tic', data: 'AAAA', company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } } }), '#power-btn-dev', 'ja'],
  ]) {
    console.log('--- ' + label + ' ---');
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    await page.evaluateOnNewDocument(() => {
      window.GetParentResourceName = () => 'retro_console';
      const orig = window.fetch.bind(window);
      window.fetch = (url, o) => { if (String(url).endsWith('/close')) { sessionStorage.setItem('closed', '1'); return Promise.resolve(); } if (String(url).startsWith('https://retro_console/')) { return Promise.resolve(); } return orig(url, o); };
    });
    await page.goto(base);
    await page.evaluate(opener);
    await sleep(1500);
    const visible = await page.$eval(btn, e => { const r = e.getBoundingClientRect(); return r.width > 20 && r.height > 10 && !e.closest('[hidden]'); });
    const title = await page.$eval(btn, e => e.title);
    check('電源スイッチが見える', visible, title);
    check('title が言語どおり', lang === 'en' ? title === 'Power off (close)' : title.includes('電源を切る'), title);
    await Promise.all([page.waitForNavigation({ timeout: 15000 }), page.click(btn)]);
    const closed = await page.evaluate(() => sessionStorage.getItem('closed'));
    const rootHidden = await page.$eval('#root', e => e.hidden);
    check('押すと Lua に close を送り、ページを読み直す(初期状態 = 画面は閉じている)', closed === '1' && rootHidden, `closed=${closed} rootHidden=${rootHidden}`);
    await page.close();
  }

  try { await Promise.race([browser.close(), sleep(5000)]); } catch (e) {}
  server.close();
  console.log('\n失敗:', fails);
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
