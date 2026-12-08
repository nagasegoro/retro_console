-- retro_console / server / main.lua
-- 「作る側(開発端末)」と「遊ぶ側(携帯機+カートリッジ)」をはっきり分けた、サーバー側の処理のうち、カートリッジ(ROM)と携帯機の部分。
-- 会社・プロジェクト(main)・フロッピー・作業端末は server/company.lua(データベース)。サーバーはカートリッジの中身(TIC-80 の .tic)を解釈しない。
--
-- 【保存の形】カートリッジの中身(ROM。「カートリッジに焼く」で作られる。プロジェクトの main の、そのときの最新のコピー)は、データベースの roms 表(store.lua)。
--   カートリッジ(アイテム retro_cartridge)には、metadata = { cartId, title, label, description, author } だけを持たせる。
--   → 持ち物の見た目の情報に過ぎない。遊ぶときは、サーバーが ROM の記録から取り直す(metadata は信用しない)。管理者が無効にした ROM は遊べない。
--   ※ 2026-12-05 までは、data/roms.json と data/roms/<cartId>.b64 のファイルだった。初めての起動のときに、データベースへ一度だけ取り込む(ファイルは残す)。
--
-- 【画面(NUI)の状態】Session[src](company.lua)= { mode = 'dev' | 'picker' | 'play', ... }。

local lastPublish = {}      -- [src] = GetGameTimer()
local lastUse = {}          -- [src] = GetGameTimer()

local function deny(src, text)
    Bridge.notify(src, text, 'error')
    TriggerClientEvent('retro_console:client:denied', src)
end

-- ---- 作業端末(作る側) -------------------------------------------------------------------------------------
-- 会社・プロジェクト(main)・フロッピー・端末の処理は company.lua。ここは、その続き(保存の受け取りと、カートリッジに焼く)。

-- フロッピーの保存(NUI から。開いているフロッピーのファイルが変わったら、そのまま受け取る)
RegisterNetEvent('retro_console:server:saveCart', function(name, data)
    Company.save(source, name, data)
end)

-- 「カートリッジに焼く」: プロジェクトの main(3 つの部品を合成した最新)を、完成品(ROM)としてコピーし、カートリッジのアイテムを渡す。
-- 焼けるのは、その会社のメンバー(作業端末の近くで)。結果は { ok, err }
lib.callback.register('retro_console:cb:burn', function(src, projectId, title)
    if tooFast(lastPublish, src, RetroConfig.Timing.BurnMs) then
        return { ok = false, err = _U('少し待ってからもう一度やってください') }
    end

    local info, why = Company.forBurn(src, projectId)

    if not info then
        return { ok = false, err = why }
    end

    title = CleanText(title, RetroConfig.Cart.MaxTitle)

    if not title then
        return { ok = false, err = (_U('タイトルは 1〜%d 文字で入れてください')):format(RetroConfig.Cart.MaxTitle) }
    end

    if Store.countRoms(info.company.id) >= RetroConfig.Cart.MaxRomsPerAuthor then
        return { ok = false, err = (_U('この会社は、カートリッジを %d 本までしか作れません')):format(RetroConfig.Cart.MaxRomsPerAuthor) }
    end

    local data = info.data                  -- main の、部品を合成した最新

    if not validBase64(data) then
        return { ok = false, err = _U('作品のデータが正しくありません(大きすぎる可能性があります)') }
    end

    local id

    repeat
        id = ('r%d_%04x'):format(os.time(), math.random(0, 0xFFFF))
    until not Store.romInfo({ id })[id]

    -- クレジット(main に反映した人たち。重複はまとめる)
    local seen, credits = {}, {}

    for _, n in ipairs(info.credits) do
        if not seen[n] then
            seen[n] = true
            credits[#credits + 1] = n
        end
    end

    -- 順序: 材料と費用の確認・消費 → ROM を登録 → アイテムを渡す。失敗したら、登録を取り消して、消費したものを戻す
    local paid, payWhy, took = Business.charge(src, info.company.id, (_U('カートリッジ「%s」')):format(title))

    if not paid then
        return { ok = false, err = payWhy }
    end

    local saved = Store.insertRom({
        id = id, companyId = info.company.id, projectId = info.project.id, version = info.project.version, title = title, projectName = info.project.name,
        authorName = info.company.name, burnedBy = info.cid, credits = credits, data = data,
    })

    if not saved then
        Business.refund(src, info.company.id, took, 'rom insert failed')
        return { ok = false, err = _U('カートリッジを書き込めませんでした(保存に失敗)') }
    end

    local ok, err = Bridge.giveItem(src, RetroConfig.Items.cartridge, Business.cartMetadata(id, title, info.company.name, credits))

    if not ok then
        Store.deleteRom(id)
        Business.refund(src, info.company.id, took, 'give item failed')
        return { ok = false, err = err or _U('カートリッジを渡せませんでした') }
    end

    Log.write('burn', src, (_U('「%s」(会社「%s」のプロジェクト #%d main v%d)をカートリッジ %s に焼いた')):format(title, info.company.name, info.project.id, info.project.version, id), info.company.id)
    TriggerEvent('retro_console:burned', src, id, info.company.id, title)        -- ほかのリソース向け(サーバー内のイベント)
    return { ok = true, title = title }
end)

-- ---- 携帯機(遊ぶ側) ---------------------------------------------------------------------------------------

-- 持っているカートリッジのうち、ROM の記録があって、無効にされていないもの(表示用の題名・作者は、サーバーの記録から取る)
local function ownedCartridges(src)
    local slots, ids = Bridge.itemSlots(src, RetroConfig.Items.cartridge), {}

    for _, s in ipairs(slots) do
        local id = s.metadata and s.metadata.cartId

        if validId(id) then
            ids[#ids + 1] = id
        end
    end

    local info, list = Store.romInfo(ids), {}

    for _, s in ipairs(slots) do
        local id = s.metadata and s.metadata.cartId
        local rom = validId(id) and info[id]

        if rom and not rom.disabled then
            list[#list + 1] = { cartId = id, title = rom.title, author = rom.author_name, slot = s.slot }
        end
    end

    return list
end

-- 携帯機を使う → 持っているカートリッジを選ぶ画面
local function openPicker(src)
    if Session[src] then
        return
    end

    if not Bridge.canPlay(src) then
        return
    end

    Session[src] = { mode = 'picker' }
    local list = ownedCartridges(src)
    dbg(('picker: %s カートリッジ %d 本'):format(GetPlayerName(src), #list))
    TriggerClientEvent('retro_console:client:open', src, 'picker', { cartridges = list })
end

-- ROM の中身を読む。無い・無効にされているときは nil と理由
local function readRom(id)
    if not validId(id) then
        return nil, _U('このカートリッジは、読み込めません(中身が見つかりません)')
    end

    local rom = Store.rom(id)

    if not rom or not rom.data or rom.data == '' then
        return nil, _U('このカートリッジは、読み込めません(中身が見つかりません)')
    end

    if rom.disabled then
        return nil, _U('このカートリッジは、管理者によって使えなくされています')
    end

    return rom.data
end

-- カートリッジを使う → 携帯機を持っていれば、選ぶ画面は出さず、そのゲームが直接始まる
local function playCartridge(src, metadata)
    if Session[src] or not Bridge.canPlay(src) then
        return
    end

    if Bridge.itemCount(src, RetroConfig.Items.handheld) < 1 then
        return Bridge.notify(src, _U('遊ぶには、レトロ携帯機が必要です'), 'error')
    end

    local data, why = readRom(metadata and metadata.cartId)

    if not data then
        return Bridge.notify(src, why, 'error')
    end

    Session[src] = { mode = 'play' }
    dbg(('play(直接): %s %s'):format(GetPlayerName(src), tostring(metadata.cartId)))
    TriggerClientEvent('retro_console:client:open', src, 'play', { cart = data })
end

-- 「アイテムを使う」(インベントリごとの違いは bridge が吸収する。引数: 使った人, アイテム名, スロット, metadata)
Bridge.onItemUse(function(src, name, slot, metadata)
    if name ~= RetroConfig.Items.handheld and name ~= RetroConfig.Items.cartridge then
        return
    end

    if tooFast(lastUse, src, RetroConfig.Timing.UseMs) then
        return
    end

    if name == RetroConfig.Items.handheld then
        openPicker(src)
    else
        playCartridge(src, metadata)
    end
end)

-- 選ぶ画面で、カートリッジを決めた(NUI → Lua → ここ)。持っているか(スロットとカートリッジの識別が一致するか)を調べてから、中身を送る
RegisterNetEvent('retro_console:server:play', function(cartId, slot)
    local src = source
    local s = Session[src]

    if not s or s.mode ~= 'picker' or not validId(cartId) or type(slot) ~= 'number' then
        return
    end

    if Bridge.itemCount(src, RetroConfig.Items.handheld) < 1 then
        return deny(src, _U('遊ぶには、レトロ携帯機が必要です'))
    end

    local owned = false

    for _, it in ipairs(Bridge.itemSlots(src, RetroConfig.Items.cartridge)) do
        if it.slot == slot and it.metadata and it.metadata.cartId == cartId then
            owned = true
            break
        end
    end

    local data, why = nil, _U('このカートリッジは、読み込めません')

    if owned then
        data, why = readRom(cartId)
    end

    if not data then
        return deny(src, why)
    end

    Session[src] = { mode = 'play' }
    dbg(('play(選択): %s %s'):format(GetPlayerName(src), cartId))
    TriggerClientEvent('retro_console:client:play', src, data)
end)

-- 画面が閉じた(NUI の ✕ / Ctrl+Shift+Q / 死亡などで自動で閉じた)
RegisterNetEvent('retro_console:server:closed', function()
    local src = source
    Company.flush(src)             -- 閉じる直前の保存が、保留されていたら、いま保存する
    Session[src] = nil
end)

-- ---- 開発用の補助(RetroConfig.Debug が true のときだけ。管理者だけ: restricted=true は ace command.retro_setup が要る) ----
-- /retro_setup : 自分にレトロ携帯機を1つ渡す(試すとき、/giveitem を打つ手間を省く)。会社は、机の開発端末のメニューから作る
if RetroConfig.Debug then
    RegisterCommand('retro_setup', function(src)
        if src == 0 then
            return print(_U('[retro_console] /retro_setup は、ゲームの中から使ってください'))
        end

        if not Bridge.playerKey(src) then
            return Bridge.notify(src, _U('キャラクターを選んでから使ってください'), 'error')
        end

        if Bridge.itemCount(src, RetroConfig.Items.handheld) > 0 then
            return Bridge.notify(src, _U('携帯機: 持っています'), 'inform')
        end

        local ok, why = Bridge.giveItem(src, RetroConfig.Items.handheld)
        Bridge.notify(src, ok and _U('携帯機を1つ渡しました') or (_U('携帯機を渡せませんでした: ') .. tostring(why)), ok and 'inform' or 'error')
        dbg(('retro_setup: %s → %s'):format(GetPlayerName(src), ok and '携帯機を渡した' or tostring(why)))
    end, true)
end

-- ---- 旧: ファイル保存の ROM を、データベースへ(一度だけ) -------------------------------------------------------------

-- data/roms.json と data/roms/<id>.b64 を、roms 表に取り込む。ファイルは消さない。取り込み済みの印は、meta の roms_imported
function ImportRomFiles()
    if Store.getMeta('roms_imported') then
        return 0
    end

    local old, n = loadJson('data/roms.json'), 0

    if next(old) == nil then
        return 0                  -- 旧ファイルが無い(新しい導入・フォルダを別の場所に移した)。印は付けない(あとで旧ファイルが見つかれば、そのとき取り込む)
    end

    for id, r in pairs(old) do
        local data = validId(id) and LoadResourceFile(RES, ('data/roms/%s.b64'):format(id)) or nil
        data = data and data:gsub('%s', '') or nil

        if type(r) == 'table' and data and validBase64(data) then
            local ok = Store.insertRom({
                id = id, companyId = tonumber(r.companyId) or 0, projectId = tonumber(r.projectId) or 0, version = tonumber(r.version) or 0,
                title = CleanText(tostring(r.title or ''), 100) or id, projectName = CleanText(tostring(r.name or ''), 100) or '',
                authorName = CleanText(tostring(r.authorName or ''), 100) or '', burnedBy = tostring(r.author or ''):sub(1, 64),
                credits = type(r.credits) == 'table' and r.credits or {}, data = data,
            })

            if ok then
                n = n + 1
            end
        end
    end

    Store.setMeta('roms_imported', os.time())

    if n > 0 then
        print((_U('[retro_console] 旧形式(ファイル)のカートリッジを %d 本、データベースに取り込みました(ファイル data/roms/ は、そのまま残してあります)')):format(n))
    end

    return n
end

CreateThread(function()
    for _ = 1, 240 do
        if Company.ready then
            return ImportRomFiles()
        end

        Wait(500)
    end
end)

-- ---- 診断(RetroConfig.Debug が true のときだけ) -----------------------------------------------------------------

-- NUI(TIC-80)の起動結果・ログ。サーバーコンソール(fxserver.log)に出す。デバッグ以外では、このイベントは登録しない。
local logCount = {}

if RetroConfig.Debug then
    RegisterNetEvent('retro_console:server:diag', function(kind, text)
        local src = source
        logCount[src] = (logCount[src] or 0) + 1

        if logCount[src] > 400 or type(text) ~= 'string' then      -- 洪水防止
            return
        end

        dbg(('NUI[%s] %s'):format(tostring(kind), text:sub(1, 400)))
    end)
end

AddEventHandler('playerDropped', function()
    local src = source
    Company.dropped(src)
    Session[src], lastPublish[src], lastUse[src], logCount[src] = nil, nil, nil, nil
end)
