// 保存の確認: コンソールで new → save を打ち、Module.saveAs が呼ばれて Lua 送信(post)に載るかを確かめる。
// さらに、保存したカートリッジを、別のページ(新しい TIC-80)で arguments 経由で読み込めるかを確かめる。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
// TIC-80 はキーの状態を1フレームごとに見るので、押す・離すの間と、文字の間に時間を置く
async function cmd(page, text) { await page.keyboard.type(text, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); }

async function launch() {
  return puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
}

(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await launch();
  const base = `http://127.0.0.1:${port}/index.html`;

  // --- 1. 作って保存する ---
  let page = await browser.newPage();
  await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(base + '?dev');
  await sleep(5000);
  await cmd(page, 'new lua');
  await cmd(page, 'save foo'); await sleep(1000);
  const posts = await page.evaluate(() => window.__posts.filter(p => p.name !== 'log').map(p => ({ name: p.name, size: p.body && p.body.size, file: p.body && p.body.name, head: p.body && p.body.data && p.body.data.slice(0, 12) })));
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-12));
  console.log('posts:', JSON.stringify(posts)); console.log('log tail:', JSON.stringify(logs));
  await page.screenshot({ path: path.join(out, 'probe_save1.png') });
  const saved = await page.evaluate(() => (window.__posts.find(p => p.name === 'saveCart') || {}).body);
  await page.close();

  if (!saved) { console.log('saveCart が呼ばれませんでした'); await browser.close(); server.close(); return; }
  fs.writeFileSync(path.join(out, 'cart_foo.tic'), Buffer.from(saved.data, 'base64'));
  console.log('保存したカートリッジ:', saved.name, saved.size, 'bytes');

  // --- 2. 別ページで、保存したカートリッジを読み込む ---
  page = await browser.newPage();
  await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(base);
  await page.evaluate(b64 => window.retro.open({ cart: b64 }), saved.data);
  await sleep(5000);
  await page.screenshot({ path: path.join(out, 'probe_save2.png') });
  const l2 = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-8));
  console.log('load log tail:', JSON.stringify(l2));
  await browser.close(); server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
