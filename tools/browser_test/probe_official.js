// 公式の index.html(work/tic80_html)を普通のブラウザで動かし、起動するかを確かめる(TIC-80 が動く事の確認)。
const puppeteer = require('puppeteer-core'), path = require('path'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';

(async () => {
  const root = path.resolve(__dirname, '../../work/tic80_html');
  const { server, port } = await serve(root);
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage();
  await page.setViewport({ width: 960, height: 544 });
  const logs = [];
  page.on('console', m => logs.push('[console.' + m.type() + '] ' + m.text()));
  page.on('pageerror', e => logs.push('[pageerror] ' + e.message));
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.click('#game-frame');
  await new Promise(r => setTimeout(r, 6000));
  const info = await page.evaluate(() => ({
    hasFS: typeof FS !== 'undefined', fsRoot: typeof FS !== 'undefined' ? FS.readdir('/') : null,
    webgl2: !!document.createElement('canvas').getContext('webgl2'),
    calledRun: Module.calledRun, args: Module.arguments,
  }));
  console.log(JSON.stringify(info));
  await page.screenshot({ path: path.resolve(__dirname, '../../work/probe_official.png') });
  console.log(logs.slice(0, 25).join('\n'));
  await browser.close(); server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
