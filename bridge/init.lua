-- retro_console / bridge / init.lua
-- フレームワーク(キャラクター・職業)と、持ち物(インベントリ)に依存する部分は、bridge/ に集める。
-- ほかのファイルは、ここの Bridge.*(bridge/select.lua が作る共通の入口)だけを通して、フレームワークに触れる。
--
--   bridge/framework_<名前>.lua   Bridge.frameworks.<名前> = { resource, playerKey(src), playerName(src), job(src) }
--   bridge/inventory_<名前>.lua   Bridge.inventories.<名前> = { resource, itemCount, itemSlots, giveItem, onItemUse }
--   bridge/select.lua             RetroConfig.Framework / RetroConfig.Inventory(既定 'auto')に従って、起動しているものを選ぶ
--
-- 新しいフレームワーク・インベントリに対応するには、framework_<名前>.lua / inventory_<名前>.lua を足し、
-- fxmanifest.lua の server_scripts に加え、select.lua の FRAMEWORK_ORDER / INVENTORY_ORDER に名前を足す。

Bridge = { frameworks = {}, inventories = {} }
