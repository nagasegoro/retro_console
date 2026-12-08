// 音量ボタンの確認(本物の TIC-80 の音。ヘッドレス Edge)。
//   1. マスター音量(GainNode)が、TIC-80 の音の出口(destination)の手前に入る
//   2. ボタン(+ / − / 消音 / 棒)とキー(− / + / PageUp / PageDown)で、段(0〜10)が変わり、実際の音の大きさ(波形の最大値)が、段に合わせて変わる
//   3. 変えた値が、記憶される(NUI コールバック volume を Lua に送る / ブラウザでは localStorage)。ページを読み直しても、同じ段
//   4. Lua が渡した音量(open の volume)を、記憶し直さずに反映する。作業端末にも、同じボタンがある。ボタンを押しても、キーボードのフォーカスは動かない
// 使い方: node probe_volume.js
const puppeteer = require('puppeteer-core'), path = require('path'), fs = require('fs'), { serve } = require('./serve');
const EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const sleep = ms => new Promise(r => setTimeout(r, ms));
let fails = 0;
function check(label, cond, extra) { console.log((cond ? 'OK   ' : 'FAIL ') + label + (extra !== undefined ? '  ' + extra : '')); if (!cond) fails++; }

(async () => {
  const cart = fs.readFileSync(path.resolve(__dirname, '../../templates/action.en.tic')).toString('base64');     // 起動と同時に、音楽が鳴り続けるカート
  const { server, port } = await serve(path.resolve(__dirname, '../../web'));
  const browser = await puppeteer.launch({ executablePath: EDGE, headless: 'new', args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); await page.setViewport({ width: 1280, height: 800 });
  page.on('pageerror', e => console.log('[pageerror]', e.message));

  // retro.js より先に、音の出口(destination)への接続を見張る: マスター音量(利得ノード)の出力に、波形を測る部品(Analyser)をつなぐ
  await page.evaluateOnNewDocument(() => {
    window.__taps = [];
    const orig = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (dest) {
      if (typeof AudioDestinationNode !== 'undefined' && dest instanceof AudioDestinationNode) {
        const an = this.context.createAnalyser(); an.fftSize = 2048;
        orig.call(this, an);
        window.__taps.push({ master: !!this.__retroMaster, hasGain: !!this.gain, an: an });
      }
      return orig.apply(this, arguments);
    };
    window.__peak = (ms) => new Promise(res => {
      const end = performance.now() + ms; let peak = 0;
      const buf = new Float32Array(2048);
      (function loop() {
        window.__taps.forEach(t => { t.an.getFloatTimeDomainData(buf); for (let i = 0; i < buf.length; i++) { const v = Math.abs(buf[i]); if (v > peak) peak = v; } });
        if (performance.now() < end) { setTimeout(loop, 30); } else { res(peak); }
      })();
    });
  });

  await page.goto(`http://127.0.0.1:${port}/index.html`);
  await page.evaluate(() => localStorage.clear());
  await page.reload();

  check('はじめは、既定の音量(5)', (await page.evaluate(() => window.retro.getVolume().level)) === 5);
  check('携帯機・作業端末の両方に、音量のボタンがある(消音・−・棒 10 本・+)', await page.evaluate(() => ['vol-gb', 'vol-dev'].every(id => { const b = document.getElementById(id); return b.querySelectorAll('button').length === 3 && b.querySelectorAll('.vb i').length === 10; })));

  // ---- 遊ぶ側 ----
  await page.evaluate(() => window.retro.open({ mode: 'play', lang: 'ja' }));
  await page.evaluate(c => window.retro.startPlay({ cart: c }), cart);
  await sleep(6000);
  const info = await page.evaluate(() => ({ taps: window.__taps.map(t => ({ master: t.master, hasGain: t.hasGain })), vol: window.retro.getVolume() }));
  check('TIC-80 の音が、マスター音量(利得ノード)を通って、出口へ行く', info.taps.length >= 1 && info.taps.every(t => t.master && t.hasGain) && info.vol.masters >= 1, JSON.stringify(info));

  const click = async sel => { await page.click(sel); await sleep(250); };
  for (let i = 0; i < 5; i++) { await click('#vol-gb .vu'); }
  const lv10 = await page.evaluate(() => window.retro.getVolume());
  await sleep(500);
  const peak10 = await page.evaluate(() => window.__peak(2500));
  check('「+」を 5 回押すと、10 段(本来の大きさ)。音楽の音が出ている', lv10.level === 10 && lv10.gain === 1 && peak10 > 0.01, `最大値 ${peak10.toFixed(4)}`);

  for (let i = 0; i < 5; i++) { await click('#vol-gb .vd'); }
  await sleep(500);
  const peak5 = await page.evaluate(() => window.__peak(2500));
  const lv5 = await page.evaluate(() => window.retro.getVolume());
  const ratio5 = peak5 / peak10;
  check('「−」を 5 回押すと、5 段(利得 0.25)。実際の音も、約 1/4 になる', lv5.level === 5 && Math.abs(lv5.gain - 0.25) < 1e-9 && ratio5 > 0.12 && ratio5 < 0.45, `最大値 ${peak5.toFixed(4)} / 10 段 ${peak10.toFixed(4)} = ${ratio5.toFixed(3)}`);

  await click('#vol-gb .vm');
  await sleep(500);
  const peak0 = await page.evaluate(() => window.__peak(1500));
  check('消音ボタンで、0 段(音が出ない)', (await page.evaluate(() => window.retro.getVolume().level)) === 0 && peak0 < 0.0005, `最大値 ${peak0.toFixed(5)}`);
  const muteIcon = await page.$eval('#vol-gb .vm', e => e.textContent);
  await click('#vol-gb .vm');
  check('もう一度押すと、消す前の段(5)に戻る。アイコンも戻る', (await page.evaluate(() => window.retro.getVolume().level)) === 5 && muteIcon === '🔇' && (await page.$eval('#vol-gb .vm', e => e.textContent)) === '🔊');

  // 棒を押すと、その段になる。いまの段の棒をもう一度押すと、1 段下がる
  await page.click('#vol-gb .vb i:nth-child(8)'); await sleep(200);
  check('棒(8 本目)を押すと、8 段', (await page.evaluate(() => window.retro.getVolume().level)) === 8);
  await page.click('#vol-gb .vb i:nth-child(8)'); await sleep(200);
  check('いまの段の棒をもう一度押すと、1 段下がる(7 段)', (await page.evaluate(() => window.retro.getVolume().level)) === 7);
  const barsOn = await page.$$eval('#vol-gb .vb i.on', els => els.length);
  check('棒の表示は、段と同じ本数(7 本)が点く', barsOn === 7, barsOn);

  // キー(遊ぶ側): − / + / PageUp / PageDown / テンキー
  await page.focus('#canvas-play');
  const tap = async k => { await page.keyboard.down(k); await sleep(60); await page.keyboard.up(k); await sleep(120); };
  const level = () => page.evaluate(() => window.retro.getVolume().level);
  await tap('Minus'); const k1 = await level();
  await tap('Equal'); await tap('Equal'); const k2 = await level();
  await tap('PageDown'); const k3 = await level();
  await tap('PageUp'); await tap('NumpadAdd'); const k4 = await level();
  await tap('NumpadSubtract'); const k5 = await level();
  check('キー: − で 1 段下がる / + (Equal)で上がる / PageDown・PageUp / テンキーの + と −', k1 === 6 && k2 === 8 && k3 === 7 && k4 === 9 && k5 === 8, [k1, k2, k3, k4, k5].join(' '));
  for (let i = 0; i < 6; i++) { await tap('Equal'); }
  check('10 段より上には、上がらない', (await level()) === 10);
  for (let i = 0; i < 12; i++) { await tap('Minus'); }
  check('0 段より下には、下がらない', (await level()) === 0);
  await tap('Equal'); await tap('Equal'); await tap('Equal');      // 3 段にしておく(記憶の確認用)

  // ---- 記憶 ----
  const posts = await page.evaluate(() => window.__posts.filter(p => p.name === 'volume').map(p => p.body.level));
  check('変えるたびに、Lua へ(NUI コールバック volume で)段を送る。最後は 3', posts.length >= 10 && posts[posts.length - 1] === 3 && posts.every(v => Number.isInteger(v) && v >= 0 && v <= 10), JSON.stringify(posts.slice(-6)));
  check('ブラウザの記憶(localStorage)にも残る', (await page.evaluate(() => localStorage.getItem('retro_volume'))) === '3');

  // ページを読み直しても(= 画面を閉じて、また開いても)同じ段
  await page.reload();
  check('ページを読み直しても、同じ段(3)で始まる(次に起動したときも維持)', (await level()) === 3);
  await page.evaluate(() => { window.__posts.length = 0; window.retro.open({ mode: 'picker', lang: 'ja', cartridges: [], volume: 8 }); });
  const afterOpen = await level();
  const sent = await page.evaluate(() => window.__posts.filter(p => p.name === 'volume').length);
  check('Lua が記憶していた音量(open の volume = 8)を、画面を開くときに反映する(記憶し直しの送信はしない)', afterOpen === 8 && sent === 0, `段 ${afterOpen} / 送信 ${sent}`);

  // ---- 作業端末 ----
  await page.reload();
  await page.evaluate(() => window.retro.open({ mode: 'dev', lang: 'ja', volume: 5, project: { id: 7, name: 'x', file: 'p7.tic', data: '', company: 'c', readOnly: true, kind: 'code', lock: { modes: ['code'] } } }));
  await sleep(500);
  const before = await page.evaluate(() => document.activeElement && document.activeElement.id);
  await page.click('#vol-dev .vu'); await sleep(200);
  const after = await page.evaluate(() => document.activeElement && document.activeElement.id);
  check('作業端末のボタンでも、音量が変わる(5 → 6)', (await level()) === 6);
  check('ボタンを押しても、キーボードのフォーカスは動かない(TIC-80 のキー入力・日本語入力を邪魔しない)', before === after, `${before} → ${after}`);
  const barsDev = await page.$$eval('#vol-dev .vb i.on', els => els.length);
  check('作業端末の棒の表示も、段と同じ(6 本)', barsDev === 6, barsDev);

  // ---- 英語 ----
  await page.reload();
  await page.evaluate(() => window.retro.open({ mode: 'picker', lang: 'en', cartridges: [] }));
  const titles = await page.$$eval('#vol-gb button', bs => bs.map(b => b.title));
  check('英語: ボタンの説明が英語', titles.join('|') === 'Mute / unmute|Volume down (-)|Volume up (+)', titles.join('|'));

  console.log('\n失敗:', fails);
  try { await browser.close(); } catch (e) {} server.close();
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error('FAIL', e); process.exit(1); });
