// 動かしているゲーム(Ctrl+R)を、Esc で止めて、エディタに戻れるか。担当の制限あり(lock)/ なしで、画面の変わり方を見る。
//   使い方: [WEBROOT=<別の web フォルダ>] node probe_esc_run.js <lock: code|none> <カート(work/carts/ か templates/ の中)> [出力の接頭辞]
//   画像: work/<接頭辞>_0_editor.png(動かす前)/ _1_running.png / _2_after_esc.png。「Esc のあと」が「動かす前」に近ければ、戻れている。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const [lockArg, cartName, prefix] = [process.argv[2] || 'code', process.argv[3] || 'sound_test', process.argv[4] || 'escrun'];
const out = path.resolve(__dirname, '../../work');
const diff = (a, b) => +execFileSync('python', ['-X', 'utf8', path.join(__dirname, 'diff_png.py'), a, b]).toString().trim();
(async () => {
  const cands = [path.resolve(__dirname, '../../work/carts/' + cartName + '.tic'), path.resolve(__dirname, '../../templates/' + cartName + '.tic')];
  const data = fs.readFileSync(cands.find(f => fs.existsSync(f))).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  const project = { id: 7, name: 'x', file: 'p7.tic', data, company: 'c', readOnly: false, canPublish: true, lock: lockArg === 'none' ? undefined : { modes: [lockArg] }, parts: { code: { state: 'edit' }, gfx: { state: 'norole' }, sound: { state: 'norole' } } };
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
  await sleep(9000);
  await page.focus('#canvas-dev');
  const el = await page.$('#canvas-dev');
  const shot = async n => { const f = path.join(out, `${prefix}_${n}.png`); await el.screenshot({ path: f }); return f; };
  const HOLD = +(process.env.HOLD || 170), WAIT = +(process.env.WAIT || 1500);   // キーを押している時間 / 動かしてから Esc までの時間(ms)
  const key = async (k, mods = []) => { for (const m of mods) await page.keyboard.down(m); await page.keyboard.down(k); await sleep(HOLD); await page.keyboard.up(k); for (const m of mods.slice().reverse()) await page.keyboard.up(m); await sleep(900); };
  const a = await shot('0_editor');
  await key('KeyR', ['Control']); await sleep(WAIT);
  const b = await shot('1_running');
  await key('Escape'); await sleep(800);
  const c = await shot('2_after_esc');
  console.log(JSON.stringify({ lock: lockArg, 動かす前との差_実行中: diff(a, b), 動かす前との差_Esc後: diff(a, c), 実行中との差_Esc後: diff(b, c) }));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
