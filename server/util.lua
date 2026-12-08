-- retro_console / server / util.lua
-- サーバー側の共通の小道具(他のファイルより先に読み込む)。

RES = GetCurrentResourceName()

function dbg(...)
    if RetroConfig.Debug then
        print(('[retro_console] %s'):format(table.concat({ ... }, ' ')))
    end
end

function loadJson(path)
    local txt = LoadResourceFile(RES, path)

    if not txt or txt == '' then
        return {}
    end

    local ok, t = pcall(json.decode, txt)
    return ok and type(t) == 'table' and t or {}
end

-- 最短間隔の検査。map[src] に最後の時刻を覚える。間隔が短ければ true
function tooFast(map, src, ms)
    local now = GetGameTimer()

    if map[src] and now - map[src] < ms then
        return true
    end

    map[src] = now
    return false
end

-- 識別(英数字と _ だけ。ファイル名にも使うので、必ずこの形だけを通す)
function validId(id)
    return type(id) == 'string' and #id <= 40 and id:match('^[%w_]+$') ~= nil
end

-- 作品ファイル名(英数字・_・- だけ。.tic で終わる。36 文字まで)
function validFile(name)
    return type(name) == 'string' and #name <= 36 and name:match('^[%w_%-]+%.tic$') ~= nil
end

-- base64 の文字列か(サイズの上限も)
function validBase64(data)
    return type(data) == 'string' and #data > 0 and #data <= RetroConfig.Cart.MaxBytes and data:match('^[%w%+/=]+$') ~= nil
end

-- 名前の整え: 制御文字を取り、前後の空白を落とし、長さ(文字数)を制限する。不正なら nil。
-- 人が付けた名前(会社名・プロジェクト名・タイトルなど)は、ox_lib のメニューや ox_inventory の説明文に出る。それらの画面は、文章を
-- Markdown として描くことがある(ox_lib の画面部品に remark-gfm が入っていることは確認済み。どの項目が対象かは未確認)。
-- そこで、名前からリンク・画像・HTML・コードを作れないようにする: [ ] < > ` は取り除き、URL になる形(:// と www.)は、見た目の近い全角の文字に置き換える。
function CleanText(s, max)
    if type(s) ~= 'string' then
        return nil
    end

    s = s:gsub('[\0-\31\127]', '')                       -- 制御文字(範囲で書く。%c はロケールで日本語のバイトに当たることがある)
    s = s:gsub('[%[%]<>`]', ''):gsub('://', ':／／'):gsub('[Ww][Ww][Ww]%.', 'www．')
    s = s:match('^%s*(.-)%s*$')
    local len = utf8.len(s)

    if not len or len < 1 or len > max then
        return nil
    end

    return s
end

-- 作業端末(ポイント)の近くにいるか。kind(code / gfx / sound / office)を渡すと、その種類の机の近くか。省くと、どの机でもよい。
-- range(m)を渡すと、その距離以内(省くと RetroConfig.TerminalRange)。「会社端末でだけ」の確認は、隣の机の範囲と重ならないよう、狭くする。
-- サーバーから座標が取れない(OneSync でない・キャラクターがまだ出ていない)ときは、検査できないので「いない」とみなす(通さない)。
local warnedNoPed = false

function NearTerminal(src, kind, range)
    local ped = GetPlayerPed(src)

    if not ped or ped == 0 then
        if not warnedNoPed then
            warnedNoPed = true
            print(_U('[retro_console] プレイヤーの座標を取れないため、作業端末を使えません。サーバーで OneSync を有効にしてください(README 参照)'))
        end

        return false
    end

    local c = GetEntityCoords(ped)
    local range2 = (tonumber(range) or RetroConfig.TerminalRange or 6.0) ^ 2      -- 既定は、机に近づいて「使う」を選ぶ距離より、少し広め

    for _, d in ipairs(Terminals.list) do
        if not kind or d.kind == kind then
            local dx, dy = c.x - d.x, c.y - d.y
            local dz = d.z and (c.z - d.z) or 0.0          -- 高さも入れて測る(階が違えば、使えない)。z が無い端末(config の書き忘れ)だけ、平面で測る

            if dx * dx + dy * dy + dz * dz <= range2 then
                return true
            end
        end
    end

    return false
end

-- 重い処理(カートリッジの分割・合成。上限の大きさで数十 ms)を、同時に RetroConfig.Perf.MaxHeavy 件までにする(多数の人が同時に大きな保存をしても、
-- サーバーが詰まらないように)。順番を待つ間は、ほかの処理に譲る。10 秒待っても空かなければ、nil と理由と true(混雑)。イベント・コールバックの中で呼ぶこと。
local heavyActive = 0

function Heavy(fn, ...)
    local limit = (RetroConfig.Perf or {}).MaxHeavy or 2
    local waited = 0

    while heavyActive >= limit do
        Wait(20)
        waited = waited + 20

        if waited >= 10000 then
            return nil, _U('サーバーが混み合っています。少し待ってからもう一度やってください'), true
        end
    end

    heavyActive = heavyActive + 1
    local res = table.pack(pcall(fn, ...))
    heavyActive = heavyActive - 1

    if not res[1] then
        error(res[2], 0)
    end

    return table.unpack(res, 2, res.n)
end

function Online(src)
    return src ~= nil and GetPlayerName(src) ~= nil
end
