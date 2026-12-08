// エディタで Ctrl+S が、プロジェクトのファイルに保存されるか(保存されたら、1.5 秒以内に saveCart が送られる)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
(async () => {
  const data = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(d => window.retro.open({ mode: 'dev', project: { id: 7, name: 'x', file: 'p7.tic', data: d, company: 'c', readOnly: false, canPublish: true } }), data);
  await sleep(6000);
  await page.focus('#canvas-dev');
  // コードエディタで 1 文字入力して(変更を作り)、Ctrl+S
  await page.keyboard.down('KeyA'); await sleep(150); await page.keyboard.up('KeyA'); await sleep(300);
  const before = await page.evaluate(() => window.__posts.filter(p => p.name === 'saveCart').length);
  await page.keyboard.down('Control'); await sleep(100); await page.keyboard.down('KeyS'); await sleep(200); await page.keyboard.up('KeyS'); await page.keyboard.up('Control');
  await sleep(2500);
  const after = await page.evaluate(() => window.__posts.filter(p => p.name === 'saveCart').length);
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-3));
  console.log('Ctrl+S の前後の saveCart 送信数:', before, '→', after, ' log:', JSON.stringify(logs));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
