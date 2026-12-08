-- retro_console / server / terminals.lua
-- 作業端末(会社・コード・絵・音楽)を置く場所。端末は「ポイント」だけ: 物(机)は出さない。机などは、ハウジング・MLO が用意したものを使い、
-- 指定した位置に、ALT(ox_target)のメニューだけを置く(2026-12-06 ユーザー決定)。場所は、次の 2 通りで決める(2026-12-05 ユーザー決定: 両方):
--   1) config.lua の RetroConfig.Terminals(初期値。標準のマップ用)
--   2) 管理者が、ゲーム内で置きたい場所を見てコマンド(retro_terminal_point。server/admin.lua)。位置はデータベースの terminals 表に保存する。
--      一度でもコマンドで置くと、config の初期値は使わず、データベースの一覧だけを使う(meta の terminals_custom)。retro_terminal_reset で、初期値に戻せる。
-- サーバーが持つ一覧(Terminals.list)が正で、距離の確認(util.lua の NearTerminal)にも、クライアントへの配信にも、これを使う。
-- 一覧の 1 件 = { id(データベースの番号。config の初期値のものは無い), kind, x, y, z }。z(高さ)は大事: 階が違えば使えない(距離は、高さも入れて測る)。

Terminals = { list = {}, ready = false, custom = false }

local MAX_TERMINALS = 30

local function defaults()
    local out = {}

    for _, d in ipairs(RetroConfig.Terminals or {}) do
        out[#out + 1] = { kind = d.kind, x = d.x, y = d.y, z = d.z }
    end

    return out
end

Terminals.list = defaults()           -- データベースが使えるようになるまでは、初期値

-- 全員(または target)に、いまの一覧を送る
function Terminals.push(target)
    TriggerClientEvent('retro_console:client:terminals', target or -1, Terminals.list)
end

-- 起動時(データベースの準備のあと)。印があればデータベースの一覧、無ければ config の初期値
function Terminals.load()
    Terminals.custom = Store.getMeta('terminals_custom') == '1'
    Terminals.list = Terminals.custom and Store.terminals() or defaults()
    Terminals.ready = true
    Terminals.push()
end

-- 置く。置けたら、その 1 件。上限を超えるときは nil と理由
function Terminals.add(kind, x, y, z)
    if Terminals.custom and #Terminals.list >= MAX_TERMINALS then
        return nil, _U('端末は %d 台までです'):format(MAX_TERMINALS)
    end

    if not Terminals.custom then
        Store.setMeta('terminals_custom', '1')         -- 初めて置くとき: 初期値は使わず、自分で置いたものだけにする
        Terminals.custom, Terminals.list = true, {}
    end

    local id = Store.addTerminal(kind, x, y, z)
    local d = { id = id, kind = kind, x = x, y = y, z = z }
    Terminals.list[#Terminals.list + 1] = d
    Terminals.push()
    return d
end

-- (x, y, z) に一番近い端末(max m 以内。高さも入れて測る。z を省くと、平面で測る)を外す。外せたら、その 1 件
function Terminals.removeNear(x, y, max, z)
    local best, bestD

    for i, d in ipairs(Terminals.list) do
        local dist = math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2 + ((z and d.z) and (d.z - z) ^ 2 or 0))

        if dist <= max and (not bestD or dist < bestD) then
            best, bestD = i, dist
        end
    end

    if not best then
        return nil
    end

    local d = table.remove(Terminals.list, best)

    if d.id then
        Store.removeTerminal(d.id)
    end

    Terminals.push()
    return d
end

-- 初期値(config.lua)に戻す
function Terminals.reset()
    Store.clearTerminals()
    Store.deleteMeta('terminals_custom')
    Terminals.custom, Terminals.list = false, defaults()
    Terminals.push()
end

-- クライアントが、起動したときに一覧をもらう
lib.callback.register('retro_console:cb:terminalList', function()
    for _ = 1, 75 do                          -- データベースの準備を、最大 15 秒待つ(だめなら初期値を返す)
        if Terminals.ready then
            break
        end

        Wait(200)
    end

    return Terminals.list
end)
