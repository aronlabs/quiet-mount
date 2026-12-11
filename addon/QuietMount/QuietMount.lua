-- QuietMount: silences mount movement & hoof sounds via MuteSoundFile / UnmuteSoundFile.
-- Designed for WoW: Forever (Interface 16001).

local ADDON_NAME, QM = ...

local PREFIX = "|cff7ec8e3QuietMount:|r "

local DEFAULTS = {
	enabled = true,
	horseHooves = true,
	otherMounts = true,
	mountVocals = false,
	onlyWhileMounted = false,
	customIDs = {},
}

QM.muted = {}
QM.mutedCount = 0
QM.lastMounted = nil
QM.dirty = true
QM.apiWarned = false
QM.settingsCategory = nil
QM.optionControls = {}
QM.db = nil

local testSeq = {}

local function Print(msg)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. tostring(msg))
	elseif print then
		print(PREFIX .. tostring(msg))
	end
end

local function InitDB()
	if QM.db and QM.db == QuietMountDB then
		return QM.db
	end
	if type(QuietMountDB) ~= "table" then
		QuietMountDB = {}
	end
	for k, v in pairs(DEFAULTS) do
		if QuietMountDB[k] == nil then
			if type(v) == "table" then
				QuietMountDB[k] = {}
			else
				QuietMountDB[k] = v
			end
		end
	end
	if type(QuietMountDB.customIDs) ~= "table" then
		QuietMountDB.customIDs = {}
	end
	QM.db = QuietMountDB
	return QM.db
end

local function GetMountedState()
	if IsMounted then
		return IsMounted() == true
	end
	return false
end

local function HasMuteAPI()
	return type(MuteSoundFile) == "function" and type(UnmuteSoundFile) == "function"
end

local function AddList(target, list)
	if type(list) ~= "table" then return end
	for i = 1, #list do
		local id = list[i]
		if type(id) == "number" then
			target[id] = true
		end
	end
end

local function BuildDesiredSet(db, mounted)
	local want = {}
	if not db.enabled then
		return want
	end

	local allowGeneral = (not db.onlyWhileMounted) or mounted

	if db.horseHooves and allowGeneral then
		AddList(want, QM.Sounds and QM.Sounds.horseHooves)
	end

	-- Non-horse ground mount footsteps overlap with normal character footsteps,
	-- so they are only muted while the player is actually mounted.
	if db.otherMounts and mounted then
		AddList(want, QM.Sounds and QM.Sounds.otherMounts)
	end

	if db.mountVocals and allowGeneral then
		AddList(want, QM.Sounds and QM.Sounds.mountVocals)
	end

	if allowGeneral and type(db.customIDs) == "table" then
		for id, active in pairs(db.customIDs) do
			if active and type(id) == "number" then
				want[id] = true
			end
		end
	end

	return want
end

function QM.Sync(force)
	local db = InitDB()
	local mounted = GetMountedState()

	if not force and not QM.dirty and QM.lastMounted == mounted then
		return
	end

	QM.lastMounted = mounted
	QM.dirty = false

	if not HasMuteAPI() then
		if not QM.apiWarned then
			QM.apiWarned = true
			Print("|cffff5555MuteSoundFile API is not available on this client build.|r")
		end
		return
	end

	local want = BuildDesiredSet(db, mounted)

	-- Unmute anything we muted earlier that is no longer wanted.
	for id in pairs(QM.muted) do
		if not want[id] then
			pcall(UnmuteSoundFile, id)
			QM.muted[id] = nil
		end
	end

	-- Mute anything newly wanted (or everything wanted on forced sync, e.g. login).
	local count = 0
	for id in pairs(want) do
		if force or not QM.muted[id] then
			local ok = pcall(MuteSoundFile, id)
			if ok then
				QM.muted[id] = true
				count = count + 1
			end
		else
			count = count + 1
		end
	end
	QM.mutedCount = count

	if QM.SyncEventSubscriptions then
		QM.SyncEventSubscriptions(db)
	end
	if QM.RefreshOptions then
		QM.RefreshOptions()
	end
end

function QM.MarkDirtyAndSync(force)
	QM.dirty = true
	QM.Sync(force)
end

local function BoolText(v)
	return v and "|cff55ff55ON|r" or "|cffff6666OFF|r"
end

local function CountTable(t)
	local n = 0
	if type(t) == "table" then
		for _, v in pairs(t) do
			if v then n = n + 1 end
		end
	end
	return n
end

local function PrintStatus()
	local db = InitDB()
	local mounted = GetMountedState()
	local customCount = CountTable(db.customIDs)
	Print(string.format(
		"Enabled: %s | Mounted: %s | Active muted sounds: |cffffd200%d|r",
		BoolText(db.enabled),
		mounted and "Yes" or "No",
		QM.mutedCount
	))
	Print(string.format(
		"  Hooves: %s | Other mounts (while mounted): %s | Vocals: %s | Mounted-only: %s | Custom IDs: %d",
		BoolText(db.horseHooves),
		BoolText(db.otherMounts),
		BoolText(db.mountVocals),
		BoolText(db.onlyWhileMounted),
		customCount
	))
end

local function PrintHelp()
	Print("Commands (/qm or /quietmount):")
	Print("  /qm status          - Show current settings and active muted count")
	Print("  /qm on | off | toggle - Enable or disable the addon")
	Print("  /qm hooves          - Toggle horse / undead horse hoof footsteps")
	Print("  /qm mounts          - Toggle other mount footsteps (active while mounted)")
	Print("  /qm vocals          - Toggle mount neigh / rearing / idle sounds")
	Print("  /qm mountedonly     - Toggle muting hooves/vocals only while mounted")
	Print("  /qm add <id>        - Mute an extra sound FileDataID")
	Print("  /qm remove <id>     - Remove a custom sound FileDataID")
	Print("  /qm list            - List custom sound FileDataIDs")
	Print("  /qm test <id>       - Play a FileDataID once (temporarily unmuting it if muted)")
	Print("  /qm options         - Open the QuietMount settings panel")
end

local function OpenOptions()
	if InCombatLockdown and InCombatLockdown() then
		Print("Cannot open settings panel while in combat.")
		return true
	end
	if Settings and type(Settings.OpenToCategory) == "function" and QM.settingsCategory then
		local id = QM.settingsCategory.GetID and QM.settingsCategory:GetID() or QM.settingsCategory
		pcall(Settings.OpenToCategory, id)
		return true
	end
	if type(InterfaceOptionsFrame_OpenToCategory) == "function" and QM.optionsPanel then
		pcall(InterfaceOptionsFrame_OpenToCategory, QM.optionsPanel)
		pcall(InterfaceOptionsFrame_OpenToCategory, QM.optionsPanel)
		return true
	end
	return false
end

local function HandleSlash(msg)
	local db = InitDB()
	local raw = tostring(msg or ""):match("^%s*(.-)%s*$")
	local cmd, arg = raw:match("^(%S+)%s*(.-)$")
	cmd = cmd and cmd:lower() or ""

	if cmd == "" or cmd == "status" then
		PrintStatus()
	elseif cmd == "help" or cmd == "?" then
		PrintHelp()
	elseif cmd == "on" or cmd == "enable" then
		db.enabled = true
		QM.MarkDirtyAndSync(true)
		Print("Enabled. Active muted sounds: " .. QM.mutedCount)
	elseif cmd == "off" or cmd == "disable" then
		db.enabled = false
		QM.MarkDirtyAndSync(false)
		Print("Disabled. All mount sounds restored.")
	elseif cmd == "toggle" then
		db.enabled = not db.enabled
		QM.MarkDirtyAndSync(db.enabled)
		Print("Master mute is now " .. BoolText(db.enabled) .. " (" .. QM.mutedCount .. " muted).")
	elseif cmd == "hooves" or cmd == "horse" then
		db.horseHooves = not db.horseHooves
		QM.MarkDirtyAndSync(false)
		Print("Horse & skeletal horse hooves: " .. BoolText(db.horseHooves))
	elseif cmd == "mounts" or cmd == "other" then
		db.otherMounts = not db.otherMounts
		QM.MarkDirtyAndSync(false)
		Print("Other mount footsteps (while mounted): " .. BoolText(db.otherMounts))
	elseif cmd == "vocals" or cmd == "neigh" or cmd == "idle" then
		db.mountVocals = not db.mountVocals
		QM.MarkDirtyAndSync(false)
		Print("Mount vocals / rearing / idle: " .. BoolText(db.mountVocals))
	elseif cmd == "mountedonly" or cmd == "mounted" then
		db.onlyWhileMounted = not db.onlyWhileMounted
		QM.MarkDirtyAndSync(false)
		Print("Only mute hooves/vocals while mounted: " .. BoolText(db.onlyWhileMounted))
	elseif cmd == "add" then
		local id = tonumber(arg)
		if not id or id <= 0 or math.floor(id) ~= id then
			Print("Usage: /qm add <numeric FileDataID>")
			return
		end
		db.customIDs[id] = true
		QM.MarkDirtyAndSync(false)
		Print("Added custom FileDataID " .. id .. " (active muted: " .. QM.mutedCount .. ").")
	elseif cmd == "remove" or cmd == "del" then
		local id = tonumber(arg)
		if not id or id <= 0 or math.floor(id) ~= id then
			Print("Usage: /qm remove <numeric FileDataID>")
			return
		end
		if not db.customIDs[id] then
			Print("Custom FileDataID " .. id .. " is not in your custom list.")
			return
		end
		db.customIDs[id] = nil
		QM.MarkDirtyAndSync(false)
		Print("Removed custom FileDataID " .. id .. ".")
	elseif cmd == "list" then
		local ids = {}
		for id, active in pairs(db.customIDs) do
			if active then ids[#ids + 1] = id end
		end
		table.sort(ids)
		if #ids == 0 then
			Print("No custom FileDataIDs saved.")
		else
			local parts = {}
			for i = 1, #ids do parts[i] = tostring(ids[i]) end
			Print("Custom FileDataIDs (" .. #ids .. "): " .. table.concat(parts, ", "))
		end
	elseif cmd == "test" then
		local id = tonumber(arg)
		if not id or id <= 0 or math.floor(id) ~= id then
			Print("Usage: /qm test <numeric FileDataID>")
			return
		end
		if type(PlaySoundFile) ~= "function" then
			Print("PlaySoundFile is not available on this client.")
			return
		end
		local wasMuted = QM.muted[id] == true
		if wasMuted and type(UnmuteSoundFile) == "function" then
			pcall(UnmuteSoundFile, id)
		end
		local ok, willPlay = pcall(PlaySoundFile, id, "SFX")
		if wasMuted and type(MuteSoundFile) == "function" then
			local seq = (testSeq[id] or 0) + 1
			testSeq[id] = seq
			if C_Timer and type(C_Timer.After) == "function" then
				C_Timer.After(1.5, function()
					if testSeq[id] == seq and QM.muted[id] then
						pcall(MuteSoundFile, id)
					end
				end)
			else
				pcall(MuteSoundFile, id)
			end
		end
		Print(string.format(
			"Tested FileDataID %d (currently %s, played: %s).",
			id,
			wasMuted and "muted" or "unmuted",
			(ok and willPlay) and "yes" or "no/unknown"
		))
	elseif cmd == "options" or cmd == "config" or cmd == "ui" then
		if not OpenOptions() then
			Print("Settings UI is unavailable; use /qm help for slash commands.")
		end
	else
		Print("Unknown command: " .. cmd)
		PrintHelp()
	end
end

-- Native Settings panel (Esc -> Options -> AddOns -> QuietMount)
local function SetupOptionsPanel()
	if type(CreateFrame) ~= "function" then return end
	if not (Settings and type(Settings.RegisterCanvasLayoutCategory) == "function")
		and type(InterfaceOptions_AddCategory) ~= "function" then
		return
	end

	local panel = CreateFrame("Frame", "QuietMountOptionsPanel")
	panel.name = "QuietMount"
	QM.optionsPanel = panel

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	if title then
		title:SetPoint("TOPLEFT", 16, -16)
		title:SetText("QuietMount")
	end

	local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	if subtitle then
		subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
		subtitle:SetText("Silences mount hoofbeats and movement sounds. Slash command: /qm")
	end

	local function MakeCheckbox(key, label, tooltip, yOffset)
		local cb = CreateFrame("CheckButton", "QuietMountCB_" .. key, panel, "InterfaceOptionsCheckButtonTemplate")
		if not cb then return nil end
		cb:SetPoint("TOPLEFT", 16, yOffset)
		local textObj = cb.Text or _G[cb:GetName() .. "Text"]
		if textObj and textObj.SetText then
			textObj:SetText(label)
		end
		cb.tooltipText = tooltip
		cb:SetScript("OnClick", function(self)
			local db = InitDB()
			db[key] = self:GetChecked() and true or false
			QM.MarkDirtyAndSync(false)
		end)
		QM.optionControls[key] = cb
		return cb
	end

	local hoofCount = QM.Sounds and QM.Sounds.horseHooves and #QM.Sounds.horseHooves or 0
	local otherCount = QM.Sounds and QM.Sounds.otherMounts and #QM.Sounds.otherMounts or 0
	local vocalCount = QM.Sounds and QM.Sounds.mountVocals and #QM.Sounds.mountVocals or 0

	MakeCheckbox("enabled", "Enable QuietMount", "Master toggle for all mount sound muting.", -60)
	MakeCheckbox("horseHooves", "Silence horse & Undead Skeletal Horse hooves (" .. hoofCount .. " sounds)", "Mutes classic and modern horse/quadruped hoof footsteps and jump-land sounds.", -94)
	MakeCheckbox("otherMounts", "Silence other mount footsteps while mounted (" .. otherCount .. " sounds)", "Mutes Wolf, Kodo, Raptor, Tiger, Galestrider, and Mechanostrider movement sounds only while you are mounted.", -128)
	MakeCheckbox("mountVocals", "Silence mount neighs, rearing, and idle vocals (" .. vocalCount .. " sounds)", "Mutes mount stand/rearing/chuff sounds such as Undead Horse idle vocals.", -162)
	MakeCheckbox("onlyWhileMounted", "Only silence hooves & vocals while I am mounted", "When checked, nearby players' horses remain audible while you are on foot.", -196)

	local statusText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	if statusText then
		statusText:SetPoint("TOPLEFT", 20, -240)
	end

	function QM.RefreshOptions()
		if panel.IsShown and not panel:IsShown() then return end
		local db = InitDB()
		for key, cb in pairs(QM.optionControls) do
			if cb and cb.SetChecked then
				cb:SetChecked(db[key] == true)
			end
		end
		if statusText and statusText.SetText then
			statusText:SetText(string.format(
				"Status: %s  |  Currently muted: %d sound files  |  Mounted: %s",
				db.enabled and "Enabled" or "Disabled",
				QM.mutedCount,
				GetMountedState() and "Yes" or "No"
			))
		end
	end

	panel:SetScript("OnShow", QM.RefreshOptions)

	if Settings and type(Settings.RegisterCanvasLayoutCategory) == "function" then
		local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
		Settings.RegisterAddOnCategory(category)
		QM.settingsCategory = category
	elseif type(InterfaceOptions_AddCategory) == "function" then
		InterfaceOptions_AddCategory(panel)
	end
end

-- Event frame
local frame = CreateFrame("Frame")
local function SafeRegister(ev)
	pcall(frame.RegisterEvent, frame, ev)
end

SafeRegister("ADDON_LOADED")
SafeRegister("PLAYER_LOGIN")
SafeRegister("PLAYER_ENTERING_WORLD")
SafeRegister("PLAYER_MOUNT_DISPLAY_CHANGED")
SafeRegister("UPDATE_SHAPESHIFT_FORM")

local auraRegistered = false
function QM.SyncEventSubscriptions(db)
	local needAura = db and db.enabled and (db.otherMounts or db.onlyWhileMounted)
	if needAura and not auraRegistered then
		if frame.RegisterUnitEvent then
			local ok = pcall(frame.RegisterUnitEvent, frame, "UNIT_AURA", "player")
			if not ok then SafeRegister("UNIT_AURA") end
		else
			SafeRegister("UNIT_AURA")
		end
		auraRegistered = true
	elseif not needAura and auraRegistered then
		if frame.UnregisterEvent then
			pcall(frame.UnregisterEvent, frame, "UNIT_AURA")
		end
		auraRegistered = false
	end
end

frame:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON_NAME then return end
		if frame.UnregisterEvent then
			pcall(frame.UnregisterEvent, frame, "ADDON_LOADED")
		end
		InitDB()
		SetupOptionsPanel()
		QM.MarkDirtyAndSync(true)
	elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
		QM.Sync(false)
	elseif event == "UNIT_AURA" then
		if arg1 == "player" and (QM.dirty or QM.lastMounted ~= GetMountedState()) then
			QM.Sync(false)
		end
	else
		QM.Sync(false)
	end
end)

SLASH_QUIETMOUNT1 = "/qm"
SLASH_QUIETMOUNT2 = "/quietmount"
SlashCmdList["QUIETMOUNT"] = HandleSlash

-- Expose namespace for diagnostics / automated testing
_G.QuietMount = QM
