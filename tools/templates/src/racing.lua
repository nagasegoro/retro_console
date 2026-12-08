-- title:  Racing
-- author: (your name)
--ja -- desc:   レースゲーム
--en -- desc:   racing game
-- script: lua

--ja -- ===== レース(くるまで よける)のテンプレート =====
--ja -- ひだり・みぎ: ハンドル   Z: アクセル(はなすと ゆっくりに なる)
--ja -- ほかの くるまに ぶつからずに、とおくまで はしろう。 すすむほど はやく なる。
--ja -- ためしかた: Ctrl+R で じっこう。 MAX_SPEED や LANES を かえて あそぼう。
--en -- ===== Racing (dodge the cars) template =====
--en -- Left/Right: steer   Z: accelerate (let go to slow down)
--en -- Drive as far as you can without hitting the other cars. The farther you go, the faster it gets.
--en -- Run it with Ctrl+R. Change MAX_SPEED and LANES to see what happens.

--ja -- ---- せってい ----
--en -- ---- settings ----
--ja -- MAX_SPEED = いちばん はやい はやさ / LANES = しゃせんの かず / ROAD_X, ROAD_W = どうろの いちと はば
--en -- MAX_SPEED = top speed / LANES = number of lanes / ROAD_X, ROAD_W = position and width of the road
local MAX_SPEED, LANES = 5, 4
local ROAD_X, ROAD_W = 70, 100

local car, others, speed, dist, state, t, scroll, best, spawn

local COLORS = {3, 4, 5, 9, 11, 13, 1}

local function label(text, x, y, c)
	print(text, x + 1, y + 1, 0, true)
	print(text, x, y, c, true)
end

--ja -- くるまを かく(まんなかの いち x, y と いろ c)
--en -- draw a car (center x, y and color c)
local function draw_car(x, y, c)
	x, y = math.floor(x), math.floor(y)
	rect(x - 6, y - 10, 12, 20, c)
	rect(x - 4, y - 6, 8, 5, 11)
	rect(x - 4, y + 2, 8, 3, 13)
	rect(x - 8, y - 8, 2, 5, 15)
	rect(x + 6, y - 8, 2, 5, 15)
	rect(x - 8, y + 4, 2, 5, 15)
	rect(x + 6, y + 4, 2, 5, 15)
end

local function reset()
	car = {x = ROAD_X + ROAD_W / 2}
	others, speed, dist, state, t, scroll, spawn = {}, 1, 0, "play", 0, 0, 30
end

local function lane_x(i)
	return ROAD_X + (i + 0.5) * ROAD_W / LANES
end

local function update()
	t = t + 1
	--ja -- アクセル: おすと はやく、はなすと ゆっくり
	--en -- accelerator: hold to speed up, release to slow down
	if btn(4) then speed = math.min(MAX_SPEED + dist / 4000, speed + 0.04) else speed = math.max(1, speed - 0.03) end
	if btn(2) then car.x = car.x - 1.5 - speed * 0.3 end
	if btn(3) then car.x = car.x + 1.5 + speed * 0.3 end
	car.x = math.max(ROAD_X + 8, math.min(car.x, ROAD_X + ROAD_W - 8))
	scroll = (scroll + speed * 2) % 32
	dist = dist + speed

	spawn = spawn - speed
	if spawn <= 0 then
		local lane = math.random(0, LANES - 1)
		others[#others + 1] = {x = lane_x(lane), y = -14, v = math.random() * 0.8 + 0.6, c = COLORS[math.random(#COLORS)]}
		spawn = math.random(30, 70)
	end

	for i = #others, 1, -1 do
		local o = others[i]
		o.y = o.y + speed * 1.6 - o.v                       --ja -- じぶんが はやいほど、むこうの くるまは はやく ちかづく
		--en -- the faster you go, the faster the other cars come closer
		if o.y > 150 then table.remove(others, i) end
		if math.abs(o.x - car.x) < 11 and math.abs(o.y - 108) < 19 then
			state = "crash"
			best = math.max(best or 0, math.floor(dist / 10))
			sfx(1, "C-3", 40, 0)
		end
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
	elseif btnp(4) then
		reset()
	end

	cls(6)
	--ja -- みちばたの き
	--en -- trees along the road
	for i = -1, 5 do
		local y = (i * 32 + scroll) % 176 - 20
		circ(ROAD_X - 24, y, 7, 7)
		circ(ROAD_X + ROAD_W + 24, y + 16, 7, 7)
	end
	rect(ROAD_X - 4, 0, ROAD_W + 8, 136, 12)
	rect(ROAD_X, 0, ROAD_W, 136, 14)
	for l = 1, LANES - 1 do
		for i = -1, 5 do
			rect(ROAD_X + l * ROAD_W / LANES - 1, (i * 32 + scroll) % 176 - 28, 2, 14, 13)
		end
	end

	for _, o in ipairs(others) do draw_car(o.x, o.y, o.c) end
	draw_car(car.x, 108, state == "crash" and (t % 8 < 4 and 2 or 12) or 2)
	if state == "play" and btn(4) then
		rect(car.x - 3, 120, 6, 2 + t % 3 * 2, t % 2 == 0 and 4 or 3)
	end

	rect(0, 0, 240, 9, 0)
--ja 	label("きょり " .. math.floor(dist / 10) .. " m", 4, 1, 12)
--en 	label("DIST " .. math.floor(dist / 10) .. " m", 4, 1, 12)
--ja 	label("はやさ " .. math.floor(speed * 40) .. " km/h", 100, 1, 11)
--en 	label("SPEED " .. math.floor(speed * 40) .. " km/h", 100, 1, 11)
	if state == "crash" then
--ja 		label("クラッシュ!", 92, 56, 2)
--en 		label("CRASH!", 100, 56, 2)
--ja 		label("ベスト " .. best .. " m   Z で もういちど", 52, 70, 12)
--en 		label("BEST " .. best .. " m   Press Z to retry", 52, 70, 12)
	end
end
