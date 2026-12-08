// 遊ぶ側の起動直後の画面を、短い間隔で連続撮影する(起動時に、TIC-80 の文字・ロゴが出ていないかを確かめる)
//   使い方: node probe_boot.js <タグ> [撮影の間隔ms=120] [撮影の枚数=30]   → work/boot_<タグ>_NN.png と、時刻つきの log
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const tag = process.argv[2] || 'base', gap = +(process.argv[3] || 120), n = +(process.argv[4] || 30);
(async () => {
  const cart = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  const t0 = Date.now();
  await page.evaluate(c => { window.__t0 = performance.now(); window.retro.startPlay({ cart: c }); }, cart);
  for (let i = 0; i < n; i++) {
    await page.screenshot({ path: path.join(out, `boot_${tag}_${String(i).padStart(2, '0')}.png`) });
    await sleep(gap);
  }
  console.log('撮影', n, '枚 / 経過', Date.now() - t0, 'ms');
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log' || p.name === 'ready').map(p => (p.body.text || JSON.stringify(p.body).slice(0, 80))));
  console.log('log:', JSON.stringify(logs));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
