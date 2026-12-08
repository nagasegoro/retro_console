-- retro_console: ox_inventory のアイテム定義(日本語版。English は items.lua)
-- ox_inventory/data/items.lua の、最後の `}` の前に貼り付けてください。
-- 画像: retro_console/assets/icons/*.png を ox_inventory/web/images/ にコピー。
-- アイテム名を変えるときは、retro_console/config.lua の Items も同じ名前にしてください。

	['retro_handheld'] = {
		label = 'レトロ携帯機',
		description = 'ゲームカートリッジを遊べる携帯ゲーム機。持ち物を開いて「使う」と、持っているカートリッジを選べる。',
		weight = 300,
		stack = false,
		consume = 0,
		client = {
			image = 'retro_handheld.png',
		}
	},

	['retro_cartridge'] = {
		label = 'ゲームカートリッジ',
		description = 'ゲーム会社が作ったゲーム。携帯機を持っていれば、「使う」とすぐ遊べる。',
		weight = 50,
		stack = false,
		consume = 0,
		client = {
			image = 'retro_cartridge.png',
		}
	},

	-- フロッピー(担当の作業ファイル。中身は retro_console のデータベースにあり、アイテムは fileId だけ持つ)
	['retro_floppy_code'] = {
		label = 'フロッピー(コード)',
		description = 'コードの作業ファイル。コード端末で開いて編集できる。',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_code.png' }
	},

	['retro_floppy_gfx'] = {
		label = 'フロッピー(絵とマップ)',
		description = '絵とマップの作業ファイル。絵の端末で開いて編集できる。',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_gfx.png' }
	},

	['retro_floppy_sound'] = {
		label = 'フロッピー(音)',
		description = '音(効果音と音楽)の作業ファイル。音楽の端末で開いて編集できる。',
		weight = 30, stack = false, consume = 0,
		client = { image = 'retro_floppy_sound.png' }
	},

	-- カートリッジを焼くときの材料(RetroConfig.Burn.Materials に書いたとき使う)。入手方法は、サーバーの経済に合わせて決める(お店 = shop_example.lua、クラフト台 = crafting_example.lua、納品の仕事など)
	['retro_blank_cartridge'] = {
		label = '空のカートリッジ',
		description = '何も書き込まれていないカートリッジ。ゲーム会社が、ゲームを焼くのに使う。',
		weight = 50,
		stack = true,
		consume = 0,
		client = {
			image = 'retro_blank_cartridge.png',
		}
	},

	-- 新しいフロッピーを作るときの材料(RetroConfig.Floppy.Materials に書いたとき使う)。標準のクラフト台で作る(crafting_example.lua)
	['retro_blank_floppy'] = {
		label = '空のフロッピー',
		description = '何も入っていないフロッピー。作業端末で、担当の作業ファイルにできる。',
		weight = 30,
		stack = true,
		consume = 0,
		client = {
			image = 'retro_blank_floppy.png',
		}
	},
