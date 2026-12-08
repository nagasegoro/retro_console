-- retro_console / server / business.lua
-- 会社を「お店」のように扱う部分: 会社の倉庫(材料の納品先)・カートリッジを作るときの材料と費用・会社を作るときの費用。
-- どれも、Qbox / ox_inventory の標準の部品に乗せている(新しい仕組みは作らない):
--   * 倉庫 = ox_inventory の stash(RegisterStash)。会社ごとに 1 つ(名前 retro_company_<会社の番号>)。開けるのは、サーバーが「会社のメンバー・職業・端末の近く」を確かめたあと(forceOpenInventory)。
--   * 材料 = ox_inventory のアイテム。入手の方法(お店 = data/shops.lua、クラフト台 = data/crafting.lua、納品の仕事 など)は、サーバーの経済に任せる。install/ox_inventory/ に例がある。
--   * お金 = フレームワークの現金(Qbox: qbx_core の RemoveMoney / AddMoney)。
-- 設定は RetroConfig.Burn(材料・費用・どこから消費するか)と RetroConfig.Company.FoundFee(設立の費用)。どちらも、既定は「なし」。
-- 順序(お金・材料が絡む処理の決まり): 確認 → 消費 → 本体の処理 → 失敗したら、戻す。消費・戻しは、理由つきで記録する(Log)。

Business = {}

function Business.stashId(companyId)
    return ('retro_company_%d'):format(companyId)
end

-- 会社の倉庫を登録する(起動のとき・会社を作ったとき)
function Business.registerStash(company)
    local C = RetroConfig.Company or {}
    Bridge.registerStash(Business.stashId(company.id), company.name, C.StashSlots or 50, C.StashWeight or 100000)
end

function Business.registerAll()
    for _, c in ipairs(Store.companyList()) do
        Business.registerStash(c)
    end
end

-- カートリッジのアイテムに持たせる metadata(見た目の情報だけ。遊ぶときは、サーバーが ROM の記録から取り直す)。焼くときも、店で買うときも、同じ形
function Business.cartMetadata(id, title, companyName, credits)
    local desc = (_U('制作: %s / スタッフ: %s')):format(companyName, table.concat(credits or {}, '、'))
    local cut = utf8.len(desc) and utf8.len(desc) > 100 and utf8.offset(desc, 101)

    if cut then
        desc = desc:sub(1, cut - 1) .. '…'            -- 文字の途中で切らない(UTF-8)
    end

    return { cartId = id, title = title, author = companyName, label = title, description = desc }
end

-- 会社の解散のとき: 倉庫の中身を消す
function Business.clearStash(companyId)
    Bridge.clearStash(Business.stashId(companyId))
end

-- 必要な材料の一覧(設定を整えたもの): { { item, count } }
-- key = 設定の名前: 'Burn'(カートリッジを焼く)/ 'Floppy'(新しいフロッピーを作る。材料は、持ち物からだけ)。省くと 'Burn'
function Business.materials(key)
    local out = {}

    for _, m in ipairs((RetroConfig[key or 'Burn'] or {}).Materials or {}) do
        if type(m.item) == 'string' and (tonumber(m.count) or 0) >= 1 then
            out[#out + 1] = { item = m.item, count = math.floor(tonumber(m.count)) }
        end
    end

    return out
end

-- 材料を消費する場所: 'stash' = 会社の倉庫 / 'player' = 作る人の持ち物
local function sourceOf(src, companyId, key)
    if key == 'Floppy' or (RetroConfig[key or 'Burn'] or {}).Source ~= 'stash' then
        return src, _U('持ち物')              -- 既定: 焼く人の持ち物(空のカートリッジを持って、端末で焼く)
    end

    return Business.stashId(companyId), _U('会社の倉庫')
end

-- 画面に出す情報: { materials = { { item, label, need, have } }, fee, where = 場所の名前, money = いまの現金 }
function Business.burnInfo(src, companyId, key)
    local inv, where = sourceOf(src, companyId, key)
    local list = {}

    for _, m in ipairs(Business.materials(key)) do
        list[#list + 1] = { item = m.item, label = Bridge.itemLabel(m.item), need = m.count, have = Bridge.itemCountIn(inv, m.item) }
    end

    return { materials = list, fee = tonumber((RetroConfig[key or 'Burn'] or {}).Fee) or 0, where = where, money = Bridge.getMoney(src) }
end

-- 戻す(消費したものを返す)
function Business.refund(src, companyId, took, why, key)
    local inv = sourceOf(src, companyId, key)

    for _, m in ipairs(took.items) do
        if not Bridge.addTo(inv, m.item, m.count) then
            Log.write('burn', src, (_U('【要確認】材料を戻せませんでした: %s ×%d(%s)')):format(m.item, m.count, tostring(why)), companyId)
        end
    end

    if took.money > 0 and not Bridge.addMoney(src, took.money, 'retro_console: refund') then
        Log.write('burn', src, (_U('【要確認】費用を戻せませんでした: $%d(%s)')):format(took.money, tostring(why)), companyId)
    end
end

-- 材料と費用を確認して、消費する。成功: true, nil, took(戻すときに使う)。失敗: false, 理由(画面に出す文)
function Business.charge(src, companyId, reason, key)
    local mats = Business.materials(key)
    local fee = tonumber((RetroConfig[key or 'Burn'] or {}).Fee) or 0

    if #mats == 0 and fee <= 0 then
        return true, nil, { items = {}, money = 0 }
    end

    local inv, where = sourceOf(src, companyId, key)

    if #mats > 0 and inv ~= src and not Bridge.stashSupported() then
        return false, _U('会社の倉庫を使えません(インベントリが対応していません)')
    end

    if fee > 0 and not Bridge.moneySupported() then
        return false, (_U('この環境では、費用(お金)を扱えません(config の %s.Fee を 0 にしてください)')):format(key or 'Burn')
    end

    for _, m in ipairs(mats) do
        local have = Bridge.itemCountIn(inv, m.item)

        if have < m.count then
            return false, (_U('材料が足りません: %s ×%d(%s に %d 個)')):format(Bridge.itemLabel(m.item), m.count, where, have)
        end
    end

    if fee > 0 and Bridge.getMoney(src) < fee then
        return false, (_U('費用が足りません: $%d')):format(fee)
    end

    local took = { items = {}, money = 0 }

    for _, m in ipairs(mats) do
        if not Bridge.removeFrom(inv, m.item, m.count) then
            Business.refund(src, companyId, took, reason, key)
            return false, _U('材料を消費できませんでした')
        end

        took.items[#took.items + 1] = m
    end

    if fee > 0 then
        if not Bridge.removeMoney(src, fee, 'retro_console: ' .. tostring(reason)) then
            Business.refund(src, companyId, took, reason, key)
            return false, (_U('費用が足りません: $%d')):format(fee)
        end

        took.money = fee
    end

    local parts = {}

    for _, m in ipairs(took.items) do
        parts[#parts + 1] = ('%s ×%d'):format(m.item, m.count)
    end

    Log.write('burn', src, (_U('消費: %s%s(%s)')):format(table.concat(parts, ', '), took.money > 0 and (' + $' .. took.money) or '', tostring(reason)), companyId)
    return true, nil, took
end
