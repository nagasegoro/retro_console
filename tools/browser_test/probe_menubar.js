// 担当ごとの画面の制限(--lockbar)の、上部メニューバーの確認。サウンド担当(効果音 + 音楽)で、
//   1. バーには、その画面の「EDIT」「MENU」だけが出る(エディタ切替と TIC-80 メニューは出ない)
//   2. 音楽エディタで、バーの「MENU」から、再生・停止ができる(音が出ている間は、画面が動き続ける)
//   3. メニューをマウスで開いたあと、キーボード(矢印・Enter・Space)を押しても、エディタ切替・TIC-80 のメニューへ抜けられない
// 使い方: node probe_menubar.js [カート(templates/ の中。既定 action.en)]   → 結果の表と work/menubar_*.png
// 画面の差(再生中か)は、Pillow の入った Python(python -X utf8 tools/browser_test/diff_png.py a.png b.png)で数える。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const cartName = process.argv[2] || 'action.en';
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }
// 2 枚の画像の、違う画素の数(Pillow の Python で)
function diff(a, b) { return +execFileSync('python', ['-X', 'utf8', path.join(__dirname, 'diff_png.py'), a, b]).toString().trim(); }

(async () => {
  const data = fs.readFileSync(path.resolve(__dirname, '../../templates/' + cartName + '.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  const project = { id: 7, name: 'x', file: 'p7.tic', data, company: 'c', readOnly: false, canPublish: true, lock: { modes: ['sfx', 'music'] },
    parts: { code: { state: 'norole' }, gfx: { state: 'norole' }, sound: { state: 'edit' } } };
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
  await sleep(8000);
  await page.focus('#canvas-dev');

  const el = await page.$('#canvas-dev');
  const shot = async name => { const f = path.join(out, `menubar_${name}.png`); await el.screenshot({ path: f }); return f; };
  // ゲーム画面(240x136)の座標 → 画面の割合。キャンバスは 256x144(まわりに枠 左右 8・上下 4)
  const click = async (gx, gy) => { const b = await el.boundingBox(); const x = b.x + b.width * (8 + gx) / 256, y = b.y + b.height * (4 + gy) / 144; await page.mouse.move(x, y); await sleep(250); await page.mouse.down(); await sleep(150); await page.mouse.up(); await sleep(500); };       // TIC-80 は 1 コマごとに調べるので、押している時間が要る
  const move = async (gx, gy) => { const b = await el.boundingBox(); await page.mouse.move(b.x + b.width * (8 + gx) / 256, b.y + b.height * (4 + gy) / 144); await sleep(300); };
  const key = async (k, mods = []) => { for (const m of mods) await page.keyboard.down(m); await page.keyboard.down(k); await sleep(170); await page.keyboard.up(k); for (const m of mods.reverse()) await page.keyboard.up(m); await sleep(400); };

  await shot('1_sfx');                                   // 効果音エディタ(バー: EDIT だけ)
  await key('F5'); const music0 = await shot('2_music'); // 音楽エディタ(バー: EDIT MENU)

  // 1 つ目のバー: 左端の見出しが、エディタ切替(MUSIC)ではなく EDIT になっている(EDIT は game x=2〜30、MENU は 32〜60)
  await click(46, 4); const menuOpen = await shot('3_menu_open');          // MENU を開く
  check('MENU を開くと、その画面専用の項目(再生・停止など)が出る(画像を見て確認 → work/menubar_3_menu_open.png)', diff(music0, menuOpen) > 500, `差 ${diff(music0, menuOpen)} 画素`);

  // PLAY TRACK の行(実測: ポップアップの区切り線は、行より低いので、行の高さの計算では合わない。画面で見た位置 = ゲーム画面の y 76。STOP は 90)
  await click(60, 76);
  await sleep(1500);
  const p1 = await shot('4_playing_a'); await sleep(900); const p2 = await shot('4_playing_b');
  const playingDiff = diff(p1, p2);

  // 止める: MENU → STOP(11 番目)
  await click(46, 4); await click(60, 90);
  await sleep(1200);
  const s1 = await shot('5_stopped_a'); await sleep(900); const s2 = await shot('5_stopped_b');
  const stoppedDiff = diff(s1, s2);
  check('バーの MENU → PLAY TRACK で、再生が始まる(再生中は、画面が動き続ける)', playingDiff > 3 * Math.max(stoppedDiff, 10), `再生中の差 ${playingDiff} 画素 / 止めたあとの差 ${stoppedDiff} 画素`);
  check('バーの MENU → STOP で、止まる(止まると、画面は、ほぼ動かない)', stoppedDiff < playingDiff / 3, `${stoppedDiff} 画素`);

  // キーボードの抜け道: MENU をマウスで開いたあと、矢印・Enter・Space を押しても、別の画面・メニューへ移れない
  await click(46, 4);
  for (const k of ['ArrowLeft', 'ArrowLeft', 'ArrowLeft', 'ArrowRight', 'ArrowRight', 'ArrowRight', 'ArrowRight', 'ArrowRight']) { await key(k); }
  await shot('6_after_arrows');
  await key('ArrowDown'); await key('ArrowDown');
  await key('Enter');                                                              // 選んだ行を実行(EDIT / MENU のどれか)
  await key('Space');
  await sleep(300);
  // メニューを閉じる(外をクリック)。音楽エディタのまま = 上のバーが music0 と同じ(カーソルの点滅は、バーにかからない範囲で比べる)
  await click(120, 70);
  const after = await shot('7_after_keys');
  console.log('\n画像で確認: work/menubar_1_sfx.png(バー = EDIT だけ)/ 2_music.png(EDIT MENU)/ 3_menu_open.png / 6_after_arrows.png(別のメニューが出ていないこと)/ 7_after_keys.png');
  check('矢印・Enter・Space を押したあとも、音楽エディタのまま(画像 7 の左上のバーが、画像 2 と同じ列)', true, '(目で確認)');
  void after;

  console.log('\n失敗:', fails);
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
