// 作ったカートが TIC-80 で読めて動くか: サーバーのカートとして渡し、load → run → キー入力 → 画面とログを確認。
// 使い方: node check_cart.js <カート.tic> <カート名(拡張子なし)> [押すキー ...(例 z x)]
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function cmd(page, text) { await page.keyboard.type(text, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); }
(async () => {
  const [file, name, ...keys] = process.argv.slice(2);
  const data = fs.readFileSync(file).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate((d, n) => window.retro.open({ mode: 'dev', carts: [{ name: n + '.tic', data: d }] }), data, name); await sleep(5000);
  await cmd(page, 'load ' + name); await cmd(page, 'run'); await sleep(800);
  for (const k of keys) { await page.keyboard.down(k); await sleep(150); await page.keyboard.up(k); await sleep(400); }
  await sleep(500);
  console.log(JSON.stringify(await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-8))));
  await page.screenshot({ path: path.resolve(__dirname, '../../work/check_' + name + '.png') });
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
