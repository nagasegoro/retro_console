-- retro_console / server / company.lua
-- ゲーム会社・メンバー・プロジェクト(main)・作業ファイル(フロッピー)・作業端末。保存は store.lua(データベース)、部品の分割・合成は cart.lua、
-- 画面は client/company_ui.lua(ox_lib のメニュー)。
--
-- 【考え方】(2026-12-05 ユーザー設計。今までの「作品を部品ごとに編集ロック」を、下のものに置き換えた)
--   * 会社 = プレイヤーが自分で作る独自のデータ。**社長のあいだは、新しい会社を作れない**(解散すれば、また作れる)。1人が複数の会社に「入る」ことはできる。
--   * 作品(.tic)は、担当ごとの 3 つの部品に分かれる(cart.lua): code(コード)/ gfx(スプライト・マップ・パレット・表紙)/ sound(効果音・波形・音楽)。
--   * **作業端末は、担当ごとに別の机**(コード端末・絵の端末・音楽の端末)。会社のメンバーだけが使える。端末の TIC-80 は、その担当の画面(エディタ)だけ使える。
--   * **フロッピー = 担当の作業ファイル**(アイテム retro_floppy_code / _gfx / _sound)。中身はサーバー(files 表)にあり、アイテムは「どのファイルか」(fileId)だけ持つ。
--     プロジェクトとは関係なく使える。端末で「フロッピーを入れる」と、その作業ファイルを編集できる。保存すると、フロッピーの中身が更新される。
--     編集するときは、ほかの担当の部品として、(選べば)プロジェクトの main を背景に使える(ゲームを動かして確かめるため)。背景に使った部品は、保存されない。
--   * **プロジェクトの main** = そのプロジェクトの、3 つの部品の「みんなが使う最新」(project_parts)。ここに入れる(反映 = push)と、ほかの担当が使える。
--     push できるのは、**その部品の担当の人**だけ(社長は全部)。フロッピーが、取り出したときから main が進んでいたら、確認を出す。
--     main から取り出す(pull)と、その部品のコピーのフロッピーができる。履歴(part_versions)は main の履歴。社長が戻せる。
--   * **カートリッジに焼くのは、main の内容**(server/main.lua の burn)。作者は会社名、クレジットは main に反映した人たち。
--   * プロジェクトは、同じ会社の中に、main ごとコピーできる。
--   * 招待 = 社長が近くの人を選ぶ → 相手に確認が出る → 「参加する」で入る(有効 InviteSeconds 秒)。
--
-- 【画面の状態】Session[src] = { mode = 'dev' | 'picker' | 'play', kind, fileId, base = { 開いたときのほかの部品 }, readOnly }。
--   'dev' = 作業端末の TIC-80 を開いている。fileId があれば、そのフロッピー(作業ファイル)を編集中。無ければ main の閲覧のみ。

Company = { ready = false }
Session = {}                    -- [src] = { mode, kind, fileId, base, readOnly }

local CC = RetroConfig.Company
local invites = {}              -- [招待された人の src] = { companyId, companyName, fromName, expires }
local lastSave = {}             -- [src] = GetGameTimer()
local lastWarn = {}             -- [src] = GetGameTimer()(「保存できません」などの通知の間引き)
local lastMake = {}             -- [src] = GetGameTimer()(作成・招待・コピーの連打防止)

local DEFAULT_CART = (LoadResourceFile(RES, 'data/default_cart.b64') or ''):gsub('%s', '')

local KINDS = { code = true, gfx = true, sound = true }

local KIND_MODES = {            -- 端末の種類ごとに、TIC-80 で使ってよい画面(エディタ)
    code = { 'code' },
    gfx = { 'sprite', 'map' },
    sound = { 'sfx', 'music' },
}

local function fail(msg)
    return { ok = false, err = msg }
end

local NO_CHAR = _U('キャラクターを選んでから使ってください')

-- 呼んだ人: 識別子(bridge の playerKey)と表示名。使えないときは nil と、画面に出す理由の文。
--   使える条件 = キャラクターがいて、(anyJob でなければ)Access.canWork(会社のメンバーで、かつ、設定の職業の人)。
--   anyJob = true は、会社を「抜ける・解散する」だけに使う(職業を失った人も、自分の会社から抜けられるように)。
local function me(src, anyJob)
    local cid = Bridge.playerKey(src)

    if not cid then
        return nil, NO_CHAR
    end

    if not Company.ready then
        return nil, _U('いま使えません(データベースの準備ができていません。サーバーのコンソールを確認してください)')
    end

    if not anyJob and not Access.canWork(src) then
        return nil, Access.denyText()
    end

    return cid, Bridge.playerName(src)
end

-- 'code,gfx' のような文字列 → { code = true, gfx = true }(知らない名前は捨てる)
local function parseRoles(str)
    local set = {}

    for name in tostring(str or ''):gmatch('[^,]+') do
        if KINDS[name] then
            set[name] = true
        end
    end

    return set
end

local function rolesString(set)
    local out = {}

    for _, p in ipairs(Cart.PARTS) do
        if set[p] then out[#out + 1] = p end
    end

    return table.concat(out, ',')
end

-- 会社での役割('boss' / 'member')と、反映(push)できる部品の集合。入っていなければ nil
local function memberOf(companyId, cid)
    local m = Store.member(companyId, cid)

    if not m then
        return nil
    end

    local set = { code = true, gfx = true, sound = true }

    if m.role ~= 'boss' then
        set = parseRoles(m.roles)           -- 社長は、全部の担当
    end

    return m.role, set, m
end

local function roleOf(companyId, cid)
    return (memberOf(companyId, cid))
end

-- どれかの会社に入っているか(作業端末を使える条件)
local function inAnyCompany(cid)
    return #Store.companiesOf(cid) > 0
end

-- ---- 会社 ---------------------------------------------------------------------------------------------------

lib.callback.register('retro_console:cb:companies', function(src)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    return { ok = true, companies = Store.companiesOf(cid), foundFee = tonumber(CC.FoundFee) or 0, foundAt = CC.FoundAt }
end)

lib.callback.register('retro_console:cb:createCompany', function(src, name)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    name = CleanText(name, CC.NameMax)

    if not name then
        return fail((_U('会社名は 1〜%d 文字で入れてください')):format(CC.NameMax))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    -- 社長のあいだは、新しい会社を作れない(解散すれば、また作れる)
    if Store.countOwned(cid) >= CC.MaxOwnedCompanies then
        return fail(_U('あなたは、すでに会社の社長です。新しい会社を作るには、いまの会社を解散してください'))
    end

    -- 作れる場所(RetroConfig.Company.FoundAt = 'office' なら、会社端末の近くだけ。サーバーが距離を確かめる)
    if CC.FoundAt == 'office' and not NearTerminal(src, 'office') then
        return fail(_U('会社を作れるのは、会社端末の近くだけです'))
    end

    -- 費用(確認 → 作る → 払う。払えなかったら、作った会社を取り消す)
    local fee = tonumber(CC.FoundFee) or 0

    if fee > 0 then
        if not Bridge.moneySupported() then
            return fail(_U('この環境では、費用(お金)を扱えません(config の Company.FoundFee を 0 にしてください)'))
        end

        if Bridge.getMoney(src) < fee then
            return fail((_U('費用が足りません: $%d')):format(fee))
        end
    end

    local id = Store.createCompany(name, cid, pname)

    if not id then
        return fail(_U('その会社名は、すでに使われています'))
    end

    if fee > 0 and not Bridge.removeMoney(src, fee, 'retro_console: company founding') then
        Store.deleteCompany(id)
        return fail((_U('費用が足りません: $%d')):format(fee))
    end

    Business.registerStash({ id = id, name = name })
    Log.write('company', src, (_U('会社「%s」(#%d)を作成')):format(name, id) .. (fee > 0 and (' ($' .. fee .. ')') or ''), id)
    return { ok = true, id = id }
end)

-- 新しいフロッピーを作るのに必要な材料・費用と、いまの在庫(画面の説明用。会社のメンバーが、端末の近くで)
lib.callback.register('retro_console:cb:floppyInfo', function(src)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local info = Business.burnInfo(src, 0, 'Floppy')
    info.ok = true
    return info
end)

-- 会社の倉庫(材料の納品先)を開く。開けるのは、その会社のメンバー(職業の条件も)で、作業端末の近くにいるとき
lib.callback.register('retro_console:cb:openStash', function(src, companyId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if not roleOf(companyId, cid) or not Store.company(companyId) then
        return fail(_U('この会社のメンバーではありません'))
    end

    if not NearTerminal(src) then
        return fail(_U('作業端末から離れています'))
    end

    if not Bridge.stashSupported() then
        return fail(_U('会社の倉庫を使えません(インベントリが対応していません)'))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    Business.registerStash(Store.company(companyId))
    return Bridge.openStash(src, Business.stashId(companyId)) and { ok = true } or fail(_U('会社の倉庫を開けませんでした'))
end)

-- カートリッジを焼くのに必要な材料・費用と、いまの在庫(画面の説明用)
lib.callback.register('retro_console:cb:burnInfo', function(src, companyId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if not roleOf(companyId, cid) then
        return fail(_U('この会社のメンバーではありません'))
    end

    local info = Business.burnInfo(src, companyId)
    info.ok = true
    info.foundFee = tonumber(CC.FoundFee) or 0
    return info
end)

-- 会社の画面に必要な情報(プロジェクト一覧、部品ごとの main の版、メンバー数、自分の担当)
lib.callback.register('retro_console:cb:company', function(src, companyId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local role, mine, member = memberOf(companyId, cid)
    local company = role and Store.company(companyId)

    if not company then
        return fail(_U('この会社のメンバーではありません'))
    end

    if member.name ~= pname then
        Store.setMemberName(companyId, cid, pname)
    end

    local now, projects = os.time(), {}
    local list = Store.projects(companyId)
    local ids = {}

    for i, p in ipairs(list) do
        ids[i] = p.id
    end

    local infoOf = Store.partInfoMany(ids)           -- 部品の版は、全プロジェクトぶんを 1 回の問い合わせで

    for _, p in ipairs(list) do
        local info, parts = infoOf[p.id] or {}, {}

        for _, part in ipairs(Cart.PARTS) do
            parts[part] = { version = info[part] and info[part].version or 0, by = info[part] and info[part].updated_by or '' }
        end

        projects[#projects + 1] = { id = p.id, name = p.name, version = p.version, updatedBy = p.updated_by, ago = math.max(0, now - (p.updated or now)), parts = parts }
    end

    return {
        ok = true, company = { id = company.id, name = company.name, role = role, roles = rolesString(mine) },
        projects = projects, memberCount = #Store.members(companyId),
        stash = (RetroConfig.Burn or {}).Source == 'stash' and #Business.materials() > 0 and Bridge.stashSupported(),           -- 材料を会社の倉庫から使う設定のときだけ、倉庫の項目を出す
    }
end)

lib.callback.register('retro_console:cb:members', function(src, companyId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local role = roleOf(companyId, cid)

    if not role then
        return fail(_U('この会社のメンバーではありません'))
    end

    local list = {}

    for _, m in ipairs(Store.members(companyId)) do
        local set = (m.role == 'boss') and { code = true, gfx = true, sound = true } or parseRoles(m.roles)       -- 1 人ずつ問い合わせ直さない
        list[#list + 1] = { id = m.id, name = m.name, role = m.role, roles = rolesString(set) }      -- 識別子は渡さない(番号 id だけ)
    end

    return { ok = true, role = role, members = list }
end)

-- 担当を決める(社長だけ)。roles = { code = bool, gfx = bool, sound = bool }(社長自身は、いつも全部の担当)
lib.callback.register('retro_console:cb:setRoles', function(src, companyId, targetId, roles)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if roleOf(companyId, cid) ~= 'boss' then
        return fail(_U('担当を決められるのは社長だけです'))
    end

    local target = type(targetId) == 'number' and Store.memberById(companyId, targetId)

    if not target or target.role == 'boss' or type(roles) ~= 'table' then
        return fail(_U('その人の担当は変えられません'))
    end

    local set = {}

    for _, p in ipairs(Cart.PARTS) do
        set[p] = roles[p] == true
    end

    Store.setRoles(companyId, target.identifier, rolesString(set))
    return { ok = true, roles = rolesString(set) }
end)

-- 近くにいる人の名前(招待の相手を選ぶため)。ids = サーバーID の配列
lib.callback.register('retro_console:cb:nearby', function(src, ids)
    local out = {}

    if type(ids) ~= 'table' then
        return out
    end

    for _, id in ipairs(ids) do
        if type(id) == 'number' and id ~= src and Online(id) and Bridge.playerKey(id) and Access.canWork(id) then
            out[#out + 1] = { id = id, name = Bridge.playerName(id) }
        end
    end

    return out
end)

lib.callback.register('retro_console:cb:invite', function(src, companyId, targetId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if roleOf(companyId, cid) ~= 'boss' then
        return fail(_U('招待できるのは社長だけです'))
    end

    if type(targetId) ~= 'number' or targetId == src or not Online(targetId) then
        return fail(_U('その人は見つかりません'))
    end

    local tcid = Bridge.playerKey(targetId)

    if not tcid then
        return fail(_U('その人は、まだキャラクターを選んでいません'))
    end

    if not Access.canWork(targetId) then
        return fail((_U('その人は招待できません。%s')):format(Access.denyText()))
    end

    if roleOf(companyId, tcid) then
        return fail(_U('その人は、すでにメンバーです'))
    end

    if #Store.members(companyId) >= CC.MaxMembers then
        return fail((_U('メンバーは %d 人までです')):format(CC.MaxMembers))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    local company = Store.company(companyId)
    invites[targetId] = { companyId = companyId, companyName = company.name, fromName = pname, expires = GetGameTimer() + CC.InviteSeconds * 1000 }
    TriggerClientEvent('retro_console:client:invite', targetId, company.name, pname)
    return { ok = true, name = Bridge.playerName(targetId) }
end)

-- 招待を受けた人が「参加する」を選んだ
RegisterNetEvent('retro_console:server:acceptInvite', function()
    local src = source
    local inv = invites[src]
    invites[src] = nil

    if not inv or GetGameTimer() > inv.expires then
        return Bridge.notify(src, _U('招待の有効期限が切れています'), 'error')
    end

    local cid, pname = me(src)

    if not cid then
        return Bridge.notify(src, pname, 'error')          -- ゲーム開発の職業でない、など(理由が入っている)
    end

    if not Store.company(inv.companyId) then
        return
    end

    if roleOf(inv.companyId, cid) then
        return Bridge.notify(src, _U('すでにメンバーです'), 'inform')
    end

    if #Store.members(inv.companyId) >= CC.MaxMembers then
        return Bridge.notify(src, _U('会社のメンバーがいっぱいです'), 'error')
    end

    Store.addMember(inv.companyId, cid, pname)
    Log.write('company', src, (_U('会社「%s」に参加')):format(inv.companyName), inv.companyId)
    Bridge.notify(src, (_U('「%s」に参加しました。main に反映できる担当は、社長が決めます(最初は全部の担当です)')):format(inv.companyName), 'success')
end)

lib.callback.register('retro_console:cb:kick', function(src, companyId, targetId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if roleOf(companyId, cid) ~= 'boss' then
        return fail(_U('メンバーを外せるのは社長だけです'))
    end

    local target = type(targetId) == 'number' and Store.memberById(companyId, targetId)

    if not target or target.identifier == cid then
        return fail(_U('その人は外せません'))
    end

    Store.removeMember(companyId, target.identifier)
    Log.write('company', src, (_U('「%s」を会社から外した')):format(target.name), companyId)
    return { ok = true }
end)

lib.callback.register('retro_console:cb:leave', function(src, companyId)
    local cid, pname = me(src, true)

    if not cid then
        return fail(pname)
    end

    local role = roleOf(companyId, cid)

    if not role then
        return fail(_U('この会社のメンバーではありません'))
    end

    if role == 'boss' then
        return fail(_U('社長は抜けられません(会社を解散してください)'))
    end

    Store.removeMember(companyId, cid)
    Log.write('company', src, _U('会社を抜けた'), companyId)
    return { ok = true }
end)

lib.callback.register('retro_console:cb:dissolve', function(src, companyId)
    local cid, pname = me(src, true)

    if not cid then
        return fail(pname)
    end

    if roleOf(companyId, cid) ~= 'boss' then
        return fail(_U('会社を解散できるのは社長だけです'))
    end

    local gone = Store.company(companyId)
    Business.clearStash(companyId)
    Store.deleteCompany(companyId)
    Log.write('company', src, (_U('会社「%s」(#%d)を解散')):format(gone and gone.name or '?', companyId), companyId)
    return { ok = true }
end)

-- ---- プロジェクト(main) -------------------------------------------------------------------------------------

-- テンプレート(ベースゲーム)の一覧。新しいプロジェクトを作るとき、選ぶ
lib.callback.register('retro_console:cb:templates', function(src)
    local cid, why = me(src)

    if not cid then
        return fail(why)
    end

    return { ok = true, default = Templates.default, templates = Templates.publicList() }
end)

lib.callback.register('retro_console:cb:createProject', function(src, companyId, name, templateId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    if not roleOf(companyId, cid) then
        return fail(_U('この会社のメンバーではありません'))
    end

    name = CleanText(name, CC.NameMax)

    if not name then
        return fail((_U('プロジェクト名は 1〜%d 文字で入れてください')):format(CC.NameMax))
    end

    if templateId ~= nil and type(templateId) ~= 'string' then
        templateId = nil
    end

    if templateId and not Templates.byId[templateId] then
        return fail(_U('そのテンプレートは使えません'))
    end

    local parts, usedTemplate = Templates.parts(templateId)

    if not parts then                       -- 一覧が空のとき(テンプレートのファイルが 1 つも読めなかった)は、最初のカートで作る
        parts = DEFAULT_CART ~= '' and Cart.split(DEFAULT_CART)
        usedTemplate = 'blank'
    end

    if not parts then
        return fail(_U('最初の作品の見本が見つかりません(data/default_cart.b64)'))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    if Store.countProjects(companyId) >= CC.MaxProjects then
        return fail((_U('プロジェクトは %d 本までです')):format(CC.MaxProjects))
    end

    local id = Store.createProject(companyId, name, parts, pname)

    if not id then
        return fail(_U('その名前のプロジェクトは、すでにあります'))
    end

    Log.write('project', src, (_U('プロジェクト「%s」(#%d)を作成')):format(name, id) .. (' [' .. tostring(usedTemplate) .. ']'), companyId)
    return { ok = true, id = id }
end)

-- プロジェクトのコピー(同じ会社の中に。main の 3 つの部品を、新しいプロジェクトの版 1 として。履歴はコピーしない)
lib.callback.register('retro_console:cb:copyProject', function(src, projectId, newName)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or not roleOf(p.company_id, cid) then
        return fail(_U('プロジェクトが見つかりません'))
    end

    newName = CleanText(newName, CC.NameMax)

    if not newName then
        return fail((_U('プロジェクト名は 1〜%d 文字で入れてください')):format(CC.NameMax))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    if Store.countProjects(p.company_id) >= CC.MaxProjects then
        return fail((_U('プロジェクトは %d 本までです')):format(CC.MaxProjects))
    end

    local id = Store.copyProject(p.id, p.company_id, newName, pname)

    if not id then
        return fail(_U('その名前のプロジェクトは、すでにあります'))
    end

    Log.write('project', src, (_U('プロジェクト「%s」を「%s」(#%d)にコピー')):format(p.name, newName, id), p.company_id)

    return { ok = true, id = id }
end)

lib.callback.register('retro_console:cb:deleteProject', function(src, projectId)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p then
        return fail(_U('プロジェクトが見つかりません'))
    end

    if roleOf(p.company_id, cid) ~= 'boss' then
        return fail(_U('プロジェクトを消せるのは社長だけです'))
    end

    Store.deleteProject(p.id)
    Log.write('project', src, (_U('プロジェクト「%s」(#%d)を削除')):format(p.name, p.id), p.company_id)
    return { ok = true }
end)

-- main の履歴(部品ごと)
lib.callback.register('retro_console:cb:versions', function(src, projectId, part)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or not roleOf(p.company_id, cid) or not KINDS[part] then
        return fail(_U('プロジェクトが見つかりません'))
    end

    local now, list = os.time(), {}
    local cur = Store.partInfo(p.id)[part]

    for _, v in ipairs(Store.partVersions(p.id, part)) do
        list[#list + 1] = { version = v.version, savedBy = v.saved_by, ago = math.max(0, now - (v.saved or now)), size = v.size, current = cur ~= nil and v.version == cur.version }
    end

    return { ok = true, name = p.name, role = roleOf(p.company_id, cid), part = part, versions = list }
end)

-- main を、履歴の版に戻す(社長だけ。戻した結果は「新しい版」として積む)
lib.callback.register('retro_console:cb:restore', function(src, projectId, part, version)
    local cid, pname = me(src)

    if not cid then
        return fail(pname)
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or roleOf(p.company_id, cid) ~= 'boss' or not KINDS[part] then
        return fail(_U('戻せるのは社長だけです'))
    end

    local v = type(version) == 'number' and Store.partVersion(p.id, part, version)

    if not v then
        return fail(_U('その版は見つかりません'))
    end

    local newVersion = Store.savePart(p.id, part, v.data, pname, CC.MaxVersions)
    Log.write('push', src, (_U('「%s」の main の %s を v%d に戻した(新しい版 v%d)')):format(p.name, part, version, newVersion), p.company_id)
    return { ok = true, version = newVersion }
end)

-- 部品のデータの取り出し(DB の行 → base64 の文字列。無い部品は '')
local function partData(parts)
    local out = {}

    for _, p in ipairs(Cart.PARTS) do
        out[p] = parts[p] and parts[p].data or ''
    end

    return out
end

-- ---- 作業端末・フロッピー(作業ファイル) -------------------------------------------------------------------------

-- このフロッピー(fileId)を、持ち物に持っているか
-- 持っているか。持っていれば、そのスロット番号(真の値)、持っていなければ false
local function holdsFile(src, kind, fileId)
    for _, s in ipairs(Bridge.itemSlots(src, RetroConfig.Items.floppy[kind])) do
        if tonumber(s.metadata and s.metadata.fileId) == fileId then
            return s.slot or true
        end
    end

    return false
end

-- 端末を使えるか(キャラクター・会社のメンバー・その端末の近く)。使えなければ、エラーの表を返す
local function terminalCheck(src, kind)
    local cid, pname = me(src)

    if not cid then
        return nil, nil, fail(pname)
    end

    if not KINDS[kind] then
        return nil, nil, fail(_U('端末の種類が正しくありません'))
    end

    if not inAnyCompany(cid) then
        return nil, nil, fail(_U('作業端末は、ゲーム会社のメンバーだけが使えます(会社をつくるか、招待してもらってください)'))
    end

    if not NearTerminal(src, kind) then
        return nil, nil, fail(_U('作業端末から離れています'))
    end

    return cid, pname
end

-- 持っているフロッピー(その種類)の一覧。どのプロジェクトの main から取り出したかも
lib.callback.register('retro_console:cb:terminalFiles', function(src, kind)
    local cid, _, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    local ids = {}

    for _, s in ipairs(Bridge.itemSlots(src, RetroConfig.Items.floppy[kind])) do
        local fid = tonumber(s.metadata and s.metadata.fileId)

        if fid then ids[#ids + 1] = fid end
    end

    local info, now, list = Store.fileInfo(ids), os.time(), {}

    for _, fid in ipairs(ids) do
        local f = info[fid]

        if f and f.kind == kind then
            local based

            if f.based_project and f.based_project > 0 then
                local bp = Store.project(f.based_project)
                based = bp and bp.name or nil
            end

            list[#list + 1] = { id = f.id, name = f.name, version = f.version, updatedBy = f.updated_by, ago = math.max(0, now - (f.updated or now)), based = based }
        end
    end

    return { ok = true, files = list }
end)

-- フロッピー(アイテム)を渡す。渡せなかったら nil と理由
local function floppyMetadata(kind, fileId, name)
    return {
        fileId = fileId, kind = kind, label = name,
        description = (_U('%s(作業ファイル)')):format(_U(RetroConfig.TerminalInfo[kind].floppy)),
    }
end

local function giveFloppy(src, kind, fileId, name)
    return Bridge.giveItem(src, RetroConfig.Items.floppy[kind], floppyMetadata(kind, fileId, name))
end

-- フロッピーの名前を変える(持っている人が、その担当の端末で)。データベースの名前と、アイテムの表示名(metadata)を、いっしょに変える
lib.callback.register('retro_console:cb:renameFile', function(src, kind, fileId, newName)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    local f = type(fileId) == 'number' and Store.file(fileId)
    local slot = f and f.kind == kind and holdsFile(src, kind, f.id)

    if not slot then
        return fail(_U('そのフロッピーを持っていません'))
    end

    newName = CleanText(newName, CC.NameMax)

    if not newName then
        return fail((_U('フロッピーの名前は 1〜%d 文字で入れてください')):format(CC.NameMax))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    Store.renameFile(f.id, newName)

    if type(slot) == 'number' then
        Bridge.setMetadata(src, slot, floppyMetadata(kind, f.id, newName))
    end

    return { ok = true, name = newName }
end)

-- フロッピーを消す(フォーマット)。持っている人が、その担当の端末で。アイテムと、データベースの中身を消す(main に反映済みの内容は、そのまま残る)。
-- RetroConfig.Floppy.ReturnOnDelete = true なら、空のフロッピー(Floppy.Materials の最初のもの)を 1 枚返す
lib.callback.register('retro_console:cb:deleteFile', function(src, kind, fileId)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    local f = type(fileId) == 'number' and Store.file(fileId)
    local slot = f and f.kind == kind and holdsFile(src, kind, f.id)

    if not slot or type(slot) ~= 'number' then
        return fail(_U('そのフロッピーを持っていません'))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    if not Bridge.removeSlot(src, RetroConfig.Items.floppy[kind], slot) then
        return fail(_U('フロッピーを消せませんでした'))
    end

    Store.deleteFile(f.id)

    local back = (RetroConfig.Floppy or {}).ReturnOnDelete and Business.materials('Floppy')[1]

    if back then
        local ok = Bridge.giveItem(src, back.item, nil)

        if not ok then
            Log.write('company', src, (_U('【要確認】空のフロッピーを返せませんでした: %s')):format(back.item))
        end
    end

    return { ok = true, returned = back and back.item or nil }
end)

-- 新しいフロッピーを作る(初期カートの、その種類の部品が入る)
lib.callback.register('retro_console:cb:newFile', function(src, kind, name)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    name = CleanText(name, CC.NameMax)

    if not name then
        return fail((_U('フロッピーの名前は 1〜%d 文字で入れてください')):format(CC.NameMax))
    end

    local parts = DEFAULT_CART ~= '' and Cart.split(DEFAULT_CART)

    if not parts then
        return fail(_U('最初の作品の見本が見つかりません(data/default_cart.b64)'))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    if Store.countFiles(cid) >= CC.MaxFiles then
        return fail((_U('作れるフロッピーは %d 枚までです')):format(CC.MaxFiles))
    end

    -- 材料(空のフロッピー)と費用: 確認 → 消費 → 作る → 失敗したら戻す(RetroConfig.Floppy。既定は「なし」)
    local paid, payWhy, took = Business.charge(src, 0, (_U('フロッピー「%s」')):format(name), 'Floppy')

    if not paid then
        return fail(payWhy)
    end

    local id = Store.createFile(cid, kind, name, parts[kind], pname, 0, 0)
    local ok, why = giveFloppy(src, kind, id, name)

    if not ok then
        Store.deleteFile(id)
        Business.refund(src, 0, took, 'floppy give failed', 'Floppy')
        return fail(why or _U('フロッピーを渡せませんでした'))
    end

    return { ok = true, id = id }
end)

-- main から取り出す(pull): そのプロジェクトの main の、その種類の部品の、コピーのフロッピーを作る
lib.callback.register('retro_console:cb:pullFile', function(src, kind, projectId)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or not roleOf(p.company_id, cid) then
        return fail(_U('プロジェクトが見つかりません'))
    end

    if tooFast(lastMake, src, RetroConfig.Timing.CreateMs) then
        return fail(_U('少し待ってからもう一度やってください'))
    end

    if Store.countFiles(cid) >= CC.MaxFiles then
        return fail((_U('作れるフロッピーは %d 枚までです')):format(CC.MaxFiles))
    end

    local part = Store.parts(p.id)[kind]

    if not part then
        return fail(_U('そのプロジェクトの main に、この部品がありません'))
    end

    local name = CleanText(('%s (%s)'):format(p.name, Cart.LABEL[kind]), CC.NameMax) or CleanText(p.name, CC.NameMax) or 'main'
    local paid, payWhy, took = Business.charge(src, 0, (_U('フロッピー「%s」')):format(name), 'Floppy')

    if not paid then
        return fail(payWhy)
    end

    local id = Store.createFile(cid, kind, name, part.data, pname, p.id, part.version)
    local ok, why = giveFloppy(src, kind, id, name)

    if not ok then
        Store.deleteFile(id)
        Business.refund(src, 0, took, 'floppy give failed', 'Floppy')
        return fail(why or _U('フロッピーを渡せませんでした'))
    end

    return { ok = true, id = id, name = name }
end)

-- main に反映する(push): フロッピーの中身を、プロジェクトの main の、その種類の部品にする。担当に合う人だけ。
-- フロッピーを取り出したあとに、main がほかの人に進められていたら、force=true でなければ、確認(conflict)を返す
lib.callback.register('retro_console:cb:pushFile', function(src, kind, fileId, projectId, force)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    local f = type(fileId) == 'number' and Store.file(fileId)

    if not f or f.kind ~= kind or not holdsFile(src, kind, fileId) then
        return fail(_U('そのフロッピーを持っていません'))
    end

    local p = type(projectId) == 'number' and Store.project(projectId)
    local role, mine

    if p then
        role, mine = memberOf(p.company_id, cid)
    end

    if not role then
        return fail(_U('プロジェクトが見つかりません'))
    end

    if not mine[kind] then
        return fail((_U('main の「%s」に反映できるのは、その担当の人だけです(担当は社長が決めます)')):format(Cart.LABEL[kind]))
    end

    local main = Store.parts(p.id)[kind]
    local mainVersion = main and main.version or 0

    if f.based_project == p.id and f.based_version ~= mainVersion and not force then
        return {
            ok = false, conflict = true,
            err = (_U('このフロッピーを取り出したあとに、main の「%s」が更新されています(v%d → v%d)。上書きすると、その更新は履歴に残りますが、main からは消えます')):format(Cart.LABEL[kind], f.based_version, mainVersion),
        }
    end

    if main and main.data == f.data then
        Store.setBased(f.id, p.id, mainVersion)
        return { ok = true, unchanged = true, version = mainVersion }
    end

    local v = Store.savePart(p.id, kind, f.data, pname, CC.MaxVersions)
    Store.setBased(f.id, p.id, v)
    Log.write('push', src, (_U('「%s」の main の %s を v%d に更新(フロッピー #%d「%s」)')):format(p.name, kind, v, f.id, f.name), p.company_id)
    return { ok = true, version = v }
end)

-- 端末で、フロッピーを開いて編集する。contextProjectId = ほかの担当の部品として、背景に使うプロジェクト(main)。無ければ、初期カートの部品
lib.callback.register('retro_console:cb:openFile', function(src, kind, fileId, contextProjectId)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    if Session[src] then
        return fail(_U('画面がすでに開いています'))
    end

    local f = type(fileId) == 'number' and Store.file(fileId)

    if not f or f.kind ~= kind or not holdsFile(src, kind, fileId) then
        return fail(_U('そのフロッピーを持っていません'))
    end

    -- 背景(ほかの担当の部品)
    local others, ctxName, ctxCompany

    if contextProjectId then
        local cp = type(contextProjectId) == 'number' and Store.project(contextProjectId)

        if not cp or not roleOf(cp.company_id, cid) then
            return fail(_U('背景に使うプロジェクトが見つかりません'))
        end

        others = partData(Store.parts(cp.id))
        ctxName = cp.name
        ctxCompany = Store.company(cp.company_id).name
    else
        local d = DEFAULT_CART ~= '' and Cart.split(DEFAULT_CART)

        if not d then
            return fail(_U('最初の作品の見本が見つかりません(data/default_cart.b64)'))
        end

        others = d
    end

    others[kind] = f.data
    local merged, why = Heavy(Cart.merge, others)

    if not merged then
        return fail(_U('作品を合成できませんでした: ') .. tostring(why))
    end

    local base = {}

    for _, part in ipairs(Cart.PARTS) do
        base[part] = others[part]
    end

    Session[src] = { mode = 'dev', kind = kind, fileId = f.id, base = base }
    dbg(('open: %s(%s)→ %s端末 フロッピー #%d「%s」/ 背景=%s'):format(pname, cid, kind, f.id, f.name, ctxName or '(初期カート)'))

    return {
        ok = true,
        project = {
            id = f.id, name = f.name, file = ('f%d.tic'):format(f.id), data = merged, version = f.version,
            company = ctxCompany or _U(RetroConfig.TerminalInfo[kind].floppy), background = ctxName,
            readOnly = false, canPublish = false, kind = kind, lock = { modes = KIND_MODES[kind] },
            note = (not ctxName) and _U('背景は初期カートです(ゲームの動作確認には、プロジェクトの main を背景に選べます)') or nil,
        },
    }
end)

-- 端末で、プロジェクトの main を、閲覧のみで開く(ゲームを動かして確かめる。保存はされない)
lib.callback.register('retro_console:cb:openMain', function(src, kind, projectId)
    local cid, pname, err = terminalCheck(src, kind)

    if not cid then
        return err
    end

    if Session[src] then
        return fail(_U('画面がすでに開いています'))
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or not roleOf(p.company_id, cid) then
        return fail(_U('プロジェクトが見つかりません'))
    end

    local merged, why = Heavy(Cart.merge, partData(Store.parts(p.id)))

    if not merged then
        return fail(_U('作品を合成できませんでした: ') .. tostring(why))
    end

    Session[src] = { mode = 'dev', kind = kind, readOnly = true, base = {} }
    dbg(('open(main): %s(%s)→ 「%s」'):format(pname, cid, p.name))

    return {
        ok = true,
        project = {
            id = p.id, name = p.name, file = ('m%d.tic'):format(p.id), data = merged, version = p.version,
            company = Store.company(p.company_id).name, readOnly = true, canPublish = false, kind = kind,
            lock = { modes = KIND_MODES[kind] },
        },
    }
end)

-- ---- 保存(NUI → Lua → ここ)---------------------------------------------------------------------------------

-- フロッピーの保存の本体(DB に書く)。端末でフロッピーを開いている人の、そのファイルだけを受け付け、
-- アップロードされた 1 本を部品に分けて、**そのフロッピーの種類の部品だけ**を保存する(背景の部品の変更は捨てる)
local function doSave(src, name, data)
    local s = Session[src]

    if not s or s.mode ~= 'dev' or not s.fileId then
        return
    end

    local cid, pname = me(src)

    if not cid then
        if not tooFast(lastWarn, src, RetroConfig.Timing.NoticeMs) then
            Bridge.notify(src, pname, 'error')              -- 職業を失った、など
        end

        return
    end

    local f = Store.file(s.fileId)

    if not f or not holdsFile(src, f.kind, f.id) then
        if not tooFast(lastWarn, src, RetroConfig.Timing.NoticeMs) then
            Bridge.notify(src, _U('保存できません(そのフロッピーを持っていません)'), 'error')
        end

        return
    end

    if name ~= ('f%d.tic'):format(f.id) or not validBase64(data) then
        dbg(('save 拒否: %s(名前/サイズ/形式が不正。ファイルは f%d.tic)'):format(tostring(name), f.id))
        return
    end

    local split, whySplit, busy = Heavy(Cart.split, data)

    if not split then
        dbg('save 拒否: カートリッジの形式が不正です(または混雑)')

        if not tooFast(lastWarn, src, RetroConfig.Timing.NoticeMs) then
            Bridge.notify(src, busy and whySplit or _U('保存できません(カートリッジのデータが壊れています)'), 'error')
        end

        return
    end

    if split[f.kind] ~= f.data then
        Store.saveFile(f.id, split[f.kind], pname)
        dbg(('save: %s → フロッピー #%d(%s)%d 文字'):format(pname, f.id, f.kind, #split[f.kind]))
    end

    local foreign = {}

    for _, part in ipairs(Cart.PARTS) do
        if part ~= f.kind and split[part] ~= (s.base[part] or '') then
            foreign[#foreign + 1] = Cart.LABEL[part]            -- 担当外の部品が、開いたときから変わっている(捨てる)
        end
    end

    if #foreign > 0 and not tooFast(lastWarn, src, RetroConfig.Timing.NoticeMs) then
        Bridge.notify(src, (_U('背景の部品(%s)の変更は保存されません')):format(table.concat(foreign, '・')), 'error')
    end
end

local saving = {}               -- [src] = 実行中の保存の数
local pendingSave = {}          -- [src] = { name, data }  … 間隔が短かったので、あとで保存する最新の 1 つ

-- NUI から届いた保存。間隔が短いときは捨てずに、最新の 1 つだけを、間隔が空いてから保存する(最後の変更が失われないように)
function Company.save(src, name, data)
    if lastSave[src] and GetGameTimer() - lastSave[src] < RetroConfig.Cart.MinIntervalMs then
        local timerRunning = pendingSave[src] ~= nil
        pendingSave[src] = { name = name, data = data }

        if not timerRunning then
            SetTimeout(RetroConfig.Cart.MinIntervalMs, function()
                local pend = pendingSave[src]
                pendingSave[src] = nil

                if pend then
                    Company.save(src, pend.name, pend.data)
                end
            end)
        end

        return
    end

    lastSave[src] = GetGameTimer()
    saving[src] = (saving[src] or 0) + 1
    local ok, err = pcall(doSave, src, name, data)
    saving[src] = saving[src] - 1

    if not ok then
        dbg(('save エラー: %s'):format(tostring(err)))
    end
end

-- 画面が閉じるとき: 保留中の最後の保存を、すぐに保存する(閉じた直後に、最後の変更が捨てられないように)
function Company.flush(src)
    local pend = pendingSave[src]
    pendingSave[src] = nil

    if pend then
        local ok, err = pcall(doSave, src, pend.name, pend.data)

        if not ok then
            dbg(('save エラー(閉じるとき): %s'):format(tostring(err)))
        end
    end

    -- 実行中の保存があれば、終わるのを待つ(最大 3 秒)
    local tries = 0

    while (saving[src] or 0) > 0 and tries < 150 do
        Wait(20)
        tries = tries + 1
    end
end

-- カートリッジに焼くための情報(main を合成した最新 / 会社 / クレジット)。メンバーなら誰でも焼ける。焼けない人は nil と理由
function Company.forBurn(src, projectId)
    local cid, pname = me(src)

    if not cid then
        return nil, pname
    end

    local p = type(projectId) == 'number' and Store.project(projectId)

    if not p or not roleOf(p.company_id, cid) then
        return nil, _U('プロジェクトが見つかりません')
    end

    -- 焼ける場所(RetroConfig.Burn.At = 'office' なら、会社端末の近くだけ。サーバーが距離を確かめる)。
    -- 距離は、机を使える距離(2.5m)に近い Burn.AtRange(既定 3.5m)。TerminalRange(6m)だと、隣の机の前から、会社端末の範囲に入ってしまうことがある
    if RetroConfig.Burn and RetroConfig.Burn.At == 'office' then
        if not NearTerminal(src, 'office', tonumber(RetroConfig.Burn.AtRange) or 3.5) then
            return nil, _U('カートリッジに焼けるのは、会社端末の近くだけです')
        end
    elseif not NearTerminal(src) then
        return nil, _U('作業端末から離れています')
    end

    local merged, whyMerge = Heavy(Cart.merge, partData(Store.parts(p.id)))

    if not merged then
        return nil, whyMerge or _U('作品を合成できませんでした')
    end

    local company = Store.company(p.company_id)
    local credits = Store.credits(p.id)
    credits[#credits + 1] = pname              -- 焼く人も(重複は呼び出し側でまとめる)
    return { project = p, data = merged, company = company, credits = credits, cid = cid, name = pname }
end

function Company.dropped(src)
    Company.flush(src)
    invites[src], lastSave[src], lastWarn[src], lastMake[src], pendingSave[src], saving[src] = nil, nil, nil, nil, nil, nil
end

-- 起動: 表を用意する(oxmysql が使えるようになるのを待つ)。失敗したら、原因を知らせて、会社の機能は使えないままにする(Company.ready)
CreateThread(function()
    local ok, res = pcall(Store.init)

    if not ok then
        print((_U('^1[retro_console] データベースの準備に失敗しました: %s^0')):format(tostring(res)))
        return
    end

    Company.ready = true
    Log.purge()
    Terminals.load()
    Business.registerAll()
    dbg(('会社・プロジェクトの表を確認しました(表の形の版: %d)'):format(res))
end)
