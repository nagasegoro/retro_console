-- retro_console / server / log.lua
-- 記録(監査ログ)。会社・プロジェクト・main への反映・カートリッジを焼く・管理者の操作を、残す。
--   RetroConfig.Log.Console  … サーバーのコンソールに出す
--   RetroConfig.Log.Database … logs 表に残す(KeepDays 日より古いものは、起動時に消す)
--   Webhook(Discord)         … URL は秘密なので、config.lua(クライアントにも配られる)には書かない。server.cfg に  set retro_console_webhook "https://discord.com/api/webhooks/..."  と書く。
--                               送るのは、RetroConfig.Log.WebhookKinds に書いた種類だけ。メンションは無効。識別子(license など)は送らない。
-- 記録の文には、キャラクターの名前と会社名だけを使う(識別子は、DB の actor 列にだけ入る)。

Log = {}

-- kind = 'company' | 'project' | 'push' | 'burn' | 'admin'。src = 操作した人(サーバーID。無ければ nil = システム・コンソール)。text = 短い説明。companyId = 関係する会社(省略可)
function Log.write(kind, src, text, companyId)
    local cfg = RetroConfig.Log or {}
    local actor, name = '', 'console'

    if type(src) == 'number' and src > 0 then
        actor = Bridge.playerKey(src) or ''
        name = Bridge.playerName(src)
    end

    text = tostring(text):sub(1, 300)

    if cfg.Console then
        print(('[retro_console] [%s] %s: %s'):format(kind, name, text))
    end

    -- ox_lib の標準のロガー(server.cfg の ox:logger などで、Datadog / Loki / Fivemanage に送れる。設定が無ければ何もしない)
    if cfg.OxLogger ~= false and lib and lib.logger then
        pcall(lib.logger, type(src) == 'number' and src > 0 and src or -1, 'retro_console:' .. kind, text)
    end

    if cfg.Database and Company.ready then
        CreateThread(function()
            pcall(Store.insertLog, kind, actor, name, companyId or 0, text)
        end)
    end

    local url = GetConvar('retro_console_webhook', '')

    if url ~= '' and cfg.WebhookKinds and cfg.WebhookKinds[kind] then
        PerformHttpRequest(url, function() end, 'POST', json.encode({
            username = RetroConfig.Title or 'retro_console',
            allowed_mentions = { parse = {} },                  -- @everyone などを、通知にしない
            embeds = { { title = kind, description = ('%s: %s'):format(name, text):sub(1, 1000) } },
        }), { ['Content-Type'] = 'application/json' })
    end
end

-- 古い記録を消す(起動時)
function Log.purge()
    local days = tonumber((RetroConfig.Log or {}).KeepDays) or 0

    if days > 0 then
        pcall(Store.purgeLogs, days)
    end
end
