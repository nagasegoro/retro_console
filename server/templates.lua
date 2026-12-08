-- retro_console / server / templates.lua
-- テンプレート(ベースゲーム)。新しいプロジェクトを作るとき、これを元にできる(最初の main の 3 つの部品になる)。
--
-- ファイル: templates/<id>.ja.tic / templates/<id>.en.tic(中身は、TIC-80 のカートリッジ。tools/templates/ で作る。サーバーの言語 = RetroLocaleCode() の版を使い、
--   無ければ .en.tic、それも無ければ <id>.tic)。blank だけは data/default_cart.b64(TIC-80 の標準の最初のカート)。
-- 起動のときに全部読んで、cart.lua の Cart.split で 3 つの部品に分けておく(形が正しいかの確認も兼ねる。使えないものは、一覧に出さない)。
-- 自分のテンプレートを足す: config.lua の Templates.Custom に { id = 'mygame', label = '...', desc = '...', icon = 'gamepad', controls = '...', file = 'templates/mygame' } を書き、
--   Templates.List に id を足す(README の「テンプレート」)。label・desc・controls は、書いた言語のまま画面に出る(翻訳はしない)。

Templates = { list = {}, byId = {}, default = nil }

-- 同梱のテンプレート。label / desc / controls は _U(画面の言語に訳される)。icon は Font Awesome(ox_lib のメニューのアイコン)
local BUILTIN = {
    blank = {
        label = _U('からっぽ'), icon = 'file', b64 = 'data/default_cart.b64',
        desc = _U('何も入っていない、TIC-80 の標準の最初のゲーム(画面に文字が出るだけ)。ゼロから作りたい人向けです'),
    },
    tutorial = {
        label = _U('チュートリアル(はじめてのゲームづくり)'), icon = 'graduation-cap', file = 'templates/tutorial',
        desc = _U('コードの説明(コメント)を読みながら、数字を変えて試せる練習用のゲーム。はじめての人は、これから'),
        controls = _U('矢印: 動く / Z: ジャンプ'),
    },
    action = {
        label = _U('アクション(横スクロール)'), icon = 'person-running', file = 'templates/action',
        desc = _U('ジャンプしてコインを集め、敵を踏んで、ゴールを目指す横スクロールのゲーム'),
        controls = _U('矢印: 動く / Z: ジャンプ'),
    },
    shooter = {
        label = _U('シューティング(横スクロール)'), icon = 'rocket', file = 'templates/shooter',
        desc = _U('自分の機体で弾を撃って、敵を倒していく横スクロールのシューティング'),
        controls = _U('矢印: 動く / Z: 弾を撃つ'),
    },
    puzzle = {
        label = _U('パズル(落ちもの)'), icon = 'puzzle-piece', file = 'templates/puzzle',
        desc = _U('落ちてくるブロックを回して積み、1 列そろえて消していく落ちものパズル'),
        controls = _U('左右: 動かす / 下: 速く落とす / Z: 回す / X: 一気に落とす'),
    },
    breakout = {
        label = _U('ブロックくずし'), icon = 'cubes', file = 'templates/breakout',
        desc = _U('ボールを打ち返して、ブロックを全部くずすアーケードゲーム'),
        controls = _U('左右: パドルを動かす / Z: ボールを出す'),
    },
    rpg = {
        label = _U('たんけん(RPG)'), icon = 'map', file = 'templates/rpg',
        desc = _U('上から見た町を歩き回り、人と話して、宝箱を見つける探検ゲーム(文章はカナで出ます)'),
        controls = _U('矢印: 歩く / Z: 話す・調べる'),
    },
    racing = {
        label = _U('レース(車でよける)'), icon = 'car', file = 'templates/racing',
        desc = _U('道路を走る車を左右に動かして、ほかの車をよけながら進むレースゲーム'),
        controls = _U('左右: ハンドル / Z: アクセル'),
    },
}

local function readCart(info)
    if info.b64 then
        local s = (LoadResourceFile(RES, info.b64) or ''):gsub('%s', '')
        return s ~= '' and s or nil
    end

    local base = info.file
    local names = { ('%s.%s.tic'):format(base, RetroLocaleCode()), base .. '.en.tic', base .. '.tic' }

    for _, name in ipairs(names) do
        local bin = LoadResourceFile(RES, name)

        if bin and #bin > 0 then
            return Cart.encode(bin)
        end
    end
end

-- 一覧を作り直す(起動のときに 1 回)
function Templates.load()
    Templates.list, Templates.byId, Templates.default = {}, {}, nil

    local cfg = RetroConfig.Templates or {}
    local infos = {}

    for id, info in pairs(BUILTIN) do
        infos[id] = info
    end

    for _, c in ipairs(cfg.Custom or {}) do
        if type(c) == 'table' and type(c.id) == 'string' and c.id:match('^[%w_%-]+$') and (c.file or c.b64) then
            infos[c.id] = { label = tostring(c.label or c.id), desc = tostring(c.desc or ''), icon = c.icon or 'gamepad', controls = c.controls, file = c.file, b64 = c.b64 }
        else
            print((_U('[retro_console] Templates.Custom の書き方が違います(id と file が要ります): %s')):format(json.encode(c)))
        end
    end

    for _, id in ipairs(cfg.List or { 'blank' }) do
        local info = infos[id]

        if not info then
            print((_U('[retro_console] テンプレート「%s」は、ありません(config.lua の Templates.List)')):format(tostring(id)))
        else
            local b64 = readCart(info)
            local parts = b64 and Cart.split(b64)

            if parts and parts.code and parts.gfx and parts.sound then
                local t = { id = id, label = info.label, desc = info.desc, icon = info.icon, controls = info.controls, parts = parts }
                Templates.list[#Templates.list + 1] = t
                Templates.byId[id] = t
            else
                print((_U('[retro_console] テンプレート「%s」を読めませんでした(ファイルが無い・形が正しくない)')):format(id))
            end
        end
    end

    Templates.default = Templates.byId[cfg.Default or 'blank'] and (cfg.Default or 'blank') or (Templates.list[1] and Templates.list[1].id)
end

-- 画面に渡す一覧(中身のカートは、渡さない)
function Templates.publicList()
    local out = {}

    for _, t in ipairs(Templates.list) do
        out[#out + 1] = { id = t.id, label = t.label, desc = t.desc, icon = t.icon, controls = t.controls }
    end

    return out
end

-- 3 つの部品のコピー({ code, gfx, sound })。id が無ければ既定のテンプレート。無ければ nil
function Templates.parts(id)
    local t = Templates.byId[id or Templates.default or '']

    if not t then
        return nil
    end

    return { code = t.parts.code, gfx = t.parts.gfx, sound = t.parts.sound }, t.id
end

Templates.load()
