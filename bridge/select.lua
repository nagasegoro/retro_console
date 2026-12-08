-- retro_console / bridge / select.lua
-- 使うフレームワーク・インベントリを選び、ほかのファイルが使う共通の入口(Bridge.playerKey など)を作る。
--   RetroConfig.Framework = 'auto' | 'qbox' | 'qbcore' | 'esx' | 'standalone'
--   RetroConfig.Inventory = 'auto' | 'ox_inventory'
-- 'auto' は、起動している順(下の ORDER)に探す。見つからなければ、フレームワークは standalone、インベントリは「無し」(その場合は、はっきり知らせる)。
-- 起動の順番が前後しても動くように、選ぶのは、起動の直後から、見つかるまで(最大 WaitSeconds 秒)待ってから。

local FRAMEWORK_ORDER = { 'qbox', 'qbcore', 'esx' }          -- qbx_core は qb-core 互換も提供するので、Qbox を先に調べる
local INVENTORY_ORDER = { 'ox_inventory' }
local WAIT_SECONDS = 30

Bridge.fw, Bridge.inv = nil, nil            -- 選ばれた実装
Bridge.fwName, Bridge.invName = nil, nil

local function started(impl)
    return impl.resource == nil or GetResourceState(impl.resource) == 'started'
end

local function choose(registry, order, wanted)
    if wanted and wanted ~= 'auto' then
        local impl = registry[wanted]
        return impl and started(impl) and wanted or nil
    end

    for _, name in ipairs(order) do
        local impl = registry[name]

        if impl and started(impl) then
            return name
        end
    end

    return nil
end

-- 選ぶ。選べたら true。last = true(最後の試し)のとき、フレームワークが 'auto' で見つからなければ standalone にする
function Bridge.select(last)
    local fwWanted = RetroConfig.Framework or 'auto'

    local fw = choose(Bridge.frameworks, FRAMEWORK_ORDER, fwWanted)
    local inv = choose(Bridge.inventories, INVENTORY_ORDER, RetroConfig.Inventory or 'auto')

    if not fw and last and fwWanted == 'auto' then
        fw = 'standalone'
    end

    Bridge.fwName, Bridge.invName = fw, inv
    Bridge.fw = fw and Bridge.frameworks[fw] or nil
    Bridge.inv = inv and Bridge.inventories[inv] or nil
    return Bridge.fw ~= nil and Bridge.inv ~= nil
end

-- 起動時に選び(最大 WAIT_SECONDS 秒待つ)、結果をコンソールに出す
CreateThread(function()
    for _ = 1, WAIT_SECONDS do
        if Bridge.select() then
            break
        end

        Wait(1000)
    end

    if not Bridge.fw then
        Bridge.select(true)

        if Bridge.fwName == 'standalone' then
            print(_U('[retro_console] フレームワーク(qbx_core など)が見つからないので、standalone(職業なし)で動きます。使える人は RetroConfig.Access の Ace か Mode で決めてください'))
        end
    end

    if not Bridge.fw then
        print((_U('^1[retro_console] 指定のフレームワーク「%s」が起動していません(RetroConfig.Framework)^0')):format(tostring(RetroConfig.Framework)))
    end

    if not Bridge.inv then
        print((_U('^1[retro_console] インベントリ(%s)が起動していません。携帯機・カートリッジ・フロッピーを使えません(RetroConfig.Inventory)^0')):format(table.concat(INVENTORY_ORDER, ' / ')))
    else
        print((_U('[retro_console] フレームワーク: %s / インベントリ: %s')):format(tostring(Bridge.fwName), tostring(Bridge.invName)))
    end
end)

-- ---- 共通の入口(ほかのファイルは、これだけを使う) ---------------------------------------------------------------

-- キャラクターを表す文字列(識別子)。英数字と _ だけ・64 文字まで。キャラクターを選んでいない(まだ入っていない)ときは nil。
-- サーバーの中だけで使う(画面・NUI には出さない)
function Bridge.playerKey(src)
    local key = Bridge.fw and Bridge.fw.playerKey(src)

    if not key or key == '' then
        return nil
    end

    return (tostring(key):gsub('[^%w]', '_'):sub(1, 64))
end

-- 表示名(カートリッジの作者名・会社のメンバー名の控えに使う)。記号は取り除く(CleanText)
function Bridge.playerName(src)
    local name = Bridge.fw and Bridge.fw.playerName(src) or GetPlayerName(src) or ''
    return CleanText(name, 60) or CleanText(GetPlayerName(src) or '', 60) or 'Player'
end

-- 職業 { name, grade }。職業の無い環境や、無職のときは nil
function Bridge.job(src)
    return Bridge.fw and Bridge.fw.job(src) or nil
end

-- 遊んでよいか(キャラクターが入っていれば誰でも)
function Bridge.canPlay(src)
    return Bridge.playerKey(src) ~= nil
end

-- 持ち物 -------------------------------------------------------------------------------------------------

function Bridge.itemCount(src, item)
    return Bridge.inv and Bridge.inv.itemCount(src, item) or 0
end

function Bridge.itemSlots(src, item, metadata)
    return Bridge.inv and Bridge.inv.itemSlots(src, item, metadata) or {}
end

local GIVE_FAIL = {
    full = _U('持ち物がいっぱいです'),
    failed = _U('アイテムを追加できませんでした'),
}

-- アイテムを渡す。成功したら true。失敗したら false と理由の文
function Bridge.giveItem(src, item, metadata)
    if not Bridge.inv then
        return false, GIVE_FAIL.failed
    end

    local ok, why = Bridge.inv.giveItem(src, item, metadata)
    return ok, (not ok) and (GIVE_FAIL[why] or GIVE_FAIL.failed) or nil
end

-- 倉庫・消費(インベントリ)。inv = プレイヤーの番号 または 倉庫の名前
function Bridge.itemCountIn(inv, item)
    return Bridge.inv and Bridge.inv.countIn and Bridge.inv.countIn(inv, item) or 0
end

function Bridge.removeFrom(inv, item, count)
    return Bridge.inv and Bridge.inv.removeFrom and Bridge.inv.removeFrom(inv, item, count) or false
end

function Bridge.removeSlot(src, item, slot)
    return Bridge.inv and Bridge.inv.removeSlot and Bridge.inv.removeSlot(src, item, slot) or false
end

function Bridge.setMetadata(src, slot, metadata)
    return Bridge.inv and Bridge.inv.setMetadata and Bridge.inv.setMetadata(src, slot, metadata) or false
end

function Bridge.addTo(inv, item, count)
    return Bridge.inv and Bridge.inv.addTo and Bridge.inv.addTo(inv, item, count) or false
end

function Bridge.itemLabel(item)
    return Bridge.inv and Bridge.inv.itemLabel and Bridge.inv.itemLabel(item) or item
end

function Bridge.stashSupported()
    return Bridge.inv ~= nil and Bridge.inv.registerStash ~= nil
end

function Bridge.registerStash(id, label, slots, weight)
    if Bridge.stashSupported() then
        Bridge.inv.registerStash(id, label, slots, weight)
    end
end

function Bridge.openStash(src, id)
    return Bridge.stashSupported() and Bridge.inv.openStash(src, id) or false
end

function Bridge.clearStash(id)
    if Bridge.stashSupported() then
        Bridge.inv.clearStash(id)
    end
end

-- お金(現金)。フレームワークが対応していなければ、moneySupported() が false(費用 0 のときだけ使える)
function Bridge.moneySupported()
    return Bridge.fw ~= nil and Bridge.fw.getMoney ~= nil
end

function Bridge.getMoney(src)
    return Bridge.moneySupported() and Bridge.fw.getMoney(src) or 0
end

function Bridge.removeMoney(src, amount, reason)
    return Bridge.moneySupported() and Bridge.fw.removeMoney(src, amount, reason) or false
end

function Bridge.addMoney(src, amount, reason)
    return Bridge.moneySupported() and Bridge.fw.addMoney(src, amount, reason) or false
end

-- 「アイテムを使う」を受け取る。handler(使った人, アイテム名, スロット, metadata)。インベントリが選ばれたあとに登録する
function Bridge.onItemUse(handler)
    CreateThread(function()
        for _ = 1, (WAIT_SECONDS + 10) * 2 do
            if Bridge.inv then
                return Bridge.inv.onItemUse(handler)
            end

            Wait(500)
        end
    end)
end

-- 画面に通知を出す(ox_lib)
function Bridge.notify(src, text, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = _U(RetroConfig.Title or 'Retro Console'), description = text, type = kind or 'inform' })
end
