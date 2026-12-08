// 作業端末の TIC-80 は、前に開いたカートのファイルをブラウザ(IndexedDB)に覚えていないか: 同じファイル名(p6.tic)で、壊れた絵 → 直した絵 の順に開く(同じプロファイル)。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), os = require('os'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'retro_prof_'));
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const read = n => fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + n + '.tic')).toString('base64');
  async function run(cartName, shot) {
    const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', userDataDir: dir, args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
    const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
    await page.goto(`http://127.0.0.1:${port}/index.html`);
    await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), { id: 6, name: 'p', file: 'p6.tic', data: read(cartName), company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } });
    await sleep(8000);
    const info = await page.evaluate((want) => {
      const SD = '/com.nesbox.tic/TIC-80';
      const names = FS.readdir(SD).filter(n => /\.tic$/.test(n));
      const f = names.map(n => { const b = FS.readFile(SD + '/' + n); let h = 0; for (let i = 0; i < b.length; i++) { h = (h * 31 + b[i]) >>> 0; } return n + ':' + b.length + ':' + h; });
      const w = atob(want); let h = 0; for (let i = 0; i < w.length; i++) { h = (h * 31 + w.charCodeAt(i)) >>> 0; }
      return { files: f, expected: w.length + ':' + h };
    }, read(cartName));
    console.log(shot, JSON.stringify(info));
    await page.focus('#canvas-dev');
    await page.keyboard.down('Control'); await page.keyboard.press('KeyR'); await page.keyboard.up('Control');
    await sleep(3000);
    await (await page.$('#pc-screen')).screenshot({ path: path.resolve(__dirname, '../../work/' + shot + '.png') });
    await sleep(2500);                    // 保存(同期)を待つ
    try { await browser.close(); } catch (e) {}
  }
  await run('proj6_broken', 'stale_1_broken');
  await run('proj6', 'stale_2_fixed_same_profile');
  server.close(); console.log('done');
})().catch(e => { console.error('FAIL', e); process.exit(1); });
