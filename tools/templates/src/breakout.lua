-- title:  Breakout
-- author: (your name)
--ja -- desc:   ブロックくずし
--en -- desc:   breakout
-- script: lua

--ja -- ===== ブロックくずし のテンプレート =====
--ja -- ひだり・みぎ: パドルを うごかす   Z: ボールを だす
--ja -- ボールを うちかえして、ブロックを ぜんぶ くずそう。 ボールが したに おちると のこりが へる。
--ja -- ためしかた: Ctrl+R で じっこう。 COLS, ROWS を かえると ブロックの かずが かわる。
--en -- ===== Breakout template =====
--en -- Left/Right: move the paddle   Z: launch the ball
--en -- Bounce the ball back and break every block. You lose a life when the ball falls.
--en -- Run it with Ctrl+R. Change COLS and ROWS to change the number of blocks.

--ja -- ---- せってい ----
--en -- ---- settings ----
--ja -- COLS, ROWS = ブロックの かず(よこ, たて) / PW = パドルの はば / LIVES = のこり
--en -- COLS, ROWS = number of blocks (across, down) / PW = paddle width / LIVES = starting lives
local COLS, ROWS, PW, LIVES = 12, 5, 28, 3
local BW, BH = 20, 8                      --ja -- ブロック 1 つの おおきさ
--en -- size of one block
local PY = 124                            --ja -- パドルの たかさ
--en -- height of the paddle

local paddle, ball, bricks, score, lives, level, state, t, left

local ROW_COLOR = {2, 3, 4, 5, 11, 10, 9}

local function label(text, x, y, c)
	print(text, x + 1, y + 1, 0, true)
	print(text, x, y, c, true)
end

local function build_bricks()
	bricks, left = {}, 0
	for r = 0, ROWS - 1 do
		for c = 0, COLS - 1 do
			bricks[#bricks + 1] = {x = c * BW, y = 16 + r * (BH + 1), color = ROW_COLOR[r % #ROW_COLOR + 1], alive = true, pts = (ROWS - r) * 10}
			left = left + 1
		end
	end
end

--ja -- ボールを パドルの うえに のせる
--en -- put the ball on the paddle
local function serve()
	ball = {x = paddle.x + PW / 2, y = PY - 4, vx = 0, vy = 0, stuck = true}
end

local function reset()
	paddle = {x = 106}
	score, lives, level, state, t = 0, LIVES, 1, "play", 0
	build_bricks()
	serve()
end

local function update()
	t = t + 1
	if btn(2) then paddle.x = paddle.x - 3 end
	if btn(3) then paddle.x = paddle.x + 3 end
	paddle.x = math.max(0, math.min(paddle.x, 240 - PW))

	if ball.stuck then
		ball.x, ball.y = paddle.x + PW / 2, PY - 4
		if btnp(4) then
			local speed = 1.8 + level * 0.25
			ball.vx, ball.vy, ball.stuck = speed * 0.5, -speed, false
			sfx(0, "C-6", 6, 0)
		end
		return
	end

	ball.x, ball.y = ball.x + ball.vx, ball.y + ball.vy

	--ja -- かべ・てんじょうで はねかえる
	--en -- bounce off the walls and the ceiling
	if ball.x < 2 then ball.x, ball.vx = 2, -ball.vx; sfx(0, "E-5", 4, 0) end
	if ball.x > 238 then ball.x, ball.vx = 238, -ball.vx; sfx(0, "E-5", 4, 0) end
	if ball.y < 11 then ball.y, ball.vy = 11, -ball.vy; sfx(0, "E-5", 4, 0) end

	--ja -- パドルで はねかえる。あたった ばしょで、はねかえる かくどが かわる
	--en -- bounce off the paddle; the angle depends on where it hits
	if ball.vy > 0 and ball.y >= PY - 2 and ball.y <= PY + 3 and ball.x >= paddle.x - 2 and ball.x <= paddle.x + PW + 2 then
		local off = (ball.x - (paddle.x + PW / 2)) / (PW / 2)
		local speed = math.sqrt(ball.vx ^ 2 + ball.vy ^ 2)
		ball.vx = off * speed * 0.8
		ball.vy = -math.sqrt(math.max(speed ^ 2 - ball.vx ^ 2, 1))
		sfx(1, "A-5", 5, 0)
	end

	--ja -- ブロックに あたったら、ブロックを けして、はねかえる
	--en -- hit a block: remove it and bounce
	for _, b in ipairs(bricks) do
		if b.alive and ball.x > b.x - 2 and ball.x < b.x + BW + 2 and ball.y > b.y - 2 and ball.y < b.y + BH + 2 then
			b.alive = false
			left = left - 1
			score = score + b.pts
			local dx = math.min(ball.x - (b.x - 2), b.x + BW + 2 - ball.x)
			local dy = math.min(ball.y - (b.y - 2), b.y + BH + 2 - ball.y)
			if dx < dy then ball.vx = -ball.vx else ball.vy = -ball.vy end
			sfx(2, "C-6", 6, 1)
			break
		end
	end

	if left == 0 then
		level = level + 1
		build_bricks()
		serve()
		sfx(3, "E-6", 30, 1)
	end

	if ball.y > 136 then
		lives = lives - 1
		sfx(4, "C-3", 30, 1)
		if lives <= 0 then state = "over" else serve() end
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

	cls(15)
	for _, b in ipairs(bricks) do
		if b.alive then
			rect(b.x + 1, b.y, BW - 2, BH, b.color)
			rect(b.x + 1, b.y, BW - 2, 1, 12)
		end
	end
	rect(paddle.x, PY, PW, 4, 12)
	rect(paddle.x, PY + 3, PW, 1, 13)
	circ(ball.x, ball.y, 2, 4)

	rect(0, 0, 240, 9, 0)
--ja 	label("てんすう " .. score, 4, 1, 12)
--en 	label("SCORE " .. score, 4, 1, 12)
--ja 	label("レベル " .. level, 100, 1, 11)
--en 	label("LEVEL " .. level, 100, 1, 11)
	for i = 1, lives do circ(240 - i * 9, 4, 2, 4) end
	if ball.stuck and state == "play" and t % 60 < 40 then
--ja 		label("Z で スタート", 88, 90, 12)
--en 		label("Press Z to start", 80, 90, 12)
	end
	if state == "over" then
--ja 		label("ゲーム オーバー", 80, 70, 2)
--en 		label("GAME OVER", 92, 70, 2)
	end
end
