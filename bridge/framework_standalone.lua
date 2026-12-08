-- retro_console / bridge / framework_standalone.lua
-- フレームワークが無いサーバー用(職業が無い)。人は、ゲームの license(サーバーの外には出さない)で区別する。
-- 職業が無いので、「使える人」は RetroConfig.Access の Ace(既定 retro_console.use)を持つ人か、Mode = 'company'(会社のメンバーなら誰でも)で決める。
-- server.cfg の例:  add_ace group.gamedev retro_console.use allow  /  add_principal identifier.license:xxxx group.gamedev

Bridge.frameworks.standalone = {
    resource = nil,           -- 何も要らない(いつも使える)

    playerKey = function(src)
        return GetPlayerIdentifierByType(src, 'license')
    end,

    playerName = function(src)
        return GetPlayerName(src)
    end,

    job = function()
        return nil
    end,
}
