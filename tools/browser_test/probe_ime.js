// IME の取り込みの試験: ブラウザの IME の経路(Input.imeSetComposition → 確定)でカナを送り、エディタに入るか。
// 変換中の Enter が TIC-80 に届かない(改行にならない)ことも確かめる。
// 使い方: WEBROOT=<web の代わり> node probe_ime.js
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) { fails++; } }

(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/kana8_demo.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const out = n => path.resolve(__dirname, '../../work/' + n);
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(c => window.retro.open({ mode: 'dev', project: { id: 1, name: 'ime', file: 'f1.tic', data: c, company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } } }), cart);
  await sleep(8000);
  const cdp = await page.createCDPSession();
  await page.focus('#canvas-dev');
  check('キャンバスにフォーカスすると、見えない入力欄に移る', await page.evaluate(() => document.activeElement && document.activeElement.id === 'ime-sink'));

  const lines = () => page.evaluate(() => { const t = document.querySelector('#toast'); return t && !t.hidden ? t.textContent : ''; });
  await page.keyboard.down('Control'); await page.keyboard.press('End'); await page.keyboard.up('Control'); await sleep(500);
  await page.keyboard.press('Enter'); await sleep(300);

  // 1) 変換中(ひらがなの下書き)→ 確定
  await cdp.send('Input.imeSetComposition', { text: 'こんにちは', selectionStart: 5, selectionEnd: 5 }); await sleep(200);
  await page.keyboard.press('Enter'); await sleep(300);              // 変換の確定の Enter: TIC-80 には届かない(改行されない)
  await cdp.send('Input.insertText', { text: 'こんにちは' });         // 確定
  await sleep(1500);
  await (await page.$('#pc-screen')).screenshot({ path: out('ime_1.png') });

  // 2) 濁点・半濁点・全角英数・漢字(漢字は落ちて、お知らせが出る)
  await cdp.send('Input.imeSetComposition', { text: 'ガッコウ', selectionStart: 4, selectionEnd: 4 }); await sleep(200);
  await cdp.send('Input.insertText', { text: 'ガッコウ ぱぴぷ ＡＢＣ 漢字' });
  await sleep(2500);
  check('漢字を打つと、お知らせが出る', /漢字|Kanji/.test(await lines()), await lines());
  await (await page.$('#pc-screen')).screenshot({ path: out('ime_2.png') });

  // 3) IME が切れているふつうの文字(ASCII)は、そのまま入る(入力欄には溜まらない)
  await page.keyboard.type('abc', { delay: 150 }); await sleep(500);
  check('IME が切れているときに打った文字が、入力欄に溜まらない', await page.evaluate(() => document.getElementById('ime-sink').value === ''));
  await (await page.$('#pc-screen')).screenshot({ path: out('ime_3.png') });
  console.log('\n失敗:', fails);
  await browser.close(); server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
