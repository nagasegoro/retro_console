// 担当ごとの画面の制限(共同開発)の試験。TIC-80 の画面の切り替えの入口を、一通り試して、画面(エディタ)が変わらないこと(許可した画面を除く)を、
// 画像の差(違う画素の数)で確かめる。
//   (上部バーの「エディタ切替」と「TIC-80」メニューは、--lockbar で出さない。バーは、どのエディタでも「EDIT MENU」になるので、バーの画素では、エディタを見分けられない)
//   「同じ画面」= 基準の画像との差が少ない(カーソルの点滅・マウスの矢印だけ)/「違う画面」= 差が大きい(エディタが変わると、画面の大部分が変わる)
//   使い方: node probe_lock.js   → 結果の表と、work/lock_*.png(画像の差の計算に、Pillow の入った Python が要る)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const { execFileSync } = require('child_process');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const SAME = 8000;        // これ以下の差なら、同じ画面(カーソルの点滅・マウスの矢印・メニュー見出しの強調)。別のエディタは、40 万画素以上、メニューが開くと 17 万画素、検索バーが開くと 3 万画素以上変わる
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }
function diff(a, b) { return +execFileSync('python', ['-X', 'utf8', path.join(__dirname, 'diff_png.py'), a, b]).toString().trim(); }

(async () => {
  const data = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;

  async function openPage(lock, readOnly) {
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    page.on('pageerror', e => console.log('[pageerror]', e.message));
    await page.goto(base);
    const project = { id: 7, name: 'x', file: 'p7.tic', data, company: 'c', readOnly: !!readOnly, canPublish: true, lock: lock ? { modes: lock } : undefined,
      parts: { code: { state: lock && lock.includes('code') ? 'edit' : 'norole' }, gfx: { state: lock && lock.includes('sprite') ? 'edit' : 'norole' }, sound: { state: lock && lock.includes('sfx') ? 'edit' : 'norole' } } };
    await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
    await sleep(8000);                       // 起動(最初から担当の画面で開く)
    await page.focus('#canvas-dev');
    return page;
  }
  async function shot(page, name) { const el = await page.$('#canvas-dev'); const f = path.join(out, `lock_${name}.png`); await el.screenshot({ path: f }); return f; }
  // 動かさずに、2 回続けて撮って、落ち着いた画像を得る(起動直後は、画面が落ち着いていないことがある)
  async function stable(page, name) {
    let prev = await shot(page, name + '_a');
    for (let i = 0; i < 6; i++) { await sleep(700); const cur = await shot(page, name + '_b'); if (diff(prev, cur) <= SAME) { return cur; } prev = await shot(page, name + '_a'); }
    return prev;
  }
  async function key(page, k, opts = {}) {
    for (const m of (opts.mods || [])) await page.keyboard.down(m);
    await page.keyboard.down(k); await sleep(170); await page.keyboard.up(k);
    for (const m of (opts.mods || []).slice().reverse()) await page.keyboard.up(m);
    await sleep(500);
  }
  async function click(page, fx, fy) {
    const el = await page.$('#canvas-dev'); const b = await el.boundingBox();
    await page.mouse.move(b.x + b.width * fx, b.y + b.height * fy); await sleep(200);
    await page.mouse.down(); await sleep(150); await page.mouse.up(); await sleep(500);       // TIC-80 は 1 コマごとに調べるので、押している時間が要る
  }
  // 開いているメニューを Esc で閉じる(エディタの中を押すと、絵やマップを描いてしまう。Esc は、メニューを閉じるだけで、エディタは何も変わらない)
  async function closeMenus(page) { await key(page, 'Escape'); }
  const same = (a, b) => diff(a, b) <= SAME;

  // ---- 0. 感度の確認: 制限なし(lock なし)では、F2 で画面が変わる ----
  let page = await openPage(null, false);
  const free0 = await stable(page, 'free0');
  await key(page, 'F2'); const free1 = await shot(page, 'free_F2');
  check('(制限なし)F2 でスプライトエディタに切り替わる=画像が大きく変わる', diff(free0, free1) > 50000, `差 ${diff(free0, free1)} 画素`);
  await page.close();

  // ---- 1. コード担当: コードエディタだけ ----
  page = await openPage(['code'], false);
  const base_code = await stable(page, 'code_0_boot');
  const attempts = [['F2'], ['F3'], ['F4'], ['F5'], ['Digit2', { mods: ['Alt'] }], ['Digit4', { mods: ['Alt'] }], ['PageDown', { mods: ['Control'] }], ['PageUp', { mods: ['Control'] }], ['Backquote', { mods: ['Alt'] }], ['F10'], ['Escape'], ['F8'], ['F11']];
  for (const [k, o] of attempts) {
    await key(page, k, o || {});
    const f = await shot(page, 'code_try');
    check(`(コード担当)${(o && o.mods ? o.mods.join('+') + '+' : '') + k} を押しても、コードエディタのまま`, same(base_code, f), `差 ${diff(base_code, f)} 画素`);
  }
  // バー: EDIT・MENU だけが出る(エディタ切替・TIC-80 は、出ない)。どこを押しても、エディタは変わらない。メニューが開いたら、閉じてから比べる
  for (const [fx, fy, label] of [[0.03, 0.055, '左端'], [0.10, 0.055, 'EDIT'], [0.20, 0.055, 'MENU'], [0.40, 0.055, 'バーの空き'], [0.95, 0.055, '右端(TIC-80 があった所)']]) {
    await click(page, fx, fy); await closeMenus(page);
    const f = await shot(page, 'code_try');
    check(`(コード担当)上部メニューバー「${label}」をクリックしても、コードエディタのまま(メニューを閉じたあと)`, same(base_code, f), `差 ${diff(base_code, f)} 画素`);
  }
  // メニューを開く → Esc で閉じる(Esc は、メニューを閉じるのに使える。コンソールには出ない)
  await click(page, 0.20, 0.055);
  const menuOpen = await shot(page, 'code_menu_open');
  check('(コード担当)MENU を開くと、メニューが出る(画像が変わる)', diff(base_code, menuOpen) > 20000, `差 ${diff(base_code, menuOpen)} 画素`);
  await key(page, 'Escape');
  const afterEsc = await shot(page, 'code_menu_esc');
  check('(コード担当)開いたメニューは、Esc で閉じる(コードエディタのまま。コンソールには出ない)', same(base_code, afterEsc), `差 ${diff(base_code, afterEsc)} 画素`);
  // 検索バー(Ctrl+F)を開く → Esc で閉じる
  await key(page, 'KeyF', { mods: ['Control'] });
  const finding = await shot(page, 'code_find');
  check('(コード担当)Ctrl+F で、検索バーが開く(画像が変わる)', diff(base_code, finding) > 3000, `差 ${diff(base_code, finding)} 画素`);
  await key(page, 'Escape');
  const afterFind = await shot(page, 'code_find_esc');
  check('(コード担当)検索バーは、Esc で閉じる(コードエディタのまま)', same(base_code, afterFind), `差 ${diff(base_code, afterFind)} 画素`);
  // 動かす → Esc で戻れる
  await key(page, 'KeyR', { mods: ['Control'] }); await sleep(3000);
  const run_f = await shot(page, 'code_1_running');
  // Esc で、動かしているゲームを止める。ヘッドレスでは、Esc の 1 回目が取りこぼされることがある(制限なし・古いビルドでも同じ。TIC-80 の入力の取り込みのタイミング)ので、最大 3 回まで押し直す
  let back_f = run_f, tries = 0;
  while (tries < 3 && !same(base_code, back_f)) { await key(page, 'Escape'); await sleep(800); back_f = await shot(page, 'code_back'); tries++; }
  check('(コード担当)Ctrl+R で動かせて、Esc で、コードエディタに戻れる' + (tries > 1 ? `(Esc ${tries} 回目で戻った)` : ''), diff(base_code, run_f) > 20000 && same(base_code, back_f), `実行 ${diff(base_code, run_f)} 画素 / 戻ったあと ${diff(base_code, back_f)} 画素`);
  await key(page, 'Escape');
  const esc2 = await shot(page, 'code_esc2');
  check('(コード担当)戻ったあとの Esc は、何も起こさない(コンソールに出ない)', same(base_code, esc2), `差 ${diff(base_code, esc2)} 画素`);
  await page.close();

  // ---- 2. グラフィック担当: スプライト + マップ ----
  page = await openPage(['sprite', 'map'], false);
  const sprite_f = await stable(page, 'gfx_0_boot');
  check('(グラフィック担当)起動すると、スプライトエディタが開く(コードエディタではない)', diff(base_code, sprite_f) > 50000, `コードとの差 ${diff(base_code, sprite_f)} 画素`);
  await key(page, 'F3'); const map_f = await stable(page, 'gfx_1_map');
  check('(グラフィック担当)F3 でマップエディタに切り替えられる(許可された画面)', diff(sprite_f, map_f) > 50000, `差 ${diff(sprite_f, map_f)} 画素`);
  for (const [k, o] of [['F1'], ['F4'], ['F5'], ['Digit1', { mods: ['Alt'] }], ['Digit5', { mods: ['Alt'] }], ['PageDown', { mods: ['Control'] }], ['Backquote', { mods: ['Alt'] }], ['F10'], ['Escape']]) {
    await key(page, k, o || {});
    const f = await shot(page, 'gfx_try');
    check(`(グラフィック担当)${(o && o.mods ? o.mods.join('+') + '+' : '') + k} を押しても、マップエディタのまま`, same(map_f, f), `差 ${diff(map_f, f)} 画素`);
  }
  for (const [fx, fy, label] of [[0.03, 0.055, '左端'], [0.10, 0.055, 'EDIT'], [0.20, 0.055, 'MENU'], [0.95, 0.055, '右端(TIC-80 があった所)']]) {
    await click(page, fx, fy); await closeMenus(page);
    const f = await shot(page, 'gfx_try');
    check(`(グラフィック担当)上部メニューバー「${label}」をクリックしても、マップエディタのまま(メニューを閉じたあと)`, same(map_f, f), `差 ${diff(map_f, f)} 画素`);
  }
  await click(page, 0.20, 0.055); await key(page, 'Escape');
  const gesc = await shot(page, 'gfx_menu_esc');
  check('(グラフィック担当)開いたメニューは、Esc で閉じる(マップエディタのまま)', same(map_f, gesc), `差 ${diff(map_f, gesc)} 画素`);
  await key(page, 'F2'); const sprite_back = await shot(page, 'gfx_2_back');
  check('(グラフィック担当)F2 でスプライトに戻れる', diff(sprite_f, sprite_back) <= SAME * 2 && diff(map_f, sprite_back) > 50000, `スプライトとの差 ${diff(sprite_f, sprite_back)} 画素`);
  await page.close();

  // ---- 3. サウンド担当: 効果音 + 音楽 ----
  page = await openPage(['sfx', 'music'], false);
  const sfx_f = await stable(page, 'sound_0_boot');
  check('(サウンド担当)起動すると、効果音エディタが開く(コード・スプライト・マップではない)', diff(base_code, sfx_f) > 50000 && diff(sprite_f, sfx_f) > 50000 && diff(map_f, sfx_f) > 50000, `コード ${diff(base_code, sfx_f)} / スプライト ${diff(sprite_f, sfx_f)} / マップ ${diff(map_f, sfx_f)}`);
  await key(page, 'F5'); const mus_f = await stable(page, 'sound_1_music');
  check('(サウンド担当)F5 で音楽エディタに切り替えられる', diff(sfx_f, mus_f) > 50000, `差 ${diff(sfx_f, mus_f)} 画素`);
  for (const [k, o] of [['F1'], ['F2'], ['F3'], ['Digit1', { mods: ['Alt'] }], ['Digit2', { mods: ['Alt'] }], ['PageUp', { mods: ['Control'] }], ['Escape']]) {
    await key(page, k, o || {});
    const f = await shot(page, 'sound_try');
    check(`(サウンド担当)${(o && o.mods ? o.mods.join('+') + '+' : '') + k} を押しても、音楽エディタのまま`, same(mus_f, f), `差 ${diff(mus_f, f)} 画素`);
  }
  for (const [fx, fy, label] of [[0.03, 0.055, '左端'], [0.10, 0.055, 'EDIT'], [0.20, 0.055, 'MENU'], [0.95, 0.055, '右端(TIC-80 があった所)']]) {
    await click(page, fx, fy); await closeMenus(page);
    const f = await shot(page, 'sound_try');
    check(`(サウンド担当)上部メニューバー「${label}」をクリックしても、音楽エディタのまま(メニューを閉じたあと)`, same(mus_f, f), `差 ${diff(mus_f, f)} 画素`);
  }
  await page.close();

  console.log('\n失敗:', fails);
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
