-- title:  Action
-- author: (your name)
--ja -- desc:   よこスクロールの アクション
--en -- desc:   side-scrolling platformer
-- script: lua

--ja -- ===== アクション(よこスクロール)のテンプレート =====
--ja -- やじるし: うごく   Z: ジャンプ
--ja -- ためしかた: Ctrl+R で じっこう。 F1 コード / F2 え / F3 マップ / F4 こうかおん / F5 おんがく
--ja -- マップは F3 で かきかえられる。 ゴールの はたまで いけば クリア!
--en -- ===== Action (side-scrolling) template =====
--en -- Arrows: move   Z: jump
--en -- Run it with Ctrl+R.  F1 code / F2 sprites / F3 map / F4 sfx / F5 music
--en -- You can edit the level in the map editor (F3). Reach the flag to clear the stage!

--ja -- ---- せってい(すうじを かえて あそぼう) ----
--en -- ---- settings (change the numbers and see what happens) ----
--ja -- GRAVITY = おもさ / JUMP = ジャンプの ちから(マイナスが うえ) / SPEED = あるく はやさ
--en -- GRAVITY = weight / JUMP = jump power (negative is up) / SPEED = walking speed
local GRAVITY = 0.25
local JUMP    = -3.7
local SPEED   = 1.3
--ja -- SOLID = スプライトの フラグ 0 が ついた タイルは かべ(F2 の したの フラグで きめる)
--en -- SOLID = tiles with sprite flag 0 are walls (set the flags at the bottom of the sprite editor)
local SOLID   = 0

--ja -- ---- タイルの ばんごう(F2 の え と おなじ ばんごう) ----
--en -- ---- tile numbers (the same as in the sprite editor) ----
local T_COIN, T_SPIKE, T_GOAL, T_START, T_ENEMY = 4, 6, 7, 16, 32

local p, enemies, coins, score, state, timer, cam, t
local MAP_W = 60

--ja -- かべか どうか しらべる(ピクセルの いち x, y)
--en -- is the pixel (x, y) inside a wall?
local function solid(x, y)
	return fget(mget(x // 8, y // 8), SOLID)
end

--ja -- はこ(はば w x たかさ h)を うごかして、かべに あたったら とめる
--en -- move a box (w x h) and stop it at walls
local function move(o, w, h)
	o.x = o.x + o.vx
	o.hit = false
	if o.vx ~= 0 then
		local ex = o.vx > 0 and o.x + w - 1 or o.x
		if solid(ex, o.y) or solid(ex, o.y + h - 1) then
			if o.vx > 0 then o.x = (ex // 8) * 8 - w else o.x = (ex // 8 + 1) * 8 end
			o.vx = 0
			o.hit = true
		end
	end
	o.y = o.y + o.vy
	o.ground = false
	if o.vy >= 0 then
		--ja -- したむき: あしの すぐ した(1 ドットぶん した)が かべなら、ゆかに のる。
		--ja -- (1 フレームに おちる りょうが 1 ドットより ちいさくても、ちゃんと ゆかに のっていると わかる)
		--en -- downward: if the dot just below the feet is a wall, stand on it.
		--en -- (this also works when you fall less than 1 dot per frame, so jumping always works while standing)
		local ey = o.y + h
		if solid(o.x, ey) or solid(o.x + w - 1, ey) then
			o.y = (ey // 8) * 8 - h
			o.ground = true
			o.vy = 0
		end
	else
		--ja -- うえむき: あたまが かべに ぶつかったら、そこで とまる
		--en -- upward: bump the head on a wall and stop
		local ey = o.y
		if solid(o.x, ey) or solid(o.x + w - 1, ey) then
			o.y = (ey // 8 + 1) * 8
			o.vy = 0
		end
	end
end

--ja -- はじめから やりなおす。マップを しらべて、コイン・てき・スタートの いちを あつめる
--en -- start over: scan the map for coins, enemies and the start position
local function reset()
	p = {x = 16, y = 100, vx = 0, vy = 0, ground = false, dir = 1}
	enemies, coins, score, cam, timer, state = {}, {}, 0, 0, 0, "play"
	for ty = 0, 16 do
		for tx = 0, MAP_W - 1 do
			local id = mget(tx, ty)
			if id == T_COIN then coins[#coins + 1] = {x = tx * 8, y = ty * 8, got = false}
			elseif id == T_ENEMY then enemies[#enemies + 1] = {x = tx * 8, y = ty * 8, vx = 0, vy = 0, dir = -1, alive = true}
			elseif id == T_START then p.x, p.y = tx * 8, ty * 8 end
		end
	end
end

--ja -- マップの なかの しるし(コイン・てき・スタート)は、マップの えには ださない
--en -- the markers in the map (coins, enemies, start) are not drawn by map()
local function remap(tile)
	if tile == T_COIN or tile == T_ENEMY or tile == T_START then return 0 end
	return tile
end

local function overlap(ax, ay, aw, ah, bx, by, bw, bh)
	return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

local function die()
	state, timer = "dead", 0
	sfx(3, "C-3", 30, 0)
end

local function update_player()
	p.vx = 0
	if btn(2) then p.vx = -SPEED; p.dir = -1 end
	if btn(3) then p.vx = SPEED; p.dir = 1 end
	if btnp(4) and p.ground then
		p.vy = JUMP
		sfx(0, "C-5", 12, 0)
	end
	p.vy = math.min(p.vy + GRAVITY, 4)
	move(p, 6, 8)
	if p.y > 17 * 8 then die() end

	--ja -- トゲに さわったら ミス。ゴールに さわったら クリア
	--en -- touching a spike is a miss; touching the goal clears the stage
	for _, px in ipairs({p.x, p.x + 5}) do
		for _, py in ipairs({p.y, p.y + 7}) do
			local id = mget(px // 8, py // 8)
			if id == T_SPIKE and state == "play" then die() end
			if (id == T_GOAL or id == T_GOAL + 1) and state == "play" then
				state, timer = "clear", 0
				sfx(4, "E-5", 40, 0)
			end
		end
	end

	--ja -- コインを とる
	--en -- pick up coins
	for _, c in ipairs(coins) do
		if not c.got and overlap(p.x, p.y, 6, 8, c.x, c.y, 8, 8) then
			c.got = true
			score = score + 10
			sfx(1, "E-6", 10, 1)
		end
	end
end

local function update_enemies()
	for _, e in ipairs(enemies) do
		if e.alive then
			e.vx = e.dir * 0.4
			e.vy = math.min(e.vy + GRAVITY, 4)
			move(e, 8, 8)
			--ja -- かべに ぶつかるか、がけが あったら ひきかえす
			--en -- turn around at walls and ledges
			local ahead = e.dir > 0 and e.x + 9 or e.x - 1
			if e.hit or (e.ground and not solid(ahead, e.y + 9)) then e.dir = -e.dir end
			if state == "play" and overlap(p.x, p.y, 6, 8, e.x, e.y, 8, 8) then
				if p.vy > 0 and p.y + 8 - e.y < 7 then
					--ja -- うえから ふんだら やっつける
					--en -- stomp it from above to defeat it
					e.alive = false
					p.vy = JUMP * 0.6
					score = score + 50
					sfx(2, "G-5", 10, 1)
				else
					die()
				end
			end
		end
	end
end

reset()
t = 0

--ja -- おんがく: F5 で つくった きょく(0 ばん)を ながす。 とめるときは music() と かく
--en -- music: plays track 0 made in the music editor (F5). Call music() to stop it.
local music_on = false

function TIC()
	if not music_on then music_on = true; music(0) end
	t = t + 1
	if state == "play" then
		update_player()
		update_enemies()
	else
		timer = timer + 1
		if timer > 90 or (timer > 20 and btnp(4)) then reset() end
	end

	--ja -- カメラ: プレイヤーが まんなかに くるように
	--en -- camera: keep the player in the middle
	cam = math.floor(math.max(0, math.min(p.x - 116, MAP_W * 8 - 240)))

	cls(10)
	--ja -- くも
	--en -- clouds
	for i = 0, 5 do
		local cx = math.floor((i * 90 - cam * 0.3) % 300 - 30)
		local cy = 20 + (i % 3) * 14
		circ(cx, cy, 7, 12)
		circ(cx + 9, cy + 3, 6, 12)
		circ(cx - 8, cy + 3, 5, 12)
	end
	map(cam // 8, 0, 31, 17, -(cam % 8), 0, 0, 1, remap)

	for _, c in ipairs(coins) do
		if not c.got then spr(T_COIN + (t // 12) % 2, c.x - cam, c.y, 0) end
	end
	for _, e in ipairs(enemies) do
		if e.alive then spr(T_ENEMY + (t // 10) % 2, math.floor(e.x) - cam, math.floor(e.y), 0) end
	end
	local frame = 16
	if not p.ground then frame = 19 elseif p.vx ~= 0 then frame = 17 + (t // 6) % 2 end
	if state ~= "dead" or (timer // 4) % 2 == 0 then
		spr(frame, math.floor(p.x) - 1 - cam, math.floor(p.y), 0, 1, p.dir < 0 and 1 or 0)
	end

	--ja -- ひょうじ
	--en -- HUD
	rect(0, 0, 240, 9, 0)
--ja 	print("てんすう " .. score, 4, 1, 12, true)
--en 	print("SCORE " .. score, 4, 1, 12, true)
	if state == "clear" then
--ja 		print("ステージ クリア!", 72, 60, 4)
--en 		print("STAGE CLEAR!", 84, 60, 4)
	elseif state == "dead" then
--ja 		print("ミス!", 104, 60, 2)
--en 		print("MISS!", 104, 60, 2)
	end
end
