// 仮想ファイルシステム(FS)の中身を調べる: save した cart はどこに入るか、どんな時刻か。
const puppeteer = require('puppeteer-core'), path = require('path'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function cmd(page, text) { await page.keyboard.type(text, { delay: 70 }); await sleep(150); await page.keyboard.down('Enter'); await sleep(150); await page.keyboard.up('Enter'); await sleep(900); }
function walk() {
  const out = [];
  (function rec(dir, depth) {
    if (depth > 4) return;
    for (const n of FS.readdir(dir)) {
      if (n === '.' || n === '..') continue;
      const p = (dir === '/' ? '' : dir) + '/' + n;
      let st; try { st = FS.stat(p); } catch (e) { continue; }
      const isDir = FS.isDir(st.mode);
      if (['/proc', '/dev', '/tmp', '/home'].includes(p)) continue;
      out.push((isDir ? 'D ' : 'F ') + p + (isDir ? '' : ' ' + st.size + 'B mtime=' + st.mtime.getTime()));
      if (isDir) rec(p, depth + 1);
    }
  })('/', 0);
  return out;
}
(async () => {
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 960, height: 600 });
  await page.goto(`http://127.0.0.1:${port}/index.html?dev`); await sleep(5000);
  console.log('--- 起動直後'); console.log((await page.evaluate(walk)).join('\n'));
  await cmd(page, 'new lua'); await cmd(page, 'save foo'); await cmd(page, 'dir');
  console.log('--- save foo の後'); console.log((await page.evaluate(walk)).join('\n'));
  const logs = await page.evaluate(() => window.__posts.filter(p => p.name === 'log').map(p => p.body.text).slice(-6)); console.log(JSON.stringify(logs));
  await page.screenshot({ path: path.resolve(__dirname, '../../work/probe_fs.png') });
  await browser.close(); server.close();
})().catch(e => { console.error('FAIL', e); process.exit(1); });
