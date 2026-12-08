// 開発端末(エディタ付き)で、カートを開き、Ctrl+R で動かして、画面を撮る。(携帯機と同じ絵になるか)
// 使い方: node probe_dev_run.js <カート名(work/carts/ 内、拡張子なし)> <出力の接頭辞> [lock: none|code]
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const [name, prefix, lock] = [process.argv[2], process.argv[3] || 'devrun', process.argv[4] || 'code'];
(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/' + name + '.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  const out = n => path.resolve(__dirname, '../../work/' + prefix + '_' + n + '.png');
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  const project = { id: 6, name: 'p', file: 'p6.tic', data: cart, company: 'c', readOnly: false, kind: 'code' };
  if (lock === 'code') { project.lock = { modes: ['code'] }; }
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), project);
  await sleep(8000);
  await (await page.$('#pc-screen')).screenshot({ path: out('editor') });
  await page.focus('#canvas-dev');
  await page.keyboard.down('Control'); await page.keyboard.press('KeyR'); await page.keyboard.up('Control');
  await sleep(3000);
  await (await page.$('#pc-screen')).screenshot({ path: out('run') });
  try { await browser.close(); } catch (e) {} server.close(); console.log('done');
})().catch(e => { console.error('FAIL', e); process.exit(1); });
