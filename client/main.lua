-- retro_console / client / main.lua
-- 画面(NUI)を開く・閉じる、作業端末(担当ごとの机と小道具)を置く、の 2 つ。TIC-80 本体は NUI(web/)の中で動く。
--
--   作る側    : 会社のメンバーが、担当ごとの作業端末(コード / 絵とマップ / 音楽の机)で「○○端末を使う」(ox_target)→ メニュー(company_ui.lua)→
--               フロッピー(担当の作業ファイル)を入れる → TIC-80(その担当の画面だけ)→ OpenDevUi(project)
--   遊ぶ側    : インベントリで「レトロ携帯機」を使う → 持っているカートリッジの一覧 → mode 'picker' → 選ぶと遊べる
--               インベントリで「ゲームカートリッジ」を使う(携帯機を持っていれば)→ 一覧を出さず、直接そのゲームが始まる → mode 'play'
--   (インベントリのアイテムを使う処理は、サーバー側 server/main.lua が受ける。ここでは、サーバーからの「開いて」の指示を受けるだけ)

local isOpen = false
local waiting = false              -- 開発端末の「開いて」をサーバーに頼んで、返事を待っている間
local animStarted = false
local lastBeat = 0                 -- NUI(ページ)から最後に「生きている」と知らせが来た時刻。ゲームが固まる(無限ループなど)と、止まる
local nuiHung = false              -- 画面が固まったまま(知らせが途絶えた)。知らせが戻るまで、新しく開かない
local radarWasHidden = nil         -- 開く前のレーダー(ミニマップ)の状態。閉じるときに戻す

local function dbg(...)
    if RetroConfig.Debug then
        print(('[retro_console] %s'):format(table.concat({ ... }, ' ')))
    end
end

local function notify(msg, kind)
    lib.notify({ title = _U('携帯機'), description = msg, type = kind or 'inform' })
end

-- 今、画面を開いてよいか。戻り値: 可否, 理由
local function canOpen()
    local ped = PlayerPedId()

    if nuiHung then
        return false, _U('前回のゲーム画面が固まったままです。再接続すると直ります')
    end

    if IsEntityDead(ped) then
        return false, _U('死亡中は使えません')
    end

    if IsPedInAnyVehicle(ped, false) then
        return false, _U('乗り物の中では使えません')
    end

    if IsPedRagdoll(ped) or IsPedFalling(ped) or IsPedSwimming(ped) then
        return false, _U('いまは使えません(転倒中・落下中・水中)')
    end

    return true
end

-- ---- キャラクターの動き・レーダー ----------------------------------------------------------------------------

-- 遊ぶとき: 携帯機を両手で持って見下ろす動きにする / 戻す。
--   アニメーション(TaskPlayAnim)+ 手に持つ小道具(プロップ。ネットワークに出すので、ほかのプレイヤーにも見える)。
--   アニメを読み込めないときは、スマホを見るシナリオで代用する。
local H = {                          -- 実行中の設定(デバッグコマンドで調整できるよう、config のコピーを持つ)
    anim = { dict = RetroConfig.Hold.anim.dict, clip = RetroConfig.Hold.anim.clip, flag = RetroConfig.Hold.anim.flag },
    animFemale = { dict = RetroConfig.Hold.animFemale.dict, clip = RetroConfig.Hold.animFemale.clip, flag = RetroConfig.Hold.animFemale.flag },
    profiles = {},                   -- 小道具の候補(モデル名・骨・位置・向き)。上から順に、存在する最初のものを使う
    active = nil,                    -- いま手に持っている小道具の設定(profiles の1つ)
}

for _, m in ipairs(RetroConfig.Hold.models) do
    H.profiles[#H.profiles + 1] = {
        name = m.name, bone = m.bone,
        pos = vec3(m.pos.x + 0.0, m.pos.y + 0.0, m.pos.z + 0.0),
        rot = vec3(m.rot.x + 0.0, m.rot.y + 0.0, m.rot.z + 0.0),
    }
end

local heldObj = nil                  -- 手に持っている小道具
local heldAnim = nil                 -- 再生中のアニメ { dict, clip }。シナリオ代用のときは nil

local function diag(kind, text)
    if RetroConfig.Debug then          -- デバッグのときだけ、サーバーのコンソールへ送る(サーバーも、デバッグのときだけ受け取る)
        TriggerServerEvent('retro_console:server:diag', kind, text)
    end
end

-- 小道具をいま付け直す(位置・向き・骨の調整用にも使う)
local function attachProp()
    local p = H.active

    if p and heldObj and DoesEntityExist(heldObj) then
        local ped = PlayerPedId()
        AttachEntityToEntity(heldObj, ped, GetPedBoneIndex(ped, p.bone),
            p.pos.x, p.pos.y, p.pos.z, p.rot.x, p.rot.y, p.rot.z, true, true, false, true, 1, true)
    end
end

local function loadAnimDict(dict)
    if not DoesAnimDictExist(dict) then
        return false
    end

    RequestAnimDict(dict)
    local limit = GetGameTimer() + 3000

    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > limit then
            return false
        end

        Wait(0)
    end

    return true
end

local function createHeldProp()
    local names = {}

    for _, prof in ipairs(H.profiles) do
        if not animStarted then
            return
        end

        names[#names + 1] = prof.name
        local hash = GetHashKey(prof.name)

        if IsModelInCdimage(hash) then
            RequestModel(hash)
            local limit = GetGameTimer() + 3000

            while not HasModelLoaded(hash) do
                if GetGameTimer() > limit then
                    break
                end

                Wait(0)
            end

            if HasModelLoaded(hash) and animStarted then      -- 読み込みの間に閉じられていたら、作らない
                local c = GetEntityCoords(PlayerPedId())
                heldObj = CreateObject(hash, c.x, c.y, c.z, true, true, false)       -- ネットワークに出す(ほかの人にも見える)
                SetEntityCollision(heldObj, false, false)
                SetModelAsNoLongerNeeded(hash)
                H.active = prof
                attachProp()
                diag('hold', ('小道具: %s'):format(prof.name))
                return
            end
        else
            diag('hold', ('モデルがありません: %s(次の候補へ)'):format(prof.name))
        end
    end

    diag('hold', '小道具: 使えるモデルがありません(' .. table.concat(names, ', ') .. ')。持たずにアニメだけ再生します')
end

local function animStart()
    if not RetroConfig.Hold.enabled or animStarted then
        return
    end

    animStarted = true

    CreateThread(function()      -- 読み込みを待つので、別スレッド(待っている間に閉じられたら、やめる)
        local ped = PlayerPedId()
        local a = (IsPedMale(ped) or not H.animFemale) and H.anim or H.animFemale      -- 男性/女性で、動きを選ぶ
        local loaded = loadAnimDict(a.dict)

        if not animStarted then
            return
        end

        if loaded then
            TaskPlayAnim(ped, a.dict, a.clip, 3.0, -3.0, -1, a.flag, 0.0, false, false, false)
            heldAnim = { dict = a.dict, clip = a.clip }
            createHeldProp()
        else
            diag('hold', ('アニメを読み込めません: %s → シナリオで代用'):format(a.dict))
            TaskStartScenarioInPlace(ped, RetroConfig.Hold.fallbackScenario, 0, true)
            heldAnim = nil
        end
    end)
end

local function animStop()
    if not animStarted then
        return
    end

    animStarted = false
    local ped = PlayerPedId()

    if heldAnim then
        StopAnimTask(ped, heldAnim.dict, heldAnim.clip, 2.0)
        RemoveAnimDict(heldAnim.dict)
        heldAnim = nil
    else
        ClearPedTasks(ped)
    end

    if heldObj then
        if DoesEntityExist(heldObj) then
            DeleteEntity(heldObj)
        end

        heldObj = nil
    end

    H.active = nil
end

-- 開いている間は、ゲームのレーダー(ミニマップ)を隠す(暗い背景越しに見えて、じゃまなため)。閉じたら元に戻す
local function radarHide()
    if radarWasHidden == nil then
        radarWasHidden = IsRadarHidden()
        DisplayRadar(false)
    end
end

local function radarRestore()
    if radarWasHidden ~= nil then
        DisplayRadar(not radarWasHidden)
        radarWasHidden = nil
    end
end

-- 音量(0〜10)。プレイヤーが画面のボタンで決めた値を、この PC の KVP(リソースごとの、ゲームの記憶)に保存してある。無ければ、config の既定値。
-- 画面を開くたびに NUI へ渡す(NUI は、開くたびに読み直されるので、ここで覚えておく)
local function savedVolume()
    local v = tonumber(GetResourceKvpString('volume'))

    if not v then
        v = tonumber(RetroConfig.DefaultVolume) or 5
    end

    return math.max(0, math.min(10, math.floor(v)))
end

-- 画面を閉じた後始末(NUI から閉じた場合も、Lua から閉じた場合も、ここを通る)
local function afterClose()
    isOpen = false
    waiting = false
    SetNuiFocus(false, false)
    animStop()
    radarRestore()
    pcall(SetNuiFocusKeepInput, false)
    TriggerServerEvent('retro_console:server:closed')
end

-- Lua 側から閉じる(死亡など)。NUI は、自分で読み直して初期状態に戻る
local function closeUi()
    if not isOpen then
        return
    end

    SendNUIMessage({ type = 'close' })
    afterClose()
end

-- ---- サーバーからの「開いて」 --------------------------------------------------------------------------------

-- 画面(ゲーム)が固まったときの文字(Lua が描く。ページは固まっていて、自分では出せない)
local function drawFrozenHint(text)
    SetTextFont(4)
    SetTextScale(0.0, 0.55)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(255, 255, 255, 255)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.5, 0.88)
end

-- 画面を開く共通の処理(NUI にフォーカスを渡し、レーダーを隠し、見張りを始める)。send は、モードごとの NUI への送信。開けなければ false
local function openScreen(send)
    waiting = false

    if isOpen then
        return false
    end

    local ok, reason = canOpen()

    if not ok then                      -- 返事を待つ間に、状況が変わった
        notify(reason, 'error')
        TriggerServerEvent('retro_console:server:closed')
        return false
    end

    isOpen = true
    lastBeat = GetGameTimer()
    SetNuiFocus(true, true)
    send()
    radarHide()

    -- 開いている間の見張り。
    --  - TIC-80 は Esc を使う(コンソール/エディタの切替)。ゲームの一時停止メニューが開かないように抑える。
    --  - 死亡・転倒・乗り物に乗せられた、などのときは、自動で閉じる。
    CreateThread(function()
        local frozenShown, holdFrom = false, nil

        while isOpen do
            DisableControlAction(0, 199, true)    -- INPUT_FRONTEND_PAUSE
            DisableControlAction(0, 200, true)    -- INPUT_FRONTEND_PAUSE_ALTERNATE

            local ped = PlayerPedId()

            if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or IsPedRagdoll(ped) then
                closeUi()
                break
            end

            -- ゲーム(TIC-80)が固まった(無限ループのカートリッジなど)とき。ページは固まっていて、自分では閉じられない。
            -- 「生きています」の知らせは、ゲームの中身に関係なく(見ているだけ・重いだけでも)1 秒ごとに届くので、途絶えるのは、ページが止まったときだけ。
            --  1) NuiWarnMs 途絶えたら、文字を出し、E の長押しで電源を切れるようにする(NUI にフォーカスが残ったままでも、ゲーム側のキー入力を読めるようにする。要実機確認)
            --  2) NuiHangMs 途絶えたら、自動で閉じる(最後の手段)
            -- 閉じたあとは、知らせが戻るまで開き直しを断る。画面に最後の絵が残る可能性がある(再接続で直る)。
            local silent = GetGameTimer() - lastBeat

            if silent > RetroConfig.Timing.NuiWarnMs then
                if not frozenShown then
                    frozenShown = true
                    pcall(SetNuiFocusKeepInput, true)
                end

                drawFrozenHint(_U('応答がありません。電源を切るには E を長押ししてください(自動でも切れます)'))

                if IsControlPressed(0, 38) or IsDisabledControlPressed(0, 38) then
                    holdFrom = holdFrom or GetGameTimer()

                    if GetGameTimer() - holdFrom > 800 then
                        nuiHung = true
                        notify(_U('電源を切りました(ゲームが固まっていました)'), 'inform')
                        closeUi()
                        break
                    end
                else
                    holdFrom = nil
                end
            elseif frozenShown then
                frozenShown, holdFrom = false, nil
                pcall(SetNuiFocusKeepInput, false)
            end

            if silent > RetroConfig.Timing.NuiHangMs then
                nuiHung = true
                notify(_U('画面が応答しなくなったため、閉じました(ゲームが固まった可能性があります)'), 'error')
                closeUi()
                break
            end

            Wait(0)
        end
    end)

    return true
end

-- mode: 'picker'(payload.cartridges)/ 'play'(payload.cart。選ぶ画面を出さず、直接遊ぶ)。サーバーが、持ち物を確かめてから送ってくる
RegisterNetEvent('retro_console:client:open', function(mode, payload)
    payload = payload or {}

    openScreen(function()
        if mode == 'picker' then
            SendNUIMessage({ type = 'open', mode = 'picker', lang = RetroLocaleCode(), volume = savedVolume(), cartridges = payload.cartridges or {} })
        else
            SendNUIMessage({ type = 'open', mode = 'play', lang = RetroLocaleCode(), volume = savedVolume() })
            SendNUIMessage({ type = 'play', cart = payload.cart })
        end

        animStart()
    end)
end)

-- 作業端末の TIC-80 を開く。project = サーバーが渡した { id, name, file, data, company, readOnly, kind, lock = { modes }, note, background }(company_ui.lua のメニューから)。
-- フロッピーを開いたときは readOnly = false、main を試すときは readOnly = true(保存されない)
function OpenDevUi(project)
    openScreen(function()
        SendNUIMessage({ type = 'open', mode = 'dev', lang = RetroLocaleCode(), volume = savedVolume(), project = project })
    end)
end

-- 選ぶ画面でカートリッジを決めたあと、サーバーが(持っているかを確かめて)中身を送ってくる
RegisterNetEvent('retro_console:client:play', function(cart)
    if isOpen then
        SendNUIMessage({ type = 'play', cart = cart })
    end
end)

-- サーバーに断られた(職業が違う・遠い、など。理由は、サーバーが通知で出している)
RegisterNetEvent('retro_console:client:denied', function()
    waiting = false

    if isOpen then
        closeUi()
    end
end)

-- ---- 作業端末(担当ごとの机と小道具) ------------------------------------------------------------------------------
-- 3 種類の机(コード / 絵とマップ / 音楽)。机の上の物は、種類ごとに変える(RetroConfig.TerminalInfo)。小道具が見つからなくても、
-- 机の上に「[ CODE ]」などの文字を浮かべるので、何の端末か分かる。操作は ox_target の「○○端末を使う」→ OpenTerminalMenu(kind)(client/company_ui.lua)。

local terminalDefs = {}    -- 端末(ポイント)の一覧(サーバーが配る。config.lua の初期値 + 管理者がコマンドで置いたもの)。{ kind, x, y, z }
local terminals = {}      -- [terminalDefs の番号] = { zone = ox_target のゾーン, x, y, z, kind }(近づいたものだけ)
local failedAt = {}       -- [番号] = 失敗した時刻(続けて何度も試さないため)

local function loadModel(name)
    local hash = GetHashKey(name)

    if not IsModelInCdimage(hash) then
        return nil
    end

    RequestModel(hash)
    local limit = GetGameTimer() + 5000

    while not HasModelLoaded(hash) do
        if GetGameTimer() > limit then
            return nil
        end

        Wait(0)
    end

    return hash
end

-- 候補の名前のうち、ゲームに存在する最初のものを読み込む。戻り値: ハッシュ, 名前(無ければ nil)
local function pickModel(names)
    for _, name in ipairs(names) do
        local hash = loadModel(name)

        if hash then
            return hash, name
        end
    end

    return nil
end

-- 地面の高さ。遠くはコリジョン(当たり判定)がまだ読み込まれていないことがあるので、読み込みを頼んで、見つからなければ nil
local function groundZ(x, y, hintZ)
    RequestCollisionAtCoord(x, y, hintZ)

    for _, up in ipairs({ 5.0, 30.0, 100.0 }) do
        local found, z = GetGroundZFor_3dCoord(x, y, hintZ + up, false)

        if found then
            return z
        end
    end

    return nil
end

-- 端末を「使う」(ox_target の選択・キー操作の両方から)
local function useTerminal(kind)
    if isOpen then
        return
    end

    local ok, reason = canOpen()

    if not ok then
        return notify(reason, 'error')
    end

    OpenTerminalMenu(kind)
end

-- 端末の操作に ox_target を使うか。RetroConfig.Interact = 'auto'(ox_target が起動していれば使う。無ければキー操作)/ 'ox_target' / 'key'(E キー)
local function useOxTarget()
    local mode = RetroConfig.Interact or 'auto'

    if mode == 'key' then
        return false
    end

    return GetResourceState('ox_target') == 'started'
end

local function despawnTerminal(i)
    local e = terminals[i]

    if not e then
        return
    end

    terminals[i] = nil

    if e.zone and GetResourceState('ox_target') == 'started' then
        pcall(function() exports.ox_target:removeZone(e.zone) end)
    end

end

-- 地図の印(blip)。RetroConfig.Blip.Kinds の優先順で、最初に存在する種類の端末に出す(スタジオの場所が、地図で分かる)
local blips = {}

local function refreshBlips()
    for _, b in ipairs(blips) do
        if DoesBlipExist(b) then
            RemoveBlip(b)
        end
    end

    blips = {}
    local B = RetroConfig.Blip

    if not B or not B.Enabled then
        return
    end

    for _, kind in ipairs(B.Kinds or { 'code' }) do
        local found = false

        for _, d in ipairs(terminalDefs) do
            if d.kind == kind then
                found = true
                local blip = AddBlipForCoord(d.x + 0.0, d.y + 0.0, (d.z or 0.0) + 0.0)
                SetBlipSprite(blip, B.Sprite or 59)
                SetBlipDisplay(blip, 4)
                SetBlipScale(blip, B.Scale or 0.8)
                SetBlipColour(blip, B.Colour or 3)
                SetBlipAsShortRange(blip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentString(_U(B.Label or 'Retro Console'))
                EndTextCommandSetBlipName(blip)
                blips[#blips + 1] = blip
            end
        end

        if found then
            return
        end
    end
end

-- 一覧が変わった(起動時にもらう / 管理者が置いた・外した)。置いてある机を全部片づけて、新しい一覧で出し直す
local function setTerminals(list)
    for i in pairs(terminals) do
        despawnTerminal(i)
    end

    terminalDefs = type(list) == 'table' and list or {}
    failedAt = {}
    refreshBlips()
end

RegisterNetEvent('retro_console:client:terminals', setTerminals)

CreateThread(function()
    for _ = 1, 5 do                          -- サーバーの準備を待つ(だめなら、少し置いて、やり直す)
        local ok, list = pcall(lib.callback.await, 'retro_console:cb:terminalList', false)

        if ok and type(list) == 'table' then
            return setTerminals(list)
        end

        Wait(3000)
    end
end)

-- 端末は「ポイント」: 机などの物は出さない(机は、ハウジング・MLO が用意したものを使う)。指定した位置(x, y, z)に、ALT(ox_target)のメニューだけを置く。
-- 高さは、そのまま使う(ハウジングの中など、高さが地面と違う場所のため)。z が無いとき(config の書き忘れ)だけ、地面の 1m 上。
local function spawnTerminal(i, d)
    local info = RetroConfig.TerminalInfo[d.kind]

    if not info then
        return false
    end

    local z = tonumber(d.z)

    if not z then
        local g = groundZ(d.x, d.y, GetEntityCoords(PlayerPedId()).z)
        z = (g or 0.0) + 1.0
    end

    local zone

    if useOxTarget() then
        zone = exports.ox_target:addSphereZone({
            coords = vec3(d.x + 0.0, d.y + 0.0, z + 0.0),
            radius = (RetroConfig.TerminalRadius or 1.0) + 0.0,
            debug = false,
            options = {
                {
                    name = 'retro_terminal_' .. i,
                    icon = info.icon,
                    label = (_U('%sを使う')):format(_U(info.label)),
                    distance = 2.5,
                    canInteract = function()
                        return not isOpen
                    end,
                    onSelect = function()
                        useTerminal(d.kind)
                    end,
                },
            },
        })
    end

    terminals[i] = { zone = zone, x = d.x + 0.0, y = d.y + 0.0, z = z + 0.0, kind = d.kind }
    dbg(('端末を設置: #%d %s (%.1f, %.1f, %.1f)'):format(i, d.kind, d.x, d.y, z))
    return true
end

-- プレイヤーが近づいたときだけ、ALT のメニュー(ox_target のゾーン)を用意する(遠いときは外す。軽くするため)
CreateThread(function()
    while true do
        local pc = GetEntityCoords(PlayerPedId())

        for i, d in ipairs(terminalDefs) do
            local dist = #(vec2(pc.x, pc.y) - vec2(d.x, d.y))

            if dist <= RetroConfig.TerminalDrawDistance then
                if not terminals[i] and (not failedAt[i] or GetGameTimer() - failedAt[i] > 10000) then
                    if not spawnTerminal(i, d) then
                        failedAt[i] = GetGameTimer()
                    end
                end
            elseif terminals[i] and dist > RetroConfig.TerminalDrawDistance + 20.0 then
                despawnTerminal(i)
            end
        end

        Wait(1000)
    end
end)

-- 文字を空中に描く(クラフト台の「[ CRAFT ]」と、管理者の確認用 retro_terminal_show の文字に使う。端末(ポイント)の上には、ふだんは何も出さない)
local function draw3d(x, y, z, text, color)
    SetDrawOrigin(x, y, z, 0)
    SetTextFont(0)
    SetTextScale(0.0, 0.42)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(color[1], color[2], color[3], 240)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

-- ---- クラフト台(ox_inventory 標準のクラフト台 retro_parts_bench)の、見える台と地図の印 ------------------------------------------
-- 材料を渡して「空のカートリッジ・空のフロッピー」を作る仕組み(ox_target の当たり判定・材料・作る処理)は、ox_inventory 標準のもの(data/crafting.lua)。
-- ここは、「どこにあるか分かる」ための飾りだけ(台・浮かぶ文字・地図の印)。場所は、ox_inventory の側の points と同じにすること(RetroConfig.CraftBench)。
local bench = { obj = nil, z = nil, blip = nil }

local function benchDespawn()
    if bench.obj and DoesEntityExist(bench.obj) then
        DeleteEntity(bench.obj)
    end

    if bench.blip and DoesBlipExist(bench.blip) then
        RemoveBlip(bench.blip)
    end

    bench.obj, bench.z, bench.blip = nil, nil, nil
end

CreateThread(function()
    local C = RetroConfig.CraftBench

    if not C or not C.Enabled then
        return
    end

    if C.Blip then
        local blip = AddBlipForCoord(C.x + 0.0, C.y + 0.0, 30.0)
        SetBlipSprite(blip, C.Blip.Sprite or 566)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, C.Blip.Scale or 0.8)
        SetBlipColour(blip, C.Blip.Colour or 31)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(C.Label and _U(C.Label) or _U('クラフト台'))
        EndTextCommandSetBlipName(blip)
        bench.blip = blip
    end

    local drawR = RetroConfig.TerminalDrawDistance

    while true do
        local pc = GetEntityCoords(PlayerPedId())
        local dist = #(vec2(pc.x, pc.y) - vec2(C.x, C.y))

        if dist <= drawR and not bench.z then
            local z = groundZ(C.x, C.y, pc.z)

            if z then
                bench.z = z + 1.3
                local hash, name = pickModel(C.Models or {})

                if hash then
                    local obj = CreateObject(hash, C.x + 0.0, C.y + 0.0, z, false, false, false)     -- 自分だけに見える物(ネットワークには出さない)
                    SetEntityHeading(obj, (C.h or 0.0) + 0.0)
                    PlaceObjectOnGroundProperly(obj)
                    FreezeEntityPosition(obj, true)
                    SetModelAsNoLongerNeeded(hash)
                    bench.obj = obj
                    diag('bench', ('クラフト台: 置いた=%s'):format(name))
                else
                    diag('bench', ('クラフト台: ゲームに無かった(先頭の候補)=%s。台は置かず、文字だけ出す'):format(tostring((C.Models or {})[1])))
                end
            end
        elseif dist > drawR + 20.0 and bench.z then
            if bench.obj and DoesEntityExist(bench.obj) then
                DeleteEntity(bench.obj)
            end

            bench.obj, bench.z = nil, nil
        end

        Wait(1000)
    end
end)

-- 台の上に浮かべる文字(近づいたときだけ、毎コマ)
CreateThread(function()
    local C = RetroConfig.CraftBench

    if not C or not C.Enabled then
        return
    end

    local r2 = RetroConfig.TerminalLabelDistance * RetroConfig.TerminalLabelDistance

    while true do
        local near = false

        if bench.z then
            local pc = GetEntityCoords(PlayerPedId())
            local dx, dy = pc.x - C.x, pc.y - C.y

            if dx * dx + dy * dy < r2 then
                near = true
                draw3d(C.x, C.y, bench.z, '[ CRAFT ]', { 240, 170, 80 })
            end
        end

        Wait(near and 0 or 500)
    end
end)

-- ---- 管理者が「ポイント」を置く・外すときの、照準の先 / 置いた場所の確認用の印 -------------------------------------------------
-- サーバーの管理者コマンド(retro_terminal_point など)が、このクライアントに聞く。カメラの向きに線を伸ばして、最初に当たった場所(机の天板・壁など)を返す。
-- 何にも当たらなければ、足元の前 1m(hit = false)。置くのは管理者だけ(サーバーが ACE を確かめる)。
lib.callback.register('retro_console:cb:aimPoint', function()
    local ped = PlayerPedId()
    local from = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local cx = math.abs(math.cos(rx))
    local to = vec3(from.x - math.sin(rz) * cx * 12.0, from.y + math.cos(rz) * cx * 12.0, from.z + math.sin(rx) * 12.0)
    local ray = StartShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, -1, ped, 0)
    local status, hit, coords = 1, 0, nil

    for _ = 1, 60 do                          -- 結果が出るまで待つ(通常は 1〜2 コマ)
        status, hit, coords = GetShapeTestResult(ray)

        if status ~= 1 then
            break
        end

        Wait(0)
    end

    if status == 2 and hit == 1 and coords then
        return { x = coords.x, y = coords.y, z = coords.z, hit = true }
    end

    local c = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.0, 0.5)
    return { x = c.x, y = c.y, z = c.z, hit = false }
end)

-- retro_terminal_show: しばらくの間、端末(ポイント)の場所に、球と文字([ CODE ] など)を出す。置いた場所の確認用(ふだんは、何も出さない)
local showUntil = 0

RegisterNetEvent('retro_console:client:showPoints', function(seconds)
    showUntil = GetGameTimer() + math.floor((tonumber(seconds) or 30) * 1000)
end)

CreateThread(function()
    while true do
        if GetGameTimer() < showUntil then
            local r = (RetroConfig.TerminalRadius or 1.0) * 2.0

            for i, d in ipairs(terminalDefs) do
                local info = RetroConfig.TerminalInfo[d.kind]
                local e = terminals[i]
                local z = tonumber(d.z) or (e and e.z)

                if info and z then
                    local c = info.color
                    DrawMarker(28, d.x + 0.0, d.y + 0.0, z + 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, r, r, r, c[1], c[2], c[3], 90, false, false, 2, false, nil, nil, false)
                    draw3d(d.x + 0.0, d.y + 0.0, z + 0.0 + r * 0.5, info.tag, c)
                end
            end

            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- ox_target を使わないとき(未導入・RetroConfig.Interact = 'key')の操作: 机に近づくと「[E] ○○を使う」と出て、E キーで使う
CreateThread(function()
    local shown

    local function hide()
        if shown then
            shown = nil
            lib.hideTextUI()
        end
    end

    while true do
        local wait = 1000

        if not useOxTarget() then
            wait = 500
            local pc = GetEntityCoords(PlayerPedId())
            local best, bestD

            if not isOpen then
                for _, e in pairs(terminals) do
                    local dist = #(pc - vec3(e.x, e.y, e.z))

                    if dist < 2.0 and (not bestD or dist < bestD) then
                        best, bestD = e, dist
                    end
                end
            end

            if best then
                wait = 0

                if shown ~= best.kind then
                    shown = best.kind
                    lib.showTextUI((_U('[E] %s を使う')):format(_U(RetroConfig.TerminalInfo[best.kind].label)))
                end

                if IsControlJustReleased(0, 38) then
                    hide()
                    useTerminal(best.kind)
                end
            else
                hide()
            end
        else
            hide()
        end

        Wait(wait)
    end
end)

-- ---- 持ち方の調整(デバッグ中だけ。携帯機を持つ動きと小道具を、ゲーム内で見ながら決める) -----------------------------------
-- /retro_hold      持つ動きの入/切(画面を開かずに確かめる)
-- /retro_animtest   別のアニメを順に試す(両手でつかむ形を探す)
-- /retro_calibrate [前へ(m)] [下へ(m)]  持ち方を自動で合わせる(両手と頭の位置から目標の向きを計算し、向きを試して実測し、いちばん近いものを選ぶ。約 15 秒。じっと立っていること)
-- /retro_adjust    キーで調整する。矢印=位置 x(左右) y(前後)/ PageUp・PageDown=位置 z(上下)/ Shift を押しながら=向き / Ctrl=細かく / Enter=終了
-- /retro_nudge <x|y|z|rx|ry|rz> <量>  /retro_prop x y z rx ry rz  数字で指定する
-- /retro_propmodel <モデル名>   /retro_propbone <骨番号>   /retro_anim <dict> <clip> [flag]
-- どれも、いまの値を画面とサーバーのログ(fxserver.log の NUI[hold])に出す。決まったら、config.lua の Hold.models に書き写す(ログの行をそのまま貼れる形)。
if RetroConfig.Debug then
    local adjusting = false

    local function cur()
        return H.active or H.profiles[1]
    end

    local function describe()
        local p = cur()

        if not p then
            return '(小道具なし)'
        end

        return ("{ name = '%s', bone = %d, pos = { x = %.4f, y = %.4f, z = %.4f }, rot = { x = %.1f, y = %.1f, z = %.1f } },"):format(
            p.name, p.bone, p.pos.x, p.pos.y, p.pos.z, p.rot.x, p.rot.y, p.rot.z)
    end

    local function report(why)
        local m = ('%s | anim=%s / %s flag=%d | %s'):format(why, H.anim.dict, H.anim.clip, H.anim.flag, describe())
        print('[retro_console] ' .. m)
        diag('hold', m)
        lib.notify({ title = '持ち方', description = m, type = 'inform', duration = 8000 })
    end

    local function restartHold()
        if animStarted then
            animStop()
            Wait(300)
            animStart()
        end
    end

    local function drawHud(text)
        SetTextFont(0)
        SetTextScale(0.0, 0.34)
        SetTextColour(255, 255, 255, 235)
        SetTextOutline()
        BeginTextCommandDisplayText('STRING')
        AddTextComponentSubstringPlayerName(text)
        EndTextCommandDisplayText(0.02, 0.80)
    end

    RegisterCommand('retro_hold', function()
        if animStarted then
            animStop()
            report('停止')
        else
            animStart()
            report('開始')
        end
    end, false)

    RegisterCommand('retro_adjust', function()
        if adjusting then
            adjusting = false
            return
        end

        if not animStarted then
            animStart()
        end

        local waitUntil = GetGameTimer() + 5000

        while not (heldObj and DoesEntityExist(heldObj)) and GetGameTimer() < waitUntil do
            Wait(100)
        end

        local p = cur()

        if not (p and heldObj and DoesEntityExist(heldObj)) then
            return report('小道具が出ていません(調整できません)')
        end

        adjusting = true
        local nextAt = 0

        while adjusting and animStarted do
            Wait(0)

            for _, c in ipairs({ 172, 173, 174, 175, 10, 11, 21, 36, 191 }) do
                DisableControlAction(0, c, true)
            end

            local function down(c) return IsDisabledControlPressed(0, c) and 1 or 0 end

            local rotate, fine = down(21) == 1, down(36) == 1
            local dx, dy, dz = down(175) - down(174), down(172) - down(173), down(10) - down(11)
            local dp, dr = fine and 0.001 or 0.005, fine and 1.0 or 5.0

            if (dx ~= 0 or dy ~= 0 or dz ~= 0) and GetGameTimer() >= nextAt then
                nextAt = GetGameTimer() + 90

                if rotate then
                    p.rot = vec3(p.rot.x + dx * dr, p.rot.y + dy * dr, p.rot.z + dz * dr)
                else
                    p.pos = vec3(p.pos.x + dx * dp, p.pos.y + dy * dp, p.pos.z + dz * dp)
                end

                attachProp()
            end

            if IsDisabledControlJustPressed(0, 191) then
                adjusting = false
            end

            drawHud(('ADJUST  pos %.3f %.3f %.3f   rot %.0f %.0f %.0f~n~Arrows: x/y   PageUp/PageDown: z   Shift+keys: rotate   Ctrl: fine   Enter: done'):format(
                p.pos.x, p.pos.y, p.pos.z, p.rot.x, p.rot.y, p.rot.z))
        end

        adjusting = false
        report('調整終了')
    end, false)

    -- ---- 自動較正 ----
    -- 目標: 小道具の「画面の向き(+Z)」が頭の方を向き、「長い辺(+X)」が左手 → 右手の向き、「画面の上(+Y)」が奥(持ち主から遠い側)を向く。位置は両手の中間。
    -- 向きは、AttachEntityToEntity のオイラー角(回転の順序など)を計算で求めずに、実際に付けて、小道具の向きを測って(GetEntityMatrix)探す(順序に依らない)。
    local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
    local function cross(a, b) return vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
    local function unit(v) return v / #v end

    local function axesOf(ent)
        local f, r, u, pos = GetEntityMatrix(ent)
        return { x = r, y = f, z = u, pos = pos }       -- モデルの +X = right、+Y = forward、+Z = up
    end

    local function angleDeg(a, b) return math.deg(math.acos(math.max(-1.0, math.min(1.0, dot(a, b))))) end

    local calibrating = false

    RegisterCommand('retro_calibrate', function(_, args)
        if calibrating or adjusting then
            return
        end

        calibrating = true

        if not animStarted then
            animStart()
        end

        local deadline = GetGameTimer() + 6000

        while not (heldObj and DoesEntityExist(heldObj)) and GetGameTimer() < deadline do
            Wait(100)
        end

        local p = cur()

        if not (p and heldObj and DoesEntityExist(heldObj)) then
            calibrating = false
            return report('小道具が出ていません(較正できません)')
        end

        lib.notify({ title = '較正', description = 'じっと立っていてください(約15秒)', type = 'inform', duration = 6000 })
        Wait(1000)                                   -- アニメが落ち着くまで

        local ped = PlayerPedId()

        -- 較正の間だけ、アニメを止める(揺れで、測定値がぶれて細かい探索が効かなくなるのを防ぐ)。終わったら速度を戻す
        if heldAnim then
            SetEntityAnimSpeed(ped, heldAnim.dict, heldAnim.clip, 0.0)
            Wait(200)
        end

        local function boneAt(tag) return GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, tag)) end
        local lh, rh, head = boneAt(0x49D9), boneAt(0xDEAD), boneAt(0x796E)      -- 左手・右手・頭
        -- 小道具の中心にしたい場所: 両手首の中間から、キャラの前へ fwd m、下へ down m(手のひらは手首より前にある)。/retro_calibrate [前へ(m)] [下へ(m)] で変えられる
        local fwd, down = tonumber(args[1]) or 0.065, tonumber(args[2]) or 0.035
        local pf = GetEntityForwardVector(ped)
        pf = unit(vec3(pf.x, pf.y, 0.0))
        local center = (lh + rh) / 2.0 + pf * fwd - vec3(0.0, 0.0, down)
        local N = unit(head - center)                                           -- 画面の向き(頭の方)
        local X = rh - lh
        X = unit(X - N * dot(X, N))                                             -- 長い辺(左手 → 右手。画面の向きと直角に直す)
        local T = { x = X, y = cross(N, X), z = N }                             -- 目標の 3 軸(Y = N × X = 画面の上)

        -- 骨の向きを測る(位置・向きとも 0 で付けたときの小道具の軸 = 骨の軸)
        p.pos, p.rot = vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0)
        attachProp()
        Wait(0) Wait(0) Wait(0)
        local B = axesOf(heldObj)

        local function score(rx, ry, rz)
            p.rot = vec3(rx + 0.0, ry + 0.0, rz + 0.0)
            attachProp()
            Wait(0) Wait(0)
            local d = axesOf(heldObj)
            return 3.0 - dot(d.x, T.x) - dot(d.y, T.y) - dot(d.z, T.z)
        end

        -- 1) 粗い探索: 各軸を 90 度刻み(64 通り。立方体の 24 通りの向きをすべて含む)
        local best, bestScore = { 0, 0, 0 }, math.huge

        for _, a in ipairs({ 0, 90, 180, 270 }) do
            for _, b in ipairs({ 0, 90, 180, 270 }) do
                for _, c in ipairs({ 0, 90, 180, 270 }) do
                    local sc = score(a, b, c)

                    if sc < bestScore then
                        bestScore, best = sc, { a, b, c }
                    end
                end
            end
        end

        diag('hold', ('較正: 粗い探索の最良 rot=(%d, %d, %d) 誤差指標=%.3f'):format(best[1], best[2], best[3], bestScore))

        -- 2) 細かい探索: 刻みを小さくしながら、各軸を ± に動かして、良くなれば採用
        for _, step in ipairs({ 30, 15, 8, 4, 2, 1 }) do
            local improved, guard = true, 0

            while improved and guard < 10 do
                improved, guard = false, guard + 1

                for i = 1, 3 do
                    for _, sgn in ipairs({ 1, -1 }) do
                        local t = { best[1], best[2], best[3] }
                        t[i] = t[i] + sgn * step
                        local sc = score(t[1], t[2], t[3])

                        if sc < bestScore - 1e-5 then
                            bestScore, best, improved = sc, t, true
                        end
                    end
                end
            end
        end

        -- 3) 位置: 骨の座標系での、中心までのずれ(位置は骨の座標系で指定する)
        p.rot = vec3(best[1] + 0.0, best[2] + 0.0, best[3] + 0.0)
        local v = center - B.pos
        p.pos = vec3(dot(B.x, v), dot(B.y, v), dot(B.z, v))
        attachProp()
        Wait(0) Wait(0) Wait(0)

        -- 4) 検証: 付けた結果を測り直して、誤差を記録する
        local d = axesOf(heldObj)
        diag('hold', ('較正の結果: 手の間隔 %.3f m(小道具の長さ 0.14 m)/ 中心から頭まで %.3f m / 向きの誤差 長辺 %.1f° 画面上 %.1f° 画面の向き %.1f° / 位置の誤差 %.0f mm'):format(
            #(rh - lh), #(head - center), angleDeg(d.x, T.x), angleDeg(d.y, T.y), angleDeg(d.z, T.z), #(d.pos - center) * 1000.0))

        if heldAnim then
            SetEntityAnimSpeed(ped, heldAnim.dict, heldAnim.clip, 1.0)
        end

        calibrating = false
        report('較正終了')
    end, false)

    -- ---- アニメの試験 ----
    -- /retro_animtest: 候補のアニメを 1 つ 3 秒ずつ順に再生し、手・頭の位置を測ってサーバーログ(NUI[hold])に出す。画面左下に「番号 / 名前」を表示。
    -- ゲーム機を両手でつかむ形(両手が近く、胸の前、下を向く)に近いものを、目で見て選ぶ。小道具は出さない(手の形だけを見る)。
    -- 名前は私の記憶による候補。存在しない辞書は「辞書が存在しません」とログに出して飛ばす。見つかったら、/retro_anim <辞書> <クリップ> で続けて試せる。
    local ANIM_CANDIDATES = {
        { 'amb@code_human_in_bus_passenger_idles@female@tablet@base', 'base' },            -- 1 いまの(タブレット。比較用)
        { 'amb@world_human_stand_mobile@male@text@base', 'base' },                          -- 2 立ってスマホで文字入力(両手)
        { 'amb@world_human_stand_mobile@male@text@idle_a', 'idle_a' },
        { 'amb@world_human_stand_mobile@female@text@base', 'base' },
        { 'cellphone@', 'cellphone_text_read_base' },                                       -- 5 スマホで文字を読む
        { 'cellphone@female', 'cellphone_text_read_base' },
        { 'amb@code_human_wander_texting@male@base', 'static' },                            -- 7 歩きスマホの立ち止まり
        { 'amb@code_human_in_bus_passenger_idles@female@tablet@idle_a', 'idle_a' },
        { 'amb@world_human_clipboard@male@idle_a', 'idle_a' },                              -- 9 バインダーを持つ
        { 'missfam4', 'base' },
        { 'amb@world_human_tourist_map@male@base', 'base' },                                -- 11 地図を持つ
        { 'amb@world_human_binoculars@male@base', 'base' },                                 -- 12 双眼鏡
        { 'amb@world_human_leaning@male@wall@back@mobile@base', 'base' },                   -- 13 壁にもたれてスマホ
    }

    local animTesting = false

    RegisterCommand('retro_animtest', function()
        if animTesting then
            return
        end

        animTesting = true

        if animStarted then
            animStop()
            Wait(300)
        end

        for i, c in ipairs(ANIM_CANDIDATES) do
            local dict, clip = c[1], c[2]
            local ped = PlayerPedId()

            if not DoesAnimDictExist(dict) then
                diag('hold', ('アニメ試験 %d: %s / %s → 辞書が存在しません'):format(i, dict, clip))
            elseif not loadAnimDict(dict) then
                diag('hold', ('アニメ試験 %d: %s → 読み込めません'):format(i, dict))
            else
                TaskPlayAnim(ped, dict, clip, 3.0, -3.0, -1, 49, 0.0, false, false, false)
                local t0, measured = GetGameTimer(), false

                while GetGameTimer() - t0 < 3200 do
                    Wait(0)
                    drawHud(('ANIM TEST %d / %d~n~%s~n~%s'):format(i, #ANIM_CANDIDATES, dict, clip))

                    if not measured and GetGameTimer() - t0 > 1500 then
                        measured = true
                        local function boneAt(tag) return GetWorldPositionOfEntityBone(ped, GetPedBoneIndex(ped, tag)) end
                        local lh, rh, head = boneAt(0x49D9), boneAt(0xDEAD), boneAt(0x796E)
                        local mid = (lh + rh) / 2.0
                        diag('hold', ('アニメ試験 %d: %s / %s 再生=%s 手の間隔=%.3f m 手の中間→頭=%.3f m(頭より %.2f m 下)'):format(
                            i, dict, clip, tostring(IsEntityPlayingAnim(ped, dict, clip, 3)), #(rh - lh), #(head - mid), head.z - mid.z))
                    end
                end

                StopAnimTask(ped, dict, clip, 1.5)
                RemoveAnimDict(dict)
                Wait(300)
            end
        end

        diag('hold', 'アニメ試験 終わり')
        lib.notify({ title = 'アニメ試験', description = '終わりました。気に入った番号を教えてください', type = 'inform', duration = 8000 })
        animTesting = false
    end, false)

    RegisterCommand('retro_nudge', function(_, args)
        local axis, amount = args[1], tonumber(args[2])
        local p = cur()

        if not amount or not p then
            return report('使い方: /retro_nudge <x|y|z|rx|ry|rz> <量>')
        end

        local a, r = p.pos, p.rot

        if axis == 'x' then p.pos = vec3(a.x + amount, a.y, a.z)
        elseif axis == 'y' then p.pos = vec3(a.x, a.y + amount, a.z)
        elseif axis == 'z' then p.pos = vec3(a.x, a.y, a.z + amount)
        elseif axis == 'rx' then p.rot = vec3(r.x + amount, r.y, r.z)
        elseif axis == 'ry' then p.rot = vec3(r.x, r.y + amount, r.z)
        elseif axis == 'rz' then p.rot = vec3(r.x, r.y, r.z + amount)
        else return report('軸は x y z rx ry rz のどれか') end

        attachProp()
        report('調整')
    end, false)

    RegisterCommand('retro_prop', function(_, args)
        local v, p = {}, cur()

        for i = 1, 6 do v[i] = tonumber(args[i]) end

        if #v < 6 or not p then
            return report('使い方: /retro_prop x y z rx ry rz')
        end

        p.pos, p.rot = vec3(v[1] + 0.0, v[2] + 0.0, v[3] + 0.0), vec3(v[4] + 0.0, v[5] + 0.0, v[6] + 0.0)
        attachProp()
        report('指定')
    end, false)

    RegisterCommand('retro_propmodel', function(_, args)
        local p = cur()

        if not args[1] or not p then
            return report('使い方: /retro_propmodel <モデル名>')
        end

        H.profiles = { { name = args[1], bone = p.bone, pos = p.pos, rot = p.rot } }       -- 位置・向きは、いまの値を引き継ぐ
        restartHold()
        report('モデル変更')
    end, false)

    RegisterCommand('retro_propbone', function(_, args)
        local b, p = tonumber(args[1]), cur()

        if not b or not p then
            return report('使い方: /retro_propbone <骨番号>')
        end

        p.bone = math.floor(b)
        attachProp()
        report('骨変更')
    end, false)

    RegisterCommand('retro_anim', function(_, args)
        if not args[2] then
            return report('使い方: /retro_anim <dict> <clip> [flag]')
        end

        H.anim = { dict = args[1], clip = args[2], flag = tonumber(args[3]) or H.anim.flag }
        restartHold()
        report('アニメ変更')
    end, false)
end

-- ---- NUI からの呼び出し(web/retro.js の post) ------------------------------------------------------------

-- NUI の ✕ / Ctrl+Shift+Q / 一時停止メニューの「やめる」(NUI が自分で読み直すので、メッセージは送らない)
RegisterNUICallback('close', function(_, cb)
    if isOpen then
        afterClose()
    end

    cb({})
end)

-- 作業端末: フロッピーの保存(開いているフロッピーのファイルが変わったら、NUI が送ってくる)
RegisterNUICallback('saveCart', function(body, cb)
    TriggerServerEvent('retro_console:server:saveCart', body.name, body.data)
    cb({})
end)

-- 携帯機: 選んだカートリッジで遊ぶ
RegisterNUICallback('play', function(body, cb)
    TriggerServerEvent('retro_console:server:play', body.cartId, body.slot)
    cb({})
end)

-- 音量: 画面のボタンで変えたとき、NUI が送ってくる。この PC に保存して、次に開くときも、同じ音量にする(0〜10 の整数だけ受け付ける)
RegisterNUICallback('volume', function(body, cb)
    local v = type(body) == 'table' and tonumber(body.level)

    if v and v >= 0 and v <= 10 then
        SetResourceKvp('volume', tostring(math.floor(v)))
    end

    cb({})
end)

-- 診断(TIC-80 の起動結果・ログ)。デバッグのときだけ、サーバーのコンソールへ送る(配布する設定では、何も送らない)
-- NUI からの「生きています」(1 秒ごと。画面を開いている間だけ)
RegisterNUICallback('beat', function(_, cb)
    lastBeat = GetGameTimer()
    nuiHung = false
    cb({})
end)

RegisterNUICallback('ready', function(body, cb)
    if RetroConfig.Debug then
        TriggerServerEvent('retro_console:server:diag', 'ready', json.encode(body))
    end

    cb({})
end)

RegisterNUICallback('log', function(body, cb)
    if RetroConfig.Debug then
        TriggerServerEvent('retro_console:server:diag', body.level or 'log', body.text or '')
    end

    cb({})
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then
        return
    end

    SetNuiFocus(false, false)
    animStop()
    radarRestore()

    for _, b in ipairs(blips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end

    for i in pairs(terminals) do         -- 机と、机の上の物(自分だけに見える物なので、消さないと、リソースを再起動するたびに、古い物が残って重なる)
        despawnTerminal(i)
    end

    benchDespawn()
end)
