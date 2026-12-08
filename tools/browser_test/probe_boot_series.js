// 作業端末を開いた直後から、画面を一定の間隔で連続して撮る(起動中に、担当ではない画面(コードエディタ)が一瞬出ていないかを、目で見る)。
//   使い方: node probe_boot_series.js <担当の画面をカンマで(例 sfx,music / sprite,map / code)> [カート(templates/ の中。既定 action.en)] [出力の接頭辞] [間隔 ms(既定 250)] [秒(既定 9)]
//   → work/<接頭辞>_NN.png と、全部を並べた一覧の絵 work/<接頭辞>_sheet.png(Pillow が要る)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const modes = (process.argv[2] || 'sfx,music').split(',');
const cartName = process.argv[3] || 'action.en';
const prefix = process.argv[4] || 'boot_' + modes[0];
const step = +(process.argv[5] || 250), seconds = +(process.argv[6] || 9);
(async () => {
  const data = fs.readFileSync(path.resolve(__dirname, '../../templates/' + cartName + '.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1280, height: 800 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  const project = { id: 7, name: 'x', file: 'p7.tic', data, company: 'c', readOnly: false, canPublish: true, lock: { modes },
    parts: { code: { state: 'norole' }, gfx: { state: 'norole' }, sound: { state: 'edit' } } };
  const t0 = Date.now();
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
  const el = await page.$('#pc-screen');
  let n = 0;
  while (Date.now() - t0 < seconds * 1000) {
    const f = path.join(out, `${prefix}_${String(n).padStart(2, '0')}.png`);
    await el.screenshot({ path: f });
    n++;
    await sleep(step);
  }
  console.log(`撮った: ${n} 枚(${step}ms おき)`);
  try { await browser.close(); } catch (e) {} server.close();
  execFileSync('python', ['-X', 'utf8', path.join(__dirname, 'contact_sheet.py'), path.join(out, prefix), String(n), String(step)]);
  console.log('一覧: work/' + prefix + '_sheet.png');
})().catch(e => { console.error('FAIL', e); process.exit(1); });
