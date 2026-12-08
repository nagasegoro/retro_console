-- retro_console / server / admin.lua
-- 管理者の機能(コンソール / チャットのコマンド)と、ほかのリソースから使える exports / イベント。
--
-- 管理者 = RetroConfig.Admin.Ace の ACE を持つ人(または、サーバーのコンソール)。server.cfg の例:
--     add_ace group.admin retro_console.admin allow
-- コマンド:
--     retro_roms [ページ]                カートリッジ(ROM)の一覧
--     retro_rom_disable <ID> / retro_rom_enable <ID> / retro_rom_delete <ID>
--                                        無効にする(遊べなくなる。持ち物のアイテムは残る)/ 戻す / 削除(元に戻せない)
--     retro_companies                    会社の一覧
--     retro_company_delete <ID> yes      会社を解散(プロジェクト・履歴も消える。元に戻せない)
--     retro_logs [件数]                  最近の記録
--     retro_give <プレイヤーID>          その人に携帯機を 1 つ渡す
--     retro_terminal_point <code|gfx|sound|office>   (office = 会社端末)
--                                        作業端末の「ポイント」を置く。置きたい場所(ハウジング・MLO の机など)を見て、使う(ゲームの中から)。照準の先に、ALT(ox_target)のメニューだけを置く(物は出さない)
--     retro_terminal_remove              一番近い(4m 以内の)作業端末を外す(ゲームの中から。コマンドで置いたものだけ)。外したい物を見て使うと、確実
--     retro_terminal_list                作業端末の一覧(いま使っている場所。高さも)
--     retro_terminal_show                作業端末の場所に、30 秒、印を出す(ゲームの中から。置いた場所の確認用)
--     retro_terminal_reset yes           コマンドで置いたものを全部消して、config.lua の初期値に戻す
-- exports(server): GetCartridge(cartId) / SetCartridgeDisabled(cartId, bool) / GetCompaniesOf(src) / CanUseTerminals(src)
-- イベント(server, TriggerEvent で届く): retro_console:burned(src, cartId, companyId, title)

local PAGE = 10

function IsAdmin(src)
    if src == 0 then
        return true               -- サーバーのコンソール
    end

    local ace = (RetroConfig.Admin or {}).Ace
    return ace ~= nil and ace ~= '' and IsPlayerAceAllowed(src, ace)
end

-- 返事を出す(コンソールなら print、ゲームの中ならチャット)
local function reply(src, text)
    if src == 0 then
        print(('[retro_console] %s'):format(text))
    else
        TriggerClientEvent('chat:addMessage', src, { args = { 'retro_console', text } })
    end
end

local function admin(name, fn)
    RegisterCommand(name, function(src, args)
        if not IsAdmin(src) then
            return reply(src, _U('管理者(ACE retro_console.admin)だけが使えます'))
        end

        if not Company.ready then
            return reply(src, _U('データベースの準備ができていません'))
        end

        fn(src, args)
    end, false)
end

local function romLine(r)
    return (_U('%s | 「%s」 %s | 会社#%d | %d 文字%s')):format(r.id, r.title, r.author_name, r.company_id, r.size, r.disabled and _U(' | 無効') or '')
end

admin('retro_roms', function(src, args)
    local page = math.max(1, tonumber(args[1]) or 1)
    local rows = Store.listRoms(PAGE, (page - 1) * PAGE)

    if #rows == 0 then
        return reply(src, _U('カートリッジはありません'))
    end

    for _, r in ipairs(rows) do
        reply(src, romLine(r))
    end

    reply(src, (_U('(ページ %d。次: retro_roms %d)')):format(page, page + 1))
end)

local function setDisabled(src, args, disabled)
    local id = args[1]

    if not validId(id) or not Store.romInfo({ id })[id] then
        return reply(src, _U('そのカートリッジ(ID)は見つかりません'))
    end

    Store.setRomDisabled(id, disabled)
    Log.write('admin', src, (_U('カートリッジ %s を%s')):format(id, disabled and _U('無効にした') or _U('有効に戻した')))
    reply(src, (_U('%s を%s')):format(id, disabled and _U('無効にしました') or _U('有効に戻しました')))
end

admin('retro_rom_disable', function(src, args) setDisabled(src, args, true) end)
admin('retro_rom_enable', function(src, args) setDisabled(src, args, false) end)

admin('retro_rom_delete', function(src, args)
    local id = args[1]

    if not validId(id) or not Store.romInfo({ id })[id] then
        return reply(src, _U('そのカートリッジ(ID)は見つかりません'))
    end

    Store.deleteRom(id)
    Log.write('admin', src, (_U('カートリッジ %s を削除した')):format(id))
    reply(src, (_U('%s を削除しました(持ち物のアイテムは残りますが、遊べません)')):format(id))
end)

admin('retro_companies', function(src)
    local rows = Store.listCompanies()

    if #rows == 0 then
        return reply(src, _U('会社はありません'))
    end

    for _, c in ipairs(rows) do
        reply(src, (_U('#%d 「%s」 社長: %s | メンバー %d 人 | プロジェクト %d 本 | カートリッジ %d 本')):format(c.id, c.name, c.boss or '?', c.members, c.projects, c.roms))
    end
end)

admin('retro_company_delete', function(src, args)
    local id = tonumber(args[1])
    local company = id and Store.company(id)

    if not company then
        return reply(src, _U('その会社(ID)は見つかりません'))
    end

    if args[2] ~= 'yes' then
        return reply(src, (_U('「%s」を解散します(プロジェクト・履歴も消えます。元に戻せません)。実行するなら:  retro_company_delete %d yes')):format(company.name, id))
    end

    Business.clearStash(id)
    Store.deleteCompany(id)
    Log.write('admin', src, (_U('会社「%s」(#%d)を解散した')):format(company.name, id), id)
    reply(src, (_U('「%s」を解散しました')):format(company.name))
end)

admin('retro_logs', function(src, args)
    local rows = Store.logs(math.min(30, math.max(1, tonumber(args[1]) or 10)))

    if #rows == 0 then
        return reply(src, _U('記録はありません'))
    end

    for _, r in ipairs(rows) do
        reply(src, ('%s [%s] %s: %s'):format(os.date('%m/%d %H:%M', r.created), r.kind, r.actor_name, r.text))
    end
end)

admin('retro_give', function(src, args)
    local target = tonumber(args[1])

    if not target or not Online(target) or not Bridge.playerKey(target) then
        return reply(src, _U('使い方: retro_give <プレイヤーID>(キャラクターを選んでいる人)'))
    end

    local ok, why = Bridge.giveItem(target, RetroConfig.Items.handheld)
    Log.write('admin', src, (_U('携帯機を %s に渡した: %s')):format(Bridge.playerName(target), ok and 'OK' or tostring(why)))
    reply(src, ok and _U('携帯機を渡しました') or (_U('渡せませんでした: ') .. tostring(why)))
end)

-- ---- 作業端末(ポイント)の場所 ---------------------------------------------------------------------------------------

local TERMINAL_KINDS = { code = true, gfx = true, sound = true, office = true }

local function myPosition(src)
    local ped = GetPlayerPed(src)

    if not ped or ped == 0 then
        return nil
    end

    local c = GetEntityCoords(ped)
    return c.x, c.y, c.z, GetEntityHeading(ped)
end

-- 照準の先の場所(クライアントが、カメラの向きに線を伸ばして調べる)。取れなければ nil
local function aimedPoint(src)
    local ok, p = pcall(lib.callback.await, 'retro_console:cb:aimPoint', src)

    if ok and type(p) == 'table' and type(p.x) == 'number' and type(p.y) == 'number' and type(p.z) == 'number' then
        return p
    end

    return nil
end

-- 【ポイント】置きたい場所を見て使う。照準の先(何も無ければ、目の前)に、ALT のメニューだけを置く(机の物は出さない)
admin('retro_terminal_point', function(src, args)
    local kind = args[1]

    if src == 0 then
        return reply(src, _U('ゲームの中から、置きたい場所を見て使ってください'))
    end

    if not TERMINAL_KINDS[kind] then
        return reply(src, _U('使い方: retro_terminal_point <code|gfx|sound|office>(置きたい場所を見て使います)'))
    end

    local p = aimedPoint(src)

    if not p then
        return reply(src, _U('照準の先の場所を取れませんでした(OneSync が必要です)'))
    end

    local d, why = Terminals.add(kind, p.x, p.y, p.z)

    if not d then
        return reply(src, why)
    end

    Log.write('admin', src, (_U('作業端末のポイント(%s)を置いた: %.1f, %.1f, %.1f')):format(kind, p.x, p.y, p.z))
    reply(src, (_U('作業端末のポイント(%s)を置きました: %.1f, %.1f, %.1f(%s)。ALT で「%s」と出ます。場所の確認: retro_terminal_show')):format(kind, p.x, p.y, p.z, p.hit and _U('照準の先') or _U('目の前(照準の先に何も無かったため)'), (_U('%sを使う')):format(_U(RetroConfig.TerminalInfo[kind].label))))
end)

admin('retro_terminal_remove', function(src)
    if src == 0 then
        return reply(src, _U('ゲームの中から、外したい端末の近くで使ってください'))
    end

    if not Terminals.custom then
        return reply(src, _U('いまの端末は、config.lua の初期値です。retro_terminal_point で置くか、config.lua を書き換えてください'))
    end

    -- 自分の足元の近く、無ければ、見ている先(外したい物を見て使うと、確実)
    local x, y, z = myPosition(src)
    local d = x and Terminals.removeNear(x, y, 4.0, z)

    if not d then
        local p = aimedPoint(src)
        d = p and Terminals.removeNear(p.x, p.y, 1.5, p.z)
    end

    if not d then
        return reply(src, _U('近く(4m 以内)に、コマンドで置いた端末がありません'))
    end

    Log.write('admin', src, (_U('作業端末(%s)を外した: %.1f, %.1f')):format(d.kind, d.x, d.y))
    reply(src, (_U('作業端末(%s)を外しました')):format(d.kind))
end)

admin('retro_terminal_list', function(src)
    reply(src, Terminals.custom and _U('コマンドで置いた端末') or _U('config.lua の初期値の端末'))

    for i, d in ipairs(Terminals.list) do
        reply(src, ('%d: %s | %.1f, %.1f, %s'):format(i, d.kind, d.x, d.y, d.z and ('%.1f'):format(d.z) or '-'))
    end
end)

-- 置いた場所の確認用: 30 秒、全部の端末の場所に、印(球と文字)を出す
admin('retro_terminal_show', function(src)
    if src == 0 then
        return reply(src, _U('ゲームの中から使ってください'))
    end

    TriggerClientEvent('retro_console:client:showPoints', src, 30)
    reply(src, _U('作業端末の場所に、30 秒、印を出します'))
end)

admin('retro_terminal_reset', function(src, args)
    if args[1] ~= 'yes' then
        return reply(src, _U('コマンドで置いた端末を全部消して、config.lua の初期値に戻します。実行するなら:  retro_terminal_reset yes'))
    end

    Terminals.reset()
    Log.write('admin', src, _U('作業端末を初期値に戻した'))
    reply(src, _U('作業端末を、config.lua の初期値に戻しました'))
end)

-- ---- ほかのリソースから使える exports ------------------------------------------------------------------------------

-- カートリッジの情報(中身は含めない)。無ければ nil
exports('GetCartridge', function(cartId)
    if not validId(cartId) then
        return nil
    end

    local r = Store.rom(cartId)

    if not r then
        return nil
    end

    return { id = r.id, title = r.title, companyId = r.company_id, projectId = r.project_id, version = r.version, authorName = r.author_name, size = r.size, disabled = r.disabled }
end)

-- カートリッジを無効にする / 戻す。成功したら true
exports('SetCartridgeDisabled', function(cartId, disabled)
    if not validId(cartId) or not Store.romInfo({ cartId })[cartId] then
        return false
    end

    Store.setRomDisabled(cartId, disabled == true)
    return true
end)

-- この人が入っている会社の一覧 { { id, name, role } }
exports('GetCompaniesOf', function(src)
    local key = Bridge.playerKey(src)
    return key and Store.companiesOf(key) or {}
end)

-- この人が作業端末を使える条件(職業など)を満たしているか(会社に入っているかは見ない)
exports('CanUseTerminals', function(src)
    return Access.canWork(src)
end)
