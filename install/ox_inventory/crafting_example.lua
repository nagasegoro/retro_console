-- retro_console: 材料のクラフト台の例(ox_inventory/data/crafting.lua の、テーブルの中に追加する)。材料(ingredients)・場所は、自分のサーバーに合わせて変える。
-- Example crafting bench that makes the cartridge material (add inside the table in ox_inventory's data/crafting.lua). Change the ingredients and the location.
-- 形(items / points / zones / blip)は、導入済みの ox_inventory の data/crafting.lua の既存の台と同じ。 / The format matches the existing bench in ox_inventory's data/crafting.lua.

	{
		name = 'retro_parts_bench',
		items = {
			{
				name = 'retro_blank_cartridge',
				ingredients = {
					scrapmetal = 3,                    -- ★ 例。自分のサーバーにあるアイテムに変える
				},
				duration = 5000,
				count = 1,
			},
			{
				name = 'retro_blank_floppy',
				ingredients = {
					scrapmetal = 2,                    -- ★ 例
				},
				duration = 3000,
				count = 1,
			},
		},
		points = {
			vec3(190.0, -930.0, 30.7),                 -- ★ 仮の座標(未確認)
		},
		zones = {
			{
				coords = vec3(190.0, -930.0, 30.7),
				size = vec3(1.5, 1.0, 0.5),
				distance = 1.5,
				rotation = 0.0,
			},
		},
		blip = { id = 566, colour = 31, scale = 0.8 },
	},
