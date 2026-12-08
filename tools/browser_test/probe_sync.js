// 同期の確認: (1) save したカートが、自動でサーバー送信(saveCart)に載るか (2) サーバーのカートを、起動後に dir / load / run で使えるか
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
async function cmd(page, text) { await page.keyboard.type(text, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); }
(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const base = `http://127.0.0.1:${port}/index.html`;
  let page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(base); await page.evaluate(() => window.retro.open({ mode: 'dev', carts: [] })); await sleep(5000);
  // 簡単なゲームを作る: new → edit でコードを書くのは大変なので、FS に直接 Lua カートのコードを書いた cart を作る代わりに、
  // new lua → save game1 → 自動で送信されるか
  await cmd(page, 'new lua'); await cmd(page, 'save game1'); await sleep(2500);
  const posts = await page.evaluate(() => window.__posts.filter(p => p.name !== 'log').map(p => ({ n: p.name, file: p.body && p.body.name, size: p.body && p.body.size, carts: p.body && p.body.carts })));
  console.log('posts:', JSON.stringify(posts));
  const saved = await page.evaluate(() => (window.__posts.filter(p => p.name === 'saveCart').pop() || {}).body);
  await page.close();
  if (!saved) { console.log('自動送信されませんでした'); await browser.close(); server.close(); return; }
  fs.writeFileSync(path.join(out, 'cart_game1.tic'), Buffer.from(saved.data, 'base64'));

  // 別ページ(=別のセッション): サーバーが持つカートとして渡して、dir → load → run
  page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  await page.goto(base); await page.evaluate(c => window.retro.open({ mode: 'dev', carts: [c] }), saved); await sleep(5000);
  await cmd(page, 'dir'); await cmd(page, 'load game1'); await cmd(page, 'run'); await sleep(1500);
  const l2 = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-10));
  console.log('log tail:', JSON.stringify(l2));
  console.log('ready:', JSON.stringify(await page.evaluate(() => (window.__posts.find(p => p.name === 'ready') || {}).body)));
  await page.screenshot({ path: path.join(out, 'probe_sync2.png') });
  await browser.close(); server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
