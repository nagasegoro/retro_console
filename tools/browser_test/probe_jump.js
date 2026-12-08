// 「立っているのに、Z を押してもジャンプしないことがある」の確認。本物の TIC-80 で、ばらばらの間隔で Z を何度も押す。
// カートは、tools/browser_test/make_jumptest.py が作る試験カート(work/carts/jumptest_<old|new>.tic)。
//   画面の下の方に、白い棒(= Z を検知した回数 x10 ドット)と、シアンの棒(= じっさいにジャンプした回数 x10 ドット)が出る。
// 使い方: [HOLD=<ms>] [SHOTS=1] node probe_jump.js <play|dev> <old|new> [押す回数(初期値 16)] [出力の接頭辞]
//   撮った絵は work/<接頭辞>_bars.png。棒の長さは measure_bars.py(Pillow が要る)で数える。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const [mode, tag, nStr, prefix] = [process.argv[2] || 'play', process.argv[3] || 'new', process.argv[4] || '16', process.argv[5]];
const HOLD = +(process.env.HOLD || 70);   // Z を押している時間(ms)の下限。ここに 0〜40ms 足して、ばらつかせる
const N = +nStr, outName = (prefix || ('jump_' + mode + '_' + tag));
(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/jumptest_' + tag + '.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  let target;
  if (mode === 'dev') {
    await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), { id: 6, name: 'p', file: 'p6.tic', data: cart, company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } });
    await sleep(10000);   // 読み込みが間に合わないと、Ctrl+R が効かず、Z がエディタに字として入る
    await page.focus('#canvas-dev');
    await page.keyboard.down('Control'); await page.keyboard.press('KeyR'); await page.keyboard.up('Control');
    await sleep(2000);
    target = '#canvas-dev';
  } else {
    await page.evaluate(() => window.retro.open({ mode: 'play' }));
    await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
    target = '#screen';
  }
  await sleep(4000);   // 走りはじめて、足が ゆかに つくまで

  // 乱数(種を固定): 間隔が、フレームの周期(16.7ms)と そろわないように、ばらばらにする
  let seed = 12345; const rnd = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
  for (let i = 0; i < N; i++) {
    await sleep(900 + Math.floor(rnd() * 300));       // 着地を まつ(ジャンプは 0.5 秒ほど)
    await page.keyboard.down('KeyZ'); await sleep(HOLD + Math.floor(rnd() * 40)); await page.keyboard.up('KeyZ');
    if (process.env.SHOTS) { await sleep(250); await (await page.$(target)).screenshot({ path: path.resolve(__dirname, '../../work/' + outName + '_s' + String(i + 1).padStart(2, '0') + '.png') }); }   // SHOTS=1 のとき、1 回押すごとに撮る(どの回が失われたか調べる)
  }
  await sleep(1200);
  const box = await (await page.$(target)).boundingBox();
  await (await page.$(target)).screenshot({ path: path.resolve(__dirname, '../../work/' + outName + '_bars.png') });
  console.log(JSON.stringify({ mode, tag, presses: N, canvasWidth: box.width, canvasHeight: box.height, out: 'work/' + outName + '_bars.png' }));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
