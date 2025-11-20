local lg = love.graphics
local floor = math.floor

local W, H = 800, 600
local state = "startup"
local score = 0
local duration = 30
local timeLeft = duration
local spawnDelay = 0.8
local spawnTimer = 0
local targets = {}
local highscore = 0
local saveFile = "pulseaim_save.txt"

local shop = {
	items = {
		{name = "Score +0.5", cost = 100, effect = 0.5, bought = 0},
		{name = "Score +1.5", cost = 400, effect = 1.5, bought = 0},
		{name = "Spawn slower (-10%)", cost = 200, effect = 0.9, bought = 0}
	},
	scoreMultiplier = 1.0
}

local settings = {fullscreen = true}
local audioOn = true
local audioVolume = 0.45

local bgStars = {}
local starCount = 120
local titlePulse = 0

local buttons = {
	start = {w = 240, h = 48, text = "Start"},
	shop = {w = 240, h = 48, text = "Shop"},
	settings = {w = 240, h = 48, text = "Settings"},
	quit = {w = 240, h = 48, text = "Quit"}
}
local confirmQuit = {visible = false, prevState = nil}

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end

local function updateButtons()
	buttons.start.x = W*0.5 - buttons.start.w/2; buttons.start.y = H*0.40
	buttons.shop.x = W*0.5 - buttons.shop.w/2;   buttons.shop.y = H*0.50
	buttons.settings.x = W*0.5 - buttons.settings.w/2; buttons.settings.y = H*0.60
	buttons.quit.x = W*0.5 - buttons.quit.w/2;   buttons.quit.y = H*0.70
end

local function regenerateStars()
	bgStars = {}
	for i=1,starCount do
		bgStars[i] = {x = love.math.random()*W, y = love.math.random()*H, s = love.math.random(0.6,2.4), vx = love.math.random(-20,20)}
	end
end

local function loadSave()
	local ok, data = pcall(love.filesystem.read, saveFile)
	if ok and data and #data > 0 then
		local parts = {}
		for p in data:gmatch("[^,]+") do parts[#parts+1] = p end
		highscore = tonumber(parts[1]) or highscore
		shop.scoreMultiplier = tonumber(parts[2]) or shop.scoreMultiplier
		settings.fullscreen = parts[3] == "1"
		local idx = 4
		for i=1,#shop.items do
			shop.items[i].bought = tonumber(parts[idx]) or 0
			idx = idx + 1
		end
		for i=1,#shop.items do
			for k=1,shop.items[i].bought do
				shop.items[i].cost = math.floor(shop.items[i].cost * 1.5)
			end
		end
	end
end

local function saveSave()
	local parts = {tostring(highscore), tostring(shop.scoreMultiplier), settings.fullscreen and "1" or "0"}
	for i=1,#shop.items do parts[#parts+1] = tostring(shop.items[i].bought) end
	love.filesystem.write(saveFile, table.concat(parts, ","))
end

local musicFilePaths = {}
local musicPlaylist = {}
local currentMusicIndex = 0
local currentMusic = nil
local musicPlaying = false
local launchPlaying = false
local launchTimer = 0
local startupPlaying = false
local startupTimer = 0

local bgmFilePath = nil
local bgm = nil
local sfx_hit = nil
local sfx_buy = nil
local sfx_click = nil
local sfx_launch = nil

local function playSfx(src)
	if not audioOn then return end
	if src then
		if src:isPlaying() then src:stop() end
		src:setVolume(audioVolume)
		src:play()
		return
	end
end

local function loadMusicPlaylist()
	musicFilePaths = {}
	musicPlaylist = {}
	local provided = {
		"bgm/SXYGX, ACIGODE, LANCELOT - LOOP [NCS Release].mp3",
		"bgm/Xaron - Out Loud [NCS Release].mp3",
		"bgm/Warriyo, Rameses B - Mortals (Rameses B Remix) [NCS Release].mp3",
		"bgm/waera - harinezumi [NCS Release].mp3"
	}
	for _, path in ipairs(provided) do
		if love.filesystem.getInfo(path) then
			table.insert(musicFilePaths, path)
			local src = love.audio.newSource(path, "stream")
			src:setLooping(false)
			table.insert(musicPlaylist, src)
		end
	end
end

local function spawnTarget()
	local r = love.math.random(18, 40)
	local x = love.math.random(r, W - r)
	local y = love.math.random(r, H - r)
	local dx = love.math.random() * 200 - 100
	local dy = love.math.random() * 200 - 100
	if math.abs(dx) < 40 then dx = dx < 0 and -60 or 60 end
	if math.abs(dy) < 40 then dy = dy < 0 and -60 or 60 end
	local hue = love.math.random() * 360
	table.insert(targets, {x = x, y = y, r = r, dx = dx, dy = dy, hue = hue, born = love.timer.getTime()})
end

function love.load()
	love.window.setMode(W, H, {resizable=false, vsync=true})
	love.window.setTitle("PulseAim")
	love.window.setFullscreen(true)
	love.math.setRandomSeed(os.time())
	loadSave()
	W, H = love.graphics.getDimensions()
	updateButtons()
	regenerateStars()

	titleFont = love.graphics.newFont(44)
	uiFont = love.graphics.newFont(18)
	smallFont = love.graphics.newFont(12)

	loadMusicPlaylist()

	if love.filesystem.getInfo("bgm/click.mp3") then
		sfx_click = love.audio.newSource("bgm/click.mp3", "static")
		sfx_click:setVolume(audioVolume)
	end
	if love.filesystem.getInfo("bgm/game-launched.mp3") then
		sfx_launch = love.audio.newSource("bgm/game-launched.mp3", "static")
		sfx_launch:setVolume(audioVolume)
	end

	if not sfx_hit and love.filesystem.getInfo("assets/sfx/hit.wav") then sfx_hit = love.audio.newSource("assets/sfx/hit.wav","static")
		sfx_hit:setVolume(audioVolume)
	elseif not sfx_hit and love.filesystem.getInfo("assets/sfx/hit.mp3") then sfx_hit = love.audio.newSource("assets/sfx/hit.mp3","static")
		sfx_hit:setVolume(audioVolume)
	end

	if not sfx_buy and love.filesystem.getInfo("assets/sfx/buy.wav") then sfx_buy = love.audio.newSource("assets/sfx/buy.wav","static")
		sfx_buy:setVolume(audioVolume)
	elseif not sfx_buy and love.filesystem.getInfo("assets/sfx/buy.mp3") then sfx_buy = love.audio.newSource("assets/sfx/buy.mp3","static")
		sfx_buy:setVolume(audioVolume)
	end

	if settings.fullscreen then
		love.window.setFullscreen(true)
		W, H = love.graphics.getDimensions()
		updateButtons()
		regenerateStars()
	end

	if audioOn and sfx_launch then
		playSfx(sfx_launch)
		startupPlaying = true
		startupTimer = sfx_launch:getDuration() or 0
	else
		state = "menu"
		if audioOn and #musicPlaylist > 0 then
			currentMusicIndex = 1
			currentMusic = musicPlaylist[1]
			currentMusic:setVolume(audioVolume)
			if currentMusic then currentMusic:play(); musicPlaying = true end
		end
	end
end

function love.resize(w, h)
	W, H = w, h
	updateButtons()
	regenerateStars()
end

function love.update(dt)
	if titlePulse then titlePulse = titlePulse + dt*2 end
	for i,st in ipairs(bgStars) do
		st.x = st.x + st.vx * dt * (st.s*0.9)
		st.y = st.y + st.s * dt * 6
		if st.x < -10 then st.x = W + 10 end
		if st.x > W + 10 then st.x = -10 end
		if st.y > H + 8 then st.y = -8; st.x = love.math.random()*W end
	end

	if startupPlaying then
		startupTimer = startupTimer - dt
		if startupTimer <= 0 then
			startupPlaying = false
			state = "menu"
			if audioOn and #musicPlaylist > 0 then
				currentMusicIndex = 1
				currentMusic = musicPlaylist[1]
				currentMusic:setVolume(audioVolume)
				if currentMusic then currentMusic:play(); musicPlaying = true end
			end
		end
	end

	if launchPlaying then
		launchTimer = launchTimer - dt
		if launchTimer <= 0 then
			launchPlaying = false
			if #musicPlaylist > 0 and audioOn then
				currentMusicIndex = 1
				currentMusic = musicPlaylist[currentMusicIndex]
				currentMusic:setVolume(audioVolume)
				if currentMusic then currentMusic:play(); musicPlaying = true end
			end
		end
	end

	if musicPlaying and #musicPlaylist > 0 then
		if currentMusic and not currentMusic:isPlaying() then
			currentMusicIndex = currentMusicIndex + 1
			if currentMusicIndex > #musicPlaylist then currentMusicIndex = 1 end
			currentMusic = musicPlaylist[currentMusicIndex]
			currentMusic:setVolume(audioVolume)
			if currentMusic and audioOn then currentMusic:play() end
		end
	end

	if state == "playing" then
		timeLeft = math.max(0, timeLeft - dt)
		if timeLeft == 0 then
			state = "gameover"
			if score > highscore then highscore = score end
			saveSave()
		end
		spawnTimer = spawnTimer - dt
		if spawnTimer <= 0 then
			spawnTarget()
			spawnTimer = spawnDelay
			spawnDelay = math.max(0.25, spawnDelay - 0.01)
		end
		for i, t in ipairs(targets) do
			t.x = t.x + t.dx * dt
			t.y = t.y + t.dy * dt
			if t.x - t.r < 0 then t.x = t.r; t.dx = -t.dx end
			if t.x + t.r > W then t.x = W - t.r; t.dx = -t.dx end
			if t.y - t.r < 0 then t.y = t.r; t.dy = -t.dy end
			if t.y + t.r > H then t.y = H - t.r; t.dy = -t.dy end
		end
	end
end

local function pointInCircle(px, py, cx, cy, r)
	local dx, dy = px - cx, py - cy
	return dx*dx + dy*dy <= r*r
end

function love.mousepressed(x, y, button)
	if button ~= 1 then return end
	playSfx(sfx_click)

	if confirmQuit.visible then
		local cx, cy, cw, ch = W*0.5-180, H*0.5-48, 360, 96
		local by = cy + 48
		local yesRect = {cx+16, by, 160, 36}
		local noRect = {cx+cw-16-160, by, 160, 36}
		if x > yesRect[1] and x < yesRect[1]+yesRect[3] and y > yesRect[2] and y < yesRect[2]+yesRect[4] then
			love.event.quit()
		elseif x > noRect[1] and x < noRect[1]+noRect[3] and y > noRect[2] and y < noRect[2]+noRect[4] then
			confirmQuit.visible = false
			state = confirmQuit.prevState or "menu"
		end
		return
	end

	if state == "menu" then
		for k,b in pairs(buttons) do
			if x > b.x and x < b.x + b.w and y > b.y and y < b.y + b.h then
				if k == "start" then
					state = "playing"
					score = 0
					timeLeft = duration
					targets = {}
					spawnDelay = 0.8
					spawnTimer = 0.1
					if #musicPlaylist > 0 and audioOn then
						currentMusicIndex = 1
						currentMusic = musicPlaylist[1]
						currentMusic:setVolume(audioVolume)
						currentMusic:play()
						musicPlaying = true
					end
				elseif k == "shop" then
					state = "shop"
				elseif k == "settings" then
					state = "settings"
				elseif k == "quit" then
					confirmQuit.visible = true
					confirmQuit.prevState = "menu"
				end
				return
			end
		end
		state = "playing"
		score = 0
		timeLeft = duration
		targets = {}
		spawnDelay = 0.8
		spawnTimer = 0.1
		if #musicPlaylist > 0 and audioOn then
			currentMusicIndex = 1
			currentMusic = musicPlaylist[1]
			currentMusic:setVolume(audioVolume)
			currentMusic:play()
			musicPlaying = true
		end
	elseif state == "playing" then
		for i = #targets, 1, -1 do
			local t = targets[i]
			if pointInCircle(x, y, t.x, t.y, t.r) then
				local age = love.timer.getTime() - t.born
				local base = math.floor(100 * (40 / t.r))
				local bonus = math.max(0, math.floor(50 - age*10))
				local gained = math.floor((base + bonus) * shop.scoreMultiplier)
				score = score + gained
				playSfx(sfx_hit)
				table.remove(targets, i)
				spawnTarget()
				break
			end
		end
	elseif state == "shop" then
		local startX, startY = 80, 120
		local w, h = W-160, 48
		for i=1,#shop.items do
			local it = shop.items[i]
			local ix, iy = startX, startY + (i-1)*(h+10)
			if x > ix and x < ix + w and y > iy and y < iy + h then
				if score >= it.cost then
					score = score - it.cost
					it.bought = it.bought + 1
					if it.name:find("Score") then
						shop.scoreMultiplier = shop.scoreMultiplier + it.effect
					elseif it.name:find("Spawn") then
						spawnDelay = spawnDelay / it.effect
					end
					it.cost = math.floor(it.cost * 1.5)
					playSfx(sfx_buy)
					saveSave()
				end
			end
		end
	elseif state == "settings" then
		local fx = {x = W*0.5-120, y = H*0.45, w = 240, h = 48}
		if x > fx.x and x < fx.x + fx.w and y > fx.y and y < fx.y + fx.h then
			settings.fullscreen = not settings.fullscreen
			love.window.setFullscreen(settings.fullscreen)
			W, H = love.graphics.getDimensions()
			updateButtons()
			regenerateStars()
			saveSave()
		end
	elseif state == "gameover" then
		state = "menu"
		if currentMusic then currentMusic:stop() end
		musicPlaying = false
	end
end

function love.keypressed(key)
	if key == "escape" then
		if confirmQuit.visible then
			confirmQuit.visible = false
			state = confirmQuit.prevState or "menu"
		else
			if state ~= "menu" then
				state = "menu"
				if currentMusic then currentMusic:pause() end
			end
		end
	end
	if key == "a" and state == "playing" then
		confirmQuit.visible = true
		confirmQuit.prevState = "playing"
	end
	if key == "m" then
		audioOn = not audioOn
		if musicPlaying and currentMusic then
			if audioOn then
				currentMusic:setVolume(audioVolume)
				currentMusic:play()
			else
				currentMusic:pause()
			end
		elseif audioOn and not musicPlaying and #musicPlaylist > 0 then
			currentMusicIndex = 1
			currentMusic = musicPlaylist[1]
			if currentMusic then
				currentMusic:setVolume(audioVolume)
				currentMusic:play()
				musicPlaying = true
			end
		end
		saveSave()
	end
	if key == "space" then
		if state == "menu" then
			state = "playing"
			score = 0
			timeLeft = duration
			targets = {}
			spawnDelay = 0.8
			spawnTimer = 0.1
		elseif state == "gameover" then
			state = "playing"
		 score = 0
		 timeLeft = duration
		 targets = {}
		 spawnDelay = 0.8
		 spawnTimer = 0.1
		end
	end
	if key == "r" and state == "gameover" then
		state = "playing"
		score = 0
		timeLeft = duration
		targets = {}
		spawnDelay = 0.8
		spawnTimer = 0.1
	end
end

local function drawConfirm()
	local g = love.graphics
	g.setColor(0,0,0,0.6)
	g.rectangle("fill", 0, 0, W, H)
	local cx, cy, cw, ch = W*0.5-180, H*0.5-48, 360, 96
	g.setColor(0.18,0.18,0.18,1)
	g.rectangle("fill", cx, cy, cw, ch, 8, 8)
	g.setColor(1,1,1,1)
	g.printf("Are you sure you want to quit?", cx, cy+12, cw, "center")
	local by = cy + 48
	g.setColor(0.14,0.45,0.75,1)
	g.rectangle("fill", cx+16, by, 160, 36, 6, 6)
	g.rectangle("fill", cx+cw-16-160, by, 160, 36, 6, 6)
	g.setColor(1,1,1,1)
	g.printf("Yes", cx+16, by+8, 160, "center")
	g.printf("No", cx+cw-16-160, by+8, 160, "center")
end

function drawBackground()
	local g = love.graphics
	local g1 = {0.06,0.06,0.12}
	local g2 = {0.10,0.08,0.18}
	local t = (math.sin(titlePulse*0.9)+1)/2
	g.setColor(g1[1]*(1-t)+g2[1]*t, g1[2]*(1-t)+g2[2]*t, g1[3]*(1-t)+g2[3]*t)
	g.rectangle("fill", 0, 0, W, H)
	for _,st in ipairs(bgStars) do
		local alpha = 0.2 + (st.s/2)
		g.setColor(1,1,1,alpha)
		g.circle("fill", st.x, st.y, 1.2*st.s)
	end
	g.setColor(1,1,1,0.08)
	for i=1,6 do
		g.circle("line", W*0.5, -H*0.2, i*(H*0.6 + math.sin(titlePulse+i)*8))
	end
end

function drawTarget(t)
	love.graphics.setColor(0.1, 0.1, 0.1, 1)
	love.graphics.circle("fill", t.x, t.y, t.r + 4)
	local h = (t.hue % 360) / 60
	local c = 1
	local x = 1 - math.abs((h % 2) - 1)
	local rr, gg, bb
	if h < 1 then rr, gg, bb = c, x, 0
	elseif h < 2 then rr, gg, bb = x, c, 0
	elseif h < 3 then rr, gg, bb = 0, c, x
	elseif h < 4 then rr, gg, bb = 0, x, c
	elseif h < 5 then rr, gg, bb = x, 0, c
	else rr, gg, bb = c, 0, x end
	love.graphics.setColor(rr, gg, bb, 1)
	love.graphics.circle("fill", t.x, t.y, t.r)
	love.graphics.setColor(1,1,1,1)
	love.graphics.setLineWidth(2)
	love.graphics.circle("line", t.x, t.y, t.r)
end

function love.draw()
	drawBackground()
	if state == "background" then
		return
	end

	W, H = love.graphics.getDimensions()
	updateButtons()

	if not titleFont then titleFont = love.graphics.newFont(44) end
	if not uiFont then uiFont = love.graphics.newFont(18) end
	if not smallFont then smallFont = love.graphics.newFont(12) end

	love.graphics.setColor(1,1,1,1)
	if state == "startup" or state == "menu" then
		love.graphics.setFont(titleFont)
		love.graphics.setColor(0,0,0,0.55)
		love.graphics.printf("PulseAim", 4, H*0.14 + math.sin(titlePulse)*6 + 6, W, "center")
		love.graphics.setColor(1,1,1,1)
		love.graphics.printf("PulseAim", 0, H*0.14 + math.sin(titlePulse)*6, W, "center")

		if state == "menu" then
			love.graphics.setFont(uiFont)
			for _,b in pairs(buttons) do
				b.x = clamp(b.x, 24, W - b.w - 24)
				b.y = clamp(b.y, 80, H - b.h - 80)
				love.graphics.setColor(0,0,0,0.35)
				love.graphics.rectangle("fill", b.x+4, b.y+4, b.w, b.h, 8, 8)
				love.graphics.setColor(0.18,0.18,0.18,1)
				love.graphics.rectangle("fill", b.x, b.y, b.w, b.h, 8, 8)
				love.graphics.setColor(0.1,0.8,1,1)
				love.graphics.setLineWidth(2)
				love.graphics.rectangle("line", b.x, b.y, b.w, b.h, 8, 8)
				love.graphics.setColor(1,1,1,1)
				love.graphics.printf(b.text, b.x, b.y + (b.h/2 - 8), b.w, "center")
			end

			love.graphics.setFont(smallFont)
			love.graphics.setColor(1,1,1,0.85)
			love.graphics.printf("Highscore: "..tostring(highscore), 0, H*0.82, W, "center")
			local musicText = audioOn and "Music: On (M to toggle)" or "Music: Off (M to toggle)"
			love.graphics.printf(musicText, 0, H*0.88, W, "center")
		end

	elseif state == "playing" then
		for _, t in ipairs(targets) do drawTarget(t) end
		love.graphics.setColor(1,1,1,1)
		love.graphics.printf("Score: "..tostring(score), 10, 10, W, "left")
		love.graphics.printf("Time: "..tostring(math.floor(timeLeft)).."s", -10, 10, W, "right")
		love.graphics.printf("High: "..tostring(highscore), 10, 30, W, "left")
		love.graphics.printf("Multiplier: x"..string.format("%.2f", shop.scoreMultiplier), 10, 50, W, "left")
		love.graphics.printf("Press A to quit (confirm), M to toggle music", 0, H-30, W, "center")
	elseif state == "shop" then
		love.graphics.printf("Shop", 0, 40, W, "center")
		local startX, startY = 80, 120
		local w, h = W-160, 48
		for i=1,#shop.items do
			local it = shop.items[i]
			local ix, iy = startX, startY + (i-1)*(h+10)
			love.graphics.setColor(0.18,0.18,0.18,1)
			love.graphics.rectangle("fill", ix, iy, w, h, 6, 6)
			love.graphics.setColor(1,1,1,1)
			love.graphics.print(it.name.." - Cost: "..tostring(it.cost).." - Bought: "..tostring(it.bought), ix+12, iy+12)
		end
		love.graphics.printf("Click an item to buy. Esc to quit. Space to start.", 0, H-40, W, "center")
	elseif state == "settings" then
		love.graphics.printf("Settings", 0, 40, W, "center")
		local fx = {x = W*0.5-120, y = H*0.45, w = 240, h = 48}
		love.graphics.setColor(0.18,0.18,0.18,1)
		love.graphics.rectangle("fill", fx.x, fx.y, fx.w, fx.h, 6, 6)
		love.graphics.setColor(1,1,1,1)
		local txt = settings.fullscreen and "Fullscreen: On (click to toggle)" or "Fullscreen: Off (click to toggle)"
		love.graphics.printf(txt, fx.x, fx.y+12, fx.w, "center")
		love.graphics.printf("Press Esc to return to menu", 0, H-40, W, "center")
	elseif state == "gameover" then
		love.graphics.printf("Time's up!", 0, H*0.2, W, "center")
		love.graphics.printf("Score: "..tostring(score), 0, H*0.32, W, "center")
		love.graphics.printf("Highscore: "..tostring(highscore), 0, H*0.4, W, "center")
		love.graphics.printf("Click or press Space to return to menu. R to restart.", 0, H*0.52, W, "center")
	end

	if confirmQuit.visible then drawConfirm() end
end