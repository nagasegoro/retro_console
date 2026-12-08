// テンプレート(ベースゲーム)の動作確認: カートを携帯機で動かし、キー操作の台本どおりに押して、画面を撮る。Lua のエラーが出たら失敗。
// 使い方: node probe_template.js <カート(templates/ の中。例 action.ja)> <台本> [出力の接頭辞]
//   台本 = カンマ区切り。 "wait:1000"  "shot:name"  "hold:ArrowRight:1200"  "tap:KeyZ"  "hold2:ArrowRight+KeyZ:600"
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const [name, plan, prefix] = [process.argv[2], process.argv[3] || 'wait:2500,shot:a', process.argv[4] || process.argv[2]];
(async () => {
  const cart = fs.readFileSync((fs.existsSync(path.resolve(__dirname, '../../templates/' + name + '.tic')) ? path.resolve(__dirname, '../../templates/' + name + '.tic') : path.resolve(__dirname, '../../work/carts/' + name + '.tic'))).toString('base64');
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 700 });
  const out = n => path.resolve(__dirname, '../../work/' + prefix + '_' + n + '.png');
  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(() => window.retro.open({ mode: 'play' }));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  await sleep(4000);
  for (const step of plan.split(',')) {
    const [op, a, b] = step.split(':');
    if (op === 'wait') { await sleep(+a); }
    else if (op === 'shot') { await (await page.$('#screen')).screenshot({ path: out(a) }); }
    else if (op === 'tap') { await page.keyboard.down(a); await sleep(120); await page.keyboard.up(a); await sleep(80); }
    else if (op === 'hold' || op === 'hold2') { const keys = a.split('+'); for (const k of keys) await page.keyboard.down(k); await sleep(+b); for (const k of keys) await page.keyboard.up(k); }
  }
  const logs = await page.evaluate(() => (window.__posts || []).filter(p => p.name === 'log').map(p => p.body.level + ': ' + p.body.text));
  const bad = logs.filter(l => /^(error|abort)/i.test(l) || /error|attempt to|unexpected|stack traceback/i.test(l));
  console.log(bad.length ? 'LOG PROBLEMS:\n' + bad.slice(0, 8).join('\n') : 'no errors in log');
  try { await browser.close(); } catch (e) {} server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
