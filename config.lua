-- retro_console / config.lua  (client と server の両方から読まれる)
RetroConfig = {
    -- デバッグ表示(F8 / サーバーコンソール)と、開発用のコマンド(/retro_setup など)。NUI(TIC-80)の起動結果の診断も出す。配布するときは false のまま。
    Debug = false,

    -- まとめて設定する「プリセット」(このファイルの末尾の Presets)。
    --   'none'   = 何も要らない(材料なし・費用なし・どの端末でも会社を作れる)
    --   'studio' = 開発会社の流れ(仮の金額): 会社は会社端末で・費用つきで作る → 材料を集めて会社の倉庫に納品 → 材料と費用でカートリッジを作る(クラフト)。
    --             作ったカートリッジの販売は、このリソースでは扱わない(サーバーの標準の店・プレイヤー同士の取引に任せる)
    -- プリセットの値は、下の個別の設定より優先される。金額は、Presets.studio の中を書き換えるだけで変えられる。
    Preset = 'studio',

    -- 画面・通知・コマンドの言語。'auto'(既定)= ox_lib と同じ設定(server.cfg の setr ox:locale "ja" など。Qbox の標準)/ 'ja'(日本語)/ 'en'(English)= 固定。
    -- 訳が無い言語は、英語になる。別の言語は locales/ に足せる(README 参照)。端末の名前など、このファイルに書いた文は、en のとき locales/en.lua に訳があれば訳される。
    Locale = 'auto',

    -- 音量の既定(0〜10。10 = TIC-80 本来の大きさ、0 = 消音)。携帯機・作業端末の画面のボタン(または − / + キー)で、プレイヤーが変えられる。変えた値は、そのプレイヤーの PC に記憶される(次に開くときも同じ)
    DefaultVolume = 5,

    -- 画面に出す通知のタイトル
    Title = '携帯機',

    -- 作業端末(机)の操作。'auto' = ox_target が起動していれば ox_target、無ければ E キー('[E] ○○を使う' の表示)/ 'ox_target' / 'key'
    Interact = 'auto',

    -- 管理者(コマンド retro_roms / retro_rom_disable / retro_companies / retro_logs / retro_give など。server/admin.lua を参照)。サーバーのコンソールからは、いつでも使える。
    Admin = {
        Ace = 'retro_console.admin',       -- この ACE を持つ人。server.cfg: add_ace group.admin retro_console.admin allow
    },

    -- 記録(監査ログ)。Discord の Webhook の URL は、ここに書かない(この config.lua はクライアントにも配られる)。server.cfg に set retro_console_webhook "URL" と書く。
    Log = {
        Console = true,                    -- サーバーのコンソールに出す
        OxLogger = true,                   -- ox_lib の標準のロガー(lib.logger)にも流す。送り先は server.cfg の ox:logger などで決める(設定が無ければ、何もしない)
        Database = true,                   -- logs 表に残す
        KeepDays = 60,                     -- logs 表に残す日数(0 = 消さない)
        WebhookKinds = { burn = true, admin = true },      -- Webhook に送る種類: company / project / push / burn / admin
    },

    -- 連打・通知の間隔(ミリ秒。同じ人に対して)
    Timing = {
        CreateMs = 1500,       -- 会社・プロジェクトの作成・コピー・招待の最短間隔
        NoticeMs = 10000,      -- 「保存できません」などの通知を、同じ人に出す最短の間隔
        BurnMs = 3000,         -- カートリッジを焼く最短の間隔
        UseMs = 700,           -- 携帯機・カートリッジを「使う」最短の間隔
        NuiWarnMs = 6000,      -- 画面(ゲーム)からの「生きています」がこの時間(ms)途絶えたら、「応答がありません。E を長押しで電源を切る」と出す(見ているだけ・重いだけでは途絶えない)
        NuiHangMs = 30000,     -- さらにこの時間(ms)途絶えたら、固まったとみなして、自動で閉じる(無限ループのカートリッジ対策)
    },

    -- 作業端末(机)から、この距離(m)以内にいる人だけが使える。サーバーが、プレイヤーの座標で確認する(OneSync が必要)
    TerminalRange = 6.0,

    -- サーバーの負荷を抑える設定
    Perf = {
        MaxHeavy = 2,          -- 重い処理(カートリッジの分割・合成。上限の大きさで数十 ms)を、同時に何件まで進めるか。超えた分は順番を待つ(10 秒待っても空かなければ、断る)
    },

    -- 使うフレームワーク・インベントリ。'auto' = 起動しているものを自動で選ぶ(起動の順番は問わない)。
    --   Framework: 'auto' | 'qbox' | 'qbcore' | 'esx' | 'standalone'
    --     qbox = 動作確認済み / qbcore・esx = 実験的(実機で未検証。bridge/framework_*.lua の冒頭を参照)/ standalone = フレームワーク無し(職業が無いので、下の Access.Ace か Mode = 'company' で使える人を決める)
    --   Inventory: 'auto' | 'ox_inventory'
    Framework = 'auto',
    Inventory = 'auto',

    -- 「作る側」(作業端末を使う・会社を作る/入る・フロッピー・main・カートリッジを焼く)を使える人の条件。制作物は、その会社のメンバーだけが触れる(これは変えられない)。
    -- 遊ぶ側(携帯機・カートリッジを使う)には、この条件はかからない。
    Access = {
        -- 'job'     = 会社のメンバーで、かつ Jobs の職業(グレードが数字以上)の人だけ(既定)
        -- 'company' = 会社のメンバーなら誰でも(職業は問わない)
        Mode = 'job',
        -- 職業名 = 最低のグレード(数字)。例: { softmaker = 0 } = softmaker の全グレード / { softmaker = 1, gamedev = 0 }
        -- 職業は、フレームワークの側に作っておく(README の「導入」を参照)。この資源は、職業の定義には触れない。
        Jobs = { softmaker = 0 },
        -- この ACE を持つ人は、職業に関係なく通す(管理者の確認用。フレームワークが無い環境では、これが許可の方法になる)。使わないなら ''
        Ace = 'retro_console.use',
    },

    -- ox_inventory のアイテム名(ox_inventory/data/items.lua に定義がある)
    Items = {
        handheld  = 'retro_handheld',     -- 携帯機。使うと、持っているカートリッジを選ぶ画面が出る
        cartridge = 'retro_cartridge',    -- カートリッジ。携帯機を持っていれば、使うとそのゲームが直接始まる
        -- フロッピー(担当の作業ファイル)。種類(コード / 絵とマップ / 音)ごとに別のアイテム。中身はサーバー(データベース)にあり、アイテムは「どのファイルか」だけ持つ
        floppy = { code = 'retro_floppy_code', gfx = 'retro_floppy_gfx', sound = 'retro_floppy_sound' },
    },

    -- 作業端末(会社・コード・絵・音楽)の場所 = 「ポイント」。物(机)は出さない。机などは、ハウジング・MLO が用意したものを使い、指定した位置に、
    -- ALT(ox_target)のメニューだけを置く。種類(kind): office = 会社端末 / code = コード用 / gfx = 絵とマップ用 / sound = 音楽用。
    -- それぞれ別に置ける(同じ種類を、何か所に置いてもよい)。場所は、次のどちらかで決めてください:
    --   1) ゲーム内(おすすめ): 管理者が、置きたい場所(机など)を見て、コマンド retro_terminal_point <code|gfx|sound|office>
    --      (確認: retro_terminal_show / 外す: retro_terminal_remove / 一覧: retro_terminal_list / 初期値に戻す: retro_terminal_reset yes)。位置はデータベースに保存。再起動は要らない。
    --      コマンドで一度でも置くと、下の初期値は使われなくなり、置いたものだけになります。
    --   2) この Terminals に、座標を書く(サーバーを再起動)。x, y, z は、その場所の座標(高さ z も要る。階が違うと使えない)。例:
    --        { kind = 'office', x = 100.0, y = 200.0, z = 31.5 },
    --        { kind = 'code',   x = 102.0, y = 200.0, z = 31.5 },
    -- 初期値は、空です(場所は、サーバーごとに違うため)。
    Terminals = {},
    TerminalDrawDistance = 80.0,     -- この距離まで近づいたときだけ、ALT のメニュー(ox_target のゾーン)を用意する(軽くするため)
    TerminalRadius = 1.0,            -- ALT のメニューが反応する球の半径(m)。置いた位置のまわり。机の天板を見ると、反応する

    -- 端末の種類ごとの、名前・ox_target のアイコン。tag / color は、管理者の確認用 retro_terminal_show だけが使う(ふだんは、何も表示しない)。
    TerminalInfo = {
        office = { tag = '[ COMPANY ]', color = { 120, 220, 160 }, label = '会社端末', icon = 'fa-solid fa-building', floppy = '' },
        code = { tag = '[ CODE ]', color = { 92, 160, 235 }, label = 'コード端末', icon = 'fa-solid fa-laptop-code', floppy = 'コードのフロッピー' },
        gfx = { tag = '[ ART ]', color = { 255, 111, 97 }, label = '絵の端末', icon = 'fa-solid fa-palette', floppy = '絵とマップのフロッピー' },
        sound = { tag = '[ MUSIC ]', color = { 255, 212, 92 }, label = '音楽の端末', icon = 'fa-solid fa-music', floppy = '音のフロッピー' },
    },
    -- クラフト台の「見える台・浮かぶ文字・地図の印」(飾り)。クラフトの仕組み自体は、ox_inventory 標準のクラフト台(data/crafting.lua の retro_parts_bench)。
    --   x, y, h は、ox_inventory の側の points の座標と同じにすること(同じ場所に台が見える)。Models は候補(上から、ゲームに存在する最初のもの)。Blip = nil で、地図の印を出さない。
    CraftBench = {
        Enabled = true,
        x = 200.5, y = -934.0, h = 0.0,
        Models = { 'prop_tool_bench02', 'prop_toolchest_05', 'prop_toolchest_01' },
        Label = 'クラフト台',
        Blip = { Sprite = 566, Colour = 31, Scale = 0.8 },
    },
    TerminalLabelDistance = 12.0,    -- この距離まで近づくと、クラフト台の上に「[ CRAFT ]」の文字を浮かべる(クラフト台だけ。端末には、文字を出さない)

    -- 遊ぶとき(携帯機・カートリッジを使ったとき)の、キャラクターの動き: 携帯機を両手で持って、見下ろす。
    -- 動きと小道具(手に持つ物)は、実機で見て決める。デバッグ中は、/retro_hold /retro_prop /retro_anim /retro_propmodel で、ゲーム内で調整できる
    -- (調整した値は、サーバーのログ(fxserver.log)にも出る。決まったら、ここに書き写す)。
    Hold = {
        enabled = true,
        -- アニメーション。flag: 1=くり返す, 16=上半身だけ, 32=操作できる(NUI を開いている間は、キーが NUI に行くので動けない)。
        -- 実機で選んだ(2026-12-04 /retro_animtest の 2 番と 4 番): 立ってスマホで文字を打つ、両手を胸の前に寄せる動き(手首の間隔 約 0.24 m。タブレットは 0.37 m)。
        -- 男性の ped は anim、女性は animFemale(IS_PED_MALE で自動で切り替える)
        anim = { dict = 'amb@world_human_stand_mobile@male@text@base', clip = 'base', flag = 49 },
        animFemale = { dict = 'amb@world_human_stand_mobile@female@text@base', clip = 'base', flag = 49 },
        -- 手に持つ小道具(プロップ)。モデルごとに、持つ位置と向き(骨からのずれ)が違う。上から順に、ゲームに存在する最初のものを使う。
        --   bone: 付ける骨(60309 = PH_L_Hand 左手の「持つ」位置 / 28422 = PH_R_Hand 右手)。pos: ずれ(m)。rot: 向き(度)。
        --   retro_handheld_prop = 自作の携帯機(stream/。作り方は tools/prop/)。位置・向きは実機で調整する(/retro_adjust)。
        --   prop_cs_tablet      = 自作が読み込めないときの代用(ゲームのタブレット)。
        models = {
            { name = 'retro_handheld_prop', bone = 60309, pos = { x = 0.1002, y = 0.0169, z = 0.0394 }, rot = { x = 151.0, y = 135.0, z = 208.0 } },     -- 文字入力の動き用。向きは /retro_calibrate(誤差 1° 未満)、位置はユーザーが /retro_adjust で手動調整して決定(2026-12-04)
            { name = 'prop_cs_tablet', bone = 60309, pos = { x = 0.03, y = 0.002, z = 0.0 }, rot = { x = 10.0, y = 160.0, z = 0.0 } },
        },
        -- アニメーションを読み込めなかったときの代わり(スマホを見る動き。実機で確認済み)
        fallbackScenario = 'WORLD_HUMAN_TOURIST_MOBILE',
    },

    -- ゲーム会社・プロジェクト(共同開発)。データはデータベース(oxmysql)に保存する。表の名前は、頭にこの文字が付く(試験では別の値にして、本番の表に触れない)
    TablePrefix = 'retro_',
    Company = {
        MaxOwnedCompanies = 1,     -- 1人が社長になれる会社の数(社長のあいだは、新しい会社を作れない。解散すれば、また作れる)
        MaxFiles = 60,             -- 1人が作れるフロッピー(作業ファイル)の数
        MaxMembers = 20,           -- 1社のメンバー数(社長を含む)
        MaxProjects = 30,          -- 1社のプロジェクト数
        MaxVersions = 20,          -- 1プロジェクトに残す履歴(版)の数。古いものから消える
        NameMax = 30,              -- 会社名・プロジェクト名の文字数
        InviteSeconds = 60,        -- 招待の有効時間
        -- 会社を作るときの費用(現金)。0 = 無料。お金を扱えるフレームワーク(Qbox)でだけ使える
        FoundFee = 0,
        -- 会社を作れる場所: 'any' = どの端末でも / 'office' = 「会社端末」(kind = 'office')の近くだけ(retro_terminal_point office で置く。サーバーが距離を確かめる)
        FoundAt = 'any',
        -- 会社の倉庫(材料の納品先。ox_inventory の stash)の大きさ
        StashSlots = 50,
        StashWeight = 100000,
    },

    -- カートリッジを作る(焼く)ときの材料と費用。どちらも、既定は「なし」(= 今までどおり)。
    -- 流れ(Preset = 'studio'): ① ox_inventory の標準のクラフト台(data/crafting.lua)で「空のカートリッジ」を作る → ② 開発端末で、その空のカートリッジに焼く(1 本につき 1 個を使う)。
    --   Materials = { { item = 'retro_blank_cartridge', count = 1 } }  … 材料(ox_inventory のアイテム名と個数)。入手の方法(お店・クラフト台・納品の仕事)は、サーバーの経済で決める。例: install/ox_inventory/
    --   Fee = 0                                                       … 費用(現金)。お金を扱えるフレームワーク(Qbox)でだけ使える
    --   Source = 'player'                                             … 材料を消す場所: 'player' = 焼く人の持ち物(空のカートリッジを持って、端末で焼く)/ 'stash' = 会社の倉庫(メンバーが「納品」しておく。画面に「会社の倉庫」が出る)
    --   At = 'any'                                                    … 焼ける場所: 'any' = どの作業端末でも / 'office' = 「会社端末」(kind = 'office')の近くだけ(retro_terminal_point office で置く。サーバーが距離を確かめる)
    --   AtRange = 3.5                                                 … At = 'office' のときの距離(m)。机を使える距離は 2.5m。TerminalRange(6m)より狭くしてあるのは、隣の机の前から会社端末の範囲に入らないようにするため
    -- 順序: 確認 → 消費 → カートリッジを作る → 失敗したら戻す。消費・戻しは記録に残る。
    Burn = {
        Materials = {},
        Fee = 0,
        Source = 'player',
        At = 'any',
        AtRange = 3.5,
        DurationMs = 0,        -- 焼くときの進行バー(クラフトの演出。ミリ秒。0 = 出さない)
    },

    -- 新しいフロッピーを作る(「新しいフロッピーを作る」「main から取り出す」)ときの材料と費用。Burn と同じ形。材料は、作る人の持ち物から(会社の倉庫は使わない)。既定は「なし」。
    --   流れ(Preset = 'studio'): ox_inventory の標準のクラフト台で「空のフロッピー」を作る → 端末で、その空のフロッピーを 1 枚使って、担当のフロッピーにする。
    Floppy = {
        Materials = {},        -- 例: { { item = 'retro_blank_floppy', count = 1 } }
        Fee = 0,
        ReturnOnDelete = false,   -- true = フロッピーを「消す(フォーマット)」と、Materials の最初のアイテム(空のフロッピー)が 1 枚返る
    },

    -- 地図に出す印(blip)。Kinds = 優先順(最初に存在する種類の端末に出す。会社端末があればそこ、無ければコード端末)
    Blip = {
        Enabled = true,
        Sprite = 59,         -- ox_inventory の「お店」と同じアイコン(好きな番号に変えられる)
        Colour = 3,
        Scale = 0.8,
        Label = '携帯機スタジオ',
        Kinds = { 'office', 'code' },
    },

    -- テンプレート(ベースゲーム): 「新しいプロジェクト」を作るとき、選べる。ファイルは templates/<id>.ja.tic / .en.tic(tools/templates/ で作る)。
    --   List = 並べる順(使わないものは消す)。Default = 選ばなかったときのもの。
    --   Custom = 自分のテンプレートを足す: { id = 'mygame', label = '名前', desc = '説明', icon = 'gamepad', controls = '操作', file = 'templates/mygame' }
    --            (file は、拡張子と言語を除いた名前。mygame.ja.tic / mygame.en.tic / mygame.tic のどれか)。足したら、List にも id を書く。
    Templates = {
        Default = 'blank',
        List = { 'blank', 'tutorial', 'action', 'shooter', 'puzzle', 'breakout', 'rpg', 'racing' },
        Custom = {},
    },

    -- 保存・カートリッジの制限(サーバーは中身を解釈しない。サイズと頻度だけ見る)
    Cart = {
        MaxBytes      = 400 * 1024,   -- 1本の上限(base64 に直した後の文字数)。TIC-80 のカートは通常 数KB〜数十KB
        MaxPerPlayer  = 50,           -- 1人あたりの作品(プロジェクト)の本数
        MaxRomsPerAuthor = 100,       -- 1社が作れるカートリッジ(ROM)の本数(会社がある場合は、会社ごとに数える)
        MaxTitle      = 40,           -- カートリッジのタイトルの文字数(バイト数ではなく、おおよそ)
        MinIntervalMs = 800,          -- 同じ人の保存の最短間隔
    },
}

-- ---- プリセット(RetroConfig.Preset)---------------------------------------------------------------------------------
-- 'studio' = 開発会社の流れ(仮の金額。ここを書き換えるだけで変えられる)。'none' = 何も足さない。
RetroConfig.Presets = {
    none = {},
    studio = {
        Company = { FoundFee = 3000, FoundAt = 'office' },                                                    -- 会社を作る費用 $3,000。会社端末の近くで
        Floppy = { Materials = { { item = 'retro_blank_floppy', count = 1 } }, Fee = 0, ReturnOnDelete = true },                                            -- フロッピー 1 枚につき、空のフロッピー 1 枚(標準のクラフト台で作る)
        Burn = { Materials = { { item = 'retro_blank_cartridge', count = 1 } }, Fee = 100, Source = 'player', At = 'office', DurationMs = 5000 },     -- 1 本焼くのに、持っている空のカートリッジ 1 個 + $100。5 秒の進行バー。焼けるのは、会社端末の近くだけ
    },
}

do
    local function merge(dst, src)
        for k, v in pairs(src) do
            if type(v) == 'table' and type(dst[k]) == 'table' and v[1] == nil then
                merge(dst[k], v)              -- 入れ物は、中身だけ上書き(一覧(配列)は、丸ごと置き換え)
            else
                dst[k] = v
            end
        end
    end

    local preset = RetroConfig.Presets[RetroConfig.Preset or 'none']

    if preset then
        merge(RetroConfig, preset)
    end
end
