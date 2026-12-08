# retro_console(レトロ携帯機)

[TIC-80](https://tic80.com)(MIT)を NUI で動かす、FiveM 用のレトロ携帯ゲーム機です。

動画
https://x.com/nagasegoro/status/2129526662740213960/video/1

プレイヤーは **ゲーム会社** をつくり、**担当ごとの作業端末**(コード / 絵とマップ / 音楽)で一緒にゲームを作ります。作業は **フロッピー**(アイテム)に入れて持ち歩き、プロジェクトの **main** に反映し、**カートリッジ**(アイテム)に焼いて、**携帯機**(アイテム。両手で持つ動きと自作の小道具つき)で遊びます。

English: [README.md](README.md)

> **状況(v0.6.0)** — Qbox + ox_inventory: サーバー側の処理は自動試験(FiveM の偽物 + 本物の MariaDB)で確認し、実サーバーでも起動と DB の更新を確認しました。**最新版のゲーム内の操作(端末・メニュー・フロッピー)は確認中です。** QBCore・ESX の bridge は **実験的(未検証)**、MySQL 8 も **未検証**(MariaDB 12 のみ)です。

## 特長

- **会社が制作物を所有** — プロジェクト・main の履歴・カートリッジは会社のもの。会社の外の人は開けません。
- **「作る側」を使える人** — 既定は「会社のメンバー **かつ** 設定した職業の人」(`Access`)。遊ぶだけなら、どちらも不要です。
- 担当ごとに 3 つの端末。TIC-80 も、その担当の画面(コード / スプライト+マップ / 効果音+音楽)だけ使えるので、合成で他の担当の部品を壊しません。
- フロッピー(作業ファイル)はプロジェクトと独立。main への **反映(push)** は、そのフロッピーの担当の人だけ(社長は全部)。食い違いは確認。main の履歴を残し、社長が戻せます。
- カートリッジは main から焼きます。クレジットは反映した人たち。管理者はカートリッジを無効化・削除できます。
- 管理者コマンド・記録(コンソール+DB)・Discord Webhook(任意)・exports / イベント。
- フレームワークの自動判別(`bridge/`)、`ox_target` は任意。

## 必要なもの

| | |
|---|---|
| 必須 | OneSync、[oxmysql](https://github.com/overextended/oxmysql)、[ox_lib](https://github.com/overextended/ox_lib)、[ox_inventory](https://github.com/overextended/ox_inventory) |
| フレームワーク(自動判別) | **Qbox(`qbx_core`)** = 動作確認済み。`qb-core`・`es_extended` = 実験的。無し = *standalone*(職業なし。ACE `retro_console.use` で許可) |
| 任意 | `ox_target`(無ければ **E** キーで使う) |
| データベース | MariaDB(12.3 で確認)。表は自動で作られます(接頭辞 `retro_`)。 |

## 導入

1. **リソースを用意**。カナに対応した TIC-80 の改造版(`web/tic80.js`・`web/tic80lua.wasm`)は、リソースに入っています。ほかに取ってくるものはありません。(作り直し方: `tools/tic80/README.md`)
2. **`resources/` に置く**(フォルダ名は自由。`retro_console` を推奨)。
3. **アイテム** — [`install/ox_inventory/items.ja.lua`](install/ox_inventory/items.ja.lua)(英語版は `items.lua`)を `ox_inventory/data/items.lua` に貼り付け、`assets/icons/*.png` を `ox_inventory/web/images/` にコピー。アイテム名を変えるときは、`config.lua` の `Items` も同じに。
4. **職業**(既定の動き) — `config.lua` の `Access.Jobs` と同じ名前の職業(既定 `softmaker`)をつくります。Qbox の例: [`install/jobs/qbox_jobs.lua`](install/jobs/qbox_jobs.lua)。市役所で就けるようにするには、`qbx_cityhall` の `employment.jobs` に 1 行足します([`install/jobs/qbox_cityhall.lua`](install/jobs/qbox_cityhall.lua)。グレード 0 で就きます)。他のフレームワークは、いつもの方法で。職業を使わないなら `Access.Mode = 'company'`、または、プレイヤーに ACE `retro_console.use` を与えます。
5. **server.cfg** — [`install/server.cfg.example`](install/server.cfg.example) を参照。`oxmysql`・`ox_lib`・`ox_inventory` のあとに `ensure retro_console`。`add_ace group.admin retro_console.admin allow`。
6. **端末の場所** — 端末(`office` = 会社端末、`code`、`gfx`、`sound`)は **ポイント**です: 物は出さず、指定した位置に **ALT(ox_target)のメニュー**だけを置きます。机や画面は、ハウジング・MLO など、サーバーが用意したものを使います。同じ種類を、何か所に置いてもかまいません。
   - **ゲーム内で、管理者が置く(おすすめ)**: **置きたい場所(家の中の机など)を見て** `retro_terminal_point code`(`gfx`・`sound`・`office` も)。照準の当たった場所(高さも)が保存されます。何にも当たらなければ、目の前 1m。確認は `retro_terminal_show`(30 秒、球と種類の名前を表示)、外すのは `retro_terminal_remove`(見て使うか、4m 以内)、一覧は `retro_terminal_list`。位置はデータベースに保存され、再起動は要りません。
   - **または `config.lua` に書く**: `Terminals = { { kind = 'code', x = 100.0, y = 200.0, z = 31.5 }, ... }`(高さ `z` が大事: 距離は高さも入れて測るので、階が違うポイントは使えません)。初期値は**空**です。コマンドで最初に置いたとき、`config.lua` の初期値は使われなくなります。`retro_terminal_reset yes` で初期値に戻せます。
   - ox_target が要ります(`Interact = 'auto'`。無ければ、2m 以内で E キー)。ふだんは、ポイントに何も描きません(浮かぶ文字もありません)。
7. 言語は、サーバーの `setr ox:locale` に従います(日本語・英語。ほかの言語は英語)。サーバーを起動。コンソールに `[retro_console] フレームワーク: qbox / インベントリ: ox_inventory` と出れば、自動判別できています。DB の表は、自動で作られ・更新されます。
8. プレイヤーに職業を与え、携帯機は `retro_give <ID>`(コンソール・管理者)か `/giveitem` で渡します。

## 遊び方

1. ゲーム開発の職業の人が、**会社端末**の **会社管理メニュー**(*会社をつくる*)で会社を作り、近くの人を招待します(社長)。社長は、メンバーの **担当**(main に反映できる部品)を決めます。会社端末には、2 つのメニューがあります: **会社管理メニュー**(会社をつくる・メンバー・プロジェクト(新しく作る・コピー・履歴・削除)・会社の倉庫)と、**ロム作成メニュー**(プロジェクトの main をカートリッジに焼く)。
2. 端末で **フロッピー**(作業ファイル)をつくる/開く → その担当のエディタだけが開きます。`Ctrl+S` でフロッピーに保存。フロッピーのメニューから、**名前の変更**と**消去(フォーマット)**ができます(`Floppy.ReturnOnDelete = true` なら、消すと空のフロッピーが戻ります)。プロジェクトの `main` を背景にして、ゲーム全体を動かして確かめることもできます。
3. フロッピーを **main に反映(push)**(担当が合うときだけ)。**取り出し(pull)** は、main の部品を新しいフロッピーに。**main を試す** は、ゲーム全体を閲覧のみで動かします。
4. **ロム作成メニュー**で、main を **カートリッジに焼く**(`studio` プリセットでは、会社端末でだけ)。**携帯機** を持っている人は、カートリッジを使って遊べます。
5. **音量**: 携帯機の枠(右下)と、作業端末の下の操作バーに、**音量のボタン**(消音・−・棒 10 本・+)があります。携帯機では、**− / +** キー(PageUp/PageDown・テンキーも)でも変えられます。音量(0〜10)は、**プレイヤーの PC に記憶**されます(リソースの KVP)。次に起動しても、同じ音量です。決めるまでは、`DefaultVolume`(既定 5)です。

## 開発会社の流れ(任意。`Preset = 'studio'`)

方針: **標準の Qbox / ox_inventory の機能があるものは、標準を使う**。このリソースは、標準に無いものだけを足します。`config.lua` の `Preset = 'studio'`(`'none'` なら、何も要りません)にすると、次の流れになります。

1. **市役所**(`qbx_cityhall`): ゲーム開発者の職に就く(導入の 4 を参照)。
2. **会社端末**(`retro_terminal_point office`): 会社は、ここでだけ作れます(`Company.FoundAt = 'office'`。サーバーが確認)。費用は `Company.FoundFee`(現金)。
3. **クラフト台**(ox_inventory の標準のクラフト台 = `data/crafting.lua`。例: [`install/ox_inventory/crafting_example.lua`](install/ox_inventory/crafting_example.lua)): 材料を集めて、**空のフロッピー**(`retro_blank_floppy`)と**空のカートリッジ**(`retro_blank_cartridge`)を作る。クラフト台は、決まった品物しか作れないので、中身を持つもの(担当の作業ファイル・ゲーム)は、これらの空のものを使って、端末で作ります。
4. **開発端末**: 「新しいフロッピーを作る」「main から取り出す」は、**空のフロッピー**(`Floppy.Materials`)を 1 枚使って、その端末の担当のフロッピーにします。そして、完成したゲームを、その空のカートリッジに焼く(空のカートリッジ 1 個 + `Burn.Fee` を使う。進行バーつき)。**焼けるのは会社端末の近くだけ**(`Burn.At = 'office'`。サーバーが確認。`'any'` にすると、どの端末でも焼ける)。順序: 確認 → 消費 → 焼く → 失敗したら、空のカートリッジと費用を戻す。消費は、すべて記録に残ります。(`Burn.Source = 'stash'` にすると、空のカートリッジを、メンバーが会社のメニューから納品する**会社の倉庫**(ox_inventory の stash)から使います。)
5. 作ったカートリッジの**販売**は、サーバーの標準の店・プレイヤー同士の取引に任せます(このリソースは売りません)。(標準の ox_inventory のお店は、決まったアイテムを売るものなので、ゲームごとのカートリッジは、直接渡すのが普通です。)

金額は、`config.lua` の末尾の `Presets.studio` で、そこだけ書き換えれば変えられます。スタジオの場所は、地図の印(`Blip`)で分かります。お金は、フレームワークの現金です(Qbox の `qbx_core` で確認。ほかでは、費用は 0 に)。材料のお店の例([`install/ox_inventory/shop_example.lua`](install/ox_inventory/shop_example.lua))もあります(クラフト台の代わりに、空のカートリッジを直接売りたいとき)。

## 設定(`config.lua`)

| キー | 意味 |
|---|---|
| `Preset` | `'studio'`(上の流れ。金額の例は `Presets.studio`)か `'none'`(何も要らない)。 |
| `Locale` | `'auto'`(既定: ox_lib の `setr ox:locale "ja"` に従う = Qbox の標準)か `'ja'` / `'en'`。訳の無い言語は英語になります。別の言語は、`locales/en.lua`(日本語の原文がキー)をコピーして訳し、`fxmanifest.lua` に加えます。抜けは `tools/test/check_locale.py` で調べられます。 |
| `Access.Mode` / `Jobs` / `Ace` | 「作る側」を使える人: `'job'`(会社のメンバー+職業。既定)/ `'company'`。`Jobs = { 職業名 = 最低グレード }`。職業の確認を通す ACE。 |
| `Framework` / `Inventory` | `'auto'`(既定)か、固定。 |
| `Interact` | `'auto'` / `'ox_target'` / `'key'`。 |
| `Items` | アイテム名。 |
| `DefaultVolume` | プレイヤーが音量のボタンで決めるまでの、音量(0〜10。10 = TIC-80 本来の大きさ)。 |
| `Terminals`, `TerminalInfo`, `TerminalRadius` | 端末(ポイント)の初期の場所(既定は空)・種類ごとの名前とアイコン・ALT のメニューが反応する球の大きさ。ゲーム内で置いた場所(`retro_terminal_point`)は、`Terminals` より優先されます。 |
| `Burn`(`Materials`・`Fee`・`Source`・`At`・`AtRange`), `Company.FoundFee` / `FoundAt` / `Stash*` | カートリッジを焼く材料・費用・場所(`At`: `'any'` / `'office'`)、会社を作る費用と場所、倉庫の大きさ — 「お店のように使う」を参照。 |
| `Blip` | スタジオの地図の印。 |
| `Company`, `Cart` | 上限(メンバー・プロジェクト・履歴・会社ごとのカートリッジ・サイズなど)。 |
| `Timing`, `TerminalRange` | 連打の間隔(ms)と、**サーバーが確認する**距離(m)。 |
| `Admin.Ace`, `Log` | 管理者の ACE。記録の出力先・保存日数・Webhook に送る種類。 |
| `TablePrefix` | DB の表の接頭辞(`retro_`)。 |
| `Debug` | 本番は `false`(デバッグ用のコマンド・診断が無効)。 |

Discord Webhook の URL は `config.lua` には**書きません**(このファイルは全クライアントに配られます)。`server.cfg` に `set retro_console_webhook "https://discord.com/api/webhooks/..."` と書きます。

## 管理者

ACE `retro_console.admin`(またはサーバーのコンソール): `retro_roms [ページ]`、`retro_rom_disable <ID>`、`retro_rom_enable <ID>`、`retro_rom_delete <ID>`、`retro_companies`、`retro_company_delete <ID> yes`、`retro_logs [件数]`、`retro_give <プレイヤーID>`、`retro_terminal_point <code|gfx|sound|office>`(置きたい場所を見て使う)、`retro_terminal_remove`(4m 以内の一番近いもの、または見ているもの)、`retro_terminal_list`、`retro_terminal_show`、`retro_terminal_reset yes`。

exports(server): `GetCartridge(cartId)`、`SetCartridgeDisabled(cartId, bool)`、`GetCompaniesOf(source)`、`CanUseTerminals(source)`。イベント(server): `retro_console:burned (source, cartId, companyId, title)`。

## 安全とプライバシー

- 判断はすべてサーバー側: キャラクター・会社のメンバー・職業・担当・端末との距離(OneSync が必要)・持ち物・連打・サイズ。クライアントと NUI は信用しません。
- カートリッジのデータは検証します(base64・サイズ上限・TIC-80 のチャンク形式)。プレイヤーが付ける名前から、Markdown・HTML のリンクの仕組みを取り除きます。
- プレイヤーの識別子(citizenid / license)は、クライアント・NUI・Webhook に送りません。メンバーは DB の行番号で指します。表示用に、参加時のキャラクター名だけを控えます。
- **カートリッジには、ゲームのデータ(ソースコードを含む)が入っていて、遊ぶ人に送られます。** 持っている人は取り出せます。「秘密のゲーム」には向きません。
- **無限ループのカートリッジ(や、自分で書いたコード)は TIC-80 を固めます。TIC-80 は途中で止められません**(ブラウザで確認)。ゲーム画面は Web ページなので、固まるのは、遊んだ人の画面だけです(サーバーや他の人には影響しません)。ページは、ゲームが何をしていても、1 秒ごとに「生きています」の知らせを送ります(長い演出を見ているだけ・重いゲーム・ウィンドウが隠れていても止まりません。実測: 何も押さない状態で最大 1 秒、毎秒 3 コマのゲームで最大 3 秒)。知らせが `Timing.NuiWarnMs`(6 秒)止まると、「応答がありません。E を長押しで電源を切る」と出ます。**E の長押し**で電源が切れます(`SetNuiFocusKeepInput` を使うので、**ゲーム内での確認が必要**)。`Timing.NuiHangMs`(30 秒)止まったままなら、自動で閉じ、直るまで開き直しを断ります。最後の絵が、再接続するまで画面に残る可能性があります(**ゲーム内では未確認**)。ページが動いているときは、携帯機の枠の **POWER スイッチ**(作業端末は、下の POWER ボタン)で、いつでも終了できます。
- **フロッピーは物理的なアイテム**です。持っている人は、その担当の端末で開けます。
- 記録: 種類・キャラクター名・文・会社 ID・操作した人の識別子(DB だけ)。保存日数は `Log.KeepDays`。

## 負荷(サーバーとクライアント)

**サーバー** — サーバー全体を重くしないように作ってあります。
- **常時動くサーバーのループはありません。** 誰も使っていない間は何も動きません(起動時のスレッドは、すべて自分で終わります)。端末・携帯機・コマンドが使われたときだけ処理します。
- 重い処理は、TIC-80 のカートリッジの分割・合成(純 Lua の base64)だけです。デスクトップ PC で実測(Lua 5.5。FiveM の 5.4 に近い): 通常のカート(2 KB)は 1 ms 未満、100 KB で約 9 ms、**上限(300 KB)で約 34 ms**(最適化の前は 96 ms)。大きなデータは、約 48 KB ごとに `Wait(0)` で順番を譲って分けて処理するので、サーバーを一度に数 ms より長く止めません。さらに `Perf.MaxHeavy`(既定 2)で、同時に進める件数を制限します(超えた分は最大 10 秒待ち、空かなければ断ります)。
- データベース: 会社の画面は、プロジェクトやメンバーが増えても、問い合わせは一定の 5 回です。重い列(カートの中身)は、必要なときだけ読み、一覧では読みません。検索はすべて索引を使います。記録は非同期で書き、古いものは自動で消します(`Log.KeepDays`)。ox_lib の標準のロガー(`lib.logger`。送り先は `ox:logger` の設定)にも流します。
- 悪用への上限: 人ごとの連打制限(`Timing`・`Cart.MinIntervalMs`)、サイズの上限(`Cart.MaxBytes`)、数の上限(`Company`・`Cart.MaxRomsPerAuthor`・端末 30 台)。保存の量は `Company.MaxVersions` × カートのサイズで増えます(通常のカートは数 KB〜数十 KB)。
- 調整できる設定: `Perf.MaxHeavy`、`Cart.MaxBytes`(小さくしたいなら、例えば 200 KB に)、`Company.MaxVersions`、`Log.Database` / `Log.Console`。
- *未測定:* 実サーバーで人がいる状態での `resmon`。

**クライアント:**
- ゲーム画面(Web ページ)は、**閉じている間は何もしません**(タイマーなし。TIC-80 は、画面を開いたときだけ読み込みます)。
- ゲーム側のループは 1 秒に 1 回です(端末は `TerminalDrawDistance` 以内のときだけ出します。小道具もその中だけで、自分の画面にだけ作ります)。毎コマ動くのは、端末の 12 m 以内(浮かぶ文字)と、2 m 以内(E キーの案内)のときだけです。
- 画面を開いている間は、TIC-80 がブラウザの中で 60 fps で動きます。非力な PC では重く感じることがあります。固まったときは、画面が自分で閉じます。
- 接続するとき、**約 1.7 MB** をダウンロードします(`web/tic80lua.wasm` 1.4 MB、`web/tic80.js` 0.15 MB、JS/CSS/HTML 約 0.05 MB、小道具 約 13 KB)。FiveM は `files {}` に書いたファイルをすべて配ります。(開発端末も携帯機も、Lua 専用の TIC-80 を 1 組だけ使います。公式の完全版を使うと、さらに 10.9 MB 増えます。)

## テンプレート(ベースゲーム)とチュートリアル

**新しいプロジェクト → ベースにするゲームを選ぶ。** 会社のメニューの「新しいプロジェクト」で、**テンプレート**の一覧が出ます。選んだものが、そのプロジェクトの最初の `main`(コード・絵とマップ・音)になるので、真っ白な画面ではなく、動くゲームから始められます。ジャンルは、**チュートリアル**・**アクション**(横スクロール)・**シューティング**(横スクロール)・**パズル**(落ちもの)・**ブロックくずし**・**たんけん(RPG)**(小さな町で、話す・宝箱・もん)・**レース**(車でよける)・**からっぽ**(TIC-80 標準の最初のカート)。どれも、専用のドット絵・効果音・短い BGM つきで、コードには説明(コメント)があるので、読んで直せます。

- **チュートリアル**のテンプレートは、コードそのものが授業になった小さなゲームです(レッスン 7 つ。説明は、日本語はカナだけ、英語の版は英語)。作業端末の最初のメニューにある**「はじめかた(チュートリアル)」**は、全体の流れ(職業 → 会社 → プロジェクト → フロッピー → 反映 → カートリッジ)と TIC-80 のキー操作を、4 ページで説明します。
- 言語: サーバーの言語(`ox:locale` / `Locale`)に合わせて、各テンプレートの `.ja.tic` か `.en.tic` を使います。日本語の説明・文章は、ひらがな・カタカナだけです(エディタは漢字を出せないため)。
- ファイル: `templates/<id>.ja.tic` / `<id>.en.tic`。`python tools/templates/build_templates.py` が、`tools/templates/src/<id>.lua`(コード。`--ja ` / `--en ` で始まる行は、その言語だけ)と `<id>.py`(絵・マップ・音・音楽)から作ります。プレイヤーがダウンロードするものはありません(テンプレートを読むのはサーバーだけ)。
- 設定(`config.lua` の `Templates`): `List`(どれを、どの順に)・`Default`・`Custom`(自分のを足す)。`templates/mygame.tic`(か `.ja.tic` / `.en.tic`)を置き、`Custom` に `{ id = 'mygame', label = '名前', desc = '説明', icon = 'gamepad', controls = '操作', file = 'templates/mygame' }` を書き、`List` に id を足します。
- 試験: `tools/test/test_server.py`(読み込み・作成・無い id・一覧が空)、`tools/test/test_client_menu.py`(ox_lib の偽物でメニューを確認)、`tools/browser_test/probe_template.js`(携帯機で動かして、キーを押し、Lua のエラーで失敗)。**音と音楽は、耳で聞いていません**(数字から作っています)。ゲーム内で聞いて確かめてください。

## 言語(英語 / 日本語)

プレイヤーと管理者の目に触れるものは、すべて **英語と日本語** に対応しています: メニュー・通知・エラー文・管理者コマンドの返事・コンソールの文・ゲーム画面(NUI)・README・アイテム定義(`install/ox_inventory/items.lua` / `items.ja.lua`)。`server.cfg` の `setr ox:locale "en"`(Qbox / ox_lib 全体と同じ設定)か、`config.lua` の `Locale` で切り替えます。開発者向けの出力(`Debug = true` のログ・デバッグ用コマンド)とコードのコメントは、日本語です。言語は、`Locale` を自分で決めない限り、ox_lib の標準の設定 `ox:locale` に従います。

## TIC-80 と日本語(カナ)

**コードエディタにひらがな・カタカナを打てて、`print("こんにちは")` で表示できます**(漢字は無し。昔のゲームと同じです)。TIC-80 を**改造**してあり、改造版をリソースに同梱しています(`web/tic80.js`・`web/tic80lua.wasm`。パッチと作り方は [`tools/tic80/`](tools/tic80/README.md))。

- **打つ**: 作業端末のコードエディタで、IME をオンにして、ふつうに打ちます。確定したひらがな・カタカナ(全角英数・半角カナも)が、コードに入ります。漢字・絵文字は入りません(お知らせが出ます)。*デスクトップのブラウザでは確認済み。**FiveM の中のブラウザで、本物の IME で打つ確認は、まだです(要実機確認)**。*
- **表示**: `print(text, x, y, color)` が、美咲フォント(8x8)でカナを描きます(`font()` は従来どおり)。混ぜても使えます(`print("HP: 100 たいりょく", ...)`)。
- **エディタ**: 行の間は 9 ドット(カナは高さ 8 ドット)。カナは幅 8 ドット、英数字は 6 ドットのままです。
- **保存のされ方**: カナは **1 文字 1 バイト(0x80〜0xFF のコードページ。UTF-8 ではありません)**。濁点・半濁点つきの字(が・ぱ…)は、元のカナ + 印の 2 バイトで、画面では 1 字に描きます。対応表: [`tools/tic80/kana8/kana8_codepage.md`](tools/tic80/kana8/kana8_codepage.md)。ほかのソフトとのコピー&ペーストは、UTF-8 と自動で変換します。
- 字形は美咲フォントです([NOTICE.md](NOTICE.md))。以前のプロジェクトは、そのまま使えます(コードにこのバイトが無いため)。

## 構成 / 拡張

`bridge/` フレームワーク・インベントリの接続部(フレームワークを足す: `framework_<名前>.lua` と `select.lua`)、`server/`(`store.lua` データベースと表の形の更新、`company.lua` 会社・プロジェクト・フロッピー、`access.lua` 使える人、`admin.lua`、`log.lua`、`main.lua` カートリッジ)、`client/`、`web/`(NUI: TIC-80 と `retro.js`)、`locales/`(翻訳)、`templates/`(ベースゲームのカートリッジ)、`install/`、`tools/`(試験・テンプレートを作る `tools/templates/`・改造した TIC-80 の `tools/tic80/`・配布用 zip を作る `tools/make_release.py`)。

## うまくいかないとき

- 「プレイヤーの座標を取れない」と出る — OneSync が無効です。必須です。
- 端末がひとつも無い — `Terminals` の初期値は空です。ゲーム内で `retro_terminal_point` で置くか、`config.lua` に書いてください。
- ポイントで ALT のメニューが出ない — `retro_terminal_show` で確認(30 秒、球と種類の名前が出ます)。ox_target が起動していること(`Interact = 'auto'`)/ ポイントの高さ `z` が、立っている高さに近いこと(階が違うポイントは使えません)/ 保存した位置のまわり(`TerminalRadius`、既定 1m)の球を見ること。
- 「ゲーム開発の職業の人だけが使えます」 — `Access` と職業名を確認。ACE `retro_console.use` で通すこともできます。
- 起動時のデータベースのエラー — コンソールの赤い文を読んでください。表の形の更新は `server/store.lua` の `MIGRATIONS` です。更新の前に、DB のバックアップを推奨します。

## データ

表(接頭辞 `retro_`): `meta`(表の形の版)、`companies`、`members`、`projects`、`project_parts`(= `main`)、`part_versions`(履歴)、`files`(フロッピー)、`roms`(カートリッジ)、`logs`。取り除くときは、これらの表を削除します。`mysqldump` でバックアップできます。

## クレジットとライセンス

- **TIC-80** © Vadim Grigoruk、MIT ライセンス — [`web/TIC-80_LICENSE.txt`](web/TIC-80_LICENSE.txt) と [NOTICE.md](NOTICE.md)。`web/tic80.js`・`web/tic80lua.wasm` は、TIC-80 v1.4.1 に**このリソースのパッチ**(カナの入力・表示。[`tools/tic80/`](tools/tic80/README.md))を当てて、Lua 専用でビルドしたものです。TIC-80 自体は、第三者の部品をそれぞれのライセンスで含みます(全体の一覧は、ここには同梱していません。TIC-80 のリポジトリを参照)。
- このリソースの名前・絵(携帯機の小道具・アイコン・画面)・コードは、独自のものです。「ゲームボーイ」など他社の商標は使っていません(携帯機は、わざと違う形にしています)。
- **このリソース自体のライセンス: MIT**、著作権 (c) 2026 N.GORO & Claude([LICENSE](LICENSE)。TIC-80 については [NOTICE.md](NOTICE.md))。
- **ほかの人の著作物**: TIC-80 の改造ビルドには、いくつかのライブラリが入っていて、そのうち 1 つは **LGPL**(blip_buf。ソースとライセンス文は [`third_party/blip-buf/`](third_party/blip-buf/))です。カナの字形は、美咲フォントからです。すべてのライセンスは [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) と [NOTICE.md](NOTICE.md) にあります(ファイルと一緒に、残してください)。
