-- title:  Tutorial
-- author: (your name)
--ja -- desc:   はじめての ゲームづくり
--en -- desc:   your first game
-- script: lua

--ja -- ================================
--ja --   チュートリアル: はじめての ゲームづくり
--ja -- ================================
--ja -- この コードは、ちいさな ゲームです。 うえから じゅんばんに よみながら、
--ja -- すうじを かえて、 Ctrl+R で ためして みましょう。 (Esc で コードに もどる)
--ja --
--ja --   やじるし: うごく        ほしに さわると てんすうが ふえる
--ja --
--ja -- 「--」から はじまる ぎょうは、せつめい(コメント)です。 ゲームには えいきょう しません。
--ja -- キーの つかいかた:  F1 コード / F2 え / F3 マップ / F4 こうかおん / F5 おんがく
--en -- ================================
--en --   TUTORIAL: your first game
--en -- ================================
--en -- This code is a tiny game. Read it from the top, change the numbers
--en -- and try it with Ctrl+R. (Press Esc to come back to the code.)
--en --
--en --   Arrows: move        touch the star to score
--en --
--en -- Lines that start with "--" are comments (explanations). They do not affect the game.
--en -- Keys:  F1 code / F2 sprites / F3 map / F4 sound effects / F5 music

--ja -- --------------------------------
--ja -- レッスン 1: がめんに もじを だす(print)と、がめんを ぬる(cls)
--ja -- --------------------------------
--ja -- print("もじ", よこ, たて, いろ) で、もじを だします。
--ja -- いろは 0 から 15 の ばんごう(F2 の したの パレット)。 よこは 0-239、たては 0-135。
--ja -- cls(いろ) は、がめんを ひとつの いろで ぬりつぶします。(まいかい さいしょに よぶ)
--ja -- ためそう: いろの すうじを 1 から 8 に かえて みよう。
--en -- --------------------------------
--en -- LESSON 1: show text with print, and clear the screen with cls
--en -- --------------------------------
--en -- print("text", x, y, color) draws text. Colors are numbers 0-15 (the palette at the bottom of F2).
--en -- x is 0-239 and y is 0-135. cls(color) fills the whole screen with one color (call it first every frame).
--en -- Try it: change the color numbers to something between 1 and 8.

--ja -- --------------------------------
--ja -- レッスン 2: へんすう(すうじを しまっておく はこ)
--ja -- --------------------------------
--ja -- local なまえ = あたい で、すうじや もじを はこに いれて おけます。
--ja -- x, y は じぶんの いち。 score は てんすう。 t は じかん(フレームの かず)。
--ja -- ためそう: x, y の はじめの すうじを かえると、スタートの いちが かわる。
--en -- --------------------------------
--en -- LESSON 2: variables (boxes that hold numbers)
--en -- --------------------------------
--en -- local name = value keeps a number or text in a box.
--en -- x, y is your position, score is the score, t counts the frames.
--en -- Try it: change the first numbers of x, y to change the starting position.
local x, y = 112, 80
local score = 0
local t = 0

--ja -- ほしの いち。 {x = ..., y = ...} は、2 つの すうじを まとめた はこ。
--en -- the position of the star. {x = ..., y = ...} is a box that holds two numbers.
local star = {x = 40, y = 40}

--ja -- --------------------------------
--ja -- レッスン 3: TIC() は 1 びょうに 60 かい よばれる
--ja -- --------------------------------
--ja -- ゲームの うごきは、ぜんぶ この TIC() の なかに かきます。
--ja -- TIC() は 1 びょうに 60 かい じどうで よばれるので、すこしずつ うごかすと アニメに なります。
--en -- --------------------------------
--en -- LESSON 3: TIC() is called 60 times a second
--en -- --------------------------------
--en -- Everything the game does goes inside TIC(). It runs 60 times a second,
--en -- so moving a little each time makes an animation.
--ja -- おんがく: F5 で つくった きょく(0 ばん)を ながす。 とめるときは music() と かく
--en -- music: plays track 0 made in the music editor (F5). Call music() to stop it.
local music_on = false

function TIC()
	if not music_on then music_on = true; music(0) end
	t = t + 1                               --ja -- t を 1 ずつ ふやす(じかんが すすむ)
	--en -- t goes up by 1 (time passes)

	--ja -- --------------------------------
	--ja -- レッスン 4: ボタンで うごかす(btn)
	--ja -- --------------------------------
	--ja -- btn(0) うえ / btn(1) した / btn(2) ひだり / btn(3) みぎ。 おして いるあいだ true に なる。
	--ja -- if ... then ... end は 「もし ...なら ...する」。 y を へらすと うえに うごく。
	--ja -- ためそう: 1 を 2 に かえると、はやく うごく。
	--en -- --------------------------------
	--en -- LESSON 4: move with the buttons (btn)
	--en -- --------------------------------
	--en -- btn(0) up / btn(1) down / btn(2) left / btn(3) right. It is true while the button is held.
	--en -- if ... then ... end means "if ... then do ...". Making y smaller moves up.
	--en -- Try it: change 1 to 2 to move faster.
	if btn(0) then y = y - 1 end
	if btn(1) then y = y + 1 end
	if btn(2) then x = x - 1 end
	if btn(3) then x = x + 1 end

	--ja -- がめんの そとに でない ように する(math.max は おおきい ほう、math.min は ちいさい ほう)
	--en -- keep it on the screen (math.max picks the bigger, math.min the smaller)
	x = math.max(0, math.min(x, 232))
	y = math.max(10, math.min(y, 128))

	--ja -- --------------------------------
	--ja -- レッスン 5: あたりはんてい と てんすう
	--ja -- --------------------------------
	--ja -- じぶんと ほしの いちが ちかかったら(8 ドットより ちいさい)、ふれた ことに する。
	--ja -- math.abs は プラスマイナスを とった すうじ。 math.random(a, b) は a から b の ランダムな すうじ。
	--ja -- ためそう: 8 を 16 に かえると、ふれやすく なる。 score + 1 を score + 10 に かえると?
	--en -- --------------------------------
	--en -- LESSON 5: hit detection and the score
	--en -- --------------------------------
	--en -- If you and the star are closer than 8 dots, you touched it.
	--en -- math.abs drops the minus sign. math.random(a, b) gives a random number from a to b.
	--en -- Try it: change 8 to 16 to touch it more easily. What about score + 10?
	if math.abs(x - star.x) < 8 and math.abs(y - star.y) < 8 then
		score = score + 1
		star.x = math.random(8, 224)
		star.y = math.random(20, 120)

		--ja -- --------------------------------
		--ja -- レッスン 6: おとを ならす(sfx)
		--ja -- --------------------------------
		--ja -- sfx(ばんごう, "おんかい", ながさ) で F4 で つくった おとを ならす。 0 ばんは コイン。
		--ja -- ためそう: "E-6" を "C-4" に かえると ひくい おとに なる。 F4 で おと じたいも かえられる。
		--en -- --------------------------------
		--en -- LESSON 6: play a sound (sfx)
		--en -- --------------------------------
		--en -- sfx(number, "note", length) plays a sound made in F4. Number 0 is a coin sound.
		--en -- Try it: change "E-6" to "C-4" for a lower note. You can edit the sound itself in F4.
		sfx(0, "E-6", 12)
	end

	--ja -- --------------------------------
	--ja -- レッスン 7: え(スプライト)を だす(spr)
	--ja -- --------------------------------
	--ja -- spr(ばんごう, よこ, たて, すきまの いろ) で、F2 で かいた えを だします。
	--ja -- 「すきまの いろ」の 0 は、0 ばんの いろを とうめいに する、という いみ。
	--ja -- ほしの え(1 ばん)は、 t を つかって ゆらゆら させて います。 math.sin は なみの ような すうじ。
	--ja -- ためそう: F2 で 16 ばんの えを かきかえて みよう!
	--en -- --------------------------------
	--en -- LESSON 7: draw pictures (spr)
	--en -- --------------------------------
	--en -- spr(number, x, y, colorkey) draws a picture drawn in F2. A colorkey of 0 makes color 0 transparent.
	--en -- The star (number 1) bobs up and down using t. math.sin gives a wave-like number.
	--en -- Try it: redraw picture number 16 in F2!
	cls(1)
--ja 	print("チュートリアル:  F1 で コードを よんで みよう", 6, 2, 12, true)
--en 	print("TUTORIAL:  read the code with F1", 6, 2, 12, true)
	spr(1, star.x, star.y + math.sin(t / 10) * 2, 0)
	spr(16, x, y, 0)

	--ja -- てんすうを ひだりうえに だす。 ".." は もじと すうじを つなぐ。
	--en -- show the score at the top. ".." joins text and numbers.
--ja 	print("てんすう " .. score, 6, 126, 11, true)
--en 	print("SCORE " .. score, 6, 126, 11, true)

	--ja -- --------------------------------
	--ja -- つぎの ステップ(チャレンジ)
	--ja -- --------------------------------
	--ja --  1. ほしを 2 つに ふやして みよう(star2 を つくる)。
	--ja --  2. 30 びょうの せいげんじかんを つけて みよう(t を 60 で わると びょうに なる)。
	--ja --  3. F3 の マップで かべを つくって、あたりはんてい(fget)を しらべよう。
	--ja --  4. ほかの テンプレート(アクション・シューティング など)の コードも、よんで みよう!
	--en -- --------------------------------
	--en -- NEXT STEPS (challenges)
	--en -- --------------------------------
	--en --  1. Add a second star (make a star2).
	--en --  2. Add a 30 second time limit (t divided by 60 is seconds).
	--en --  3. Build walls with the map editor (F3) and look up fget to collide with them.
	--en --  4. Read the code of the other templates (action, shooter ...) too!
end
