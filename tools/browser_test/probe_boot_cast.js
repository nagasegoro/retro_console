// 遊ぶ側の起動を、ブラウザが描いた「すべてのコマ」で記録する(CDP の Page.startScreencast)。一瞬だけ出る文字も見逃さないため。
//   使い方: node probe_boot_cast.js <タグ>   → work/cast_<タグ>/NNN.png と、コマ数・時刻を表示。
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const out = path.resolve(__dirname, '../../work');
const tag = process.argv[2] || 'x';
(async () => {
  const dir = path.join(out, 'cast_' + tag); fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const cart = fs.readFileSync(path.join(out, 'carts/sound_test.tic')).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  const cdp = await page.createCDPSession();
  const frames = [];
  cdp.on('Page.screencastFrame', async f => { frames.push({ t: f.metadata.timestamp, data: f.data }); try { await cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }); } catch (e) {} });
  await cdp.send('Page.startScreencast', { format: 'png', everyNthFrame: 1 });
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  await sleep(4500);
  await cdp.send('Page.stopScreencast');
  frames.forEach((f, i) => fs.writeFileSync(path.join(dir, String(i).padStart(3, '0') + '.png'), Buffer.from(f.data, 'base64')));
  const t0 = frames.length ? frames[0].t : 0;
  console.log('コマ数:', frames.length, ' 時刻(秒):', frames.map(f => (f.t - t0).toFixed(2)).join(' '));
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
