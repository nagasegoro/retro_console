-- retro_console: 材料のお店の例(ox_inventory/data/shops.lua の、テーブルの中に追加する)。座標・値段は、自分のマップ・経済に合わせて変える。
-- Example supplier shop for the cartridge material (add inside the table in ox_inventory/data/shops.lua). Change the coordinates and the price to fit your map and economy.
-- 形(blip・inventory・locations・targets)は、導入済みの ox_inventory の data/shops.lua の既存の店と同じ。 / The format matches the existing shops in ox_inventory's data/shops.lua.

	RetroSupply = {
		name = 'Retro Parts Supplier',
		blip = {
			id = 59, colour = 3, scale = 0.8
		}, inventory = {
			{ name = 'retro_blank_cartridge', price = 200 },
		}, locations = {
			vec3(195.0, -930.0, 30.7),                -- ★ 仮の座標(標準マップのレギオンスクエア付近。未確認)。自分の MLO・店の位置に変える
		}, targets = {
			{ loc = vec3(195.0, -930.0, 30.7), length = 0.7, width = 0.5, heading = 0.0, minZ = 29.7, maxZ = 31.7, distance = 1.5 },
		}
	},
