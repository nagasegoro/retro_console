// 新しい2つのモードの確認: (1) 遊ぶ側: カートリッジ選択 → ゲームが直接起動 → キーが届く → Esc で自前のメニュー →
//   許可外のキー(コンソール用の文字)が TIC-80 に届かない (2) 開発側: 書き込みの入力欄
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
async function tap(page, k, ms = 150) { await page.keyboard.down(k); await sleep(ms); await page.keyboard.up(k); await sleep(250); }
(async () => {
  const cart = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const base = `http://127.0.0.1:${port}/index.html`;

  // ---- 遊ぶ側 ----
  let page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(base);
  await page.evaluate(() => window.retro.open({ mode: 'picker', cartridges: [{ cartId: 'R1', title: 'SOUND TEST', author: 'tester', slot: 3 }, { cartId: 'R2', title: 'ふたつめのゲーム', author: 'tester', slot: 4 }] }));
  await sleep(500); await page.screenshot({ path: path.join(out, 'modes_1_picker.png') });
  await tap(page, 'ArrowDown'); await page.screenshot({ path: path.join(out, 'modes_2_picker_down.png') });
  await tap(page, 'ArrowUp'); await tap(page, 'Enter');
  console.log('play の送信:', JSON.stringify(await page.evaluate(() => window.__posts.filter(p => p.name === 'play'))));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart); await sleep(6000);
  await page.screenshot({ path: path.join(out, 'modes_3_play.png') });
  await tap(page, 'z');                                                   // ゲームに届くか
  // コンソール用の文字(許可リスト外)は、TIC-80 に届かない: h e l p を打っても、ゲームの画面に変化がない
  for (const k of ['h', 'l', 'p', 'Enter', 'Backspace', 'F1', 'F2']) { await tap(page, k, 60); }
  await page.screenshot({ path: path.join(out, 'modes_4_play_keys.png') });
  await tap(page, 'Escape'); await sleep(300);
  await page.screenshot({ path: path.join(out, 'modes_5_menu.png') });
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-6));
  console.log('log:', JSON.stringify(logs));
  await tap(page, 'Escape'); await sleep(300);
  await page.screenshot({ path: path.join(out, 'modes_6_resumed.png') });
  await page.close();

  // ---- 開発側: 書き込みの入力欄 ----
  page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(base);
  await page.evaluate(c => window.retro.open({ mode: 'dev', carts: [{ name: 'sound_test.tic', data: c }] }), cart); await sleep(5000);
  await page.screenshot({ path: path.join(out, 'modes_7_dev.png') });
  await page.click('#publish-btn'); await sleep(300);
  await page.type('#publish-title', 'My First Game');
  await page.screenshot({ path: path.join(out, 'modes_8_publish.png') });
  console.log('入力欄の中身:', await page.$eval('#publish-title', e => e.value));
  await page.click('#publish-ok'); await sleep(500);
  console.log('publish の送信:', JSON.stringify(await page.evaluate(() => window.__posts.filter(p => p.name === 'publish'))));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
