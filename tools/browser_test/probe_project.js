// 作業端末(NUI)の試験(フロッピー方式・担当ごとの画面の制限つき):
//  (1) 起動と同時に作品が読み込まれ、エディタが開く (2) Ctrl+S で、開いているフロッピーのファイルが保存され、サーバーへ送られる
//  (3) main を試す(閲覧のみ)では、保存を送らない (4) タイトル(種類・フロッピー名・背景)、TIC-80 の起動オプション(--lockbar / --editor)、知らせ(toast)、
//  (5) 書き込み・最新を取り込むのボタンは出ない(カートリッジに焼くのは、端末のメニュー)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra ? '  ' + extra : '')); if (!cond) fails++; }
async function key(page, k, mods = []) {
  for (const m of mods) await page.keyboard.down(m);
  await page.keyboard.down(k); await sleep(170); await page.keyboard.up(k);
  for (const m of mods.slice().reverse()) await page.keyboard.up(m);
  await sleep(300);
}

(async () => {
  const data = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const base = `http://127.0.0.1:${port}/index.html`;
  // サーバーが渡す形(server/company.lua の openFile / openMain)
  const floppy = { id: 1, name: 'サブローのコード', file: 'f1.tic', data, company: 'コードのフロッピー', background: 'テストゲーム', readOnly: false, canPublish: false, kind: 'code', lock: { modes: ['code'] }, note: '試験の通知(背景は初期カートです、など)' };
  const mainView = { id: 7, name: 'テストゲーム', file: 'm7.tic', data, company: 'テスト株式会社', readOnly: true, canPublish: false, kind: 'code', lock: { modes: ['code'] } };

  for (const [label, project] of [['フロッピーを開く(コード端末)', floppy], ['main を試す(閲覧のみ)', mainView]]) {
    const ro = project.readOnly;
    console.log('--- ' + label + ' ---');
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    page.on('pageerror', e => console.log('[pageerror]', e.message));
    await page.goto(base);
    await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
    await sleep(7000);
    await page.screenshot({ path: path.join(out, `proj_${ro ? 'view' : 'edit'}_1_boot.png`) });
    const title = await page.$eval('#pc-title', e => e.textContent);
    console.log('タイトル:', title);
    const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).filter(t => /cart|load|saved/.test(t)));
    check('起動と同時に、作品が読み込まれる(load <ファイル>)', logs.some(t => /cart \w+\.tic loaded/.test(t)), JSON.stringify(logs.slice(0, 3)));
    check('「書き込む」ボタンは出ない(カートリッジに焼くのは、端末のメニュー)', await page.$eval('#publish-btn', e => e.hidden));
    check('「最新を取り込む」ボタンは出ない(フロッピー方式では要らない)', await page.$eval('#refresh-btn', e => e.hidden));
    const targs = await page.evaluate(() => window.Module.arguments);
    check('担当の制限があるときは、TIC-80 に --lockbar(バーのエディタ切替・TIC-80 メニューを出さない)と --editor=<最初の画面> を渡す', targs.includes('--lockbar') && targs.some(a => /^--editor=(code|sprite|map|sfx|music)$/.test(a)), JSON.stringify(targs));
    check('タイトルに、種類と名前', title.includes('作業端末 — ' + project.company + ' / ' + project.name));

    if (!ro) {
      check('タイトルに「保存先: このフロッピー」と、背景のプロジェクト', title.includes('【保存先: このフロッピー】') && title.includes('【背景: テストゲーム の main】'));
      check('起動時の知らせ(note)が出る', !(await page.$eval('#toast', e => e.hidden)) && (await page.$eval('#toast', e => e.textContent)).includes('試験の通知'));
    } else {
      check('閲覧のみの表示', title.includes('閲覧のみ'));
    }

    await page.focus('#canvas-dev');
    await key(page, 'KeyA');                                    // 1 文字入力(変更を作る)
    await key(page, 'KeyS', ['Control']); await sleep(2500);
    const saves = await page.evaluate(() => window.__posts.filter(p => p.name === 'saveCart').map(p => ({ name: p.body.name, size: p.body.size })));

    if (!ro) {
      check('Ctrl+S で、フロッピーのファイル(f1.tic)が送られる', saves.length >= 1 && saves[0].name === 'f1.tic', JSON.stringify(saves));
      await page.screenshot({ path: path.join(out, 'proj_edit_2_saved.png') });
      // 知らせ(toast)の表示
      await page.evaluate(() => { document.getElementById('toast').hidden = true; window.postMessage({ type: 'toast', text: '試験の知らせ' }, '*'); });
      await sleep(300);
      check('知らせ(toast)が出る', !(await page.$eval('#toast', e => e.hidden)) && (await page.$eval('#toast', e => e.textContent)).includes('試験の知らせ'));
    } else {
      check('main を試している間は、保存が送られない', saves.length === 0, JSON.stringify(saves));
    }

    await page.close();
  }

  // ---- 言語(lang: 'en')----
  {
    console.log('--- English(lang: en)---');
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    await page.goto(base);
    await page.evaluate(p => window.retro.open({ mode: 'dev', lang: 'en', project: p }), floppy);
    await sleep(5000);
    const title = await page.$eval('#pc-title', e => e.textContent), hint = await page.$eval('#pc-hint', e => e.textContent);
    console.log('title:', title, '/ hint:', hint);
    check('lang en: タイトルが英語(Work terminal / saved to: this floppy / background)', title.includes('Work terminal — コードのフロッピー / サブローのコード') && title.includes('[saved to: this floppy]') && title.includes('[background: main of テストゲーム]'), title);
    check('lang en: 使える画面の説明が英語(Code(F1))', hint === 'Screens: Code(F1) · Save: Ctrl+S · Run: Ctrl+R (stop: Esc)', hint);
    await page.close();

    const pg = await browser.newPage(); await pg.setViewport({ width: 1920, height: 1080 });
    await pg.goto(base);
    await pg.evaluate(() => window.retro.open({ mode: 'picker', lang: 'en', cartridges: [] }));
    await sleep(500);
    const pt = await pg.$eval('#picker-title', e => e.textContent), li = await pg.$eval('#picker-list li', e => e.textContent), ct = await pg.$eval('#close-btn', e => e.title);
    check('lang en: 携帯機の選択画面が英語', pt === 'Choose a cartridge' && li === 'No cartridges' && ct === 'Close (Ctrl+Shift+Q)', [pt, li, ct].join(' | '));
    await pg.close();
  }

  console.log('\n失敗:', fails);
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
