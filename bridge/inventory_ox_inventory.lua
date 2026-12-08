-- retro_console / bridge / inventory_ox_inventory.lua
-- ox_inventory。使っている API(導入済みのソースと、実機の動作で確認): Search('count' | 'slots', item, metadata) / CanCarryItem(src, item, count) / AddItem(src, item, count, metadata) と、
-- サーバーのイベント 'ox_inventory:usedItem'(使った人, アイテム名, スロット, metadata)。

Bridge.inventories.ox_inventory = {
    resource = 'ox_inventory',

    -- アイテムの個数
    itemCount = function(src, item)
        local ok, n = pcall(function() return exports.ox_inventory:Search(src, 'count', item) end)
        return ok and tonumber(n) or 0
    end,

    -- アイテムを持っている行(スロット)の一覧。metadata を渡すと、その値が合うものだけ。 { slot, name, metadata }
    itemSlots = function(src, item, metadata)
        local ok, slots = pcall(function() return exports.ox_inventory:Search(src, 'slots', item, metadata) end)
        return ok and slots or {}
    end,

    -- アイテムを 1 つ渡す。成功したら true。失敗したら false と、理由('full' = 持ちきれない / 'failed')
    giveItem = function(src, item, metadata)
        if not exports.ox_inventory:CanCarryItem(src, item, 1) then
            return false, 'full'
        end

        local ok = exports.ox_inventory:AddItem(src, item, 1, metadata)
        return ok and true or false, (not ok) and 'failed' or nil
    end,

    -- 持ち主 inv(プレイヤーの番号、または倉庫の名前)の持っている個数。倉庫は、登録してあれば、読み込まれていなくても数える(ox_inventory が読み込む)
    countIn = function(inv, item)
        local ok, n = pcall(function() return exports.ox_inventory:GetItemCount(inv, item) end)
        return ok and tonumber(n) or 0
    end,

    -- inv から、アイテムを count 個消す。消せたら true
    removeFrom = function(inv, item, count)
        local ok, done = pcall(function() return exports.ox_inventory:RemoveItem(inv, item, count) end)
        return ok and done and true or false
    end,

    -- プレイヤーの持ち物の、そのスロットのアイテムを 1 個消す(フロッピーを消すとき。どの 1 枚かを、スロットで指す)。ox_inventory の RemoveItem(inv, item, count, metadata, slot)
    removeSlot = function(src, item, slot)
        local ok, done = pcall(function() return exports.ox_inventory:RemoveItem(src, item, 1, nil, slot) end)
        return ok and done and true or false
    end,

    -- そのスロットの metadata を、まるごと置き換える(フロッピーの名前を変えるとき)。ox_inventory の SetMetadata(inv, slotId, metadata)
    setMetadata = function(src, slot, metadata)
        return pcall(function() return exports.ox_inventory:SetMetadata(src, slot, metadata) end)
    end,

    -- inv に、アイテムを count 個入れる(戻すとき)。入れられたら true
    addTo = function(inv, item, count)
        local ok, done = pcall(function() return exports.ox_inventory:AddItem(inv, item, count) end)
        return ok and done and true or false
    end,

    -- アイテムの表示名(無ければ nil)
    itemLabel = function(item)
        local ok, def = pcall(function() return exports.ox_inventory:Items(item) end)
        return ok and type(def) == 'table' and def.label or nil
    end,

    -- 倉庫(stash)を登録する(会社ごと。ox_inventory の機能。起動のたびに登録し直す)
    registerStash = function(id, label, slots, weight)
        exports.ox_inventory:RegisterStash(id, label, slots, weight)
    end,

    -- その人の画面に、倉庫を開く(サーバーが、会社のメンバーかを確かめたあとに呼ぶ。ox_inventory の forceOpenInventory)
    openStash = function(src, id)
        local ok = pcall(function() return exports.ox_inventory:forceOpenInventory(src, 'stash', id) end)
        return ok
    end,

    -- 倉庫の中身を全部消す(会社の解散のとき)
    clearStash = function(id)
        pcall(function() exports.ox_inventory:ClearInventory(id) end)
    end,

    -- 「アイテムを使う」を受け取る。handler(使った人, アイテム名, スロット, metadata)
    onItemUse = function(handler)
        AddEventHandler('ox_inventory:usedItem', function(src, name, slot, metadata)
            handler(src, name, slot, metadata)
        end)
    end,
}
