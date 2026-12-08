-- retro_console: ox_inventory のアイテム定義(English labels. 日本語版は items.ja.lua)
-- ox_inventory/data/items.lua の、最後の `}` の前に貼り付けてください。 / Paste these inside the table in ox_inventory/data/items.lua (before the final `}`).
-- 画像: retro_console/assets/icons/*.png を ox_inventory/web/images/ にコピー。 / Images: copy retro_console/assets/icons/*.png to ox_inventory/web/images/.
-- アイテム名を変えるときは、retro_console/config.lua の Items も同じ名前にしてください。 / If you rename an item, change RetroConfig.Items in retro_console/config.lua too.
-- 使う処理は retro_console 側(ox_inventory:usedItem)なので、ここに server.export などは要りません。 / Use handling is done by retro_console (event ox_inventory:usedItem); no export needed here.

	['retro_handheld'] = {
		label = 'Retro Handheld',
		description = 'A handheld game console. Use it to pick one of the cartridges you carry.',
		weight = 300,
		stack = false,
		consume = 0,
		client = {
			image = 'retro_handheld.png',
		}
	},

	['retro_cartridge'] = {
		label = 'Game Cartridge',
		description = 'A game made by a game company. With a handheld in your inventory, use it to play right away.',
		weight = 50,
		stack = false,
		consume = 0,
		client = {
			image = 'retro_cartridge.png',
		}
	},

	-- Floppy disks = work files per role. The data lives in the retro_console database; the item only holds a file id.
	['retro_floppy_code'] = {
		label = 'Floppy (Code)',
		description = 'A code work file. Open it at a code terminal.',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_code.png' }
	},

	['retro_floppy_gfx'] = {
		label = 'Floppy (Art & Map)',
		description = 'A sprite and map work file. Open it at an art terminal.',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_gfx.png' }
	},

	['retro_floppy_sound'] = {
		label = 'Floppy (Sound)',
		description = 'A sound effect and music work file. Open it at a music terminal.',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_sound.png' }
	},

	-- Material for burning cartridges (used when RetroConfig.Burn.Materials lists it). How players get it is up to your server: a shop, a crafting bench or a delivery job (see shop_example.lua / crafting_example.lua).
	['retro_blank_cartridge'] = {
		label = 'Blank Cartridge',
		description = 'An empty game cartridge. Companies use it to burn a game.',
		weight = 50,
		stack = true,
		consume = 0,
		client = {
			image = 'retro_blank_cartridge.png',
		}
	},

	-- Material for creating a floppy (RetroConfig.Floppy.Materials). Craft it at a standard crafting bench (crafting_example.lua).
	['retro_blank_floppy'] = {
		label = 'Blank Floppy',
		description = 'An empty floppy disk. Initialize it at a work terminal to make a work file for your role.',
		weight = 30,
		stack = true,
		consume = 0,
		client = {
			image = 'retro_blank_floppy.png',
		}
	},
