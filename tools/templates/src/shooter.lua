-- title:  Shooter
-- author: (your name)
--ja -- desc:   よこスクロールの シューティング
--en -- desc:   side-scrolling shooter
-- script: lua

--ja -- ===== シューティング(よこスクロール)のテンプレート =====
--ja -- やじるし: じぶんの きたいを うごかす   Z: たまを うつ(おしっぱなしで れんしゃ)
--ja -- ためしかた: Ctrl+R で じっこう。 てきの かずや はやさを かえて あそぼう。
--en -- ===== Shooter (side-scrolling) template =====
--en -- Arrows: move your ship   Z: shoot (hold for rapid fire)
--en -- Run it with Ctrl+R. Change the numbers below to make the game easier or harder.

--ja -- ---- せってい ----
--en -- ---- settings ----
--ja -- SPEED = きたいの はやさ / FIRE_WAIT = たまを うつ かんかく(ちいさいほど はやい) / LIVES = のこりきたい
--en -- SPEED = ship speed / FIRE_WAIT = frames between shots (smaller is faster) / LIVES = starting lives
local SPEED, FIRE_WAIT, LIVES = 1.8, 7, 3

local T_SHIP, T_E1, T_E2, T_E3 = 16, 32, 33, 34

local ship, bullets, enemies, sparks, stars, score, lives, state, t, fire, spawn, level, hurt

--ja -- かげつきの もじ(よみやすく する)
--en -- text with a shadow (easier to read)
local function label(text, x, y, c)
	print(text, x + 1, y + 1, 0, true)
	print(text, x, y, c, true)
end

local function reset()
	ship = {x = 24, y = 60}
	bullets, enemies, sparks = {}, {}, {}
	score, lives, state, t, fire, spawn, level, hurt = 0, LIVES, "play", 0, 0, 30, 1, 0
	if not stars then
		stars = {}
		for i = 1, 40 do stars[i] = {x = math.random(0, 239), y = math.random(10, 135), s = math.random(1, 3)} end
	end
end

--ja -- ばくはつを だす
--en -- make an explosion
local function boom(x, y, n)
	for i = 1, n do
		local a = math.random() * 6.28
		local s = math.random() * 2 + 0.5
		sparks[#sparks + 1] = {x = x, y = y, vx = math.cos(a) * s, vy = math.sin(a) * s, life = math.random(10, 22)}
	end
end

local function add_enemy()
	local kind = math.random(1, 10)
	local e = {x = 244, y = math.random(16, 118), t = 0, hp = 1, kind = 1, w = 8, h = 8, pts = 10}
	if kind > 8 and level > 1 then
		e.kind, e.hp, e.w, e.pts = 3, 4, 16, 50     --ja -- おおきい てき(たまが 4 かい いる)
		--en -- a big enemy (takes 4 hits)
	elseif kind > 4 then
		e.kind, e.pts = 2, 20                         --ja -- ゆらゆら うごく てき
		--en -- a wavy enemy
	end
	enemies[#enemies + 1] = e
end

local function hit(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function update()
	t = t + 1
	level = 1 + score // 300
	--ja -- じぶんの きたい
	--en -- your ship
	if btn(0) then ship.y = ship.y - SPEED end
	if btn(1) then ship.y = ship.y + SPEED end
	if btn(2) then ship.x = ship.x - SPEED end
	if btn(3) then ship.x = ship.x + SPEED end
	ship.x = math.max(0, math.min(ship.x, 232))
	ship.y = math.max(10, math.min(ship.y, 126))
	fire = fire - 1
	if btn(4) and fire <= 0 then
		bullets[#bullets + 1] = {x = ship.x + 8, y = ship.y + 3, w = 5, h = 2}
		fire = FIRE_WAIT
		sfx(0, "A-6", 6, 0)
	end
	if hurt > 0 then hurt = hurt - 1 end

	--ja -- てきを だす(レベルが あがるほど ふえる)
	--en -- spawn enemies (more of them as the level goes up)
	spawn = spawn - 1
	if spawn <= 0 then
		add_enemy()
		spawn = math.max(10, 38 - level * 4)
	end

	for i = #bullets, 1, -1 do
		local b = bullets[i]
		b.x = b.x + 4
		if b.x > 240 then table.remove(bullets, i) end
	end

	for i = #enemies, 1, -1 do
		local e = enemies[i]
		e.t = e.t + 1
		e.x = e.x - (e.kind == 3 and 0.5 or 1 + level * 0.1)
		if e.kind == 2 then e.y = e.y + math.sin(e.t * 0.08) * 1.2 end
		local dead = false
		for j = #bullets, 1, -1 do
			local b = bullets[j]
			if hit(b, e) then
				table.remove(bullets, j)
				e.hp = e.hp - 1
				sfx(1, "C-6", 6, 1)
				if e.hp <= 0 then
					dead = true
					score = score + e.pts
					boom(e.x + e.w / 2, e.y + 4, 14)
					sfx(2, "C-4", 18, 1)
					break
				end
			end
		end
		if not dead and hurt == 0 and hit({x = ship.x + 1, y = ship.y + 1, w = 6, h = 6}, e) then
			dead = true
			lives = lives - 1
			hurt = 90
			boom(ship.x + 4, ship.y + 4, 24)
			sfx(3, "C-3", 30, 2)
			if lives <= 0 then state = "over" end
		end
		if dead or e.x < -20 then table.remove(enemies, i) end
	end

	for i = #sparks, 1, -1 do
		local s = sparks[i]
		s.x, s.y, s.life = s.x + s.vx, s.y + s.vy, s.life - 1
		if s.life <= 0 then table.remove(sparks, i) end
	end
end

reset()

--ja -- おんがく: F5 で つくった きょく(0 ばん)を ながす。 とめるときは music() と かく
--en -- music: plays track 0 made in the music editor (F5). Call music() to stop it.
local music_on = false

function TIC()
	if not music_on then music_on = true; music(0) end
	if state == "play" then
		update()
	else
		t = t + 1
		for i = #sparks, 1, -1 do
			local s = sparks[i]
			s.x, s.y, s.life = s.x + s.vx, s.y + s.vy, s.life - 1
			if s.life <= 0 then table.remove(sparks, i) end
		end
		if btnp(4) and t > 60 then reset() end
	end

	cls(0)
	--ja -- ほし(うしろに ながれる)
	--en -- stars scrolling backwards
	for _, s in ipairs(stars) do
		s.x = s.x - s.s * 0.5
		if s.x < 0 then s.x = 239; s.y = math.random(10, 135) end
		pix(s.x, s.y, s.s == 3 and 12 or (s.s == 2 and 13 or 14))
	end

	for _, b in ipairs(bullets) do rect(b.x, b.y, b.w, b.h, 4) end
	for _, e in ipairs(enemies) do
		if e.kind == 3 then spr(T_E3, e.x, e.y, 0, 1, 0, 0, 2, 1) else spr(e.kind == 1 and T_E1 or T_E2, e.x, e.y, 0) end
	end
	if state == "play" and (hurt == 0 or t % 6 < 3) then
		spr(T_SHIP, ship.x, ship.y, 0)
		--ja -- エンジンの ほのお
		--en -- engine flame
		rect(ship.x - 3 - t % 3, ship.y + 3, 3 + t % 3, 2, t % 2 == 0 and 4 or 3)
	end
	for _, s in ipairs(sparks) do
		circ(s.x, s.y, s.life > 12 and 2 or 1, s.life > 14 and 12 or (s.life > 8 and 4 or 3))
	end

	rect(0, 0, 240, 9, 15)
--ja 	label("てんすう " .. score, 4, 1, 12)
--en 	label("SCORE " .. score, 4, 1, 12)
--ja 	label("レベル " .. level, 100, 1, 11)
--en 	label("LEVEL " .. level, 100, 1, 11)
	for i = 1, lives do spr(T_SHIP, 240 - i * 9, 1, 0) end
	if state == "over" then
--ja 		label("ゲーム オーバー", 80, 58, 2)
--en 		label("GAME OVER", 92, 58, 2)
--ja 		if t % 60 < 40 then label("Z で もういちど", 84, 74, 12) end
--en 		if t % 60 < 40 then label("Press Z to retry", 84, 74, 12) end
	end
end
