-- ShoutShockwave in-game test (pzt TEST_FILES only, not shipped). One client, every scenario.
-- SFXTest.start() runs the scenarios as a coroutine on OnTick; SFXTest.poll() re-queues itself until done.
-- Results: "[SFXTest] PASS/FAIL/INFO" lines; failures also "[PZTest] FAIL". No error() (debugger freezes).

SFXTest = SFXTest or {}
local T = SFXTest
local F = function() return ShoutShockwave end

local function log(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
	print("[SFXTest] " .. table.concat(parts, " "))
end

local function check(ok, label, extra)
	if ok then T.pass = T.pass + 1 else T.fail = T.fail + 1 end
	log(ok and "PASS" or "FAIL", T.scenario or "", label, extra ~= nil and tostring(extra) or "")
	if not ok and PZTest and PZTest.fail then PZTest.fail("SFXTest " .. tostring(T.scenario) .. " " .. label .. " " .. tostring(extra or "")) end
	return ok
end

local function p() return getPlayer() end
local function yield() coroutine.yield() end
local function waitTicks(n) for _ = 1, n do yield() end end
local function near(a, b, eps) return a and b and math.abs(a - b) <= (eps or 0.01) end

-- protected test character, re-set every frame while the test runs
local function protect(on)
	local pl = p()
	if not pl then return end
	pl:setGodMod(on and not T.noGod) -- god mode resets endurance every frame
	pl:setInvisible(on)
	pl:setZombiesDontAttack(on)
	if pl.setGhostMode then pl:setGhostMode(on) end
end

local function setLevel(perk, n)
	local pl = p()
	pl:setPerkLevelDebug(perk, n)
	pcall(function() pl:getXp():setXPToLevel(perk, n) end)
end

local function setEndurance(v) p():getStats():set(CharacterStat.ENDURANCE, v) end
local function endurance() return p():getStats():get(CharacterStat.ENDURANCE) end

local function clearZombies()
	local list = getCell():getZombieList()
	for i = list:size() - 1, 0, -1 do
		local z = list:get(i)
		if z then z:removeFromSquare(); z:removeFromWorld() end
	end
end

local function spawnZombie(dx, dy, health)
	local pl = p()
	local list = addZombiesInOutfit(math.floor(pl:getX()) + dx, math.floor(pl:getY()) + dy, math.floor(pl:getZ()), 1, nil, 50)
	if not list or list:size() == 0 then return nil end
	local z = list:get(0)
	z:setX(math.floor(pl:getX()) + dx + 0.5); z:setY(math.floor(pl:getY()) + dy + 0.5)
	z:setLastX(z:getX()); z:setLastY(z:getY())
	if health then z:setHealth(health) end
	return z
end

local function hands(primary, secondary)
	local pl = p()
	pl:getInventory():clear()
	pl:setPrimaryHandItem(nil); pl:setSecondaryHandItem(nil)
	if primary then local it = pl:getInventory():AddItem(primary); pl:setPrimaryHandItem(it) end
	if secondary then local it = pl:getInventory():AddItem(secondary); pl:setSecondaryHandItem(it) end
end

local function centre()
	local pl = p()
	local x, y = math.floor(pl:getX()) + 0.5, math.floor(pl:getY()) + 0.5
	pl:setX(x); pl:setY(y); pl:setLastX(x); pl:setLastY(y)
end

local function voiceXP() return p():getXp():getXP(Perks.Shout) end

-- shout through the hooked IsoPlayer:Callout like the Q key does
local function shout()
	p():setCanShout(true)
	p():Callout(true)
end

local function reset(voice, str, fit)
	F().overrides = {}
	hands(nil, nil)
	p():setSneaking(false)
	clearZombies()
	setLevel(Perks.Shout, voice or 0)
	setLevel(Perks.Strength, str or 5)
	setLevel(Perks.Fitness, fit or 5)
	setEndurance(1.0)
	centre()
end

------------------------------------------------------------------ scenarios

local function sInstall()
	T.scenario = "install"
	check(F() ~= nil and F().installed, "Callout hook installed")
	check(Perks.Shout ~= nil, "Perks.Shout exists")
	if Perks.Shout then
		local okP, parent = pcall(function() return Perks.Shout:getParent() end)
		check(okP and parent == Perks.PhysicalCategory, "Voice under PhysicalCategory", tostring(parent))
		local okN, name = pcall(function() return Perks.Shout:getName() end)
		log("INFO", "Voice perk name:", tostring(name))
		check(okN and name ~= nil and name ~= "IGUI_perks_Shout", "Voice perk translated", tostring(name))
	end
end

local function sRadius()
	T.scenario = "vanillaRadius"
	local pl = p()
	reset(0)
	check(F().vanillaRadius(pl) == 30, "bare voice 30", F().vanillaRadius(pl))
	hands(nil, "Base.Whistle")
	check(F().vanillaRadius(pl) == 60, "whistle in secondary 60", F().vanillaRadius(pl))
	hands("Base.Bullhorn", nil)
	check(F().vanillaRadius(pl) == 90, "megaphone 90", F().vanillaRadius(pl))
	hands("Base.Bullhorn", "Base.Whistle")
	check(F().vanillaRadius(pl) == 180, "megaphone + whistle 180", F().vanillaRadius(pl))
	hands(nil, nil)
	pl:setSneaking(true)
	check(F().vanillaRadius(pl) == 6, "sneaking 6", F().vanillaRadius(pl))
	pl:setSneaking(false)
end

local function sMath()
	T.scenario = "math"
	local f = F()
	check(near(f.effectRadius(30), 30), "softcap keeps 30")
	check(near(f.effectRadius(90), 43.9, 0.2), "softcap 90 -> ~44", f.effectRadius(90))
	check(near(f.effectRadius(180), 56.1, 0.3), "softcap 180 -> ~56", f.effectRadius(180))
	check(f.fatigueFactor(1.0) == 1.0 and f.fatigueFactor(0.6) == 0.9 and f.fatigueFactor(0.3) == 0.8
		and f.fatigueFactor(0.2) == 0.65 and f.fatigueFactor(0.05) == 0.5, "fatigue factors")
	check(f.unlockedCount(1) == 0 and f.unlockedCount(2) == 1 and f.unlockedCount(5) == 2
		and f.unlockedCount(7) == 3 and f.unlockedCount(10) == 4, "unlock ladder")
	check(f.threshold(1, 1) == 16 and f.threshold(2, 2) == 16 and f.threshold(1, 2) == 10
		and f.threshold(4, 4) == 16 and f.threshold(1, 4) == 5, "thresholds move down")
	check(f.highestEffect(12, 4) == 3 and f.highestEffect(4, 4) == 0 and f.highestEffect(20, 1) == 1, "highest effect")
end

-- the user's rule: the newest unlocked effect always lands on an adjacent tough zombie
local function sTough()
	T.scenario = "tough"
	local pl = p()
	reset(0, 10)
	local z = spawnZombie(1, 0, 3.8)
	yield()
	local r0 = F().evaluate({ x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 0 })
	check(#r0 == 0, "voice 0: no effect even with strength 10", #r0)
	reset(2, 0)
	z = spawnZombie(1, 0, 3.8)
	yield()
	local r2 = F().evaluate({ x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 2 })
	check(#r2 == 1 and r2[1].effect == 1, "voice 2 str 0: tough adjacent staggers", r2[1] and r2[1].effect)
	reset(8, 0)
	z = spawnZombie(1, 0, 3.8)
	yield()
	local r8 = F().evaluate({ x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 8 })
	check(#r8 == 1 and r8[1].effect == 4, "voice 8 str 0: tough adjacent takes damage", r8[1] and r8[1].effect)
	clearZombies()
end

local function sLine()
	T.scenario = "line"
	local pl = p()
	reset(8, 5, 5)
	local zs = {}
	for _, d in ipairs({ 1, 3, 4, 6, 8 }) do zs[d] = spawnZombie(d, 0, 1.95) end
	waitTicks(2)
	local shoutT = { x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 8 }
	log("INFO", "R", shoutT.R, "R'", F().effectRadius(shoutT.R))
	local byZ = {}
	for _, r in ipairs(F().evaluate(shoutT)) do byZ[r.zombie] = r.effect end
	check(byZ[zs[1]] == 4, "d=1 damage", byZ[zs[1]])
	check(byZ[zs[3]] == 3, "d=3 daze", byZ[zs[3]])
	check(byZ[zs[4]] == 2, "d=4 knockdown", byZ[zs[4]])
	check(byZ[zs[6]] == 1, "d=6 stagger", byZ[zs[6]])
	check(byZ[zs[8]] == nil, "d=8 nothing", byZ[zs[8]])

	local e0, xp0 = endurance(), voiceXP()
	shout()
	local spent = e0 - endurance()
	check(near(spent, 0.135 * 0.6, 0.002), "endurance cost 0.081 at shout 8, fitness 5", spent)
	check(zs[1]:isDead() or zs[1]:getHealth() < 1.95 - 0.7, "d=1 hurt", zs[1]:getHealth())
	check(zs[3]:isUseless(), "d=3 dazed (useless)")
	waitTicks(20)
	log("INFO", "states", zs[3]:getCurrentStateName(), zs[4]:getCurrentStateName(), zs[6]:getCurrentStateName(), zs[8]:getCurrentStateName())
	check(zs[4]:isKnockedDown() or zs[4]:isOnFloor() or tostring(zs[4]:getCurrentStateName()):find("Stagger") ~= nil, "d=4 knocked down", zs[4]:getCurrentStateName())
	check(tostring(zs[6]:getCurrentStateName()):find("Stagger") ~= nil or zs[6]:isStaggerBack(), "d=6 staggered", zs[6]:getCurrentStateName())
	check(not zs[8]:isKnockedDown() and not zs[8]:isStaggerBack() and not zs[8]:isUseless(), "d=8 untouched")
	local gained = voiceXP() - xp0
	log("INFO", "voice xp gained", gained)
	check(gained > 0 and gained <= 30 * (T.xpMul or 1) + 0.5, "effect xp capped at 30", gained)
	-- daze wears off (1.5 - 4 s)
	local t0 = getTimestampMs()
	while zs[3]:isUseless() and getTimestampMs() - t0 < 6000 do yield() end
	check(not zs[3]:isUseless(), "daze wears off", getTimestampMs() - t0)
	clearZombies()
end

-- vanilla sound distance: floors = 3 tiles, other room x1.2, indoors/outdoors x1.68 on the squared distance
local function sSoundDistance()
	T.scenario = "soundDistance"
	local f = F()
	local a, b = {}, {}
	check(f.roomFactor(nil, nil) == 1 and f.roomFactor(a, a) == 1, "same room or both outdoors: no penalty")
	check(near(f.roomFactor(a, b), 1.2, 0.0001), "different rooms x1.2", f.roomFactor(a, b))
	check(near(f.roomFactor(a, nil), 1.68, 0.0001) and near(f.roomFactor(nil, b), 1.68, 0.0001), "indoors/outdoors x1.68", f.roomFactor(a, nil))
	check(near(f.soundDistance(3, 4, 0, 1), 5, 0.0001), "same floor, same room: plain distance", f.soundDistance(3, 4, 0, 1))
	check(near(f.soundDistance(0, 4, 1, 1), 5, 0.0001), "one floor = 3 tiles", f.soundDistance(0, 4, 1, 1))
	check(near(f.soundDistance(0, 4, -1, 1), 5, 0.0001), "floor below counts the same", f.soundDistance(0, 4, -1, 1))
	check(near(f.soundDistance(10, 0, 0, 1.68), 10 * math.sqrt(1.68), 0.0001), "room penalty scales the distance by its root", f.soundDistance(10, 0, 0, 1.68))
end

-- real squares: a zombie across the indoor/outdoor line gets the x1.68 distance
local function sSoundRooms()
	T.scenario = "soundRooms"
	local pl = p()
	reset(8, 5, 5)
	local cell, px, py, pz = getCell(), math.floor(pl:getX()), math.floor(pl:getY()), math.floor(pl:getZ())
	local home = { pl:getX(), pl:getY() }
	-- look around for real square pairs 2-3 tiles apart: same room, two rooms, room and outdoors
	local pairsFound = {}
	for x = px - 60, px + 60 do
		for y = py - 60, py + 60 do
			local a = cell:getGridSquare(x, y, pz)
			if a and a:getRoom() ~= nil and a:isFree(false) then
				for _, c in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } }) do
					local b = cell:getGridSquare(x + c[1], y + c[2], pz)
					if b and b:isFree(false) then
						local kind = b:getRoom() == nil and "inOut" or (b:getRoom() == a:getRoom() and "same" or "rooms")
						pairsFound[kind] = pairsFound[kind] or { x = x, y = y, dx = c[1], dy = c[2] }
					end
				end
			end
		end
	end
	for _, c in ipairs({ { "same", 1 }, { "rooms", 1.2 }, { "inOut", 1.68 } }) do
		local f = pairsFound[c[1]]
		if not f then
			log("INFO", "soundRooms: no square pair for", c[1], "- not checked")
		else
			clearZombies()
			pl:setX(f.x + 0.5); pl:setY(f.y + 0.5); pl:setLastX(f.x + 0.5); pl:setLastY(f.y + 0.5)
			waitTicks(5)
			local z = spawnZombie(f.dx, f.dy, 1.95)
			waitTicks(2)
			local d = math.sqrt((z:getX() - pl:getX()) ^ 2 + (z:getY() - pl:getY()) ^ 2)
			local s = { x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 8 }
			local hit
			for _, r in ipairs(F().evaluate(s)) do if r.zombie == z then hit = r end end
			local wantI = F().effectRadius(s.R) / math.max(d * math.sqrt(c[2]), 1) * F().healthFactor(z)
			check(hit ~= nil and near(hit.I, wantI, 0.001), "real squares " .. c[1] .. " x" .. c[2] .. " at " .. f.x .. "," .. f.y, hit and hit.I)
		end
	end
	clearZombies()
	pl:setX(home[1]); pl:setY(home[2]); pl:setLastX(home[1]); pl:setLastY(home[2])
	waitTicks(5)
end

-- a zombie one floor up is reached, at the 3-tile floor distance
local function sSoundFloors()
	T.scenario = "soundFloors"
	local pl = p()
	reset(8, 5, 5)
	local z = spawnZombie(2, 0, 1.95)
	waitTicks(2)
	local floor0 = math.floor(pl:getZ())
	local oldZ = z:getZ()
	z:setZ(floor0 + 1)
	local s = { x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = false, voice = 8 }
	local hit
	for _, r in ipairs(F().evaluate(s)) do if r.zombie == z then hit = r end end
	local cell = getCell()
	local a = cell:getGridSquare(math.floor(pl:getX()), math.floor(pl:getY()), floor0)
	local b = cell:getGridSquare(math.floor(z:getX()), math.floor(z:getY()), floor0 + 1)
	local m = (a and b) and F().roomFactor(a:getRoom(), b:getRoom()) or 1
	local d = F().soundDistance(z:getX() - pl:getX(), z:getY() - pl:getY(), 1, m)
	local wantI = F().effectRadius(s.R) / math.max(d, 1) * F().healthFactor(z)
	z:setZ(oldZ)
	check(hit ~= nil and near(hit.I, wantI, 0.001), "zombie one floor up uses the floor distance", hit and hit.I)
	clearZombies()
end

local function sXP()
	T.scenario = "xp"
	reset(0)
	local x0 = voiceXP()
	shout()
	local g = voiceXP() - x0
	T.xpMul = g / 5
	log("INFO", "xp multiplier from sandbox/game", T.xpMul)
	check(g > 0, "voice 0: shout gives XP (5 x multiplier)", g)
	reset(2)
	x0 = voiceXP()
	shout()
	check(near(voiceXP() - x0, 0, 0.01), "voice 2: shout alone gives 0", voiceXP() - x0)
end

local function sQuiet()
	T.scenario = "quiet"
	local pl = p()
	reset(0, 0)
	setEndurance(0.05)
	shout()
	local s = F().lastShout
	check(s ~= nil and s.R < 30, "tired weak shout is quieter than vanilla", s and s.R)
	check(near(s and s.R or 0, 30 * 0.9 * 0.8 * 0.5, 0.01), "R = 30 x 0.9 x 0.8 x 0.5", s and s.R)
	check(endurance() == 0 or endurance() < 0.05, "endurance spent", endurance())
end

local function sToggles()
	T.scenario = "toggles"
	reset(8, 5)
	F().overrides.Damage = false
	local z = spawnZombie(1, 0, 1.95)
	waitTicks(2)
	shout()
	check(near(z:getHealth(), 1.95, 0.001), "damage off: health unchanged", z:getHealth())
	clearZombies()
end

local function sKill()
	T.scenario = "kill"
	reset(10, 10)
	hands("Base.Bullhorn", nil)
	F().overrides.DamageMultiplier = 3
	local z = spawnZombie(1, 0, 1.95)
	waitTicks(2)
	shout()
	waitTicks(10)
	check(z:isDead(), "megaphone voice 10 kills an adjacent zombie", z:getHealth())
	hands(nil, nil)
	clearZombies()
end

local function sSneak()
	T.scenario = "sneak"
	local pl = p()
	reset(10, 10)
	pl:setSneaking(true)
	local z1 = spawnZombie(1, 0, 1.95)
	local z2 = spawnZombie(3, 0, 1.95)
	waitTicks(2)
	local e0 = endurance()
	local s = { x = pl:getX(), y = pl:getY(), z = pl:getZ(), R = F().loudness(pl, 1.0), sneaking = true, voice = 10 }
	local by = {}
	for _, r in ipairs(F().evaluate(s)) do by[r.zombie] = r.effect end
	check(by[z1] == 1, "whisper voice 10: adjacent only staggers", by[z1])
	check(by[z2] == nil, "whisper voice 10: d=3 nothing", by[z2])
	shout()
	check(near(e0 - endurance(), 0.135 * (1.3 - 0.06 * 5) * (1 - 0.05 * 10) * 0.3, 0.002), "whisper costs x0.3", e0 - endurance())
	pl:setSneaking(false)
	clearZombies()
end

local function sVisual()
	T.scenario = "visual"
	reset(8, 5)
	local z = spawnZombie(4, 0, 1.95)
	waitTicks(2)
	shout()
	check(ShoutShockwaveOverlay ~= nil, "overlay class")
	waitTicks(30)
	log("INFO", "visual shout done (overlay draws in UI; pzt shots hide UI)")
	clearZombies()
end

local function sStages()
	T.scenario = "stages"
	local pl = p()
	local want = { [0] = 0.3, [2] = 0.45, [4] = 0.6, [6] = 0.8, [8] = 1.0 }
	local lastR = 0
	for _, v in ipairs({ 0, 2, 4, 6, 8 }) do
		reset(v, 5)
		F().lastRing, F().lastRumble = nil, nil
		shout()
		local ring = F().lastRing
		check(ring and near(ring.alpha, want[v]), "voice " .. v .. " ring alpha", ring and ring.alpha)
		check(ring and ring.r > lastR, "voice " .. v .. " ring grows", ring and ring.r)
		lastR = ring and ring.r or lastR
		if v < 4 then
			check(F().lastRumble == nil, "voice " .. v .. " no rumble", F().lastRumble)
		else
			check(F().lastRumble ~= nil and F().lastRumble > 0, "voice " .. v .. " rumble plays", F().lastRumble)
		end
		yield()
	end
	reset(4, 5)
	local s4 = { R = F().loudness(pl, 1.0), voice = 4, sneaking = false }
	check(near(F().rumbleVolume(s4), F().effectRadius(s4.R) / 65 * 0.7, 0.001), "voice 4 rumble = R'/65 x 0.7", F().rumbleVolume(s4))
	check(near(F().rumbleVolume({ R = 1000, voice = 10 }), 0.7), "loudest rumble = 0.7 (1.4x sample)")
	check(F().rumbleVolume({ R = 1000, voice = 3 }) == 0, "voice 3 rumble 0 even when loud")
	reset(8, 5)
	shout()
	local ok, playing = pcall(function() return p():getEmitter():isPlaying("ShoutShockwave_Rumble") end)
	check(ok and playing, "ShoutShockwave_Rumble sound script plays", tostring(playing))
end

local function findWindow(radius)
	local pl = p()
	local cx, cy, cz = math.floor(pl:getX()), math.floor(pl:getY()), math.floor(pl:getZ())
	local best, bd = nil, 1e9
	for x = cx - radius, cx + radius do
		for y = cy - radius, cy + radius do
			local sq = getCell():getGridSquare(x, y, cz)
			local w = sq and sq:getWindow()
			if w and not w:isDestroyed() and not w:isBarricaded() and not w:IsOpen() and not w:isInvincible() then
				local d = math.abs(x - cx) + math.abs(y - cy)
				if d < bd then best, bd = { w = w, x = x, y = y, z = cz }, d end
			end
		end
	end
	return best
end

local function standNear(win, dx, dy)
	local pl = p()
	local x, y = win.x + dx + 0.5, win.y + dy + 0.5
	pl:setX(x); pl:setY(y); pl:setLastX(x); pl:setLastY(y)
end

local function sWindows()
	T.scenario = "windows"
	local f = F()
	check(f.windowChance(1.4) == 0 and near(f.windowChance(2), 0.5) and f.windowChance(2.5) == 1, "window chance 0 / 50% / 100%")
	local home = { p():getX(), p():getY() }
	reset(7, 5)
	local win = findWindow(40)
	if not check(win ~= nil, "a window near the test spot") then return end
	log("INFO", "window at", win.x, win.y, win.z)
	standNear(win, 2, 0)
	waitTicks(5)
	shout()
	check(not win.w:isDestroyed(), "voice 7: window stays", F().lastWindows)
	setLevel(Perks.Shout, 8)
	setEndurance(1.0)
	shout()
	check(win.w:isDestroyed(), "voice 8 at 2 tiles: window breaks", F().lastWindows)
	F().overrides.WindowRange = 2
	check(near(f.windowChance(1), 0.5), "WindowRange 2 doubles the distance (50% at half the strength)")
	F().overrides.WindowRange = nil
	log("INFO", "windows broken by voice 8 shout:", F().lastWindows)
	F().overrides.Windows = false
	local win2 = findWindow(40)
	if win2 then
		standNear(win2, 2, 0)
		waitTicks(5)
		shout()
		check(not win2.w:isDestroyed(), "windows option off: window stays")
	end
	F().overrides = {}
	p():setX(home[1]); p():setY(home[2]); p():setLastX(home[1]); p():setLastY(home[2])
	waitTicks(5)
end

local function sDust()
	T.scenario = "dust"
	local f = F()
	check(f.dustScale(7) == 0 and near(f.dustScale(8), 0.7) and near(f.dustScale(9), 0.85) and near(f.dustScale(10), 1.0), "dust scale 0 / 0.7 / 0.85 / 1.0")
	for _, c in ipairs({ { 7, nil }, { 8, 0.7 }, { 10, 1.0 } }) do
		reset(c[1], 5)
		spawnZombie(2, 0, 1.95)
		waitTicks(2)
		shout()
		if c[2] then
			check(F().lastDust ~= nil and near(F().lastDust, c[2]), "voice " .. c[1] .. " dust on knocked zombie", F().lastDust)
		else
			check(F().lastDust == nil, "voice " .. c[1] .. " no dust", F().lastDust)
		end
		clearZombies()
	end
end

-- endurance cost = 0.135 x (1.3 - 0.06 fitness) x (1 - 0.05 shout); Shout 0, Fitness 5: tired on the 2nd shout
local function tiredLevel() return p():getMoodles():getMoodleLevel(MoodleType.ENDURANCE) end

local function waitTired(maxTicks)
	for _ = 1, maxTicks do
		if tiredLevel() >= 1 then return true end
		yield()
	end
	return tiredLevel() >= 1
end

local function sEndurance()
	T.scenario = "endurance"
	local pl = p()
	T.noGod = true
	pl:setGodMod(false)
	waitTicks(2)
	for _, c in ipairs({ { 0, 0, 0.1755 }, { 0, 5, 0.135 }, { 0, 10, 0.0945 }, { 5, 5, 0.10125 }, { 10, 5, 0.0675 }, { 10, 10, 0.04725 } }) do
		reset(c[1], 5, c[2])
		check(near(F().enduranceCost(pl), c[3], 0.0001), "cost at shout " .. c[1] .. " fitness " .. c[2], F().enduranceCost(pl))
	end
	reset(0, 5, 5)
	F().overrides.EnduranceMultiplier = 2
	check(near(F().enduranceCost(pl), 0.27, 0.0001), "sandbox multiplier 2", F().enduranceCost(pl))
	F().overrides.EnduranceMultiplier = 0
	check(F().enduranceCost(pl) == 0, "sandbox multiplier 0 is free", F().enduranceCost(pl))
	F().overrides.EnduranceMultiplier = nil

	-- real moodle: rested, one shout stays fine, the second one tires
	reset(0, 5, 5)
	waitTicks(120)
	setEndurance(1.0)
	waitTicks(60)
	check(tiredLevel() == 0, "rested: no tired moodle", tiredLevel())
	setEndurance(1.0)
	shout()
	check(near(1 - endurance(), 0.135, 0.003), "first shout costs 0.135", endurance())
	waitTicks(120)
	check(tiredLevel() == 0, "one shout: not tired yet", tiredLevel())
	shout()
	log("INFO", "endurance after two shouts", endurance())
	check(endurance() < 0.75, "two shouts: below the tired line", endurance())
	check(waitTired(600), "two shouts: tired moodle shows", tiredLevel())

	-- runs out on the 8th shout and can still shout at 0
	reset(0, 5, 5)
	setEndurance(1.0)
	for _ = 1, 7 do shout() end
	check(endurance() > 0, "seven shouts: some endurance left", endurance())
	shout()
	check(endurance() == 0, "eight shouts: endurance 0", endurance())
	F().lastShout = nil
	shout()
	check(F().lastShout ~= nil and near(F().lastShout.R, 30 * 1.0 * 0.8 * 0.5, 0.01), "shout at 0 still works at half loudness", F().lastShout and F().lastShout.R)

	T.noGod = false
	setEndurance(1.0)
end

-- wait ms of real time (cap in ticks); returns the summed game-time multiplier and the largest
-- one-tick endurance rise seen (a snap-back shows as one big rise)
local function watchEndurance(ms, maxTicks)
	local t0, mult, jump, prev = getTimestampMs(), 0, 0, endurance()
	for _ = 1, maxTicks do
		yield()
		mult = mult + getGameTime():getMultiplier()
		local e = endurance()
		if e - prev > jump then jump = e - prev end
		prev = e
		if getTimestampMs() - t0 >= ms then break end
	end
	return mult, jump, getTimestampMs() - t0
end

-- vanilla standing-still regen per unit of GameTime multiplier (IsoPlayer.updateEndurance, 42.22.2):
-- ZomboidGlobals.ImobileEnduranceIncrease x sandbox regen x getRecoveryMod x (1 - 0.85 fatigue)
local function standRegenPerMult()
	local pl = p()
	local base = (ZomboidGlobals and ZomboidGlobals.ImobileEnduranceIncrease) or (0.000093 / 3)
	local ok1, regen = pcall(function() return getSandboxOptions():getEnduranceRegenMultiplier() end)
	local ok2, rec = pcall(function() return pl:getRecoveryMod() end)
	return base * (ok1 and regen or 1.8) * (ok2 and rec or 1.6)
end

-- bug 0.1.2: "the endurance a shout costs comes back almost at once". Shout, stand still for
-- 6 s, and the endurance may only come back at the vanilla standing-still rate.
local function sEnduranceSticks()
	T.scenario = "enduranceSticks"
	T.noGod = true
	p():setGodMod(false)
	waitTicks(2)
	reset(0, 5, 5)
	setEndurance(1.0)
	waitTicks(30)
	shout()
	local after = endurance()
	check(near(1 - after, 0.135, 0.003), "shout costs 0.135", after)
	local mult, jump, ms = watchEndurance(6000, 1200)
	local back = endurance() - after
	local allowed = standRegenPerMult() * mult * 1.5 + 0.002
	log("INFO", "enduranceSticks", "ms", ms, "multSum", mult, "back", back, "allowed", allowed, "biggest one-tick rise", jump)
	check(ms >= 5000, "watched at least 5 s", ms)
	check(back <= allowed, "comes back no faster than vanilla standing regen", back)
	check(back < 0.135 * 0.25, "less than a quarter of the cost back after 6 s", back)
	check(jump < 0.005, "no one-tick snap-back", jump)
	check(endurance() < 1.0 - 0.1, "still well below the start", endurance())
	T.noGod = false
	setEndurance(1.0)
end

-- spam: shout every 10 ticks like a hammered Q key. Each shout must take endurance down (no
-- snap-back between shouts), it runs out on the 8th, stays out, and the next shout is at half loudness.
local function sSpam()
	T.scenario = "spam"
	T.noGod = true
	p():setGodMod(false)
	waitTicks(2)
	reset(0, 5, 5)
	setEndurance(1.0)
	waitTicks(10)
	local prev, falling = endurance(), true
	for i = 1, 12 do
		shout()
		local e = endurance()
		if prev > 0 and not (e < prev) then falling = false; log("INFO", "spam: shout", i, "did not lower endurance", prev, "->", e) end
		prev = e
		waitTicks(10)
	end
	check(falling, "every shout lowers endurance until 0", prev)
	check(endurance() < 0.01, "twelve quick shouts: endurance used up", endurance())
	local _, jump = watchEndurance(3000, 600)
	check(endurance() < 0.02, "3 s later: still used up", endurance())
	check(jump < 0.005, "no one-tick snap-back", jump)
	check(tiredLevel() >= 3, "tired moodle level 3+", tiredLevel())
	F().lastShout = nil
	shout()
	check(F().lastShout ~= nil and near(F().lastShout.R, 30 * 1.0 * 0.8 * 0.5, 0.01), "spammed shout is at half loudness", F().lastShout and F().lastShout.R)
	T.noGod = false
	setEndurance(1.0)
end

-- multiplayer path run in single player: the server spends endurance on its own copy of the player
-- (MP: the server sends stats to the client every second, so only the server's value stays), uses
-- its own endurance (not the client's word) for loudness, and pays even when the flood guard drops effects.
-- sendServerCommand does nothing outside a server, so the client side is called directly.
local function sServerAuthority()
	T.scenario = "serverAuthority"
	T.noGod = true
	p():setGodMod(false)
	waitTicks(2)
	local pl = p()
	check(type(F().serverShout) == "function", "server handler exposed", type(F().serverShout))
	check(type(F().onEnduranceCommand) == "function", "client endurance handler exposed", type(F().onEnduranceCommand))
	if type(F().serverShout) ~= "function" then T.noGod = false; return end
	reset(0, 5, 5)
	setEndurance(1.0)
	local shout1 = F().serverShout(pl, {})
	check(near(1 - endurance(), 0.135, 0.003), "server spends 0.135", endurance())
	check(shout1 ~= nil and near(shout1.R, 24, 0.01), "server loudness from its endurance 1.0", shout1 and shout1.R)
	local shout2 = F().serverShout(pl, {})
	check(shout2 == nil, "second report within 200 ms: effects dropped", shout2)
	check(near(1 - endurance(), 0.27, 0.003), "...but the cost is still paid", endurance())
	-- a client claiming full endurance doesn't make the shout louder
	setEndurance(0.05)
	local t0 = getTimestampMs()
	while getTimestampMs() - t0 < 300 do yield() end
	local shout3 = F().serverShout(pl, { endurance = 1.0 })
	check(shout3 ~= nil and near(shout3.R, 12, 0.01), "server ignores the client's endurance (half loudness at 0.05)", shout3 and shout3.R)
	check(endurance() == 0, "server endurance floors at 0", endurance())
	-- spam through the server path: 8 back-to-back reports use it all up
	setEndurance(1.0)
	for _ = 1, 8 do F().serverShout(pl, {}) end
	check(endurance() == 0, "8 back-to-back server reports: endurance 0", endurance())
	-- client side of the "endurance" command
	F().onEnduranceCommand({ id = -1, value = 0.42 }, pl)
	check(near(endurance(), 0.42, 0.0001), "client sets the server's endurance", endurance())
	F().onEnduranceCommand({ id = -1, value = "x" }, pl)
	check(near(endurance(), 0.42, 0.0001), "bad value ignored", endurance())
	T.noGod = false
	setEndurance(1.0)
end

-- 0.1.5: per-skill XP multipliers (MultiplierConfig.GlobalToggle = false) need MultiplierConfig.Shout
local function sbOpt(name) return getSandboxOptions():getOptionByName(name) end

local function sXPConfig()
	T.scenario = "xpConfig"
	local pl = p()
	local opt = sbOpt("MultiplierConfig.Shout")
	check(opt ~= nil, "getOptionByName(MultiplierConfig.Shout) found")
	if not opt then return end
	check(opt:getTableName() == "MultiplierConfig" and opt:getShortName() == "Shout", "table MultiplierConfig, key Shout",
		tostring(opt:getTableName()) .. "." .. tostring(opt:getShortName()))
	check(opt:isCustom(), "registered as a mod option")
	check(near(opt:asConfigOption():getDefaultValue(), 1.0, 0.0001), "default 1.0", opt:asConfigOption():getDefaultValue())
	check(opt:getPageName() == "ShoutShockwave", "on the ShoutShockwave page", opt:getPageName())
	local tog, glob = sbOpt("MultiplierConfig.GlobalToggle"), sbOpt("MultiplierConfig.Global")
	local tog0, glob0, sh0 = tog:getValue(), glob:getValue(), opt:getValue()
	log("INFO", "save values GlobalToggle", tog0, "Global", glob0, "Shout", sh0)

	tog:setValue(true); glob:setValue(1.0); opt:setValue(1.0)
	reset(0)
	local x0 = voiceXP(); shout(); local g1 = voiceXP() - x0
	check(g1 > 0, "GlobalToggle on, Global 1: shout gives XP", g1)

	tog:setValue(false); opt:setValue(3.0)
	reset(0)
	x0 = voiceXP(); shout(); local g3 = voiceXP() - x0
	check(near(g3, 3 * g1, 0.01 * g1 + 0.0001), "GlobalToggle off, Shout 3: XP x3", g3)

	opt:setValue(0.0)
	reset(0)
	x0 = voiceXP(); shout()
	check(near(voiceXP() - x0, 0, 0.0001), "GlobalToggle off, Shout 0: no XP (per-skill value used)", voiceXP() - x0)

	-- full path: voice 8 next to a zombie, toggle off: Shout and Strength XP, window step reached, no failure
	opt:setValue(1.0)
	F().xpFailLogged = {}
	reset(8, 5, 5)
	spawnZombie(1, 0, 1.95)
	waitTicks(2)
	local s0, st0 = voiceXP(), pl:getXp():getXP(Perks.Strength)
	F().lastWindows = nil
	shout()
	check(voiceXP() - s0 > 0, "toggle off, voice 8 hit: Shout XP", voiceXP() - s0)
	check(pl:getXp():getXP(Perks.Strength) - st0 > 0, "toggle off, voice 8 hit: Strength XP", pl:getXp():getXP(Perks.Strength) - st0)
	check(F().lastWindows ~= nil, "window step ran", F().lastWindows)
	local nFail = 0
	for _ in pairs(F().xpFailLogged) do nFail = nFail + 1 end
	check(nFail == 0, "no addXp failure", nFail)

	tog:setValue(tog0); glob:setValue(glob0); opt:setValue(sh0)
	clearZombies()
end

-- step level, not in the OnTick coroutine (-debug: pcall misses errors inside events, PITFALLS).
-- The 0.1.4 failure: per-skill multipliers + a perk with no MultiplierConfig option = Java NPE in AddXP.
function T.failSafe()
	T.scenario = "xpFailSafe"
	local pl = p()
	local tog = sbOpt("MultiplierConfig.GlobalToggle")
	local tog0 = tog:getValue()
	tog:setValue(false)
	-- documents why the mod checks first: Kahlua's MethodCaller logs a Java exception and returns
	local okRaw = pcall(addXp, pl, Perks.None, 5)
	check(okRaw == true, "pcall does not see the Java NPE (logged by the game, call returns)", okRaw)
	-- guard: perk with no MultiplierConfig option -> skipped, logged once, no NPE
	F().xpFailLogged = {}
	local r1 = F().safeAddXp(pl, Perks.None, 5)
	local r2 = F().safeAddXp(pl, Perks.None, 5)
	check(r1 == false and r2 == false, "perk without option skipped", tostring(r1) .. " " .. tostring(r2))
	check(F().xpFailLogged["None"] == true, "logged once (flag set)")
	-- guard lets Shout through now that the option exists
	setLevel(Perks.Shout, 0)
	local x0 = voiceXP()
	local r3 = F().safeAddXp(pl, Perks.Shout, 5)
	check(r3 == true and voiceXP() - x0 > 0, "Shout XP given with toggle off", voiceXP() - x0)
	-- toggle on: no check needed, XP given
	tog:setValue(true)
	x0 = voiceXP()
	local r4 = F().safeAddXp(pl, Perks.Shout, 5)
	check(r4 == true and voiceXP() - x0 > 0, "Shout XP given with toggle on", voiceXP() - x0)
	tog:setValue(tog0)
end

------------------------------------------------------------------ driver

local function safe(fn, name)
	local ok, err = pcall(fn)
	if not ok then T.scenario = name; check(false, "ran", err) end
end

local function run()
	T.pass, T.fail = 0, 0
	safe(sInstall, "install")
	safe(sRadius, "vanillaRadius")
	safe(sMath, "math")
	safe(sSoundDistance, "soundDistance")
	sSoundRooms()
	sSoundFloors()
	sTough()
	sXP()
	sLine()
	sQuiet()
	sToggles()
	sKill()
	sSneak()
	sVisual()
	sStages()
	sWindows()
	sDust()
	sEndurance()
	sEnduranceSticks()
	sSpam()
	sServerAuthority()
	sXPConfig()
	reset(0, 5, 5)
	p():getInventory():clear()
end

-- 0.1.3 endurance fix: scenarios whose code changed (endurance spending, server handler) + the new ones
function T.startFix()
	T.pass, T.fail = 0, 0
	T.done = false
	T.co = coroutine.create(function()
		safe(sInstall, "install")
		sLine()
		sQuiet()
		sSneak()
		sEndurance()
		sEnduranceSticks()
		sSpam()
		sServerAuthority()
		reset(0, 5, 5)
		p():getInventory():clear()
		T.done = true
	end)
	log("start fix scenarios")
end

-- only what the sound distance change touches: every scenario that goes through F.evaluate
function T.startChanged()
	T.pass, T.fail = 0, 0
	T.done = false
	T.co = coroutine.create(function()
		safe(sInstall, "install")
		safe(sMath, "math")
		safe(sSoundDistance, "soundDistance")
		sSoundRooms()
		sSoundFloors()
		sTough()
		sXP()
		sLine()
		sToggles()
		sKill()
		sSneak()
		sDust()
		reset(0, 5, 5)
		p():getInventory():clear()
		T.done = true
	end)
	log("start changed scenarios")
end

-- 0.1.5 XP fix only (rerun after a test-code fix in the same client)
function T.startXp()
	T.pass, T.fail = 0, 0
	T.done = false
	T.co = coroutine.create(function()
		sXPConfig()
		reset(0, 5, 5)
		T.done = true
	end)
	log("start xp scenarios")
end

function T.start()
	T.done = false
	T.co = coroutine.create(function()
		run()
		T.done = true
	end)
	log("start")
end

function T.poll()
	if T.done then
		T.failSafe()
		protect(false)
		log("RESULT pass=" .. tostring(T.pass) .. " fail=" .. tostring(T.fail))
		if PZTest and PZTest.log then PZTest.log("SFXTest done pass=" .. T.pass .. " fail=" .. T.fail) end
	else
		PZTest.step("wait 60")
		PZTest.step("lua SFXTest.poll()")
	end
end

local function onTick()
	if not T.co then return end
	protect(true)
	if coroutine.status(T.co) == "dead" then T.co = nil; return end
	local ok, err = coroutine.resume(T.co)
	if not ok then
		T.fail = (T.fail or 0) + 1
		log("FAIL coroutine", tostring(err))
		if PZTest and PZTest.fail then PZTest.fail("SFXTest coroutine " .. tostring(err)) end
		T.co = nil
		T.done = true
	end
end
Events.OnTick.Add(onTick)

-- picture check: max shout next to a building, then "shot" from the step list
function T.demoWindows()
	T.pass, T.fail = T.pass or 0, T.fail or 0
	reset(10, 10)
	local win = findWindow(60)
	if not win then log("INFO demo: no window"); return end
	standNear(win, 3, 1)
	hands("Base.Bullhorn", nil)
	T.demoWin = win
end
function T.demoShout()
	shout()
	log("INFO", "demo windows broken:", F().lastWindows, "at", T.demoWin and T.demoWin.x, T.demoWin and T.demoWin.y)
end

-- rerun only the real-square room scenario (pzt live, same client)
function T.roomsOnly()
	T.pass, T.fail = 0, 0
	T.done = false
	T.co = coroutine.create(function() sSoundRooms(); T.done = true end)
	log("start roomsOnly")
end

-- rerun only the windows scenario (pzt live, same client)
function T.windowsOnly()
	T.pass, T.fail = 0, 0
	T.done = false
	T.co = coroutine.create(function() sWindows(); T.done = true end)
	log("start windowsOnly")
end
