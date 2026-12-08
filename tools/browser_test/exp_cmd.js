// 実験: 開発端末で「プロジェクトの作品を読み込んだ状態」で TIC-80 を起動できるか。
//  E1: preRun で FS に書く + --cmd="load proj.tic & edit"  E2: そのあと Esc でコンソール → save → FS を確認
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
async function tap(page, k, ms = 150) { await page.keyboard.down(k); await sleep(ms); await page.keyboard.up(k); await sleep(250); }
(async () => {
  const data = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(out, 'exp'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1000, height: 560 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));
  const cfg = { args: ['--skip', '--cmd=load proj.tic & edit'], postWrite: true, file: 'proj.tic', data };
  await page.goto(`http://127.0.0.1:${port}/exp.html#` + encodeURIComponent(JSON.stringify(cfg)));
  await sleep(6000);
  await page.screenshot({ path: path.join(out, 'exp_1_after_boot.png') });
  console.log('log:', JSON.stringify(await page.evaluate(() => window.__log)));
  const ls = () => page.evaluate(() => { try { return FS.readdir('/com.nesbox.tic/TIC-80').filter(n => !n.startsWith('.')).map(n => n + ':' + FS.stat('/com.nesbox.tic/TIC-80/' + n).mtime.getTime()); } catch (e) { return 'ERR ' + e; } });
  console.log('FS before:', JSON.stringify(await ls()));
  // Esc でエディタ→コンソール、save
  await page.focus('#canvas');
  await tap(page, 'Escape'); await sleep(500);
  await page.screenshot({ path: path.join(out, 'exp_2_after_esc.png') });
  for (const ch of 'save') { await tap(page, ch, 90); }
  await tap(page, 'Enter'); await sleep(1500);
  await page.screenshot({ path: path.join(out, 'exp_3_after_save.png') });
  console.log('FS after save:', JSON.stringify(await ls()));
  console.log('log tail:', JSON.stringify((await page.evaluate(() => window.__log)).slice(-6)));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
