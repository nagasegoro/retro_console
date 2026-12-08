-- retro_console / client / company_ui.lua
-- 作業端末(担当ごとの机)のメニュー。画面は ox_lib のメニュー(lib.registerContext / lib.inputDialog / lib.alertDialog)。
-- データは、すべてサーバーのコールバック(retro_console:cb:*、server/company.lua・main.lua)で受け取り、権限の確認もサーバーがする。ここは、見せて、選んでもらうだけ。
--
-- 【メニューの構成】
--   会社端末(office)  OpenTerminalMenu('office')
--     はじめかた(チュートリアル)
--     ロム作成メニュー  … 完成したゲーム(プロジェクトの main)を、カートリッジ(ロム)に焼く。必要な材料・費用もここに出る。焼けるのは会社端末だけ(Burn.At = 'office' のとき)
--     会社管理メニュー  … 会社をつくる / 会社(プロジェクト: 新しく作る・コピー・履歴・削除、メンバー: 招待・担当、会社の倉庫、解散・抜ける)
--   作業端末(コード / 絵 / 音)  OpenTerminalMenu(kind)(kind = code / gfx / sound)
--     フロッピーを入れる(作業する)  … 持っているフロッピー(その担当の作業ファイル)から選ぶ → 開く(背景に、プロジェクトの main を選べる)/ main に反映する(push)
--     新しいフロッピーを作る         … 初期カートの、その担当の部品が入ったフロッピーができる
--     main から取り出す(pull)       … プロジェクトの main の、その担当の部品のコピーのフロッピーができる
--     main を試す(閲覧のみ)         … プロジェクトの main を、ゲームとして動かして確かめる(保存はされない)
--     会社管理メニュー / ロム作成メニュー … 会社端末と同じ(ロム作成は、会社端末でしか使えない設定のとき、選べなくして理由を出す)
--
-- 作品は、担当ごとの 3 つの部品(コード / 絵とマップ / 音)。プロジェクトの main = その 3 つの「みんなが使う最新」。

local PART_ORDER = { 'code', 'gfx', 'sound' }
local PART_LABEL = { code = _U('コード'), gfx = _U('絵とマップ'), sound = _U('音') }
local ROLE_LABEL = { code = _U('プログラマー(コード)'), gfx = _U('グラフィック(絵とマップ)'), sound = _U('サウンド(音)') }
local PART_ICON = { code = 'code', gfx = 'image', sound = 'music' }

local function call(name, ...)
    return lib.callback.await('retro_console:cb:' .. name, false, ...)
end

local function say(text, kind)
    lib.notify({ title = _U('作業端末'), description = text, type = kind or 'inform' })
end

local function fail(res, fallback)
    say((res and res.err) or fallback or _U('うまくいきませんでした'), 'error')
end

-- 「必要: 空のフロッピー ×1(持ち物: 0 個) + $100」のような文(サーバーの burnInfo / floppyInfo の返事から)。何も要らなければ、空の文字列
local function needsText(r)
    if not r or not r.ok or (#r.materials == 0 and r.fee <= 0) then
        return ''
    end

    local parts = {}

    for _, m in ipairs(r.materials) do
        parts[#parts + 1] = (_U('%s ×%d(%s: %d 個)')):format(m.label or m.item, m.need, r.where, m.have)
    end

    if r.fee > 0 then
        parts[#parts + 1] = ('$%d'):format(r.fee)
    end

    return '\n' .. (_U('必要: %s')):format(table.concat(parts, ' + '))
end

local function agoText(sec)
    sec = tonumber(sec) or 0

    if sec < 60 then return _U('たった今') end
    if sec < 3600 then return (_U('%d分前')):format(sec // 60) end
    if sec < 86400 then return (_U('%d時間前')):format(sec // 3600) end

    return (_U('%d日前')):format(sec // 86400)
end

local function confirm(header, content)
    return lib.alertDialog({ header = header, content = content, centered = true, cancel = true, labels = { confirm = _U('はい'), cancel = _U('やめる') } }) == 'confirm'
end

local function showMenu(id, title, options, back)
    lib.registerContext({ id = id, title = title, menu = back, options = options })
    lib.showContext(id)
end

-- 'code,gfx' → 「コード・絵とマップ」。空なら「担当なし」
local function rolesText(str)
    local names = {}

    for _, part in ipairs(PART_ORDER) do
        if tostring(str or ''):find(part, 1, true) then
            names[#names + 1] = PART_LABEL[part]
        end
    end

    return #names > 0 and table.concat(names, '・') or _U('担当なし')
end

-- プロジェクトの main の、部品ごとの版(一覧の説明用): 「コード v2 ・ 絵とマップ v1 ・ 音 v3」
local function partsLine(p)
    local out = {}

    for _, part in ipairs(PART_ORDER) do
        out[#out + 1] = ('%s v%d'):format(PART_LABEL[part], (p.parts and p.parts[part] and p.parts[part].version) or 0)
    end

    return table.concat(out, ' ・ ')
end

local terminalKind = nil          -- いま使っている端末の種類(メニューの「戻る」と、案内の文字に使う)。会社端末(office)のときは nil
local atOffice = false           -- いま使っているのが、会社端末か(カートリッジに焼ける場所の案内に使う。ほんとうの確認は、サーバーがする)

-- いま使っている端末で、カートリッジに焼けるか(RetroConfig.Burn.At = 'office' なら、会社端末だけ。ほんとうの確認は、サーバーがする)
local function burnAllowedHere()
    return not (RetroConfig.Burn and RetroConfig.Burn.At == 'office') or atOffice
end

local manageMenu, companyMenu, projectMenu, membersMenu, memberMenu, historyMenu, historyPartMenu
local terminalMenu, floppiesMenu, fileMenu, officeMenu, romMenu, tutorial

-- ---- 共通: 自分が入っている会社のプロジェクトを集める(取り出す・反映する・背景・試す・焼く、の選択肢用)-----------------------------

-- filter(company) が true の会社だけ。戻り値: { { company, project }, ... }
local function collectProjects(filter)
    local res = call('companies')
    local out = {}

    if not res or not res.ok then
        fail(res)
        return out
    end

    for _, c in ipairs(res.companies) do
        local info = call('company', c.id)

        if info and info.ok and (not filter or filter(info.company)) then
            for _, p in ipairs(info.projects) do
                out[#out + 1] = { company = info.company, project = p }
            end
        end
    end

    return out
end

-- プロジェクトを選ぶメニュー。onPick(company, project)。選択肢が無ければ、理由を出す
local function chooseProject(menuId, title, entries, emptyText, onPick, back)
    if #entries == 0 then
        say(emptyText, 'error')
        return false
    end

    local opts = {}

    for _, e in ipairs(entries) do
        opts[#opts + 1] = {
            title = ('%s / %s'):format(e.company.name, e.project.name),
            description = ('main: %s'):format(partsLine(e.project)),
            icon = 'folder-open',
            onSelect = function() onPick(e.company, e.project) end,
        }
    end

    showMenu(menuId, title, opts, back)
    return true
end

-- 担当で、その部品を main に反映できる会社か(社長は全部)
local function canPushTo(kind)
    return function(company)
        return company.role == 'boss' or tostring(company.roles or ''):find(kind, 1, true) ~= nil
    end
end

-- ---- フロッピーを開く・反映する -------------------------------------------------------------------------------

local function openFile(kind, fileId, contextProjectId)
    local res = call('openFile', kind, fileId, contextProjectId)

    if not res or not res.ok then
        return fail(res, _U('フロッピーを開けませんでした'))
    end

    lib.hideContext(false)
    OpenDevUi(res.project)
end

local function openMain(kind, projectId)
    local res = call('openMain', kind, projectId)

    if not res or not res.ok then
        return fail(res, _U('main を開けませんでした'))
    end

    lib.hideContext(false)
    OpenDevUi(res.project)
end

-- main に反映(push)。食い違い(取り出したあとに、main が更新されていた)なら、確認して、もう一度
local function doPush(kind, f, company, p, force)
    local r = call('pushFile', kind, f.id, p.id, force)

    if r and r.ok then
        say(r.unchanged and (_U('「%s」の main と同じ内容でした')):format(p.name) or (_U('「%s」の main(%s)に反映しました(v%d)')):format(p.name, PART_LABEL[kind], r.version), 'success')
    elseif r and r.conflict then
        if confirm(_U('main が更新されています'), r.err .. _U('\n\n上書きしますか?')) then
            return doPush(kind, f, company, p, true)
        end
    else
        fail(r)
    end
end

function fileMenu(kind, f)
    local opts = {
        {
            title = _U('このまま開く'),
            description = _U('背景(ほかの担当の部品)は、初期カート。ゲームを動かす確認は、背景にプロジェクトを選ぶと、実際の絵や音で動く'),
            icon = 'pen',
            onSelect = function() openFile(kind, f.id, nil) end,
        },
        {
            title = _U('背景にプロジェクトの main を使って開く'),
            description = _U('絵や音など、ほかの担当の部品を、プロジェクトの main のものにする(保存されるのは、このフロッピーの部品だけ)'),
            icon = 'layer-group',
            arrow = true,
            onSelect = function()
                local entries = collectProjects()

                chooseProject('retro_file_context', _U('背景にするプロジェクト'), entries, _U('背景にできるプロジェクトがありません'),
                    function(_, p) openFile(kind, f.id, p.id) end, 'retro_file')
            end,
        },
        {
            title = _U('main に反映する'),
            description = (_U('このフロッピーの内容を、プロジェクトの main の「%s」にする(ほかの担当が使えるようになる)')):format(PART_LABEL[kind]),
            icon = 'upload',
            arrow = true,
            onSelect = function()
                local entries = collectProjects(canPushTo(kind))

                chooseProject('retro_file_push', _U('main に反映するプロジェクト'), entries,
                    (_U('「%s」を main に反映できる会社がありません(その担当は、社長が決めます)')):format(PART_LABEL[kind]),
                    function(company, p)
                        if confirm(_U('main に反映する'), (_U('フロッピー「%s」の内容を、「%s / %s」の main(%s)にします。よろしいですか?')):format(f.name, company.name, p.name, PART_LABEL[kind])) then
                            doPush(kind, f, company, p, false)
                        end

                        floppiesMenu(kind)
                    end, 'retro_file')
            end,
        },
    }

    opts[#opts + 1] = {
        title = _U('名前を変える'),
        description = _U('フロッピーの名前(持ち物の表示も変わる)'),
        icon = 'pen-to-square',
        onSelect = function()
            local input = lib.inputDialog(_U('名前を変える'), { { type = 'input', label = _U('フロッピーの名前'), description = _U('1〜30 文字'), required = true, min = 1, max = 30, default = f.name } })

            if input then
                local r = call('renameFile', kind, f.id, input[1])

                if r and r.ok then
                    say(_U('名前を変えました'), 'success')
                else
                    fail(r)
                end
            end

            floppiesMenu(kind)
        end,
    }

    opts[#opts + 1] = {
        title = _U('フロッピーを消す(フォーマット)'),
        description = _U('このフロッピーの中身を消します。main に反映した内容は、残ります'),
        icon = 'trash',
        onSelect = function()
            if confirm(_U('フロッピーを消す'), (_U('フロッピー「%s」の中身を消します(main に反映していない内容は、戻せません)。よろしいですか?')):format(f.name)) then
                local r = call('deleteFile', kind, f.id)

                if r and r.ok then
                    say(r.returned and _U('消しました(空のフロッピーが戻りました)') or _U('消しました'), 'success')
                else
                    fail(r)
                end
            end

            floppiesMenu(kind)
        end,
    }

    showMenu('retro_file', f.name, opts, 'retro_floppies')
end

function floppiesMenu(kind)
    local res = call('terminalFiles', kind)

    if not res or not res.ok then
        return fail(res)
    end

    local opts = {}

    for _, f in ipairs(res.files) do
        opts[#opts + 1] = {
            title = f.name,
            description = (_U('v%d ・ %s ・ %s%s')):format(f.version, f.updatedBy ~= '' and f.updatedBy or _U('(不明)'), agoText(f.ago), f.based and (_U('  (main「%s」から取り出し)')):format(f.based) or ''),
            icon = PART_ICON[kind],
            arrow = true,
            onSelect = function() fileMenu(kind, f) end,
        }
    end

    if #res.files == 0 then
        opts[#opts + 1] = { title = (_U('%s のフロッピーを持っていません')):format(PART_LABEL[kind]), description = _U('「新しいフロッピーを作る」か、「main から取り出す」で手に入ります'), icon = 'circle-info', readOnly = true }
    end

    showMenu('retro_floppies', (_U('フロッピーを入れる — %s')):format(PART_LABEL[kind]), opts, 'retro_terminal')
end

-- ---- 端末のメニュー -------------------------------------------------------------------------------------------

function terminalMenu(kind)
    atOffice = kind == 'office'

    if kind == 'office' then            -- 会社端末: ロム作成メニューと会社管理メニュー(フロッピーの作業はしない)
        terminalKind = nil
        return officeMenu()
    end

    terminalKind = kind
    local info = RetroConfig.TerminalInfo[kind]
    local floppyNeeds = needsText(call('floppyInfo'))          -- 新しいフロッピーに要る材料(設定が無ければ、空)

    local companies = call('companies')

    if not companies or not companies.ok then
        return fail(companies)
    end

    local opts = {}

    if #companies.companies == 0 then
        opts[#opts + 1] = { title = _U('この端末は、会社のメンバーだけが使えます'), description = _U('ゲーム会社をつくるか、社長に招待してもらいましょう'), icon = 'circle-info', readOnly = true }
        opts[#opts + 1] = { title = _U('会社管理メニュー'), description = _U('会社をつくる'), icon = 'building', arrow = true, onSelect = function() manageMenu('retro_terminal') end }
        return showMenu('retro_terminal', _U(info.label), opts)
    end

    opts[#opts + 1] = {
        title = _U('フロッピーを入れる(作業する)'),
        description = (_U('持っている「%s」を開いて、編集する。main に反映する')):format(_U(info.floppy)),
        icon = 'floppy-disk',
        arrow = true,
        onSelect = function() floppiesMenu(kind) end,
    }

    opts[#opts + 1] = {
        title = _U('新しいフロッピーを作る'),
        description = (_U('初期カートの「%s」が入った、新しいフロッピーができます')):format(PART_LABEL[kind]) .. floppyNeeds,
        icon = 'plus',
        onSelect = function()
            local input = lib.inputDialog(_U('新しいフロッピー'), { { type = 'input', label = _U('フロッピーの名前'), description = _U('1〜30 文字'), required = true, min = 1, max = 30 } })

            if input then
                local r = call('newFile', kind, input[1])

                if r and r.ok then
                    say(_U('フロッピーを作りました(持ち物に入っています)'), 'success')
                    return floppiesMenu(kind)
                end

                fail(r)
            end

            terminalMenu(kind)
        end,
    }

    opts[#opts + 1] = {
        title = _U('main から取り出す'),
        description = (_U('プロジェクトの main の「%s」のコピーが入った、フロッピーができます')):format(PART_LABEL[kind]) .. floppyNeeds,
        icon = 'download',
        arrow = true,
        onSelect = function()
            local entries = collectProjects()

            chooseProject('retro_pull', _U('main から取り出す'), entries, _U('プロジェクトがありません(「会社管理メニュー」から作れます)'), function(company, p)
                local r = call('pullFile', kind, p.id)

                if r and r.ok then
                    say((_U('フロッピー「%s」を取り出しました(持ち物に入っています)')):format(r.name), 'success')
                else
                    fail(r)
                end

                terminalMenu(kind)
            end, 'retro_terminal')
        end,
    }

    opts[#opts + 1] = {
        title = _U('main を試す(閲覧のみ)'),
        description = _U('プロジェクトの main を、ゲームとして動かして確かめる(Ctrl+R)。保存はされません'),
        icon = 'play',
        arrow = true,
        onSelect = function()
            local entries = collectProjects()

            chooseProject('retro_main_view', _U('main を試す'), entries, _U('プロジェクトがありません'), function(_, p)
                openMain(kind, p.id)
            end, 'retro_terminal')
        end,
    }

    opts[#opts + 1] = {
        title = _U('会社管理メニュー'),
        description = _U('会社をつくる・メンバー・プロジェクト(新しく作る・コピー・履歴・削除)・会社の倉庫'),
        icon = 'building',
        arrow = true,
        onSelect = function() manageMenu('retro_terminal') end,
    }

    -- ロム作成メニュー。会社端末でしか焼けない設定のときは、ここでは選べなくして、理由を出す(サーバーも確かめる)
    if burnAllowedHere() then
        opts[#opts + 1] = {
            title = _U('ロム作成メニュー'),
            description = _U('完成したゲーム(main)を、カートリッジ(ロム)に焼く'),
            icon = 'compact-disc',
            arrow = true,
            onSelect = function() romMenu('retro_terminal') end,
        }
    else
        opts[#opts + 1] = {
            title = _U('ロム作成メニュー'),
            description = _U('カートリッジに焼けるのは、会社端末の近くだけです'),
            icon = 'compact-disc',
            disabled = true,
        }
    end

    opts[#opts + 1] = { title = _U('はじめかた(チュートリアル)'), description = _U('ゲームができるまでの流れと、端末の使い方'), icon = 'graduation-cap', onSelect = function() tutorial(); terminalMenu(kind) end }

    showMenu('retro_terminal', _U(info.label), opts)
end

-- ---- 履歴(main・部品ごと) ----------------------------------------------------------------------------------

function historyPartMenu(company, p, part)
    local res = call('versions', p.id, part)

    if not res or not res.ok then
        return fail(res)
    end

    local boss = res.role == 'boss'
    local opts = {}

    for _, v in ipairs(res.versions) do
        opts[#opts + 1] = {
            title = ('v%d%s'):format(v.version, v.current and _U('(最新)') or ''),
            description = (_U('%s ・ %s ・ %.1f KB')):format(v.savedBy ~= '' and v.savedBy or _U('(不明)'), agoText(v.ago), (v.size or 0) / 1024),
            icon = v.current and 'circle-check' or 'clock-rotate-left',
            disabled = not boss or v.current,
            onSelect = function()
                if confirm(_U('この版に戻す'), (_U('「%s」の main の%sを v%d に戻します。戻した内容は、新しい版として保存されます。')):format(p.name, PART_LABEL[part], v.version)) then
                    local r = call('restore', p.id, part, v.version)

                    if r and r.ok then
                        say((_U('v%d に戻しました(新しい版 v%d)')):format(v.version, r.version), 'success')
                    else
                        fail(r)
                    end
                end

                companyMenu(company.id)
            end,
        }
    end

    if not boss then
        table.insert(opts, 1, { title = _U('履歴を見られます'), description = _U('版に戻せるのは社長だけです'), icon = 'circle-info', readOnly = true })
    end

    showMenu('retro_history_part', (_U('履歴 — %s / %s')):format(p.name, PART_LABEL[part]), opts, 'retro_history')
end

function historyMenu(company, p)
    local opts = {}

    for _, part in ipairs(PART_ORDER) do
        local s = p.parts and p.parts[part] or {}

        opts[#opts + 1] = {
            title = PART_LABEL[part],
            description = (_U('main v%d ・ %s')):format(s.version or 0, (s.by and s.by ~= '') and (s.by .. _U(' が反映')) or _U('(まだ反映なし)')),
            icon = PART_ICON[part],
            arrow = true,
            onSelect = function() historyPartMenu(company, p, part) end,
        }
    end

    showMenu('retro_history', (_U('履歴(main)— %s')):format(p.name), opts, 'retro_project')
end

-- ---- プロジェクト ---------------------------------------------------------------------------------------------

-- 焼くのに必要な材料・費用の説明(サーバーの設定と、会社の倉庫の在庫から)
local function burnNeeds(companyId)
    return needsText(call('burnInfo', companyId))
end

-- プロジェクトの管理(会社管理メニューの中)。カートリッジに焼くのは、ロム作成メニュー
function projectMenu(company, p)
    local boss = company.role == 'boss'

    local opts = {
        {
            title = _U('プロジェクトをコピー'),
            description = _U('main の内容を、新しいプロジェクトにコピーする(履歴はコピーしない)'),
            icon = 'copy',
            onSelect = function()
                local input = lib.inputDialog(_U('プロジェクトをコピー'), { { type = 'input', label = _U('新しいプロジェクトの名前'), description = _U('1〜30 文字'), required = true, min = 1, max = 30, default = (_U('%s のコピー')):format(p.name) } })

                if input then
                    local r = call('copyProject', p.id, input[1])

                    if r and r.ok then
                        say(_U('コピーしました'), 'success')
                    else
                        fail(r)
                    end
                end

                companyMenu(company.id)
            end,
        },
        { title = _U('履歴(main)'), description = _U('部品ごとの、過去の版を見る・戻す'), icon = 'clock-rotate-left', arrow = true, onSelect = function() historyMenu(company, p) end },
    }

    if boss then
        opts[#opts + 1] = {
            title = _U('プロジェクトを削除'),
            description = _U('main も履歴も消えます(作ったカートリッジとフロッピーは残ります)'),
            icon = 'trash',
            onSelect = function()
                if confirm(_U('プロジェクトを削除'), (_U('「%s」を、main も履歴も削除します。元に戻せません。よろしいですか?')):format(p.name)) then
                    local r = call('deleteProject', p.id)

                    if r and r.ok then say(_U('削除しました'), 'success') else fail(r) end
                end

                companyMenu(company.id)
            end,
        }
    end

    showMenu('retro_project', p.name, opts, 'retro_company')
end

-- ---- メンバー・担当 -------------------------------------------------------------------------------------------

local function invite(company)
    local ids = {}

    for _, pl in ipairs(lib.getNearbyPlayers(GetEntityCoords(cache.ped), 6.0, false)) do
        ids[#ids + 1] = GetPlayerServerId(pl.id)
    end

    local list = (#ids > 0 and call('nearby', ids)) or {}

    if #list == 0 then
        say(_U('近くに、招待できる人がいません'), 'error')
        return membersMenu(company)
    end

    local options = {}

    for _, o in ipairs(list) do
        options[#options + 1] = { value = tostring(o.id), label = o.name }
    end

    local input = lib.inputDialog(_U('メンバーを招待'), { { type = 'select', label = _U('近くにいる人'), options = options, required = true } })

    if input then
        local r = call('invite', company.id, tonumber(input[1]))

        if r and r.ok then
            say((_U('%s さんに招待を送りました')):format(r.name or ''), 'success')
        else
            fail(r)
        end
    end

    membersMenu(company)
end

-- 担当を決める(社長だけ。チェックを入れた部品を、その人が main に反映できる)
local function editRoles(company, m)
    local rows = {}

    for _, part in ipairs(PART_ORDER) do
        rows[#rows + 1] = { type = 'checkbox', label = ROLE_LABEL[part], checked = tostring(m.roles or ''):find(part, 1, true) ~= nil }
    end

    local input = lib.inputDialog((_U('担当を決める — %s')):format(m.name), rows)

    if input then
        local roles = {}

        for i, part in ipairs(PART_ORDER) do
            roles[part] = input[i] == true
        end

        local r = call('setRoles', company.id, m.id, roles)

        if r and r.ok then
            say((_U('%s さんの担当: %s')):format(m.name, rolesText(r.roles)), 'success')
        else
            fail(r)
        end
    end

    membersMenu(company)
end

function memberMenu(company, m)
    showMenu('retro_member', m.name, {
        { title = _U('担当を変える'), description = (_U('いまの担当: %s(main に反映できる部品)')):format(rolesText(m.roles)), icon = 'sliders', onSelect = function() editRoles(company, m) end },
        {
            title = _U('会社から外す'),
            description = _U('この人は、作業端末とプロジェクトを使えなくなります'),
            icon = 'user-minus',
            onSelect = function()
                if confirm(_U('メンバーを外す'), (_U('%s さんを会社から外します。よろしいですか?')):format(m.name)) then
                    local r = call('kick', company.id, m.id)

                    if r and r.ok then say(_U('外しました'), 'success') else fail(r) end
                end

                membersMenu(company)
            end,
        },
    }, 'retro_members')
end

function membersMenu(company)
    local res = call('members', company.id)

    if not res or not res.ok then
        return fail(res)
    end

    local boss = res.role == 'boss'
    local opts = {}

    if boss then
        opts[#opts + 1] = { title = _U('メンバーを招待する'), description = _U('近くにいる人を、この会社に誘います'), icon = 'user-plus', onSelect = function() invite(company) end }
    end

    for _, m in ipairs(res.members) do
        local isBoss = m.role == 'boss'

        opts[#opts + 1] = {
            title = m.name,
            description = isBoss and _U('社長(全部の担当)') or (_U('担当: %s%s')):format(rolesText(m.roles), boss and _U('(選ぶと、担当を変える・外す)') or ''),
            icon = isBoss and 'crown' or 'user',
            disabled = not (boss and not isBoss),
            arrow = boss and not isBoss,
            onSelect = function() memberMenu(company, m) end,
        }
    end

    showMenu('retro_members', (_U('メンバー — %s')):format(company.name), opts, 'retro_company')
end

-- ---- 会社 ---------------------------------------------------------------------------------------------------

-- 文字数(バイト数ではない)で切る。日本語の字を、途中で切らない
local function cutChars(text, n)
    local i = utf8.offset(text, n + 1)
    return i and text:sub(1, i - 1) or text
end

-- 新しいプロジェクト: テンプレート(ベースゲーム)を選ぶ → 名前を入れる
local function askProjectName(company, tpl)
    local input = lib.inputDialog(_U('新しいプロジェクト'), {
        { type = 'input', label = _U('プロジェクト名'), description = _U('1〜30 文字'), required = true, min = 1, max = 30, default = tpl and cutChars(tpl.label, 30) or nil },
    })

    if input then
        local r = call('createProject', company.id, input[1], tpl and tpl.id or nil)

        if r and r.ok then
            say(_U('プロジェクトを作りました'), 'success')
        else
            fail(r)
        end
    end

    companyMenu(company.id)
end

local function createProject(company)
    local res = call('templates')

    if not res or not res.ok then
        fail(res)
        return companyMenu(company.id)
    end

    if #res.templates <= 1 then
        return askProjectName(company, res.templates[1])
    end

    local opts = {}

    for _, t in ipairs(res.templates) do
        opts[#opts + 1] = {
            title = t.label,
            description = t.desc,
            icon = t.icon or 'gamepad',
            arrow = true,
            metadata = t.controls and { { label = _U('そうさ'), value = t.controls } } or nil,
            onSelect = function() askProjectName(company, t) end,
        }
    end

    showMenu('retro_templates', _U('ベースにするゲームを選ぶ'), opts, 'retro_company')
end

-- ---- はじめかた(チュートリアル) -------------------------------------------------------------------------------

local function tutorialPages()
    return {
        {
            _U('ゲームができるまで'),
            table.concat({
                _U('1. **職業**: ゲーム開発の職に就きます(市役所)。'),
                _U('2. **会社**: 会社端末で会社をつくります。仲間を招待できます。'),
                _U('3. **プロジェクト**: 「会社管理メニュー」で会社を開き、「新しいプロジェクト」で、**ベースにするゲーム(テンプレート)**を選んで始めます。'),
                _U('4. **フロッピー**: 担当の端末(コード・絵・音)で、フロッピーを使って作業します。'),
                _U('5. **反映(push)**: できたら main に反映します。みんなの作業が 1 本のゲームになります。'),
                _U('6. **カートリッジ**: 会社端末の「ロム作成メニュー」で、main をカートリッジ(ロム)に焼いて、携帯機で遊びます。'),
            }, '\n\n'),
        },
        {
            _U('端末での操作(TIC-80)'),
            table.concat({
                _U('- **F1** コード / **F2** スプライト(絵) / **F3** マップ / **F4** 効果音 / **F5** 音楽(担当の画面だけ使えます)'),
                _U('- **Ctrl+S**: 保存(フロッピーに保存されます)'),
                _U('- **Ctrl+R**: ゲームを動かす / **Esc**: 止める'),
                _U('- 画面の下の **POWER** で終了します(保存してから)'),
                _U('- 動いているゲームの操作: 矢印キーと **Z / X / A / S**'),
            }, '\n\n'),
        },
        {
            _U('ひらがな・カタカナ'),
            table.concat({
                _U('コードエディタで、**IME をオンにして**そのまま打てます。漢字は使えません(昔のゲームと同じです)。'),
                _U('例: `print("こんにちは", 8, 8, 12)` と書いて **Ctrl+R**。画面に出ます。'),
                _U('濁点・半濁点がつく字(が・ぱ など)は、1 字に見えて、中身は 2 文字ぶんです。'),
            }, '\n\n'),
        },
        {
            _U('はじめの 1 本(おすすめ)'),
            table.concat({
                _U('1. 「会社管理メニュー」の会社の中の「新しいプロジェクト」で、**チュートリアル**を選びます。'),
                _U('2. コード端末でフロッピーをつくって開き、コードの説明を読みながら、数字を変えて **Ctrl+R** で試します。'),
                _U('3. 慣れたら、アクション・シューティングなどのテンプレートを選んで、**絵・マップ・音**を自分のものに変えてみましょう。'),
                _U('4. 完成したら main に反映して、会社端末の「ロム作成メニュー」でカートリッジに焼きます。'),
            }, '\n\n'),
        },
    }
end

function tutorial()
    local pages = tutorialPages()

    for i, page in ipairs(pages) do
        local last = i == #pages
        local answer = lib.alertDialog({
            header = ('%s (%d/%d)'):format(page[1], i, #pages),
            content = page[2],
            centered = true,
            size = 'lg',
            cancel = true,
            labels = { confirm = last and _U('とじる') or _U('つぎへ'), cancel = _U('やめる') },
        })

        if answer ~= 'confirm' then
            return
        end
    end
end

function companyMenu(companyId)
    local res = call('company', companyId)

    if not res or not res.ok then
        return fail(res)
    end

    local company = res.company
    local boss = company.role == 'boss'
    local opts = {}

    opts[#opts + 1] = {
        title = (_U('main に反映できる担当: %s')):format(boss and _U('全部(社長)') or rolesText(company.roles)),
        description = boss and _U('社長は、全部の部品を main に反映できます') or _U('担当に合うフロッピーだけ、main に反映できます。担当は社長が決めます'),
        icon = 'id-badge',
        readOnly = true,
    }

    for _, p in ipairs(res.projects) do
        opts[#opts + 1] = {
            title = p.name,
            description = ('main: %s'):format(partsLine(p)),
            icon = 'folder-open',
            arrow = true,
            metadata = { { label = _U('最後に反映'), value = (_U('%s ・ %s')):format(p.updatedBy ~= '' and p.updatedBy or _U('(不明)'), agoText(p.ago)) } },
            onSelect = function() projectMenu(company, p) end,
        }
    end

    if #res.projects == 0 then
        opts[#opts + 1] = { title = _U('まだプロジェクトがありません'), description = _U('下の「新しいプロジェクト」から作れます'), icon = 'circle-info', readOnly = true }
    end

    if res.stash then opts[#opts + 1] = {
        title = _U('会社の倉庫(材料を納品する)'),
        description = _U('材料を入れておくと、カートリッジを焼くときに、ここから使われます。会社のメンバーだけが開けます'),
        icon = 'box-archive',
        onSelect = function()
            local r = call('openStash', company.id)

            if r and r.ok then
                return lib.hideContext(false)        -- ox_inventory の画面が開く
            end

            fail(r)
            companyMenu(company.id)
        end,
    } end

    opts[#opts + 1] = { title = _U('新しいプロジェクト'), description = _U('この会社で、新しいゲームを作り始めます'), icon = 'plus', onSelect = function() createProject(company) end }
    opts[#opts + 1] = { title = (_U('メンバー(%d人)')):format(res.memberCount), description = boss and _U('招待・担当を決める・外す') or _U('一覧を見る'), icon = 'users', arrow = true, onSelect = function() membersMenu(company) end }

    if boss then
        opts[#opts + 1] = {
            title = _U('会社を解散する'),
            description = _U('プロジェクトも履歴も、すべて消えます(作ったカートリッジとフロッピーは残ります)'),
            icon = 'building-circle-xmark',
            onSelect = function()
                if confirm(_U('会社を解散'), (_U('「%s」を解散します。プロジェクトと履歴がすべて消えます。元に戻せません。よろしいですか?')):format(company.name)) then
                    local r = call('dissolve', company.id)

                    if r and r.ok then say(_U('会社を解散しました'), 'success') else fail(r) end
                end

                manageMenu()
            end,
        }
    else
        opts[#opts + 1] = {
            title = _U('会社を抜ける'),
            description = _U('この会社のプロジェクトを、使えなくなります'),
            icon = 'right-from-bracket',
            onSelect = function()
                if confirm(_U('会社を抜ける'), (_U('「%s」を抜けます。よろしいですか?')):format(company.name)) then
                    local r = call('leave', company.id)

                    if r and r.ok then say(_U('会社を抜けました'), 'success') else fail(r) end
                end

                manageMenu()
            end,
        }
    end

    showMenu('retro_company', company.name, opts, 'retro_manage')
end

-- ---- 会社管理メニュー ---------------------------------------------------------------------------------------

-- 会社をつくる・自分の会社(→ 会社のメニュー: プロジェクト・メンバー・倉庫・解散)。どの端末からも開ける(back = 戻る先のメニュー)
function manageMenu(back)
    local res = call('companies')

    if not res or not res.ok then
        return fail(res)
    end

    local opts = {}

    for _, c in ipairs(res.companies) do
        opts[#opts + 1] = { title = c.name, description = c.role == 'boss' and _U('社長') or _U('メンバー'), icon = 'building', arrow = true, onSelect = function() companyMenu(c.id) end }
    end

    if #res.companies == 0 then
        opts[#opts + 1] = { title = _U('まだ会社に入っていません'), description = _U('会社をつくるか、社長に招待してもらいましょう'), icon = 'circle-info', readOnly = true }
    end

    local isBoss = false

    for _, c in ipairs(res.companies) do
        if c.role == 'boss' then isBoss = true end
    end

    opts[#opts + 1] = {
        title = _U('会社をつくる'),
        description = isBoss and _U('あなたは、すでに社長です(社長のあいだは、新しい会社をつくれません。解散すると、またつくれます)') or (_U('ゲームを作る会社を新しくつくります(あなたが社長になります)') .. (res.foundFee and res.foundFee > 0 and ('\n' .. (_U('費用: $%d')):format(res.foundFee)) or '') .. (res.foundAt == 'office' and ('\n' .. _U('会社端末の近くでだけ、つくれます')) or '')),
        icon = 'plus',
        disabled = isBoss,
        onSelect = function()
            local input = lib.inputDialog(_U('会社をつくる'), { { type = 'input', label = _U('会社名'), description = _U('1〜30 文字'), required = true, min = 1, max = 30 } })

            if input then
                local r = call('createCompany', input[1])

                if r and r.ok then
                    say(_U('会社をつくりました'), 'success')
                    return companyMenu(r.id)
                end

                fail(r)
            end

            manageMenu(back)
        end,
    }

    showMenu('retro_manage', _U('会社管理メニュー'), opts, back or (terminalKind and 'retro_terminal' or 'retro_office'))
end

-- ---- ロム作成メニュー -----------------------------------------------------------------------------------------

-- プロジェクトの main を、カートリッジ(ロム)に焼く。タイトルを聞く → 進行バー(クラフトの演出) → サーバーに頼む。終わったら、ロム作成メニューに戻る
local function burnProject(company, p, back)
    local input = lib.inputDialog(_U('カートリッジに焼く'), { { type = 'input', label = _U('タイトル(カートリッジの名前)'), required = true, min = 1, max = 40, default = p.name } })

    if input then
        -- クラフトの演出(進行バー)。RetroConfig.Burn.DurationMs = 0 なら出さない。やめたら、焼かない
        local ms = RetroConfig.Burn and RetroConfig.Burn.DurationMs or 0

        if ms > 0 and not lib.progressBar({ duration = ms, label = _U('カートリッジを焼いています…'), canCancel = true, disable = { move = true, car = true, combat = true } }) then
            return romMenu(back)
        end

        local r = call('burn', p.id, input[1])

        if r and r.ok then
            say((_U('「%s」をカートリッジに焼きました(持ち物に入っています)')):format(r.title), 'success')
        else
            fail(r)
        end
    end

    romMenu(back)
end

-- 完成したゲームを、カートリッジ(ロム)に焼く。プロジェクトを選ぶ → タイトル → 焼く。必要な材料・費用は、プロジェクトの説明に出る
function romMenu(back)
    local res = call('companies')

    if not res or not res.ok then
        return fail(res)
    end

    local opts = {}

    opts[#opts + 1] = {
        title = _U('完成したゲームを、カートリッジ(ロム)に焼きます'),
        description = _U('プロジェクトの main(コード・絵とマップ・音を合わせたもの)が、ゲームカートリッジになって持ち物に入ります。携帯機で遊べます'),
        icon = 'circle-info',
        readOnly = true,
    }

    if not burnAllowedHere() then
        opts[#opts + 1] = { title = _U('ここでは焼けません'), description = _U('カートリッジに焼けるのは、会社端末の近くだけです'), icon = 'ban', readOnly = true }
        return showMenu('retro_rom', _U('ロム作成メニュー'), opts, back or 'retro_office')
    end

    local stashes = {}
    local count = 0

    for _, c in ipairs(res.companies) do
        local info = call('company', c.id)

        if info and info.ok then
            local needs = burnNeeds(c.id)

            for _, p in ipairs(info.projects) do
                count = count + 1

                opts[#opts + 1] = {
                    title = ('%s / %s'):format(info.company.name, p.name),
                    description = ('main: %s'):format(partsLine(p)) .. needs,
                    icon = 'compact-disc',
                    onSelect = function() burnProject(info.company, p, back) end,
                }
            end

            if info.stash then stashes[#stashes + 1] = info.company end
        end
    end

    if count == 0 then
        opts[#opts + 1] = { title = _U('焼けるプロジェクトがありません'), description = _U('会社管理メニューの会社の中の「新しいプロジェクト」から作れます'), icon = 'circle-info', readOnly = true }
    end

    -- 材料を会社の倉庫から使う設定(Burn.Source = 'stash')のとき、納品の入口もここに置く
    if RetroConfig.Burn and RetroConfig.Burn.Source == 'stash' then
        for _, company in ipairs(stashes) do
            opts[#opts + 1] = {
                title = (_U('会社の倉庫(%s)')):format(company.name),
                description = _U('材料を入れておくと、カートリッジを焼くときに、ここから使われます。会社のメンバーだけが開けます'),
                icon = 'box-archive',
                onSelect = function()
                    local r = call('openStash', company.id)

                    if r and r.ok then
                        return lib.hideContext(false)        -- ox_inventory の画面が開く
                    end

                    fail(r)
                    romMenu(back)
                end,
            }
        end
    end

    showMenu('retro_rom', _U('ロム作成メニュー'), opts, back or 'retro_office')
end

-- ---- 会社端末(最初のメニュー) ----------------------------------------------------------------------------------

function officeMenu()
    local opts = {
        { title = _U('はじめかた(チュートリアル)'), description = _U('ゲームができるまでの流れと、端末の使い方'), icon = 'graduation-cap', onSelect = function() tutorial(); officeMenu() end },
        { title = _U('ロム作成メニュー'), description = _U('完成したゲーム(main)を、カートリッジ(ロム)に焼く'), icon = 'compact-disc', arrow = true, onSelect = function() romMenu('retro_office') end },
        { title = _U('会社管理メニュー'), description = _U('会社をつくる・メンバー・プロジェクト(新しく作る・コピー・履歴・削除)・会社の倉庫'), icon = 'building', arrow = true, onSelect = function() manageMenu('retro_office') end },
    }

    showMenu('retro_office', _U('会社端末'), opts)
end

-- 机の「○○端末を使う」から呼ばれる(client/main.lua)
function OpenTerminalMenu(kind)
    terminalMenu(kind)
end

-- ---- 招待を受けたとき -----------------------------------------------------------------------------------------

RegisterNetEvent('retro_console:client:invite', function(companyName, fromName)
    local answer = lib.alertDialog({
        header = _U('会社への招待'),
        content = (_U('%s さんから、ゲーム会社「%s」に招待されました。参加しますか?')):format(fromName, companyName),
        centered = true,
        cancel = true,
        labels = { confirm = _U('参加する'), cancel = _U('断る') },
    })

    if answer == 'confirm' then
        TriggerServerEvent('retro_console:server:acceptInvite')
    end
end)
