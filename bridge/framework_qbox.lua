-- retro_console / bridge / framework_qbox.lua
-- Qbox(qbx_core)。exports.qbx_core:GetPlayer(src).PlayerData の形は、導入済みの qbx_core のソース(server/player.lua)で確認した:
--   citizenid / charinfo.firstname, lastname / job = { name, label, onduty, isboss, grade = { name, level } }

local function getPlayer(src)
    local ok, player = pcall(function() return exports.qbx_core:GetPlayer(src) end)
    return ok and player and player.PlayerData or nil
end

Bridge.frameworks.qbox = {
    resource = 'qbx_core',

    -- キャラクターを表す文字列(キャラクターを選んでいなければ nil)
    playerKey = function(src)
        local data = getPlayer(src)
        return data and data.citizenid
    end,

    -- 表示名(キャラクターの名前)
    playerName = function(src)
        local info = getPlayer(src)
        info = info and info.charinfo

        if info and info.firstname then
            return ('%s %s'):format(info.firstname, info.lastname or '')
        end

        return GetPlayerName(src)
    end,

    -- お金(現金)。導入済みの qbx_core の exports(server/player.lua)で確認: GetMoney(src, 'cash') / RemoveMoney(src, 'cash', amount, reason)(成功で true)/ AddMoney(...)
    getMoney = function(src)
        local ok, n = pcall(function() return exports.qbx_core:GetMoney(src, 'cash') end)
        return ok and tonumber(n) or 0
    end,

    removeMoney = function(src, amount, reason)
        local ok, done = pcall(function() return exports.qbx_core:RemoveMoney(src, 'cash', amount, reason) end)
        return ok and done == true
    end,

    addMoney = function(src, amount, reason)
        local ok, done = pcall(function() return exports.qbx_core:AddMoney(src, 'cash', amount, reason) end)
        return ok and done == true
    end,

    -- 職業 { name, grade }(グレードは数字)。無ければ nil
    job = function(src)
        local data = getPlayer(src)
        local job = data and data.job

        if not job or not job.name then
            return nil
        end

        return { name = job.name, grade = tonumber(job.grade and job.grade.level) or 0 }
    end,
}
