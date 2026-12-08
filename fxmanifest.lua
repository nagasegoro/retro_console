fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'retro_console'
author 'N.GORO & Claude'
description 'Retro handheld console powered by TIC-80 (MIT): game companies make games at role-specific work terminals, burn them to cartridges (items) and play on a handheld. / TIC-80 を NUI で動かすレトロ携帯機と、ゲーム会社の共同開発'
version '0.6.0'
license 'MIT'

-- 先に起動しておくもの(server.cfg の ensure の順は README を参照)。フレームワーク(qbx_core など)と ox_target は、必須ではない(bridge/ が自動で選ぶ。ox_target が無ければ E キー)。
dependencies {
    '/onesync',           -- 作業端末の距離の確認に、サーバー側でプレイヤーの座標を使う
    'oxmysql',            -- 会社・プロジェクト・カートリッジの保存(データベース)
    'ox_lib',
    'ox_inventory',       -- 携帯機・カートリッジ・フロッピーのアイテム
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/retro.css',
    'web/retro.js',
    'web/tic80.js',       -- TIC-80 v1.4.1 (MIT) の改造版: Lua 専用・エディタ付き・カナ対応。開発端末も携帯機も、これ 1 組(約 1.6 MB)。作り方は tools/tic80/README.md
    'web/tic80lua.wasm',
    'web/TIC-80_LICENSE.txt',
}

-- 手に持つ携帯機の小道具(自作。stream/ に .ydr .ytd .ytyp。作り方: tools/prop/build_prop.py)。ytyp = モデルの登録(これが無いと CreateObject が見つけられない)
data_file 'DLC_ITYP_REQUEST' 'stream/retro_handheld_prop.ytyp'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'locales/init.lua',       -- _U()(画面・通知の言語。RetroConfig.Locale)
    'locales/en.lua',         -- 英語(別の言語を足すときは、ここに加える)
}

client_scripts {
    'client/main.lua',
    'client/company_ui.lua',      -- 机の開発端末のメニュー(会社・プロジェクト・メンバー・履歴)
}

-- bridge/ は、キャラクター・職業・持ち物など「サーバー(フレームワーク・インベントリ)ごとに違う部分」。起動しているものを自動で選ぶ(bridge/select.lua)。
-- 別のフレームワークに対応するときは、framework_<名前>.lua を足して、ここと select.lua に加える。
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/util.lua',
    'bridge/init.lua',
    'bridge/framework_qbox.lua',
    'bridge/framework_qbcore.lua',        -- 実験的(未検証)
    'bridge/framework_esx.lua',           -- 実験的(未検証)
    'bridge/framework_standalone.lua',
    'bridge/inventory_ox_inventory.lua',
    'bridge/select.lua',
    'server/log.lua',             -- 記録(監査ログ・Webhook)
    'server/access.lua',          -- 作る側を使える人の条件(会社のメンバー + 職業)
    'server/cart.lua',            -- .tic を担当ごとの部品に分ける・合成する(base64・チャンク)
    'server/templates.lua',       -- テンプレート(ベースゲーム)の一覧。templates/*.tic を読む
    'server/store.lua',           -- データベース(会社・メンバー・プロジェクト・履歴)
    'server/terminals.lua',       -- 作業端末(机)の場所(config の初期値 + 管理者がゲーム内で置いたもの)
    'server/business.lua',        -- 会社の倉庫・材料と費用(お店のような扱い)
    'server/company.lua',         -- 会社・プロジェクト・フロッピー・作業端末・作品の保存
    'server/main.lua',            -- カートリッジ(ROM)・携帯機
    'server/admin.lua',           -- 管理者のコマンド・exports
}
