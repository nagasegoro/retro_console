// retro_console / web / retro.js
// NUI(FiveM のブラウザ部分)で TIC-80 を動かす。Lua とのやり取りは「メッセージ(受信)」と「fetch(送信 = NUI コールバック)」だけ。
// 普通のブラウザ(開発時の試験)でも動くよう、GetParentResourceName が無いときは、送信内容を window.__posts に溜める。
//
// 【2つのモード】開発する側と、遊ぶ側を、はっきり分ける:
//   dev  : ソフトメーカーが、机の PC で使う。完全版の TIC-80(コンソール・エディタ付き)。作品はサーバーに保存され、カートリッジに書き込める。
//   play : ゲームボーイ風の携帯機。カートリッジを選ぶと、ゲームが「直接」起動する。**コンソール・エディタには入れない作り**にする(下の play の節)。
(function () {
  'use strict';

  var IN_NUI = typeof GetParentResourceName === 'function';
  var posts = window.__posts = [];

  function post(name, body) {
    posts.push({ name: name, body: body });
    if (!IN_NUI) { return Promise.resolve(); }
    return fetch('https://' + GetParentResourceName() + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}),
    }).catch(function () {});
  }

  function toBase64(bytes) {
    var s = '', CH = 0x8000;
    for (var i = 0; i < bytes.length; i += CH) { s += String.fromCharCode.apply(null, bytes.subarray(i, i + CH)); }
    return btoa(s);
  }

  function fromBase64(b64) {
    var s = atob(b64), out = new Uint8Array(s.length);
    for (var i = 0; i < s.length; i++) { out[i] = s.charCodeAt(i); }
    return out;
  }

  function $(id) { return document.getElementById(id); }

  // ---- 言語(RetroConfig.Locale。Lua が open のメッセージで渡す)----
  // 日本語が原文で、T(原文) が訳(無ければ原文のまま)。Lua 側の locales/en.lua と同じ考え方。別の言語は、LANGS に足す。
  var lang = 'ja';
  var LANGS = {
    en: {
      'コード': 'Code', 'スプライト': 'Sprites', 'マップ': 'Map', '効果音': 'SFX', '音楽': 'Music', '絵とマップ': 'Art & Map', '音': 'Sound',
      '作業端末': 'Work terminal',
      '   【閲覧のみ: 保存されません】': '   [read-only: not saved]',
      '   【保存先: このフロッピー】': '   [saved to: this floppy]',
      '   【背景: %s の main】': '   [background: main of %s]',
      '   【編集できる: %s】': '   [editable: %s]',
      '   【使用中: %s】': '   [in use: %s]',
      '%s さん': '%s',
      '使える画面: %s ・ 保存 Ctrl+S ・ 動かす Ctrl+R(止める Esc)': 'Screens: %s · Save: Ctrl+S · Run: Ctrl+R (stop: Esc)',
      'Esc: コンソール/エディタ切替 ・ 閲覧のみです(変更は保存されません)': 'Esc: console/editor · Read-only (changes are not saved)',
      'Esc: コンソール/エディタ切替 ・ 保存: Ctrl+S ・ 保存すると会社のみんなに共有されます': 'Esc: console/editor · Save: Ctrl+S · Saved work is shared with the company',
      'カートリッジが ありません': 'No cartridges', '作: %s': 'By %s', '読み込み中…': 'Loading…',
      '携帯機: ↑↓ でえらんで Enter ・ 閉じる: POWER スイッチ・右上の ✕・Ctrl+Shift+Q・Esc': 'Handheld: ↑↓ to choose, Enter to start · Close: POWER switch, ✕ at the top right, Ctrl+Shift+Q, Esc',
      'Esc: 一時停止 ・ 音量: − / + キーか、下のボタン ・ 閉じる: POWER スイッチ・右上の ✕・Ctrl+Shift+Q': 'Esc: pause · Volume: - / + keys or the buttons below · Close: POWER switch, ✕ at the top right, Ctrl+Shift+Q',
      '音量': 'Volume', '音量を下げる(−)': 'Volume down (-)', '音量を上げる(+)': 'Volume up (+)', '消音(ミュート)・戻す': 'Mute / unmute', '音量 %s / 10': 'Volume %s / 10',
      'カートリッジを えらんでね': 'Choose a cartridge', '↑↓: えらぶ   Enter: スタート': '↑↓: choose   Enter: start',
      '▶ つづける': '▶ Resume', '■ やめる': '■ Quit', '閉じる (Ctrl+Shift+Q)': 'Close (Ctrl+Shift+Q)',
      'プロジェクトのファイル名が不正です': 'Invalid project file name',
      '開発端末 — TIC-80': 'Work terminal — TIC-80',
      '漢字・絵文字は入力できません(ひらがな・カタカナ・英数字だけです)': 'Kanji and emoji cannot be typed (hiragana, katakana and ASCII only)',
      '電源を切る(閉じる)': 'Power off (close)', '電源を切る(保存していない内容は消えます)': 'Power off (unsaved work is lost)',
      '💾 カートリッジに書き込む': '💾 Write to a cartridge', '🔄 最新を取り込む': '🔄 Load the latest',
      'Esc: コンソール/エディタ切替 ・ 保存(save 名前)した作品は自動でサーバーに残ります': 'Esc: console/editor · Works saved with "save name" are kept on the server automatically',
      'カートリッジに書き込む': 'Write to a cartridge', '書き込む作品:': 'Work to write:', 'タイトル(カートリッジの名前):': 'Title (cartridge name):',
      '例: 私のはじめてのゲーム': 'e.g. My first game', '書き込む': 'Write', 'キャンセル': 'Cancel',
      '書き込むと、持ち物に「ゲームカートリッジ」が1つ増えます。': 'A "Game Cartridge" will be added to your inventory.',
    },
  };

  // 訳す。%s は、arg(あれば)に置き換える
  function T(s, arg) {
    var d = LANGS[lang], t = (d && d[s]) || s;
    return arg === undefined ? t : t.replace('%s', function () { return String(arg); });
  }

  // 画面の決まった文(index.html に日本語で書いてあるもの)を、いまの言語にする
  var STATIC = {
    'picker-title': 'カートリッジを えらんでね', 'picker-help': '↑↓: えらぶ   Enter: スタート', 'gb-resume': '▶ つづける', 'gb-quit': '■ やめる',
    'pc-title': '開発端末 — TIC-80', 'publish-btn': '💾 カートリッジに書き込む', 'refresh-btn': '🔄 最新を取り込む',
    'pc-hint': 'Esc: コンソール/エディタ切替 ・ 保存(save 名前)した作品は自動でサーバーに残ります',
    'pub-h': 'カートリッジに書き込む', 'pub-l1': '書き込む作品:', 'pub-l2': 'タイトル(カートリッジの名前):',
    'publish-ok': '書き込む', 'publish-cancel': 'キャンセル', 'publish-note': '書き込むと、持ち物に「ゲームカートリッジ」が1つ増えます。',
  };
  function applyLang(l) {
    lang = LANGS[l] ? l : 'ja';
    Object.keys(STATIC).forEach(function (id) { var el = document.getElementById(id); if (el) { el.textContent = T(STATIC[id]); } });
    var pb = document.getElementById('power-btn'), pd = document.getElementById('power-btn-dev');
    if (pb) { pb.title = T('電源を切る(閉じる)'); }
    if (pd) { pd.title = T('電源を切る(保存していない内容は消えます)'); }
    var cb = document.getElementById('close-btn');
    if (cb) { cb.title = T('閉じる (Ctrl+Shift+Q)'); }
    renderVolume();
    var pt = document.getElementById('publish-title');
    if (pt) { pt.placeholder = T('例: 私のはじめてのゲーム'); }
    document.documentElement.lang = lang;
  }

  var root = $('root'), pcEl = $('pc'), gbEl = $('gb'), hintEl = $('hint');
  var mode = null;          // 'dev' | 'picker' | 'play'
  var started = false;      // TIC-80 を読み込み済みか(一度読み込むと、同じページでは入れ替えできない。閉じるときにページを読み直す)

  function setHint(t) { hintEl.textContent = t; hintEl.hidden = !t; }

  // =============================================================================================================
  // 音量(マスター音量)
  // =============================================================================================================
  // 遊ぶ側も、開発端末(ゲームを動かす・効果音や音楽を試す)も、音は TIC-80 が Web Audio で出す(sokol_audio と miniaudio。どちらも、最後は ctx.destination につなぐ)。
  // そこで、AudioNode.prototype.connect を、TIC-80 を読み込む前に差し替えて、destination へ行く音を、自前のマスター GainNode 経由にする。
  // 音量は 0〜10 の 11 段(10 = TIC-80 本来の大きさ、0 = 消音)。耳には、大きさの比が効くので、利得は (段/10)^2。
  // 記憶: 変えるたびに、Lua(NUI コールバック volume)が、プレイヤーの PC の KVP に保存し、次に開くとき open のメッセージで渡してくる(volume)。
  //       ブラウザでの試験では、localStorage を使う。
  var VOL_MAX = 10, VOL_DEFAULT = 5;
  var vol = VOL_DEFAULT, volBeforeMute = VOL_DEFAULT;
  var volGains = [];

  try {
    var savedLevel = parseInt(window.localStorage.getItem('retro_volume'), 10);
    if (savedLevel >= 0 && savedLevel <= VOL_MAX) { vol = savedLevel; }
  } catch (e) {}
  if (vol > 0) { volBeforeMute = vol; }

  function volGain(level) { var r = level / VOL_MAX; return r * r; }

  function applyVolume() {
    volGains.forEach(function (g) {
      try {
        var t = g.context.currentTime;
        g.gain.cancelScheduledValues(t);
        g.gain.setValueAtTime(g.gain.value, t);
        g.gain.linearRampToValueAtTime(volGain(vol), t + 0.03);       // ぷつっという音が出ないよう、わずかに時間をかけて変える
      } catch (e) { g.gain.value = volGain(vol); }
    });
  }

  (function hookAudio() {
    if (typeof AudioNode === 'undefined' || typeof AudioDestinationNode === 'undefined') { return; }
    var orig = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (dest) {
      if (dest instanceof AudioDestinationNode && !this.__retroMaster) {
        var ctx = this.context, g = ctx.__retroGain;
        if (!g) {
          g = ctx.createGain();
          g.__retroMaster = true;
          g.gain.value = volGain(vol);
          orig.call(g, ctx.destination);
          ctx.__retroGain = g;
          volGains.push(g);
        }
        var args = Array.prototype.slice.call(arguments);
        args[0] = g;
        return orig.apply(this, args);
      }
      return orig.apply(this, arguments);
    };
  })();

  function volumeBoxes() { return [document.getElementById('vol-gb'), document.getElementById('vol-dev')].filter(Boolean); }

  // 音量のボタン(消音・− ・棒 10 本・+)を作る。マウスを押しても、キーボードのフォーカス(TIC-80 の画面・日本語入力の欄)は動かさない
  function buildVolumeUi() {
    volumeBoxes().forEach(function (box) {
      if (box.firstChild) { return; }
      function btn(cls, text, fn) {
        var b = document.createElement('button');
        b.type = 'button'; b.className = cls; b.textContent = text;
        b.addEventListener('mousedown', function (e) { e.preventDefault(); });
        b.addEventListener('click', function (e) { e.preventDefault(); fn(); });
        return b;
      }
      var bars = document.createElement('span');
      bars.className = 'vb';
      for (var k = 1; k <= VOL_MAX; k++) {
        var i = document.createElement('i');
        i.style.height = (0.4 + k * 0.12) + 'em';
        i.setAttribute('data-level', String(k));
        bars.appendChild(i);
      }
      bars.addEventListener('mousedown', function (e) { e.preventDefault(); });
      bars.addEventListener('click', function (e) {
        var lv = parseInt(e.target.getAttribute && e.target.getAttribute('data-level'), 10);
        if (lv) { setVolume(lv === vol ? lv - 1 : lv); }          // 今の段の棒をもう一度押すと、1 段下がる(0 まで)
      });
      box.appendChild(btn('vm', '🔊', function () { setVolume(vol > 0 ? 0 : (volBeforeMute || VOL_DEFAULT)); }));
      box.appendChild(btn('vd', '−', function () { setVolume(vol - 1); }));
      box.appendChild(bars);
      box.appendChild(btn('vu', '+', function () { setVolume(vol + 1); }));
    });
  }

  function renderVolume() {
    buildVolumeUi();
    volumeBoxes().forEach(function (box) {
      var bars = box.querySelectorAll('.vb i');
      for (var k = 0; k < bars.length; k++) { bars[k].className = (k + 1) <= vol ? 'on' : ''; }
      var m = box.querySelector('.vm'), d = box.querySelector('.vd'), u = box.querySelector('.vu');
      m.textContent = vol === 0 ? '🔇' : '🔊';
      m.title = T('消音(ミュート)・戻す');
      d.title = T('音量を下げる(−)');
      u.title = T('音量を上げる(+)');
      box.title = T('音量 %s / 10', vol);
    });
  }

  // 音量を決める(0〜10)。opts.silent = true のときは、記憶しない(Lua から受け取った値を反映するだけ)
  function setVolume(level, opts) {
    level = Math.round(Number(level));
    if (isNaN(level)) { return; }
    vol = Math.max(0, Math.min(VOL_MAX, level));
    if (vol > 0) { volBeforeMute = vol; }
    applyVolume();
    renderVolume();

    if (!(opts && opts.silent)) {
      try { window.localStorage.setItem('retro_volume', String(vol)); } catch (e) {}
      post('volume', { level: vol });
    }
  }

  // 遊ぶ側のキー: − / + (テンキー・PageUp/PageDown も)。JIS 配列の + は Shift+; なので、Shift+; も + とする
  function volumeKey(e) {
    var c = e.code;
    if (c === 'Minus' || c === 'NumpadSubtract' || c === 'PageDown') { return -1; }
    if (c === 'Equal' || c === 'NumpadAdd' || c === 'PageUp' || (c === 'Semicolon' && e.shiftKey)) { return 1; }
    return 0;
  }

  // =============================================================================================================
  // 開発モード(dev)
  // =============================================================================================================
  // 実機(ブラウザ)で確認した事実: コンソールの「save foo」は、ダウンロード(Module.saveAs)ではなく、
  //   仮想ファイル /com.nesbox.tic/TIC-80/foo.tic に書く。コンソールの「dir」「load foo」もここを見る。
  // → サーバーが持つ「この人の作品」を、起動後にここへ書き込み(読み込み)、ここに現れた/変わった .tic を、定期的に調べてサーバーへ送る(保存)。
  var SAVE_DIR = '/com.nesbox.tic/TIC-80';
  var synced = {};          // ファイル名 → 最後にサーバーと合わせたときの「サイズ:更新時刻」

  function listCarts() {
    var out = [];
    try {
      FS.readdir(SAVE_DIR).forEach(function (n) {
        if (!/\.tic$/i.test(n)) { return; }
        var st = FS.stat(SAVE_DIR + '/' + n);
        out.push({ name: n, size: st.size, sig: st.size + ':' + st.mtime.getTime() });
      });
    } catch (e) { /* フォルダがまだ無い */ }
    return out;
  }

  function loadFromServer(carts) {
    // 端末(ブラウザ)に前の人のファイルが残っていても、サーバーの持ち物だけにする
    listCarts().forEach(function (c) { try { FS.unlink(SAVE_DIR + '/' + c.name); } catch (e) {} });
    (carts || []).forEach(function (c) { FS.writeFile(SAVE_DIR + '/' + c.name, fromBase64(c.data)); });
    listCarts().forEach(function (c) { synced[c.name] = c.sig; });      // 読み込んだものは「保存済み」扱い(送り返さない)
  }

  // TIC-80 が覚えているファイル(IndexedDB。名前 = 保存フォルダ)を消す。消し終わったら(または、2 秒たったら)done を呼ぶ
  function clearLocalStore(done) {
    var finished = false;
    function end() { if (!finished) { finished = true; done(); } }
    try {
      var req = indexedDB.deleteDatabase(SAVE_DIR);
      req.onsuccess = end; req.onerror = end; req.onblocked = end;
    } catch (e) { end(); }
    setTimeout(end, 2000);
  }

  var devProject = null;     // 会社のプロジェクト { id, name, file, data, company, readOnly, canPublish }。null = 試験用(旧: carts の一覧を書き込む)

  function syncToServer() {
    if (devProject && devProject.readOnly) { return; }          // 閲覧のみ: 保存しない
    listCarts().forEach(function (c) {
      if (devProject && c.name !== devProject.file) { return; }   // 会社で共有されるのは、プロジェクトのファイルだけ
      if (synced[c.name] === c.sig) { return; }
      synced[c.name] = c.sig;
      var bytes = FS.readFile(SAVE_DIR + '/' + c.name);
      post('saveCart', { name: c.name, size: bytes.length, data: toBase64(bytes) });
    });
  }

  // 実測(ブラウザ): --cmd="load 名前 & edit" で、起動と同時にその作品を読み込んでエディタを開ける。作品のファイルは、
  //   Module.postRun(起動処理の直後・最初のコマの前)で書き込めば間に合う(preRun だと、TIC-80 がフォルダを作り直して消える)。
  //   そのあと、コンソールの「save」(名前なし)で、同じファイルに上書き保存される。
  function writeProject(project) {
    // 端末(ブラウザ)に前の人のファイルが残っていても、このプロジェクトのものだけにする
    listCarts().forEach(function (c) { try { FS.unlink(SAVE_DIR + '/' + c.name); } catch (e) {} });
    FS.writeFile(SAVE_DIR + '/' + project.file, fromBase64(project.data));
    listCarts().forEach(function (c) { synced[c.name] = c.sig; });      // 読み込んだものは「保存済み」扱い(送り返さない)
  }

  // =============================================================================================================
  // 担当ごとの画面の制限(共同開発)
  // =============================================================================================================
  // 担当(コード / 絵とマップ / 音)ごとに、TIC-80 で使ってよい画面(エディタ)を決める。担当外の部品に触って、合成を壊さないため
  // (サーバーも、担当外の部品の変更は保存しない。ここは、うっかり触れないようにするための制限)。
  // TIC-80 の画面の切り替えの入口(src/studio/studio.c で確認): キー = F1〜F5(コード・スプライト・マップ・効果音・音楽)・Alt+1〜5・Alt+`(コンソール)・
  //   Ctrl+PageUp/PageDown(順に切替)・Esc(エディタ→コンソール、コンソール→コード)・F10(メニューバーをキーボードで)、
  //   マウス = 画面上部のメニューバー。ここで、キーを TIC-80 に届く前に止める(capture 段階)。
  //   メニューバーは、(1) 左端の「エディタ切替」(MUSIC など。コンソール・SURF・ゲームメニューへも行ける)(2) EDIT(元に戻す・コピーなど)(3) MENU(その画面専用の操作。
  //   音楽なら、再生・停止・ピアノ/トラッカー・ループ。コードなら、検索・行へ移動など)(4) 右端の TIC-80(NEW・QUIT・OPTIONS など)。
  //   (1) と (4) だけを、TIC-80 の改造(起動オプション --lockbar)で、出さないようにする。(2) と (3) は、その画面で使う機能なので、使える。
  //   透明な板でマウスを止める方法は、(3) まで塞いで再生などが使えなくなるうえ、メニューをマウスで開いたあと矢印キーを押すと、キーボード操作に変わって
  //   左右キーで隣のメニュー((1)(4))へ移れてしまうので、やめた。
  var MODE_FKEY = { F1: 'code', F2: 'sprite', F3: 'map', F4: 'sfx', F5: 'music' };
  var MODE_DIGIT = { Digit1: 'code', Digit2: 'sprite', Digit3: 'map', Digit4: 'sfx', Digit5: 'music' };
  var FKEY_OF = { code: ['F1', 112], sprite: ['F2', 113], map: ['F3', 114], sfx: ['F4', 115], music: ['F5', 116] };
  var MODE_LABEL = { code: 'コード', sprite: 'スプライト', map: 'マップ', sfx: '効果音', music: '音楽' };
  var PART_LABEL = { code: 'コード', gfx: '絵とマップ', sound: '音' };
  var BLOCKED_FKEYS = { F6: 1, F7: 1, F8: 1, F9: 1, F10: 1, F11: 1, F12: 1 };      // CRT・表紙・スクショ・録画・メニューバー・全画面・バトル
  var roleLock = null;      // { modes: [...] }。null = 制限なし(閲覧のみ・旧形式)
  var running = false;      // 「動かしている」(Ctrl+R)間だけ true。Esc で止められるのは、このとき(ほかの Esc は、コンソールに出てしまうので止める)

  function modeAllowed(m) { return !roleLock || roleLock.modes.indexOf(m) >= 0; }

  // true を返したキーは、TIC-80 に渡さない
  function lockBlocks(e) {
    if (!roleLock) { return false; }
    var code = e.code, down = e.type === 'keydown';
    if (MODE_FKEY[code] && !e.altKey && !e.ctrlKey) {              // F1〜F5: 担当の画面だけ
      if (!modeAllowed(MODE_FKEY[code])) { return true; }
      if (down) { running = false; }
      return false;
    }
    if (e.altKey && MODE_DIGIT[code]) {                            // Alt+1〜5
      if (!modeAllowed(MODE_DIGIT[code])) { return true; }
      if (down) { running = false; }
      return false;
    }
    if (e.altKey && (code === 'Backquote' || code === 'Enter')) { return true; }     // コンソール / 全画面
    if (BLOCKED_FKEYS[code]) { return true; }
    if (e.ctrlKey && (code === 'PageUp' || code === 'PageDown')) { return true; }    // 画面の順送り
    if (e.ctrlKey && !e.shiftKey && code === 'KeyQ') { return true; }                // TIC-80 を終了
    if (code === 'Escape') {
      // 改造版 TIC-80(--lockbar)は、エディタで Esc を押しても、コンソールに出ない。そのまま渡す: 開いているメニューを閉じる・コードの検索/行へ移動のバーを閉じる・
      // 動かしているゲームを止める(以前は、Esc を全部止めていたので、メニューを開くと、閉じられなかった)
      if (running && down) { running = false; }
      return false;
    }
    if (down && e.ctrlKey && (code === 'KeyR' || code === 'Enter' || code === 'NumpadEnter')) { running = true; }
    return false;
  }

  // 担当の最初の画面は、TIC-80 の起動オプション --editor=<画面> で、最初から開く(以前は、コードエディタが開いてから、F キーを押したふりで切り替えていたので、
  // 一瞬コードの画面が見えた)。ここでは、いま開いている画面を覚えるだけ(日本語入力を使うのは、コードの画面だけ)
  var bootDone = false;
  function bootMode() {
    if (bootDone || !roleLock) { return; }
    bootDone = true;
    var first = roleLock.modes[0];
    if (first) { tcScreen = first; imeApply(); }
  }

  // どの部品を編集中か・使用中かの説明(タイトルの横に出す)
  function partsText(project) {
    var mine = [], busy = [];
    ['code', 'gfx', 'sound'].forEach(function (p) {
      var s = project.parts && project.parts[p];
      if (!s) { return; }
      if (s.state === 'edit') { mine.push(T(PART_LABEL[p])); }
      else if (s.state === 'locked') { busy.push(T(PART_LABEL[p]) + '(' + T('%s さん', s.holder) + ')'); }
    });
    var t = '';
    if (mine.length) { t += T('   【編集できる: %s】', mine.join('・')); }
    if (busy.length) { t += T('   【使用中: %s】', busy.join('・')); }
    return t;
  }

  var toastTimer = null;
  function toast(text) {
    var el = $('toast');
    el.textContent = text;
    el.hidden = false;
    if (toastTimer) { clearTimeout(toastTimer); }
    toastTimer = setTimeout(function () { el.hidden = true; }, 9000);
  }

  function startDev(opts) {
    if (started) { return; }
    var project = opts.project || null;
    if (project && !/^[A-Za-z0-9_-]+\.tic$/.test(String(project.file))) { post('log', { level: 'error', text: T('プロジェクトのファイル名が不正です') }); return; }   // --cmd に入れるので、厳密に
    started = true;
    mode = 'dev';
    devProject = project;
    pcEl.hidden = false;
    setHint('');       // 開発モードは、画面下の操作バー(pc-bar)に説明があるので、下の細長い表示は出さない
    var canvas = $('canvas-dev');

    if (project) {
      roleLock = project.lock && project.lock.modes && project.lock.modes.length ? { modes: project.lock.modes.slice() } : null;
      // タイトル: 作業端末 — フロッピーの種類 / フロッピーの名前(背景に使っているプロジェクトの main)。main を試すときは「閲覧のみ」
      $('pc-title').textContent = T('作業端末') + ' — ' + project.company + ' / ' + project.name +
        (project.readOnly ? T('   【閲覧のみ: 保存されません】') : T('   【保存先: このフロッピー】')) +
        (project.background ? T('   【背景: %s の main】', project.background) : '') + partsText(project);
      $('publish-btn').hidden = true;         // カートリッジに焼くのは、端末のメニュー(会社・プロジェクトの管理)から
      $('refresh-btn').hidden = true;         // フロッピー方式では、ほかの人と同時に同じファイルを編集しないので、「最新を取り込む」は要らない

      if (roleLock) {          // 担当の画面だけ(切り替えは止める。上部バーの「エディタ切替」と「TIC-80」メニューは、起動オプション --lockbar で出さない)
        tcScreen = lastEditor = roleLock.modes[0];          // 最初から、担当の最初の画面で開く(--editor)。日本語入力の入力欄は、コードの画面のときだけ
        $('pc-hint').textContent = T('使える画面: %s ・ 保存 Ctrl+S ・ 動かす Ctrl+R(止める Esc)',
          roleLock.modes.map(function (m) { return T(MODE_LABEL[m]) + '(' + FKEY_OF[m][0] + ')'; }).join('・'));
      } else {
        $('pc-hint').textContent = project.readOnly
          ? T('Esc: コンソール/エディタ切替 ・ 閲覧のみです(変更は保存されません)')
          : T('Esc: コンソール/エディタ切替 ・ 保存: Ctrl+S ・ 保存すると会社のみんなに共有されます');
      }

      if (project.note) { toast(project.note); }
    }

    // 起動の直後の数コマは、TIC-80 の文字だけの画面(コンソール)。見せない: 編集画面を開く合図(>edit)が出るまで、画面を透明にしておく。
    // (display:none や visibility:hidden だと、フォーカスを置けないので、opacity で。合図が出なかったときのために、6 秒たったら必ず出す)
    var devShown = !project;
    function showDevCanvas() { if (!devShown) { devShown = true; canvas.style.opacity = ''; } }
    if (project) { canvas.style.opacity = '0'; setTimeout(showDevCanvas, 6000); }

    window.Module = {
      canvas: canvas,
      // --lockbar = 上部バーの「エディタ切替」と「TIC-80」メニューを出さない / --editor = 最初の edit で開く画面(担当の最初の画面)。どちらも、このリソースの改造版 TIC-80 の機能
      arguments: project ? ['--skip'].concat(roleLock ? ['--lockbar', '--editor=' + roleLock.modes[0]] : [], ['--cmd=load ' + project.file + ' & edit']) : [],
      print: function (t) {
        post('log', { level: 'print', text: String(t) });
        if (String(t).trim() === '>edit') {          // 編集画面が開く合図
          if (roleLock) { bootMode(); }
          setTimeout(showDevCanvas, 150);            // 画面が切り替わるのを 1〜2 コマ待ってから見せる
        }
      },
      printErr: function (t) { post('log', { level: 'error', text: String(t) }); },
      // 「get」コマンド(ブラウザへダウンロード)は Module.saveAs(blob, 名前) を呼ぶ。ダウンロードにはせず、サーバーへ送る。
      saveAs: function (blob, name) {
        if (devProject && devProject.readOnly) { return; }
        blob.arrayBuffer().then(function (buf) {
          var bytes = new Uint8Array(buf);
          post('saveCart', { name: String(name), size: bytes.length, data: toBase64(bytes) });
        });
      },
      postRun: [function () {
        if (project) {
          writeProject(project);
          post('ready', { mode: 'dev', project: project.id, file: project.file, readOnly: !!project.readOnly, ua: navigator.userAgent, webgl2: !!document.createElement('canvas').getContext('webgl2'), audio: typeof (window.AudioContext || window.webkitAudioContext), dpr: window.devicePixelRatio, size: window.innerWidth + 'x' + window.innerHeight });
          setInterval(syncToServer, 1500);
          return;
        }

        // 試験用(旧): 起動直後は、保存フォルダの準備(設定ファイル config.tic の作成)が終わっていない。出来るのを待ってから書き込む
        var tries = 0;
        var t = setInterval(function () {
          tries++;
          var ready = false;
          try { ready = FS.readdir(SAVE_DIR + '/.local').length > 0; } catch (e) {}
          if (ready || tries > 100) {
            clearInterval(t);
            loadFromServer(opts.carts);
            post('ready', { mode: 'dev', carts: listCarts().map(function (c) { return c.name; }), tries: tries, ua: navigator.userAgent, webgl2: !!document.createElement('canvas').getContext('webgl2'), audio: typeof (window.AudioContext || window.webkitAudioContext), dpr: window.devicePixelRatio, size: window.innerWidth + 'x' + window.innerHeight });
            setInterval(syncToServer, 1500);
          }
        }, 100);
      }],
      onAbort: function (why) { post('log', { level: 'abort', text: String(why) }); },
    };

    // TIC-80 は、ファイルをブラウザの IndexedDB に覚えていて、次の起動の最初に読み戻す。読み戻しは、こちらが書いた同じ名前のファイルを、古い中身で上書きする
    // (実測: 同じファイル名で、古い絵 → 直した絵 の順に開くと、直した絵が古いものに戻った)。正本はサーバーなので、起動の前に、ブラウザの記憶を消す
    // (前のプレイヤーのファイルが、この端末に残る心配もなくなる)。
    clearLocalStore(function () { loadScript('tic80.js'); });
    canvas.focus();
  }

  // ---- カートリッジへの書き込み(作品 → カートリッジのアイテム) ----
  var modal = $('publish-modal');

  function openPublish() {
    var sel = $('publish-name');
    sel.innerHTML = '';
    var proj = $('publish-project');

    if (devProject) {                                   // 会社のプロジェクト: 書き込むのは、いま開いているプロジェクト
      sel.hidden = true; proj.hidden = false; proj.textContent = devProject.company + ' / ' + devProject.name;
      $('publish-title').value = devProject.name;       // タイトルの初期値はプロジェクト名
    } else {
      sel.hidden = false; proj.hidden = true;
      var names = listCarts().map(function (c) { return c.name; });
      if (!names.length) { setHint('作品がありません。コンソールで save 名前 と打って、先に保存してください'); return; }
      names.forEach(function (n) { var o = document.createElement('option'); o.value = n; o.textContent = n; sel.appendChild(o); });
      $('publish-title').value = '';
    }

    modal.hidden = false;
    $('publish-title').focus();
  }

  function closePublish() { modal.hidden = true; var c = $('canvas-dev'); if (c) { c.focus(); } }

  $('publish-btn').addEventListener('click', openPublish);
  $('publish-cancel').addEventListener('click', closePublish);
  $('publish-ok').addEventListener('click', function () {
    var name = devProject ? devProject.file : $('publish-name').value, title = $('publish-title').value.trim();
    if (!name || !title) { setHint('作品とタイトルを入れてください'); return; }
    syncToServer();                                   // 最新の作品を、先にサーバーへ送る(順番は保たれる)
    post('publish', { name: name, title: title });
    closePublish();
    setHint('カートリッジに書き込みました。持ち物を確認してください');
  });

  // =============================================================================================================
  // 遊ぶモード(play): カートリッジ選択 → ゲームが直接起動
  // =============================================================================================================
  var pickerEl = $('picker'), pickerList = $('picker-list');
  var cartridges = [], selIndex = 0;

  function renderPicker() {
    pickerList.innerHTML = '';
    if (!cartridges.length) {
      var li = document.createElement('li'); li.textContent = T('カートリッジが ありません'); pickerList.appendChild(li); return;
    }
    cartridges.forEach(function (c, i) {
      var li = document.createElement('li');
      li.className = i === selIndex ? 'sel' : '';
      li.textContent = (i === selIndex ? '▶ ' : '  ') + c.title;
      if (c.author) { var s = document.createElement('small'); s.textContent = T('作: %s', c.author); li.appendChild(s); }
      li.addEventListener('click', function () { selIndex = i; renderPicker(); chooseCartridge(); });
      pickerList.appendChild(li);
    });
  }

  function chooseCartridge() {
    var c = cartridges[selIndex];
    if (!c) { return; }
    pickerEl.hidden = true;
    setHint(T('読み込み中…'));
    post('play', { cartId: c.cartId, slot: c.slot });      // → Lua → サーバー(持っているか検査)→ メッセージ 'play' が戻る
  }

  function openPicker(opts) {
    mode = 'picker';
    gbEl.hidden = false;
    cartridges = opts.cartridges || [];
    selIndex = 0;
    pickerEl.hidden = false;
    renderPicker();
    setHint(T('携帯機: ↑↓ でえらんで Enter ・ 閉じる: POWER スイッチ・右上の ✕・Ctrl+Shift+Q・Esc'));
  }

  // ---- ゲームの起動 ----
  // 実測(ブラウザ): カートを引数 ['cart.tic'] で渡すと、コンソールを出さずにゲームが直接動く。
  // 引数のカート名は「HTTP の URL」として取得される(FS には書いても読まない)→ 通信を、メモリ上のカート(Blob)に差し替える。
  function installCartRedirect(bytes) {
    var blobUrl = URL.createObjectURL(new Blob([bytes], { type: 'application/octet-stream' }));
    var xo = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, url) {
      var rest = Array.prototype.slice.call(arguments, 2);
      if (String(url).slice(-8) === 'cart.tic') { url = blobUrl; }
      return xo.apply(this, [m, url].concat(rest));
    };
    var fo = window.fetch;
    window.fetch = function (url) {
      var rest = Array.prototype.slice.call(arguments, 1);
      if (String(url).slice(-8) === 'cart.tic') { url = blobUrl; }
      return fo.apply(this, [url].concat(rest));
    };
  }

  // 【遊ぶ側がコンソールに入れないようにする】(実測: TIC-80 の Esc メニューの「CLOSE GAME」を選ぶと、普通のコンソールに入れてしまう。
  //  公式のプレイヤー専用ビルドでも同じ。無料版には、コンソールを無くす設定が無い)
  //  → (1) Esc は TIC-80 に渡さず、自前の一時停止メニュー(つづける/やめる)を出す。
  //    (2) キーは、ゲームパッド相当の許可リストだけを TIC-80 に渡す(コンソールに落ちても、文字を打てない)。
  var ALLOW = { ArrowUp: 1, ArrowDown: 1, ArrowLeft: 1, ArrowRight: 1, KeyZ: 1, KeyX: 1, KeyA: 1, KeyS: 1, KeyQ: 1, KeyW: 1, KeyE: 1, KeyD: 1, KeyF: 1, Space: 1, Tab: 1, ShiftLeft: 1, ShiftRight: 1 };
  var menuEl = $('gb-menu'), menuIndex = 0;
  var menuButtons = [$('gb-resume'), $('gb-quit')];

  function menuRender() { menuButtons.forEach(function (b, i) { b.className = i === menuIndex ? 'sel' : ''; }); }
  function menuToggle(on) { menuEl.hidden = !on; if (on) { menuIndex = 0; menuRender(); } else { $('canvas-play').focus(); } }

  $('gb-resume').addEventListener('click', function () { menuToggle(false); });
  $('gb-quit').addEventListener('click', function () { close(); });

  function startPlay(opts) {
    if (started) { return; }
    started = true;
    mode = 'play';
    gbEl.hidden = false;
    pickerEl.hidden = true;
    setHint(T('Esc: 一時停止 ・ 音量: − / + キーか、下のボタン ・ 閉じる: POWER スイッチ・右上の ✕・Ctrl+Shift+Q'));

    var bytes = fromBase64(opts.cart);
    installCartRedirect(bytes);
    var canvas = $('canvas-play');

    window.Module = {
      canvas: canvas,
      // --skip: TIC-80 の起動アニメ(縦じま)を飛ばす。実測: これで、「TIC-80 tiny computer / version / URL」の文字も、「loading cart...」も、
      //   画面に描かれなくなる(暗い液晶 → すぐゲーム。全コマを記録して確認: tools/browser_test/probe_boot_cast.js)。遊ぶ側は、TIC-80 の文字を見せない。
      arguments: ['cart.tic', '--skip'],
      print: function (t) { post('log', { level: 'print', text: String(t) }); },
      printErr: function (t) { post('log', { level: 'error', text: String(t) }); },
      postRun: [function () {
        post('ready', { mode: 'play', ua: navigator.userAgent, webgl2: !!document.createElement('canvas').getContext('webgl2'), audio: typeof (window.AudioContext || window.webkitAudioContext), size: window.innerWidth + 'x' + window.innerHeight });
      }],
      onAbort: function (why) { post('log', { level: 'abort', text: String(why) }); },
    };

    loadScript('tic80.js');      // 携帯機も、開発端末と同じ TIC-80(Lua 専用・カナ対応の改造版。約 1.4 MB)
    canvas.focus();
  }

  // =============================================================================================================
  // 共通: 読み込み・開く・閉じる・キー
  // =============================================================================================================
  function loadScript(src) {
    var s = document.createElement('script');
    s.src = src;
    s.onerror = function () { post('log', { level: 'error', text: src + ' を読み込めません' }); };
    document.body.appendChild(s);
  }

  function close() {
    post('close', {});
    // TIC-80 の実行を途中で止める手段が無いので、ページごと読み直して、初期状態(何も動いていない)に戻す。(音も止まる)
    location.reload();
  }

  $('close-btn').addEventListener('click', close);
  // 電源スイッチ(携帯機の枠と、作業端末の下の操作バーの両方)。✕ と同じく、押すとゲームを終了して画面を閉じる
  ['power-btn', 'power-btn-dev'].forEach(function (id) {
    $(id).addEventListener('click', function () { $(id).classList.add('off'); close(); });
  });

  // キー: キャプチャ段階(TIC-80 より先)で処理する
  function onKey(e) {
    // 閉じる専用のキー(Ctrl+Shift+Q)。どのモードでも使える
    if (e.type === 'keydown' && e.ctrlKey && e.shiftKey && (e.key === 'Q' || e.key === 'q')) { e.preventDefault(); e.stopImmediatePropagation(); close(); return; }

    // 自分で送った「キーを押したふり」は、そのまま TIC-80 に渡す(担当の最初の画面に切り替えるためのもの)
    if (e.__retro) { return; }

    // 日本語入力(IME)で変換している間のキー(変換の Enter・Space・矢印など)は、IME のもの。TIC-80 に渡すと、確定の Enter が改行になってしまう。
    // (止めるのは「伝わり方」だけ。preventDefault はしないので、IME はそのまま働く。IME の確定した文字は、下の imePush で別に渡す)
    if (e.isComposing || e.keyCode === 229) { e.stopImmediatePropagation(); return; }

    // 書き込みの入力欄が開いている間: TIC-80 には渡さない(止めるのは「伝わり方」だけ。preventDefault はしないので、
    // 入力欄には、文字がそのまま入る。日本語入力も使える)。TIC-80 は、キーを window で先取りして preventDefault するため、
    // 入力欄の側で止めても間に合わない。この処理は TIC-80 の読み込みより前に登録してあるので、先に動く。
    if (!modal.hidden) {
      if (e.type === 'keydown' && e.code === 'Escape') { closePublish(); }
      e.stopImmediatePropagation();
      return;
    }

    var wasRunning = running;
    if (mode === 'dev' && roleLock && lockBlocks(e)) {          // 担当外の画面への切り替え・コンソール・メニューバーなど
      e.preventDefault(); e.stopImmediatePropagation();
      return;
    }
    if (mode === 'dev') { trackScreen(e, wasRunning); }         // いま TIC-80 のどの画面か(日本語入力を使うのは、コードの画面だけ)

    if (mode === 'picker') {
      if (e.type === 'keydown') {
        if (e.code === 'ArrowUp') { selIndex = Math.max(0, selIndex - 1); renderPicker(); }
        else if (e.code === 'ArrowDown') { selIndex = Math.min(cartridges.length - 1, selIndex + 1); renderPicker(); }
        else if (e.code === 'Enter' || e.code === 'NumpadEnter') { chooseCartridge(); }
        else if (e.code === 'Escape') { close(); }
      }
      e.preventDefault(); e.stopImmediatePropagation();
      return;
    }

    if (mode === 'play') {
      var vk = volumeKey(e);
      if (vk) {                                   // 音量(− / + )。ゲームには渡さない
        if (e.type === 'keydown') { setVolume(vol + vk); }
        e.preventDefault(); e.stopImmediatePropagation();
        return;
      }

      if (e.code === 'Escape') {
        if (e.type === 'keydown' && !e.repeat) { menuToggle(menuEl.hidden); }
        e.preventDefault(); e.stopImmediatePropagation();
        return;
      }

      if (!menuEl.hidden) {                                   // 一時停止メニューが出ている間は、メニューだけが操作を受ける
        if (e.type === 'keydown') {
          if (e.code === 'ArrowUp' || e.code === 'ArrowDown') { menuIndex = 1 - menuIndex; menuRender(); }
          else if (e.code === 'Enter' || e.code === 'KeyZ') { menuButtons[menuIndex].click(); }
        }
        e.preventDefault(); e.stopImmediatePropagation();
        return;
      }

      if (!ALLOW[e.code]) { e.preventDefault(); e.stopImmediatePropagation(); }      // 許可リスト以外は、TIC-80 に渡さない
    }
  }

  ['keydown', 'keyup', 'keypress'].forEach(function (t) { window.addEventListener(t, onKey, true); });

  // ---- 日本語入力(IME)→ TIC-80 ----
  // TIC-80 は、キーを押して出る文字(keypress)しか読まず、IME の変換中の文字は読めない。そこで、画面の見えない入力欄(#ime-sink)にフォーカスを置いて
  // IME を働かせ、確定した文字だけを keypress として TIC-80 に渡す。改造した TIC-80 は、ひらがな・カタカナ・全角英数・半角カナを、
  // 自分のカナのコードページ(0x80〜0xFF)に直して、エディタに入れる。(tools/tic80/README.md)
  var imeSink = $('ime-sink');
  var imeQueue = [];
  var imeTimer = null;

  // TIC-80 が 1 コマ(1/60 秒)に読める文字は 1 つ。それより遅い、毎秒 約 50 文字で渡す(長く確定されても、取りこぼさない)
  function imePump() {
    for (var n = 0; n < 4 && imeQueue.length; n++) {
      var cp = imeQueue.shift();
      var ev = new KeyboardEvent('keypress', { charCode: cp, keyCode: 0, which: cp, key: String.fromCodePoint(cp), bubbles: true, cancelable: true });
      ev.__retro = true;
      window.dispatchEvent(ev);
    }
    if (!imeQueue.length && imeTimer) { clearInterval(imeTimer); imeTimer = null; }
  }

  // 打てる文字: ASCII、ひらがな・カタカナ・記号(U+3000〜30FF)、全角英数・半角カナ(U+FF01〜FF9F)、♪♥★○●■
  function imeTypable(cp) {
    return cp < 0x80 || (cp >= 0x3000 && cp <= 0x30FF) || (cp >= 0xFF01 && cp <= 0xFF9F) || cp === 0x266A || cp === 0x2665 || cp === 0x2605 || cp === 0x25CB || cp === 0x25CF || cp === 0x25A0;
  }

  function imePush(text) {
    var dropped = false;
    text = String(text || '');
    for (var i = 0; i < text.length;) {
      var cp = text.codePointAt(i);
      i += cp > 0xFFFF ? 2 : 1;
      if (cp < 0x20) { continue; }
      if (imeTypable(cp)) { imeQueue.push(cp); } else { dropped = true; }
    }
    if (dropped) { toast(T('漢字・絵文字は入力できません(ひらがな・カタカナ・英数字だけです)')); }
    if (!imeTimer && imeQueue.length) { imeTimer = setInterval(imePump, 80); imePump(); }
  }

  if (imeSink) {
    imeSink.addEventListener('compositionend', function (e) { imePush(e.data); setTimeout(function () { imeSink.value = ''; }, 0); });
    imeSink.addEventListener('input', function (e) { if (!e.isComposing) { imeSink.value = ''; } });          // IME が切れているとき、普通に打った文字は TIC-80 が keypress で受け取る。入力欄には溜めない
    imeSink.addEventListener('paste', function (e) { e.preventDefault(); });                                      // 貼り付けは、TIC-80 自身の Ctrl+V が受け持つ(UTF-8 → カナのコードページに直す)
    // 開発端末の画面にフォーカスが来たら、(日本語を打つ画面なら)入力欄に移す。IME は、入力欄にフォーカスがあるときだけ働く。キーは window で受けるので、TIC-80 には影響しない
    $('canvas-dev').addEventListener('focus', function () { imeApply(); });
  }

  // いま TIC-80 のどの画面か。日本語入力(IME)を働かせるのは、コードの画面で、ゲームを動かしていないときだけ。
  // それ以外(ゲームを動かしている間・スプライト・マップ・効果音・音楽の画面)では、IME が働くと、Z・X などのキーが IME に取られて、反応しなくなる
  // (矢印キーだけは、IME が取らない)。キーが IME に取られない状態 = 入力欄にフォーカスを置かない(ふつうの画面に戻す)。
  var tcScreen = 'code', lastEditor = 'code';

  function imeWanted() {
    return mode === 'dev' && modal.hidden && !running && tcScreen === 'code';
  }

  function imeApply() {
    if (!imeSink) { return; }
    if (imeWanted()) {
      if (document.activeElement !== imeSink) { imeSink.focus({ preventScroll: true }); }
    } else if (document.activeElement === imeSink) {
      $('canvas-dev').focus({ preventScroll: true });
    }
  }

  // キーから、画面の移り変わりを追う(F1〜F5・Alt+1〜5 = 画面の切替、Ctrl+R / Ctrl+Enter = 動かす、Esc = 止める / コンソールとの行き来)
  function trackScreen(e, wasRunning) {
    if (e.type !== 'keydown') { return; }
    var code = e.code;
    if (!e.ctrlKey && !e.altKey && MODE_FKEY[code]) { tcScreen = MODE_FKEY[code]; running = false; }
    else if (e.altKey && MODE_DIGIT[code]) { tcScreen = MODE_DIGIT[code]; running = false; }
    else if (e.ctrlKey && (code === 'KeyR' || code === 'Enter' || code === 'NumpadEnter')) { running = true; }
    else if (code === 'Escape') {
      if (wasRunning) { running = false; }
      else if (roleLock) { /* 担当の制限があるときは、Esc でコンソールに出ない(--lockbar)。画面は変わらない */ }
      else if (tcScreen === 'console') { tcScreen = lastEditor; }
      else { lastEditor = tcScreen; tcScreen = 'console'; }
    }
    // フォーカスの切り替えは、キーを TIC-80 が受け取ったあとにする。すぐに切り替えると、TIC-80 が「ウィンドウから外れた」と受け取って、
    // 押しているキーの状態を全部消してしまい、Ctrl+R などが無かったことになる(実測)。
    setTimeout(imeApply, 150);
  }

  function open(d) {
    if (typeof d.volume === 'number') { setVolume(d.volume, { silent: true }); }
    applyLang(d.lang);
    startBeat();
    root.hidden = false;
    if (d.mode === 'dev') { startDev(d); }
    else if (d.mode === 'picker') { openPicker(d); }
  }

  window.addEventListener('message', function (ev) {
    var d = ev.data || {};
    if (d.type === 'open') { open(d); }
    else if (d.type === 'play') { startPlay(d); }
    else if (d.type === 'toast') { toast(String(d.text || '')); }
    else if (d.type === 'close') { location.reload(); }
  });

  // 「最新を取り込む」: ほかの人が更新した部品を、自分の画面に反映する(いったん閉じて、開き直す。保存していない変更は消えるので、保存してから押す)
  $('refresh-btn').addEventListener('click', function () {
    syncToServer();
    post('refresh', {});
  });

  // 開発用(普通のブラウザ): ?dev / ?play を付けて開くと、すぐ起動する(?play は、work/ のカートを使う試験用に window.retro から呼ぶ)
  if (!IN_NUI && /[?&]dev\b/.test(location.search)) { open({ mode: 'dev', carts: [] }); }

  // 「生きています」の知らせ(1 秒ごと。画面が開いている間だけ)。ゲームが固まる(無限ループなど)と止まり、Lua 側が操作を取り戻す。(posts には溜めない)
  // 1 秒ごとの合図は Web Worker(別スレッド)が出す。ページのタイマーは、ウィンドウが背景に回ると絞られることがある(Chromium は、隠れて 5 分たつと 1 分に 1 回)ので、
  // 「見ているだけ・放置」で知らせが途絶えて、誤って閉じられないようにするため。合図を受けて知らせを送るのは、ページ本体(メッセージの処理は、絞られない)。
  // ページが固まると、メッセージを処理できないので、知らせは止まる。Worker が動かない環境では、ページのタイマーに戻す(3 秒以内に最初の合図が来なければ)。
  // (画面を開くまでは、何も動かさない: 開いたときに startBeat() を呼ぶ。閉じるときは、ページごと読み直すので、止まる)
  var beatStarted = false;

  function startBeat() {
    if (!IN_NUI || beatStarted) { return; }
    beatStarted = true;
    var sendBeat = function () {
      if (mode) {
        fetch('https://' + GetParentResourceName() + '/beat', { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: '{}' }).catch(function () {});
      }
    };
    var timerFallback = function () { setInterval(sendBeat, 1000); };

    try {
      var beatWorker = new Worker(URL.createObjectURL(new Blob(['setInterval(function () { postMessage(1); }, 1000);'], { type: 'text/javascript' })));
      var workerAlive = false;
      beatWorker.onmessage = function () { workerAlive = true; sendBeat(); };
      beatWorker.onerror = function () { if (!workerAlive) { workerAlive = true; timerFallback(); } };
      setTimeout(function () { if (!workerAlive) { workerAlive = true; beatWorker.terminate(); timerFallback(); } }, 3000);
    } catch (e) {
      timerFallback();
    }
  }

  renderVolume();

  window.retro = { open: open, startPlay: startPlay, close: close, post: post, toBase64: toBase64, fromBase64: fromBase64, syncToServer: syncToServer, listCarts: listCarts, setVolume: setVolume, getVolume: function () { return { level: vol, gain: volGain(vol), masters: volGains.length }; } };
})();
