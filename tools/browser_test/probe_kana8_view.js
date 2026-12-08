// kana8 の表示の試験: カートリッジ(カナのコードページの文字列入り)を (1) コードエディタ (2) 携帯機プレイヤー で表示する。
// 使い方: WEBROOT=<web の代わり> node probe_kana8_view.js <カート名(work/carts/ 内、拡張子なし)> <出力の接頭辞>
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const WEBROOT = path.resolve(process.env.WEBROOT || path.resolve(__dirname, '../../web'));
const [name, prefix] = [process.argv[2] || 'kana8_demo', process.argv[3] || 'kana8v'];
(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + name + '.tic')).toString('base64');
  const { server, port } = await serve(WEBROOT);
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;
  const out = n => path.resolve(__dirname, '../../work/' + n);
  let page = await browser.newPage(); await page.setViewport({ width: 960, height: 700 });
  await page.goto(base);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  await sleep(6000);
  await (await page.$('#screen')).screenshot({ path: out(prefix + '_play.png') });
  await page.close();
  page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(base);
  await page.evaluate(c => window.retro.open({ mode: 'dev', project: { id: 1, name: 'kana8', file: 'f1.tic', data: c, company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } } }), cart);
  await sleep(8000);
  await (await page.$('#pc-screen')).screenshot({ path: out(prefix + '_editor.png') });
  await browser.close(); server.close();
  console.log('done');
})().catch(e => { console.error('FAIL', e); process.exit(1); });
