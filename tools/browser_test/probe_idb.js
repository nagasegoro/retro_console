const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), os = require('os'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'retro_prof_'));
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const cart = fs.readFileSync(path.resolve(__dirname, '../../work/carts/proj6.tic')).toString('base64');
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', userDataDir: dir, args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
  const page = await browser.newPage();
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(p => window.retro.open({ mode: 'dev', project: p }), { id: 6, name: 'p', file: 'p6.tic', data: cart, company: 'c', readOnly: false, kind: 'code', lock: { modes: ['code'] } });
  await sleep(9000);
  console.log('databases:', JSON.stringify(await page.evaluate(() => indexedDB.databases())));
  try { await browser.close(); } catch (e) {} server.close();
})();
