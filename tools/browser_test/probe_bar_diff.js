// コードエディタの上部の指紋が、2 つの値を行き来する原因を調べる(時間を空けて、何枚も撮って、違う場所を探す)
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), crypto = require('crypto'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
(async () => {
  const data = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1920, height: 1080 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(d => window.retro.open({ mode: 'dev', project: { id: 7, name: 'x', file: 'p7.tic', data: d, company: 'c', readOnly: false, canPublish: true, lock: { modes: ['code'] }, parts: {} } }), data);
  await sleep(7000);
  const el = await page.$('#canvas-dev'); const b = await el.boundingBox();
  const seen = {};
  for (let i = 0; i < 14; i++) {
    const buf = await page.screenshot({ clip: { x: b.x, y: b.y, width: b.width, height: b.height * 0.12 } });
    const h = crypto.createHash('md5').update(buf).digest('hex').slice(0, 6);
    if (!seen[h]) { seen[h] = i; fs.writeFileSync(path.join(out, `bar_${h}.png`), buf); }
    await sleep(350);
  }
  console.log('見えた指紋(撮った順番):', JSON.stringify(seen));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
