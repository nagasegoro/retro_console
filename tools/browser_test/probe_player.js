// 「遊ぶ側」の確認: カートを引数(arguments)で渡して起動したとき、(1) コンソールを出さずにゲームが直接動くか
// (2) Esc を押すと何が起きるか(エディタ/コンソールに入れてしまうか) (3) キー入力はゲームに届くか
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  const logs = []; page.on('console', m => logs.push(m.text())); page.on('response', r => { if (r.status() >= 400) logs.push('HTTP ' + r.status() + ' ' + r.url()); });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate((b64, args) => {
    document.getElementById('root').hidden = false;
    const b = atob(b64), u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i);
    // 引数のカート名は、HTTP の URL として取りに行く(上の試験で 404 になった)。その通信を、メモリ上のカートに差し替える
    const blobUrl = URL.createObjectURL(new Blob([u], { type: 'application/octet-stream' }));
    const xo = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, url, ...r) { if (String(url).endsWith('cart.tic')) { console.log('PATCH xhr ' + url); url = blobUrl; } return xo.call(this, m, url, ...r); };
    const fo = window.fetch;
    window.fetch = function (url, ...r) { if (String(url).endsWith('cart.tic')) { console.log('PATCH fetch ' + url); url = blobUrl; } return fo.call(this, url, ...r); };
    window.Module = { canvas: document.getElementById('canvas'), arguments: args, print: t => console.log('PRINT ' + t) };
    const s = document.createElement('script'); s.src = 'tic80.js'; document.body.appendChild(s);
  }, cart, JSON.parse(process.argv[2] || '["cart.tic"]'));
  await sleep(6000);
  await page.screenshot({ path: path.resolve(__dirname, '../../work/player_1_start.png') });
  await page.keyboard.down('z'); await sleep(200); await page.keyboard.up('z'); await sleep(300);
  await page.screenshot({ path: path.resolve(__dirname, '../../work/player_2_key.png') });
  await page.keyboard.down('Escape'); await sleep(200); await page.keyboard.up('Escape'); await sleep(800);
  await page.screenshot({ path: path.resolve(__dirname, '../../work/player_3_esc.png') });
  // メニューの「CLOSE GAME」(上から3つ目)を選ぶ
  for (const k of ['ArrowDown', 'ArrowDown']) { await page.keyboard.down(k); await sleep(150); await page.keyboard.up(k); await sleep(300); }
  await page.keyboard.down('Enter'); await sleep(200); await page.keyboard.up('Enter'); await sleep(1500);
  await page.screenshot({ path: path.resolve(__dirname, '../../work/player_4_close.png') });
  // その状態で、キーを打ってコンソールとして使えるか
  await page.keyboard.type('help', { delay: 70 }); await sleep(200); await page.keyboard.down('Enter'); await sleep(200); await page.keyboard.up('Enter'); await sleep(1000);
  await page.screenshot({ path: path.resolve(__dirname, '../../work/player_5_after.png') });
  console.log(logs.filter(l => !/GL Driver|deprecated/.test(l)).slice(-12).join('\n'));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
