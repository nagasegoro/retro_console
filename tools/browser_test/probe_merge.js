// 分割 → 合成したカートが、元のカートと、TIC-80 で同じ画面になるか(静止画の palette_test.tic を、画素で比べる)
//   使い方: node probe_merge.js <カート名.tic>(work/carts と work/carts_merged の同名を比べる)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const name = process.argv[2] || 'palette_test.tic';
(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const shots = {};
  for (const dir of ['carts', 'carts_merged']) {
    const cart = fs.readFileSync(path.join(out, dir, name)).toString('base64');
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    await page.goto(`http://127.0.0.1:${port}/index.html`);
    await page.evaluate(() => window.retro.open({ mode: 'play' }));
    await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
    await sleep(5000);
    const el = await page.$('#canvas-play');
    shots[dir] = await el.screenshot({ path: path.join(out, `merge_${dir}_${name}.png`) });
    await page.close();
  }
  const same = Buffer.compare(shots.carts, shots.carts_merged) === 0;
  console.log(name + ': 元と合成後の画面は', same ? '完全に同じ(画素が一致)' : '違う!');
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(same ? 0 : 1);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
