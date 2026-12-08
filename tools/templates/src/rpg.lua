-- title:  Adventure
-- author: (your name)
--ja -- desc:   まちを たんけんする RPG
--en -- desc:   a small top-down adventure
-- script: lua

--ja -- ===== たんけん(RPG)のテンプレート =====
--ja -- やじるし: あるく   Z: はなす・しらべる・ことばを すすめる
--ja -- ものがたり: むらの ちょうろうに はなしかけて、もりの はこから かぎを みつけ、
--ja --             もんばんに かぎを みせて、ほこらの たからを てにいれよう。
--ja -- ためしかた: Ctrl+R で じっこう。 ことばは、したの TALK の ところに かいて ある。 かきかえて あそぼう。
--ja -- マップは F3、タイルの え は F2 で かきかえられる。 スプライトの フラグ 0 が ついた タイルは かべ。
--en -- ===== Adventure (RPG) template =====
--en -- Arrows: walk   Z: talk / examine / advance the text
--en -- Story: talk to the village elder, find the key in the chest in the forest,
--en --        show it to the guard, and get the treasure in the shrine.
--en -- Run it with Ctrl+R. The words are written in TALK below - rewrite them!
--en -- Edit the map in F3 and the tiles in F2. Tiles with sprite flag 0 are walls.

--ja -- ---- タイルの ばんごう ----
--en -- ---- tile numbers ----
local T_CHEST, T_GATE, T_GEM, T_PATH, T_CHEST_OPEN = 9, 10, 12, 5, 14
local T_HERO, T_ELDER, T_GIRL, T_GUARD = 16, 32, 33, 34

--ja -- ---- ことば(TALK)。 1 ページは 2 ぎょう。 ぎょうは 24 もじまで ----
--en -- ---- the words (TALK). a page has 2 lines, up to 24 characters each ----
local TALK = {
	elder_first = {
--ja 		{"よく きた、たびの ひと。", "ほこらの おくに たからが ある。"},
--ja 		{"でも もんには かぎが かかって", "いる。 かぎは もりの はこじゃ。"},
--en 		{"Welcome, traveler.", "A treasure sleeps in the shrine."},
--en 		{"The gate is locked.", "The key is in a forest chest."},
	},
	elder_again = {
--ja 		{"もりは みなみに ある。", "きを つけて いきなさい。"},
--en 		{"The forest is to the south.", "Be careful out there."},
	},
	elder_key = {
--ja 		{"かぎを みつけたな!", "ほこらへ いきなさい。"},
--en 		{"You found the key!", "Go to the shrine."},
	},
	girl = {
--ja 		{"いい てんきね。", "かわの むこうに ほこらが あるのよ。"},
--en 		{"Nice weather today.", "There is a shrine across the river."},
	},
	guard_no = {
--ja 		{"ここは とおせない。", "かぎが ないと だめだ。"},
--en 		{"You cannot pass.", "I need to see a key."},
	},
	guard_yes = {
--ja 		{"かぎを もって いるな。", "とおって よし!"},
--en 		{"You have the key.", "You may pass!"},
	},
	chest_new = {
--ja 		{"はこを あけた!", "かぎを てにいれた!"},
--en 		{"You opened the chest!", "You got the key!"},
	},
	chest_empty = {
--ja 		{"からっぽだ。"},
--en 		{"It is empty."},
	},
}

local MAP_W, MAP_H = 30, 17

local hero, npcs, dlg, hasKey, gateOpen, chestOpen, told, state, t, dir, step

local function label(text, x, y, c)
	print(text, x + 1, y + 1, 0, true)
	print(text, x, y, c, true)
end

--ja -- かべか どうか(ピクセルの いち)。 もんは、あくまで かべ
--en -- is this pixel a wall? (the gate is a wall until it opens)
local function solid(x, y)
	local id = mget(x // 8, y // 8)
	if id == T_GATE then return not gateOpen end
	return fget(id, 0)
end

local function reset()
	hero = {x = 40, y = 52, moving = false}
	npcs = {}
	dlg, hasKey, gateOpen, chestOpen, told, state, t, dir, step = nil, false, false, false, false, "walk", 0, 1, 0
	--ja -- マップを しらべて、ひとの いちを あつめる
	--en -- scan the map for the people
	for ty = 0, MAP_H - 1 do
		for tx = 0, MAP_W - 1 do
			local id = mget(tx, ty)
			if id == T_HERO then hero.x, hero.y = tx * 8, ty * 8
			elseif id == T_ELDER or id == T_GIRL or id == T_GUARD then npcs[#npcs + 1] = {x = tx * 8, y = ty * 8, id = id} end
		end
	end
end

--ja -- マップの なかの しるしは、えには ださない。もんが ひらいたら みちに、はこが あいたら あいた はこに する
--en -- hide the markers; show an open gate / open chest when appropriate
local function remap(tile)
	if tile == T_HERO or tile == T_ELDER or tile == T_GIRL or tile == T_GUARD then return T_PATH end
	if tile == T_GATE and gateOpen then return T_PATH end
	if tile == T_CHEST and chestOpen then return T_CHEST_OPEN end
	return tile
end

local function say(pages)
	dlg = {pages = pages, page = 1, n = 0}
	sfx(0, "E-6", 6, 0)
end

--ja -- ひとと はなす ことばを きめる
--en -- decide what each person says
local function talk_to(npc)
	if npc.id == T_ELDER then
		if hasKey then say(TALK.elder_key)
		elseif told then say(TALK.elder_again)
		else told = true; say(TALK.elder_first) end
	elseif npc.id == T_GIRL then
		say(TALK.girl)
	else
		if hasKey then
			say(TALK.guard_yes)
			gateOpen = true
		else
			say(TALK.guard_no)
		end
	end
end

local function action()
	--ja -- めの まえの ばしょ(むいている ほうこうの 8 ドット さき)
	--en -- the spot right in front of the hero
	local fx = hero.x + 4 + ({0, 0, -8, 8})[dir]
	local fy = hero.y + 4 + ({-8, 8, 0, 0})[dir]
	for _, n in ipairs(npcs) do
		if fx >= n.x - 2 and fx <= n.x + 9 and fy >= n.y - 2 and fy <= n.y + 9 then return talk_to(n) end
	end
	if mget(fx // 8, fy // 8) == T_CHEST then
		if chestOpen then
			say(TALK.chest_empty)
		else
			chestOpen, hasKey = true, true
			say(TALK.chest_new)
			sfx(1, "C-6", 20, 1)
		end
	end
end

local function blocked(x, y)
	--ja -- からだの 4 つの かどが かべに ふれるか、ひとに ぶつかるか
	--en -- do the four corners of the body touch a wall, or does it bump into a person?
	for _, p in ipairs({{x + 1, y + 2}, {x + 6, y + 2}, {x + 1, y + 7}, {x + 6, y + 7}}) do
		if solid(p[1], p[2]) then return true end
	end
	for _, n in ipairs(npcs) do
		if x + 6 > n.x + 1 and x + 1 < n.x + 7 and y + 7 > n.y + 2 and y + 2 < n.y + 8 then return true end
	end
	return false
end

local function update_walk()
	local dx, dy = 0, 0
	if btn(0) then dy = -1; dir = 1 end
	if btn(1) then dy = 1; dir = 2 end
	if btn(2) then dx = -1; dir = 3 end
	if btn(3) then dx = 1; dir = 4 end
	hero.moving = dx ~= 0 or dy ~= 0
	if hero.moving then
		step = step + 1
		if not blocked(hero.x + dx, hero.y) then hero.x = hero.x + dx end
		if not blocked(hero.x, hero.y + dy) then hero.y = hero.y + dy end
		if step % 12 == 0 then sfx(2, "C-3", 3, 3) end
	end
	if btnp(4) then action() end
	--ja -- たからに さわったら クリア
	--en -- touch the treasure to win
	if mget((hero.x + 4) // 8, (hero.y + 6) // 8) == T_GEM then
		state, t = "win", 0
		sfx(3, "E-5", 40, 1)
	end
end

local function update_dialog()
	local page = dlg.pages[dlg.page]
	local total = #page[1] + (page[2] and #page[2] or 0)
	if dlg.n < total then
		dlg.n = dlg.n + 1                       --ja -- 1 フレームに 1 もじずつ でる
		--en -- one character per frame
		if btnp(4) then dlg.n = total end
	elseif btnp(4) then
		dlg.page = dlg.page + 1
		dlg.n = 0
		if dlg.page > #dlg.pages then dlg = nil end
		sfx(0, "G-5", 4, 0)
	end
end

reset()

--ja -- おんがく: F5 で つくった きょく(0 ばん)を ながす。 とめるときは music() と かく
--en -- music: plays track 0 made in the music editor (F5). Call music() to stop it.
local music_on = false

function TIC()
	if not music_on then music_on = true; music(0) end
	t = t + 1
	if state == "walk" then
		if dlg then update_dialog() else update_walk() end
	elseif btnp(4) and t > 30 then
		reset()
	end

	cls(6)
	map(0, 0, MAP_W, MAP_H, 0, 0, -1, 1, remap)
	for _, n in ipairs(npcs) do spr(n.id, n.x, n.y, 0) end
	local frame = T_HERO + (dir == 1 and 2 or (dir == 2 and 0 or 4)) + ((hero.moving and step // 8 % 2) or 0)
	spr(frame, hero.x, hero.y, 0, 1, dir == 3 and 1 or 0)

	if hasKey then
		rect(2, 2, 14, 9, 0)
		spr(T_CHEST_OPEN + 1, 4, 2, 0)
	end

	if dlg then
		local page = dlg.pages[dlg.page]
		rect(8, 92, 224, 40, 0)
		rectb(8, 92, 224, 40, 12)
		local n = dlg.n
		print(page[1]:sub(1, n), 16, 100, 12, true)
		if page[2] then print(page[2]:sub(1, math.max(0, n - #page[1])), 16, 114, 12, true) end
		if dlg.n >= #page[1] + (page[2] and #page[2] or 0) and t % 40 < 24 then print("v", 220, 122, 4, true) end
	end

	if state == "win" then
		rect(40, 50, 160, 36, 0)
		rectb(40, 50, 160, 36, 4)
--ja 		label("おめでとう!", 88, 56, 4)
--ja 		label("たからを てにいれた!", 64, 68, 12)
--en 		label("CONGRATULATIONS!", 68, 56, 4)
--en 		label("You found the treasure!", 52, 68, 12)
	end
end
