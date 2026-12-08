// Lua のソースから TIC-80 のカートリッジ(.tic)を作る。ヘッドレス Edge の TIC-80 で `load xxx.lua` → `save 名前` を実行し、
// 自動同期(saveCart)で出てきたバイト列を work/carts/<名前>.tic に書く。
// 使い方: node make_cart.js <ソース .lua> <カート名(拡張子なし)>
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function cmd(page, text) { await page.keyboard.type(text, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); }
(async () => {
  const [src, name] = process.argv.slice(2);
  const code = fs.readFileSync(src);
  const { server, port } = await serve(path.resolve(process.env.WEBROOT || path.resolve(__dirname, '../../web')));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(() => window.retro.open({ mode: 'dev', carts: [] })); await sleep(5000);
  await page.evaluate((b64) => { const b = atob(b64); const u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); FS.writeFile('/com.nesbox.tic/TIC-80/src.lua', u); }, code.toString('base64'));
  await cmd(page, 'new lua'); await cmd(page, 'load src.lua'); await cmd(page, 'save ' + name); await sleep(2500);
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-14));
  console.log(JSON.stringify(logs));
  const saved = await page.evaluate(n => (window.__posts.filter(p => p.name === 'saveCart' && p.body.name === n + '.tic').pop() || {}).body, name);
  if (!saved) { console.log('作れませんでした'); } else {
    fs.writeFileSync(path.resolve(__dirname, '../../work/carts', name + '.tic'), Buffer.from(saved.data, 'base64')); console.log('作成:', name + '.tic', saved.size, 'bytes');
  }
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
