-- Automated Lua 5.1 unit test harness for QuietMount (simulating WoW: Forever 1.60.1 API).

local passed, failed = 0, 0
local function assert_eq(actual, expected, msg)
	if actual ~= expected then
		failed = failed + 1
		error(string.format("FAIL: %s (expected %s, got %s)", msg or "assert_eq", tostring(expected), tostring(actual)), 2)
	end
	passed = passed + 1
end

local function assert_true(val, msg)
	if not val then
		failed = failed + 1
		error("FAIL: " .. tostring(msg or "expected truthy"), 2)
	end
	passed = passed + 1
end

-- Build mock WoW environment
local function NewMockEnv()
	local env = {}
	local muted = {}
	local muteCalls, unmuteCalls, playCalls = 0, 0, {}
	local chatLog = {}
	local mounted = false
	local eventFrames = {}
	local registeredCategories = {}
	local timers = {}

	env.state = {
		muted = muted,
		chatLog = chatLog,
		playCalls = playCalls,
		registeredCategories = registeredCategories,
		timers = timers,
		getMuteCalls = function() return muteCalls end,
		getUnmuteCalls = function() return unmuteCalls end,
		resetCallCounts = function() muteCalls, unmuteCalls = 0, 0 end,
		setMounted = function(v) mounted = v end,
		fireEvent = function(ev, ...)
			for _, f in ipairs(eventFrames) do
				if f._events[ev] and f._scripts["OnEvent"] then
					f._scripts["OnEvent"](f, ev, ...)
				end
			end
		end,
	}

	local g = setmetatable({}, { __index = _G })
	g._G = g
	g.SlashCmdList = {}
	g.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, msg)
			chatLog[#chatLog + 1] = msg
		end,
	}
	g.IsMounted = function() return mounted end
	g.MuteSoundFile = function(id)
		muteCalls = muteCalls + 1
		muted[id] = true
	end
	g.UnmuteSoundFile = function(id)
		unmuteCalls = unmuteCalls + 1
		muted[id] = nil
	end
	g.PlaySoundFile = function(id, channel)
		playCalls[#playCalls + 1] = { id = id, channel = channel }
		return true, 12345
	end
	g.C_Timer = {
		After = function(delay, fn)
			timers[#timers + 1] = { delay = delay, fn = fn }
		end,
	}
	g.Settings = {
		RegisterCanvasLayoutCategory = function(panel, name)
			return {
				panel = panel,
				name = name,
				GetID = function() return "CAT_" .. name end,
			}
		end,
		RegisterAddOnCategory = function(cat)
			registeredCategories[#registeredCategories + 1] = cat
		end,
		OpenToCategory = function(id)
			env.state.lastOpenedCategory = id
		end,
	}

	g.CreateFrame = function(frameType, name, parent, template)
		local f = {
			_type = frameType,
			_name = name,
			_events = {},
			_scripts = {},
			_checked = false,
		}
		function f:RegisterEvent(ev) self._events[ev] = true end
		function f:RegisterUnitEvent(ev, unit) self._events[ev] = unit or true end
		function f:UnregisterEvent(ev) self._events[ev] = nil end
		function f:SetScript(kind, fn) self._scripts[kind] = fn end
		function f:SetPoint() end
		function f:GetName() return self._name end
		function f:SetChecked(v) self._checked = v and true or false end
		function f:GetChecked() return self._checked end
		function f:IsShown() return self._shown ~= false end
		function f:Show() self._shown = true end
		function f:Hide() self._shown = false end
		function f:CreateFontString()
			local fs = {}
			function fs:SetPoint() end
			function fs:SetText(t) self._text = t end
			function fs:GetText() return self._text end
			return fs
		end
		if frameType == "CheckButton" then
			f.Text = { SetText = function(self, t) self._text = t end }
		end
		if name then g[name] = f end
		eventFrames[#eventFrames + 1] = f
		return f
	end

	env.g = g

	function env.loadAddon(savedDB)
		g.QuietMountDB = savedDB
		local ns = {}
		for _, path in ipairs({
			"addon/QuietMount/SoundData.lua",
			"addon/QuietMount/QuietMount.lua",
		}) do
			local chunk, err = loadfile(path)
			assert(chunk, "loadfile failed for " .. path .. ": " .. tostring(err))
			setfenv(chunk, g)
			chunk("QuietMount", ns)
		end
		return ns
	end

	return env
end

local function CountMap(t)
	local n = 0
	for _, v in pairs(t) do
		if v then n = n + 1 end
	end
	return n
end

-- Test 1: Load & login while dismounted -> only horseHooves muted (229)
do
	local env = NewMockEnv()
	local QM = env.loadAddon(nil)
	env.state.fireEvent("ADDON_LOADED", "QuietMount")
	env.state.fireEvent("PLAYER_LOGIN")

	assert_eq(#QM.Sounds.horseHooves, 229, "horseHooves count")
	assert_eq(#QM.Sounds.otherMounts, 536, "otherMounts count")
	assert_eq(#QM.Sounds.mountVocals, 49, "mountVocals count")
	assert_eq(CountMap(env.state.muted), 229, "dismounted defaults mute only horseHooves")
	assert_eq(QM.mutedCount, 229, "mutedCount matches")
	assert_true(env.state.muted[552083], "classic horse dirt01 (552083) is muted")
	assert_true(env.state.muted[540167], "horse metal01 (540167) is muted")
	assert_true(env.state.muted[1724059], "horse jumpland01 (1724059) is muted")
	assert_eq(env.state.muted[552102], nil, "undead horse stand vocal (552102) off by default")
	assert_eq(#env.state.registeredCategories, 1, "settings category registered")

	-- Test 2: UNIT_AURA spam while mount state unchanged does 0 Mute/Unmute calls
	env.state.resetCallCounts()
	env.state.fireEvent("UNIT_AURA", "player")
	env.state.fireEvent("UNIT_AURA", "target")
	assert_eq(env.state.getMuteCalls(), 0, "no redundant MuteSoundFile on unchanged UNIT_AURA")
	assert_eq(env.state.getUnmuteCalls(), 0, "no redundant UnmuteSoundFile on unchanged UNIT_AURA")

	-- Test 3: Mounting adds otherMounts (229 + 536 = 765)
	env.state.setMounted(true)
	env.state.fireEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
	assert_eq(CountMap(env.state.muted), 229 + 536, "mounted mutes horseHooves + otherMounts")
	assert_eq(env.state.getMuteCalls(), 536, "only newly added otherMounts muted on mount")
	assert_true(env.state.muted[555124], "mechanostrider loop muted while mounted")

	-- Test 4: Dismounting restores otherMounts immediately, keeps horseHooves muted
	env.state.resetCallCounts()
	env.state.setMounted(false)
	env.state.fireEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
	assert_eq(CountMap(env.state.muted), 229, "dismounted restores otherMounts")
	assert_eq(env.state.getUnmuteCalls(), 536, "exact 536 unmutes on dismount")
	assert_eq(env.state.muted[555124], nil, "mechanostrider loop unmuted on dismount")

	-- Test 5: Slash commands: /qm vocals, /qm mountedonly, /qm add, /qm test, /qm off, /qm on
	local slash = env.g.SlashCmdList["QUIETMOUNT"]
	assert_true(type(slash) == "function", "slash handler registered")

	slash("vocals")
	assert_eq(CountMap(env.state.muted), 229 + 49, "vocals toggled on")
	assert_true(env.state.muted[552102], "undead horse stand2a muted when vocals enabled")

	slash("mountedonly")
	assert_eq(CountMap(env.state.muted), 0, "mountedonly + dismounted unmutes everything")

	env.state.setMounted(true)
	env.state.fireEvent("UNIT_AURA", "player")
	assert_eq(CountMap(env.state.muted), 229 + 536 + 49, "mountedonly + mounted mutes all enabled groups")

	slash("add 999999")
	assert_true(env.state.muted[999999], "custom ID added and muted")
	assert_eq(CountMap(env.state.muted), 229 + 536 + 49 + 1, "custom ID counted")

	-- Test /qm test temporarily unmutes, plays, and schedules re-mute
	slash("test 552083")
	assert_eq(#env.state.playCalls, 1, "PlaySoundFile called once")
	assert_eq(env.state.playCalls[1].id, 552083, "PlaySoundFile played requested ID")
	assert_eq(#env.state.timers, 1, "C_Timer.After scheduled to re-mute")
	env.state.timers[1].fn()
	assert_true(env.state.muted[552083], "re-muted after test timer fires")

	-- Test 5b: Overlapping /qm test timers only re-mute on the latest timer
	for i = #env.state.timers, 1, -1 do env.state.timers[i] = nil end
	slash("test 552083")
	slash("test 552083")
	assert_eq(#env.state.timers, 2, "two timers scheduled for overlapping tests")
	env.state.muted[552083] = nil
	env.state.timers[1].fn()
	assert_eq(env.state.muted[552083], nil, "stale first timer did not re-mute early")
	env.state.timers[2].fn()
	assert_true(env.state.muted[552083], "latest timer re-mutes sound")

	slash("remove 999999")
	assert_eq(env.state.muted[999999], nil, "custom ID removed and unmuted")

	slash("off")
	assert_eq(CountMap(env.state.muted), 0, "/qm off unmutes everything")

	slash("on")
	assert_eq(CountMap(env.state.muted), 229 + 536 + 49, "/qm on re-mutes all enabled groups")

	slash("options")
	assert_eq(env.state.lastOpenedCategory, "CAT_QuietMount", "/qm options opens settings category")
end

-- Test 7: UNIT_AURA unregisters when neither otherMounts nor onlyWhileMounted is active
do
	local env = NewMockEnv()
	env.loadAddon({ enabled = true, horseHooves = true, otherMounts = false, mountVocals = false, onlyWhileMounted = false })
	env.state.fireEvent("ADDON_LOADED", "QuietMount")
	env.state.resetCallCounts()
	env.state.setMounted(true)
	env.state.fireEvent("UNIT_AURA", "player")
	assert_eq(env.state.getMuteCalls(), 0, "UNIT_AURA unregistered when mount state not needed")
end

-- Test 6: Missing MuteSoundFile API fails gracefully with a single warning
do
	local env = NewMockEnv()
	env.g.MuteSoundFile = nil
	env.loadAddon(nil)
	env.state.fireEvent("ADDON_LOADED", "QuietMount")
	env.state.fireEvent("PLAYER_LOGIN")
	assert_eq(#env.state.chatLog, 1, "single warning printed when MuteSoundFile missing")
end

print(string.format("All QuietMount tests passed! (%d assertions)", passed))
