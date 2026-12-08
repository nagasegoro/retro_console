-- retro_console / server / store.lua
-- ゲーム会社・メンバー・プロジェクト・部品・履歴の保存(データベース = oxmysql)。ここだけが SQL を知っている。company.lua は、この Store の関数だけを使う。
--
-- 表(名前の頭に RetroConfig.TablePrefix が付く。既定 retro_。このリソースの表だけを作る・触る):
--   meta             設定の記録    (k, v)。k = 'schema_version' に、表の形の版を入れる(下の MIGRATIONS で、起動のたびに足りない分だけ順に進める)
--   companies        会社          (id, name 重複不可, owner = 社長の識別子)
--   members          メンバー      (id = 画面に出す番号, company_id, identifier = キャラクターの識別子(画面・NUI には出さない), name = 表示名(作成時の名前の控え),
--                                   role = 'boss' | 'member', roles = 担当 'code,gfx,sound' のうち編集できるもの)
--   projects         プロジェクト  (id, company_id, name = 表示名, file = TIC-80 での作品ファイル名(ASCII。p<id>.tic), version = 何かの部品を保存するたびに +1, updated_by)
--   project_parts    部品          (project_id, part = 'code' | 'gfx' | 'sound', data = その担当のチャンクの並び(base64), version, updated_by)
--   part_versions    部品の履歴    (project_id, part, version, data, saved_by)  … 部品ごとに直近 MaxVersions 版だけ残す
--   files            作業ファイル(フロッピーの中身)(id, owner = 作った人の識別子, kind = 'code' | 'gfx' | 'sound', name, data = その担当のチャンクの並び(base64), version,
--                     based_project / based_version = 「どのプロジェクトの main の、どの版から取り出したか」。main に反映するときの、食い違いの確認に使う)
--   roms             カートリッジの中身(完成品。2026-12-05 までは data/roms/*.b64 のファイルだった)(id = アイテムの metadata の cartId, company_id / project_id / version = どこから焼いたか,
--                     title = タイトル, project_name, author_name = 会社名の控え, burned_by = 焼いた人の識別子, credits = スタッフ(JSON), size, data = base64, disabled = 管理者が無効にした)
--   logs             記録(監査ログ)(id, created, kind, actor = 操作した人の識別子, actor_name, company_id, text)。古いものは起動時に消す(RetroConfig.Log.KeepDays)
--   terminals        作業端末(ポイント)の場所(管理者がゲーム内で置いたもの)(id, kind, x, y, z。h・is_point は、机の時代の名残で、使わない)。server/terminals.lua
--   プロジェクトの部品(project_parts)= そのプロジェクトの main。部品の履歴(part_versions)= main の履歴。
-- 「識別子」= フレームワークが決めるキャラクターごとの文字列(bridge の playerKey。Qbox / QBCore は citizenid、ESX は identifier)。
-- 部品の分け方・合成は server/cart.lua。サーバーは、それ以上、.tic の中身を解釈しない。
-- ※ oxmysql の .await は、イベントやコールバックの中(コルーチン)か、CreateThread の中で呼ぶこと。
-- ※ SQL は MariaDB と MySQL の両方で動く書き方にする(例: ADD COLUMN IF NOT EXISTS は MariaDB だけなので、information_schema で調べてから足す)。

Store = {}

local P = RetroConfig.TablePrefix or 'retro_'
local T = {
    meta = P .. 'meta',
    companies = P .. 'companies',
    members = P .. 'members',
    projects = P .. 'projects',
    parts = P .. 'project_parts',
    partVersions = P .. 'part_versions',
    files = P .. 'files',
    roms = P .. 'roms',
    logs = P .. 'logs',
    terminals = P .. 'terminals',
}

function Store.tables()
    return T
end

local function tableExists(name)
    return (MySQL.scalar.await('SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?', { name }) or 0) > 0
end

local function columnExists(tbl, col)
    return (MySQL.scalar.await('SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?', { tbl, col }) or 0) > 0
end

local function sql(text, ...)
    return MySQL.query.await(text:format(...))
end

-- ---- 表の形の版(マイグレーション)------------------------------------------------------------------------------
-- MIGRATIONS[n] = n 番目の版へ進める処理。何度実行しても壊れない書き方にする(途中で止まっても、次の起動でやり直せる)。
-- 表の形を変えるときは、既存の処理は書き換えず、末尾に足す(すでに動いているサーバーが、順に追いつけるように)。
local MIGRATIONS = {}

-- 1: 最初の形(この版までは、版の記録が無かった。すでに表がある場合は、足りない列だけ足す)
MIGRATIONS[1] = function()
    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(100) NOT NULL,
            owner VARCHAR(50) NOT NULL,
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY uq_name (name)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.companies)

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            company_id INT NOT NULL,
            citizenid VARCHAR(50) NOT NULL,
            name VARCHAR(100) NOT NULL,
            role VARCHAR(10) NOT NULL DEFAULT 'member',
            roles VARCHAR(30) NOT NULL DEFAULT 'code,gfx,sound',
            joined TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (company_id, citizenid),
            KEY idx_citizen (citizenid)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.members)

    -- もっと前の版で作った表には roles 列が無い。足す(最初は全員が全部の担当)
    if not columnExists(T.members, 'roles') then
        sql([[ALTER TABLE `%s` ADD COLUMN roles VARCHAR(30) NOT NULL DEFAULT 'code,gfx,sound']], T.members)
    end

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id INT AUTO_INCREMENT PRIMARY KEY,
            company_id INT NOT NULL,
            name VARCHAR(100) NOT NULL,
            file VARCHAR(40) NOT NULL DEFAULT '',
            data MEDIUMTEXT NOT NULL,
            version INT NOT NULL DEFAULT 1,
            updated_by VARCHAR(100) NOT NULL DEFAULT '',
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            updated TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            UNIQUE KEY uq_company_name (company_id, name)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.projects)

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            project_id INT NOT NULL,
            version INT NOT NULL,
            data MEDIUMTEXT NOT NULL,
            saved_by VARCHAR(100) NOT NULL DEFAULT '',
            saved TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (project_id, version)
        ) DEFAULT CHARSET=utf8mb4
    ]], P .. 'project_versions')

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            project_id INT NOT NULL,
            part VARCHAR(8) NOT NULL,
            data MEDIUMTEXT NOT NULL,
            version INT NOT NULL DEFAULT 1,
            updated_by VARCHAR(100) NOT NULL DEFAULT '',
            updated TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (project_id, part)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.parts)

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            project_id INT NOT NULL,
            part VARCHAR(8) NOT NULL,
            version INT NOT NULL,
            data MEDIUMTEXT NOT NULL,
            saved_by VARCHAR(100) NOT NULL DEFAULT '',
            saved TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (project_id, part, version)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.partVersions)

    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id INT AUTO_INCREMENT PRIMARY KEY,
            owner VARCHAR(50) NOT NULL,
            kind VARCHAR(8) NOT NULL,
            name VARCHAR(100) NOT NULL,
            data MEDIUMTEXT NOT NULL,
            version INT NOT NULL DEFAULT 1,
            updated_by VARCHAR(100) NOT NULL DEFAULT '',
            based_project INT NOT NULL DEFAULT 0,
            based_version INT NOT NULL DEFAULT 0,
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            updated TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            KEY idx_owner (owner)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.files)
end

-- 2: 持ち主の列を、フレームワークに依存しない名前(identifier)に。メンバーに画面用の番号(id)を付ける。識別子の長さを 64 に(ESX の identifier は 46 文字ほどある)
MIGRATIONS[2] = function()
    if columnExists(T.members, 'citizenid') then
        sql('ALTER TABLE `%s` CHANGE citizenid identifier VARCHAR(64) NOT NULL', T.members)
    end

    sql('ALTER TABLE `%s` MODIFY owner VARCHAR(64) NOT NULL', T.companies)
    sql('ALTER TABLE `%s` MODIFY owner VARCHAR(64) NOT NULL', T.files)

    if not columnExists(T.members, 'id') then
        sql('ALTER TABLE `%s` ADD COLUMN id INT NOT NULL AUTO_INCREMENT, ADD UNIQUE KEY uq_member_id (id)', T.members)
    end
end

-- 3: 使っていない旧形式(部品に分ける前の丸ごとの保存と履歴)を片づける。移していない旧形式のプロジェクトが残っていたら、止めて知らせる(データを消さないため)
MIGRATIONS[3] = function()
    if columnExists(T.projects, 'data') then
        local left = MySQL.scalar.await(([[
            SELECT COUNT(*) FROM `%s` p WHERE p.data <> '' AND NOT EXISTS (SELECT 1 FROM `%s` x WHERE x.project_id = p.id)
        ]]):format(T.projects, T.parts)) or 0

        if left > 0 then
            error((_U('部品に分ける前の形式のプロジェクトが %d 本残っています。retro_console の古い版(2026-12-05 の a5b9c14)で一度起動して、部品に移してから更新してください')):format(left))
        end

        sql('ALTER TABLE `%s` DROP COLUMN data', T.projects)
    end

    if tableExists(P .. 'project_versions') then
        sql('DROP TABLE `%s`', P .. 'project_versions')
    end
end

-- 4: カートリッジの中身(ROM)をデータベースに(それまでは、リソースの data/roms/ のファイル)。ファイルからの取り込みは、server/main.lua の起動時(一度だけ)
MIGRATIONS[4] = function()
    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id VARCHAR(40) NOT NULL PRIMARY KEY,
            company_id INT NOT NULL DEFAULT 0,
            project_id INT NOT NULL DEFAULT 0,
            version INT NOT NULL DEFAULT 0,
            title VARCHAR(100) NOT NULL,
            project_name VARCHAR(100) NOT NULL DEFAULT '',
            author_name VARCHAR(100) NOT NULL DEFAULT '',
            burned_by VARCHAR(64) NOT NULL DEFAULT '',
            credits TEXT NOT NULL,
            size INT NOT NULL DEFAULT 0,
            data MEDIUMTEXT NOT NULL,
            disabled TINYINT(1) NOT NULL DEFAULT 0,
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            KEY idx_company (company_id)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.roms)
end

-- 5: 記録(監査ログ)
MIGRATIONS[5] = function()
    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            kind VARCHAR(24) NOT NULL,
            actor VARCHAR(64) NOT NULL DEFAULT '',
            actor_name VARCHAR(100) NOT NULL DEFAULT '',
            company_id INT NOT NULL DEFAULT 0,
            text VARCHAR(300) NOT NULL,
            KEY idx_created (created)
        ) DEFAULT CHARSET=utf8mb4
    ]], T.logs)
end

-- 6: 作業端末(机)を置いた場所(管理者がゲーム内のコマンドで置く)
MIGRATIONS[6] = function()
    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            id INT AUTO_INCREMENT PRIMARY KEY,
            kind VARCHAR(8) NOT NULL,
            x DOUBLE NOT NULL,
            y DOUBLE NOT NULL,
            z DOUBLE NOT NULL DEFAULT 0,
            h DOUBLE NOT NULL DEFAULT 0,
            created TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET=utf8mb4
    ]], T.terminals)
end

-- 7: 作業端末の「ポイント」(机などはハウジング・MLO が用意する。机の物を出さず、指定した位置に ALT のメニューだけを置く)。is_point = 1
MIGRATIONS[7] = function()
    if not columnExists(T.terminals, 'is_point') then
        sql('ALTER TABLE `%s` ADD COLUMN is_point TINYINT NOT NULL DEFAULT 0', T.terminals)
    end
end

-- 8: 作業端末は「ポイント」だけになった(机と小道具を出す仕組みは、やめた)。机として置いてあった行は、ポイントに変える。
--    高さ z は、置いた人の足元だった(机は地面に置かれた)ので、机の天板のあたり(1m 上)にして、ALT のメニューが、机を見ると出るようにする。
MIGRATIONS[8] = function()
    sql('UPDATE `%s` SET is_point = 1, z = z + 1.0 WHERE is_point = 0', T.terminals)
end

Store.schemaVersion = #MIGRATIONS         -- このコードが期待する表の形の版

-- 表を用意する(起動のたびに呼ぶ)。足りない版だけ順に進める。limit = ここまでで止める(試験用)。失敗したら error(原因つき)
function Store.init(limit)
    sql([[
        CREATE TABLE IF NOT EXISTS `%s` (
            k VARCHAR(40) NOT NULL PRIMARY KEY,
            v VARCHAR(100) NOT NULL
        ) DEFAULT CHARSET=utf8mb4
    ]], T.meta)

    local current = tonumber(MySQL.scalar.await(('SELECT v FROM `%s` WHERE k = ?'):format(T.meta), { 'schema_version' })) or 0

    for n = current + 1, limit or #MIGRATIONS do
        local ok, err = pcall(MIGRATIONS[n])

        if not ok then
            error((_U('表の形の更新(版 %d)に失敗しました: %s')):format(n, tostring(err)), 0)
        end

        MySQL.query.await(('INSERT INTO `%s` (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)'):format(T.meta), { 'schema_version', tostring(n) })
        current = n
    end

    return current
end

-- ---- 会社 ---------------------------------------------------------------------------------------------------

function Store.company(id)
    return MySQL.single.await(('SELECT id, name, owner FROM `%s` WHERE id = ?'):format(T.companies), { id })
end

-- 全部の会社(倉庫の登録に使う)
function Store.companyList()
    return MySQL.query.await(('SELECT id, name FROM `%s` ORDER BY id'):format(T.companies)) or {}
end

function Store.companyByName(name)
    return MySQL.single.await(('SELECT id, name, owner FROM `%s` WHERE name = ?'):format(T.companies), { name })
end

-- この人(識別子)が入っている会社(役割つき)
function Store.companiesOf(identifier)
    return MySQL.query.await(([[
        SELECT c.id, c.name, m.role FROM `%s` m JOIN `%s` c ON c.id = m.company_id
        WHERE m.identifier = ? ORDER BY c.id
    ]]):format(T.members, T.companies), { identifier }) or {}
end

function Store.countOwned(identifier)
    return MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE owner = ?'):format(T.companies), { identifier }) or 0
end

-- 会社を作り、社長を登録する。作れたら id、名前が重複していたら nil
function Store.createCompany(name, identifier, playerName)
    if Store.companyByName(name) then
        return nil
    end

    local ok, id = pcall(MySQL.insert.await, ('INSERT INTO `%s` (name, owner) VALUES (?, ?)'):format(T.companies), { name, identifier })

    if not ok or not id then
        return nil           -- 同時に同じ名前で作られた(UNIQUE 違反)
    end

    MySQL.insert.await(('INSERT INTO `%s` (company_id, identifier, name, role) VALUES (?, ?, ?, ?)'):format(T.members), { id, identifier, playerName, 'boss' })
    return id
end

function Store.deleteCompany(id)
    MySQL.update.await(('DELETE v FROM `%s` v JOIN `%s` p ON p.id = v.project_id WHERE p.company_id = ?'):format(T.partVersions, T.projects), { id })
    MySQL.update.await(('DELETE v FROM `%s` v JOIN `%s` p ON p.id = v.project_id WHERE p.company_id = ?'):format(T.parts, T.projects), { id })
    MySQL.update.await(('DELETE FROM `%s` WHERE company_id = ?'):format(T.projects), { id })
    MySQL.update.await(('DELETE FROM `%s` WHERE company_id = ?'):format(T.members), { id })
    MySQL.update.await(('DELETE FROM `%s` WHERE id = ?'):format(T.companies), { id })
end

-- ---- メンバー -----------------------------------------------------------------------------------------------
-- identifier(識別子)は、サーバーの中だけで使う。画面(クライアント)には、メンバーの番号(id)だけを渡す。

function Store.members(companyId)
    return MySQL.query.await(('SELECT id, identifier, name, role, roles FROM `%s` WHERE company_id = ? ORDER BY role = \'boss\' DESC, joined, id'):format(T.members), { companyId }) or {}
end

function Store.member(companyId, identifier)
    return MySQL.single.await(('SELECT id, identifier, name, role, roles FROM `%s` WHERE company_id = ? AND identifier = ?'):format(T.members), { companyId, identifier })
end

-- メンバーの番号(id)から。その会社のメンバーでなければ nil
function Store.memberById(companyId, memberId)
    return MySQL.single.await(('SELECT id, identifier, name, role, roles FROM `%s` WHERE company_id = ? AND id = ?'):format(T.members), { companyId, memberId })
end

function Store.addMember(companyId, identifier, name)
    MySQL.insert.await(('INSERT INTO `%s` (company_id, identifier, name, role, roles) VALUES (?, ?, ?, ?, ?)'):format(T.members), { companyId, identifier, name, 'member', 'code,gfx,sound' })
end

function Store.removeMember(companyId, identifier)
    MySQL.update.await(('DELETE FROM `%s` WHERE company_id = ? AND identifier = ?'):format(T.members), { companyId, identifier })
end

function Store.setMemberName(companyId, identifier, name)
    MySQL.update.await(('UPDATE `%s` SET name = ? WHERE company_id = ? AND identifier = ?'):format(T.members), { name, companyId, identifier })
end

-- 担当(編集できる部品)を決める。roles は 'code,gfx' のような文字列
function Store.setRoles(companyId, identifier, roles)
    MySQL.update.await(('UPDATE `%s` SET roles = ? WHERE company_id = ? AND identifier = ?'):format(T.members), { roles, companyId, identifier })
end

-- ---- プロジェクト ---------------------------------------------------------------------------------------------

-- 一覧(部品の中身は含めない)
function Store.projects(companyId)
    return MySQL.query.await(([[
        SELECT id, name, file, version, updated_by, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE company_id = ? ORDER BY name
    ]]):format(T.projects), { companyId }) or {}
end

-- 1つ(部品の中身は含めない。Store.parts で取る)
function Store.project(id)
    return MySQL.single.await(([[
        SELECT id, company_id, name, file, version, updated_by, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE id = ?
    ]]):format(T.projects), { id })
end

function Store.projectByName(companyId, name)
    return MySQL.single.await(('SELECT id FROM `%s` WHERE company_id = ? AND name = ?'):format(T.projects), { companyId, name })
end

function Store.countProjects(companyId)
    return MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE company_id = ?'):format(T.projects), { companyId }) or 0
end

-- 部品(担当ごとの作品)。{ code = { data, version, updated_by, updated }, gfx = ..., sound = ... }(無い担当は、キーごと無い)
function Store.parts(projectId)
    local rows = MySQL.query.await(([[
        SELECT part, data, version, updated_by, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE project_id = ?
    ]]):format(T.parts), { projectId }) or {}
    local out = {}

    for _, r in ipairs(rows) do
        out[r.part] = r
    end

    return out
end

-- 部品の一覧(中身なし。版と、保存した人だけ)
function Store.partInfo(projectId)
    local rows = MySQL.query.await(([[
        SELECT part, version, updated_by, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE project_id = ?
    ]]):format(T.parts), { projectId }) or {}
    local out = {}

    for _, r in ipairs(rows) do
        out[r.part] = r
    end

    return out
end

-- 複数のプロジェクトの、部品の一覧(中身なし)を 1 回の問い合わせで。{ [project_id] = { [part] = 行 } }
function Store.partInfoMany(ids)
    local out = {}

    if #ids == 0 then
        return out
    end

    local marks = {}

    for i = 1, #ids do
        marks[i] = '?'
    end

    local rows = MySQL.query.await(([[
        SELECT project_id, part, version, updated_by, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE project_id IN (%s)
    ]]):format(T.parts, table.concat(marks, ',')), ids) or {}

    for _, r in ipairs(rows) do
        out[r.project_id] = out[r.project_id] or {}
        out[r.project_id][r.part] = r
    end

    return out
end

-- 作る。parts = { code, gfx, sound }(base64)。全部の部品を、版 1 で登録する。作品ファイル名 file は、ASCII の p<id>.tic(id が決まってから書く)
function Store.createProject(companyId, name, parts, by)
    local ok, id = pcall(MySQL.insert.await, ('INSERT INTO `%s` (company_id, name, version, updated_by) VALUES (?, ?, 1, ?)'):format(T.projects), { companyId, name, by })

    if not ok or not id then
        return nil           -- 同じ名前がすでにある
    end

    MySQL.update.await(('UPDATE `%s` SET file = ? WHERE id = ?'):format(T.projects), { ('p%d.tic'):format(id), id })

    for _, part in ipairs({ 'code', 'gfx', 'sound' }) do
        MySQL.insert.await(('INSERT INTO `%s` (project_id, part, data, version, updated_by) VALUES (?, ?, ?, 1, ?)'):format(T.parts), { id, part, parts[part] or '', by })
        MySQL.insert.await(('INSERT INTO `%s` (project_id, part, version, data, saved_by) VALUES (?, ?, 1, ?, ?)'):format(T.partVersions), { id, part, parts[part] or '', by })
    end

    return id
end

-- 部品を 1 つ保存する(その部品の版を 1 つ進め、プロジェクト全体の版も進める)。keep = 残す履歴の数。新しい部品の版を返す
function Store.savePart(projectId, part, data, by, keep)
    MySQL.update.await(('UPDATE `%s` SET data = ?, version = version + 1, updated_by = ? WHERE project_id = ? AND part = ?'):format(T.parts), { data, by, projectId, part })
    local version = MySQL.scalar.await(('SELECT version FROM `%s` WHERE project_id = ? AND part = ?'):format(T.parts), { projectId, part })

    MySQL.insert.await(('INSERT INTO `%s` (project_id, part, version, data, saved_by) VALUES (?, ?, ?, ?, ?)'):format(T.partVersions), { projectId, part, version, data, by })
    MySQL.update.await(('DELETE FROM `%s` WHERE project_id = ? AND part = ? AND version <= ?'):format(T.partVersions), { projectId, part, version - keep })
    MySQL.update.await(('UPDATE `%s` SET version = version + 1, updated_by = ? WHERE id = ?'):format(T.projects), { by, projectId })
    return version
end

function Store.deleteProject(id)
    MySQL.update.await(('DELETE FROM `%s` WHERE project_id = ?'):format(T.partVersions), { id })
    MySQL.update.await(('DELETE FROM `%s` WHERE project_id = ?'):format(T.parts), { id })
    MySQL.update.await(('DELETE FROM `%s` WHERE id = ?'):format(T.projects), { id })
end

-- ---- 履歴(部品ごと) ---------------------------------------------------------------------------------------

function Store.partVersions(projectId, part)
    return MySQL.query.await(([[
        SELECT version, saved_by, UNIX_TIMESTAMP(saved) AS saved, CHAR_LENGTH(data) AS size
        FROM `%s` WHERE project_id = ? AND part = ? ORDER BY version DESC
    ]]):format(T.partVersions), { projectId, part }) or {}
end

function Store.partVersion(projectId, part, version)
    return MySQL.single.await(('SELECT version, data, saved_by FROM `%s` WHERE project_id = ? AND part = ? AND version = ?'):format(T.partVersions), { projectId, part, version })
end

-- 作品に関わった人の名前(残っている履歴の「保存した人」)
function Store.credits(projectId)
    local rows = MySQL.query.await(('SELECT DISTINCT saved_by FROM `%s` WHERE project_id = ? AND saved_by <> \'\''):format(T.partVersions), { projectId }) or {}
    local out = {}

    for _, r in ipairs(rows) do
        out[#out + 1] = r.saved_by
    end

    return out
end

-- ---- 作業ファイル(フロッピーの中身) -----------------------------------------------------------------------------

-- 作る。basedProject / basedVersion = main から取り出したときの、プロジェクトと部品の版(新規は 0)
function Store.createFile(owner, kind, name, data, by, basedProject, basedVersion)
    return MySQL.insert.await(('INSERT INTO `%s` (owner, kind, name, data, version, updated_by, based_project, based_version) VALUES (?, ?, ?, ?, 1, ?, ?, ?)'):format(T.files),
        { owner, kind, name, data, by, basedProject or 0, basedVersion or 0 })
end

-- 1 つ(中身つき)
function Store.file(id)
    return MySQL.single.await(([[
        SELECT id, owner, kind, name, data, version, updated_by, based_project, based_version, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE id = ?
    ]]):format(T.files), { id })
end

-- まとめて(中身なし)。ids = ファイルの番号の配列。{ [id] = 行 }
function Store.fileInfo(ids)
    local out = {}

    if #ids == 0 then
        return out
    end

    local marks = {}

    for i = 1, #ids do
        marks[i] = '?'
    end

    local rows = MySQL.query.await(([[
        SELECT id, kind, name, version, updated_by, based_project, based_version, UNIX_TIMESTAMP(updated) AS updated
        FROM `%s` WHERE id IN (%s)
    ]]):format(T.files, table.concat(marks, ',')), ids) or {}

    for _, r in ipairs(rows) do
        out[r.id] = r
    end

    return out
end

function Store.saveFile(id, data, by)
    MySQL.update.await(('UPDATE `%s` SET data = ?, version = version + 1, updated_by = ? WHERE id = ?'):format(T.files), { data, by, id })
end

-- main に反映した(または取り出した)ので、「どの版から」を更新する
function Store.setBased(id, projectId, version)
    MySQL.update.await(('UPDATE `%s` SET based_project = ?, based_version = ? WHERE id = ?'):format(T.files), { projectId, version, id })
end

function Store.renameFile(id, name)
    MySQL.update.await(('UPDATE `%s` SET name = ? WHERE id = ?'):format(T.files), { name, id })
end

function Store.deleteFile(id)
    MySQL.update.await(('DELETE FROM `%s` WHERE id = ?'):format(T.files), { id })
end

function Store.countFiles(owner)
    return MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE owner = ?'):format(T.files), { owner }) or 0
end

-- プロジェクトのコピー(main の 3 つの部品を、新しいプロジェクトの版 1 として。履歴はコピーしない)。作れたら id、同じ名前があれば nil
function Store.copyProject(srcId, companyId, newName, by)
    local parts = Store.parts(srcId)
    local data = {}

    for _, part in ipairs({ 'code', 'gfx', 'sound' }) do
        data[part] = parts[part] and parts[part].data or ''
    end

    return Store.createProject(companyId, newName, data, by)
end

-- ---- 設定の記録(meta) ---------------------------------------------------------------------------------------

function Store.getMeta(key)
    return MySQL.scalar.await(('SELECT v FROM `%s` WHERE k = ?'):format(T.meta), { key })
end

function Store.setMeta(key, value)
    MySQL.query.await(('INSERT INTO `%s` (k, v) VALUES (?, ?) ON DUPLICATE KEY UPDATE v = VALUES(v)'):format(T.meta), { key, tostring(value) })
end

-- ---- カートリッジ(ROM) -------------------------------------------------------------------------------------------

-- 登録する。rom = { id, companyId, projectId, version, title, projectName, authorName, burnedBy, credits(配列), data }。登録できたら true
function Store.insertRom(rom)
    local ok = pcall(MySQL.insert.await, ('INSERT INTO `%s` (id, company_id, project_id, version, title, project_name, author_name, burned_by, credits, size, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'):format(T.roms),
        { rom.id, rom.companyId or 0, rom.projectId or 0, rom.version or 0, rom.title, rom.projectName or '', rom.authorName or '', rom.burnedBy or '', json.encode(rom.credits or {}), #rom.data, rom.data })
    return ok
end

-- 1 本(中身つき)。無ければ nil
function Store.rom(id)
    local r = MySQL.single.await(([[
        SELECT id, company_id, project_id, version, title, project_name, author_name, credits, size, data, disabled FROM `%s` WHERE id = ?
    ]]):format(T.roms), { id })

    if r then
        r.disabled = r.disabled == 1 or r.disabled == true or r.disabled == '1'
    end

    return r
end

-- まとめて(中身なし)。ids = cartId の配列。{ [id] = 行 }
function Store.romInfo(ids)
    local out = {}

    if #ids == 0 then
        return out
    end

    local marks = {}

    for i = 1, #ids do
        marks[i] = '?'
    end

    local rows = MySQL.query.await(([[
        SELECT id, company_id, title, author_name, disabled FROM `%s` WHERE id IN (%s)
    ]]):format(T.roms, table.concat(marks, ',')), ids) or {}

    for _, r in ipairs(rows) do
        r.disabled = r.disabled == 1 or r.disabled == true or r.disabled == '1'
        out[r.id] = r
    end

    return out
end

function Store.countRoms(companyId)
    return MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE company_id = ?'):format(T.roms), { companyId }) or 0
end

function Store.deleteRom(id)
    return MySQL.update.await(('DELETE FROM `%s` WHERE id = ?'):format(T.roms), { id })
end

-- 無効にする / 戻す(管理者)。更新した行数を返す
function Store.setRomDisabled(id, disabled)
    return MySQL.update.await(('UPDATE `%s` SET disabled = ? WHERE id = ?'):format(T.roms), { disabled and 1 or 0, id })
end

-- 一覧(管理者用。中身なし。新しい順)
function Store.listRoms(limit, offset)
    local rows = MySQL.query.await(([[
        SELECT id, company_id, title, project_name, author_name, size, disabled, UNIX_TIMESTAMP(created) AS created FROM `%s` ORDER BY created DESC, id LIMIT ? OFFSET ?
    ]]):format(T.roms), { limit or 20, offset or 0 }) or {}

    for _, r in ipairs(rows) do
        r.disabled = r.disabled == 1 or r.disabled == true or r.disabled == '1'
    end

    return rows
end

-- ---- 記録(監査ログ)と、管理者向けの一覧 ------------------------------------------------------------------------------

function Store.insertLog(kind, actor, actorName, companyId, text)
    return MySQL.insert.await(('INSERT INTO `%s` (kind, actor, actor_name, company_id, text) VALUES (?, ?, ?, ?, ?)'):format(T.logs), { kind, actor, actorName, companyId, text })
end

-- 新しい順に limit 件
function Store.logs(limit)
    return MySQL.query.await(('SELECT UNIX_TIMESTAMP(created) AS created, kind, actor_name, company_id, text FROM `%s` ORDER BY id DESC LIMIT ?'):format(T.logs), { limit or 10 }) or {}
end

function Store.purgeLogs(days)
    return MySQL.update.await(('DELETE FROM `%s` WHERE created < (NOW() - INTERVAL ? DAY)'):format(T.logs), { days })
end

-- 会社の一覧(管理者用。50 社まで)
function Store.listCompanies()
    return MySQL.query.await(([[
        SELECT c.id, c.name,
            (SELECT m.name FROM `%s` m WHERE m.company_id = c.id AND m.role = 'boss' LIMIT 1) AS boss,
            (SELECT COUNT(*) FROM `%s` m WHERE m.company_id = c.id) AS members,
            (SELECT COUNT(*) FROM `%s` p WHERE p.company_id = c.id) AS projects,
            (SELECT COUNT(*) FROM `%s` r WHERE r.company_id = c.id) AS roms
        FROM `%s` c ORDER BY c.id LIMIT 50
    ]]):format(T.members, T.members, T.projects, T.roms, T.companies)) or {}
end

-- ---- 作業端末の場所 ------------------------------------------------------------------------------------------------

function Store.terminals()
    local rows = MySQL.query.await(('SELECT id, kind, x, y, z FROM `%s` ORDER BY id'):format(T.terminals)) or {}
    local out = {}

    for _, r in ipairs(rows) do
        out[#out + 1] = { id = r.id, kind = r.kind, x = r.x, y = r.y, z = r.z }
    end

    return out
end

function Store.addTerminal(kind, x, y, z)
    return MySQL.insert.await(('INSERT INTO `%s` (kind, x, y, z, is_point) VALUES (?, ?, ?, ?, 1)'):format(T.terminals), { kind, x, y, z })
end

function Store.removeTerminal(id)
    return MySQL.update.await(('DELETE FROM `%s` WHERE id = ?'):format(T.terminals), { id })
end

function Store.clearTerminals()
    return MySQL.update.await(('DELETE FROM `%s`'):format(T.terminals))
end

function Store.deleteMeta(key)
    return MySQL.update.await(('DELETE FROM `%s` WHERE k = ?'):format(T.meta), { key })
end
