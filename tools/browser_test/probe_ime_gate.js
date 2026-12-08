// 日本語入力(IME)の入力欄は、コードの画面でだけ使う: ゲームを動かしている間・ほかの画面・コンソールでは、フォーカスを外す
// (外さないと、IME が Z・X などのキーを取って、ゲームやエディタが反応しなくなる)。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) { fails++; } }
(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/proj6.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), { id: 6, name: 'p', file: 'p6.tic', data: cart, company: 'c', readOnly: false, kind: 'code' });   // 制限なし(どの画面にも行ける)
  await sleep(8000);
  const sink = () => page.evaluate(() => document.activeElement && document.activeElement.id === 'ime-sink');
  const key = async (k, mods = []) => { for (const m of mods) await page.keyboard.down(m); await page.keyboard.press(k); for (const m of mods.reverse()) await page.keyboard.up(m); await sleep(500); };
  await page.focus('#canvas-dev'); await sleep(500);
  check('コードの画面: 入力欄にフォーカスがある(日本語を打てる)', await sink());
  await key('F2');   check('F2(スプライトの画面): 入力欄から外れる(キーが IME に取られない)', !(await sink()));
  await key('F4');   check('F4(効果音の画面): 外れたまま', !(await sink()));
  await key('F1');   check('F1(コードの画面)に戻ると、また入力欄にフォーカス', await sink());
  await key('KeyR', ['Control']);   check('Ctrl+R(ゲームを動かす): 入力欄から外れる', !(await sink()));
  await key('Escape');              check('Esc(ゲームを止める): コードの画面に戻って、入力欄にフォーカス', await sink());
  await key('Escape');              check('Esc(コンソールへ): 外れる', !(await sink()));
  await key('Escape');              check('Esc(コードの画面へ戻る): また入力欄にフォーカス', await sink());
  console.log('\n失敗:', fails);
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
