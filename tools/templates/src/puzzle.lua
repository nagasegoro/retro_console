-- title:  Puzzle
-- author: (your name)
--ja -- desc:   おちものパズル
--en -- desc:   falling-block puzzle
-- script: lua

--ja -- ===== パズル(おちもの)のテンプレート =====
--ja -- ひだり・みぎ: うごかす   した: はやく おとす   Z: まわす   X: いっきに おとす
--ja -- ブロックを よこ 1 れつ そろえると きえる。 つみあがって てっぺんに とどくと おわり。
--ja -- ためしかた: Ctrl+R で じっこう。 SHAPES の かたちを かえて、じぶんの ブロックを つくろう。
--en -- ===== Puzzle (falling blocks) template =====
--en -- Left/Right: move   Down: drop faster   Z: rotate   X: hard drop
--en -- Fill a whole row to clear it. The game ends when the stack reaches the top.
--en -- Run it with Ctrl+R. Edit SHAPES to invent your own blocks.

--ja -- ---- せってい ----
--en -- ---- settings ----
--ja -- W, H = ばんの おおきさ(ます) / C = 1 ますの おおきさ(ドット) / OX, OY = ばんの ひだりうえの いち
--en -- W, H = size of the field (cells) / C = size of a cell (dots) / OX, OY = top-left of the field
local W, H, C = 10, 18, 7
local OX, OY = 84, 5

--ja -- ブロックの かたち。 {よこ, たて} が 4 つ。 { いろ, ... } は その ブロックの いろ(パレットの ばんごう)
--en -- the block shapes: four {x, y} cells each, and the color (palette index)
local SHAPES = {
	{color = 11, cells = {{-1, 0}, {0, 0}, {1, 0}, {2, 0}}},     -- I
	{color = 4,  cells = {{0, 0}, {1, 0}, {0, 1}, {1, 1}}},      -- O
	{color = 10, cells = {{-1, 0}, {0, 0}, {1, 0}, {0, 1}}},     -- T
	{color = 5,  cells = {{0, 0}, {1, 0}, {-1, 1}, {0, 1}}},     -- S
	{color = 2,  cells = {{-1, 0}, {0, 0}, {0, 1}, {1, 1}}},     -- Z
	{color = 9,  cells = {{-1, 0}, {0, 0}, {1, 0}, {-1, 1}}},    -- J
	{color = 3,  cells = {{-1, 0}, {0, 0}, {1, 0}, {1, 1}}},     -- L
}

local board, cur, nextIdx, timer, score, lines, level, state, t, flash

--ja -- かげつきの もじ
--en -- text with a shadow
local function label(text, x, y, c)
	print(text, x + 1, y + 1, 0, true)
	print(text, x, y, c, true)
end

--ja -- ブロックの 4 つの ますの いち(まわした あとの かたち)
--en -- the four cells of a piece (after rotation)
local function cells_of(piece, rot)
	local out = {}
	for i, c in ipairs(piece.cells) do
		local x, y = c[1], c[2]
		for _ = 1, rot do x, y = -y, x end      --ja -- 1 かい まわすと (x, y) が (-y, x) に なる
		out[i] = {x, y}
	end
	return out
end

local function fits(piece, rot, px, py)
	for _, c in ipairs(cells_of(piece, rot)) do
		local x, y = px + c[1], py + c[2]
		if x < 0 or x >= W or y >= H then return false end
		if y >= 0 and board[y][x] ~= 0 then return false end
	end
	return true
end

local function new_piece()
	local idx = nextIdx or math.random(1, #SHAPES)
	nextIdx = math.random(1, #SHAPES)
	cur = {piece = SHAPES[idx], rot = 0, x = 4, y = 0}
	if not fits(cur.piece, 0, cur.x, cur.y) then
		state = "over"
		sfx(3, "C-3", 40, 0)
	end
end

local function reset()
	board = {}
	for y = 0, H - 1 do
		board[y] = {}
		for x = 0, W - 1 do board[y][x] = 0 end
	end
	score, lines, level, timer, state, t, flash = 0, 0, 1, 0, "play", 0, 0
	nextIdx = nil
	new_piece()
end

--ja -- ブロックを ばんに くっつけて、そろった れつを けす
--en -- lock the piece into the field and clear full rows
local function lock()
	for _, c in ipairs(cells_of(cur.piece, cur.rot)) do
		local x, y = cur.x + c[1], cur.y + c[2]
		if y >= 0 then board[y][x] = cur.piece.color end
	end
	local cleared = 0
	local y = H - 1
	while y >= 0 do
		local full = true
		for x = 0, W - 1 do if board[y][x] == 0 then full = false; break end end
		if full then
			cleared = cleared + 1
			--ja -- うえの れつを 1 つずつ したに ずらす
			--en -- move every row above down by one
			for yy = y, 1, -1 do board[yy] = board[yy - 1] end
			board[0] = {}
			for x = 0, W - 1 do board[0][x] = 0 end
		else
			y = y - 1
		end
	end
	if cleared > 0 then
		score = score + ({100, 300, 500, 800})[cleared] * level
		lines = lines + cleared
		level = 1 + lines // 10
		flash = 12
		sfx(1, "E-6", 20, 1)
	else
		sfx(0, "C-4", 6, 0)
	end
	new_piece()
end

local function try_move(dx)
	if fits(cur.piece, cur.rot, cur.x + dx, cur.y) then cur.x = cur.x + dx end
end

local function rotate()
	local rot = (cur.rot + 1) % 4
	for _, kick in ipairs({0, -1, 1, -2, 2}) do          --ja -- かべの ちかくで まわせないときは、すこし ずらして ためす
		--en -- near a wall, try shifting the piece a little
		if fits(cur.piece, rot, cur.x + kick, cur.y) then
			cur.rot, cur.x = rot, cur.x + kick
			sfx(2, "A-5", 4, 2)
			return
		end
	end
end

local function update()
	t = t + 1
	if flash > 0 then flash = flash - 1 end
	if btnp(2, 10, 4) then try_move(-1) end
	if btnp(3, 10, 4) then try_move(1) end
	if btnp(4) then rotate() end
	if btnp(5) then
		while fits(cur.piece, cur.rot, cur.x, cur.y + 1) do cur.y = cur.y + 1 end
		lock()
		return
	end
	timer = timer + 1
	local wait = btn(1) and 2 or math.max(4, 32 - level * 3)
	if timer >= wait then
		timer = 0
		if fits(cur.piece, cur.rot, cur.x, cur.y + 1) then cur.y = cur.y + 1 else lock() end
	end
end

local function block(x, y, c)
	rect(x, y, C - 1, C - 1, c)
	rect(x, y, C - 1, 1, 12)
	rect(x, y, 1, C - 1, 12)
end

reset()

--ja -- おんがく: F5 で つくった きょく(0 ばん)を ながす。 とめるときは music() と かく
--en -- music: plays track 0 made in the music editor (F5). Call music() to stop it.
local music_on = false

function TIC()
	if not music_on then music_on = true; music(0) end
	if state == "play" then
		update()
	elseif btnp(4) then
		reset()
	end

	cls(15)
	rect(OX - 2, OY - 2, W * C + 3, H * C + 3, 14)
	rect(OX, OY, W * C - 1, H * C - 1, 0)
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			if board[y][x] ~= 0 then block(OX + x * C, OY + y * C, flash > 0 and flash % 4 < 2 and 12 or board[y][x]) end
		end
	end
	if state == "play" then
		--ja -- おちる ばしょの めやす(ゴースト)
		--en -- ghost: where the piece will land
		local gy = cur.y
		while fits(cur.piece, cur.rot, cur.x, gy + 1) do gy = gy + 1 end
		for _, c in ipairs(cells_of(cur.piece, cur.rot)) do
			rectb(OX + (cur.x + c[1]) * C, OY + (gy + c[2]) * C, C - 1, C - 1, 13)
			if cur.y + c[2] >= 0 then block(OX + (cur.x + c[1]) * C, OY + (cur.y + c[2]) * C, cur.piece.color) end
		end
	end

	--ja -- みぎがわの ひょうじ
	--en -- the side panel
--ja 	label("つぎ", 168, 8, 11)
--en 	label("NEXT", 168, 8, 11)
	rect(166, 18, 34, 22, 0)
	for _, c in ipairs(cells_of(SHAPES[nextIdx], 0)) do block(174 + c[1] * C, 22 + c[2] * C, SHAPES[nextIdx].color) end
--ja 	label("てんすう", 168, 50, 11)
--en 	label("SCORE", 168, 50, 11)
	label(score, 168, 60, 12)
--ja 	label("れつ", 168, 76, 11)
--en 	label("LINES", 168, 76, 11)
	label(lines, 168, 86, 12)
--ja 	label("レベル", 168, 102, 11)
--en 	label("LEVEL", 168, 102, 11)
	label(level, 168, 112, 12)
	if state == "over" then
		rect(OX, 52, W * C - 1, 30, 0)
		rectb(OX, 52, W * C - 1, 30, 2)
--ja 		label("おわり", OX + 20, 58, 2)
--en 		label("GAME OVER", OX + 9, 58, 2)
--ja 		label("Z で もういちど", OX + 4, 70, 12)
--en 		label("Press Z", OX + 18, 70, 12)
	end
end
