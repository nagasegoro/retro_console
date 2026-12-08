// kana8 のエディタ操作の試験: カナを打つ / 矢印・BackSpace / マウスのクリックで位置を決める / 長い行のスクロール。
// IME の代わりに、IME の確定でブラウザが出す「keypress(charCode = 文字)」を window に送る。
// 使い方: WEBROOT=<web の代わり> node probe_kana8_edit.js <カート名> <出力の接頭辞>
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const [name, prefix] = [process.argv[2] || 'kana8_demo', process.argv[3] || 'kana8e'];

async function typeKana(page, text) {
  for (const ch of text) {
    await page.evaluate(cp => { window.dispatchEvent(new KeyboardEvent('keypress', { charCode: cp, keyCode: cp, which: cp, key: String.fromCodePoint(cp), bubbles: true, cancelable: true })); }, ch.codePointAt(0));
    await sleep(90);
  }
}
async function burst(page, text) {                 // IME が確定した文字列は、いっぺんに届く(1 回の evaluate で全部)
  await page.evaluate(t => { for (const ch of t) { const cp = ch.codePointAt(0); window.dispatchEvent(new KeyboardEvent('keypress', { charCode: cp, keyCode: cp, which: cp, key: ch, bubbles: true, cancelable: true })); } }, text);
  await sleep(1200);
}
async function press(page, key, n = 1) { for (let i = 0; i < n; i++) { await page.keyboard.press(key); await sleep(120); } }

(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + name + '.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const out = n => path.resolve(__dirname, '../../work/' + n);
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(c => window.retro.open({ mode: 'dev', project: { id: 1, name: 'k8', file: 'f1.tic', data: c, company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } } }), cart);
  await sleep(8000);
  await page.focus('#canvas-dev');
  const shot = async n => { await sleep(400); await (await page.$('#pc-screen')).screenshot({ path: out(prefix + '_' + n + '.png') }); };

  // 1) 最後の行の後ろに、いっぺんに打つ(IME の確定のまねごと)
  await page.keyboard.down('Control'); await page.keyboard.press('End'); await page.keyboard.up('Control'); await sleep(400);
  await press(page, 'Enter');
  await burst(page, 'あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめも');
  await shot('1_burst_long_line');
  // 2) Home で行頭 → 末尾(横スクロール)
  await press(page, 'Home');
  await shot('2_home');
  // 3) マウス: 押して(少し待って)離す。7 行目あたりの左寄りをクリック → 1 字打つ
  const box = await (await page.$('#canvas-dev')).boundingBox();
  const cx = box.x + box.width * 0.30, cy = box.y + box.height * 0.40;
  await page.mouse.move(cx, cy); await sleep(150);
  await page.mouse.down(); await sleep(250); await page.mouse.up(); await sleep(300);
  await typeKana(page, 'ン');
  await shot('3_click_type');
  await browser.close(); server.close();
  console.log('done');
})().catch(e => { console.error('FAIL', e); process.exit(1); });
