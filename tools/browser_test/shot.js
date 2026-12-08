// 見た目の確認: web/ を 1920x1080 で開いて、TIC-80 が動いた状態のスクリーンショットを work/shot_<名前>.png に保存する。
// 使い方: node shot.js [カート.tic 名前] [幅 高さ]
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const [cartFile, name, w, h] = process.argv.slice(2);
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: +(w || 1920), height: +(h || 1080) });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  const carts = cartFile ? [{ name: name + '.tic', data: fs.readFileSync(cartFile).toString('base64') }] : [];
  await page.evaluate(c => window.retro.open({ mode: 'dev', carts: c }), carts); await sleep(5000);
  if (cartFile) { for (const t of ['load ' + name, 'run']) { await page.keyboard.type(t, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); } await sleep(800); }
  const out = path.resolve(__dirname, '../../work/shot_' + (name || 'console') + '_' + (w || 1920) + 'x' + (h || 1080) + '.png');
  await page.screenshot({ path: out }); console.log(out);
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
