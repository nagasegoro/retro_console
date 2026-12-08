-- retro_console / locales / init.lua  (client と server の両方から読まれる)
-- 画面・通知・コマンドの文を、使う言語にする。
--   RetroConfig.Locale = 'auto'(既定)= ox_lib と同じ設定に従う(server.cfg の  setr ox:locale "ja"  など。Qbox / ox_lib のサーバーで、共通の言語の設定)/ 'ja' / 'en' = 固定。
--   _U('日本語の原文') → その言語の訳(RetroLocale[言語][原文])。言語が 'ja' のときは、原文のまま。訳の無い言語(例: fr)は、英語にする。
-- つまり、日本語が原文(基準)で、locales/en.lua が「原文 → 英語」の対応表。別の言語を足す方法は、locales/en.lua の冒頭を参照。

RetroLocale = RetroLocale or {}

-- いま使う言語のコード('ja' か、RetroLocale にある言語。無ければ 'en')
function RetroLocaleCode()
    local want = RetroConfig.Locale

    if want == nil or want == 'auto' then
        want = GetConvar('ox:locale', 'en')
    end

    if want == 'ja' or RetroLocale[want] then
        return want
    end

    return 'en'
end

function _U(text)
    local t = RetroLocale[RetroLocaleCode()]
    return t and t[text] or text
end
