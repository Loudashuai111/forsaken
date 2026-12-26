local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local CONFIG = {
	ToggleKey = Enum.KeyCode.RightShift,
	SkinsPath = { "Assets", "Skins" },
	KillersFolder = "Killers",
	SurvivorsFolder = "Survivors",
	YieldEvery = 45,
	BuilderTimeout = 2.2,
	PreviewTimeout = 10.0,
	DescendantsWait = 1.8,
	FailedCacheTTL = 8,
	MaxRigCache = IsMobile and 3 or 8,
	IconPreloadTimeout = 2.0,
	AudioScanBatch = 2000,
	PreviewIdleFallback = "rbxassetid://104076320791914",
	PreviewDefaultYaw = math.rad(180),
	PreviewFOV = 38,
	Folder = "Skin Changer",
	DataFolder = "Skin Changer/data",
	FavoritesFile = "Skin Changer/favorites.json",
	EquippedFile = "Skin Changer/equipped.json",
	SettingsFile = "Skin Changer/settings.json",
	LegacyFavoritesFile = "ForsakenSkinChanger_Favorites.json",
	ConfigGuardDuration = 30,
	ConfigGuardInterval = 0.4,
	ConfigGuardMaxPatches = 8,
}

local THEME = {
	BgMain      = Color3.fromRGB(11, 11, 12),
	BgPanel     = Color3.fromRGB(18, 18, 20),
	BgCard      = Color3.fromRGB(26, 26, 29),
	BgCardHover = Color3.fromRGB(38, 38, 42),
	BgInput     = Color3.fromRGB(14, 14, 16),
	Border      = Color3.fromRGB(68, 68, 74),
	BorderSoft  = Color3.fromRGB(46, 46, 52),
	Accent      = Color3.fromRGB(228, 228, 234),
	AccentHover = Color3.fromRGB(255, 255, 255),
	AccentDark  = Color3.fromRGB(42, 42, 48),
	TextMain    = Color3.fromRGB(246, 246, 248),
	TextMuted   = Color3.fromRGB(160, 160, 168),
	TextDark    = Color3.fromRGB(14, 14, 16),
	Gold        = Color3.fromRGB(255, 208, 74),
	Success     = Color3.fromRGB(94, 214, 140),
	PreviewTop  = Color3.fromRGB(32, 32, 36),
}

local CHARACTER_ALIASES = {
	slasher = "slasher",
	["!slasher_friday"] = "slasher",
	["the stalker"] = "stalker",
}

local EXCLUDED_CHARS = {
	cat = true,
	horse = true,
	martist = true,
	maartist = true,
}

local VFX_CLASSES = {
	ParticleEmitter = true,
	Trail = true,
	Beam = true,
	PointLight = true,
	SpotLight = true,
	SurfaceLight = true,
	Fire = true,
	Smoke = true,
	Sparkles = true,
	Highlight = true,
}

local INVIS_NUM_SEQ = NumberSequence.new(1)

local UNSAFE_SOUND_NAMES = {
	id = true, soundid = true, start = true, ["end"] = true, loop = true,
	killers = true, survivors = true, killer = true, survivor = true,
	music = true, sound = true, sfx = true, theme = true, audio = true,
	default = true, playerrig = true, killerrig = true, camerarig = true,
}

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then return hui end
	end
	local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if ok and coreGui then return coreGui end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function create(className, props, parent)
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") and (not props or props.BorderSizePixel == nil) then
		inst.BorderSizePixel = 0
	end
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent then inst.Parent = parent end
	return inst
end

local function addCorner(parent, radius)
	return create("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, parent)
end

local function addStroke(parent, color, thickness)
	return create("UIStroke", {
		Color = color or THEME.Border,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function tweenProp(inst, duration, props, style, dir)
	local tw = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local function addGradient(parent, topColor, bottomColor, rotation)
	return create("UIGradient", {
		Color = ColorSequence.new(topColor or Color3.new(1, 1, 1), bottomColor or Color3.fromRGB(196, 196, 196)),
		Rotation = rotation or 90,
	}, parent)
end

local function addStrokeHover(btn, hoverColor, isActive)
	if IsMobile then return end
	local st = btn:FindFirstChildOfClass("UIStroke")
	if not st then return end
	local rest = nil
	btn.MouseEnter:Connect(function()
		if isActive and isActive() then return end
		rest = st.Color
		local targetCol = type(hoverColor) == "string" and (THEME[hoverColor] or THEME.AccentHover) or hoverColor
		tweenProp(st, 0.12, { Color = targetCol })
	end)
	btn.MouseLeave:Connect(function()
		if isActive and isActive() then return end
		if rest then
			tweenProp(st, 0.12, { Color = rest })
		end
	end)
end

local function resolvePath(root, list)
	local cur = root
	for _, seg in ipairs(list) do
		if not cur then return nil end
		cur = cur:FindFirstChild(seg)
	end
	return cur
end

local function safeRequire(pathList)
	local mod = resolvePath(ReplicatedStorage, pathList)
	if mod and mod:IsA("ModuleScript") then
		local ok, res = pcall(require, mod)
		if ok then return res end
	end
	return nil
end

local RigBuilderMod = safeRequire({ "Systems", "Player", "UI", "Menus", "Shop", "Classes", "RigBuilder" })
local PreviewRigsMod = safeRequire({ "Systems", "Player", "UI", "Menus", "Shop", "Classes", "PreviewRigs" })
local NetworkMod = safeRequire({ "Modules", "Network", "Network" })
local ActorsMod = safeRequire({ "Modules", "Gameplay", "Actors" })
local UtilMod = safeRequire({ "Modules", "Utilities", "Util" })
local ChaseThemesMod = safeRequire({ "Systems", "Character", "Game", "ChaseThemes" })

local State = {
	ActiveTab = "Killers",
	Settings = {
		SuppressNotifications = true,
		VoicelineVolume = 1.0,
		EnableCutscenes = true,
		Mode = "full",
		CompactMode = false,
		MultiTapHideEnabled = false,
		MultiTapHideCount = 3,
		WindowX = nil,
		WindowY = nil,
		WindowW = nil,
		WindowH = nil,
	},
	SelectedChar = nil,
	SelectedSkin = nil,
	SearchText = "",
	Favorites = {},
	FavoritesCount = 0,
	ConfigGuardToken = 0,
	ApplyToken = 0,
	EquippedByChar = {},
	ActiveConnections = {},
	ConfigUndoLog = {},
	OriginalAudioState = setmetatable({}, { __mode = "k" }),
	HiddenRealParts = setmetatable({}, { __mode = "k" }),
	HiddenRealHeadParts = setmetatable({}, { __mode = "k" }),
	HiddenRealDecals = setmetatable({}, { __mode = "k" }),
	HiddenRealGuis = setmetatable({}, { __mode = "k" }),
	HiddenRealVFX = setmetatable({}, { __mode = "k" }),
	LocalRig = nil,
	LocalRigTracks = {},
	LocalVictimRig = nil,
	HiddenVictimParts = setmetatable({}, { __mode = "k" }),
	HiddenVictimDecals = setmetatable({}, { __mode = "k" }),
	ExtraHandRigs = {},
	VoicelineSound = nil,
	VoicelineCooldowns = {},
	VoicelineLastPick = {},
	VoicelineFetching = false,
	LastAnyVoicelineAt = 0,
	IdleVoicelineThread = nil,
	LastHealth = nil,
	LastLowHPState = false,
	LastCrouchState = false,
	LastSk8State = false,
	LastBurningState = false,
	LastSurvivorTriggered = false,
	RigCache = {},
	RigCacheOrder = {},
	RigFailedCache = {},
	RigReason = {},
	InFlightRigs = {},
	AudioWatcherConns = setmetatable({}, { __mode = "k" }),
	ScreenGui = nil,
	Index = {
		Killers = {},
		Survivors = {},
		Favorites = {},
	},
}

local Fav = { CardRefs = {} }

function Fav.Key(skin)
	return tostring(skin.Category) .. "/" .. tostring(skin.SourceCharName) .. "/" .. tostring(skin.Id)
end

function Fav.Is(skin)
	return skin ~= nil and State.Favorites[Fav.Key(skin)] == true
end

function Fav.Prepare()
	if type(isfolder) == "function" and type(makefolder) == "function" then
		pcall(function()
			if not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end
		end)
	end
end

function Fav.ReadJson(path)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
	local ok, data = pcall(function()
		if isfile(path) then
			return HttpService:JSONDecode(readfile(path))
		end
		return nil
	end)
	return ok and type(data) == "table" and data or nil
end

function Fav.WriteJson(path, value)
	if type(writefile) ~= "function" then return end
	Fav.Prepare()
	pcall(function()
		writefile(path, HttpService:JSONEncode(value))
	end)
end

function Fav.Load()
	local data = Fav.ReadJson(CONFIG.FavoritesFile) or Fav.ReadJson(CONFIG.LegacyFavoritesFile)
	if data then
		for _, key in ipairs(data) do
			if type(key) == "string" then
				State.Favorites[key] = true
			end
		end
	end
end

function Fav.Save()
	local list = {}
	for key in pairs(State.Favorites) do
		table.insert(list, key)
	end
	table.sort(list)
	Fav.WriteJson(CONFIG.FavoritesFile, list)
end

function Fav.SaveEquipped()
	local map = {}
	for charName, skin in pairs(State.EquippedByChar) do
		if type(charName) == "string" and type(skin) == "table" then
			map[charName] = Fav.Key(skin)
		end
	end
	Fav.WriteJson(CONFIG.EquippedFile, map)
end

function Fav.SaveSettings()
	local savedTab = (State.ActiveTab == "Settings") and "Killers" or State.ActiveTab
	Fav.WriteJson(CONFIG.SettingsFile, {
		Tab = savedTab,
		Char = State.SelectedChar,
		SuppressNotifications = State.Settings.SuppressNotifications,
		VoicelineVolume = State.Settings.VoicelineVolume,
		EnableCutscenes = State.Settings.EnableCutscenes,
		Mode = State.Settings.Mode,
		CompactMode = State.Settings.CompactMode,
		MultiTapHideEnabled = State.Settings.MultiTapHideEnabled,
		MultiTapHideCount = State.Settings.MultiTapHideCount,
		WindowX = State.Settings.WindowX,
		WindowY = State.Settings.WindowY,
		WindowW = State.Settings.WindowW,
		WindowH = State.Settings.WindowH,
	})
end

function Fav.RestoreEquipped()
	local map = Fav.ReadJson(CONFIG.EquippedFile)
	if not map then return 0 end
	local restored = 0
	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for _, entry in pairs(State.Index[catName] or {}) do
			for _, skin in ipairs(entry.Skins) do
				if map[skin.CharName] == Fav.Key(skin) and not State.EquippedByChar[skin.CharName] then
					State.EquippedByChar[skin.CharName] = skin
					restored += 1
				end
			end
		end
	end
	return restored
end

function Fav.Rebuild()
	local favIndex = {}
	local count = 0
	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for charName, entry in pairs(State.Index[catName]) do
			for _, skin in ipairs(entry.Skins) do
				if not skin.__InventoryOnlyAlias and State.Favorites[Fav.Key(skin)] then
					local favEntry = favIndex[charName]
					if not favEntry then
						favEntry = { Name = charName, Icon = entry.Icon, Skins = {} }
						favIndex[charName] = favEntry
					end
					table.insert(favEntry.Skins, skin)
					count += 1
				end
			end
		end
	end
	for _, e in pairs(favIndex) do
		table.sort(e.Skins, function(a, b) return a.Name:lower() < b.Name:lower() end)
	end
	State.Index.Favorites = favIndex
	State.FavoritesCount = count
	return count
end

Fav.Prepare()
Fav.Load()
do
	local initSettings = Fav.ReadJson(CONFIG.SettingsFile)
	if initSettings then
		if type(initSettings.SuppressNotifications) == "boolean" then
			State.Settings.SuppressNotifications = initSettings.SuppressNotifications
		end
		if type(initSettings.VoicelineVolume) == "number" then
			State.Settings.VoicelineVolume = math.clamp(initSettings.VoicelineVolume, 0, 2)
		end
		if type(initSettings.EnableCutscenes) == "boolean" then
			State.Settings.EnableCutscenes = initSettings.EnableCutscenes
		end
		if initSettings.Mode == "full" or initSettings.Mode == "lite" then
			State.Settings.Mode = initSettings.Mode
		end
		if type(initSettings.CompactMode) == "boolean" then
			State.Settings.CompactMode = initSettings.CompactMode
		end
		if type(initSettings.MultiTapHideEnabled) == "boolean" then
			State.Settings.MultiTapHideEnabled = initSettings.MultiTapHideEnabled
		end
		if type(initSettings.MultiTapHideCount) == "number" then
			State.Settings.MultiTapHideCount = math.clamp(math.floor(initSettings.MultiTapHideCount), 2, 5)
		end
		if type(initSettings.WindowX) == "number" then State.Settings.WindowX = initSettings.WindowX end
		if type(initSettings.WindowY) == "number" then State.Settings.WindowY = initSettings.WindowY end
		if type(initSettings.WindowW) == "number" then State.Settings.WindowW = initSettings.WindowW end
		if type(initSettings.WindowH) == "number" then State.Settings.WindowH = initSettings.WindowH end
	end
end

local function canonicalCharName(name)
	if type(name) ~= "string" then return "" end
	local low = name:lower()
	return CHARACTER_ALIASES[low] or low
end

local function isExcludedChar(charName)
	if type(charName) ~= "string" then return false end
	local low = charName:lower()
	local stripped = low:gsub("^[!#@_%s]+", "")
	if EXCLUDED_CHARS[low] or EXCLUDED_CHARS[stripped] then
		return true
	end
	return false
end

local function isExcludedSkin(skinId, displayName, charName)
	local idLow = type(skinId) == "string" and skinId:lower() or ""
	local dnLow = type(displayName) == "string" and displayName:lower() or ""
	local chLow = type(charName) == "string" and charName:lower() or ""
	if chLow == "noli" and (dnLow == "fanart" or idLow:find("painter", 1, true)) then
		return true
	end
	return false
end

local function isNarratorSkin(skinData)
	if not skinData then return false end
	local idLow = (skinData.Id or ""):lower()
	local nameLow = (skinData.Name or ""):lower()
	return idLow:find("narrator", 1, true) ~= nil or nameLow:find("narrator", 1, true) ~= nil
end

local function isContentCreatorNoli(skinData)
	if not skinData or canonicalCharName(skinData.CharName) ~= "noli" then return false end
	local idLow = (skinData.Id or ""):lower()
	local nameLow = (skinData.Name or ""):lower()
	return idLow:find("contentcreator", 1, true) ~= nil
		or idLow:find("content_creator", 1, true) ~= nil
		or idLow:find("content creator", 1, true) ~= nil
		or nameLow:find("content creator", 1, true) ~= nil
end

local function isCCNoliInventoryTarget(skinData)
	if not skinData then return false end
	if skinData.__InventoryOnlyAlias then return true end
	if canonicalCharName(skinData.CharName or skinData.SourceCharName or "") ~= "noli" then
		return false
	end
	local idLow = tostring(skinData.Id or ""):lower()
	local nameLow = tostring(skinData.Name or ""):lower()
	return idLow:find("ccnoli", 1, true) ~= nil
		or idLow:find("contentcreator", 1, true) ~= nil
		or idLow:find("content_creator", 1, true) ~= nil
		or idLow:find("content creator", 1, true) ~= nil
		or nameLow:find("ccnoli", 1, true) ~= nil
		or nameLow:find("contentcreator", 1, true) ~= nil
		or nameLow:find("content_creator", 1, true) ~= nil
		or nameLow:find("content creator", 1, true) ~= nil
end

local function isInMatch(character)
	if not character or not character.Parent then return false end
	local wsPlayers = workspace:FindFirstChild("Players")
	if not wsPlayers then return false end
	local killers = wsPlayers:FindFirstChild("Killers")
	local survivors = wsPlayers:FindFirstChild("Survivors")
	return (killers and character:IsDescendantOf(killers))
		or (survivors and character:IsDescendantOf(survivors))
end

local function getCharacterActorName(character)
	if not character then return nil end
	local attr = character:GetAttribute("ActorDisplayName")
	if type(attr) == "string" and attr ~= "" then return attr end
	return character.Name
end

local function isSameCharacter(character, skinCharName)
	if not character or not skinCharName then return false end
	local target = canonicalCharName(skinCharName)
	local actorName = canonicalCharName(getCharacterActorName(character) or "")
	local charName = canonicalCharName(character.Name)
	return actorName == target or charName == target
end

local function getLiveActorInfo(character)
	if not ActorsMod or type(ActorsMod.CurrentActors) ~= "table" then return nil end
	local info = ActorsMod.CurrentActors[LocalPlayer] or ActorsMod.CurrentActors[character]
	if info and info.Rig == character then
		return info
	end
	return nil
end

local normIdCache = {}
local normIdCacheSize = 0
local function normalizeAssetId(id)
	local t = type(id)
	if t == "number" then
		if id <= 0 then return nil end
		local cached = normIdCache[id]
		if cached ~= nil then return cached end
		local res = "rbxassetid://" .. tostring(id)
		if normIdCacheSize >= 2048 then
			table.clear(normIdCache)
			normIdCacheSize = 0
		end
		normIdCache[id] = res
		normIdCacheSize += 1
		return res
	end
	if t ~= "string" or id == "" then return nil end
	if id:find("://", 1, true) and not id:lower():find("rbxassetid://", 1, true) and not id:lower():find("http://", 1, true) and not id:lower():find("https://", 1, true) then
		return id
	end
	local cached = normIdCache[id]
	if cached ~= nil then return cached or nil end
	local num = id:match("%d+")
	local res = (num and tonumber(num) and tonumber(num) > 0) and ("rbxassetid://" .. num) or false
	if normIdCacheSize >= 2048 then
		table.clear(normIdCache)
		normIdCacheSize = 0
	end
	normIdCache[id] = res
	normIdCacheSize += 1
	return res or nil
end

local function flattenAssetTable(tbl, prefix, out, volOut, visited)
	out = out or {}
	volOut = volOut or {}
	visited = visited or {}
	if type(tbl) ~= "table" or visited[tbl] then return out, volOut end
	visited[tbl] = true

	if type(tbl.SoundId) == "string" and tbl.SoundId ~= "" then
		local n = normalizeAssetId(tbl.SoundId)
		if n then
			out[prefix] = n
			if type(tbl.Volume) == "number" then volOut[n] = tbl.Volume end
		end
		return out, volOut
	elseif type(tbl.ID) == "string" and tbl.ID ~= "" then
		local n = normalizeAssetId(tbl.ID)
		if n then
			out[prefix] = n
			if type(tbl.Volume) == "number" then volOut[n] = tbl.Volume end
		end
		return out, volOut
	end

	for k, v in pairs(tbl) do
		local keyStr = tostring(k)
		local keyPath = (prefix ~= "" and (prefix .. "." .. keyStr)) or keyStr
		if type(v) == "string" then
			local n = normalizeAssetId(v)
			if n then out[keyPath] = n end
		elseif type(v) == "number" and v > 100000 then
			local n = normalizeAssetId(v)
			if n then out[keyPath] = n end
		elseif type(v) == "table" then
			flattenAssetTable(v, keyPath, out, volOut, visited)
		end
	end
	return out, volOut
end

local function lookupAssetKey(flat, key)
	if not flat then return nil end
	if flat[key] then return flat[key] end
	local stripped = key:gsub("%.%d+$", "")
	if stripped ~= key and flat[stripped] then return flat[stripped] end
	if flat[key .. ".1"] then return flat[key .. ".1"] end
	if stripped ~= key and flat[stripped .. ".1"] then return flat[stripped .. ".1"] end
	return nil
end

local function animKeyPriority(k)
	local l = k:lower()
	if l:find("victim") or l:find("camera") or l:find("playerrig") then return 100 end
	if l:find("injured") then return 50 end
	if l:find("combo") or l:find("cancel") then return 40 end
	if l:find("parry", 1, true) or l:find("charged", 1, true) or l:find("empower", 1, true) or l:find("counter", 1, true) then return 25 end
	if l == "idle" or l == "walk" or l == "run" or l == "stab" or l == "slash" or l == "punch" then return 1 end
	return 20
end

local function buildTerrorRadiusPairs(origTR, newTR, idMap)
	if type(origTR) ~= "table" or type(newTR) ~= "table" then return end

	local function sortLayers(tr)
		local list = {}
		local chaseId = nil
		for k, v in pairs(tr) do
			local dist = tonumber(k)
			local id = type(v) == "table" and normalizeAssetId(v.ID or v.SoundId) or normalizeAssetId(v)
			if dist and id then
				table.insert(list, { dist = dist, id = id, chase = (type(v) == "table" and v.Chase == true) })
				if type(v) == "table" and v.Chase == true then
					chaseId = id
				end
			end
		end
		table.sort(list, function(a, b) return a.dist < b.dist end)
		return list, chaseId
	end

	local origList, origChase = sortLayers(origTR)
	local newList, newChase = sortLayers(newTR)

	if origChase and newChase and origChase ~= newChase then
		idMap[origChase] = newChase
	end

	for i, oLayer in ipairs(origList) do
		local nLayer = newList[i] or newList[#newList]
		if nLayer and oLayer.id ~= nLayer.id then
			idMap[oLayer.id] = nLayer.id
		end
	end
end

local function buildReverseIdMap(origTbl, newTbl, isSound)
	local origFlat = flattenAssetTable(origTbl, "")
	local newFlat, newVols = flattenAssetTable(newTbl, "")

	local idMap = {}
	local nameMap = {}
	local priorityWritten = {}

	local function assignMapping(oldId, newId, prio)
		if not oldId or not newId or oldId == newId then return end
		if priorityWritten[oldId] == nil or prio < priorityWritten[oldId] then
			idMap[oldId] = newId
			priorityWritten[oldId] = prio
		end
	end

	local origKeys = {}
	for k in pairs(origFlat) do table.insert(origKeys, k) end
	table.sort(origKeys)

	for _, key in ipairs(origKeys) do
		local kl = key:lower()
		local skip = (not isSound) and (kl:find("playerrig") or kl:find("victimrig") or kl:find("camerarig"))
		if not skip then
			local oldId = origFlat[key]
			local targetId = lookupAssetKey(newFlat, key)
			assignMapping(oldId, targetId, animKeyPriority(key))
		end
	end

	if isSound then
		if type(origTbl) == "table" and type(newTbl) == "table" then
			buildTerrorRadiusPairs(
				origTbl.Sounds and origTbl.Sounds.TerrorRadiusThemes,
				newTbl.Sounds and newTbl.Sounds.TerrorRadiusThemes,
				idMap
			)
		end

		local newKeys = {}
		for k in pairs(newFlat) do table.insert(newKeys, k) end
		table.sort(newKeys)
		for _, key in ipairs(newKeys) do
			local targetId = newFlat[key]
			local shortName = (key:match("([^%.]+)$") or key):lower()
			if #shortName >= 3 and not UNSAFE_SOUND_NAMES[shortName] and not shortName:match("^%d+$") then
				nameMap[shortName] = targetId
			end
			local rootKey = (key:match("^([^%.]+)") or key):lower()
			if #rootKey >= 3 and not UNSAFE_SOUND_NAMES[rootKey] and not key:find("%.") then
				nameMap[rootKey] = targetId
			end
		end
	end

	return idMap, nameMap, origFlat, newFlat, newVols
end

local function recordConfigWrite(tbl, key, newVal)
	table.insert(State.ConfigUndoLog, {
		tbl = tbl,
		key = key,
		hadKey = (rawget(tbl, key) ~= nil),
		oldVal = rawget(tbl, key),
	})
	tbl[key] = newVal
end

local function restorePatchedConfigs()
	for i = #State.ConfigUndoLog, 1, -1 do
		local entry = State.ConfigUndoLog[i]
		if entry.tbl then
			if entry.hadKey then
				entry.tbl[entry.key] = entry.oldVal
			else
				entry.tbl[entry.key] = nil
			end
		end
	end
	table.clear(State.ConfigUndoLog)
end

local DATA_CACHE = {
	Memory = {},
	Loading = {},
	LastFail = {},
	OnUpdated = {},
	Updating = false,
	RetryCooldown = 15,
	CheckCooldown = 300,
	RepoApiUrl = "https://api.github.com/repos/lzzsnzl/Skin-changer-json/contents",
	Offline = true,
	MetaFile = CONFIG.DataFolder .. "/_manifest.json",
	Manifest = {
		io_data = {
			File = "io_data.json",
			Url = "https://github.com/lzzsnzl/Skin-changer-json/raw/refs/heads/main/io_data.json",
		},
		jd_vfx = {
			File = "jd_vfx.json",
			Url = "https://github.com/lzzsnzl/Skin-changer-json/raw/refs/heads/main/jd_vfx.json",
		},
		bundled_skins = {
			File = "bundled_skins.json",
			Url = "https://github.com/lzzsnzl/Skin-changer-json/raw/refs/heads/main/bundled_skins.json",
		},
		cutscenes = {
			File = "cutscenes.json",
			Url = "https://github.com/lzzsnzl/Skin-changer-json/raw/refs/heads/main/cutscenes.json",
		},
	},
}

do
	function DATA_CACHE.Prepare()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			pcall(function()
				if not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end
				if not isfolder(CONFIG.DataFolder) then makefolder(CONFIG.DataFolder) end
			end)
		end
	end

	local function canFS()
		return type(isfile) == "function" and type(readfile) == "function" and type(writefile) == "function"
	end

	local function canonicalPath(entry)
		return CONFIG.DataFolder .. "/" .. entry.File
	end

	local function toRawUrl(url)
		return url:gsub("^https://github%.com/([^/]+/[^/]+)/raw/refs/heads/", "https://raw.githubusercontent.com/%1/")
	end

	local function getRequestFn()
		return (type(request) == "function" and request)
			or (type(http_request) == "function" and http_request)
			or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
			or (type(http) == "table" and type(http.request) == "function" and http.request)
			or nil
	end

	local function altPaths(entry)
		local base = entry.File:gsub("%.json$", "")
		return {
			CONFIG.Folder .. "/" .. entry.File,
			CONFIG.Folder .. "/cache/" .. entry.File,
			entry.File,
			CONFIG.DataFolder .. "/" .. base .. ".txt",
			CONFIG.Folder .. "/" .. base .. ".txt",
			base .. ".txt",
		}
	end

	local function readRaw(path)
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
		local okEx, exists = pcall(isfile, path)
		if not okEx or not exists then return nil end
		local okRd, raw = pcall(readfile, path)
		if not okRd or type(raw) ~= "string" or #raw < 2 then return nil end
		if not (raw:match("^%s*{") and raw:match("}%s*$")) then return nil end
		return raw
	end

	local function removeDuplicates(entry, keepPath)
		if type(delfile) ~= "function" or type(isfile) ~= "function" then return end
		for _, alt in ipairs(altPaths(entry)) do
			if alt ~= keepPath then
				local okEx, exists = pcall(isfile, alt)
				if okEx and exists then
					pcall(delfile, alt)
				end
			end
		end
	end

	local function httpFetchRaw(url)
		if DATA_CACHE.Offline then return nil end
		local ok, body = pcall(function() return game:HttpGet(url) end)
		if ok and type(body) == "string" and #body >= 2 then
			return body
		end
		local req = getRequestFn()
		if req then
			local okR, res = pcall(req, { Url = url, Method = "GET" })
			if okR and type(res) == "table" and type(res.Body) == "string" and #res.Body >= 2 then
				return res.Body
			end
		end
		return nil
	end

	local function httpGet(url, cacheBust)
		local suffix = cacheBust and ("?v=" .. tostring(cacheBust)) or ""
		local rawUrl = toRawUrl(url) .. suffix
		local raw = httpFetchRaw(rawUrl)
		if raw and raw:match("^%s*{") and raw:match("}%s*$") then
			return raw
		end
		local fallbackUrl = url .. suffix
		if fallbackUrl ~= rawUrl then
			local rawAlt = httpFetchRaw(fallbackUrl)
			if rawAlt and rawAlt:match("^%s*{") and rawAlt:match("}%s*$") then
				return rawAlt
			end
		end
		return nil
	end

	local function decodeJson(raw)
		if type(raw) ~= "string" or #raw < 2 then return nil end
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if ok and type(decoded) == "table" and next(decoded) ~= nil then
			return decoded
		end
		return nil
	end

	local function readMeta()
		if not canFS() then return { LastCheck = 0, Files = {} } end
		local raw = readRaw(DATA_CACHE.MetaFile)
		local decoded = raw and decodeJson(raw)
		if type(decoded) == "table" then
			decoded.Files = type(decoded.Files) == "table" and decoded.Files or {}
			decoded.LastCheck = tonumber(decoded.LastCheck) or 0
			return decoded
		end
		return { LastCheck = 0, Files = {} }
	end

	local function writeMeta(meta)
		if not canFS() then return end
		DATA_CACHE.Prepare()
		pcall(function()
			writefile(DATA_CACHE.MetaFile, HttpService:JSONEncode(meta))
		end)
	end

	local function getHeaderCI(headers, name)
		if type(headers) ~= "table" then return nil end
		local target = name:lower()
		for k, v in pairs(headers) do
			if tostring(k):lower() == target then
				return tostring(v)
			end
		end
		return nil
	end

	local function fetchRepoIndex()
		if DATA_CACHE.Offline then return nil end
		local body = nil
		local req = getRequestFn()
		if req then
			local okR, res = pcall(req, {
				Url = DATA_CACHE.RepoApiUrl,
				Method = "GET",
				Headers = {
					["User-Agent"] = "ForsakenSC",
					["Accept"] = "application/vnd.github+json",
				},
			})
			if okR and type(res) == "table" and (res.StatusCode == nil or res.StatusCode == 200) and type(res.Body) == "string" then
				body = res.Body
			end
		end
		if not body then
			local ok, raw = pcall(function() return game:HttpGet(DATA_CACHE.RepoApiUrl) end)
			if ok and type(raw) == "string" then
				body = raw
			end
		end
		if not body or #body < 4 then return nil end
		local okJ, list = pcall(function() return HttpService:JSONDecode(body) end)
		if not okJ or type(list) ~= "table" or #list == 0 then return nil end
		local index = {}
		for _, item in ipairs(list) do
			if type(item) == "table" and type(item.name) == "string" and type(item.sha) == "string" then
				index[item.name:lower()] = {
					Sha = item.sha,
					Size = tonumber(item.size) or 0,
				}
			end
		end
		return next(index) ~= nil and index or nil
	end

	local function fetchHeadMeta(url)
		local req = getRequestFn()
		if not req then return nil end
		local okR, res = pcall(req, {
			Url = toRawUrl(url),
			Method = "HEAD",
			Headers = { ["User-Agent"] = "ForsakenSC" },
		})
		if not okR or type(res) ~= "table" then return nil end
		if res.StatusCode and res.StatusCode ~= 200 then return nil end
		local etag = getHeaderCI(res.Headers, "etag")
		local clen = tonumber(getHeaderCI(res.Headers, "content-length") or "") or 0
		if etag or clen > 0 then
			return { ETag = etag, Size = clen }
		end
		return nil
	end

	function DATA_CACHE.EnsureLocal(key)
		local entry = DATA_CACHE.Manifest[key]
		if not entry then return nil end
		local canonical = canonicalPath(entry)

		if canFS() then
			DATA_CACHE.Prepare()
			local raw = readRaw(canonical)
			if raw then
				removeDuplicates(entry, canonical)
				return raw
			end
			for _, alt in ipairs(altPaths(entry)) do
				local altRaw = readRaw(alt)
				if altRaw then
					pcall(writefile, canonical, altRaw)
					removeDuplicates(entry, canonical)
					return altRaw
				end
			end
		end

		local downloaded = httpGet(entry.Url)
		if downloaded and decodeJson(downloaded) then
			if canFS() then
				DATA_CACHE.Prepare()
				pcall(writefile, canonical, downloaded)
				removeDuplicates(entry, canonical)
			end
			return downloaded
		end
		return nil
	end

	function DATA_CACHE.Load(key)
		if DATA_CACHE.Memory[key] then
			return DATA_CACHE.Memory[key]
		end
		local entry = DATA_CACHE.Manifest[key]
		if not entry then return nil end

		local waitDeadline = os.clock() + 12
		while DATA_CACHE.Loading[key] and os.clock() < waitDeadline do
			task.wait(0.05)
		end
		if DATA_CACHE.Memory[key] then
			return DATA_CACHE.Memory[key]
		end

		local lastFail = DATA_CACHE.LastFail[key]
		if lastFail and (os.clock() - lastFail) < DATA_CACHE.RetryCooldown then
			return nil
		end

		DATA_CACHE.Loading[key] = true
		local result = nil
		local canonical = canonicalPath(entry)

		local raw = DATA_CACHE.EnsureLocal(key)
		if raw then
			result = decodeJson(raw)
			if not result then
				if type(delfile) == "function" and type(isfile) == "function" then
					local okEx, exists = pcall(isfile, canonical)
					if okEx and exists then pcall(delfile, canonical) end
				end
				local fresh = httpGet(entry.Url, os.time())
				if fresh then
					result = decodeJson(fresh)
					if result and canFS() then
						DATA_CACHE.Prepare()
						pcall(writefile, canonical, fresh)
						removeDuplicates(entry, canonical)
					end
				end
			end
		end

		DATA_CACHE.Loading[key] = nil
		if result then
			DATA_CACHE.Memory[key] = result
			DATA_CACHE.LastFail[key] = nil
		else
			DATA_CACHE.LastFail[key] = os.clock()
		end
		return result
	end

	function DATA_CACHE.CheckForUpdates(force)
		if DATA_CACHE.Offline then return 0 end
		if DATA_CACHE.Updating or not canFS() then return 0 end
		DATA_CACHE.Updating = true
		local updatedCount = 0

		pcall(function()
			DATA_CACHE.Prepare()
			local meta = readMeta()
			local now = os.time()
			if not force and (now - (meta.LastCheck or 0)) < DATA_CACHE.CheckCooldown then
				return
			end

			local repoIndex = fetchRepoIndex()
			local metaDirty = false

			for key, entry in pairs(DATA_CACHE.Manifest) do
				local canonical = canonicalPath(entry)
				local localRaw = readRaw(canonical)
				local localSize = localRaw and #localRaw or 0
				local saved = meta.Files[key]
				local remote = repoIndex and repoIndex[entry.File:lower()] or nil
				if not remote then
					remote = fetchHeadMeta(entry.Url)
				end

				if remote then
					local needsDownload = false
					if not localRaw then
						needsDownload = true
					elseif remote.Sha then
						if type(saved) == "table" and saved.Sha then
							needsDownload = (saved.Sha ~= remote.Sha)
						elseif remote.Size > 0 and localSize ~= remote.Size then
							needsDownload = true
						else
							meta.Files[key] = { Sha = remote.Sha, Size = localSize }
							metaDirty = true
						end
					elseif remote.ETag then
						if type(saved) == "table" and saved.ETag then
							needsDownload = (saved.ETag ~= remote.ETag)
						elseif remote.Size > 0 and localSize ~= remote.Size then
							needsDownload = true
						else
							meta.Files[key] = { ETag = remote.ETag, Size = localSize }
							metaDirty = true
						end
					elseif remote.Size > 0 and localSize ~= remote.Size then
						needsDownload = true
					end

					if needsDownload then
						local bust = remote.Sha and remote.Sha:sub(1, 10) or now
						local fresh = httpGet(entry.Url, bust)
						local decoded = fresh and decodeJson(fresh)
						if decoded then
							pcall(writefile, canonical, fresh)
							removeDuplicates(entry, canonical)
							DATA_CACHE.Memory[key] = decoded
							DATA_CACHE.LastFail[key] = nil
							meta.Files[key] = {
								Sha = remote.Sha,
								ETag = remote.ETag,
								Size = #fresh,
							}
							metaDirty = true
							updatedCount += 1
							local cb = DATA_CACHE.OnUpdated[key]
							if type(cb) == "function" then
								pcall(cb, decoded)
							end
						end
					end
				end
				task.wait(0.03)
			end

			if repoIndex or metaDirty then
				meta.LastCheck = now
				writeMeta(meta)
			end
		end)

		DATA_CACHE.Updating = false
		return updatedCount
	end

	function DATA_CACHE.Warmup()
		task.spawn(function()
			DATA_CACHE.Prepare()
			for _, key in ipairs({ "bundled_skins", "io_data", "jd_vfx", "cutscenes" }) do
				if not DATA_CACHE.Memory[key] then
					DATA_CACHE.EnsureLocal(key)
					task.wait(0.05)
				end
			end
			DATA_CACHE.CheckForUpdates(false)
		end)
	end
end

DATA_CACHE.Warmup()

local IO = {}

IO.PATHS = {
	{ "Animations", "Introduction" }, { "Animations", "Victory" },
	{ "Sounds", "Introduction" }, { "Sounds", "IntroductionSound" },
	{ "Sounds", "VictoryTheme" }, { "Sounds", "Victory" },
	{ "Voicelines", "Introduction" }, { "Voicelines", "Victory" },
	{ "Voicelines", "Intro" }, { "Voicelines", "Outro" },
	{ "Videos", "Intro" }, { "Videos", "Outro" },
}
IO.SCALAR_KEYS = { "ForcedIntroTime", "ForcedOutroTime", "IntroText" }
IO.ANIM_KEYS = { "Introduction", "Victory" }

function IO.IsJason(skinData)
	return type(skinData) == "table" and tostring(skinData.SourceCharName or ""):lower() == "jason"
end

IO.Lookup = nil
DATA_CACHE.OnUpdated.io_data = function() IO.Lookup = nil end

function IO.Load()
	if IO.Lookup then return end
	local data = DATA_CACHE.Load("io_data")
	if type(data) ~= "table" then
		return
	end
	local lookup = {}
	for key, entry in pairs(data) do
		lookup[key:lower()] = entry
	end
	IO.Lookup = lookup
end

function IO.Copy(v, depth)
	if type(v) ~= "table" then return v end
	depth = (depth or 0) + 1
	if depth > 8 then return v end
	local c = {}
	for k, x in pairs(v) do
		c[k] = IO.Copy(x, depth)
	end
	return c
end

function IO.Merge(dst, src, depth)
	depth = (depth or 0) + 1
	for k, v in pairs(src) do
		if depth < 8 and type(v) == "table" and v[1] == nil and type(dst[k]) == "table" and dst[k][1] == nil then
			IO.Merge(dst[k], v, depth)
		else
			dst[k] = IO.Copy(v)
		end
	end
end

function IO.Find(skinData)
	IO.Load()
	local lk = IO.Lookup
	if not lk then return nil, nil end
	local idLow = skinData.IdLower or tostring(skinData.Id):lower()
	local c = tostring(skinData.SourceCharName or skinData.CharName or ""):lower()
	local skinEntry = lk["skin/" .. c .. "/" .. idLow]
	local baseEntry = lk["base/" .. c]
	return skinEntry, baseEntry
end

function IO.Build(skinData, liveCfg)
	local skinEntry, baseEntry = IO.Find(skinData)
	local out = {}
	local counts = { skin = 0, live = 0, base = 0 }
	for _, p in ipairs(IO.PATHS) do
		local sec, key = p[1], p[2]
		local liveVal, baseVal, skinVal = nil, nil, nil
		if type(liveCfg) == "table" and type(liveCfg[sec]) == "table" then
			liveVal = liveCfg[sec][key]
		end
		if baseEntry and type(baseEntry[sec]) == "table" then
			baseVal = baseEntry[sec][key]
		end
		if skinEntry and type(skinEntry[sec]) == "table" then
			skinVal = skinEntry[sec][key]
		end

		local value, origin = nil, nil
		if liveVal ~= nil then
			value, origin = IO.Copy(liveVal), "live"
		elseif skinVal ~= nil then
			value, origin = IO.Copy(skinVal), "skin"
		elseif baseVal ~= nil and sec ~= "Animations" then
			value, origin = IO.Copy(baseVal), "base"
		end
		if value ~= nil then
			out[sec] = out[sec] or {}
			out[sec][key] = value
			counts[origin] += 1
		end
	end
	for _, sk in ipairs(IO.SCALAR_KEYS) do
		local v = (skinEntry and skinEntry[sk] ~= nil and skinEntry[sk])
			or (type(liveCfg) == "table" and liveCfg[sk] ~= nil and liveCfg[sk])
			or (baseEntry and baseEntry[sk] ~= nil and baseEntry[sk])
			or nil
		if v ~= nil then
			out[sk] = v
		end
	end
	return out, counts
end

function IO.Shallow(src)
	local c = {}
	for k, v in pairs(src) do c[k] = v end
	local mt = getmetatable(src)
	if type(mt) == "table" then pcall(setmetatable, c, mt) end
	return c
end

function IO.Overlay(cfg, ioCfg)
	if type(cfg) ~= "table" then return cfg end
	local out = IO.Shallow(cfg)
	for sec, vals in pairs(ioCfg) do
		if type(vals) == "table" then
			local copy = type(out[sec]) == "table" and IO.Shallow(out[sec]) or {}
			for k, v in pairs(vals) do copy[k] = v end
			out[sec] = copy
		else
			out[sec] = vals
		end
	end
	return out
end

function IO.PatchAnimations(targetCfg, newAnims)
	if type(newAnims) ~= "table" then return end
	local cur = rawget(targetCfg, "Animations")
	if type(cur) ~= "table" then return end
	for _, k in ipairs(IO.ANIM_KEYS) do
		local nv = newAnims[k]
		if nv ~= nil and rawget(cur, k) ~= nv then
			recordConfigWrite(cur, k, nv)
		end
	end
end

function IO.AnimsNeedPatch(targetCfg, newAnims)
	if type(newAnims) ~= "table" then return false end
	local cur = rawget(targetCfg, "Animations")
	if type(cur) ~= "table" then return false end
	for _, k in ipairs(IO.ANIM_KEYS) do
		local nv = newAnims[k]
		if nv ~= nil and rawget(cur, k) ~= nv then return true end
	end
	return false
end

function IO.VideosStale(targetCfg, mergedCfg)
	local looksReal = type(mergedCfg.Sounds) == "table" or type(mergedCfg.Animations) == "table"
	return looksReal and mergedCfg.Videos == nil and rawget(targetCfg, "Videos") ~= nil
end

local CONFIG_NESTED = { Sounds = true, Instances = true, Expressions = true, Voicelines = true }

local function syncTableInPlace(targetTbl, newTbl, keepMissing)
	if type(targetTbl) ~= "table" or type(newTbl) ~= "table" then return end
	local toClear = {}
	if not keepMissing then
		for k in pairs(targetTbl) do
			if newTbl[k] == nil then
				table.insert(toClear, k)
			end
		end
	end
	for _, k in ipairs(toClear) do
		recordConfigWrite(targetTbl, k, nil)
	end
	for k, v in pairs(newTbl) do
		recordConfigWrite(targetTbl, k, v)
	end
end

local function applyMergedConfigInPlace(targetCfg, mergedCfg)
	if type(targetCfg) ~= "table" or type(mergedCfg) ~= "table" then return end
	for key, newVal in pairs(mergedCfg) do
		if key == "Animations" then
			IO.PatchAnimations(targetCfg, newVal)
		else
			local curVal = rawget(targetCfg, key)
			if CONFIG_NESTED[key] and type(curVal) == "table" and type(newVal) == "table" then
				syncTableInPlace(curVal, newVal, key == "Instances")
			elseif curVal ~= newVal then
				recordConfigWrite(targetCfg, key, newVal)
			end
		end
	end
	if IO.VideosStale(targetCfg, mergedCfg) then
		recordConfigWrite(targetCfg, "Videos", nil)
	end
end

local function configNeedsPatch(targetCfg, mergedCfg)
	if type(targetCfg) ~= "table" or type(mergedCfg) ~= "table" then return false end
	for key, newVal in pairs(mergedCfg) do
		if key == "Animations" then
			if IO.AnimsNeedPatch(targetCfg, newVal) then return true end
		else
			local curVal = rawget(targetCfg, key)
			if CONFIG_NESTED[key] and type(curVal) == "table" and type(newVal) == "table" then
				for k, v in pairs(newVal) do
					if rawget(curVal, k) ~= v then return true end
				end
			elseif curVal ~= newVal then
				return true
			end
		end
	end
	return IO.VideosStale(targetCfg, mergedCfg)
end

local JD_VFX = {
	Data = nil,
	Templates = {},
	ActiveClones = {},
	HiddenOriginals = setmetatable({}, { __mode = "k" }),
	Replaced = setmetatable({}, { __mode = "k" }),
}

DATA_CACHE.OnUpdated.jd_vfx = function() JD_VFX.Data = nil; table.clear(JD_VFX.Templates) end

function JD_VFX.Load()
	if JD_VFX.Data then return JD_VFX.Data end
	local decoded = DATA_CACHE.Load("jd_vfx")
	if type(decoded) == "table" then
		JD_VFX.Data = decoded
		return JD_VFX.Data
	end
	return {}
end

local function jdVec3(t)
	if type(t) ~= "table" then return Vector3.zero end
	return Vector3.new(t[1] or 0, t[2] or 0, t[3] or 0)
end

local function jdVec2(t)
	if type(t) ~= "table" then return Vector2.zero end
	return Vector2.new(t[1] or 0, t[2] or 0)
end

local function jdColor3(t)
	if type(t) ~= "table" then return Color3.new(1, 1, 1) end
	return Color3.fromRGB(t[1] or 255, t[2] or 255, t[3] or 255)
end

local function jdCFrame(t)
	if type(t) ~= "table" then return CFrame.new() end
	if #t == 3 then
		return CFrame.new(t[1] or 0, t[2] or 0, t[3] or 0)
	end
	return CFrame.new(
		t[1] or 0, t[2] or 0, t[3] or 0,
		t[4] or 1, t[5] or 0, t[6] or 0,
		t[7] or 0, t[8] or 1, t[9] or 0,
		t[10] or 0, t[11] or 0, t[12] or 1
	)
end

local function jdNumRange(t)
	if type(t) ~= "table" then return NumberRange.new(1) end
	local a = t[1] or 0
	local b = t[2] or a
	if b < a then a, b = b, a end
	return NumberRange.new(a, b)
end

local function jdNumSeq(t, allowNeg)
	if type(t) ~= "table" or #t == 0 then return NumberSequence.new(1) end
	local kps = {}
	for _, pt in ipairs(t) do
		local tm = math.clamp(pt[1] or 0, 0, 1)
		local val = pt[2] or 0
		if not allowNeg and val < 0 then val = 0 end
		local env = math.max(0, pt[3] or 0)
		table.insert(kps, NumberSequenceKeypoint.new(tm, val, env))
	end
	local ok, ns = pcall(NumberSequence.new, kps)
	return ok and ns or NumberSequence.new(1)
end

local function jdColSeq(t)
	if type(t) ~= "table" or #t == 0 then return ColorSequence.new(Color3.new(1, 1, 1)) end
	local kps = {}
	for _, pt in ipairs(t) do
		table.insert(kps, ColorSequenceKeypoint.new(math.clamp(pt[1] or 0, 0, 1), Color3.fromRGB(pt[2] or 255, pt[3] or 255, pt[4] or 255)))
	end
	local ok, cs = pcall(ColorSequence.new, kps)
	return ok and cs or ColorSequence.new(Color3.new(1, 1, 1))
end

local function jdEnum(enumType, name, fallback)
	if type(name) == "string" then
		local ok, val = pcall(function() return enumType[name] end)
		if ok and val ~= nil then return val end
	end
	return fallback
end

function JD_VFX.Build(nodes)
	if type(nodes) ~= "table" or #nodes == 0 then return nil end
	local created = {}
	local beamsOrTrails = {}

	for _, nd in ipairs(nodes) do
		local cls = nd.c
		local inst = nil

		if cls == "Part" or cls == "MeshPart" then
			inst = Instance.new("Part")
			inst.Name = nd.n
			if nd.sh then pcall(function() inst.Shape = jdEnum(Enum.PartType, nd.sh, Enum.PartType.Block) end) end
			if nd.sz then pcall(function() inst.Size = jdVec3(nd.sz) end) end
			if nd.cf then pcall(function() inst.CFrame = jdCFrame(nd.cf) end) end
			if nd.col then pcall(function() inst.Color = jdColor3(nd.col) end) end
			pcall(function() inst.Material = jdEnum(Enum.Material, nd.mat, Enum.Material.Plastic) end)
			inst.Transparency = nd.tr or 0
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Massless = true
			if cls == "MeshPart" and nd.mid then
				local sm = Instance.new("SpecialMesh")
				sm.MeshType = Enum.MeshType.FileMesh
				sm.MeshId = nd.mid
				if nd.tid then sm.TextureId = nd.tid end
				sm.Parent = inst
			end
		elseif cls == "Attachment" then
			inst = Instance.new("Attachment")
			inst.Name = nd.n
			if nd.cf then pcall(function() inst.CFrame = jdCFrame(nd.cf) end) end
		elseif cls == "Decal" or cls == "Texture" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			pcall(function() inst.Face = jdEnum(Enum.NormalId, nd.fc, Enum.NormalId.Front) end)
			if nd.tr then inst.Transparency = nd.tr end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
		elseif cls == "SpecialMesh" then
			inst = Instance.new("SpecialMesh")
			inst.Name = nd.n
			pcall(function() inst.MeshType = jdEnum(Enum.MeshType, nd.mt, Enum.MeshType.FileMesh) end)
			if nd.mid then pcall(function() inst.MeshId = nd.mid end) end
			if nd.tid then pcall(function() inst.TextureId = nd.tid end) end
			if nd.sc then pcall(function() inst.Scale = jdVec3(nd.sc) end) end
			if nd.off then pcall(function() inst.Offset = jdVec3(nd.off) end) end
		elseif cls == "ParticleEmitter" then
			inst = Instance.new("ParticleEmitter")
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.sz then pcall(function() inst.Size = jdNumSeq(nd.sz, false) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if nd.rt then pcall(function() inst.Rate = nd.rt end) end
			if nd.lt then pcall(function() inst.Lifetime = jdNumRange(nd.lt) end) end
			if nd.sp then pcall(function() inst.Speed = jdNumRange(nd.sp) end) end
			if nd.rs then pcall(function() inst.RotSpeed = jdNumRange(nd.rs) end) end
			if nd.ro then pcall(function() inst.Rotation = jdNumRange(nd.ro) end) end
			if nd.sa then pcall(function() inst.SpreadAngle = jdVec2(nd.sa) end) end
			if nd.ac then pcall(function() inst.Acceleration = jdVec3(nd.ac) end) end
			if nd.dg then pcall(function() inst.Drag = nd.dg end) end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			if nd.li ~= nil then pcall(function() inst.LightInfluence = nd.li end) end
			if nd.zo ~= nil then pcall(function() inst.ZOffset = nd.zo end) end
			pcall(function() inst.LockedToPart = (nd.lp == true) end)
			if nd.ori then pcall(function() inst.Orientation = jdEnum(Enum.ParticleOrientation, nd.ori, Enum.ParticleOrientation.FacingCamera) end) end
			if nd.ed then pcall(function() inst.EmissionDirection = jdEnum(Enum.NormalId, nd.ed, Enum.NormalId.Top) end) end
			if nd.sq then pcall(function() inst.Squash = jdNumSeq(nd.sq, true) end) end
			inst.Enabled = true
		elseif cls == "Beam" or cls == "Trail" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if cls == "Beam" then
				if nd.w0 then pcall(function() inst.Width0 = nd.w0 end) end
				if nd.w1 then pcall(function() inst.Width1 = nd.w1 end) end
			else
				if nd.lt then pcall(function() inst.Lifetime = nd.lt end) end
			end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			inst.Enabled = true
			table.insert(beamsOrTrails, { inst = inst, nd = nd })
		elseif cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.col then inst.Color = jdColor3(nd.col) end
			if nd.br then inst.Brightness = nd.br end
			if nd.rg then inst.Range = nd.rg end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Model" or cls == "Folder" then
			inst = Instance.new(cls)
			inst.Name = nd.n
		end

		if inst then
			created[nd.i] = inst
		end
	end

	for _, nd in ipairs(nodes) do
		local inst = created[nd.i]
		local par = nd.p and nd.p > 0 and created[nd.p] or nil
		if inst and par and inst ~= par then
			pcall(function() inst.Parent = par end)
		end
	end

	for _, entry in ipairs(beamsOrTrails) do
		local b, nd = entry.inst, entry.nd
		local a0 = nd.a0 and created[nd.a0]
		local a1 = nd.a1 and created[nd.a1]
		if a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment") then
			pcall(function()
				b.Attachment0 = a0
				b.Attachment1 = a1
			end)
		else
			b:Destroy()
		end
	end

	return created[1]
end

function JD_VFX.GetLiveTemplate(skinData, mergedCfg, kind)
	local field = (kind == "t") and "Trail" or "Shadow"
	if type(mergedCfg) == "table" then
		local insts = mergedCfg.Instances
		if type(insts) == "table" and typeof(insts[field]) == "Instance" then
			return insts[field]
		end
		if typeof(mergedCfg[field]) == "Instance" then
			return mergedCfg[field]
		end
	end
	if skinData and typeof(skinData.Folder) == "Instance" then
		local cfgMod = skinData.Folder:FindFirstChild("Config")
		local direct = (cfgMod and cfgMod:FindFirstChild(field)) or skinData.Folder:FindFirstChild(field)
		if direct then return direct end
	end
	local baseCfg = resolvePath(ReplicatedStorage, { "Assets", "Killers", "JohnDoe", "Config" })
	if baseCfg then
		local baseInst = baseCfg:FindFirstChild(field)
		if baseInst then return baseInst end
	end
	return nil
end

function JD_VFX.GetTemplate(skinData, kind, mergedCfg)
	if not skinData then return nil end
	local live = JD_VFX.GetLiveTemplate(skinData, mergedCfg, kind)
	if live then
		return live
	end

	local data = JD_VFX.Load()
	local idLow = skinData.IdLower or tostring(skinData.Id or ""):lower()
	local key = idLow .. ":" .. kind
	if JD_VFX.Templates[key] ~= nil then
		return JD_VFX.Templates[key] or nil
	end

	local skinEntry = data[idLow]
	local nodes = (skinEntry and skinEntry[kind]) or (data["base_johndoe"] and data["base_johndoe"][kind])
	if not nodes then
		JD_VFX.Templates[key] = false
		return nil
	end

	local built = JD_VFX.Build(nodes)
	JD_VFX.Templates[key] = built or false
	return built
end

function JD_VFX.Clear()
	for i = #JD_VFX.ActiveClones, 1, -1 do
		local entry = JD_VFX.ActiveClones[i]
		if entry.Conns then
			for _, c in ipairs(entry.Conns) do pcall(function() c:Disconnect() end) end
		end
		if entry.Clone and entry.Clone.Parent then
			pcall(function() entry.Clone:Destroy() end)
		end
		JD_VFX.ActiveClones[i] = nil
	end

	for inst, saved in pairs(JD_VFX.HiddenOriginals) do
		if inst and inst.Parent then
			pcall(function()
				if saved.kind == "part" then
					inst.LocalTransparencyModifier = 0
				elseif saved.kind == "decal" then
					inst.Transparency = saved.val
				elseif saved.kind == "vfx" then
					inst.Enabled = saved.val
				end
			end)
		end
		JD_VFX.HiddenOriginals[inst] = nil
	end
	table.clear(JD_VFX.Replaced)
end

function JD_VFX.Hook(character, skinData, mergedCfg)
	JD_VFX.Clear()
	if not skinData or canonicalCharName(skinData.CharName) ~= "johndoe" then return end

	local trailTpl = JD_VFX.GetTemplate(skinData, "t", mergedCfg)
	local shadowTpl = JD_VFX.GetTemplate(skinData, "s", mergedCfg)
	if not trailTpl and not shadowTpl then return end

	local wsPlayers = workspace:FindFirstChild("Players")

	local function classifyPart(inst)
		if not inst or not inst:IsA("BasePart") then return nil end
		if inst:GetAttribute("__SC_JD_VFX") then return nil end
		if State.LocalRig and inst:IsDescendantOf(State.LocalRig) then return nil end
		if wsPlayers and inst:IsDescendantOf(wsPlayers) then return nil end
		if inst.CanCollide then return nil end

		local nl = inst.Name:lower()
		if nl == "trail" then
			return "t"
		elseif nl == "shadow" then
			return "s"
		end
		if inst.Anchored and inst:GetAttribute("GameplayCritical") == true then
			if nl:find("trail", 1, true) then
				return "t"
			elseif nl:find("shadow", 1, true) or nl:find("puddle", 1, true) or nl:find("footprint", 1, true) then
				return "s"
			end
		end
		return nil
	end

	local function hideOrig(inst)
		if inst:IsA("BasePart") then
			if not JD_VFX.HiddenOriginals[inst] then
				JD_VFX.HiddenOriginals[inst] = { kind = "part" }
			end
			inst.LocalTransparencyModifier = 1
		elseif inst:IsA("Decal") or inst:IsA("Texture") then
			if not JD_VFX.HiddenOriginals[inst] then
				JD_VFX.HiddenOriginals[inst] = { kind = "decal", val = inst.Transparency }
			end
			inst.Transparency = 1
		elseif VFX_CLASSES[inst.ClassName] then
			if not JD_VFX.HiddenOriginals[inst] then
				JD_VFX.HiddenOriginals[inst] = { kind = "vfx", val = inst.Enabled }
			end
			inst.Enabled = false
		end
	end

	local function prepareClone(clone, origPart)
		clone:SetAttribute("__SC_JD_VFX", true)
		if clone:IsA("BasePart") then
			clone.Anchored = true
			clone.CanCollide = false
			clone.CanQuery = false
			clone.CanTouch = false
			clone.CFrame = origPart.CFrame
		end

		local allEmitters = {}
		local attEmitters = {}
		local anyEnabled = false
		local anyAttEnabled = false
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d:SetAttribute("__SC_JD_VFX", true)
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("ParticleEmitter") then
				table.insert(allEmitters, d)
				local inAtt = d.Parent and d.Parent:IsA("Attachment")
				if inAtt then
					table.insert(attEmitters, d)
				end
				if d.Enabled and d.Rate > 0 then
					anyEnabled = true
					if inAtt then
						anyAttEnabled = true
					end
				end
			end
		end

		if #attEmitters > 0 and not anyAttEnabled then
			for _, pe in ipairs(attEmitters) do
				if pe.Rate > 0 then
					pe.Enabled = true
					anyEnabled = true
				end
			end
		end

		if not anyEnabled then
			for _, pe in ipairs(allEmitters) do
				if pe.Rate > 0 then
					pe.Enabled = true
				end
			end
		end
	end

	local function replaceOrig(origPart, kind)
		if JD_VFX.Replaced[origPart] then return end
		local tpl = (kind == "t") and trailTpl or shadowTpl
		if not tpl then return end
		JD_VFX.Replaced[origPart] = true

		hideOrig(origPart)
		for _, d in ipairs(origPart:GetDescendants()) do
			hideOrig(d)
		end

		local okC, clone = pcall(function() return tpl:Clone() end)
		if not okC or not clone then return end

		prepareClone(clone, origPart)
		clone.Parent = workspace.CurrentCamera or workspace

		local conns = {}
		table.insert(conns, origPart.DescendantAdded:Connect(hideOrig))
		table.insert(conns, origPart:GetPropertyChangedSignal("CFrame"):Connect(function()
			if clone and clone.Parent and origPart and origPart.Parent then
				clone.CFrame = origPart.CFrame
			end
		end))
		table.insert(conns, origPart.AncestryChanged:Connect(function(_, newParent)
			if not newParent then
				for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
				if clone and clone.Parent then
					pcall(function() clone:Destroy() end)
				end
			end
		end))

		table.insert(JD_VFX.ActiveClones, { Clone = clone, Conns = conns })
	end

	local function inspect(inst)
		if not inst:IsA("BasePart") then return end
		if inst == workspace.Terrain or (wsPlayers and inst:IsDescendantOf(wsPlayers)) then return end
		local kind = classifyPart(inst)
		if kind then
			replaceOrig(inst, kind)
		end
	end

	table.insert(State.ActiveConnections, workspace.DescendantAdded:Connect(inspect))
	task.spawn(function()
		local list = workspace:GetDescendants()
		for i = 1, #list do
			if not character.Parent then return end
			inspect(list[i])
			if i % 800 == 0 then task.wait() end
		end
	end)
end

local AZURE_GOLEM = {
	Active = false,
	ActiveClones = {},
	HiddenOriginals = setmetatable({}, { __mode = "k" }),
	Replaced = setmetatable({}, { __mode = "k" }),
}

function AZURE_GOLEM.GetLiveTemplate(skinData, mergedCfg, kind)
	local field = (kind == "statue") and "GolemStatue" or "Golem"
	if type(mergedCfg) == "table" then
		local insts = mergedCfg.Instances
		if type(insts) == "table" and typeof(insts[field]) == "Instance" then
			return insts[field]
		end
		if typeof(mergedCfg[field]) == "Instance" then
			return mergedCfg[field]
		end
	end
	if skinData and typeof(skinData.Folder) == "Instance" then
		local cfgMod = skinData.Folder:FindFirstChild("Config")
		local direct = (cfgMod and cfgMod:FindFirstChild(field)) or skinData.Folder:FindFirstChild(field)
		if direct then return direct end
	end
	return nil
end

function AZURE_GOLEM.ShouldHideLocalRig(character, realHRP)
	if not AZURE_GOLEM.Active or not realHRP or not realHRP.Parent then return false end
	for i = #AZURE_GOLEM.ActiveClones, 1, -1 do
		local entry = AZURE_GOLEM.ActiveClones[i]
		if entry.Kind == "golem" and not entry.Hidden and entry.OrigInst and entry.OrigInst.Parent and entry.Clone and entry.Clone.Parent then
			if character and entry.OrigInst:IsDescendantOf(character) then
				return true
			end
			local refPart = entry.CloneRoot or entry.OrigRoot
			if refPart and refPart.Parent then
				local okD, dist = pcall(function() return (refPart.Position - realHRP.Position).Magnitude end)
				if okD and dist <= 5.5 then
					return true
				end
			end
		end
	end
	return false
end

function AZURE_GOLEM.Clear()
	AZURE_GOLEM.Active = false
	for i = #AZURE_GOLEM.ActiveClones, 1, -1 do
		local entry = AZURE_GOLEM.ActiveClones[i]
		if entry.Conns then
			for _, c in ipairs(entry.Conns) do pcall(function() c:Disconnect() end) end
		end
		if entry.Tracks then
			for _, tr in pairs(entry.Tracks) do pcall(function() tr:Stop(0) end) end
		end
		if entry.Clone and entry.Clone.Parent then
			pcall(function() entry.Clone:Destroy() end)
		end
		AZURE_GOLEM.ActiveClones[i] = nil
	end

	for inst, saved in pairs(AZURE_GOLEM.HiddenOriginals) do
		if inst and inst.Parent then
			pcall(function()
				if saved.kind == "part" then
					inst.LocalTransparencyModifier = 0
				elseif saved.kind == "decal" then
					inst.Transparency = saved.val
				elseif saved.kind == "gui" or saved.kind == "vfx" then
					inst.Enabled = saved.val
				end
			end)
		end
		AZURE_GOLEM.HiddenOriginals[inst] = nil
	end
	table.clear(AZURE_GOLEM.Replaced)
end

function AZURE_GOLEM.Hook(character, skinData, origMergedCfg, mergedCfg, animIdMap)
	AZURE_GOLEM.Clear()
	if not skinData or canonicalCharName(skinData.CharName) ~= "azure" then return end

	local golemTpl = AZURE_GOLEM.GetLiveTemplate(skinData, mergedCfg, "golem")
	local statueTpl = AZURE_GOLEM.GetLiveTemplate(skinData, mergedCfg, "statue")
	if not golemTpl and not statueTpl then return end

	local baseGolemTpl = AZURE_GOLEM.GetLiveTemplate(nil, origMergedCfg, "golem")
	local baseStatueTpl = AZURE_GOLEM.GetLiveTemplate(nil, origMergedCfg, "statue")
	if golemTpl == baseGolemTpl and statueTpl == baseStatueTpl then
		return
	end

	AZURE_GOLEM.Active = true
	local wsPlayers = workspace:FindFirstChild("Players")

	local golemAnimByKey = {}
	local golemOrigIdToKey = {}
	local golemCustomMap = {}
	local golemPreload = {}
	do
		local newAnims = type(mergedCfg) == "table" and type(mergedCfg.Animations) == "table" and mergedCfg.Animations or nil
		local origAnims = type(origMergedCfg) == "table" and type(origMergedCfg.Animations) == "table" and origMergedCfg.Animations or nil
		local newFlat = newAnims and flattenAssetTable(newAnims, "") or {}
		local origFlat = origAnims and flattenAssetTable(origAnims, "") or {}

		for k, id in pairs(newFlat) do
			local kl = tostring(k):lower()
			if kl:find("golem", 1, true) and not kl:find("victory", 1, true) and not kl:find("intro", 1, true) then
				golemAnimByKey[kl] = id
				local a = Instance.new("Animation")
				a.AnimationId = id
				table.insert(golemPreload, a)
			end
		end
		for k, origId in pairs(origFlat) do
			local kl = tostring(k):lower()
			if kl:find("golem", 1, true) and not kl:find("victory", 1, true) and not kl:find("intro", 1, true) then
				golemOrigIdToKey[origId] = kl
				if golemAnimByKey[kl] then
					golemCustomMap[origId] = golemAnimByKey[kl]
				end
			end
		end
		if #golemPreload > 0 then
			task.spawn(function()
				pcall(function() ContentProvider:PreloadAsync(golemPreload) end)
				for _, a in ipairs(golemPreload) do pcall(function() a:Destroy() end) end
			end)
		end
	end

	local skinGolemIdleId = golemAnimByKey["golemidle"]
	local skinGolemWalkId = golemAnimByKey["golemwalk"]
	local skinGolemRunId = golemAnimByKey["golemrun"] or skinGolemWalkId

	local baseCubeOffset = CFrame.new(0, -2.4486, -3.3702)
	if baseGolemTpl and baseGolemTpl:IsA("Model") then
		local bHrp = baseGolemTpl:FindFirstChild("HumanoidRootPart")
		local bCube = baseGolemTpl:FindFirstChild("Cube.001")
		if bHrp and bHrp:IsA("BasePart") and bCube and bCube:IsA("BasePart") then
			local okRel, rel = pcall(function() return bCube.CFrame:ToObjectSpace(bHrp.CFrame) end)
			if okRel and typeof(rel) == "CFrame" then
				baseCubeOffset = rel
			end
		end
	end

	local function isOtherPlayerModel(inst)
		if not wsPlayers or not inst:IsDescendantOf(wsPlayers) then return false end
		if inst == character or inst:IsDescendantOf(character) then return false end
		local killers = wsPlayers:FindFirstChild("Killers")
		local survivors = wsPlayers:FindFirstChild("Survivors")
		if survivors and inst:IsDescendantOf(survivors) then return true end
		if killers and inst:IsDescendantOf(killers) then
			if inst.Parent == killers then
				local nl = inst.Name:lower()
				if inst == LocalPlayer.Character or inst:GetAttribute("Username") == LocalPlayer.Name
					or nl == "misterbeast" or nl:find("golem", 1, true) then
					return false
				end
			end
			local cur = inst
			while cur and cur.Parent ~= killers do cur = cur.Parent end
			if cur and cur ~= character and cur ~= LocalPlayer.Character and cur:GetAttribute("Username") ~= LocalPlayer.Name then
				local cnl = cur.Name:lower()
				if cnl ~= "misterbeast" and not cnl:find("golem", 1, true) then
					return true
				end
			end
		end
		return false
	end

	local function looksLikeGolemRig(inst)
		if not inst:IsA("Model") or inst == character then return false end
		local cube = inst:FindFirstChild("Cube.001")
		if cube and cube:IsA("MeshPart") then
			if cube:FindFirstChild("DEF_FlowerHead", true) or cube:FindFirstChild("TreeSmartBones", true) or cube:FindFirstChild("DEF_Spine", true) then
				return true
			end
		end
		return false
	end

	local function classifyGolem(inst)
		if not inst or not inst.Parent then return nil end
		if inst:GetAttribute("__SC_AZURE_GOLEM") then return nil end
		if State.LocalRig and (inst == State.LocalRig or inst:IsDescendantOf(State.LocalRig)) then return nil end
		if isOtherPlayerModel(inst) then return nil end
		if not (inst:IsA("Model") or inst:IsA("BasePart")) then return nil end

		local nl = inst.Name:lower()
		if nl == "golemstatue" or nl == "statuegolem" or (nl:find("golem", 1, true) and nl:find("statue", 1, true)) then
			if (statueTpl and statueTpl ~= baseStatueTpl) or (golemTpl and golemTpl ~= baseGolemTpl) then
				return "statue"
			end
			return nil
		end
		if inst:IsA("Model") and (nl == "misterbeast" or nl == "golem" or nl:find("golem", 1, true) or looksLikeGolemRig(inst)) then
			if golemTpl and golemTpl ~= baseGolemTpl then return "golem" end
		end
		return nil
	end

	local function hideOrig(inst, conns)
		if inst:IsA("BasePart") then
			if not AZURE_GOLEM.HiddenOriginals[inst] then
				AZURE_GOLEM.HiddenOriginals[inst] = { kind = "part" }
				if conns then
					table.insert(conns, inst:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
						if inst and inst.Parent and AZURE_GOLEM.HiddenOriginals[inst] and inst.LocalTransparencyModifier ~= 1 then
							inst.LocalTransparencyModifier = 1
						end
					end))
				end
			end
			inst.LocalTransparencyModifier = 1
		elseif inst:IsA("Decal") or inst:IsA("Texture") then
			if not AZURE_GOLEM.HiddenOriginals[inst] then
				AZURE_GOLEM.HiddenOriginals[inst] = { kind = "decal", val = inst.Transparency }
			end
			inst.Transparency = 1
		elseif inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") then
			if not AZURE_GOLEM.HiddenOriginals[inst] then
				AZURE_GOLEM.HiddenOriginals[inst] = { kind = "gui", val = inst.Enabled }
			end
			inst.Enabled = false
		elseif VFX_CLASSES[inst.ClassName] then
			if not AZURE_GOLEM.HiddenOriginals[inst] then
				AZURE_GOLEM.HiddenOriginals[inst] = { kind = "vfx", val = inst.Enabled }
			end
			inst.Enabled = false
		end
	end

	local function getGolemRoot(obj)
		if obj:IsA("BasePart") then
			return obj, (obj.Name == "HumanoidRootPart")
		end
		if obj:IsA("Model") then
			local hrp = obj:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				return hrp, true
			end
			local pp = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
			if pp then
				return pp, (pp.Name == "HumanoidRootPart")
			end
		end
		return nil, false
	end

	local function computeAlignedCFrame(origRoot, origIsHRP, cloneIsHRP)
		if not origRoot then return nil end
		if cloneIsHRP and not origIsHRP then
			return origRoot.CFrame * baseCubeOffset
		elseif (not cloneIsHRP) and origIsHRP then
			return origRoot.CFrame * baseCubeOffset:Inverse()
		end
		return origRoot.CFrame
	end

	local function resolveOrigAnimator(origInst)
		local oHost = origInst:FindFirstChildOfClass("Humanoid") or origInst:FindFirstChildOfClass("AnimationController")
		local anim = (oHost and oHost:FindFirstChildOfClass("Animator")) or origInst:FindFirstChildWhichIsA("Animator", true)
		if anim then return anim end
		if origInst:IsDescendantOf(character) then
			local cHum = character:FindFirstChildOfClass("Humanoid")
			return cHum and cHum:FindFirstChildOfClass("Animator") or nil
		end
		return nil
	end

	local GOLEM_STONE_CMAP = "rbxassetid://16055209903"

	local function applyGolemPetrifyStyle(rootObj, saveMap)
		local function petrifyNode(node)
			if node:IsA("SurfaceAppearance") then
				if saveMap and not saveMap[node] then
					saveMap[node] = { kind = "sa", cmap = node.ColorMap }
				end
				pcall(function() node.ColorMap = GOLEM_STONE_CMAP end)
			elseif node:IsA("BasePart") then
				local hasSA = node:FindFirstChildOfClass("SurfaceAppearance") ~= nil
				if not hasSA then
					if saveMap and not saveMap[node] then
						saveMap[node] = {
							kind = "part",
							mat = node.Material,
							col = node.Color,
							tid = node:IsA("MeshPart") and node.TextureID or nil,
						}
					end
					pcall(function()
						node.Material = Enum.Material.Slate
						node.Color = Color3.fromRGB(128, 128, 128)
						if node:IsA("MeshPart") and node.TextureID ~= "" then
							node.TextureID = ""
						end
					end)
				end
			elseif node:IsA("SpecialMesh") then
				if saveMap and not saveMap[node] then
					saveMap[node] = { kind = "sm", tid = node.TextureId }
				end
				pcall(function() node.TextureId = "" end)
			elseif VFX_CLASSES[node.ClassName] or node:IsA("BillboardGui") or node:IsA("SurfaceGui") then
				if saveMap and not saveMap[node] then
					saveMap[node] = { kind = "en", val = node.Enabled }
				end
				pcall(function() node.Enabled = false end)
			end
		end
		petrifyNode(rootObj)
		for _, d in ipairs(rootObj:GetDescendants()) do
			petrifyNode(d)
		end
	end

	local function restoreGolemPetrifyStyle(saveMap)
		if not saveMap then return end
		for node, saved in pairs(saveMap) do
			if node and node.Parent then
				pcall(function()
					if saved.kind == "sa" then
						node.ColorMap = saved.cmap
					elseif saved.kind == "part" then
						node.Material = saved.mat
						node.Color = saved.col
						if saved.tid ~= nil and node:IsA("MeshPart") then
							node.TextureID = saved.tid
						end
					elseif saved.kind == "sm" then
						node.TextureId = saved.tid
					elseif saved.kind == "en" then
						node.Enabled = saved.val
					end
				end)
			end
			saveMap[node] = nil
		end
	end

	local function isOrigGolemPetrified(origInst, origRoot)
		if origInst:GetAttribute("Petrified") == true or origInst:GetAttribute("Statue") == true or origInst:GetAttribute("IsStatue") == true then
			return true
		end
		for _, d in ipairs(origInst:GetDescendants()) do
			if d:IsA("SurfaceAppearance") and tostring(d.ColorMap):find("16055209903", 1, true) then
				return true
			elseif d:IsA("BasePart") and d ~= origRoot and (d.Material == Enum.Material.Slate or d.Material == Enum.Material.Rock) then
				return true
			end
		end
		return false
	end

	local function replaceGolem(origInst, kind)
		if AZURE_GOLEM.Replaced[origInst] then return end
		local useSynthStatue = false
		local tpl = nil
		if kind == "statue" then
			if statueTpl and statueTpl ~= baseStatueTpl then
				tpl = statueTpl
			elseif golemTpl and golemTpl ~= baseGolemTpl then
				tpl = golemTpl
				useSynthStatue = true
			end
		else
			tpl = golemTpl
		end
		if not tpl then return end
		AZURE_GOLEM.Replaced[origInst] = true

		local conns = {}
		local tracks = {}

		hideOrig(origInst, conns)
		for _, d in ipairs(origInst:GetDescendants()) do
			hideOrig(d, conns)
		end

		local okC, clone = pcall(function() return tpl:Clone() end)
		if not okC or not clone then return end

		clone:SetAttribute("__SC_AZURE_GOLEM", true)
		local cloneRoot, cloneIsHRP = getGolemRoot(clone)
		if not cloneRoot then
			clone:Destroy()
			return
		end
		if clone:IsA("Model") then
			clone.PrimaryPart = cloneRoot
		end

		local cloneParts = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d:SetAttribute("__SC_AZURE_GOLEM", true)
				d.Anchored = (d == cloneRoot)
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				if d ~= cloneRoot then
					d.Massless = true
					table.insert(cloneParts, d)
				end
			end
		end
		if clone:IsA("BasePart") then
			clone.Anchored = true
			clone.CanCollide = false
			clone.CanQuery = false
			clone.CanTouch = false
			table.insert(cloneParts, clone)
		end

		local origRoot, origIsHRP = getGolemRoot(origInst)
		local initCF = computeAlignedCFrame(origRoot, origIsHRP, cloneIsHRP)
		if initCF then
			if clone:IsA("Model") then
				clone:PivotTo(initCF)
			else
				clone.CFrame = initCF
			end
		end
		if useSynthStatue then
			applyGolemPetrifyStyle(clone, nil)
		end
		clone.Parent = workspace.CurrentCamera or workspace

		table.insert(conns, origInst.DescendantAdded:Connect(function(d)
			hideOrig(d, conns)
		end))

		local cloneAnimator = nil
		local origAnimator = nil
		local origAnimConn = nil
		local idleTrack = nil
		if kind == "golem" and clone:IsA("Model") then
			local host = clone:FindFirstChildOfClass("Humanoid") or clone:FindFirstChildOfClass("AnimationController")
			if not host then
				host = Instance.new("AnimationController")
				host.Parent = clone
			end
			cloneAnimator = host:FindFirstChildOfClass("Animator")
			if not cloneAnimator then
				cloneAnimator = Instance.new("Animator")
				cloneAnimator.Parent = host
			end
			if skinGolemIdleId then
				local idleObj = Instance.new("Animation")
				idleObj.AnimationId = skinGolemIdleId
				local okI, trI = pcall(function() return cloneAnimator:LoadAnimation(idleObj) end)
				if okI and trI then
					trI.Priority = Enum.AnimationPriority.Idle
					trI.Looped = true
					trI:Play(0, 1, 1)
					idleTrack = trI
					table.insert(tracks, trI)
				end
			end
		end

		local animObjCache = {}
		local activeMap = {}
		local function resolveGolemTargetAnim(rTrack)
			local rawId = rTrack.Animation and normalizeAssetId(rTrack.Animation.AnimationId)
			if not rawId then return nil, "" end
			local origKey = golemOrigIdToKey[rawId] or tostring(rTrack.Animation.Name or ""):lower()
			local targetId = golemCustomMap[rawId] or (animIdMap and animIdMap[rawId])
			if not targetId then
				if origKey:find("idle", 1, true) and skinGolemIdleId then
					targetId = skinGolemIdleId
				elseif origKey:find("run", 1, true) and skinGolemRunId then
					targetId = skinGolemRunId
				elseif origKey:find("walk", 1, true) and skinGolemWalkId then
					targetId = skinGolemWalkId
				elseif origKey:find("slash", 1, true) and golemAnimByKey["golemslash"] then
					targetId = golemAnimByKey["golemslash"]
				elseif origKey:find("spawn", 1, true) and golemAnimByKey["golemspawn"] then
					targetId = golemAnimByKey["golemspawn"]
				elseif origKey:find("fissure", 1, true) and golemAnimByKey["golemfissure"] then
					targetId = golemAnimByKey["golemfissure"]
				elseif origKey:find("shockwave", 1, true) and golemAnimByKey["golemshockwave"] then
					targetId = golemAnimByKey["golemshockwave"]
				else
					targetId = rawId
				end
			end
			return targetId, origKey
		end

		local function syncGolemTrack(rTrack)
			if not cloneAnimator or not rTrack or not rTrack.Animation then return end
			if activeMap[rTrack] then return end
			local targetId, origKey = resolveGolemTargetAnim(rTrack)
			if not targetId then return end
			if idleTrack and targetId == skinGolemIdleId then
				return
			end
			local aObj = animObjCache[targetId]
			if not aObj then
				aObj = Instance.new("Animation")
				aObj.AnimationId = targetId
				animObjCache[targetId] = aObj
			end
			local okL, lTrack = pcall(function() return cloneAnimator:LoadAnimation(aObj) end)
			if okL and lTrack then
				local isMove = origKey:find("walk", 1, true) ~= nil or origKey:find("run", 1, true) ~= nil
				local isIdle = origKey:find("idle", 1, true) ~= nil
				local prio = rTrack.Priority
				if isMove and (prio == Enum.AnimationPriority.Core or prio == Enum.AnimationPriority.Idle) then
					prio = Enum.AnimationPriority.Movement
				elseif isIdle and prio == Enum.AnimationPriority.Core then
					prio = Enum.AnimationPriority.Idle
				end
				lTrack.Priority = prio
				lTrack.Looped = rTrack.Looped or isMove or isIdle
				lTrack:Play(0.08, math.max(rTrack.WeightCurrent, 0.01), rTrack.Speed)
				if rTrack.TimePosition > 0 then
					pcall(function() lTrack.TimePosition = rTrack.TimePosition end)
				end
				activeMap[rTrack] = { Track = lTrack, IsMove = isMove, IsIdle = isIdle }
				table.insert(tracks, lTrack)
			end
		end

		local function ensureOrigAnimator()
			if origAnimator and origAnimator.Parent then return origAnimator end
			origAnimator = resolveOrigAnimator(origInst)
			if origAnimator then
				for _, tr in ipairs(origAnimator:GetPlayingAnimationTracks()) do
					syncGolemTrack(tr)
				end
				if origAnimConn then pcall(function() origAnimConn:Disconnect() end) end
				origAnimConn = origAnimator.AnimationPlayed:Connect(syncGolemTrack)
				table.insert(conns, origAnimConn)
			end
			return origAnimator
		end

		if kind == "golem" then
			ensureOrigAnimator()
		end

		local activeEntry = {
			Kind = kind,
			OrigInst = origInst,
			OrigRoot = origRoot,
			Clone = clone,
			CloneRoot = cloneRoot,
			Hidden = false,
			Conns = conns,
			Tracks = tracks,
		}

		local lastHiddenState = nil
		local isLivePetrified = false
		local livePetrifySaved = {}
		table.insert(conns, RunService.RenderStepped:Connect(function()
			if not origInst or not origInst.Parent or not clone or not clone.Parent then return end
			if not origRoot or not origRoot.Parent or not origIsHRP then
				local newRoot, newIsHRP = getGolemRoot(origInst)
				if newRoot then
					origRoot = newRoot
					origIsHRP = newIsHRP
					activeEntry.OrigRoot = newRoot
				end
			end
			if origRoot and origRoot.Parent then
				local cf = computeAlignedCFrame(origRoot, origIsHRP, cloneIsHRP)
				if cf then
					if clone:IsA("Model") then
						cloneRoot.CFrame = cf
					else
						clone.CFrame = cf
					end
				end
			end

			local anyOrigVis = false
			local checkedAny = false
			for _, d in ipairs(origInst:GetDescendants()) do
				if d:IsA("BasePart") and d ~= origRoot then
					checkedAny = true
					if d.Transparency < 0.95 then
						anyOrigVis = true
						break
					end
				end
			end
			if not checkedAny and origInst:IsA("BasePart") then
				anyOrigVis = origInst.Transparency < 0.95
			end
			local wantHide = checkedAny and not anyOrigVis
			activeEntry.Hidden = wantHide
			if wantHide ~= lastHiddenState then
				lastHiddenState = wantHide
				local mod = wantHide and 1 or 0
				for _, cp in ipairs(cloneParts) do
					if cp and cp.Parent then
						cp.LocalTransparencyModifier = mod
					end
				end
			end

			if kind == "golem" then
				local petNow = isOrigGolemPetrified(origInst, origRoot)
				if petNow ~= isLivePetrified then
					isLivePetrified = petNow
					if petNow then
						applyGolemPetrifyStyle(clone, livePetrifySaved)
						if idleTrack and idleTrack.IsPlaying then pcall(idleTrack.AdjustSpeed, idleTrack, 0) end
						for _, info in pairs(activeMap) do
							if info.Track and info.Track.IsPlaying then pcall(info.Track.AdjustSpeed, info.Track, 0) end
						end
					else
						restoreGolemPetrifyStyle(livePetrifySaved)
						if idleTrack and idleTrack.IsPlaying then pcall(idleTrack.AdjustSpeed, idleTrack, 1) end
					end
				end
			end

			if kind == "golem" and not isLivePetrified and cloneAnimator and cloneAnimator.Parent then
				if idleTrack and not idleTrack.IsPlaying then
					pcall(idleTrack.Play, idleTrack, 0.1, 1, 1)
				end
				local oAnim = ensureOrigAnimator()
				if oAnim and oAnim.Parent then
					for _, tr in ipairs(oAnim:GetPlayingAnimationTracks()) do
						if not activeMap[tr] then
							syncGolemTrack(tr)
						end
					end
					for rTrack, info in pairs(activeMap) do
						local lTrack = info.Track
						if not rTrack or not rTrack.IsPlaying then
							if lTrack and lTrack.IsPlaying then pcall(lTrack.Stop, lTrack, 0.12) end
							activeMap[rTrack] = nil
						else
							if not lTrack.IsPlaying and (rTrack.Looped or info.IsMove or info.IsIdle) then
								pcall(lTrack.Play, lTrack, 0.08, math.max(rTrack.WeightCurrent, 0.01), rTrack.Speed)
							end
							if math.abs(lTrack.Speed - rTrack.Speed) > 0.02 then
								pcall(lTrack.AdjustSpeed, lTrack, rTrack.Speed)
							end
							local w = math.max(rTrack.WeightCurrent, 0.01)
							if math.abs(lTrack.WeightCurrent - w) > 0.02 then
								pcall(lTrack.AdjustWeight, lTrack, w, 0)
							end
						end
					end
				end
			end
		end))

		table.insert(conns, origInst.AncestryChanged:Connect(function(_, newParent)
			if not newParent then
				for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
				for _, tr in pairs(tracks) do pcall(function() tr:Stop(0) end) end
				if clone and clone.Parent then
					pcall(function() clone:Destroy() end)
				end
			end
		end))

		table.insert(AZURE_GOLEM.ActiveClones, activeEntry)
	end

	local function inspect(inst)
		if inst == workspace.Terrain then return end
		local kind = classifyGolem(inst)
		if kind then
			replaceGolem(inst, kind)
		end
	end

	table.insert(State.ActiveConnections, workspace.DescendantAdded:Connect(inspect))
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(inspect))
	task.spawn(function()
		local list = workspace:GetDescendants()
		for i = 1, #list do
			if not character.Parent then return end
			inspect(list[i])
			if i % 800 == 0 then task.wait() end
		end
	end)
end


local CUSTOM_AUDIO = {
	Folder = CONFIG.Folder .. "/audio",
	VoiceFolder = CONFIG.Folder .. "/audio/jx1dx1",
	SFXFolder = CONFIG.Folder .. "/audio/jx1dx1_sfx",
	Cache = {},
	VoiceCache = {},
	SFXCache = {},
	ActiveSFX = {},
	Entries = {
		["@jx1dx1noli"] = {
			File = "jx1dx1_chase.mp3",
			Url = "https://raw.githubusercontent.com/lzzsnzl/Chase-themes/main/jx1dx1-noli-chase-theme-forsaken-ost-roblox-128-ytshorts.savetube.me%20(mp3cut.net).mp3",
			Volume = 0.85,
		},
		["@champion1x1x1x1"] = {
			File = "champion_chase.mp3",
			Url = "https://raw.githubusercontent.com/lzzsnzl/Chase-themes/main/champion.mp3",
			Volume = 0.85,
		},
		["@yeslonoli"] = {
			File = "yeslo_chase.wav",
			Url = "https://github.com/lzzsnzl/Chase-themes/raw/refs/heads/main/yeslo%20chase%20theme.wav",
			Volume = 0.85,
		},
		["@oldmafioso"] = {
			File = "MChaseTheme.mp3",
			Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MChaseTheme.mp3",
			Volume = 0.85,
		},
	},
	VoiceEntries = {
		["@jx1dx1noli"] = {
			Idle = {
				{ File = "jx1_idle_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_idle_1.mp3", Volume = 1.35 },
				{ File = "jx1_idle_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_idle_2.mp3", Volume = 1.35 },
			},
			VoidRushStart = {
				{ File = "jx1_voidrush_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_voidrush_1.mp3", Volume = 1.40 },
				{ File = "jx1_voidrush_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_voidrush_2.mp3", Volume = 1.40 },
				{ File = "jx1_voidrush_3.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_voidrush_3.wav", Volume = 1.40 },
			},
			Slam = {
				{ File = "jx1_slam_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_slam_1.mp3", Volume = 1.45 },
				{ File = "jx1_slam_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_slam_2.mp3", Volume = 1.45 },
			},
			VoidRushMissCrashed = {
				{ File = "jx1_crash_1.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_crash_1.wav", Volume = 1.40 },
			},
			Nova = {
				{ File = "jx1_nova_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_nova_1.mp3", Volume = 1.40 },
				{ File = "jx1_nova_2.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_nova_2.wav", Volume = 1.40 },
				{ File = "jx1_nova_3.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_nova_3.mp3", Volume = 1.40 },
			},
			ObservantOn = {
				{ File = "jx1_observant_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_observant_1.mp3", Volume = 1.40 },
				{ File = "jx1_observant_2.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_observant_2.wav", Volume = 1.40 },
			},
			Teleport = {
				{ File = "jx1_teleport_1.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_teleport_1.wav", Volume = 1.45 },
				{ File = "jx1_teleport_2.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_teleport_2.wav", Volume = 1.45 },
			},
			Stunned = {
				{ File = "jx1_stun_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_stun_1.mp3", Volume = 1.45 },
				{ File = "jx1_stun_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_stun_2.mp3", Volume = 1.45 },
				{ File = "jx1_stun_3.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_stun_3.wav", Volume = 1.45 },
				{ File = "jx1_stun_4.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_stun_4.wav", Volume = 1.45 },
			},
			Kill = {
				{ File = "jx1_kill_1.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_1.wav", Volume = 1.50 },
				{ File = "jx1_kill_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_2.mp3", Volume = 1.50 },
				{ File = "jx1_kill_3.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_3.mp3", Volume = 1.50 },
				{ File = "jx1_kill_4.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_4.wav", Volume = 1.50 },
				{ File = "jx1_kill_5.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_5.wav", Volume = 1.50 },
				{ File = "jx1_kill_6.wav", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_kill_6.wav", Volume = 1.50 },
			},
			LastSurvivor = {
				{ File = "jx1_lms_1.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_lms_1.mp3", Volume = 1.50 },
				{ File = "jx1_lms_2.mp3", Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/jx1_lms_2.mp3", Volume = 1.50 },
			},
		},
		["@mxguest"] = {
			Died = {
				{ File = "G1337skin_mx_death.ogg", Url = "https://github.com/lzzsnzl/Chase-theme-and-lms/raw/refs/heads/main/G1337skin_mx_death.ogg", Volume = 1.40 },
			},
		},
		["@oldmafioso"] = {
			Kill = {
				{ File = "MHP.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MHP.mp3", Volume = 1.45 },
				{ File = "MRQ.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MRQ.mp3", Volume = 1.45 },
				{ File = "MShort.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MShort.mp3", Volume = 1.45 },
				{ File = "MSURQ.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MSURQ.mp3", Volume = 1.45 },
			},
			PizzaDelivery = {
				{ File = "MHWG.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MHWG.mp3", Volume = 1.40 },
				{ File = "MPizza.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MPizza.mp3", Volume = 1.40 },
				{ File = "MSH.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MSH.mp3", Volume = 1.40 },
			},
			WalkspeedOverrideHit = {
				{ File = "MKT.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MKT.mp3", Volume = 1.45 },
			},
			WalkspeedOverrideMiss = {
				{ File = "MND.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MND.mp3", Volume = 1.40 },
			},
			Stunned = {
				{ File = "MNP.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MNP.mp3", Volume = 1.45 },
			},
			CorruptNature = {
				{ File = "MYM.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MYM.mp3", Volume = 1.40 },
			},
		},
	},
}

local function isValidAudioBinary(data)
	if type(data) ~= "string" or #data < 1024 then return false end
	local head = data:sub(1, 32):gsub("^%s+", "")
	local c1 = head:sub(1, 1)
	if c1 == "<" or c1 == "{" or head:sub(1, 4) == "404:" or head:lower():find("not found", 1, true) then
		return false
	end
	return true
end

local function customAudioFetchRaw(url, fileName)
	if DATA_CACHE.Offline then return nil end
	local ok, body = pcall(function() return game:HttpGet(url) end)
	if ok and isValidAudioBinary(body, fileName) then
		return body
	end
	local req = (type(request) == "function" and request)
		or (type(http_request) == "function" and http_request)
		or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
		or (type(http) == "table" and type(http.request) == "function" and http.request)
	if req then
		local okR, res = pcall(req, { Url = url, Method = "GET" })
		if okR and type(res) == "table" and isValidAudioBinary(res.Body, fileName) then
			return res.Body
		end
	end
	return nil
end

local function customAudioHttpGet(url, fileName)
	local rawUrl = url:gsub("^https://github%.com/([^/]+/[^/]+)/raw/refs/heads/", "https://raw.githubusercontent.com/%1/")
	local data = customAudioFetchRaw(rawUrl, fileName)
	if data then return data end
	if rawUrl ~= url then
		return customAudioFetchRaw(url, fileName)
	end
	return nil
end

CUSTOM_AUDIO.YourselfChaseEntry = {
	File = "yourself_chase.wav",
	Url = "https://raw.githubusercontent.com/lzzsnzl/Chase-theme-and-lms/main/Chase%20theme%20yourself.wav",
	Volume = 0.85,
}

CUSTOM_AUDIO.GoldenLMSEntry = {
	File = "golden_skin_lms.wav",
	Url = "https://raw.githubusercontent.com/lzzsnzl/Chase-theme-and-lms/main/Golden%20skin%20lms.wav",
	Volume = 0.85,
}

function CUSTOM_AUDIO.IsYourselfKillerSkin(skinData)
	if type(skinData) ~= "table" or skinData.Category ~= "Killers" then return false end
	local idLow = skinData.IdLower or tostring(skinData.Id or ""):lower()
	local nameLow = skinData.NameLower or tostring(skinData.Name or ""):lower()
	for _, tok in ipairs({ "yourself", "trueplayer", "playeravatar", "customavatar" }) do
		if idLow:find(tok, 1, true) or nameLow:find(tok, 1, true) then
			return true
		end
	end
	local cfg = skinData.Config
	if type(cfg) == "table" then
		if cfg.Yourself == true or cfg.UsePlayerAvatar == true or cfg.PlayerAvatar == true
			or cfg.CopyPlayerAppearance == true or cfg.IsYourself == true or cfg.CustomAvatar == true then
			return true
		end
	end
	return false
end

function CUSTOM_AUDIO.GetChaseEntry(skinData)
	if not skinData then return nil, nil end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	local entry = CUSTOM_AUDIO.Entries[key]
	if entry then return entry, key end
	if CUSTOM_AUDIO.IsYourselfKillerSkin(skinData) then
		return CUSTOM_AUDIO.YourselfChaseEntry, "__yourself_chase"
	end
	return nil, nil
end

function CUSTOM_AUDIO.HasChase(skinData)
	local entry = CUSTOM_AUDIO.GetChaseEntry(skinData)
	return entry ~= nil
end

function CUSTOM_AUDIO.HasVoices(skinData)
	if not skinData then return false end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	return CUSTOM_AUDIO.VoiceEntries[key] ~= nil
end

function CUSTOM_AUDIO.GetEntryAsset(entry, cacheKey)
	if type(entry) ~= "table" or not entry.File or not entry.Url then return nil, nil end
	local ck = cacheKey or entry.File
	if CUSTOM_AUDIO.Cache[ck] then
		return CUSTOM_AUDIO.Cache[ck], entry.Volume
	end
	local getAsset = (type(getcustomasset) == "function" and getcustomasset)
		or (type(getsynasset) == "function" and getsynasset)
	if not getAsset or type(writefile) ~= "function" or type(isfile) ~= "function" then
		return nil, nil
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			if not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end
			if not isfolder(CUSTOM_AUDIO.Folder) then makefolder(CUSTOM_AUDIO.Folder) end
		end
	end)
	local path = CUSTOM_AUDIO.Folder .. "/" .. entry.File
	local exists = false
	pcall(function() exists = isfile(path) end)
	if exists and type(readfile) == "function" then
		local okR, raw = pcall(readfile, path)
		if not okR or not isValidAudioBinary(raw, entry.File) then
			exists = false
			if type(delfile) == "function" then pcall(delfile, path) end
		end
	end
	if not exists then
		local data = customAudioHttpGet(entry.Url, entry.File)
		if data then
			pcall(writefile, path, data)
			pcall(function() exists = isfile(path) end)
		end
	end
	if exists then
		local okA, assetId = pcall(getAsset, path)
		if okA and type(assetId) == "string" and assetId ~= "" then
			CUSTOM_AUDIO.Cache[ck] = assetId
			return assetId, entry.Volume
		end
	end
	return nil, nil
end

function CUSTOM_AUDIO.GetChaseAsset(skinData)
	local entry, cacheKey = CUSTOM_AUDIO.GetChaseEntry(skinData)
	if not entry then return nil, nil end
	return CUSTOM_AUDIO.GetEntryAsset(entry, cacheKey)
end

function CUSTOM_AUDIO.GetVoiceAsset(entry)
	if type(entry) ~= "table" or not entry.File or not entry.Url then return nil end
	if CUSTOM_AUDIO.VoiceCache[entry.File] then
		return CUSTOM_AUDIO.VoiceCache[entry.File]
	end
	local getAsset = (type(getcustomasset) == "function" and getcustomasset)
		or (type(getsynasset) == "function" and getsynasset)
	if not getAsset or type(writefile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			if not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end
			if not isfolder(CUSTOM_AUDIO.Folder) then makefolder(CUSTOM_AUDIO.Folder) end
			if not isfolder(CUSTOM_AUDIO.VoiceFolder) then makefolder(CUSTOM_AUDIO.VoiceFolder) end
		end
	end)
	local path = CUSTOM_AUDIO.VoiceFolder .. "/" .. entry.File
	local exists = false
	pcall(function() exists = isfile(path) end)
	if not exists then
		local data = customAudioHttpGet(entry.Url)
		if data then
			pcall(writefile, path, data)
			pcall(function() exists = isfile(path) end)
		end
	end
	if exists then
		local okA, assetId = pcall(getAsset, path)
		if okA and type(assetId) == "string" and assetId ~= "" then
			CUSTOM_AUDIO.VoiceCache[entry.File] = assetId
			return assetId
		end
	end
	return nil
end

function CUSTOM_AUDIO.BuildVoiceBank(skinData)
	local bank = {}
	if not skinData then return bank end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	local map = CUSTOM_AUDIO.VoiceEntries[key]
	if type(map) ~= "table" then return bank end
	for evName, list in pairs(map) do
		local out = {}
		for _, entry in ipairs(list) do
			table.insert(out, {
				id = CUSTOM_AUDIO.VoiceCache[entry.File],
				customEntry = entry,
				vol = entry.Volume or 1.35,
			})
		end
		if #out > 0 then
			bank[evName:lower()] = out
		end
	end
	return bank
end

function CUSTOM_AUDIO.WarmupVoices(skinData)
	if not skinData then return end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	local map = CUSTOM_AUDIO.VoiceEntries[key]
	if type(map) ~= "table" then return end
	task.spawn(function()
		for _, list in pairs(map) do
			for _, entry in ipairs(list) do
				if not CUSTOM_AUDIO.VoiceCache[entry.File] then
					CUSTOM_AUDIO.GetVoiceAsset(entry)
					task.wait(0.05)
				end
			end
		end
	end)
end

CUSTOM_AUDIO.SFXEntries = {
	["@jx1dx1noli"] = {
		Execution = {
			File = "Noliskin_jx1dx1_execution.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_execution.ogg",
			Volume = 1.25,
		},
		NovaExplosion = {
			File = "Noliskin_jx1dx1_novaexplosion.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_novaexplosion.ogg",
			Volume = 1.25,
		},
		Nova = {
			File = "Noliskin_jx1dx1_nova.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_nova.ogg",
			Volume = 1.20,
		},
		Hit = {
			File = "Noliskin_jx1dx1_hit.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_hit.ogg",
			Volume = 1.20,
		},
		Swing = {
			File = "Noliskin_jx1dx1_swing.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_swing.ogg",
			Volume = 1.15,
		},
		VoidRushCancel = {
			File = "Noliskin_jx1dx1_voidrushcancel.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_voidrushcancel.ogg",
			Volume = 1.20,
		},
		VoidRushCrash = {
			File = "Noliskin_jx1dx1_voidrushcrash.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_voidrushcrash.ogg",
			Volume = 1.25,
		},
		VoidRushHit = {
			File = "Noliskin_jx1dx1_voidrushhit01.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_voidrushhit01.ogg",
			Volume = 1.25,
		},
		VoidRushLoop = {
			File = "Noliskin_jx1dx1_voidrushloop.ogg",
			Url = "https://github.com/lzzsnzl/Jx1dx1-voice/raw/refs/heads/main/Noliskin_jx1dx1_voidrushloop.ogg",
			Volume = 1.10,
			Looped = true,
		},
	},
	["@yeslonoli"] = {
		Swing = {
			File = "yeslo_m1.wav",
			Url = "https://github.com/lzzsnzl/Sfx-yeslo/raw/refs/heads/main/yeslo%20m1.wav",
			Volume = 1.20,
		},
	},
	["@mxguest"] = {
		ChargingStart = {
			File = "G1337skin_mx_charge.ogg",
			Url = "https://github.com/lzzsnzl/Chase-theme-and-lms/raw/refs/heads/main/G1337skin_mx_charge.ogg",
			Volume = 1.25,
		},
	},
}

function CUSTOM_AUDIO.HasSFX(skinData)
	if not skinData then return false end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	return CUSTOM_AUDIO.SFXEntries[key] ~= nil
end

function CUSTOM_AUDIO.GetSFXAsset(entry)
	if type(entry) ~= "table" or not entry.File or not entry.Url then return nil end
	if CUSTOM_AUDIO.SFXCache[entry.File] then
		return CUSTOM_AUDIO.SFXCache[entry.File]
	end
	local getAsset = (type(getcustomasset) == "function" and getcustomasset)
		or (type(getsynasset) == "function" and getsynasset)
	if not getAsset or type(writefile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end
	pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" then
			if not isfolder(CONFIG.Folder) then makefolder(CONFIG.Folder) end
			if not isfolder(CUSTOM_AUDIO.Folder) then makefolder(CUSTOM_AUDIO.Folder) end
			if not isfolder(CUSTOM_AUDIO.SFXFolder) then makefolder(CUSTOM_AUDIO.SFXFolder) end
		end
	end)
	local path = CUSTOM_AUDIO.SFXFolder .. "/" .. entry.File
	local exists = false
	pcall(function() exists = isfile(path) end)
	if not exists then
		local data = customAudioHttpGet(entry.Url)
		if data then
			pcall(writefile, path, data)
			pcall(function() exists = isfile(path) end)
		end
	end
	if exists then
		local okA, assetId = pcall(getAsset, path)
		if okA and type(assetId) == "string" and assetId ~= "" then
			CUSTOM_AUDIO.SFXCache[entry.File] = assetId
			return assetId
		end
	end
	return nil
end

function CUSTOM_AUDIO.ClearSFX()
	for i = #CUSTOM_AUDIO.ActiveSFX, 1, -1 do
		local s = CUSTOM_AUDIO.ActiveSFX[i]
		pcall(function()
			if s and s.Parent then
				s:Stop()
				s:Destroy()
			end
		end)
		CUSTOM_AUDIO.ActiveSFX[i] = nil
	end
end

local function classifyCustomSFXKey(kl)
	if kl:find("voice", 1, true) or kl:find("intro", 1, true) or kl:find("victory", 1, true)
		or kl:find("outro", 1, true) or kl:find("terror", 1, true) or kl:find("chase", 1, true) then
		return nil
	end
	if kl:find("chargingstart", 1, true) or kl:find("chargestart", 1, true) then
		return "ChargingStart"
	end
	if kl:find("exec", 1, true) or kl:find("kill", 1, true) then
		return "Execution"
	end
	if kl:find("voidrush", 1, true) or kl:find("void_rush", 1, true) or kl:find("rush", 1, true) then
		if kl:find("crash", 1, true) or kl:find("wall", 1, true) or kl:find("bonk", 1, true) then
			return "VoidRushCrash"
		elseif kl:find("cancel", 1, true) or kl:find("stop", 1, true) or kl:find("end", 1, true) or kl:find("miss", 1, true) then
			return "VoidRushCancel"
		elseif kl:find("hit", 1, true) or kl:find("slam", 1, true) or kl:find("impact", 1, true) then
			return "VoidRushHit"
		elseif kl:find("start", 1, true) or kl:find("charge", 1, true) or kl:find("windup", 1, true) or kl:find("prep", 1, true) then
			return "VoidRushStart"
		end
		return "VoidRushLoop"
	end
	if kl:find("nova", 1, true) then
		if kl:find("explod", 1, true) or kl:find("explos", 1, true) or kl:find("impact", 1, true)
			or kl:find("deton", 1, true) or kl:find("burst", 1, true) or kl:find("pop", 1, true) then
			return "NovaExplosion"
		end
		return "Nova"
	end
	if kl:find("swing", 1, true) or kl:find("slash", 1, true) or kl == "m1" or kl:find("basic", 1, true) or kl:find("stab", 1, true) then
		return "Swing"
	end
	if kl:find("hit", 1, true) then
		return "Hit"
	end
	if kl:find("voidstar", 1, true) and (kl:find("throw", 1, true) or kl:find("cast", 1, true) or kl:find("toss", 1, true) or kl:find("launch", 1, true)) then
		return "Nova"
	end
	return nil
end

local CUSTOM_SFX_PRIO = {
	ChargingStart = 1,
	Swing = 1,
	Hit = 1,
	Execution = 1,
	VoidRushCrash = 1,
	VoidRushCancel = 1,
	VoidRushStart = 1,
	VoidRushHit = 1,
	VoidRushLoop = 2,
	NovaExplosion = 2,
	Nova = 3,
}

function CUSTOM_AUDIO.HookSFX(character, skinData, origAnimIdToKey, origSoundFlat, soundMap, soundNameMap, newSoundFlat, newVols)
	CUSTOM_AUDIO.ClearSFX()
	if not character or not skinData then return end
	local key = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	local map = CUSTOM_AUDIO.SFXEntries[key]
	if type(map) ~= "table" then return end

	local assignedPrio = {}
	local function bindAssetToMaps(sfxKey, entry, assetId)
		if not assetId then return end
		if newSoundFlat then newSoundFlat["__custom_sfx_" .. sfxKey:lower()] = assetId end
		if newVols then newVols[assetId] = entry.Volume or 1.2 end
		local prio = CUSTOM_SFX_PRIO[sfxKey] or 5
		if type(origSoundFlat) == "table" and type(soundMap) == "table" then
			for sk, origId in pairs(origSoundFlat) do
				local matched = classifyCustomSFXKey(tostring(sk):lower())
				if matched == sfxKey and (assignedPrio[origId] == nil or prio <= assignedPrio[origId]) then
					soundMap[origId] = assetId
					assignedPrio[origId] = prio
				end
			end
		end
		if type(soundNameMap) == "table" then
			if sfxKey == "ChargingStart" then
				soundNameMap["chargingstart"] = assetId
				soundNameMap["chargestart"] = assetId
			elseif sfxKey == "Execution" then
				soundNameMap["execution"] = assetId
			elseif sfxKey == "NovaExplosion" then
				soundNameMap["novaexplosion"] = assetId
				soundNameMap["nova_explosion"] = assetId
			elseif sfxKey == "Nova" then
				soundNameMap["nova"] = assetId
				soundNameMap["novathrow"] = assetId
			elseif sfxKey == "Hit" then
				soundNameMap["hit"] = assetId
				soundNameMap["slashhit"] = assetId
				soundNameMap["m1hit"] = assetId
			elseif sfxKey == "Swing" then
				soundNameMap["swing"] = assetId
				soundNameMap["slash"] = assetId
				soundNameMap["m1"] = assetId
			elseif sfxKey == "VoidRushCancel" then
				soundNameMap["voidrushcancel"] = assetId
				soundNameMap["voidrushstop"] = assetId
			elseif sfxKey == "VoidRushCrash" then
				soundNameMap["voidrushcrash"] = assetId
			elseif sfxKey == "VoidRushStart" then
				soundNameMap["voidrushstart"] = assetId
				soundNameMap["voidrushcharge"] = assetId
				soundNameMap["voidrushwindup"] = assetId
			elseif sfxKey == "VoidRushHit" then
				soundNameMap["voidrushhit"] = assetId
				soundNameMap["voidrushslam"] = assetId
			elseif sfxKey == "VoidRushLoop" then
				soundNameMap["voidrush"] = assetId
				soundNameMap["voidrushloop"] = assetId
			end
		end
	end

	-- Bind already-cached .ogg assets immediately, and download missing ones in background
	for sfxKey, entry in pairs(map) do
		local cached = CUSTOM_AUDIO.SFXCache[entry.File]
		if cached then
			bindAssetToMaps(sfxKey, entry, cached)
		end
	end

	task.spawn(function()
		for sfxKey, entry in pairs(map) do
			if not character or not character.Parent then return end
			local assetId = CUSTOM_AUDIO.GetSFXAsset(entry)
			if assetId then
				bindAssetToMaps(sfxKey, entry, assetId)
			end
			task.wait(0.04)
		end
	end)
end


local BUNDLED_SKINS = {
	Data = nil,
	BuiltVoidstars = {},
	BuiltVoidstarVariants = {},
}

DATA_CACHE.OnUpdated.bundled_skins = function() BUNDLED_SKINS.Data = nil; table.clear(BUNDLED_SKINS.BuiltVoidstars); table.clear(BUNDLED_SKINS.BuiltVoidstarVariants) end

BUNDLED_SKINS.LocalJson = [==[{"@DXGuest":{"Id":"@DXGuest","Name":"DX","CharName":"Guest1337","Category":"Survivors","Quote":"H*LL YEA!","Image":"rbxassetid://139514621219974","Config":{"DisplayName":"DX","Description":"H*LL YEA!","RenderImage":"rbxassetid://139514621219974","Sounds":{"Punch":"rbxassetid://87853956205128","ChargingStart":"rbxassetid://109920543027803"},"Voicelines":{"Died":["rbxassetid://95683403248319"]},"Expressions":{"Drinking":"rbxassetid://108731842286834","Default":"rbxassetid://70984181094047","Injured":"rbxassetid://119335325175321","Hurt":"rbxassetid://114474437643571","Happy":"rbxassetid://109741745972617","Dead":"rbxassetid://110681480366666"}},"RigNodes":[{"i":1,"p":0,"c":"Model","at":{"PreviewDescendants":57,"Username":"NPC"},"n":"Rig"},{"p":1,"c":"Part","mat":"Plastic","cf":[-197,3,162.75],"sz":[1,2,1],"cc":false,"col":[248,248,248],"i":2,"n":"Left Arm"},{"i":3,"p":2,"c":"Attachment","cf":[0,-1,0],"n":"LeftGripAttachment"},{"i":4,"p":2,"c":"Attachment","cf":[0,1,0],"n":"LeftShoulderAttachment"},{"i":5,"p":1,"c":"Humanoid","n":"Humanoid"},{"i":6,"p":5,"c":"Animator","n":"Animator"},{"tr":1,"p":1,"c":"Part","mat":"Plastic","cf":[-195.5,3,162.75],"sz":[2,2,1],"cc":false,"col":[163,162,165],"i":7,"n":"HumanoidRootPart"},{"i":8,"p":7,"c":"Attachment","cf":[0,0,0],"n":"RootAttachment"},{"i":9,"p":7,"c":"Motor6D","p1":28,"c1":[0,0,0,-1,0,0,0,0,1,0,1,0],"c0":[0,0,0,-1,0,0,0,0,1,0,1,0],"p0":7,"n":"RootJoint"},{"i":10,"p":1,"c":"Pants","n":"Pants","tx":"rbxassetid://70456650402147"},{"c":"BodyColors","i":11,"p":1,"n":"Body Colors","bc":{"Head":[248,248,248],"Torso":[248,248,248],"LeftArm":[248,248,248],"RightArm":[248,248,248],"LeftLeg":[248,248,248],"RightLeg":[248,248,248]}},{"i":12,"p":1,"c":"Shirt","n":"Shirt","tx":"rbxassetid://114412265254190"},{"p":1,"c":"Part","mat":"Plastic","cf":[-194,3,162.75],"sz":[1,2,1],"cc":false,"col":[248,248,248],"i":13,"n":"Right Arm"},{"i":14,"p":13,"c":"Attachment","cf":[0,1,0],"n":"RightShoulderAttachment"},{"i":15,"p":13,"c":"Attachment","cf":[0,-1,0],"n":"RightGripAttachment"},{"tr":1,"p":1,"c":"Part","mat":"Plastic","cf":[-195.5,4.5,162.75],"sz":[2,1,1],"col":[248,248,248],"i":16,"n":"Head"},{"i":17,"p":16,"c":"SpecialMesh","mt":"Head","off":[0,0,0],"sc":[1.25,1.25,1.25],"n":"Mesh"},{"i":18,"p":16,"c":"Attachment","cf":[0,0,0],"n":"FaceCenterAttachment"},{"i":19,"p":16,"c":"Attachment","cf":[0,0,-0.6],"n":"FaceFrontAttachment"},{"i":20,"p":16,"c":"Attachment","cf":[0,0.6,0],"n":"HatAttachment"},{"i":21,"p":16,"c":"Attachment","cf":[0,0.6,0],"n":"HairAttachment"},{"i":22,"p":16,"c":"WeldConstraint","p1":57,"p0":16,"n":"WeldConstraint"},{"i":23,"p":16,"c":"WeldConstraint","p1":55,"p0":16,"n":"WeldConstraint"},{"i":24,"p":16,"c":"WeldConstraint","p1":49,"p0":16,"n":"WeldConstraint"},{"i":25,"p":16,"c":"WeldConstraint","p1":47,"p0":16,"n":"WeldConstraint"},{"p":1,"c":"Part","mat":"Plastic","cf":[-196,1,162.75],"sz":[1,2,1],"cc":false,"col":[248,248,248],"i":26,"n":"Left Leg"},{"i":27,"p":26,"c":"Attachment","cf":[0,-1,0],"n":"LeftFootAttachment"},{"i":28,"p":1,"c":"Part","col":[248,248,248],"mat":"Plastic","cf":[-195.5,3,162.75],"sz":[2,2,1],"n":"Torso"},{"i":29,"p":28,"c":"Attachment","cf":[1,1,0],"n":"RightCollarAttachment"},{"i":30,"p":28,"c":"Motor6D","p1":13,"c1":[-0.5,0.5,0,0,0,1,0,1,0,-1,0,0],"c0":[1,0.5,0,0,0,1,0,1,0,-1,0,0],"p0":28,"n":"Right Shoulder"},{"i":31,"p":28,"c":"Motor6D","p1":16,"c1":[0,-0.5,0,-1,0,0,0,0,1,0,1,0],"c0":[0,1,0,-1,0,0,0,0,1,0,1,0],"p0":28,"n":"Neck"},{"i":32,"p":28,"c":"Attachment","cf":[-1,1,0],"n":"LeftCollarAttachment"},{"i":33,"p":28,"c":"Attachment","cf":[0,-1,0.5],"n":"WaistBackAttachment"},{"i":34,"p":28,"c":"Motor6D","p1":2,"c1":[0.5,0.5,0,0,0,-1,0,1,0,1,0,0],"c0":[-1,0.5,0,0,0,-1,0,1,0,1,0,0],"p0":28,"n":"Left Shoulder"},{"i":35,"p":28,"c":"Attachment","cf":[0,0,0.5],"n":"BodyBackAttachment"},{"i":36,"p":28,"c":"Attachment","cf":[0,-1,0],"n":"WaistCenterAttachment"},{"i":37,"p":28,"c":"Attachment","cf":[0,0,-0.5],"n":"BodyFrontAttachment"},{"i":38,"p":28,"c":"Motor6D","p1":44,"c1":[0.5,1,0,0,0,1,0,1,0,-1,0,0],"c0":[1,-1,0,0,0,1,0,1,0,-1,0,0],"p0":28,"n":"Right Hip"},{"i":39,"p":28,"c":"Attachment","cf":[0,-1,-0.5],"n":"WaistFrontAttachment"},{"i":40,"p":28,"c":"Attachment","cf":[0,1,0],"n":"NeckAttachment"},{"i":41,"p":28,"c":"Motor6D","p1":26,"c1":[-0.5,1,0,0,0,-1,0,1,0,1,0,0],"c0":[-1,-1,0,0,0,-1,0,1,0,1,0,0],"p0":28,"n":"Left Hip"},{"i":42,"p":28,"c":"WeldConstraint","p1":53,"p0":28,"n":"WeldConstraint"},{"i":43,"p":28,"c":"WeldConstraint","p1":51,"p0":28,"n":"WeldConstraint"},{"p":1,"c":"Part","mat":"Plastic","cf":[-195,1,162.75],"sz":[1,2,1],"cc":false,"col":[248,248,248],"i":44,"n":"Right Leg"},{"i":45,"p":44,"c":"Attachment","cf":[0,-1,0],"n":"RightFootAttachment"},{"i":46,"p":1,"c":"Model","at":{"RBX_ReimportId":"c92a6dc9-08fa-43f2-9a64-10f375929167"},"n":"DXAssembly"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.8687,4.4512,162.2779],"sz":[0.2501,0.1274,0.2011],"cc":false,"col":[163,162,165],"i":47,"mid":"rbxassetid://89583207780229","tid":"rbxassetid://96424562781724","n":"Bandage"},{"am":"Overlay","i":48,"p":47,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://90897483270622","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://126620235059401","rmap":"rbxassetid://92256700429282"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.5,4.5087,162.75],"sz":[1.198,1.2024,1.1978],"cc":false,"col":[163,162,165],"mid":"rbxassetid://76832891948994","i":49,"n":"Customhead"},{"am":"Overlay","i":50,"p":49,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://90897483270622","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://126620235059401","rmap":"rbxassetid://92256700429282"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.5,3.0032,162.75],"sz":[2.1154,2.1599,1.1366],"cc":false,"col":[163,162,165],"mid":"rbxassetid://89661258034223","i":51,"n":"Jacket"},{"am":"Overlay","i":52,"p":51,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://83847063948556","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://87770336300977","rmap":"rbxassetid://92256700429282"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.5,3.546,162.75],"sz":[1.1439,1.0406,1.1281],"cc":false,"col":[163,162,165],"i":53,"mid":"rbxassetid://129181115693759","tid":"rbxassetid://96424562781724","n":"dogtags"},{"am":"Overlay","i":54,"p":53,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://90897483270622","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://126620235059401","rmap":"rbxassetid://92256700429282"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.3696,5.1063,162.7608],"sz":[1.6007,1.5033,1.3723],"cc":false,"col":[163,162,165],"mid":"rbxassetid://134620965614161","i":55,"n":"Dxhairtest"},{"am":"Overlay","i":56,"p":55,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://90897483270622","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://126620235059401","rmap":"rbxassetid://92256700429282"},{"p":46,"c":"MeshPart","mat":"Plastic","cf":[-195.7062,5.0776,162.8009],"sz":[1.8317,0.9187,1.5371],"cc":false,"col":[163,162,165],"i":57,"mid":"rbxassetid://83306823771429","tid":"rbxassetid://96424562781724","n":"hat"},{"am":"Overlay","i":58,"p":57,"c":"SurfaceAppearance","n":"SurfaceAppearance","cmap":"rbxassetid://90897483270622","mmap":"rbxassetid://107711632220420","nmap":"rbxassetid://126620235059401","rmap":"rbxassetid://92256700429282"}]},"@MXGuest":{"Id":"@MXGuest","Name":"MX","CharName":"Guest1337","Category":"Survivors","Quote":"\"Innocence doesn't get you far.\"","Image":"rbxassetid://110495579521101","Config":{"DisplayName":"MX","Description":"\"Innocence doesn't get you far.\"","RenderImage":"rbxassetid://110495579521101","Voicelines":{"Died":["rbxassetid://83131584976611"]}},"RigNodes":[{"i":1,"p":0,"c":"Model","at":{"PreviewDescendants":50,"ServerShopPreview":true},"n":"MXGuest"},{"c":"BodyColors","i":2,"p":1,"n":"Body Colors","bc":{"Head":[248,248,248],"Torso":[248,248,248],"LeftArm":[248,248,248],"RightArm":[248,248,248],"LeftLeg":[248,248,248],"RightLeg":[248,248,248]}},{"i":3,"p":1,"c":"Accessory","n":"Accessory (MXHAT)"},{"i":4,"p":3,"c":"Configuration","n":"ThumbnailConfiguration"},{"i":5,"p":4,"c":"ObjectValue","n":"ThumbnailCameraTarget"},{"i":6,"p":4,"c":"CFrameValue","n":"ThumbnailCameraValue"},{"p":3,"c":"Part","mat":"Plastic","cf":[374.177,12.0581,-557.7357],"sz":[1.4289,1.7837,1.7111],"cc":false,"col":[148,155,134],"i":7,"n":"Handle"},{"i":8,"p":7,"c":"StringValue","n":"AvatarPartScaleType"},{"i":9,"p":7,"c":"Attachment","cf":[0,0.5689,0.6427],"n":"HatAttachment"},{"i":10,"p":7,"c":"Vector3Value","n":"OriginalSize"},{"mid":"rbxassetid://99307089280163","c":"SpecialMesh","i":11,"off":[0,-0.1,0],"sc":[0.0015,0.0015,0.0015],"mt":"FileMesh","p":7,"tid":"rbxassetid://91229409406561","n":"Mesh"},{"i":12,"p":7,"c":"Weld","p1":41,"c1":[0,0.6,0],"c0":[0,0.5689,0.6427],"p0":7,"n":"AccessoryWeld"},{"i":13,"p":1,"c":"Pants","n":"Pants","tx":"http://www.roblox.com/asset/?id=79246954614286"},{"i":14,"p":13,"c":"StringValue","n":"BACKUP_ID"},{"i":15,"p":1,"c":"Humanoid","at":{"BaseSpeed":12},"n":"Humanoid"},{"i":16,"p":15,"c":"Animator","n":"Animator"},{"i":17,"p":1,"c":"Shirt","n":"Shirt","tx":"http://www.roblox.com/asset/?id=78991500417230"},{"i":18,"p":17,"c":"StringValue","n":"BACKUP_ID"},{"p":1,"c":"Part","mat":"Plastic","cf":[372.677,10.527,-557.093],"sz":[1,2,1],"cc":false,"col":[208,217,190],"i":19,"n":"Left Arm"},{"i":20,"p":19,"c":"Attachment","cf":[0,-1,0],"n":"LeftGripAttachment"},{"i":21,"p":19,"c":"Attachment","cf":[0,1,0],"n":"LeftShoulderAttachment"},{"p":1,"c":"Part","mat":"Plastic","cf":[373.677,8.527,-557.093],"sz":[1,2,1],"cc":false,"col":[208,217,190],"i":22,"n":"Left Leg"},{"i":23,"p":22,"c":"Attachment","cf":[0,-1,0],"n":"LeftFootAttachment"},{"p":1,"c":"Part","mat":"Plastic","cf":[374.177,10.527,-557.093],"sz":[2,2,1],"cc":false,"col":[208,217,190],"i":24,"n":"Torso"},{"i":25,"p":24,"c":"Attachment","cf":[0,-1,-0.5],"n":"WaistFrontAttachment"},{"i":26,"p":24,"c":"Attachment","cf":[0,0,-0.5],"n":"BodyFrontAttachment"},{"i":27,"p":24,"c":"Motor6D","p1":22,"c1":[-0.5,1,0,0,0,-1,0,1,0,1,0,0],"c0":[-1,-1,0,0,0,-1,0,1,0,1,0,0],"p0":24,"n":"Left Hip"},{"i":28,"p":24,"c":"Attachment","cf":[0,-1,0.5],"n":"WaistBackAttachment"},{"i":29,"p":24,"c":"Motor6D","p1":49,"c1":[-0.5,0.5,0,0,0,1,0,1,0,-1,0,0],"c0":[1,0.5,0,0,0,1,0,1,0,-1,0,0],"p0":24,"n":"Right Shoulder"},{"i":30,"p":24,"c":"Motor6D","p1":19,"c1":[0.5,0.5,0,0,0,-1,0,1,0,1,0,0],"c0":[-1,0.5,0,0,0,-1,0,1,0,1,0,0],"p0":24,"n":"Left Shoulder"},{"i":31,"p":24,"c":"Motor6D","p1":47,"c1":[0.5,1,0,0,0,1,0,1,0,-1,0,0],"c0":[1,-1,0,0,0,1,0,1,0,-1,0,0],"p0":24,"n":"Right Hip"},{"i":32,"p":24,"c":"Attachment","cf":[-1,1,0],"n":"LeftCollarAttachment"},{"i":33,"p":24,"c":"Attachment","cf":[0,-1,0],"n":"WaistCenterAttachment"},{"i":34,"p":24,"c":"Attachment","cf":[0,0,0.5],"n":"BodyBackAttachment"},{"i":35,"p":24,"c":"Motor6D","p1":41,"c1":[0,-0.5,0,-1,0,0,0,0,1,0,1,0],"c0":[0,1,0,-1,0,0,0,0,1,0,1,0],"p0":24,"n":"Neck"},{"i":36,"p":24,"c":"Attachment","cf":[0,1,0],"n":"NeckAttachment"},{"i":37,"p":24,"c":"Attachment","cf":[1,1,0],"n":"RightCollarAttachment"},{"tr":1,"p":1,"c":"Part","mat":"Plastic","cf":[374.177,10.527,-557.093],"sz":[2,2,1],"cc":false,"col":[148,155,134],"an":true,"i":38,"n":"HumanoidRootPart"},{"i":39,"p":38,"c":"Motor6D","p1":24,"c1":[0,0,0,-1,0,0,0,0,1,0,1,0],"c0":[0,0,0,-1,0,0,0,0,1,0,1,0],"p0":38,"n":"RootJoint"},{"i":40,"p":38,"c":"Attachment","cf":[0,0,0],"n":"RootAttachment"},{"p":1,"c":"Part","mat":"Plastic","cf":[374.177,12.027,-557.093],"sz":[2,1,1],"cc":false,"col":[208,217,190],"i":41,"n":"Head"},{"i":42,"p":41,"c":"Attachment","cf":[0,0.6,0],"n":"HairAttachment"},{"i":43,"p":41,"c":"Attachment","cf":[0,0,-0.6],"n":"FaceFrontAttachment"},{"mid":"http://www.roblox.com/asset/?id=134079402","c":"SpecialMesh","i":44,"off":[0,0,0],"sc":[1,1,1],"mt":"FileMesh","p":41,"tid":"http://www.roblox.com/asset/?id=133940918","n":"Mesh"},{"i":45,"p":41,"c":"Attachment","cf":[0,0,0],"n":"FaceCenterAttachment"},{"i":46,"p":41,"c":"Attachment","cf":[0,0.6,0],"n":"HatAttachment"},{"p":1,"c":"Part","mat":"Plastic","cf":[374.677,8.527,-557.093],"sz":[1,2,1],"cc":false,"col":[208,217,190],"i":47,"n":"Right Leg"},{"i":48,"p":47,"c":"Attachment","cf":[0,-1,0],"n":"RightFootAttachment"},{"p":1,"c":"Part","mat":"Plastic","cf":[375.677,10.527,-557.093],"sz":[1,2,1],"cc":false,"col":[208,217,190],"i":49,"n":"Right Arm"},{"i":50,"p":49,"c":"Attachment","cf":[0,1,0],"n":"RightShoulderAttachment"},{"i":51,"p":49,"c":"Attachment","cf":[0,-1,0],"n":"RightGripAttachment"}]},"@OldMafioso":{"Id":"@OldMafioso","Name":"Old Mafioso","CharName":"c00lkidd","Category":"Killers","Quote":"Sleeping...","Image":"rbxassetid://118885317814535","Config":{"DisplayName":"Old Mafioso","Description":"Sleeping...","RenderImage":"rbxassetid://118885317814535","ForcedIntroTime":2,"Animations":{"Idle":"rbxassetid://93179551282576","Walk":"rbxassetid://90878063243908","Run":"rbxassetid://90878063243908","Sprint":"rbxassetid://90878063243908","InjuredIdle":"rbxassetid://93179551282576","InjuredWalk":"rbxassetid://90878063243908","InjuredRun":"rbxassetid://90878063243908","InjuredSprint":"rbxassetid://90878063243908","WalkspeedOverrideStart":"rbxassetid://137488556769630","WalkspeedOverrideLoop":"rbxassetid://137488556769630","WalkspeedOverrideHit":"rbxassetid://90750159558178","WalkspeedOverrideMiss":"rbxassetid://134030301152023","Attack":"rbxassetid://80277760801310","Slash":"rbxassetid://80277760801310"}},"RigNodes":[{"i":1,"p":0,"c":"Model","n":"OldMafioso"},{"i":2,"p":1,"c":"Humanoid","n":"Humanoid"},{"i":3,"p":2,"c":"Animator","n":"Animator"},{"i":4,"p":1,"c":"BodyColors","n":"Body Colors","bc":{"Head":[245,205,48],"Torso":[27,42,53],"LeftArm":[27,42,53],"RightArm":[27,42,53],"LeftLeg":[27,42,53],"RightLeg":[27,42,53]}},{"i":5,"p":1,"c":"Part","n":"HumanoidRootPart","sz":[2,2,1],"cf":[0,3,0],"tr":1,"col":[27,42,53],"mat":"Plastic","cc":false},{"i":6,"p":1,"c":"Part","n":"Torso","sz":[2,2,1],"cf":[0,3,0],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":7,"p":1,"c":"Part","n":"Head","sz":[2,1,1],"cf":[0,4.5,0],"col":[245,205,48],"mat":"SmoothPlastic","cc":false},{"i":8,"p":7,"c":"SpecialMesh","n":"Mesh","mt":"Head","sc":[1.25,1.25,1.25],"off":[0,0,0]},{"i":9,"p":7,"c":"Decal","n":"face","fc":"Front","tx":"rbxasset://textures/face.png"},{"i":10,"p":1,"c":"Part","n":"Left Arm","sz":[1,2,1],"cf":[-1.5,3,0],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":11,"p":1,"c":"Part","n":"Right Arm","sz":[1,2,1],"cf":[1.5,3,0],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":12,"p":1,"c":"Part","n":"Left Leg","sz":[1,2,1],"cf":[-0.5,1,0],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":13,"p":1,"c":"Part","n":"Right Leg","sz":[1,2,1],"cf":[0.5,1,0],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":14,"p":5,"c":"Motor6D","n":"RootJoint","p0":5,"p1":6,"c0":[0,0,0,-1,0,0,0,0,1,0,1,0],"c1":[0,0,0,-1,0,0,0,0,1,0,1,0]},{"i":15,"p":6,"c":"Motor6D","n":"Neck","p0":6,"p1":7,"c0":[0,1,0,-1,0,0,0,0,1,0,1,0],"c1":[0,-0.5,0,-1,0,0,0,0,1,0,1,0]},{"i":16,"p":6,"c":"Motor6D","n":"Left Shoulder","p0":6,"p1":10,"c0":[-1,0.5,0,0,0,-1,0,1,0,1,0,0],"c1":[0.5,0.5,0,0,0,-1,0,1,0,1,0,0]},{"i":17,"p":6,"c":"Motor6D","n":"Right Shoulder","p0":6,"p1":11,"c0":[1,0.5,0,0,0,1,0,1,0,-1,0,0],"c1":[-0.5,0.5,0,0,0,1,0,1,0,-1,0,0]},{"i":18,"p":6,"c":"Motor6D","n":"Left Hip","p0":6,"p1":12,"c0":[-1,-1,0,0,0,-1,0,1,0,1,0,0],"c1":[-0.5,1,0,0,0,-1,0,1,0,1,0,0]},{"i":19,"p":6,"c":"Motor6D","n":"Right Hip","p0":6,"p1":13,"c0":[1,-1,0,0,0,1,0,1,0,-1,0,0],"c1":[0.5,1,0,0,0,1,0,1,0,-1,0,0]},{"i":20,"p":1,"c":"Part","n":"Fedora","sz":[1,1,1],"cf":[0,5.175,-0.055],"col":[27,42,53],"mat":"SmoothPlastic","cc":false},{"i":21,"p":20,"c":"SpecialMesh","n":"Mesh","mt":"FileMesh","mid":"http://www.roblox.com/asset/?id=1029012","tid":"","sc":[1.213,1.213,1.213],"off":[0,0,0]},{"i":22,"p":20,"c":"Weld","n":"FedoraWeld","p0":20,"p1":7,"c0":[0,-0.675,0.055],"c1":[0,0,0]}]}}]==]

function BUNDLED_SKINS.Load()
	if BUNDLED_SKINS.Data then return BUNDLED_SKINS.Data end
	local merged = {}
	local decoded = DATA_CACHE.Load("bundled_skins")
	if type(decoded) == "table" then
		for k, v in pairs(decoded) do merged[k] = v end
	end
	if type(BUNDLED_SKINS.LocalJson) == "string" and #BUNDLED_SKINS.LocalJson > 2 then
		local okL, loc = pcall(function() return HttpService:JSONDecode(BUNDLED_SKINS.LocalJson) end)
		if okL and type(loc) == "table" then
			for k, v in pairs(loc) do
				if merged[k] == nil then merged[k] = v end
			end
		end
	end
	BUNDLED_SKINS.Data = merged
	return BUNDLED_SKINS.Data
end

local function bsHydrateValue(v, depth)
	if type(v) ~= "table" then return v end
	depth = (depth or 0) + 1
	if depth > 10 then return v end
	if v.__type == "CFrame" and type(v.v) == "table" then
		return jdCFrame(v.v)
	elseif v.__type == "Color3" and type(v.v) == "table" then
		return jdColor3(v.v)
	elseif v.__type == "Vector3" and type(v.v) == "table" then
		return jdVec3(v.v)
	elseif v.__type == "NumberRange" and type(v.v) == "table" then
		return jdNumRange(v.v)
	end
	local out = {}
	for k, val in pairs(v) do
		local nk = tonumber(k)
		out[nk or k] = bsHydrateValue(val, depth)
	end
	return out
end

local MESH_TEMPLATE_CACHE = nil
local function getMeshPartTemplate(meshId)
	if type(meshId) ~= "string" or meshId == "" then return nil end
	local norm = normalizeAssetId(meshId) or meshId
	if not MESH_TEMPLATE_CACHE then
		MESH_TEMPLATE_CACHE = {}
		local function scanForMeshes(root)
			if not root then return end
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("MeshPart") and d.MeshId ~= "" then
					local k = normalizeAssetId(d.MeshId) or d.MeshId
					if not MESH_TEMPLATE_CACHE[k] then
						MESH_TEMPLATE_CACHE[k] = d
					end
				end
			end
		end
		pcall(scanForMeshes, ReplicatedStorage:FindFirstChild("Assets"))
		pcall(scanForMeshes, workspace:FindFirstChild("Players"))
	end
	local tpl = MESH_TEMPLATE_CACHE[norm]
	if tpl and tpl.Parent then
		local ok, c = pcall(function() return tpl:Clone() end)
		if ok and c and c:IsA("MeshPart") then
			for _, ch in ipairs(c:GetChildren()) do
				pcall(function() ch:Destroy() end)
			end
			return c
		end
	end
	local okA, mp = pcall(function()
		local svc = game:GetService("AssetService")
		if svc and type(svc.CreateMeshPartAsync) == "function" then
			return svc:CreateMeshPartAsync(norm)
		end
		return nil
	end)
	if okA and mp and mp:IsA("MeshPart") then
		MESH_TEMPLATE_CACHE[norm] = mp
		local okC, c = pcall(function() return mp:Clone() end)
		if okC and c then return c end
	end
	return nil
end

function BUNDLED_SKINS.BuildInstanceTree(nodes, isRig)
	if type(nodes) ~= "table" or #nodes == 0 then return nil end
	local created = {}
	local joints = {}
	local beamsOrTrails = {}
	local hasDecalChild = {}
	local surfaceColorMap = {}
	for _, nd in ipairs(nodes) do
		if (nd.c == "Decal" or nd.c == "Texture") and nd.p then
			hasDecalChild[nd.p] = true
		elseif nd.c == "SurfaceAppearance" and nd.p and type(nd.cmap) == "string" and nd.cmap ~= "" then
			surfaceColorMap[nd.p] = nd.cmap
		end
	end
	local rootId = nodes[1].i

	for _, nd in ipairs(nodes) do
		local cls = nd.c
		local inst = nil

		if cls == "Model" or cls == "Folder" then
			inst = Instance.new(cls)
			inst.Name = nd.n
		elseif cls == "Humanoid" then
			inst = Instance.new("Humanoid")
			inst.Name = nd.n
			inst.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			inst.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		elseif cls == "Animator" then
			inst = Instance.new("Animator")
			inst.Name = nd.n
		elseif cls == "Part" or cls == "MeshPart" then
			local realMP = (cls == "MeshPart" and nd.mid and nd.mid ~= "") and getMeshPartTemplate(nd.mid) or nil
			if realMP then
				inst = realMP
				inst.Name = nd.n
				if nd.tid and nd.tid ~= "" then pcall(function() inst.TextureID = nd.tid end) end
				if nd.ds ~= nil then pcall(function() inst.DoubleSided = nd.ds end) end
			else
				inst = Instance.new("Part")
				inst.Name = nd.n
				if nd.sh then pcall(function() inst.Shape = jdEnum(Enum.PartType, nd.sh, Enum.PartType.Block) end) end
			end
			if nd.sz then pcall(function() inst.Size = jdVec3(nd.sz) end) end
			if nd.col then pcall(function() inst.Color = jdColor3(nd.col) end) end
			pcall(function() inst.Material = jdEnum(Enum.Material, nd.mat, Enum.Material.Plastic) end)
			inst.Transparency = nd.tr or 0
			if nd.ref then inst.Reflectance = nd.ref end
			if nd.cs == false then inst.CastShadow = false end
			inst.Anchored = not isRig
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.Massless = true
			if nd.rcf then
				pcall(function() inst.CFrame = jdCFrame(nd.rcf) end)
			elseif nd.cf then
				pcall(function() inst.CFrame = jdCFrame(nd.cf) end)
			end
			if cls == "MeshPart" and not realMP and nd.mid and not hasDecalChild[nd.i] then
				local sm = Instance.new("SpecialMesh")
				sm.Name = "Mesh"
				sm.MeshType = Enum.MeshType.FileMesh
				sm.MeshId = nd.mid
				local tex = (type(nd.tid) == "string" and nd.tid ~= "") and nd.tid or surfaceColorMap[nd.i]
				if tex and tex ~= "" then
					sm.TextureId = tex
					inst.Color = Color3.new(1, 1, 1)
				end
				sm.Parent = inst
			end
		elseif cls == "SpecialMesh" then
			inst = Instance.new("SpecialMesh")
			inst.Name = nd.n
			pcall(function() inst.MeshType = jdEnum(Enum.MeshType, nd.mt, Enum.MeshType.FileMesh) end)
			if nd.mid then pcall(function() inst.MeshId = nd.mid end) end
			if nd.tid then pcall(function() inst.TextureId = nd.tid end) end
			if nd.sc then pcall(function() inst.Scale = jdVec3(nd.sc) end) end
			if nd.off then pcall(function() inst.Offset = jdVec3(nd.off) end) end
			if nd.vc then pcall(function() inst.VertexColor = jdVec3(nd.vc) end) end
		elseif cls == "SurfaceAppearance" then
			inst = Instance.new("SurfaceAppearance")
			inst.Name = nd.n
			if nd.cmap then pcall(function() inst.ColorMap = nd.cmap end) end
			if nd.mmap then pcall(function() inst.MetalnessMap = nd.mmap end) end
			if nd.nmap then pcall(function() inst.NormalMap = nd.nmap end) end
			if nd.rmap then pcall(function() inst.RoughnessMap = nd.rmap end) end
		elseif cls == "Shirt" then
			inst = Instance.new("Shirt")
			inst.Name = nd.n
			if nd.tx then inst.ShirtTemplate = nd.tx end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
		elseif cls == "Pants" then
			inst = Instance.new("Pants")
			inst.Name = nd.n
			if nd.tx then inst.PantsTemplate = nd.tx end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
		elseif cls == "ShirtGraphic" then
			inst = Instance.new("ShirtGraphic")
			inst.Name = nd.n
			if nd.tx then inst.Graphic = nd.tx end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
		elseif cls == "BodyColors" then
			inst = Instance.new("BodyColors")
			inst.Name = nd.n
			if type(nd.bc) == "table" then
				if nd.bc.Head then inst.HeadColor3 = jdColor3(nd.bc.Head) end
				if nd.bc.Torso then inst.TorsoColor3 = jdColor3(nd.bc.Torso) end
				if nd.bc.LeftArm then inst.LeftArmColor3 = jdColor3(nd.bc.LeftArm) end
				if nd.bc.RightArm then inst.RightArmColor3 = jdColor3(nd.bc.RightArm) end
				if nd.bc.LeftLeg then inst.LeftLegColor3 = jdColor3(nd.bc.LeftLeg) end
				if nd.bc.RightLeg then inst.RightLegColor3 = jdColor3(nd.bc.RightLeg) end
			end
		elseif cls == "CharacterMesh" then
			inst = Instance.new("CharacterMesh")
			inst.Name = nd.n
			if nd.bp then pcall(function() inst.BodyPart = jdEnum(Enum.BodyPart, nd.bp, Enum.BodyPart.Torso) end) end
			if nd.mid and nd.mid ~= 0 then pcall(function() inst.MeshId = nd.mid end) end
			if nd.tid and nd.tid ~= 0 then pcall(function() inst.BaseTextureId = nd.tid end) end
			if nd.oid and nd.oid ~= 0 then pcall(function() inst.OverlayTextureId = nd.oid end) end
		elseif cls == "Accessory" then
			inst = Instance.new("Accessory")
			inst.Name = nd.n
			if nd.ap then pcall(function() inst.AttachmentPoint = jdCFrame(nd.ap) end) end
		elseif cls == "Decal" or cls == "Texture" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			pcall(function() inst.Face = jdEnum(Enum.NormalId, nd.fc, Enum.NormalId.Front) end)
			if nd.tr then inst.Transparency = nd.tr end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
		elseif cls == "Attachment" then
			inst = Instance.new("Attachment")
			inst.Name = nd.n
			if nd.cf then pcall(function() inst.CFrame = jdCFrame(nd.cf) end) end
		elseif cls == "Motor6D" or cls == "Weld" or cls == "WeldConstraint" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if cls ~= "WeldConstraint" then
				if nd.c0 then pcall(function() inst.C0 = jdCFrame(nd.c0) end) end
				if nd.c1 then pcall(function() inst.C1 = jdCFrame(nd.c1) end) end
			end
			table.insert(joints, { inst = inst, nd = nd })
		elseif cls == "ParticleEmitter" then
			inst = Instance.new("ParticleEmitter")
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.sz then pcall(function() inst.Size = jdNumSeq(nd.sz, false) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if nd.rt then pcall(function() inst.Rate = nd.rt end) end
			if nd.lt then pcall(function() inst.Lifetime = jdNumRange(nd.lt) end) end
			if nd.sp then pcall(function() inst.Speed = jdNumRange(nd.sp) end) end
			if nd.rs then pcall(function() inst.RotSpeed = jdNumRange(nd.rs) end) end
			if nd.ro then pcall(function() inst.Rotation = jdNumRange(nd.ro) end) end
			if nd.sa then pcall(function() inst.SpreadAngle = jdVec2(nd.sa) end) end
			if nd.ac then pcall(function() inst.Acceleration = jdVec3(nd.ac) end) end
			if nd.dg then pcall(function() inst.Drag = nd.dg end) end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			if nd.li ~= nil then pcall(function() inst.LightInfluence = nd.li end) end
			if nd.zo ~= nil then pcall(function() inst.ZOffset = nd.zo end) end
			pcall(function() inst.LockedToPart = (nd.lp == true) end)
			if nd.ori then pcall(function() inst.Orientation = jdEnum(Enum.ParticleOrientation, nd.ori, Enum.ParticleOrientation.FacingCamera) end) end
			if nd.ed then pcall(function() inst.EmissionDirection = jdEnum(Enum.NormalId, nd.ed, Enum.NormalId.Top) end) end
			if nd.sq then pcall(function() inst.Squash = jdNumSeq(nd.sq, true) end) end
			if nd.fbl then
				pcall(function() inst.FlipbookLayout = jdEnum(Enum.ParticleFlipbookLayout, nd.fbl, Enum.ParticleFlipbookLayout.None) end)
			end
			if nd.fbm then
				pcall(function() inst.FlipbookMode = jdEnum(Enum.ParticleFlipbookMode, nd.fbm, Enum.ParticleFlipbookMode.Loop) end)
			end
			if nd.fbr then
				pcall(function() inst.FlipbookFramerate = jdNumRange(nd.fbr) end)
			end
			if nd.ts ~= nil then
				pcall(function() inst.TimeScale = nd.ts end)
			end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Beam" or cls == "Trail" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if cls == "Beam" then
				if nd.w0 then pcall(function() inst.Width0 = nd.w0 end) end
				if nd.w1 then pcall(function() inst.Width1 = nd.w1 end) end
			else
				if nd.lt then pcall(function() inst.Lifetime = nd.lt end) end
			end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			if nd.li ~= nil then pcall(function() inst.LightInfluence = nd.li end) end
			if nd.fc ~= nil then pcall(function() inst.FaceCamera = nd.fc end) end
			inst.Enabled = (nd.en ~= false)
			table.insert(beamsOrTrails, { inst = inst, nd = nd })
		elseif cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.col then inst.Color = jdColor3(nd.col) end
			if nd.br then inst.Brightness = nd.br end
			if nd.rg then inst.Range = nd.rg end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Highlight" then
			inst = Instance.new("Highlight")
			inst.Name = nd.n
			if nd.fc then inst.FillColor = jdColor3(nd.fc) end
			if nd.ft ~= nil then inst.FillTransparency = nd.ft end
			if nd.oc then inst.OutlineColor = jdColor3(nd.oc) end
			if nd.ot ~= nil then inst.OutlineTransparency = nd.ot end
			if nd.dm then
				pcall(function() inst.DepthMode = jdEnum(Enum.HighlightDepthMode, nd.dm, Enum.HighlightDepthMode.Occluded) end)
			end
			inst.Enabled = (nd.en ~= false)
		end

		if inst then
			created[nd.i] = inst
		end
	end

	for _, nd in ipairs(nodes) do
		local inst = created[nd.i]
		local par = nd.p and nd.p > 0 and created[nd.p] or nil
		if inst and par and inst ~= par then
			pcall(function() inst.Parent = par end)
		end
	end

	for _, entry in ipairs(joints) do
		local j, nd = entry.inst, entry.nd
		local p0 = nd.p0 and created[nd.p0]
		local p1 = nd.p1 and created[nd.p1]
		if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
			pcall(function()
				j.Part0 = p0
				j.Part1 = p1
			end)
		else
			j:Destroy()
		end
	end

	for _, entry in ipairs(beamsOrTrails) do
		local b, nd = entry.inst, entry.nd
		local a0 = nd.a0 and created[nd.a0]
		local a1 = nd.a1 and created[nd.a1]
		if a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment") then
			pcall(function()
				b.Attachment0 = a0
				b.Attachment1 = a1
			end)
		else
			b:Destroy()
		end
	end

	local root = created[rootId]
	if root and root:IsA("Model") then
		local hrp = root:FindFirstChild("HumanoidRootPart") or root:FindFirstChild("Torso") or root:FindFirstChildWhichIsA("BasePart")
		if hrp then root.PrimaryPart = hrp end
	end
	return root
end

function BUNDLED_SKINS.BuildRig(key)
	local data = BUNDLED_SKINS.Load()
	local entry = data[key]
	if not entry or type(entry.RigNodes) ~= "table" then return nil end
	local rig = BUNDLED_SKINS.BuildInstanceTree(entry.RigNodes, true)
	if not rig then return nil end

	if key == "@Champion1x1x1x1" then
		-- Fix Champion VFX: disable spritesheet emitters without FlipbookLayout & huge torso beam
		local brokenTex = {
			["14102207905"] = true,
			["13724982927"] = true,
			["15030963147"] = true,
			["12900395755"] = true,
		}
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("ParticleEmitter") then
				local num = tostring(d.Texture):match("%d+")
				if num and brokenTex[num] then
					d.Enabled = false
				end
			elseif d:IsA("Beam") and d.Parent and d.Parent.Name == "GlowyTorso" then
				d.Enabled = false
			end
		end
	elseif key == "@JX1DX1Noli" then
		-- Ensure JX1DX1 face Decal is directly visible on Head
		local head = rig:FindFirstChild("Head")
		local evil = rig:FindFirstChild("Evil")
		if head and head:IsA("BasePart") then
			local faceDecal = Instance.new("Decal")
			faceDecal.Name = "face"
			faceDecal.Face = Enum.NormalId.Front
			faceDecal.Texture = "rbxassetid://121032222912458"
			faceDecal.Parent = head
		end
		if evil and evil:IsA("BasePart") then
			for _, ch in ipairs(evil:GetChildren()) do
				if ch:IsA("Decal") then ch.Transparency = 1 end
			end
		end
	end

	return rig
end

function BUNDLED_SKINS.GetVoidstarVariants(key)
	if not key then return nil end
	if BUNDLED_SKINS.BuiltVoidstarVariants[key] then
		return BUNDLED_SKINS.BuiltVoidstarVariants[key]
	end
	local data = BUNDLED_SKINS.Load()
	local entry = data[key]
	if not entry or type(entry.VoidstarVariants) ~= "table" or #entry.VoidstarVariants == 0 then
		return nil
	end
	local list = {}
	for _, nodes in ipairs(entry.VoidstarVariants) do
		local built = BUNDLED_SKINS.BuildInstanceTree(nodes, false)
		if built then
			table.insert(list, built)
		end
	end
	if #list > 0 then
		BUNDLED_SKINS.BuiltVoidstarVariants[key] = list
		return list
	end
	return nil
end

function BUNDLED_SKINS.BuildConfig(key)
	local data = BUNDLED_SKINS.Load()
	local entry = data[key]
	if not entry or type(entry.Config) ~= "table" then return {} end
	local cfg = bsHydrateValue(entry.Config, 0)
	if type(entry.VoidstarNodes) == "table" then
		if not BUNDLED_SKINS.BuiltVoidstars[key] then
			BUNDLED_SKINS.BuiltVoidstars[key] = BUNDLED_SKINS.BuildInstanceTree(entry.VoidstarNodes, false)
		end
		if BUNDLED_SKINS.BuiltVoidstars[key] then
			cfg.NovaProjectile = BUNDLED_SKINS.BuiltVoidstars[key]
			cfg.Instances = cfg.Instances or {}
			cfg.Instances.NovaProjectile = BUNDLED_SKINS.BuiltVoidstars[key]
		end
	end
	return cfg
end

function BUNDLED_SKINS.Inject(targetTable, categoryName)
	local data = BUNDLED_SKINS.Load()
	local added = 0
	for key, entry in pairs(data) do
		if entry.Category == categoryName then
			local charName = entry.CharName
			local charEntry = targetTable[charName]
			if not charEntry then
				local baseIcon = ""
				local baseCfg = safeRequire({ "Assets", categoryName, charName, "Config" })
				if type(baseCfg) == "table" then
					local rawImg = baseCfg.RenderImage or baseCfg.Icon or baseCfg.Image
					if type(rawImg) == "string" and rawImg ~= "" then baseIcon = rawImg end
				end
				charEntry = { Name = charName, Icon = baseIcon, Skins = {} }
				targetTable[charName] = charEntry
			end

			local idLow = entry.Id:lower()
			local nameLow = entry.Name:lower()
			local exists = false
			for _, s in ipairs(charEntry.Skins) do
				if s.IdLower == idLow or s.NameLower == nameLow then
					exists = true
					break
				end
			end

			if not exists then
				local hydratedCfg = BUNDLED_SKINS.BuildConfig(key)
				local skinObj = {
					Id = entry.Id,
					Name = entry.Name,
					NameLower = nameLow,
					IdLower = idLow,
					Quote = tostring(entry.Quote or ""),
					Image = tostring(entry.Image or ""),
					Folder = (function()
						if type(entry.RigNodes) == "table" and #entry.RigNodes > 0 then return nil end
						local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
						local catFolder = skinsRoot and skinsRoot:FindFirstChild(categoryName)
						local charFolder = catFolder and catFolder:FindFirstChild(charName)
						local realF = charFolder and charFolder:FindFirstChild(entry.Id)
						if realF and realF:GetAttribute("BundledSkin") ~= true then
							return realF
						end
						return nil
					end)(),
					BundledKey = key,
					Config = hydratedCfg,
					Behavior = (key == "@OldMafioso") and {
						OnIntroduction = function(_, _, _, duration)
							local pgui = LocalPlayer:FindFirstChild("PlayerGui")
							if not pgui then return end
							local dur = (type(duration) == "number" and duration > 0) and duration or 2
							local done = false
							task.delay(dur, function() done = true end)
							local sg = Instance.new("ScreenGui")
							sg.DisplayOrder = 999
							sg.IgnoreGuiInset = true
							sg.Name = "MafiasoIntro"
							sg.Parent = pgui
							local lbl = Instance.new("TextLabel")
							lbl.Size = UDim2.fromScale(1, 1)
							lbl.Position = UDim2.fromScale(0.5, 0.5)
							lbl.AnchorPoint = Vector2.new(0.5, 0.5)
							lbl.BackgroundColor3 = Color3.new(0, 0, 0)
							lbl.TextColor3 = Color3.new(1, 1, 1)
							lbl.BackgroundTransparency = 1
							lbl.TextTransparency = 1
							lbl.TextSize = 36
							lbl.Font = Enum.Font.Legacy
							lbl.Text = "Sleeping"
							lbl.Parent = sg
							TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 0, BackgroundTransparency = 0 }):Play()
							task.spawn(function()
								local dots = 4
								repeat
									if dots <= 0 then dots = 4 end
									lbl.Text = ("Sleeping..."):sub(1, 12 - dots)
									task.wait(0.5)
									dots -= 1
								until done
								local tw = TweenService:Create(lbl, TweenInfo.new(1), { TextTransparency = 1, BackgroundTransparency = 1 })
								tw:Play()
								tw.Completed:Once(function() pcall(function() sg:Destroy() end) end)
							end)
							task.spawn(function()
								local introId = CUSTOM_AUDIO.GetEntryAsset({ File = "MIntroS.mp3", Url = "https://raw.githubusercontent.com/module-upvr/Others/refs/heads/main/MIntroS.mp3", Volume = 1.2 }, "__oldmafioso_intro")
								if introId then
									local s = Instance.new("Sound")
									s.Name = "__SCCutVoiceline"
									s.SoundId = introId
									s.Volume = 1.2
									s.Parent = SoundService
									s:Play()
									s.Ended:Once(function() pcall(function() s:Destroy() end) end)
									task.delay(10, function() pcall(function() s:Destroy() end) end)
								end
							end)
						end,
					} or nil,
					BehaviorScript = nil,
					BehaviorLoaded = true,
					CharName = charName,
					SourceCharName = charName,
					Category = categoryName,
				}
				pcall(function()
					local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
					local catFolder = skinsRoot and skinsRoot:FindFirstChild(categoryName)
					local charFolder = catFolder and catFolder:FindFirstChild(charName)
					local stale = charFolder and charFolder:FindFirstChild(entry.Id)
					if stale and stale:GetAttribute("BundledSkin") == true then
						stale:Destroy()
					end
				end)
				table.insert(charEntry.Skins, skinObj)
				added += 1
			end
		end
	end
	return added
end

local function getMergedConfigForSkin(category, charName, skinFolder)
	local isInst = typeof(skinFolder) == "Instance"
	if isInst and RigBuilderMod and type(RigBuilderMod.ResolveSkin) == "function" and type(RigBuilderMod.GetMergedConfig) == "function" then
		local okRes, resolved = pcall(RigBuilderMod.ResolveSkin, skinFolder)
		if okRes and resolved then
			local okCfg, merged = pcall(RigBuilderMod.GetMergedConfig, resolved)
			if okCfg and type(merged) == "table" then
				return merged, resolved
			end
		end
	end

	local baseCfg = safeRequire({ "Assets", category, charName, "Config" })
	local skinData = nil
	if type(skinFolder) == "table" then
		skinData = skinFolder
	elseif isInst then
		local skinCfg = skinFolder:FindFirstChild("Config")
		if skinCfg and skinCfg:IsA("ModuleScript") then
			local ok, res = pcall(require, skinCfg)
			if ok and type(res) == "table" then skinData = res end
		end
	end

	if UtilMod and type(UtilMod.CopyTable) == "function" and type(UtilMod.MergeTables) == "function" then
		local copy = baseCfg and UtilMod:CopyTable(baseCfg) or {}
		if skinData then
			copy = UtilMod:MergeTables(copy, skinData, { "DisplayName", "TextInteractions" })
		end
		return copy, nil
	end

	if type(baseCfg) == "table" and type(skinData) == "table" then
		local copy = IO.Copy(baseCfg)
		IO.Merge(copy, skinData)
		return copy, nil
	end

	return skinData or baseCfg or {}, nil
end

local function isJasonM3OrM4(skinData)
	if type(skinData) ~= "table" or not IO.IsJason(skinData) then return false end
	local idLow = skinData.IdLower or tostring(skinData.Id or ""):lower()
	local nameLow = skinData.NameLower or tostring(skinData.Name or ""):lower()
	for _, tok in ipairs({ "milestone75", "milestone100", "milestone3", "milestone4", "milestone 3", "milestone 4", "milestone iii", "milestone iv" }) do
		if idLow:find(tok, 1, true) or nameLow:find(tok, 1, true) then
			return true
		end
	end
	return false
end

local cachedDexterAudio = nil
local function getDexterChaseAudio()
	if cachedDexterAudio ~= nil then
		return cachedDexterAudio or nil
	end
	local dexterSkin = nil
	for _, entry in pairs(State.Index.Killers or {}) do
		for _, s in ipairs(entry.Skins or {}) do
			if (s.IdLower and s.IdLower:find("dexter", 1, true)) or (s.NameLower and s.NameLower:find("dexter", 1, true)) then
				dexterSkin = s
				break
			end
		end
		if dexterSkin then break end
	end
	local merged = nil
	if dexterSkin then
		merged = getMergedConfigForSkin(dexterSkin.Category, dexterSkin.SourceCharName, dexterSkin.Folder)
	else
		local killersRoot = resolvePath(ReplicatedStorage, { "Assets", "Skins", "Killers" })
		if killersRoot then
			for _, cf in ipairs(killersRoot:GetChildren()) do
				for _, sf in ipairs(cf:GetChildren()) do
					if sf.Name:lower():find("dexter", 1, true) then
						merged = getMergedConfigForSkin("Killers", cf.Name, sf)
						break
					end
				end
				if merged then break end
			end
		end
	end
	if type(merged) == "table" and type(merged.Sounds) == "table" and (merged.Sounds.TerrorRadiusThemes or merged.Sounds.ChaseTheme) then
		cachedDexterAudio = {
			TerrorRadiusThemes = merged.Sounds.TerrorRadiusThemes,
			ChaseTheme = merged.Sounds.ChaseTheme,
		}
		return cachedDexterAudio
	end
	cachedDexterAudio = false
	return nil
end

local function applyCustomChaseOverride(skinData, mergedCfg)
	if type(mergedCfg) ~= "table" or not isJasonM3OrM4(skinData) then return mergedCfg end
	local dex = getDexterChaseAudio()
	if not dex then return mergedCfg end
	local soundsCopy = {}
	if type(mergedCfg.Sounds) == "table" then
		for k, v in pairs(mergedCfg.Sounds) do
			soundsCopy[k] = v
		end
	end
	if dex.TerrorRadiusThemes ~= nil then
		soundsCopy.TerrorRadiusThemes = IO.Copy(dex.TerrorRadiusThemes)
	end
	if dex.ChaseTheme ~= nil then
		soundsCopy.ChaseTheme = IO.Copy(dex.ChaseTheme)
	end
	mergedCfg.Sounds = soundsCopy
	return mergedCfg
end


local EMBEDDED_BAD_RIG_TOKENS = {
	"camera", "letterbox", "outro", "victim", "misterbeast", "golem",
	"zombie", "pizzadelivery", "dispenser", "sentry", "turret", "spikerig",
	"falserig", "tentacle", "caperig", "wingsrig", "hairrig", "oldrig",
	"oldest", "previous", "sword", "rightarm", "jacket",
}

local function isValidCharacterRig(inst)
	if typeof(inst) ~= "Instance" or not inst:IsA("Model") then return false end
	local n = inst.Name:lower()
	if n:find("camera") or n:find("letterbox") or n:find("outro") or n:find("victim") then
		return false
	end
	return inst:FindFirstChild("HumanoidRootPart") ~= nil
		or inst:FindFirstChild("Torso") ~= nil
		or inst:FindFirstChild("UpperTorso") ~= nil
		or inst:FindFirstChild("Head") ~= nil
		or (inst:FindFirstChildOfClass("Humanoid") ~= nil and inst:FindFirstChildWhichIsA("BasePart") ~= nil)
end

local function isValidEmbeddedRig(inst)
	if not isValidCharacterRig(inst) then return false end
	local n = inst.Name:lower()
	if n == "old" or n == "older" then return false end
	for _, tok in ipairs(EMBEDDED_BAD_RIG_TOKENS) do
		if n:find(tok, 1, true) then
			return false
		end
	end
	return true
end

local function callWithTimeout(fn, timeout, ...)
	local done, ok, r1, r2 = false, false, nil, nil
	local args = { ... }
	task.spawn(function()
		ok, r1, r2 = pcall(fn, table.unpack(args))
		done = true
	end)
	local deadline = os.clock() + (timeout or CONFIG.BuilderTimeout)
	while not done and os.clock() < deadline do
		task.wait(0.03)
	end
	if not done then
		return false, "timeout", nil
	end
	return ok, r1, r2
end

local function ensureSkinBehavior(skinData)
	if not skinData then return nil end
	if skinData.BehaviorLoaded then
		return skinData.Behavior
	end
	skinData.BehaviorLoaded = true
	local behScript = skinData.BehaviorScript
	if behScript and behScript.ClassName == "ModuleScript" then
		local ok, res = pcall(require, behScript)
		if ok and type(res) == "table" then
			skinData.Behavior = res
		end
	end
	return skinData.Behavior
end

local function cacheSkinRig(cacheKey, rig, lifeModel)
	if not rig then return end
	if not State.RigCache[cacheKey] then
		table.insert(State.RigCacheOrder, cacheKey)
		if #State.RigCacheOrder > CONFIG.MaxRigCache then
			local oldestKey = table.remove(State.RigCacheOrder, 1)
			if oldestKey then
				local oldEntry = State.RigCache[oldestKey]
				if oldEntry and oldEntry.RigOwned and oldEntry.Rig then
					pcall(function() oldEntry.Rig:Destroy() end)
				end
				State.RigCache[oldestKey] = nil
			end
		end
	end
	local storedRig = rig
	local owned = false
	if storedRig.Parent == nil then
		owned = true
	else
		local okClone, cloned = pcall(function() return storedRig:Clone() end)
		if okClone and cloned then
			storedRig = cloned
			owned = true
		end
	end
	if RigBuilderMod and type(RigBuilderMod.SanitizeRig) == "function" then
		pcall(RigBuilderMod.SanitizeRig, storedRig)
	end
	State.RigCache[cacheKey] = { Rig = storedRig, LifeModel = lifeModel, RigOwned = owned }
	State.RigFailedCache[cacheKey] = nil
	return storedRig
end

local function waitForPreviewDescendants(rigModel, maxWait)
	local expected = rigModel:GetAttribute("PreviewDescendants")
	local deadline = os.clock() + (maxWait or CONFIG.DescendantsWait)
	if typeof(expected) == "number" and expected > 0 then
		while rigModel.Parent and #rigModel:GetDescendants() < expected and os.clock() < deadline do
			task.wait(0.05)
		end
	else
		local stableDeadline = math.min(deadline, os.clock() + 0.55)
		local lastCount = #rigModel:GetDescendants()
		while rigModel.Parent and os.clock() < stableDeadline do
			task.wait(0.08)
			local curCount = #rigModel:GetDescendants()
			if curCount == lastCount and (rigModel:FindFirstChild("Torso") or rigModel:FindFirstChild("UpperTorso") or rigModel:FindFirstChild("Head")) then
				break
			end
			lastCount = curCount
		end
	end
end

local function fetchRigFromServer(cacheKey, skinFolder, actorFolder, timeout)
	if PreviewRigsMod and type(PreviewRigsMod.RigCache) == "table" then
		local existing = PreviewRigsMod.RigCache[skinFolder]
		if existing and typeof(existing) == "Instance" and existing.Parent and isValidCharacterRig(existing) then
			return existing
		end
	end

	local budget = math.clamp(timeout or CONFIG.PreviewTimeout, 3, 10)
	local flight = State.InFlightRigs[cacheKey]
	if flight and not flight.Done and (os.clock() - flight.StartedAt) < budget then
		local deadline = os.clock() + math.max(1.5, budget - (os.clock() - flight.StartedAt))
		while not flight.Done and os.clock() < deadline do
			task.wait(0.04)
		end
		return flight.Rig
	end

	flight = { Done = false, Rig = nil, StartedAt = os.clock() }
	State.InFlightRigs[cacheKey] = flight

	task.spawn(function()
		local resultRig = nil
		local reasons = {}
		local overallDeadline = os.clock() + budget

		local function try(tag, fn, ...)
			local rem = overallDeadline - os.clock()
			if rem <= 0.25 then
				reasons[#reasons + 1] = tag .. ":budget"
				return nil
			end
			local per = math.min(2.6, rem)
			local ok, got = callWithTimeout(fn, per, ...)
			if not ok then
				reasons[#reasons + 1] = tag .. ":" .. tostring(got):sub(1, 36)
				return nil
			end
			if typeof(got) == "Instance" and got.ClassName == "Model" then
				waitForPreviewDescendants(got, math.min(CONFIG.DescendantsWait, math.max(0.4, overallDeadline - os.clock())))
				if isValidCharacterRig(got) then return got end
				reasons[#reasons + 1] = tag .. ":invalid rig"
			else
				reasons[#reasons + 1] = tag .. ":nil"
			end
			return nil
		end

		pcall(function()
			if PreviewRigsMod and type(PreviewRigsMod.Get) == "function" then
				resultRig = try("get", PreviewRigsMod.Get, skinFolder, actorFolder)
					or try("get:", PreviewRigsMod.Get, PreviewRigsMod, skinFolder)
					or try("get::", PreviewRigsMod.Get, PreviewRigsMod, skinFolder, actorFolder)
			end

			if not resultRig and NetworkMod and type(NetworkMod.FireServerConnection) == "function" then
				resultRig = try("server", function()
					return NetworkMod:FireServerConnection("RequestPreviewRig", "REMOTE_FUNCTION", skinFolder, actorFolder)
				end)
					or try("server1", function()
						return NetworkMod:FireServerConnection("RequestPreviewRig", "REMOTE_FUNCTION", skinFolder)
					end)
				if resultRig and PreviewRigsMod and type(PreviewRigsMod.RigCache) == "table" and not PreviewRigsMod.RigCache[skinFolder] then
					PreviewRigsMod.RigCache[skinFolder] = resultRig
				end
			end

			if not resultRig and RigBuilderMod and type(RigBuilderMod.GetRig) == "function" then
				resultRig = try("build", RigBuilderMod.GetRig, skinFolder, actorFolder)
					or try("build:", RigBuilderMod.GetRig, RigBuilderMod, skinFolder, actorFolder)
			end
		end)

		if not PreviewRigsMod and not NetworkMod then
			reasons[#reasons + 1] = "game modules not found"
		end
		State.RigReason[cacheKey] = (not resultRig) and table.concat(reasons, " | "):sub(1, 90) or nil

		if resultRig then
			pcall(cacheSkinRig, cacheKey, resultRig, nil)
		end

		flight.Rig = resultRig
		flight.Done = true
		if State.InFlightRigs[cacheKey] == flight then
			State.InFlightRigs[cacheKey] = nil
		end
	end)

	local deadline = os.clock() + budget + 0.2
	while not flight.Done and os.clock() < deadline do
		task.wait(0.04)
	end
	if not flight.Done then
		flight.Done = true
		if State.InFlightRigs[cacheKey] == flight then
			State.InFlightRigs[cacheKey] = nil
		end
	end
	return flight.Rig
end

local function findEmbeddedRig(container)
	if not container then return nil end
	for _, child in ipairs(container:GetChildren()) do
		if child.ClassName == "Model" and isValidEmbeddedRig(child) then
			return child
		end
	end
	for _, child in ipairs(container:GetChildren()) do
		if child.ClassName == "Folder" then
			for _, sub in ipairs(child:GetChildren()) do
				if sub.ClassName == "Model" and isValidEmbeddedRig(sub) then
					return sub
				end
			end
		end
	end
	return nil
end

IO.WEAPON_WORDS = { "machete", "knife", "cleaver", "butcher", "blade", "sword", "weapon", "axe", "chainsaw" }

function IO.NameHas(name, list)
	local low = tostring(name):lower()
	for _, w in ipairs(list) do
		if low:find(w, 1, true) then return true end
	end
	return false
end

function IO.MeshSig(part)
	if part:IsA("MeshPart") then
		return part.MeshId ~= "" and part.MeshId or nil
	end
	local sm = part:FindFirstChildWhichIsA("SpecialMesh")
	if sm and sm.MeshId ~= "" then return sm.MeshId end
	return nil
end

function IO.IsWeaponPart(part, root)
	local p = part
	while p and p ~= root do
		if IO.NameHas(p.Name, IO.WEAPON_WORDS) then return true end
		p = p.Parent
	end
	return false
end

IO.DEFAULT_WEAPON_MESHES = {
	blade = { ["441575918"] = true, ["7646465101185"] = true },
	chainsaw = { ["2766469"] = true, ["116854686289640"] = true },
}
IO.WeaponSeen = { blade = {}, chainsaw = {} }
IO.LEARN_AFTER = 3

function IO.WeaponScope(skinData)
	if type(skinData) ~= "table" then return false end
	local c = tostring(skinData.SourceCharName or ""):lower()
	return c == "jason" or c == "slasher"
end

IO.NO_WEAPON_IDS = { "insanestreamerslasher" }

IO.HIDE_DEFAULT_KINDS = {
	whitepumpkinjason = { chainsaw = true },
	homerunnerslasher = { chainsaw = true },
	xdslasher = { chainsaw = true },
}

IO.FORCE_HIDE = {
	xdslasher = {
		meshes = { ["116854686289640"] = true, ["7646465101185"] = true, ["76464656101185"] = true },
		names = { "machete" },
	},
	subject0 = { names = { "machete", "chainsaw" } },
	deepsleep = { names = { "machete", "chainsaw" } },
	["67slasher"] = { names = { "machete", "chainsaw" } },
}

function IO.ForcedMeshes(skinData)
	if type(skinData) ~= "table" then return nil end
	local cached = skinData.ForceRule
	if cached ~= nil then return cached or nil end
	local idLow = tostring(skinData.IdLower or skinData.Id or ""):lower()
	local found = false
	for key, rule in pairs(IO.FORCE_HIDE) do
		if idLow:find(key, 1, true) then
			found = rule
			break
		end
	end
	skinData.ForceRule = found
	return found or nil
end

function IO.IsForcedMeshPart(part, skinData)
	local rule = IO.ForcedMeshes(skinData)
	if not rule or typeof(part) ~= "Instance" or not part:IsA("BasePart") then return false end
	if rule.meshes then
		local sig = IO.MeshSig(part)
		local digits = sig and tostring(sig):match("(%d+)$")
		if digits ~= nil and rule.meshes[digits] == true then return true end
	end
	if rule.names then
		local low = part.Name:lower()
		for _, w in ipairs(rule.names) do
			if low:find(w, 1, true) then return true end
		end
	end
	return false
end

function IO.ForcedKinds(skinData)
	local idLow = tostring(skinData.IdLower or skinData.Id or ""):lower()
	for key, kinds in pairs(IO.HIDE_DEFAULT_KINDS) do
		if idLow:find(key, 1, true) then return kinds end
	end
	return {}
end

function IO.NoWeapon(skinData)
	local idLow = tostring(skinData.IdLower or skinData.Id or ""):lower()
	for _, key in ipairs(IO.NO_WEAPON_IDS) do
		if idLow:find(key, 1, true) then return true end
	end
	return false
end

function IO.WeaponKind(part, root)
	local p = part
	while p and p ~= root do
		local low = p.Name:lower()
		if low:find("chainsaw", 1, true) then return "chainsaw" end
		p = p.Parent
	end
	return "blade"
end

function IO.HidePart(d)
	pcall(function()
		d:SetAttribute("__SCDW", true)
		d.Transparency = 1
		d.LocalTransparencyModifier = 1
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		for _, c in ipairs(d:GetDescendants()) do
			if c:FindFirstAncestorWhichIsA("BasePart") == d then
				if c:IsA("Decal") or c:IsA("Texture") then
					c.Transparency = 1
				elseif c:IsA("ParticleEmitter") or c:IsA("Trail") or c:IsA("Beam") or c:IsA("Light") then
					c.Enabled = false
				elseif c:IsA("SurfaceAppearance") then
					c:Destroy()
				end
			end
		end
	end)
end

function IO.PurgeDefaultWeapon(rig, skinData)
	if not rig or not IO.WeaponScope(skinData) then return 0 end
	local skinId = tostring(skinData.Id or "?")
	local noWeapon = IO.NoWeapon(skinData)
	local forced = IO.ForcedKinds(skinData)

	local parts = {}
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("BasePart") and IO.IsWeaponPart(d, rig) then
			local sig = IO.MeshSig(d)
			parts[#parts + 1] = {
				Part = d,
				Kind = IO.WeaponKind(d, rig),
				Digits = sig and tostring(sig):match("(%d+)$") or nil,
			}
		end
	end

	for _, e in ipairs(parts) do
		if e.Digits then
			local seen = IO.WeaponSeen[e.Kind]
			seen[e.Digits] = seen[e.Digits] or {}
			seen[e.Digits][skinId] = true
		end
	end
	local function isDefaultMesh(kind, digits)
		if not digits then return false end
		if IO.DEFAULT_WEAPON_MESHES[kind][digits] then return true end
		local n = 0
		for _ in pairs(IO.WeaponSeen[kind][digits] or {}) do n += 1 end
		return n >= IO.LEARN_AFTER
	end

	local others = { blade = 0, chainsaw = 0 }
	local defaults = { blade = 0, chainsaw = 0 }
	local realOthers = { blade = 0, chainsaw = 0 }
	for _, e in ipairs(parts) do
		e.Default = isDefaultMesh(e.Kind, e.Digits)
		if e.Default then
			defaults[e.Kind] += 1
		else
			others[e.Kind] += 1
			local d = e.Part
			local sz = d.Size
			if math.max(sz.X, sz.Y, sz.Z) >= 1.5 then
				realOthers[e.Kind] += 1
			end
		end
	end

	local anyKept = false
	for _, e in ipairs(parts) do
		e.Hide = noWeapon
			or (e.Default and forced[e.Kind] == true)
			or (e.Default and realOthers[e.Kind] > 0 and others[e.Kind] >= defaults[e.Kind])
		if not e.Hide then anyKept = true end
	end
	if not noWeapon and #parts > 0 and not anyKept then
		for _, e in ipairs(parts) do e.Hide = false end
	end

	local removed = 0
	for _, e in ipairs(parts) do
		local d = e.Part
		if e.Hide and d.Parent then
			IO.HidePart(d)
			removed += 1
		end
	end
	if IO.ForcedMeshes(skinData) then
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("BasePart") and not d:GetAttribute("__SCDW") and IO.IsForcedMeshPart(d, skinData) then
				IO.HidePart(d)
				removed += 1
			end
		end
	end
	return removed
end

local function resolveLifeAppearance(skinData, lifeIndex)
	if type(skinData) ~= "table" then return nil end
	local idx = lifeIndex or 1
	local cfg = skinData.Config
	local lifeList = nil
	if type(cfg) == "table" then
		lifeList = cfg.LifeAppearances or (type(cfg.Instances) == "table" and cfg.Instances.LifeAppearances)
	end
	if type(lifeList) == "table" then
		local item = lifeList[idx] or lifeList[1]
		if typeof(item) == "Instance" then
			if item.ClassName == "Folder" then
				item = item:GetChildren()[1]
			end
			if item and item.ClassName == "Model" then
				return item
			end
		end
	end
	if typeof(skinData.Folder) == "Instance" then
		local cfgMod = skinData.Folder:FindFirstChild("Config")
		if cfgMod then
			local direct = cfgMod:FindFirstChild("Life" .. tostring(idx)) or cfgMod:FindFirstChild("Life1")
			if direct and direct:IsA("Model") then
				return direct
			end
		end
	end
	return nil
end

local function applyLifeAppearanceSafe(rig, lifeModel)
	if not rig or typeof(lifeModel) ~= "Instance" then return false end

	local prev = rig:FindFirstChild("__SCLifeAppearance")
	if prev then pcall(function() prev:Destroy() end) end

	local beforeCount = #rig:GetDescendants()
	if RigBuilderMod and type(RigBuilderMod.ApplyLifeAppearance) == "function" then
		pcall(RigBuilderMod.ApplyLifeAppearance, rig, lifeModel)
	end

	-- Verify whether ApplyLifeAppearance actually attached visible parts
	local hasVisible = false
	if #rig:GetDescendants() > beforeCount then
		for _, d in ipairs(rig:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Name ~= "VisibilityDetector" and d.Transparency < 0.92 then
				hasVisible = true
				break
			end
		end
	end
	if hasVisible then return true end

	-- Manual fallback: clone lifeModel and weld each matching limb to the rig's R6 base limbs
	local okC, lifeClone = pcall(function() return lifeModel:Clone() end)
	if not okC or not lifeClone then return false end
	lifeClone.Name = "__SCLifeAppearance"

	for _, d in ipairs(lifeClone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end

	local limbNames = { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
	for _, nm in ipairs(limbNames) do
		local rigLimb = rig:FindFirstChild(nm)
		local lifeLimb = lifeClone:FindFirstChild(nm)
		if rigLimb and rigLimb:IsA("BasePart") and lifeLimb and lifeLimb:IsA("BasePart") then
			local delta = rigLimb.CFrame * lifeLimb.CFrame:Inverse()
			lifeLimb.CFrame = rigLimb.CFrame
			for _, sub in ipairs(lifeLimb:GetDescendants()) do
				if sub:IsA("BasePart") then
					sub.CFrame = delta * sub.CFrame
				end
			end
			local w = Instance.new("Weld")
			w.Name = "LifeWeld_" .. nm
			w.Part0 = rigLimb
			w.Part1 = lifeLimb
			w.C0 = CFrame.new()
			w.C1 = CFrame.new()
			w.Parent = lifeLimb
		end
	end

	lifeClone.Parent = rig
	return true
end

local function getSkinRig3D(skinData, opts)
	if not skinData then return nil, nil, false end
	opts = opts or {}
	local cacheKey = skinData.Category .. "/" .. skinData.SourceCharName .. "/" .. skinData.Id

	if not opts.ForceRetry then
		local cached = State.RigCache[cacheKey]
		if cached and cached.Rig and typeof(cached.Rig) == "Instance" and cached.Rig:FindFirstChildWhichIsA("BasePart", true) then
			return cached.Rig, cached.LifeModel, false
		end
		local failedUntil = State.RigFailedCache[cacheKey]
		if failedUntil and os.clock() < failedUntil then
			local actorFolder = resolvePath(ReplicatedStorage, { "Assets", skinData.Category, skinData.SourceCharName })
				or resolvePath(ReplicatedStorage, { "Assets", skinData.Category, skinData.CharName })
			local fb = (opts.AllowBaseFallback ~= false and not IO.IsJason(skinData)) and findEmbeddedRig(actorFolder) or nil
			return fb, nil, true
		end
	else
		State.RigFailedCache[cacheKey] = nil
	end

	if skinData.BundledKey and not skinData.Folder then
		local builtRig = BUNDLED_SKINS.BuildRig(skinData.BundledKey)
		if builtRig and isValidCharacterRig(builtRig) then
			local stored = cacheSkinRig(cacheKey, builtRig, nil)
			return stored or builtRig, nil, false
		end
	end

	local actorFolder = resolvePath(ReplicatedStorage, { "Assets", skinData.Category, skinData.SourceCharName })
		or resolvePath(ReplicatedStorage, { "Assets", skinData.Category, skinData.CharName })

	if PreviewRigsMod and type(PreviewRigsMod.RigCache) == "table" and skinData.Folder then
		local gameCached = PreviewRigsMod.RigCache[skinData.Folder]
		if gameCached and typeof(gameCached) == "Instance" and gameCached.Parent and isValidCharacterRig(gameCached) then
			local life = resolveLifeAppearance(skinData)
			local stored = cacheSkinRig(cacheKey, gameCached, life)
			return stored or gameCached, life, false
		end
	end

	local embedded = findEmbeddedRig(skinData.Folder)
	if embedded then
		local life = resolveLifeAppearance(skinData)
		local stored = cacheSkinRig(cacheKey, embedded, life)
		return stored or embedded, life, false
	end

	if skinData.Folder then
		local gotServer = fetchRigFromServer(cacheKey, skinData.Folder, actorFolder, opts.Timeout or CONFIG.PreviewTimeout)
		if gotServer and isValidCharacterRig(gotServer) then
			local life = resolveLifeAppearance(skinData)
			local stored = cacheSkinRig(cacheKey, gotServer, life)
			return stored or gotServer, life, false
		end
	end

	do
		local beh = ensureSkinBehavior(skinData)
		if beh and type(beh.GetRig) == "function" then
			local info = {
				Folder = actorFolder,
				SkinFolder = skinData.Folder,
				ActorName = skinData.SourceCharName,
				ActorSkin = skinData.Id,
				Config = skinData.Config or {},
				Behavior = beh,
			}
			local okRig, gotRig = callWithTimeout(beh.GetRig, CONFIG.BuilderTimeout, beh, info)
			if okRig and isValidCharacterRig(gotRig) then
				local stored = cacheSkinRig(cacheKey, gotRig, nil)
				return stored or gotRig, nil, false
			end
		end
	end

	State.RigFailedCache[cacheKey] = os.clock() + CONFIG.FailedCacheTTL

	if opts.AllowBaseFallback ~= false then
		local fallbackRig = (not IO.IsJason(skinData)) and findEmbeddedRig(actorFolder) or nil
		if fallbackRig then
			return fallbackRig, nil, true
		end
		local prefix = skinData.Category .. "/" .. skinData.SourceCharName .. "/"
		for key, entry in pairs(State.RigCache) do
			if key:sub(1, #prefix) == prefix and entry.Rig and entry.Rig:FindFirstChildWhichIsA("BasePart", true) then
				return entry.Rig, entry.LifeModel, true
			end
		end
		if PreviewRigsMod and type(PreviewRigsMod.RigCache) == "table" and skinData.Folder then
			for folder, rig in pairs(PreviewRigsMod.RigCache) do
				if typeof(folder) == "Instance" and folder.Parent == skinData.Folder.Parent
					and typeof(rig) == "Instance" and rig.Parent and isValidCharacterRig(rig) then
					return rig, nil, true
				end
			end
		end
	end

	return nil, nil, false
end

local function scanCategory(folder, categoryName, targetTable, onProgress)
	if not folder then return 0 end
	local total, step = 0, 0

	for _, charFolder in ipairs(folder:GetChildren()) do
		if charFolder.ClassName == "Folder" then
			local sourceCharName = charFolder.Name
			if isExcludedChar(sourceCharName) then
				continue
			end
			-- This build is intentionally limited to Content Creator Noli only.
			if canonicalCharName(sourceCharName) ~= "noli" then
				continue
			end

			local isJason = sourceCharName:lower() == "jason"
			local displayCharName = isJason and "Slasher" or sourceCharName

			local charEntry = targetTable[displayCharName]
			if not charEntry then
				local baseIcon = ""
				local baseCfg = safeRequire({ "Assets", categoryName, displayCharName, "Config" })
				if type(baseCfg) == "table" then
					local rawImg = baseCfg.RenderImage or baseCfg.Icon or baseCfg.Image
					if type(rawImg) == "string" and rawImg ~= "" then
						baseIcon = rawImg
					end
				end
				charEntry = { Name = displayCharName, Icon = baseIcon, Skins = {} }
				targetTable[displayCharName] = charEntry
			end

			for _, skinFolder in ipairs(charFolder:GetChildren()) do
				if skinFolder:GetAttribute("__SC_CCNoliAlias") then
					continue
				end
				if skinFolder:GetAttribute("__SCMirroredJason") then
					continue
				end
				step += 1
				local cfgData = nil
				local cfgScript = skinFolder:FindFirstChild("Config")
				if cfgScript and cfgScript.ClassName == "ModuleScript" then
					local ok, res = pcall(require, cfgScript)
					if ok and type(res) == "table" then cfgData = res end
				end

				local rawDisplayName = (cfgData and (cfgData.DisplayName or cfgData.Name)) or skinFolder.Name
				if isExcludedSkin(skinFolder.Name, rawDisplayName, displayCharName) then
					if step % CONFIG.YieldEvery == 0 then
						if onProgress then onProgress(total) end
						task.wait()
					end
					continue
				end
				if not isCCNoliInventoryTarget({
					CharName = displayCharName,
					SourceCharName = sourceCharName,
					Id = skinFolder.Name,
					Name = rawDisplayName,
				}) then
					if step % CONFIG.YieldEvery == 0 then
						if onProgress then onProgress(total) end
						task.wait()
					end
					continue
				end

				local displayName = tostring(rawDisplayName)
				if isJason and not displayName:lower():find("jason", 1, true) then
					displayName = displayName .. " (Jason)"
				end

				local desc = (cfgData and (cfgData.Quote or cfgData.Description)) or ""
				local img = (cfgData and (cfgData.RenderImage or cfgData.Icon or cfgData.Image)) or ""

				local skinObj = {
					Id = skinFolder.Name,
					Name = displayName,
					NameLower = displayName:lower(),
					IdLower = skinFolder.Name:lower(),
					Quote = tostring(desc),
					Image = tostring(img),
					Folder = skinFolder,
					Config = cfgData,
					Behavior = nil,
					BehaviorScript = skinFolder:FindFirstChild("Behavior"),
					BehaviorLoaded = false,
					CharName = displayCharName,
					SourceCharName = sourceCharName,
					Category = categoryName,
				}

				table.insert(charEntry.Skins, skinObj)
				total += 1
				if charEntry.Icon == "" and skinObj.Image ~= "" and not isJason then
					charEntry.Icon = skinObj.Image
				end

				if step % CONFIG.YieldEvery == 0 then
					if onProgress then onProgress(total) end
					task.wait()
				end
			end
		end
	end

	-- Bundled skins are intentionally not loaded in this Content Creator Noli-only build.
	-- total += BUNDLED_SKINS.Inject(targetTable, categoryName)

	for charName, entry in pairs(targetTable) do
		if #entry.Skins == 0 then
			targetTable[charName] = nil
		else
			table.sort(entry.Skins, function(a, b) return a.Name:lower() < b.Name:lower() end)
		end
	end

	return total
end

local RENDER_STEP_NAME = "ForsakenSC_VisualSync"

local function clearExtraHandRigs()
	for _, entry in ipairs(State.ExtraHandRigs) do
		if entry.Track then
			pcall(function() entry.Track:Stop(0) end)
		end
		if entry.Model and entry.Model.Parent then
			pcall(function() entry.Model:Destroy() end)
		end
	end
	table.clear(State.ExtraHandRigs)
end

local function destroyLocalVictimRig()
	if State.VictimWatcherConns then
		for _, c in ipairs(State.VictimWatcherConns) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(State.VictimWatcherConns)
	end
	if State.LocalVictimRig then
		pcall(function() State.LocalVictimRig:Destroy() end)
		State.LocalVictimRig = nil
	end
	for part in pairs(State.HiddenVictimParts) do
		if part and part.Parent then
			pcall(function() part.LocalTransparencyModifier = 0 end)
		end
	end
	table.clear(State.HiddenVictimParts)
	for decal, origTrans in pairs(State.HiddenVictimDecals) do
		if decal and decal.Parent then
			pcall(function() decal.Transparency = origTrans end)
		end
	end
	table.clear(State.HiddenVictimDecals)
	if State.HiddenVictimEnabled then
		for inst, origEn in pairs(State.HiddenVictimEnabled) do
			if inst and inst.Parent then
				pcall(function() inst.Enabled = origEn end)
			end
		end
		table.clear(State.HiddenVictimEnabled)
	end
end

local function extractExecutionConfigs(mergedCfg)
	local anims = mergedCfg and mergedCfg.Animations
	if type(anims) ~= "table" then return {} end
	local result = {}
	local visited = {}

	local function scan(tbl, prefix, depth)
		if type(tbl) ~= "table" or visited[tbl] or depth > 5 then return end
		visited[tbl] = true
		for k, v in pairs(tbl) do
			local ks = tostring(k)
			local kl = ks:lower()
			if kl ~= "introduction" and kl ~= "victory" and kl ~= "intro" and kl ~= "outro" and type(v) == "table" then
				local fullKey = (prefix ~= "" and (prefix .. "." .. ks)) or ks
				local killerId = normalizeAssetId(v.KillerRig or v.Killer or v.AttackerRig)
				local playerId = normalizeAssetId(v.PlayerRig or v.VictimRig or v.SurvivorRig or v.TargetRig or v.Victim)
				if killerId and playerId then
					local offsetCF = typeof(v.PlayerCFrameOffset) == "CFrame" and v.PlayerCFrameOffset
						or (typeof(v.VictimCFrameOffset) == "CFrame" and v.VictimCFrameOffset)
						or CFrame.new()
					result[fullKey] = {
						Key = fullKey,
						KillerId = killerId,
						PlayerId = playerId,
						Offset = offsetCF,
						IsExec = fullKey:lower():find("execution", 1, true) ~= nil,
					}
				else
					scan(v, fullKey, depth + 1)
				end
			end
		end
	end

	scan(anims, "", 1)
	return result
end

local function findNearestExecutionVictim(killerChar, killerHRP, origPlayerIds)
	local bestChar, bestDist = nil, 18
	local wsPlayers = workspace:FindFirstChild("Players")
	local survivors = wsPlayers and wsPlayers:FindFirstChild("Survivors")

	local candidates = {}
	if survivors then
		for _, c in ipairs(survivors:GetChildren()) do
			if c:IsA("Model") and c ~= killerChar then
				table.insert(candidates, c)
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Character and p.Character ~= killerChar then
			table.insert(candidates, p.Character)
		end
	end

	if origPlayerIds and next(origPlayerIds) then
		for _, c in ipairs(candidates) do
			local hum = c:FindFirstChildOfClass("Humanoid")
			local anim = hum and hum:FindFirstChildOfClass("Animator")
			if anim then
				for _, tr in ipairs(anim:GetPlayingAnimationTracks()) do
					local id = tr.Animation and normalizeAssetId(tr.Animation.AnimationId)
					if id and origPlayerIds[id] then
						return c
					end
				end
			end
		end
	end

	for _, c in ipairs(candidates) do
		local hrp = c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("Torso") or c:FindFirstChild("UpperTorso")
		if hrp and hrp:IsA("BasePart") then
			local d = (hrp.Position - killerHRP.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestChar = c
			end
		end
	end
	return bestChar
end

local function spawnLocalExecutionVictim(victimChar, killerHRP, execData, killerTrack)
	destroyLocalVictimRig()
	if not victimChar or not victimChar.Parent or not execData or not execData.PlayerId then return nil end

	local prevArch = victimChar.Archivable
	victimChar.Archivable = true
	local okClone, vClone = pcall(function() return victimChar:Clone() end)
	victimChar.Archivable = prevArch
	if not okClone or not vClone then return nil end

	vClone.Name = "__SkinChangerLocalVictim"
	for _, d in ipairs(vClone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			if d.Name:lower():find("hitbox") then
				d:Destroy()
			else
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
			end
		end
	end

	local vHRP = vClone:FindFirstChild("HumanoidRootPart") or vClone:FindFirstChild("Torso") or vClone:FindFirstChild("UpperTorso")
	if not vHRP then
		vClone:Destroy()
		return nil
	end
	vClone.PrimaryPart = vHRP
	vHRP.Anchored = true

	local vHum = vClone:FindFirstChildOfClass("Humanoid")
	if not vHum then
		vHum = Instance.new("Humanoid")
		vHum.Parent = vClone
	end
	vHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	vHum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	vHum.PlatformStand = true
	vHum.AutoRotate = false
	vHum.EvaluateStateMachine = false

	local vAnimator = vHum:FindFirstChildOfClass("Animator")
	if not vAnimator then
		vAnimator = Instance.new("Animator")
		vAnimator.Parent = vHum
	end

	State.HiddenVictimEnabled = State.HiddenVictimEnabled or setmetatable({}, { __mode = "k" })
	State.VictimWatcherConns = State.VictimWatcherConns or {}

	local function hideVictimInst(d)
		if d:IsA("BasePart") then
			State.HiddenVictimParts[d] = true
			pcall(function() d.LocalTransparencyModifier = 1 end)
		elseif d:IsA("Decal") or d:IsA("Texture") then
			if State.HiddenVictimDecals[d] == nil then
				State.HiddenVictimDecals[d] = d.Transparency
			end
			pcall(function() d.Transparency = 1 end)
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Highlight") or VFX_CLASSES[d.ClassName] then
			if State.HiddenVictimEnabled[d] == nil then
				State.HiddenVictimEnabled[d] = d.Enabled
			end
			pcall(function() d.Enabled = false end)
		end
	end

	for _, d in ipairs(victimChar:GetDescendants()) do
		hideVictimInst(d)
	end
	table.insert(State.VictimWatcherConns, victimChar.DescendantAdded:Connect(hideVictimInst))

	local victimNameLow = victimChar.Name:lower()
	local function watchRagdollContainer(container)
		if not container then return end
		table.insert(State.VictimWatcherConns, container.ChildAdded:Connect(function(ch)
			if ch == vClone or not ch:IsA("Model") then return end
			local nl = ch.Name:lower()
			if nl:find("ragdoll", 1, true) or nl == victimNameLow or nl:find(victimNameLow, 1, true) then
				local rp = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Torso") or ch:FindFirstChildWhichIsA("BasePart")
				if not rp or not killerHRP or not killerHRP.Parent or (rp.Position - killerHRP.Position).Magnitude <= 30 then
					for _, d in ipairs(ch:GetDescendants()) do hideVictimInst(d) end
					table.insert(State.VictimWatcherConns, ch.DescendantAdded:Connect(hideVictimInst))
				end
			end
		end))
	end
	watchRagdollContainer(workspace)
	watchRagdollContainer(workspace:FindFirstChild("Ragdolls"))
	watchRagdollContainer(workspace:FindFirstChild("Misc"))

	vClone.Parent = workspace.CurrentCamera or workspace
	local offsetCF = execData.Offset or CFrame.new()
	vClone:PivotTo(killerHRP.CFrame * offsetCF)
	State.LocalVictimRig = vClone

	local animObj = Instance.new("Animation")
	animObj.AnimationId = execData.PlayerId
	local okLoad, vTrack = pcall(function() return vAnimator:LoadAnimation(animObj) end)
	if okLoad and vTrack then
		vTrack.Priority = Enum.AnimationPriority.Action4
		vTrack.Looped = false
		vTrack:Play(0, 1, killerTrack and killerTrack.Speed or 1)
		if killerTrack and killerTrack.TimePosition > 0 then
			pcall(function() vTrack.TimePosition = killerTrack.TimePosition end)
		end
	end

	return {
		Rig = vClone,
		HRP = vHRP,
		Offset = offsetCF,
		Track = vTrack,
		KillerTrack = killerTrack,
	}
end

local function destroyLocalRig()
	pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP_NAME) end)
	clearExtraHandRigs()
	destroyLocalVictimRig()

	for _, tr in pairs(State.LocalRigTracks) do
		pcall(function() tr:Stop(0) end)
	end
	table.clear(State.LocalRigTracks)
	local cam = workspace.CurrentCamera
	if cam then
		for _, c in ipairs(cam:GetChildren()) do
			if c.Name == "__SkinChangerLocalRig" then
				pcall(function() c:Destroy() end)
			end
		end
	end

	if State.LocalRig then
		pcall(function() State.LocalRig:Destroy() end)
		State.LocalRig = nil
	end
end

local function restoreRealCharacterVisibility()
	for part in pairs(State.HiddenRealParts) do
		if part and part.Parent then
			pcall(function() part.LocalTransparencyModifier = 0 end)
		end
	end
	table.clear(State.HiddenRealParts)

	for part, origTrans in pairs(State.HiddenRealHeadParts) do
		if part and part.Parent then
			pcall(function() part.Transparency = origTrans end)
		end
	end
	table.clear(State.HiddenRealHeadParts)

	for decal, origTrans in pairs(State.HiddenRealDecals) do
		if decal and decal.Parent then
			pcall(function() decal.Transparency = origTrans end)
		end
	end
	table.clear(State.HiddenRealDecals)

	for gui, origEnabled in pairs(State.HiddenRealGuis) do
		if gui and gui.Parent then
			pcall(function() gui.Enabled = origEnabled end)
		end
	end
	table.clear(State.HiddenRealGuis)

	for vfx, saved in pairs(State.HiddenRealVFX) do
		if vfx and vfx.Parent then
			pcall(function()
				if type(saved) == "table" then
					vfx.Enabled = saved.Enabled
					if saved.Transparency ~= nil then
						vfx.Transparency = saved.Transparency
					end
				else
					vfx.Enabled = saved
				end
			end)
		end
	end
	table.clear(State.HiddenRealVFX)
end

local PROP_KEYWORDS = {
	"gun", "flintlock", "revolver", "pistol", "rifle", "sniper", "blaster", "weapon",
	"coin", "sword", "dagger", "knife", "machete", "chainsaw", "pizza", "chicken",
	"cola", "medkit", "burger", "potion", "staff", "wand", "hammer", "wrench",
	"spray", "skateboard", "sk8", "board", "crystal", "pitch", "pitchfork", "axe",
	"hatchet", "pickaxe", "shard",
}

local function isDynamicPropName(name)
	local low = name:lower()
	for _, kw in ipairs(PROP_KEYWORDS) do
		if low:find(kw, 1, true) then
			return true
		end
	end
	return false
end

local DYNAMIC_PART_SKIP = {
	humanoidrootpart = true, head = true, torso = true, uppertorso = true, lowertorso = true,
	["left arm"] = true, ["right arm"] = true, ["left leg"] = true, ["right leg"] = true,
	leftupperarm = true, leftlowerarm = true, lefthand = true,
	rightupperarm = true, rightlowerarm = true, righthand = true,
	leftupperleg = true, leftlowerleg = true, leftfoot = true,
	rightupperleg = true, rightlowerleg = true, rightfoot = true,
}

local DYNAMIC_GENERIC_NAMES = {
	part = true, handle = true, meshpart = true, mesh = true, union = true,
	wedge = true, block = true, cylinder = true, sphere = true, base = true, main = true,
}

local function isNarratorVoidstarArtifact(inst, skinData)
	if not isNarratorSkin(skinData) then return false end
	local n = inst.Name:lower()
	local p = inst.Parent and inst.Parent.Name:lower() or ""
	if n:find("voidstar", 1, true) or p:find("voidstar", 1, true) then
		return true
	end
	if inst:IsA("BasePart") or inst:IsA("SpecialMesh") or VFX_CLASSES[inst.ClassName] then
		if (n:find("star", 1, true) and n:find("void", 1, true)) or (p:find("star", 1, true) and p:find("void", 1, true)) then
			return true
		end
	end
	return false
end

local COSMETIC_KEYWORDS = {
	"hat", "hair", "helmet", "visor", "mask", "goggle", "glass", "shade",
	"headphone", "earphone", "hood", "cape", "cloak", "scarf", "crown",
	"horn", "wing", "tail", "ear", "armor", "vest", "collar", "bandana",
	"headband", "beret", "beanie", "fedora", "halo", "necklace", "choker",
	"backpack", "pouch", "strap", "belt", "pauldron", "shoulder", "sleeve",
	"glove", "boot", "shoe", "accessory", "acc", "bowtie", "tie", "ribbon",
	"antler", "earring", "piercing", "eyepatch", "monocle", "beard", "mustache",
}

local function isRealAccessoryOrCosmetic(inst, rootChar)
	if not inst then return false end
	if inst:IsA("Accoutrement") or inst:FindFirstAncestorWhichIsA("Accoutrement") ~= nil then
		return true
	end
	local cur = inst
	for _ = 1, 4 do
		if not cur or cur == rootChar then break end
		local nl = cur.Name:lower()
		for i = 1, #COSMETIC_KEYWORDS do
			if nl:find(COSMETIC_KEYWORDS[i], 1, true) then
				return true
			end
		end
		cur = cur.Parent
	end
	return false
end

local function hideRealInstance(inst, keepPropSet, skinData, isLate)
	if IO.IsJason(skinData) then isLate = false end
	if skinData and canonicalCharName(skinData.CharName) == "azure" and not AZURE_GOLEM.Active then
		local curG = inst
		for _ = 1, 5 do
			if not curG then break end
			local gnl = curG.Name:lower()
			if gnl == "misterbeast" or gnl:find("golem", 1, true) then
				return
			end
			curG = curG.Parent
		end
	end
	if IO.IsForcedMeshPart(inst, skinData) then
		State.HiddenRealParts[inst] = true
		inst.LocalTransparencyModifier = 1
		return
	end
	local isCosmetic = isRealAccessoryOrCosmetic(inst)
	if isCosmetic then
		isLate = false
	end
	local function isRealFaceLike(obj)
		local cur = obj
		for _ = 1, 4 do
			if not cur then break end
			local nl = cur.Name:lower()
			if nl == "face" or nl:find("face", 1, true) or nl:find("expr", 1, true) or nl:find("mouth", 1, true) or nl:find("eye", 1, true) then
				return true
			end
			if cur:IsA("BasePart") and nl == "head" then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	local isFace = isRealFaceLike(inst)
	if not isCosmetic and not isFace and keepPropSet and (keepPropSet[inst] or (inst.Parent and keepPropSet[inst.Parent])) then
		return
	end
	if isNarratorVoidstarArtifact(inst, skinData) or (skinData and canonicalCharName(skinData.CharName) == "noli" and (inst.Name:lower():find("voidstar", 1, true) or (inst.Parent and inst.Parent.Name:lower():find("voidstar", 1, true)))) then
		if inst:IsA("BasePart") then
			State.HiddenRealParts[inst] = true
			inst.LocalTransparencyModifier = 1
			table.insert(State.ActiveConnections, inst:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
				if inst and inst.Parent and inst.LocalTransparencyModifier ~= 1 then
					inst.LocalTransparencyModifier = 1
				end
			end))
		elseif inst.ClassName == "Decal" or inst.ClassName == "Texture" then
			if State.HiddenRealDecals[inst] == nil then
				State.HiddenRealDecals[inst] = inst.Transparency
			end
			inst.Transparency = 1
		elseif VFX_CLASSES[inst.ClassName] then
			if State.HiddenRealVFX[inst] == nil then
				local isSeq = inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail")
				State.HiddenRealVFX[inst] = isSeq and { Enabled = inst.Enabled, Transparency = inst.Transparency } or inst.Enabled
			end
			inst.Enabled = false
			if inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") then
				inst.Transparency = INVIS_NUM_SEQ
			end
		end
		return
	end

	if inst:IsA("BasePart") then
		if inst.Name == "Head" then
			if State.HiddenRealHeadParts[inst] == nil then
				State.HiddenRealHeadParts[inst] = inst.Transparency
			end
			if inst.Transparency ~= 1 then
				inst.Transparency = 1
			end
		else
			State.HiddenRealParts[inst] = true
			if inst.LocalTransparencyModifier ~= 1 then
				inst.LocalTransparencyModifier = 1
			end
		end
	elseif inst.ClassName == "Decal" or inst.ClassName == "Texture" then
		if isLate and not isRealFaceLike(inst) then return end
		if State.HiddenRealDecals[inst] == nil then
			State.HiddenRealDecals[inst] = inst.Transparency
		end
		inst.Transparency = 1
	elseif inst.ClassName == "SurfaceGui" then
		if State.HiddenRealGuis[inst] == nil then
			State.HiddenRealGuis[inst] = inst.Enabled
		end
		inst.Enabled = false
	elseif inst.ClassName == "BillboardGui" and isRealFaceLike(inst) then
		if State.HiddenRealGuis[inst] == nil then
			State.HiddenRealGuis[inst] = inst.Enabled
		end
		inst.Enabled = false
	elseif VFX_CLASSES[inst.ClassName] then
		if isLate then
			if not isCosmetic and inst.ClassName ~= "Highlight" then
				return
			end
		end
		if State.HiddenRealVFX[inst] == nil then
			local isSeq = inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail")
			State.HiddenRealVFX[inst] = isSeq and { Enabled = inst.Enabled, Transparency = inst.Transparency } or inst.Enabled
		end
		inst.Enabled = false
		if inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") then
			inst.Transparency = INVIS_NUM_SEQ
		end
	end
end

local function hideRealCharacterLocally(character, keepPropSet, skinData)
	for _, d in ipairs(character:GetDescendants()) do
		hideRealInstance(d, keepPropSet, skinData, false)
	end
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(function(d)
		if VFX_CLASSES[d.ClassName] and d.ClassName ~= "Highlight" then
			if not d:FindFirstAncestorWhichIsA("Accoutrement") and not isNarratorVoidstarArtifact(d, skinData) then
				return
			end
		end
		hideRealInstance(d, keepPropSet, skinData, true)
	end))
end

local function restoreOriginalAudio()
	for inst, saved in pairs(State.OriginalAudioState) do
		if inst and inst.Parent then
			pcall(function()
				if inst:IsA("Sound") then
					inst.SoundId = saved.id
					inst.Volume = saved.volume
				elseif inst:IsA("AudioPlayer") then
					inst.AssetId = saved.id
					inst.Volume = saved.volume
				end
				inst:SetAttribute("__SCMuted", nil)
				inst:SetAttribute("__SCSwappedId", nil)
			end)
		end
	end
	table.clear(State.OriginalAudioState)
end

local VA_EVENT_ALIASES = {
	RequestElliotPizza = { "RequestElliotPizza", "ElliotPizza" },
	RequestDusekkarProtection = { "RequestDusekkarProtection", "DusekkarProtection" },
	RequestBuildermanSentry = { "RequestBuildermanSentry", "BuildermanSentry" },
	RequestBuildermanDispenser = { "RequestBuildermanDispenser", "BuildermanDispenser" },
	RequestHemmorhageAsk = { "RequestHemmorhageAsk", "HemmorhageAsk" },
	Slash = { "Slash", "SlashHit", "Punch", "PunchHit" },
	Punch = { "Punch", "PunchHit", "Slash" },
	Dagger = { "Dagger", "Stab", "Slash" },
	Shoot = { "Shoot", "ShootSuccess", "GunFireSuccessSFX" },
	CoinFlip = { "CoinFlip", "FlipCoin", "Heads", "Tails" },
	HatFix = { "HatFix", "Hatfix" },
	Reroll = { "Reroll", "StatRerollSFX" },
	EatPizza = { "EatPizza", "FriedChickenYum", "PizzaEaten" },
	UseMedkit = { "UseMedkit", "EatPizza" },
	BloxyCola = { "BloxyCola", "Drinking" },
	Ghostburger = { "Ghostburger", "GhostburgerEffect" },
	SlateskinPotion = { "SlateskinPotion", "SlateskinWindup" },
	ThrowPizza = { "ThrowPizza", "PizzaThrown" },
	RushHour = { "RushHour" },
	Sk8 = { "Sk8", "Sk8Start", "Sk8Trick" },
	Vandalism = { "Vandalism", "VandalismSpray" },
	PlasmaBeam = { "PlasmaBeam", "PlasmaBeamShoot" },
	Protect = { "Protect" },
	Sentry = { "Sentry", "SentryBuildingCompleted" },
	Dispenser = { "Dispenser", "DispenserBuildingCompleted" },
	c00lgui = { "c00lgui", "c00lguiActivated" },
	Idle = { "Idle" },
	LowHPIdle = { "LowHPIdle", "Idle" },
	Injured = { "Injured", "Hurt" },
	Died = { "Died", "Dead" },
	LastSurvivor = { "LastSurvivor", "LastSurvivor007n7" },
	LastSurvivor007n7 = { "LastSurvivor007n7", "LastSurvivor" },
	Crouch = { "Crouch", "CrouchStab" },
	BurningStatus = { "BurningStatus" },
	VoidRushStart = { "VoidRushStart", "VoidRush" },
	Slam = { "Slam", "VoidRushSlam", "VoidRushHit" },
	VoidRushMissCrashed = { "VoidRushMissCrashed", "VoidRushCrash", "VoidRushMiss", "Crash" },
	Nova = { "Nova", "Voidstar", "NovaThrow" },
	ObservantOn = { "ObservantOn", "Observant", "ObservantStart" },
	Teleport = { "Teleport", "ObservantTeleport", "ObservantTP" },
	Stunned = { "Stunned", "Stun" },
	Kill = { "Kill", "Execution" },
	CorruptNature = { "CorruptNature", "Corrupt" },
	PizzaDelivery = { "PizzaDelivery", "Summon", "Minion" },
	WalkspeedOverrideHit = { "WalkspeedOverrideHit", "OverrideHit" },
	WalkspeedOverrideMiss = { "WalkspeedOverrideMiss", "OverrideMiss" },
}

local VA_SOUND_TRIGGERS = {}
for evName, aliases in pairs(VA_EVENT_ALIASES) do
	for _, al in ipairs(aliases) do
		table.insert(VA_SOUND_TRIGGERS, { al:lower(), evName })
	end
end

local function destroyVoicelineEngine()
	CUSTOM_AUDIO.ClearSFX()
	if State.IdleVoicelineThread then
		pcall(function() task.cancel(State.IdleVoicelineThread) end)
		State.IdleVoicelineThread = nil
	end
	if State.VoicelineSound then
		pcall(function()
			State.VoicelineSound:Stop()
			State.VoicelineSound:Destroy()
		end)
		State.VoicelineSound = nil
	end
	State.VoicelineFetching = false
	State.LastAnyVoicelineAt = 0
	table.clear(State.VoicelineCooldowns)
	State.LastHealth = nil
	State.LastLowHPState = false
	State.LastCrouchState = false
	State.LastSk8State = false
	State.LastBurningState = false
	State.LastSurvivorTriggered = false
end

local function collectLinesFromNode(node, outList, defaultVol, visited)
	visited = visited or {}
	if not node or visited[node] then return end
	if type(node) == "string" or type(node) == "number" then
		local id = normalizeAssetId(node)
		if id then
			table.insert(outList, { id = id, vol = defaultVol })
		end
		return
	elseif type(node) ~= "table" then
		return
	end

	visited[node] = true

	if type(node.SoundId) == "string" and node.SoundId ~= "" then
		local id = normalizeAssetId(node.SoundId)
		if id then
			local v = (type(node.Volume) == "number") and node.Volume or defaultVol
			table.insert(outList, { id = id, vol = v })
		end
		visited[node] = nil
		return
	elseif type(node.ID) == "string" and node.ID ~= "" then
		local id = normalizeAssetId(node.ID)
		if id then
			local v = (type(node.Volume) == "number") and node.Volume or defaultVol
			table.insert(outList, { id = id, vol = v })
		end
		visited[node] = nil
		return
	end

	local keys = {}
	for k in pairs(node) do table.insert(keys, k) end
	table.sort(keys, function(a, b)
		local na, nb = tonumber(a), tonumber(b)
		if na and nb then return na < nb end
		return tostring(a) < tostring(b)
	end)

	for _, k in ipairs(keys) do
		local v = node[k]
		if type(v) == "string" or type(v) == "number" then
			local id = normalizeAssetId(v)
			if id then
				table.insert(outList, { id = id, vol = defaultVol })
			end
		elseif type(v) == "table" then
			collectLinesFromNode(v, outList, defaultVol, visited)
		end
	end
	visited[node] = nil
end

local function buildVoicelineBank(mergedCfg)
	local bank = {}
	if type(mergedCfg) ~= "table" then return bank end

	local baseVol = (type(mergedCfg.VoicelineVolume) == "number") and mergedCfg.VoicelineVolume or 1.25
	local vlRoot = mergedCfg.Voicelines or (type(mergedCfg.Sounds) == "table" and mergedCfg.Sounds.Voicelines)
	if type(vlRoot) ~= "table" then return bank end

	if type(vlRoot.Voicelines) == "table" and not vlRoot.Idle and not vlRoot.Died then
		vlRoot = vlRoot.Voicelines
	end

	for eventName, rawVal in pairs(vlRoot) do
		if type(eventName) == "string" and rawVal ~= false and rawVal ~= nil then
			local lines = {}
			collectLinesFromNode(rawVal, lines, baseVol, {})
			if #lines > 0 then
				bank[eventName:lower()] = lines
			end
		end
	end

	return bank
end

local function getVoicelineSpeakerPart(character)
	if State.LocalRig and State.LocalRig.Parent then
		local hrp = State.LocalRig:FindFirstChild("HumanoidRootPart") or State.LocalRig:FindFirstChild("Head")
		if hrp then return hrp end
	end
	return (character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))) or SoundService
end

local function triggerVoicelineEvent(character, bank, eventName, opts)
	opts = opts or {}
	if not bank or not next(bank) then return false end

	local candidates = VA_EVENT_ALIASES[eventName] or { eventName }
	local chosenList = nil
	for _, cand in ipairs(candidates) do
		local list = bank[tostring(cand):lower()]
		if list and #list > 0 then
			chosenList = list
			break
		end
	end

	if not chosenList or #chosenList == 0 then return false end

	-- Strictly one voiceline at a time (never overlap or cut off a playing voiceline)
	if State.VoicelineFetching then
		return false
	end
	if State.VoicelineSound and State.VoicelineSound.Parent and State.VoicelineSound.IsPlaying then
		return false
	end

	local cdKey = eventName:lower()
	local now = os.clock()
	local cooldown = opts.Cooldown or 4.0
	if State.VoicelineCooldowns[cdKey] and (now - State.VoicelineCooldowns[cdKey]) < cooldown then
		return false
	end

	local globalCooldown = opts.GlobalCooldown or 3.5
	if State.LastAnyVoicelineAt > 0 and (now - State.LastAnyVoicelineAt) < globalCooldown then
		return false
	end

	local chance = opts.Chance
	if type(chance) == "number" and chance < 1 then
		if math.random() > chance then
			State.VoicelineCooldowns[cdKey] = now - (cooldown * 0.5)
			return false
		end
	end

	local pickIdx = math.random(1, #chosenList)
	if #chosenList > 1 and State.VoicelineLastPick[cdKey] == pickIdx then
		pickIdx = (pickIdx % #chosenList) + 1
	end
	local pick = chosenList[pickIdx]
	if not pick or (not pick.id and not pick.customEntry) then return false end

	local userVol = State.Settings and State.Settings.VoicelineVolume
	if type(userVol) ~= "number" then userVol = 1 end
	if userVol <= 0.01 then return false end

	local function playResolvedId(assetId)
		if not assetId or assetId == "" then return end
		if State.VoicelineSound and State.VoicelineSound.Parent and State.VoicelineSound.IsPlaying then
			return
		end
		if not State.VoicelineSound or not State.VoicelineSound.Parent then
			local s = Instance.new("Sound")
			s.Name = "__SkinChangerVoiceline"
			s.RollOffMode = Enum.RollOffMode.Linear
			s.RollOffMinDistance = 6
			s.RollOffMaxDistance = 85
			s.Looped = false
			s.Parent = SoundService
			State.VoicelineSound = s
		end
		local speaker = getVoicelineSpeakerPart(character)
		if speaker and speaker:IsA("BasePart") and State.VoicelineSound.Parent ~= speaker then
			pcall(function() State.VoicelineSound.Parent = speaker end)
		end
		local settingGroup = SoundService:FindFirstChild("Voicelines")
		local settingScale = (settingGroup and settingGroup:IsA("SoundGroup")) and settingGroup.Volume or 1
		local rawVol = (type(pick.vol) == "number") and pick.vol or 1.25
		local finalVol = math.clamp(rawVol * settingScale * userVol * (opts.VolumeMult or 1), 0.01, 2.5)
		State.LastAnyVoicelineAt = os.clock()
		pcall(function()
			State.VoicelineSound.SoundId = assetId
			State.VoicelineSound.Volume = finalVol
			State.VoicelineSound:Play()
		end)
	end

	State.VoicelineCooldowns[cdKey] = now
	State.VoicelineLastPick[cdKey] = pickIdx
	local resolvedId = pick.id or (pick.customEntry and CUSTOM_AUDIO.VoiceCache[pick.customEntry.File])
	if resolvedId then
		pick.id = resolvedId
		playResolvedId(resolvedId)
	else
		State.VoicelineFetching = true
		task.spawn(function()
			local fetched = CUSTOM_AUDIO.GetVoiceAsset(pick.customEntry)
			State.VoicelineFetching = false
			if fetched and character and character.Parent then
				pick.id = fetched
				playResolvedId(fetched)
			end
		end)
	end
	return true
end

local function hookVoiceActedAndVoicelines(character, mergedCfg, prebuiltBank, origAnimIdToKey)
	destroyVoicelineEngine()
	local bank = prebuiltBank or buildVoicelineBank(mergedCfg)
	if not next(bank) then return end

	local hum = character:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")

	if hum then
		State.LastHealth = hum.Health
		State.LastLowHPState = hum.Health > 0 and hum.Health <= (hum.MaxHealth * 0.35)

		table.insert(State.ActiveConnections, hum.HealthChanged:Connect(function(newHp)
			local prevHp = State.LastHealth or newHp
			State.LastHealth = newHp

			if newHp <= 0 then
				triggerVoicelineEvent(character, bank, "Died", { Cooldown = 8, VolumeMult = 1.2 })
				return
			end

			if newHp < prevHp and (prevHp - newHp) >= 5 then
				triggerVoicelineEvent(character, bank, "Injured", { Cooldown = 2.2 })
			end

			local isLow = newHp <= (hum.MaxHealth * 0.35)
			if isLow and not State.LastLowHPState then
				triggerVoicelineEvent(character, bank, "LowHPIdle", { Cooldown = 5 })
			end
			State.LastLowHPState = isLow
		end))

		table.insert(State.ActiveConnections, hum.Died:Once(function()
			triggerVoicelineEvent(character, bank, "Died", { Cooldown = 8, VolumeMult = 1.2 })
		end))
	end

	local function checkAttributeTriggers()
		if not State.LastCrouchState and (character:GetAttribute("Crouching") == true or character:GetAttribute("IsCrouching") == true) then
			State.LastCrouchState = true
			triggerVoicelineEvent(character, bank, "Crouch", { Cooldown = 2.5 })
		elseif not (character:GetAttribute("Crouching") == true or character:GetAttribute("IsCrouching") == true) then
			State.LastCrouchState = false
		end

		if not State.LastSk8State and (character:GetAttribute("Sk8ing") == true or character:GetAttribute("Skateboarding") == true or character:GetAttribute("UsingSk8") == true) then
			State.LastSk8State = true
			triggerVoicelineEvent(character, bank, "Sk8", { Cooldown = 3 })
		elseif not (character:GetAttribute("Sk8ing") == true or character:GetAttribute("Skateboarding") == true or character:GetAttribute("UsingSk8") == true) then
			State.LastSk8State = false
		end

		if not State.LastBurningState and (character:GetAttribute("Burning") == true or character:GetAttribute("OnFire") == true) then
			State.LastBurningState = true
			triggerVoicelineEvent(character, bank, "BurningStatus", { Cooldown = 3.5 })
		elseif not (character:GetAttribute("Burning") == true or character:GetAttribute("OnFire") == true) then
			State.LastBurningState = false
		end

		if not State.LastSurvivorTriggered and (character:GetAttribute("LastSurvivor") == true or character:GetAttribute("IsLastSurvivor") == true) then
			State.LastSurvivorTriggered = true
			triggerVoicelineEvent(character, bank, "LastSurvivor007n7", { Cooldown = 10 })
		end
	end

	checkAttributeTriggers()
	table.insert(State.ActiveConnections, character.AttributeChanged:Connect(function(attrName)
		checkAttributeTriggers()
		local lowAttr = attrName:lower()
		if lowAttr:find("request") or lowAttr:find("voiceline") then
			local val = character:GetAttribute(attrName)
			if type(val) == "string" and val ~= "" then
				triggerVoicelineEvent(character, bank, val, { Cooldown = 1.5 })
			elseif val == true then
				triggerVoicelineEvent(character, bank, attrName, { Cooldown = 1.5 })
			end
		end
	end))

	local function inspectTriggerInstance(inst)
		local cls = inst.ClassName
		if cls == "Sound" then
			if State.ScreenGui and inst:IsDescendantOf(State.ScreenGui) then return end
			local nl = inst.Name:lower()
			for i = 1, #VA_SOUND_TRIGGERS do
				local trig = VA_SOUND_TRIGGERS[i]
				if nl:find(trig[1], 1, true) then
					triggerVoicelineEvent(character, bank, trig[2], { Cooldown = 1.3 })
					return
				end
			end
		elseif cls == "TextLabel" or cls == "TextButton" then
			if State.ScreenGui and inst:IsDescendantOf(State.ScreenGui) then return end
			local txt = tostring(inst.Text or ""):lower()
			if txt:find("pizza") then
				triggerVoicelineEvent(character, bank, "RequestElliotPizza", { Cooldown = 2 })
			elseif txt:find("shield") or txt:find("protect") or txt:find("force") then
				triggerVoicelineEvent(character, bank, "RequestDusekkarProtection", { Cooldown = 2 })
			elseif txt:find("sentry") then
				triggerVoicelineEvent(character, bank, "RequestBuildermanSentry", { Cooldown = 2 })
			elseif txt:find("dispenser") then
				triggerVoicelineEvent(character, bank, "RequestBuildermanDispenser", { Cooldown = 2 })
			elseif txt:find("heal") or txt:find("bleed") or txt:find("hemorrhage") then
				triggerVoicelineEvent(character, bank, "RequestHemmorhageAsk", { Cooldown = 2 })
			end
		end
	end

	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(inspectTriggerInstance))
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	if pgui then
		table.insert(State.ActiveConnections, pgui.DescendantAdded:Connect(inspectTriggerInstance))
	end

	if animator then
		table.insert(State.ActiveConnections, animator.AnimationPlayed:Connect(function(track)
			local rawAnim = track and track.Animation
			local animId = rawAnim and normalizeAssetId(rawAnim.AnimationId)
			local mappedKey = animId and origAnimIdToKey and origAnimIdToKey[animId]
			local animName = ((mappedKey and tostring(mappedKey)) or (rawAnim and rawAnim.Name) or ""):lower()
			if animName:find("slam") then
				triggerVoicelineEvent(character, bank, "Slam", { Cooldown = 7, Chance = 0.60, GlobalCooldown = 3.5 })
			elseif animName:find("crash") or (animName:find("voidrush") and animName:find("miss")) then
				triggerVoicelineEvent(character, bank, "VoidRushMissCrashed", { Cooldown = 7, Chance = 0.65, GlobalCooldown = 3.5 })
			elseif animName:find("voidrush") or animName:find("void_rush") then
				triggerVoicelineEvent(character, bank, "VoidRushStart", { Cooldown = 9, Chance = 0.55, GlobalCooldown = 4.0 })
			elseif animName:find("nova") then
				triggerVoicelineEvent(character, bank, "Nova", { Cooldown = 9, Chance = 0.50, GlobalCooldown = 4.0 })
			elseif animName:find("teleport") or (animName:find("observant") and (animName:find("tp") or animName:find("end"))) then
				triggerVoicelineEvent(character, bank, "Teleport", { Cooldown = 9, Chance = 0.60, GlobalCooldown = 3.5 })
			elseif animName:find("observant") then
				triggerVoicelineEvent(character, bank, "ObservantOn", { Cooldown = 11, Chance = 0.55, GlobalCooldown = 4.0 })
			elseif animName:find("stun") then
				triggerVoicelineEvent(character, bank, "Stunned", { Cooldown = 8, Chance = 0.70, GlobalCooldown = 3.0 })
			elseif animName:find("execution") or animName:find("kill") then
				triggerVoicelineEvent(character, bank, "Kill", { Cooldown = 6, Chance = 0.85, GlobalCooldown = 2.5 })
			elseif animName:find("corruptnature") or animName:find("corrupt") then
				triggerVoicelineEvent(character, bank, "CorruptNature", { Cooldown = 5, Chance = 0.80, GlobalCooldown = 2.5 })
			elseif animName:find("pizzadelivery") or animName:find("minion") or animName:find("summon") then
				triggerVoicelineEvent(character, bank, "PizzaDelivery", { Cooldown = 6, Chance = 0.85, GlobalCooldown = 2.5 })
			elseif animName:find("walkspeedoverridehit") or (animName:find("override") and animName:find("hit")) then
				triggerVoicelineEvent(character, bank, "WalkspeedOverrideHit", { Cooldown = 5, Chance = 0.85, GlobalCooldown = 2.5 })
			elseif animName:find("walkspeedoverridemiss") or (animName:find("override") and animName:find("miss")) then
				triggerVoicelineEvent(character, bank, "WalkspeedOverrideMiss", { Cooldown = 5, Chance = 0.85, GlobalCooldown = 2.5 })
			elseif animName:find("slash") then
				triggerVoicelineEvent(character, bank, "Slash", { Cooldown = 1.4 })
			elseif animName:find("punch") then
				triggerVoicelineEvent(character, bank, "Punch", { Cooldown = 1.4 })
			elseif animName:find("dagger") or animName:find("stab") then
				triggerVoicelineEvent(character, bank, "Dagger", { Cooldown = 1.4 })
			elseif animName:find("shoot") or animName:find("gun") then
				triggerVoicelineEvent(character, bank, "Shoot", { Cooldown = 1.4 })
			elseif animName:find("coin") or animName:find("flip") then
				triggerVoicelineEvent(character, bank, "CoinFlip", { Cooldown = 1.4 })
			elseif animName:find("hat") then
				triggerVoicelineEvent(character, bank, "HatFix", { Cooldown = 1.4 })
			elseif animName:find("reroll") then
				triggerVoicelineEvent(character, bank, "Reroll", { Cooldown = 1.4 })
			elseif animName:find("pizza") or animName:find("chicken") or animName:find("eat") then
				triggerVoicelineEvent(character, bank, "EatPizza", { Cooldown = 1.5 })
			elseif animName:find("medkit") then
				triggerVoicelineEvent(character, bank, "UseMedkit", { Cooldown = 1.5 })
			elseif animName:find("cola") or animName:find("drink") then
				triggerVoicelineEvent(character, bank, "BloxyCola", { Cooldown = 1.5 })
			elseif animName:find("ghost") or animName:find("burger") then
				triggerVoicelineEvent(character, bank, "Ghostburger", { Cooldown = 1.5 })
			elseif animName:find("slate") or animName:find("potion") then
				triggerVoicelineEvent(character, bank, "SlateskinPotion", { Cooldown = 1.5 })
			elseif animName:find("rush") then
				triggerVoicelineEvent(character, bank, "RushHour", { Cooldown = 2 })
			elseif animName:find("sk8") or animName:find("skate") then
				triggerVoicelineEvent(character, bank, "Sk8", { Cooldown = 2 })
			elseif animName:find("vandal") or animName:find("spray") then
				triggerVoicelineEvent(character, bank, "Vandalism", { Cooldown = 2 })
			elseif animName:find("beam") or animName:find("plasma") then
				triggerVoicelineEvent(character, bank, "PlasmaBeam", { Cooldown = 2 })
			elseif animName:find("protect") then
				triggerVoicelineEvent(character, bank, "Protect", { Cooldown = 2 })
			elseif animName:find("sentry") then
				triggerVoicelineEvent(character, bank, "Sentry", { Cooldown = 2 })
			elseif animName:find("dispenser") then
				triggerVoicelineEvent(character, bank, "Dispenser", { Cooldown = 2 })
			elseif animName:find("c00lgui") then
				triggerVoicelineEvent(character, bank, "c00lgui", { Cooldown = 2 })
			end
		end))
	end

	local lastStunAttr = false
	local lastObsAttr = false
	table.insert(State.ActiveConnections, character.AttributeChanged:Connect(function()
		local st = character:GetAttribute("Stunned") == true or character:GetAttribute("IsStunned") == true
		if st and not lastStunAttr then
			triggerVoicelineEvent(character, bank, "Stunned", { Cooldown = 8, Chance = 0.70, GlobalCooldown = 3.0 })
		end
		lastStunAttr = st
		local ob = character:GetAttribute("Observant") == true or character:GetAttribute("IsObservant") == true or character:GetAttribute("Observing") == true
		if ob and not lastObsAttr then
			triggerVoicelineEvent(character, bank, "ObservantOn", { Cooldown = 11, Chance = 0.55, GlobalCooldown = 4.0 })
		end
		lastObsAttr = ob
	end))

	if bank["teleport"] then
		local hrpTP = character:FindFirstChild("HumanoidRootPart")
		if hrpTP and hrpTP:IsA("BasePart") then
			local prevTPPos = hrpTP.Position
			local nextTPCheck = 0
			table.insert(State.ActiveConnections, RunService.Heartbeat:Connect(function()
				local now = os.clock()
				if now < nextTPCheck then return end
				nextTPCheck = now + 0.1
				if not hrpTP or not hrpTP.Parent or not isInMatch(character) then return end
				local cur = hrpTP.Position
				local d = (cur - prevTPPos).Magnitude
				prevTPPos = cur
				if d > 25 and d < 1500 then
					triggerVoicelineEvent(character, bank, "Teleport", { Cooldown = 9, Chance = 0.60, GlobalCooldown = 3.5 })
				end
			end))
		end
	end

	if bank["kill"] or bank["lastsurvivor"] then
		local wsPlayers = workspace:FindFirstChild("Players")
		local survFolder = wsPlayers and wsPlayers:FindFirstChild("Survivors")
		local killersFolder = wsPlayers and wsPlayers:FindFirstChild("Killers")
		if survFolder and killersFolder and character:IsDescendantOf(killersFolder) then
			local watchedSurv = setmetatable({}, { __mode = "k" })
			local function countAliveSurvivors()
				local alive = 0
				for _, s in ipairs(survFolder:GetChildren()) do
					if s:IsA("Model") then
						local sh = s:FindFirstChildOfClass("Humanoid")
						if sh and sh.Health > 0 then alive += 1 end
					end
				end
				return alive
			end
			local function onSurvDied(survModel)
				if not character.Parent or not isInMatch(character) then return end
				local alive = countAliveSurvivors()
				if alive == 1 and not State.LastSurvivorTriggered and bank["lastsurvivor"] then
					State.LastSurvivorTriggered = true
					triggerVoicelineEvent(character, bank, "LastSurvivor", { Cooldown = 20, Chance = 1.0, GlobalCooldown = 1.5, VolumeMult = 1.15 })
					return
				end
				if bank["kill"] then
					local okD, dist = pcall(function()
						return (survModel:GetPivot().Position - character:GetPivot().Position).Magnitude
					end)
					if (not okD) or dist <= 32 or #killersFolder:GetChildren() <= 1 then
						triggerVoicelineEvent(character, bank, "Kill", { Cooldown = 6, Chance = 0.85, GlobalCooldown = 2.5, VolumeMult = 1.1 })
					end
				end
			end
			local function watchSurvivor(s)
				if not s or not s:IsA("Model") or watchedSurv[s] then return end
				watchedSurv[s] = true
				local sh = s:FindFirstChildOfClass("Humanoid")
				if sh and sh.Health > 0 then
					table.insert(State.ActiveConnections, sh.Died:Once(function()
						onSurvDied(s)
					end))
				end
			end
			for _, s in ipairs(survFolder:GetChildren()) do
				watchSurvivor(s)
			end
			table.insert(State.ActiveConnections, survFolder.ChildAdded:Connect(watchSurvivor))
		end
	end

	State.IdleVoicelineThread = task.spawn(function()
		while character.Parent and isInMatch(character) do
			task.wait(math.random(32, 58))
			if not character.Parent or not isInMatch(character) then break end
			if State.VoicelineFetching or (State.VoicelineSound and State.VoicelineSound.IsPlaying) then
				continue
			end
			local h = character:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then
				if h.Health <= (h.MaxHealth * 0.35) then
					triggerVoicelineEvent(character, bank, "LowHPIdle", { Cooldown = 25, Chance = 0.45, GlobalCooldown = 12 })
				else
					triggerVoicelineEvent(character, bank, "Idle", { Cooldown = 35, Chance = 0.40, GlobalCooldown = 15 })
				end
			end
		end
	end)
end

local function clearAudioWatchers()
	for inst, conns in pairs(State.AudioWatcherConns) do
		for i = 1, #conns do
			conns[i]:Disconnect()
		end
		State.AudioWatcherConns[inst] = nil
	end
end



local function clearActiveHooks(fullRestore)
	State.ConfigGuardToken += 1
	State.ApplyToken += 1
	for _, conn in ipairs(State.ActiveConnections) do
		if typeof(conn) == "RBXScriptConnection" or (type(conn) == "table" and type(conn.Disconnect) == "function") then
			conn:Disconnect()
		end
	end
	table.clear(State.ActiveConnections)
	clearAudioWatchers()
	destroyLocalRig()
	JD_VFX.Clear()
	AZURE_GOLEM.Clear()
	destroyVoicelineEngine()
	restoreOriginalAudio()
	if fullRestore then
		restoreRealCharacterVisibility()
	end
end

local function getRigRootPart(rig)
	return rig:FindFirstChild("HumanoidRootPart")
		or rig:FindFirstChild("Torso")
		or rig:FindFirstChild("UpperTorso")
		or rig.PrimaryPart
		or rig:FindFirstChildWhichIsA("BasePart")
end

local function purgeNarratorVoidstarFromRig(rig)
	if not rig then return end
	for _, desc in ipairs(rig:GetDescendants()) do
		local nl = desc.Name:lower()
		local pl = desc.Parent and desc.Parent.Name:lower() or ""
		if nl:find("voidstar", 1, true) or pl:find("voidstar", 1, true) or nl == "voidstarmotor" then
			pcall(function() desc:Destroy() end)
		end
	end
end

local function rigAlreadyHasCustomVoidstar(rig)
	if not rig then return false end
	for _, d in ipairs(rig:GetDescendants()) do
		local nl = d.Name:lower()
		if nl ~= "voidstarcrown" and (nl == "voidstar" or nl:find("voidstar", 1, true) or nl:find("novaprojectile", 1, true) or nl:find("popup", 1, true)) then
			if d:IsA("BasePart") or d:IsA("Model") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
				return true
			end
		end
	end
	return false
end

local function attachNoliVoidstarToRig(rig, mergedCfg, skinData)
	if isNarratorSkin(skinData) then
		purgeNarratorVoidstarFromRig(rig)
		return
	end

	if rigAlreadyHasCustomVoidstar(rig) then
		return
	end

	local instances = mergedCfg and mergedCfg.Instances
	local proj = instances and instances.NovaProjectile or (mergedCfg and mergedCfg.NovaProjectile)
	if not proj or typeof(proj) ~= "Instance" then return end

	if proj:IsA("Folder") then
		local children = proj:GetChildren()
		if #children > 0 then proj = children[1] else return end
	end

	local hrp = getRigRootPart(rig)
	if not hrp then return end

	local okClone, newStar = pcall(function() return proj:Clone() end)
	if not okClone or not newStar then return end

	newStar.Name = "Voidstar"
	if newStar:IsA("BasePart") then
		newStar.Anchored = false
		newStar.CanCollide = false
		newStar.CanQuery = false
		newStar.CanTouch = false
		newStar.Massless = true
	else
		for _, p in ipairs(newStar:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored = false
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.Massless = true
			end
		end
	end
	newStar.Parent = rig

	local starPart = newStar:IsA("BasePart") and newStar or newStar:FindFirstChildWhichIsA("BasePart", true)
	if starPart then
		local motor = Instance.new("Motor6D")
		motor.Name = "Voidstar"
		motor.Part0 = hrp
		motor.Part1 = starPart
		motor.C0 = CFrame.new(0, -0.1, 0)
		motor.C1 = CFrame.new(0, -0.1, 0)
		motor.Parent = hrp
	end
end

local function isHandLikePartName(name)
	local nl = name:lower()
	return nl:find("hand", 1, true) ~= nil
		or nl:find("claw", 1, true) ~= nil
		or nl:find("finger", 1, true) ~= nil
		or nl:find("palm", 1, true) ~= nil
end

local function collectNarratorExtraHandAssets(skinData, mergedCfg)
	local templates = {}
	local seen = {}

	local function tryAdd(inst)
		if not inst or typeof(inst) ~= "Instance" or seen[inst] then return end
		seen[inst] = true
		if inst:IsA("Model") and inst:FindFirstChildWhichIsA("BasePart", true) then
			table.insert(templates, inst)
		elseif inst:IsA("Folder") then
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("Model") and child:FindFirstChildWhichIsA("BasePart", true) then
					table.insert(templates, child)
				elseif child:IsA("BasePart") and isHandLikePartName(child.Name) then
					local wrapper = Instance.new("Model")
					wrapper.Name = child.Name
					local c = child:Clone()
					c.Parent = wrapper
					wrapper.PrimaryPart = c
					table.insert(templates, wrapper)
				end
			end
		elseif inst:IsA("BasePart") and isHandLikePartName(inst.Name) then
			local wrapper = Instance.new("Model")
			wrapper.Name = inst.Name
			local c = inst:Clone()
			c.Parent = wrapper
			wrapper.PrimaryPart = c
			table.insert(templates, wrapper)
		end
	end

	local function scanTableForHands(tbl, depth)
		if type(tbl) ~= "table" or depth > 4 then return end
		for k, v in pairs(tbl) do
			local kl = tostring(k):lower()
			if typeof(v) == "Instance" and (kl:find("hand", 1, true) or kl:find("claw", 1, true) or kl:find("observant", 1, true) or kl:find("teleport", 1, true)) then
				tryAdd(v)
			elseif type(v) == "table" then
				scanTableForHands(v, depth + 1)
			end
		end
	end

	scanTableForHands(mergedCfg and mergedCfg.Instances, 1)
	scanTableForHands(mergedCfg, 1)

	if skinData and skinData.Folder then
		for _, desc in ipairs(skinData.Folder:GetDescendants()) do
			local nl = desc.Name:lower()
			if (nl:find("hand", 1, true) or nl:find("claw", 1, true)) and not nl:find("voidstar", 1, true) then
				tryAdd(desc)
			end
		end
	end

	return templates
end

local function spawnNarratorHandsForAction(actionKind, killerHRP, skinData, mergedCfg, sourceAnimId)
	clearExtraHandRigs()
	if not isNarratorSkin(skinData) or not killerHRP or not killerHRP.Parent then return end

	local templates = collectNarratorExtraHandAssets(skinData, mergedCfg)
	if #templates == 0 then return end

	local animId = normalizeAssetId(sourceAnimId)
	local baseOffset = (actionKind == "Teleport")
		and CFrame.new(0, 0.3, -1.8)
		or CFrame.new(0, 0.1, -2.2)

	for idx, tmpl in ipairs(templates) do
		local okClone, handRig = pcall(function() return tmpl:Clone() end)
		if okClone and handRig then
			handRig.Name = "__NarratorExtraHand_" .. tostring(idx)
			local parts = {}
			for _, d in ipairs(handRig:GetDescendants()) do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
					table.insert(parts, d)
				end
			end

			local primary = handRig.PrimaryPart or parts[1]
			if not primary then
				handRig:Destroy()
				continue
			end
			handRig.PrimaryPart = primary
			primary.Anchored = true
			handRig.Parent = workspace.CurrentCamera or workspace

			local sideSign = (idx % 2 == 0) and 1 or -1
			local localOffset = baseOffset * CFrame.new(sideSign * 1.15, 0, 0)
			handRig:PivotTo(killerHRP.CFrame * localOffset)

			local track = nil
			local hum = handRig:FindFirstChildOfClass("Humanoid")
			local animator = hum and hum:FindFirstChildOfClass("Animator")
			if animId then
				if not hum then
					hum = Instance.new("Humanoid")
					hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					hum.PlatformStand = true
					hum.AutoRotate = false
					hum.EvaluateStateMachine = false
					hum.Parent = handRig
				end
				if not animator then
					animator = Instance.new("Animator")
					animator.Parent = hum
				end
				local animObj = Instance.new("Animation")
				animObj.AnimationId = animId
				local okTr, loaded = pcall(function() return animator:LoadAnimation(animObj) end)
				if okTr and loaded then
					loaded.Priority = Enum.AnimationPriority.Action4
					loaded.Looped = false
					loaded:Play(0.02)
					track = loaded
				end
			end

			table.insert(State.ExtraHandRigs, {
				Model = handRig,
				Primary = primary,
				Offset = localOffset,
				Track = track,
				ExpiresAt = os.clock() + (actionKind == "Teleport" and 2.4 or 2.8),
			})
		end
	end
end

local function isWalkLikeAnimKey(keyStr)
	if type(keyStr) ~= "string" then return false end
	local kl = keyStr:lower()
	return kl == "walk" or kl:find("walk", 1, true) ~= nil
end

local animFlatCache = setmetatable({}, { __mode = "k" })
local function getAnimFlatCached(mergedCfg)
	if type(mergedCfg) ~= "table" or type(mergedCfg.Animations) ~= "table" then return nil end
	local anims = mergedCfg.Animations
	local cached = animFlatCache[anims]
	if cached then return cached end
	local flat = flattenAssetTable(anims, "")
	local byId = {}
	for k, id in pairs(flat) do
		if not byId[id] then byId[id] = k end
	end
	cached = { Flat = flat, ById = byId }
	animFlatCache[anims] = cached
	return cached
end

local function isVoidRushAnimKeyOrId(keyStr, animId, mergedCfg)
	if type(keyStr) == "string" and keyStr:lower():find("rush", 1, true) then
		return true
	end
	local normId = normalizeAssetId(animId)
	local cache = normId and getAnimFlatCached(mergedCfg)
	if cache then
		local k = cache.ById[normId]
		if k and tostring(k):lower():find("rush", 1, true) then
			return true
		end
	end
	return false
end

local ROBLOX_DEFAULT_R6_ANIMS = {
	["rbxassetid://180435571"] = "Idle",
	["rbxassetid://180435792"] = "Idle",
	["rbxassetid://180426354"] = "Walk",
	["rbxassetid://125750702"] = "Jump",
	["rbxassetid://180436148"] = "Fall",
	["rbxassetid://180436334"] = "Climb",
}

local RETRO_R6_DEFAULTS = {
	Idle = "rbxassetid://124622205682529",
	Walk = "rbxassetid://99127941563341",
	Run = "rbxassetid://99159420513149",
	Sprint = "rbxassetid://99159420513149",
	InjuredIdle = "rbxassetid://126523253248611",
	InjuredWalk = "rbxassetid://75842556102864",
	InjuredRun = "rbxassetid://133312964070618",
	InjuredSprint = "rbxassetid://133312964070618",
}

local RETRO_ANIM_IDS = {}
for _, rid in pairs(RETRO_R6_DEFAULTS) do
	RETRO_ANIM_IDS[rid] = true
end

local RETRO_FLAG_KEYS = {
	"Retro", "IsRetro", "RetroAnimations", "UseRetroAnimations",
	"ClassicAnimations", "UseClassicAnimations", "OldAnimations",
	"DefaultAnimations", "NoCustomAnimations", "DisableCustomAnimations",
}

local ANIM_KEY_SYNONYMS = {
	idle = { "idle", "injuredidle", "stand", "animation1", "animation2" },
	walk = { "walk", "walkanim", "run", "sprint", "injuredwalk" },
	run = { "run", "sprint", "runanim", "walk", "injuredrun", "injuredsprint" },
	sprint = { "sprint", "run", "runanim", "walk", "injuredsprint", "injuredrun" },
	injuredidle = { "injuredidle", "idle" },
	injuredwalk = { "injuredwalk", "walk", "injuredrun" },
	injuredrun = { "injuredrun", "injuredsprint", "run", "sprint", "walk" },
	injuredsprint = { "injuredsprint", "injuredrun", "sprint", "run", "walk" },
	jump = { "jump", "jumpanim" },
	fall = { "fall", "fallanim" },
	climb = { "climb", "climbanim" },
	slash = { "slash", "swing", "m1", "attack", "stab" },
	stab = { "stab", "slash", "swing", "attack" },
}

local function collectFolderAnimations(skinData, mergedCfg)
	if not skinData or type(mergedCfg) ~= "table" then return end
	local anims = {}
	if type(mergedCfg.Animations) == "table" then
		for k, v in pairs(mergedCfg.Animations) do
			anims[k] = v
		end
	end
	mergedCfg.Animations = anims

	local rawCfg = nil
	if type(skinData.Config) == "table" then
		rawCfg = skinData.Config
	elseif typeof(skinData.Folder) == "Instance" then
		local cfgMod = skinData.Folder:FindFirstChild("Config")
		if cfgMod and cfgMod:IsA("ModuleScript") then
			local ok, res = pcall(require, cfgMod)
			if ok and type(res) == "table" then rawCfg = res end
		end
	end

	local isRetroSkin = false
	for _, fk in ipairs(RETRO_FLAG_KEYS) do
		if (rawCfg and rawCfg[fk] == true) or mergedCfg[fk] == true then
			isRetroSkin = true
			break
		end
	end
	if not isRetroSkin then
		for _, sk in ipairs({ "AnimationStyle", "MovementStyle", "AnimStyle", "AnimationType" }) do
			local sv = (rawCfg and rawCfg[sk]) or mergedCfg[sk]
			if type(sv) == "string" then
				local sl = sv:lower()
				if sl:find("retro", 1, true) or sl:find("classic", 1, true) then
					isRetroSkin = true
					break
				end
			end
		end
	end

	for _, extraKey in ipairs({ "RetroAnimations", "ClassicAnimations", "CustomAnimations", "MovementAnimations" }) do
		local extraTbl = (rawCfg and type(rawCfg[extraKey]) == "table" and rawCfg[extraKey])
			or (type(mergedCfg[extraKey]) == "table" and mergedCfg[extraKey])
		if type(extraTbl) == "table" then
			for k, v in pairs(extraTbl) do
				anims[k] = v
			end
		end
	end

	if typeof(skinData.Folder) == "Instance" then
		for _, d in ipairs(skinData.Folder:GetDescendants()) do
			if d:IsA("Animation") and d.AnimationId ~= "" then
				local id = normalizeAssetId(d.AnimationId)
				if id then
					anims[d.Name] = id
				end
			end
		end
	end

	local rawAnims = (rawCfg and type(rawCfg.Animations) == "table") and rawCfg.Animations or nil
	local function extractAnimId(val)
		if type(val) == "string" or type(val) == "number" then
			return normalizeAssetId(val)
		elseif type(val) == "table" then
			return normalizeAssetId(val.ID or val.Id or val.AnimationId or val[1])
		end
		return nil
	end
	local function isExplicitlyDisabled(val)
		return val == false or val == "" or val == 0 or val == "0" or val == "rbxassetid://0"
	end

	if rawAnims then
		local rawIdle = extractAnimId(rawAnims.Idle)
		local rawWalk = extractAnimId(rawAnims.Walk)
		local rawRun = extractAnimId(rawAnims.Run)
		local rawSprint = extractAnimId(rawAnims.Sprint)
		local rawMove = rawRun or rawSprint or rawWalk

		if isExplicitlyDisabled(rawAnims.Idle) or isExplicitlyDisabled(rawAnims.Walk) or isExplicitlyDisabled(rawAnims.Run) or isExplicitlyDisabled(rawAnims.Sprint) then
			isRetroSkin = true
		end
		if (rawIdle and (ROBLOX_DEFAULT_R6_ANIMS[rawIdle] or RETRO_ANIM_IDS[rawIdle]))
			or (rawWalk and (ROBLOX_DEFAULT_R6_ANIMS[rawWalk] or RETRO_ANIM_IDS[rawWalk]))
			or (rawRun and (ROBLOX_DEFAULT_R6_ANIMS[rawRun] or RETRO_ANIM_IDS[rawRun])) then
			isRetroSkin = true
		end

		-- If the skin overrides core movement anims, propagate to any un-overridden variants so baseCfg modern anims don't bleed in
		if rawWalk or rawRun or rawSprint then
			if rawAnims.Walk == nil and rawMove then anims.Walk = rawWalk or rawMove end
			if rawAnims.Run == nil and rawMove then anims.Run = rawRun or rawSprint or rawWalk end
			if rawAnims.Sprint == nil and rawMove then anims.Sprint = rawSprint or rawRun or rawWalk end
			if rawAnims.InjuredWalk == nil and (rawWalk or rawMove) then anims.InjuredWalk = rawWalk or rawMove end
			if rawAnims.InjuredRun == nil and rawMove then anims.InjuredRun = rawRun or rawSprint or rawWalk end
			if rawAnims.InjuredSprint == nil and rawMove then anims.InjuredSprint = rawSprint or rawRun or rawWalk end
		end
		if rawIdle and rawAnims.InjuredIdle == nil then
			anims.InjuredIdle = rawIdle
		end
	end

	if not isRetroSkin then
		local idL = (skinData.IdLower or tostring(skinData.Id or "")):lower()
		local nmL = (skinData.NameLower or tostring(skinData.Name or "")):lower()
		if idL:find("retro", 1, true) or nmL:find("retro", 1, true)
			or idL:find("classic", 1, true) or nmL:find("classic", 1, true) then
			isRetroSkin = true
		end
	end

	if isRetroSkin then
		mergedCfg.__SCIsRetroLocomotion = true
		for k, defId in pairs(RETRO_R6_DEFAULTS) do
			local rawVal = rawAnims and rawAnims[k]
			local rawId = rawVal and extractAnimId(rawVal)
			if rawVal == nil or isExplicitlyDisabled(rawVal) or (rawId and ROBLOX_DEFAULT_R6_ANIMS[rawId]) then
				anims[k] = defId
			end
		end
	end
end

local function findAnimInSkinFlat(flat, wantKey)
	if not flat or type(wantKey) ~= "string" then return nil end
	local wl = wantKey:lower():gsub("[^%w]", "")
	local direct = lookupAssetKey(flat, wantKey)
	if direct then return direct end
	local syns = ANIM_KEY_SYNONYMS[wl]
	if not syns then
		local isAbilityKey = wl:find("override", 1, true) or wl:find("walkspeed", 1, true) or wl:find("dash", 1, true)
			or wl:find("rush", 1, true) or wl:find("charge", 1, true) or wl:find("slam", 1, true)
			or wl:find("hit", 1, true) or wl:find("miss", 1, true) or wl:find("start", 1, true)
			or wl:find("loop", 1, true) or wl:find("end", 1, true) or wl:find("windup", 1, true)
			or wl:find("homerun", 1, true) or wl:find("attack", 1, true) or wl:find("ability", 1, true)
		if not isAbilityKey then
			if wl:find("injured", 1, true) and wl:find("idle", 1, true) then syns = ANIM_KEY_SYNONYMS.injuredidle
			elseif wl:find("injured", 1, true) and (wl:find("sprint", 1, true) or wl:find("run", 1, true)) then syns = ANIM_KEY_SYNONYMS.injuredrun
			elseif wl:find("injured", 1, true) and wl:find("walk", 1, true) then syns = ANIM_KEY_SYNONYMS.injuredwalk
			elseif wl:find("sprint", 1, true) then syns = ANIM_KEY_SYNONYMS.sprint
			elseif wl:find("run", 1, true) then syns = ANIM_KEY_SYNONYMS.run
			elseif wl:find("walk", 1, true) then syns = ANIM_KEY_SYNONYMS.walk
			elseif wl:find("idle", 1, true) or wl == "animation1" or wl == "animation2" then syns = ANIM_KEY_SYNONYMS.idle
			elseif wl:find("jump", 1, true) then syns = ANIM_KEY_SYNONYMS.jump
			elseif wl:find("fall", 1, true) then syns = ANIM_KEY_SYNONYMS.fall
			elseif wl:find("climb", 1, true) then syns = ANIM_KEY_SYNONYMS.climb
			end
		end
	end
	if not syns then return nil end
	for _, syn in ipairs(syns) do
		for k, id in pairs(flat) do
			local kl = tostring(k):lower():gsub("[^%w]", "")
			if kl == syn and not kl:find("victim", 1, true) and not kl:find("camera", 1, true) and not kl:find("intro", 1, true) and not kl:find("victory", 1, true) then
				return id
			end
		end
	end
	return nil
end

local function resolveReplacementAnimId(skinData, mergedCfg, animIdMap, realTrack, mappedKey, isKnownLoco)
	local rawId = realTrack and realTrack.Animation and normalizeAssetId(realTrack.Animation.AnimationId)
	if not rawId then return nil end

	local keyStr = mappedKey or ROBLOX_DEFAULT_R6_ANIMS[rawId]
	if not keyStr then
		local cache = getAnimFlatCached(mergedCfg)
		if cache then keyStr = cache.ById[rawId] end
	end

	if isContentCreatorNoli(skinData) and isVoidRushAnimKeyOrId(keyStr, rawId, mergedCfg) then
		local mapped = animIdMap[rawId]
		if mapped and not isWalkLikeAnimKey(mapped) then
			return mapped
		end
		local cache = getAnimFlatCached(mergedCfg)
		local flat = cache and cache.Flat or {}
		local voidRushCandidate, rushCandidate, idleCandidate = nil, nil, nil
		for k, id in pairs(flat) do
			local kl = tostring(k):lower()
			if (kl:find("voidrush", 1, true) or kl:find("void_rush", 1, true) or kl:find("void rush", 1, true)) and not isWalkLikeAnimKey(kl) then
				voidRushCandidate = voidRushCandidate or id
			elseif kl:find("rush", 1, true) and not isWalkLikeAnimKey(kl) then
				rushCandidate = rushCandidate or id
			elseif kl == "idle" then
				idleCandidate = idleCandidate or id
			end
		end
		return voidRushCandidate or rushCandidate or idleCandidate or rawId
	end

	if animIdMap[rawId] then
		return animIdMap[rawId]
	end

	local cache = getAnimFlatCached(mergedCfg)
	if cache and cache.ById[rawId] then
		return rawId
	end
	local flat = cache and cache.Flat
	if flat then
		local byKey = keyStr and findAnimInSkinFlat(flat, keyStr)
		if byKey then return byKey end
		local trName = realTrack.Animation and realTrack.Animation.Name
		if type(trName) == "string" and trName ~= "" and trName ~= "Animation" then
			local byName = findAnimInSkinFlat(flat, trName)
			if byName then return byName end
		end
		-- Fallback ONLY for known locomotion tracks (never hijack emotes like Tea Time or unmapped abilities)
		if isKnownLoco then
			local prio = realTrack.Priority
			local spd = realTrack.Speed or 1
			local guessKey = (prio == Enum.AnimationPriority.Idle or prio == Enum.AnimationPriority.Core) and "Idle" or (spd >= 1.25 and "Sprint" or "Walk")
			local byGuess = findAnimInSkinFlat(flat, guessKey)
			if byGuess then return byGuess end
		end
	end

	return rawId
end

local Yourself = {
	AvatarCache = nil,
	Loading = false,
	FailedUntil = 0,
}

local YOURSELF_R6_LIMBS = {
	{ Name = "Head", Prop = "HeadColor3", BodyPart = Enum.BodyPart.Head },
	{ Name = "Torso", Prop = "TorsoColor3", BodyPart = Enum.BodyPart.Torso },
	{ Name = "Left Arm", Prop = "LeftArmColor3", BodyPart = Enum.BodyPart.LeftArm },
	{ Name = "Right Arm", Prop = "RightArmColor3", BodyPart = Enum.BodyPart.RightArm },
	{ Name = "Left Leg", Prop = "LeftLegColor3", BodyPart = Enum.BodyPart.LeftLeg },
	{ Name = "Right Leg", Prop = "RightLegColor3", BodyPart = Enum.BodyPart.RightLeg },
}

local YOURSELF_BODYPART_TO_LIMB = {
	[Enum.BodyPart.Head] = "Head",
	[Enum.BodyPart.Torso] = "Torso",
	[Enum.BodyPart.LeftArm] = "Left Arm",
	[Enum.BodyPart.RightArm] = "Right Arm",
	[Enum.BodyPart.LeftLeg] = "Left Leg",
	[Enum.BodyPart.RightLeg] = "Right Leg",
}

local YOURSELF_PLACEHOLDER_BODY_NAMES = {
	head = true,
	torso = true,
	["left arm"] = true,
	["right arm"] = true,
	["left leg"] = true,
	["right leg"] = true,
	nolihead = true,
	nolitorso = true,
	["nolileft arm"] = true,
	["noliright arm"] = true,
	["nolileft leg"] = true,
	["noliright leg"] = true,
}

function Yourself.Is(skinData)
	if type(skinData) ~= "table" then return false end
	local idLow = skinData.IdLower or tostring(skinData.Id or ""):lower()
	local nameLow = skinData.NameLower or tostring(skinData.Name or ""):lower()
	for _, tok in ipairs({ "yourself", "trueplayer", "playeravatar", "customavatar" }) do
		if idLow:find(tok, 1, true) or nameLow:find(tok, 1, true) then
			return true
		end
	end
	local cfg = skinData.Config
	if type(cfg) == "table" then
		if cfg.Yourself == true or cfg.UsePlayerAvatar == true or cfg.PlayerAvatar == true
			or cfg.CopyPlayerAppearance == true or cfg.IsYourself == true or cfg.CustomAvatar == true then
			return true
		end
	end
	return false
end

function Yourself.GetAvatar()
	if Yourself.AvatarCache and Yourself.AvatarCache:FindFirstChildWhichIsA("BasePart", true) then
		return Yourself.AvatarCache
	end
	if Yourself.FailedUntil > os.clock() then
		return nil
	end
	if Yourself.Loading then
		local deadline = os.clock() + 8
		while Yourself.Loading and os.clock() < deadline do
			task.wait(0.05)
		end
		return Yourself.AvatarCache
	end

	Yourself.Loading = true
	local userId = LocalPlayer and LocalPlayer.UserId
	local model = nil

	if userId and userId > 0 then
		local okDesc, desc = pcall(function()
			return Players:GetHumanoidDescriptionFromUserId(userId)
		end)
		if okDesc and desc then
			local okMod, built = pcall(function()
				return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6)
			end)
			if okMod and built then
				model = built
			end
		end
		if not model then
			local okMod, built = pcall(function()
				return Players:CreateHumanoidModelFromUserId(userId)
			end)
			if okMod and built then
				model = built
			end
		end
	end

	if model then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
				d:Destroy()
			end
		end
		Yourself.AvatarCache = model
	else
		Yourself.FailedUntil = os.clock() + 10
	end

	Yourself.Loading = false
	return Yourself.AvatarCache
end

function Yourself.Apply(rig, skinData)
	if not rig or not Yourself.Is(skinData) then return false end
	local avatar = Yourself.GetAvatar()
	if not avatar then return false end

	local charLow = canonicalCharName(skinData.CharName or skinData.SourceCharName or "")
	local hasSpikeArm = rig:FindFirstChild("Spike Arm", true) ~= nil

	local hidNestedBody = false
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("MeshPart") and d.Parent ~= rig then
			local nl = d.Name:lower()
			if YOURSELF_PLACEHOLDER_BODY_NAMES[nl] then
				local keepAs1xTorso = (charLow == "1x1x1x1" and nl == "torso" and d.Material == Enum.Material.Neon)
				if not keepAs1xTorso then
					pcall(function()
						d.Transparency = 1
						d.LocalTransparencyModifier = 1
					end)
					hidNestedBody = true
				end
			end
		end
	end

	local preserveLimbs = {}
	for _, info in ipairs(YOURSELF_R6_LIMBS) do
		local p = rig:FindFirstChild(info.Name)
		if p and p:IsA("BasePart") then
			if charLow == "johndoe" and info.Name == "Right Arm" and hasSpikeArm then
				preserveLimbs[info.Name] = {
					KeepHidden = true,
					Color = p.Color,
					Material = p.Material,
					Transparency = 1,
					Prop = info.Prop,
				}
			elseif charLow == "1x1x1x1" and info.Name == "Torso" and (p.Material == Enum.Material.Neon or (p.Transparency > 0.2 and p.Transparency < 0.95)) then
				preserveLimbs[info.Name] = {
					KeepCustom = true,
					Color = p.Color,
					Material = p.Material,
					Transparency = p.Transparency,
					Prop = info.Prop,
				}
			elseif hidNestedBody and p.Transparency >= 0.95 then
				p.Transparency = 0
				p.Material = Enum.Material.Plastic
			elseif info.Name == "Head" and p.Transparency >= 0.95 and rig:FindFirstChild("Head", true) ~= p then
				p.Transparency = 0
				p.Material = Enum.Material.Plastic
			end
		end
	end

	local avBC = avatar:FindFirstChildOfClass("BodyColors")
	for _, child in ipairs(rig:GetChildren()) do
		if child:IsA("BodyColors") then
			child:Destroy()
		end
	end
	local newBC = avBC and avBC:Clone() or Instance.new("BodyColors")
	if not avBC then
		for _, info in ipairs(YOURSELF_R6_LIMBS) do
			local avPart = avatar:FindFirstChild(info.Name)
			if avPart and avPart:IsA("BasePart") then
				pcall(function() newBC[info.Prop] = avPart.Color end)
			end
		end
	end
	for _, saved in pairs(preserveLimbs) do
		pcall(function() newBC[saved.Prop] = saved.Color end)
	end
	newBC.Parent = rig

	for _, info in ipairs(YOURSELF_R6_LIMBS) do
		local p = rig:FindFirstChild(info.Name)
		if p and p:IsA("BasePart") then
			local saved = preserveLimbs[info.Name]
			if saved then
				p.Color = saved.Color
				p.Material = saved.Material
				p.Transparency = saved.Transparency
			else
				pcall(function() p.Color = newBC[info.Prop] end)
			end
		end
	end

	for _, cls in ipairs({ "Shirt", "Pants", "ShirtGraphic" }) do
		local avItem = avatar:FindFirstChildOfClass(cls)
		if avItem then
			for _, child in ipairs(rig:GetChildren()) do
				if child.ClassName == cls then
					child:Destroy()
				end
			end
			local cloned = avItem:Clone()
			cloned.Parent = rig
		end
	end

	local avHead = avatar:FindFirstChild("Head")
	local rigHead = rig:FindFirstChild("Head")
	if avHead and rigHead and rigHead:IsA("BasePart") and rigHead.Transparency < 0.9 then
		local avFace = avHead:FindFirstChild("face") or avHead:FindFirstChild("Face") or avHead:FindFirstChildOfClass("Decal")
		if avFace and avFace:IsA("Decal") and avFace.Texture ~= "" then
			local rigFace = rigHead:FindFirstChild("face") or rigHead:FindFirstChild("Face") or rigHead:FindFirstChildOfClass("Decal")
			if rigFace and rigFace:IsA("Decal") then
				rigFace.Texture = avFace.Texture
				rigFace.Color3 = avFace.Color3
				rigFace.Transparency = avFace.Transparency
			else
				local fc = avFace:Clone()
				fc.Name = "face"
				fc.Parent = rigHead
			end
		end
	end

	for _, child in ipairs(rig:GetChildren()) do
		if child:IsA("CharacterMesh") then
			child:Destroy()
		end
	end
	for _, child in ipairs(avatar:GetChildren()) do
		if child:IsA("CharacterMesh") then
			local limbName = YOURSELF_BODYPART_TO_LIMB[child.BodyPart]
			if limbName and not preserveLimbs[limbName] then
				local cm = child:Clone()
				cm.Parent = rig
			end
		end
	end

	local rigAtts = {}
	local function indexAtts(container)
		if not container then return end
		for _, d in ipairs(container:GetDescendants()) do
			if d:IsA("Attachment") and d.Parent and d.Parent:IsA("BasePart") and not rigAtts[d.Name] then
				rigAtts[d.Name] = d
			end
		end
	end
	for _, info in ipairs(YOURSELF_R6_LIMBS) do
		indexAtts(rig:FindFirstChild(info.Name))
	end
	indexAtts(rig)

	local existingAcc = {}
	for _, child in ipairs(rig:GetChildren()) do
		if child:IsA("Accessory") then
			existingAcc[child.Name] = true
		end
	end

	for _, avAcc in ipairs(avatar:GetChildren()) do
		if avAcc:IsA("Accessory") and not existingAcc[avAcc.Name] then
			local origHandle = avAcc:FindFirstChild("Handle")
			local okC, accClone = pcall(function() return avAcc:Clone() end)
			if okC and accClone then
				for _, d in ipairs(accClone:GetDescendants()) do
					if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
						d:Destroy()
					elseif d:IsA("BasePart") then
						d.Anchored = false
						d.CanCollide = false
						d.CanQuery = false
						d.CanTouch = false
						d.Massless = true
					end
				end

				local handle = accClone:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") then
					for _, w in ipairs(handle:GetChildren()) do
						if w:IsA("Weld") or w:IsA("WeldConstraint") or w:IsA("Motor6D") then
							w:Destroy()
						end
					end

					local matchedRigAtt, matchedHandleAtt = nil, nil
					for _, att in ipairs(handle:GetChildren()) do
						if att:IsA("Attachment") and rigAtts[att.Name] then
							matchedRigAtt = rigAtts[att.Name]
							matchedHandleAtt = att
							break
						end
					end

					if matchedRigAtt and matchedHandleAtt then
						local targetPart = matchedRigAtt.Parent
						pcall(function()
							handle.CFrame = matchedRigAtt.WorldCFrame * matchedHandleAtt.CFrame:Inverse()
						end)
						local weld = Instance.new("Weld")
						weld.Name = "AccessoryWeld"
						weld.Part0 = targetPart
						weld.Part1 = handle
						weld.C0 = matchedRigAtt.CFrame
						weld.C1 = matchedHandleAtt.CFrame
						weld.Parent = handle
						accClone.Parent = rig
					else
						local origWeld = origHandle and origHandle:FindFirstChildOfClass("Weld")
						local origTargetName = (origWeld and origWeld.Part0 and origWeld.Part0.Name) or "Head"
						local avTarget = avatar:FindFirstChild(origTargetName) or avHead
						local rigTarget = rig:FindFirstChild(origTargetName) or rigHead
						if avTarget and avTarget:IsA("BasePart") and rigTarget and rigTarget:IsA("BasePart") and origHandle and origHandle:IsA("BasePart") then
							local relCF = avTarget.CFrame:ToObjectSpace(origHandle.CFrame)
							pcall(function() handle.CFrame = rigTarget.CFrame * relCF end)
							local weld = Instance.new("Weld")
							weld.Name = "AccessoryWeld"
							weld.Part0 = rigTarget
							weld.Part1 = handle
							weld.C0 = relCF
							weld.C1 = CFrame.new()
							weld.Parent = handle
							accClone.Parent = rig
						else
							accClone:Destroy()
						end
					end
				else
					accClone:Destroy()
				end
			end
		end
	end

	return true
end
local function fixGreenbeltHeadband(rig, skinData)
	if not rig or type(skinData) ~= "table" then return end
	local ch = canonicalCharName(skinData.CharName or skinData.SourceCharName or ""):gsub("[%s_%-]", "")
	if ch ~= "guest1337" then return end
	local idLow = (skinData.IdLower or tostring(skinData.Id or "")):lower()
	local nameLow = (skinData.NameLower or tostring(skinData.Name or "")):lower()
	if not (idLow:find("greenbelt", 1, true) or idLow:find("green_belt", 1, true) or nameLow:find("greenbelt", 1, true) or nameLow:find("green belt", 1, true)) then
		return
	end
	local head = rig:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then return end

	local LIFT_Y = 0.18
	local function isHeadbandName(s)
		local l = tostring(s or ""):lower()
		return l:find("headband", 1, true) ~= nil
			or l:find("bandana", 1, true) ~= nil
			or l:find("band", 1, true) ~= nil
			or l:find("ribbon", 1, true) ~= nil
			or l:find("headstrap", 1, true) ~= nil
			or (l:find("belt", 1, true) ~= nil and not l:find("waist", 1, true))
	end

	local function isHairName(s)
		local l = tostring(s or ""):lower()
		return l:find("hair", 1, true) ~= nil
	end

	local movedParts = {}
	local function liftJoint(j)
		if j:GetAttribute("__SCGreenbeltFixed") then return false end
		local p0, p1 = j.Part0, j.Part1
		if not p0 or not p1 then return false end
		local other = (p0 == head and p1) or (p1 == head and p0) or nil
		if not other or not other:IsA("BasePart") or other == head then return false end
		local acc = other:FindFirstAncestorWhichIsA("Accoutrement")
		local checkName = (acc and acc.Name) or (other.Parent and other.Parent ~= rig and other.Parent.Name) or other.Name
		if isHairName(checkName) or isHairName(other.Name) then return false end
		local isNamed = isHeadbandName(checkName) or isHeadbandName(other.Name)
		local isFrontHeadAcc = (acc ~= nil) and (other.Position.Y <= head.Position.Y + 0.35)
		if not isNamed and not isFrontHeadAcc then return false end

		j:SetAttribute("__SCGreenbeltFixed", true)
		movedParts[other] = true
		if j:IsA("Weld") or j:IsA("Motor6D") then
			if p0 == head then
				j.C0 = CFrame.new(0, LIFT_Y, 0) * j.C0
			else
				j.C1 = CFrame.new(0, LIFT_Y, 0) * j.C1
			end
			return true
		elseif j:IsA("WeldConstraint") then
			local wasEn = j.Enabled
			j.Enabled = false
			pcall(function()
				other.CFrame = head.CFrame * CFrame.new(0, LIFT_Y, 0) * head.CFrame:ToObjectSpace(other.CFrame)
			end)
			j.Enabled = wasEn
			return true
		end
		return false
	end

	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("Weld") or d:IsA("Motor6D") or d:IsA("WeldConstraint") then
			liftJoint(d)
		end
	end
end


local function resolveTwoTimeDaggerTemplate(skinData, mergedCfg, origMergedCfg)
	if type(skinData) == "table" then
		local rawCfg = type(skinData.Config) == "table" and skinData.Config or nil
		if not rawCfg and typeof(skinData.Folder) == "Instance" then
			local cm = skinData.Folder:FindFirstChild("Config")
			if cm and cm:IsA("ModuleScript") then
				local okC, resC = pcall(require, cm)
				if okC and type(resC) == "table" then rawCfg = resC end
			end
		end
		if type(rawCfg) == "table" then
			if typeof(rawCfg.DaggerTemplate) == "Instance" then
				return rawCfg.DaggerTemplate
			end
			if type(rawCfg.Instances) == "table" and typeof(rawCfg.Instances.DaggerTemplate) == "Instance" then
				return rawCfg.Instances.DaggerTemplate
			end
		end
		if typeof(skinData.Folder) == "Instance" then
			local cm = skinData.Folder:FindFirstChild("Config")
			local gf = (cm and cm:FindFirstChild("GhostFire")) or skinData.Folder:FindFirstChild("GhostFire")
			if gf and gf:IsA("Model") and gf:FindFirstChildWhichIsA("BasePart", true) then
				return gf
			end
		end
	end
	if type(mergedCfg) == "table" then
		if typeof(mergedCfg.DaggerTemplate) == "Instance" then
			return mergedCfg.DaggerTemplate
		end
		if type(mergedCfg.Instances) == "table" and typeof(mergedCfg.Instances.DaggerTemplate) == "Instance" then
			return mergedCfg.Instances.DaggerTemplate
		end
	end
	if type(origMergedCfg) == "table" then
		if type(origMergedCfg.Instances) == "table" and typeof(origMergedCfg.Instances.DaggerTemplate) == "Instance" then
			return origMergedCfg.Instances.DaggerTemplate
		end
		if typeof(origMergedCfg.DaggerTemplate) == "Instance" then
			return origMergedCfg.DaggerTemplate
		end
	end
	return resolvePath(ReplicatedStorage, { "Assets", "Survivors", "TwoTime", "Config", "GhostFire" })
end

local function attachTwoTimeDaggerToRig(rig, character, skinData, mergedCfg, origMergedCfg)
	if not rig or not skinData or canonicalCharName(skinData.CharName) ~= "twotime" then return nil, nil end
	local tpl = resolveTwoTimeDaggerTemplate(skinData, mergedCfg, origMergedCfg)
	if not tpl or typeof(tpl) ~= "Instance" then return nil, nil end

	for _, ch in ipairs(rig:GetChildren()) do
		if ch:IsA("Model") and ch.Name:lower() == "ghostfire" then
			pcall(function() ch:Destroy() end)
		end
	end

	local okC, clone = pcall(function() return tpl:Clone() end)
	if not okC or not clone then return nil, nil end
	clone.Name = "GhostFire"

	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d.Name:lower() == "ghostfirehandle" then
				d.Transparency = 1
				d:SetAttribute("__SCDW", true)
			end
		end
	end

	local part0Name = "Torso"
	if character then
		local realMotor = character:FindFirstChild("GhostfireHandle", true)
		if realMotor and realMotor:IsA("Motor6D") and realMotor.Part0 then
			part0Name = realMotor.Part0.Name
		end
	end

	local motor = clone:FindFirstChild("GhostfireHandle", true)
	if not (motor and motor:IsA("Motor6D")) then
		motor = clone:FindFirstChildWhichIsA("Motor6D", true)
	end
	local targetLimb = rig:FindFirstChild(part0Name) or rig:FindFirstChild("Torso") or rig:FindFirstChild("Right Arm") or getRigRootPart(rig)
	if motor and motor:IsA("Motor6D") and targetLimb then
		motor.Part0 = targetLimb
		if not motor.Part1 then
			local hp = clone:FindFirstChild("GhostfireHandle", true)
			if hp and hp:IsA("BasePart") then
				motor.Part1 = hp
			else
				motor.Part1 = clone:FindFirstChildWhichIsA("BasePart", true)
			end
		end
	elseif targetLimb then
		local hp = clone:FindFirstChild("GhostfireHandle", true) or clone:FindFirstChildWhichIsA("BasePart", true)
		if hp and hp:IsA("BasePart") then
			motor = Instance.new("Motor6D")
			motor.Name = "GhostfireHandle"
			motor.Part0 = targetLimb
			motor.Part1 = hp
			motor.C0 = CFrame.new(1.1856, -0.7879, -0.1455, 0, 0, -1, 0, 1, 0, 1, 0, 0)
			motor.C1 = CFrame.new()
			motor.Parent = clone
		end
	end

	clone.Parent = rig
	return clone, motor
end

local function spawnClientOnlyVisualRig(character, sourceRig, lifeModel, skinData, origMergedCfg, mergedCfg, animIdMap, origAnimIdToKey)
	local realHRP = getRigRootPart(character)
	local realHum = character:FindFirstChildOfClass("Humanoid")
	local realAnimator = realHum and realHum:FindFirstChildOfClass("Animator")
	if not realHRP then return false end

	local okClone, localRig = pcall(function() return sourceRig:Clone() end)
	if not okClone or not localRig then return false end

	localRig.Name = "__SkinChangerLocalRig"

	if RigBuilderMod and type(RigBuilderMod.SanitizeRig) == "function" then
		pcall(RigBuilderMod.SanitizeRig, localRig)
	end
	if lifeModel then
		applyLifeAppearanceSafe(localRig, lifeModel)
	end

	local localDaggerModel, localDaggerMotor = attachTwoTimeDaggerToRig(localRig, character, skinData, mergedCfg, origMergedCfg)
	local localDaggerVFX = {}
	if localDaggerModel then
		for _, dv in ipairs(localDaggerModel:GetDescendants()) do
			if VFX_CLASSES[dv.ClassName] then
				table.insert(localDaggerVFX, dv)
			end
		end
	end

	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("AudioPlayer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			local nl = d.Name:lower()
			if nl:find("hitbox") then
				d:Destroy()
			else
				d.Anchored = false
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
			end
		end
	end

	IO.PurgeDefaultWeapon(localRig, skinData)

	if isNarratorSkin(skinData) then
		purgeNarratorVoidstarFromRig(localRig)
	elseif skinData.CharName == "Noli" then
		attachNoliVoidstarToRig(localRig, mergedCfg, skinData)
	end
	if canonicalCharName(skinData.CharName) == "azure" then
		for _, child in ipairs(localRig:GetChildren()) do
			local cnl = child.Name:lower()
			if child:IsA("Model") and (cnl == "misterbeast" or cnl:find("golem", 1, true)) then
				pcall(function() child:Destroy() end)
			end
		end
	end

	if RigBuilderMod and type(RigBuilderMod.ApplyExpression) == "function" then
		pcall(RigBuilderMod.ApplyExpression, localRig, mergedCfg)
	end

	pcall(Yourself.Apply, localRig, skinData)
	pcall(fixGreenbeltHeadband, localRig, skinData)

	local localHead = localRig:FindFirstChild("Head")
	local localFaceDecal = nil
	local localFaceImages = {}
	local localFaceGui = nil
	do
		local faceDecals = {}
		local faceGuis = {}
		local seenFaceObj = {}

		local function isHeadOverlayName(s)
			local l = tostring(s or ""):lower()
			return l:find("shadow", 1, true) ~= nil or l:find("shade", 1, true) ~= nil
				or l:find("dark", 1, true) ~= nil or l:find("overlay", 1, true) ~= nil
				or l:find("eye", 1, true) ~= nil or l:find("mask", 1, true) ~= nil
				or l:find("scar", 1, true) ~= nil or l:find("blush", 1, true) ~= nil
				or l:find("tear", 1, true) ~= nil or l:find("bandage", 1, true) ~= nil
				or l:find("visor", 1, true) ~= nil or l:find("gradient", 1, true) ~= nil
				or l:find("gloom", 1, true) ~= nil or l:find("vignette", 1, true) ~= nil
		end

		local function collectFromContainer(container, allowAnyFront)
			if not container then return end
			for _, child in ipairs(container:GetDescendants()) do
				if not seenFaceObj[child] and not child:FindFirstAncestorWhichIsA("Accoutrement") then
					local nl = child.Name:lower()
					local pl = child.Parent and child.Parent.Name:lower() or ""
					if child:IsA("Decal") then
						if not isHeadOverlayName(nl) and not isHeadOverlayName(pl) then
							local isNamedFace = nl == "face" or nl:find("face", 1, true) or nl:find("expr", 1, true)
								or pl:find("face", 1, true) or pl:find("expr", 1, true)
							if isNamedFace or (allowAnyFront and child.Face == Enum.NormalId.Front and nl == "decal") then
								seenFaceObj[child] = true
								table.insert(faceDecals, child)
							end
						end
					elseif child:IsA("SurfaceGui") and child.Enabled then
						if not isHeadOverlayName(nl) and not isHeadOverlayName(pl) then
							local imgs = {}
							for _, d in ipairs(child:GetDescendants()) do
								if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Visible then
									table.insert(imgs, d)
								end
							end
							if #imgs > 0 then
								seenFaceObj[child] = true
								table.insert(faceGuis, { Gui = child, Images = imgs })
							end
						end
					end
				end
			end
		end

		if localHead and localHead:IsA("BasePart") then
			collectFromContainer(localHead, true)
		end
		for _, d in ipairs(localRig:GetDescendants()) do
			if d:IsA("BasePart") and d ~= localHead and not d:FindFirstAncestorWhichIsA("Accoutrement") then
				local nl = d.Name:lower()
				if not isHeadOverlayName(nl) and (nl:find("expr", 1, true) or nl == "face" or nl:find("faceholder", 1, true) or nl:find("facepart", 1, true)) then
					collectFromContainer(d, true)
				end
			end
		end

		if #faceGuis > 0 then
			localFaceGui = faceGuis[1].Gui
			localFaceImages = faceGuis[1].Images
			for i = 2, #faceGuis do
				local gn = faceGuis[i].Gui.Name:lower()
				if gn == "face" or gn:find("face", 1, true) or gn:find("expr", 1, true) then
					faceGuis[i].Gui.Enabled = false
				end
			end
			for _, dec in ipairs(faceDecals) do
				local dn = dec.Name:lower()
				if dn == "face" or dn:find("face", 1, true) or dn:find("expr", 1, true) then
					dec:SetAttribute("__SCFaceDup", true)
					dec.Transparency = 1
				end
			end
		elseif #faceDecals > 0 then
			for i = #faceDecals, 1, -1 do
				local dec = faceDecals[i]
				local pl = dec.Parent and dec.Parent.Name:lower() or ""
				if dec.Transparency < 0.95 and dec.Texture ~= "" and (pl:find("expr", 1, true) or dec.Name:lower():find("expr", 1, true)) then
					localFaceDecal = dec
					break
				end
			end
			if not localFaceDecal then
				for i = #faceDecals, 1, -1 do
					if faceDecals[i].Transparency < 0.95 and faceDecals[i].Texture ~= "" then
						localFaceDecal = faceDecals[i]
						break
					end
				end
			end
			localFaceDecal = localFaceDecal or faceDecals[#faceDecals]
			for _, dec in ipairs(faceDecals) do
				if dec ~= localFaceDecal then
					local dn = dec.Name:lower()
					if dn == "face" or dn:find("face", 1, true) or dn:find("expr", 1, true) then
						dec:SetAttribute("__SCFaceDup", true)
						dec.Transparency = 1
					end
				end
			end
		end
	end

	local localHRP = getRigRootPart(localRig)
	if not localHRP then
		localRig:Destroy()
		return false
	end

	localRig.PrimaryPart = localHRP
	localHRP.Anchored = true
	localHRP.CanCollide = false
	localHRP.CanQuery = false
	localHRP.CanTouch = false

	local localHum = localRig:FindFirstChildOfClass("Humanoid")
	if not localHum then
		localHum = Instance.new("Humanoid")
		localHum.Parent = localRig
	end
	localHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	localHum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	localHum.PlatformStand = true
	localHum.AutoRotate = false
	localHum.EvaluateStateMachine = false

	local localAnimator = localHum:FindFirstChildOfClass("Animator")
	if not localAnimator then
		localAnimator = Instance.new("Animator")
		localAnimator.Parent = localHum
	end

	local localRigParts = {}
	local localRigDecals = {}
	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(localRigParts, d)
		elseif (d:IsA("Decal") or d:IsA("Texture")) and not d:GetAttribute("__SCFaceDup") then
			table.insert(localRigDecals, { Inst = d, Base = d.Transparency })
		end
	end
	table.insert(State.ActiveConnections, localRig.DescendantAdded:Connect(function(d)
		if isNarratorSkin(skinData) and isNarratorVoidstarArtifact(d, skinData) then
			pcall(function() d:Destroy() end)
			return
		end
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			table.insert(localRigParts, d)
		elseif (d:IsA("Decal") or d:IsA("Texture")) and not d:GetAttribute("__SCFaceDup") then
			table.insert(localRigDecals, { Inst = d, Base = d.Transparency })
		end
	end))
	local function disableLocalRigCollision()
		for i = #localRigParts, 1, -1 do
			local p = localRigParts[i]
			if p and p.Parent then
				if p.CanCollide then p.CanCollide = false end
				if p.CanQuery then p.CanQuery = false end
				if p.CanTouch then p.CanTouch = false end
			else
				table.remove(localRigParts, i)
			end
		end
	end
	disableLocalRigCollision()
	local localCoreCollideParts = {}
	for _, nm in ipairs({ "HumanoidRootPart", "Head", "Torso", "UpperTorso", "LowerTorso" }) do
		local cp = localRig:FindFirstChild(nm)
		if cp and cp:IsA("BasePart") then
			table.insert(localCoreCollideParts, cp)
		end
	end
	if #localCoreCollideParts > 0 then
		table.insert(State.ActiveConnections, RunService.Stepped:Connect(function()
			for i = 1, #localCoreCollideParts do
				local cp = localCoreCollideParts[i]
				if cp and cp.Parent and cp.CanCollide then
					cp.CanCollide = false
				end
			end
		end))
	end

	local realBodyRefParts = {}
	do
		-- Exclude Head because Head is hidden via Transparency=1 to keep native ShiftLock offset intact
		local coreNames = { "Torso", "UpperTorso", "LowerTorso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
		for _, nm in ipairs(coreNames) do
			local p = character:FindFirstChild(nm)
			if p and p:IsA("BasePart") and p.Transparency < 0.9 and State.HiddenRealHeadParts[p] == nil then
				table.insert(realBodyRefParts, { Part = p, Base = p.Transparency, BaseMat = p.Material, BaseColor = p.Color })
			end
		end
		if #realBodyRefParts == 0 then
			for _, d in ipairs(character:GetDescendants()) do
				if d:IsA("BasePart") and d ~= realHRP and d.Name ~= "Head" and d.Transparency < 0.9 and State.HiddenRealHeadParts[d] == nil then
					local nl = d.Name:lower()
					if not nl:find("hitbox", 1, true) and not isDynamicPropName(nl) then
						table.insert(realBodyRefParts, { Part = d, Base = d.Transparency, BaseMat = d.Material, BaseColor = d.Color })
						if #realBodyRefParts >= 6 then break end
					end
				end
			end
		end
	end
	local lastInvisAlpha = -1
	local lastFpAlpha = -1
	local isStalkerSkin = canonicalCharName(skinData.CharName) == "stalker"
	local stalkerRigVFX = {}
	local lastStalkerVFXOff = false
	if isStalkerSkin then
		for _, d in ipairs(localRig:GetDescendants()) do
			if VFX_CLASSES[d.ClassName] and d.Enabled then
				table.insert(stalkerRigVFX, d)
			end
		end
	end

	local STONE_MATERIALS = {
		[Enum.Material.Slate] = true,
		[Enum.Material.Rock] = true,
		[Enum.Material.Cobblestone] = true,
		[Enum.Material.Granite] = true,
		[Enum.Material.Concrete] = true,
		[Enum.Material.Basalt] = true,
	}
	local isPetrified = false
	local savedPartStyle = {}
	local savedClothing = {}
	local savedBodyColors = nil

	local function setPetrifiedState(active, stoneMat, stoneColor)
		if active == isPetrified then return end
		isPetrified = active
		if active then
			local mat = stoneMat or Enum.Material.Slate
			local col = stoneColor or Color3.fromRGB(115, 115, 115)

			table.clear(savedPartStyle)
			for i = #localRigParts, 1, -1 do
				local lp = localRigParts[i]
				if lp and lp.Parent and lp ~= localHRP and not lp:GetAttribute("__SCDW") then
					local sm = lp:FindFirstChildOfClass("SpecialMesh")
					table.insert(savedPartStyle, {
						Part = lp,
						Mat = lp.Material,
						Color = lp.Color,
						MeshTex = lp:IsA("MeshPart") and lp.TextureID or nil,
						SM = sm,
						SMTex = sm and sm.TextureId or nil,
					})
				end
			end

			savedBodyColors = nil
			local bc = localRig:FindFirstChildOfClass("BodyColors")
			if bc then
				savedBodyColors = {
					Inst = bc,
					Head = bc.HeadColor3,
					Torso = bc.TorsoColor3,
					LA = bc.LeftArmColor3,
					RA = bc.RightArmColor3,
					LL = bc.LeftLegColor3,
					RL = bc.RightLegColor3,
				}
				bc.HeadColor3 = col
				bc.TorsoColor3 = col
				bc.LeftArmColor3 = col
				bc.RightArmColor3 = col
				bc.LeftLegColor3 = col
				bc.RightLegColor3 = col
			end

			table.clear(savedClothing)
			for _, child in ipairs(localRig:GetChildren()) do
				if child:IsA("Shirt") then
					table.insert(savedClothing, { Inst = child, Prop = "ShirtTemplate", Val = child.ShirtTemplate })
					child.ShirtTemplate = ""
				elseif child:IsA("Pants") then
					table.insert(savedClothing, { Inst = child, Prop = "PantsTemplate", Val = child.PantsTemplate })
					child.PantsTemplate = ""
				elseif child:IsA("ShirtGraphic") then
					table.insert(savedClothing, { Inst = child, Prop = "Graphic", Val = child.Graphic })
					child.Graphic = ""
				end
			end

			for _, entry in ipairs(savedPartStyle) do
				local lp = entry.Part
				if lp and lp.Parent then
					pcall(function()
						lp.Material = mat
						lp.Color = col
						if lp:IsA("MeshPart") and lp.TextureID ~= "" then
							lp.TextureID = ""
						end
						if entry.SM and entry.SM.Parent and entry.SM.TextureId ~= "" then
							entry.SM.TextureId = ""
						end
					end)
				end
			end
		else
			for _, entry in ipairs(savedPartStyle) do
				local lp = entry.Part
				if lp and lp.Parent then
					pcall(function()
						lp.Material = entry.Mat
						lp.Color = entry.Color
						if entry.MeshTex ~= nil and lp:IsA("MeshPart") then
							lp.TextureID = entry.MeshTex
						end
						if entry.SM and entry.SM.Parent and entry.SMTex ~= nil then
							entry.SM.TextureId = entry.SMTex
						end
					end)
				end
			end
			table.clear(savedPartStyle)

			if savedBodyColors and savedBodyColors.Inst and savedBodyColors.Inst.Parent then
				local bc = savedBodyColors.Inst
				bc.HeadColor3 = savedBodyColors.Head
				bc.TorsoColor3 = savedBodyColors.Torso
				bc.LeftArmColor3 = savedBodyColors.LA
				bc.RightArmColor3 = savedBodyColors.RA
				bc.LeftLegColor3 = savedBodyColors.LL
				bc.RightLegColor3 = savedBodyColors.RL
			end
			savedBodyColors = nil

			for _, c in ipairs(savedClothing) do
				if c.Inst and c.Inst.Parent then
					pcall(function() c.Inst[c.Prop] = c.Val end)
				end
			end
			table.clear(savedClothing)
		end
	end

	destroyLocalRig()
	localRig.Parent = workspace.CurrentCamera or workspace
	localRig:PivotTo(realHRP.CFrame)
	State.LocalRig = localRig

	local localPropMap = {}
	local localGunParts = {}
	local localGunSet = {}
	local localBackGunParts = {}
	local localBackGunSet = {}
	local isChanceSkin = canonicalCharName(skinData.CharName) == "chance"
	local localCoinParts = {}
	local localCoinSet = {}
	local localCoinBaseTrans = {}
	local realCoinParts = {}
	local realCoinSet = {}
	local coinFlipAnimUntil = 0
	local isJaneDoeSkin = canonicalCharName(skinData.CharName):gsub("[%s_%-]", "") == "janedoe"
	local localCrystalParts = {}
	local localCrystalSet = {}
	local localCrystalBaseTrans = {}
	local realCrystalParts = {}
	local realCrystalSet = {}
	local crystalAnimTrack = nil
	local crystalAnimVisibleUntil = 0
	local crystalRealWasVisible = false
	local localHatchetParts = {}
	local localHatchetSet = {}
	local localHatchetBaseTrans = {}
	local localBackHatchetParts = {}
	local localBackHatchetSet = {}
	local localBackHatchetBaseTrans = {}
	local realHatchetParts = {}
	local realHatchetSet = {}
	local realHatchetSawInvis = false
	local hatchetAnimTrack = nil
	local hatchetAnimVisibleUntil = 0
	local function isHatchetOnlyName(s)
		return s:find("hatchet", 1, true) ~= nil or s:find("axe", 1, true) ~= nil
			or s:find("chop", 1, true) ~= nil or s:find("cleaver", 1, true) ~= nil
			or s:find("pickaxe", 1, true) ~= nil or s:find("shovel", 1, true) ~= nil
			or s:find("hammer", 1, true) ~= nil or s:find("machete", 1, true) ~= nil
			or s:find("blade", 1, true) ~= nil or s:find("sword", 1, true) ~= nil
			or s:find("fork", 1, true) ~= nil or s:find("melee", 1, true) ~= nil
			or (isJaneDoeSkin and (s:find("weapon", 1, true) ~= nil or s:find("tool", 1, true) ~= nil))
	end
	local function isCrystalOnlyName(s)
		if isHatchetOnlyName(s) then return false end
		return s:find("crystal", 1, true) ~= nil or s:find("pitch", 1, true) ~= nil
			or s:find("shard", 1, true) ~= nil or s:find("gem", 1, true) ~= nil
			or s:find("orb", 1, true) ~= nil or s:find("potion", 1, true) ~= nil
			or s:find("flask", 1, true) ~= nil or s:find("projectile", 1, true) ~= nil
	end
	local isTwoTimeSkin = canonicalCharName(skinData.CharName) == "twotime"
	if isTwoTimeSkin and lifeModel then
		local life2Model = resolveLifeAppearance(skinData, 2)
		if life2Model and life2Model ~= lifeModel then
			local swappedToLife2 = false
			local function checkSecondLife()
				if swappedToLife2 or not localRig or not localRig.Parent then return end
				local livesAttr = character:GetAttribute("Lives") or character:GetAttribute("CurrentLife")
				local isSecond = (character:GetAttribute("SecondLife") == true)
					or (type(livesAttr) == "number" and livesAttr == 1 and realHum and realHum.MaxHealth <= 55)
					or (realHum and realHum.MaxHealth > 0 and realHum.MaxHealth <= 55)
				if isSecond then
					swappedToLife2 = true
					applyLifeAppearanceSafe(localRig, life2Model)
				end
			end
			table.insert(State.ActiveConnections, character.AttributeChanged:Connect(checkSecondLife))
			if realHum then
				table.insert(State.ActiveConnections, realHum:GetPropertyChangedSignal("MaxHealth"):Connect(checkSecondLife))
			end
		end
	end
	local localDaggerParts = {}
	local localDaggerSet = {}
	local localDaggerBaseTrans = {}
	local realDaggerParts = {}
	local realDaggerSet = {}
	local realDaggerVFX = {}
	local realDaggerVFXSet = {}
	local function isDaggerName(s)
		if s:find("ritualmarker", 1, true) ~= nil or s:find("respawn", 1, true) ~= nil then return false end
		return s:find("ghostfire", 1, true) ~= nil or s:find("dagger", 1, true) ~= nil or s:find("knife", 1, true) ~= nil
			or s:find("blade", 1, true) ~= nil or s:find("ritual", 1, true) ~= nil
			or s:find("ceremonial", 1, true) ~= nil or s:find("shiv", 1, true) ~= nil
			or s:find("kunai", 1, true) ~= nil or s:find("stiletto", 1, true) ~= nil
			or (isTwoTimeSkin and (s:find("sword", 1, true) ~= nil or s:find("weapon", 1, true) ~= nil or s:find("scythe", 1, true) ~= nil or s:find("sickle", 1, true) ~= nil))
	end
	if isTwoTimeSkin and localDaggerMotor then
		local function syncDaggerMotorPart0(inst)
			if inst:IsA("Motor6D") and inst.Name:lower() == "ghostfirehandle" and inst.Part0 then
				local limb = localRig:FindFirstChild(inst.Part0.Name)
				if limb and limb:IsA("BasePart") and localDaggerMotor.Parent and localDaggerMotor.Part0 ~= limb then
					localDaggerMotor.Part0 = limb
				end
			end
		end
		for _, d in ipairs(character:GetDescendants()) do syncDaggerMotorPart0(d) end
		table.insert(State.ActiveConnections, character.DescendantAdded:Connect(syncDaggerMotorPart0))
	end
	local function isGunName(s)
		return s:find("gun", 1, true) ~= nil or s:find("flint", 1, true) ~= nil
			or s:find("revolver", 1, true) ~= nil or s:find("pistol", 1, true) ~= nil
			or s:find("rifle", 1, true) ~= nil or s:find("sniper", 1, true) ~= nil
			or s:find("chamber", 1, true) ~= nil
	end
	local function hasRealMesh(part)
		if part:IsA("MeshPart") then
			return part.MeshId ~= ""
		end
		local sm = part:FindFirstChildWhichIsA("SpecialMesh")
		if sm and sm.MeshType == Enum.MeshType.FileMesh and sm.MeshId ~= "" then
			return true
		end
		return false
	end
	local torsoAttachedParts = {}
	for _, j in ipairs(localRig:GetDescendants()) do
		if j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D") then
			local p0, p1 = j.Part0, j.Part1
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				local n0, n1 = p0.Name:lower(), p1.Name:lower()
				if n0 == "torso" or n0 == "uppertorso" then
					torsoAttachedParts[p1] = true
				elseif n1 == "torso" or n1 == "uppertorso" then
					torsoAttachedParts[p0] = true
				end
			end
		end
	end
	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("BasePart") then
			local low = d.Name:lower()
			local pLow = d.Parent and d.Parent.Name:lower() or ""
			if isDynamicPropName(low) or isDynamicPropName(pLow) then
				localPropMap[low] = localPropMap[low] or {}
				table.insert(localPropMap[low], d)
				if pLow ~= "" and pLow ~= localRig.Name:lower() then
					localPropMap[pLow] = localPropMap[pLow] or {}
					table.insert(localPropMap[pLow], d)
				end
				if isGunName(low) or isGunName(pLow) then
					if torsoAttachedParts[d] or low:find("back", 1, true) ~= nil then
						if not localBackGunSet[d] then
							localBackGunSet[d] = true
							table.insert(localBackGunParts, d)
						end
					elseif not localGunSet[d] then
						localGunSet[d] = true
						table.insert(localGunParts, d)
					end
				end
				if (low:find("coin", 1, true) or pLow:find("coin", 1, true)) and not localCoinSet[d] then
					localCoinSet[d] = true
					localCoinBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
					table.insert(localCoinParts, d)
				end
			end
			if isChanceSkin and not DYNAMIC_PART_SKIP[low] and not localCoinSet[d] then
				local curC = d
				for _ = 1, 4 do
					if not curC or curC == localRig then break end
					local cn = curC.Name:lower()
					if cn:find("coin", 1, true) or cn:find("penny", 1, true) or cn:find("token", 1, true) or cn:find("chip", 1, true) then
						localCoinSet[d] = true
						localCoinBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
						table.insert(localCoinParts, d)
						break
					end
					curC = curC.Parent
				end
			end
			if isJaneDoeSkin and not DYNAMIC_PART_SKIP[low] then
				local curJ = d
				for _ = 1, 4 do
					if not curJ or curJ == localRig then break end
					local jn = curJ.Name:lower()
					if not localHatchetSet[d] and not localBackHatchetSet[d] and isHatchetOnlyName(jn) then
						local isBack = torsoAttachedParts[d] or low:find("back", 1, true) ~= nil or pLow:find("back", 1, true) ~= nil
							or low:find("holster", 1, true) ~= nil or low:find("sheath", 1, true) ~= nil
						if isBack then
							localBackHatchetSet[d] = true
							localBackHatchetBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
							table.insert(localBackHatchetParts, d)
						else
							localHatchetSet[d] = true
							localHatchetBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
							table.insert(localHatchetParts, d)
						end
						break
					elseif not localCrystalSet[d] and isCrystalOnlyName(jn) then
						localCrystalSet[d] = true
						localCrystalBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
						table.insert(localCrystalParts, d)
						break
					end
					curJ = curJ.Parent
				end
			end
			if isTwoTimeSkin and not DYNAMIC_PART_SKIP[low] and not localDaggerSet[d] then
				local cur = d
				local matchedDag = false
				for _ = 1, 4 do
					if not cur or cur == localRig then break end
					if isDaggerName(cur.Name:lower()) then
						matchedDag = true
						break
					end
					cur = cur.Parent
				end
				if matchedDag then
					localDaggerSet[d] = true
					localDaggerBaseTrans[d] = d.Transparency < 0.95 and d.Transparency or 0
					table.insert(localDaggerParts, d)
				end
			end
		end
	end
	for _, j in ipairs(localRig:GetDescendants()) do
		if j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D") then
			local p0, p1 = j.Part0, j.Part1
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				local n0, n1 = p0.Name:lower(), p1.Name:lower()
				if localGunSet[p0] and not localGunSet[p1] and not localBackGunSet[p1] and not DYNAMIC_PART_SKIP[n1] then
					localGunSet[p1] = true
					table.insert(localGunParts, p1)
				elseif localGunSet[p1] and not localGunSet[p0] and not localBackGunSet[p0] and not DYNAMIC_PART_SKIP[n0] then
					localGunSet[p0] = true
					table.insert(localGunParts, p0)
				end
				if localBackGunSet[p0] and not localBackGunSet[p1] and not localGunSet[p1] and not DYNAMIC_PART_SKIP[n1] then
					localBackGunSet[p1] = true
					table.insert(localBackGunParts, p1)
				elseif localBackGunSet[p1] and not localBackGunSet[p0] and not localGunSet[p0] and not DYNAMIC_PART_SKIP[n0] then
					localBackGunSet[p0] = true
					table.insert(localBackGunParts, p0)
				end
				if localCoinSet[p0] and not localCoinSet[p1] and not DYNAMIC_PART_SKIP[n1] then
					localCoinSet[p1] = true
					localCoinBaseTrans[p1] = p1.Transparency < 0.95 and p1.Transparency or 0
					table.insert(localCoinParts, p1)
				elseif localCoinSet[p1] and not localCoinSet[p0] and not DYNAMIC_PART_SKIP[n0] then
					localCoinSet[p0] = true
					localCoinBaseTrans[p0] = p0.Transparency < 0.95 and p0.Transparency or 0
					table.insert(localCoinParts, p0)
				end
				if isJaneDoeSkin then
					local function isBodyLikeJD(nm)
						return DYNAMIC_PART_SKIP[nm] or nm:find("arm", 1, true) ~= nil or nm:find("hand", 1, true) ~= nil
							or nm:find("sleeve", 1, true) ~= nil or nm:find("cuff", 1, true) ~= nil or nm:find("glove", 1, true) ~= nil
							or nm:find("torso", 1, true) ~= nil or nm:find("leg", 1, true) ~= nil or nm:find("head", 1, true) ~= nil
					end
					if localCrystalSet[p0] and not localCrystalSet[p1] and not localHatchetSet[p1] and not isBodyLikeJD(n1) then
						localCrystalSet[p1] = true
						localCrystalBaseTrans[p1] = p1.Transparency < 0.95 and p1.Transparency or 0
						table.insert(localCrystalParts, p1)
					elseif localCrystalSet[p1] and not localCrystalSet[p0] and not localHatchetSet[p0] and not isBodyLikeJD(n0) then
						localCrystalSet[p0] = true
						localCrystalBaseTrans[p0] = p0.Transparency < 0.95 and p0.Transparency or 0
						table.insert(localCrystalParts, p0)
					end
					if localHatchetSet[p0] and not localHatchetSet[p1] and not localBackHatchetSet[p1] and not localCrystalSet[p1] and not isBodyLikeJD(n1) then
						localHatchetSet[p1] = true
						localHatchetBaseTrans[p1] = p1.Transparency < 0.95 and p1.Transparency or 0
						table.insert(localHatchetParts, p1)
					elseif localHatchetSet[p1] and not localHatchetSet[p0] and not localBackHatchetSet[p0] and not localCrystalSet[p0] and not isBodyLikeJD(n0) then
						localHatchetSet[p0] = true
						localHatchetBaseTrans[p0] = p0.Transparency < 0.95 and p0.Transparency or 0
						table.insert(localHatchetParts, p0)
					end
					if localBackHatchetSet[p0] and not localBackHatchetSet[p1] and not localHatchetSet[p1] and not localCrystalSet[p1] and not isBodyLikeJD(n1) then
						localBackHatchetSet[p1] = true
						localBackHatchetBaseTrans[p1] = p1.Transparency < 0.95 and p1.Transparency or 0
						table.insert(localBackHatchetParts, p1)
					elseif localBackHatchetSet[p1] and not localBackHatchetSet[p0] and not localHatchetSet[p0] and not localCrystalSet[p0] and not isBodyLikeJD(n0) then
						localBackHatchetSet[p0] = true
						localBackHatchetBaseTrans[p0] = p0.Transparency < 0.95 and p0.Transparency or 0
						table.insert(localBackHatchetParts, p0)
					end
				end
				if isTwoTimeSkin then
					local function isBodyLikeName(nm)
						return DYNAMIC_PART_SKIP[nm] or nm:find("arm", 1, true) ~= nil or nm:find("hand", 1, true) ~= nil
							or nm:find("sleeve", 1, true) ~= nil or nm:find("cuff", 1, true) ~= nil or nm:find("glove", 1, true) ~= nil
							or nm:find("torso", 1, true) ~= nil or nm:find("leg", 1, true) ~= nil or nm:find("head", 1, true) ~= nil
					end
					if localDaggerSet[p0] and not localDaggerSet[p1] and not isBodyLikeName(n1) then
						localDaggerSet[p1] = true
						localDaggerBaseTrans[p1] = p1.Transparency < 0.95 and p1.Transparency or 0
						table.insert(localDaggerParts, p1)
					elseif localDaggerSet[p1] and not localDaggerSet[p0] and not isBodyLikeName(n0) then
						localDaggerSet[p0] = true
						localDaggerBaseTrans[p0] = p0.Transparency < 0.95 and p0.Transparency or 0
						table.insert(localDaggerParts, p0)
					end
				end
			end
		end
	end
	if isChanceSkin and #localCoinParts > 1 then
		local adj = {}
		local handWelded = {}
		for _, cp in ipairs(localCoinParts) do adj[cp] = {} end
		for _, j in ipairs(localRig:GetDescendants()) do
			if j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D") then
				local p0, p1 = j.Part0, j.Part1
				if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
					if localCoinSet[p0] and localCoinSet[p1] then
						table.insert(adj[p0], p1)
						table.insert(adj[p1], p0)
					elseif localCoinSet[p0] then
						local n1 = p1.Name:lower()
						if n1 == "right arm" or n1 == "left arm" or n1 == "righthand" or n1 == "lefthand" then
							handWelded[p0] = true
						end
					elseif localCoinSet[p1] then
						local n0 = p0.Name:lower()
						if n0 == "right arm" or n0 == "left arm" or n0 == "righthand" or n0 == "lefthand" then
							handWelded[p1] = true
						end
					end
				end
			end
		end
		local visited = {}
		local groups = {}
		for _, cp in ipairs(localCoinParts) do
			if not visited[cp] then
				local grp = {}
				local q = { cp }
				visited[cp] = true
				local isHand = false
				while #q > 0 do
					local cur = table.remove(q, 1)
					table.insert(grp, cur)
					if handWelded[cur] then isHand = true end
					for _, nb in ipairs(adj[cur] or {}) do
						if not visited[nb] then
							visited[nb] = true
							table.insert(q, nb)
						end
					end
				end
				table.insert(groups, { Parts = grp, Hand = isHand })
			end
		end
		if #groups > 1 then
			local bestIdx = 1
			for gi, g in ipairs(groups) do
				if g.Hand then bestIdx = gi; break end
			end
			local kept = {}
			table.clear(localCoinSet)
			for gi, g in ipairs(groups) do
				if gi == bestIdx then
					for _, cp in ipairs(g.Parts) do
						localCoinSet[cp] = true
						table.insert(kept, cp)
					end
				else
					for _, cp in ipairs(g.Parts) do
						IO.HidePart(cp)
					end
				end
			end
			localCoinParts = kept
		end
	end
	local localCrystalHasRealMesh = false
	for _, cp in ipairs(localCrystalParts) do
		if hasRealMesh(cp) then
			localCrystalHasRealMesh = true
			break
		end
	end
	local localHatchetHasRealMesh = false
	for _, hp in ipairs(localHatchetParts) do
		if hasRealMesh(hp) then
			localHatchetHasRealMesh = true
			break
		end
	end
	if isJaneDoeSkin and #localHatchetParts == 0 then
		for _, j in ipairs(localRig:GetDescendants()) do
			if j:IsA("WeldConstraint") or j:IsA("Weld") or j:IsA("Motor6D") then
				local p0, p1 = j.Part0, j.Part1
				if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
					local n0, n1 = p0.Name:lower(), p1.Name:lower()
					local arm0 = (n0 == "right arm" or n0 == "left arm" or n0 == "righthand" or n0 == "lefthand")
					local arm1 = (n1 == "right arm" or n1 == "left arm" or n1 == "righthand" or n1 == "lefthand")
					local cand = (arm0 and not DYNAMIC_PART_SKIP[n1] and p1) or (arm1 and not DYNAMIC_PART_SKIP[n0] and p0) or nil
					if cand and not localCrystalSet[cand] and not localHatchetSet[cand] and not isRealAccessoryOrCosmetic(cand, localRig) then
						local cn = cand.Name:lower()
						if not (cn:find("arm", 1, true) or cn:find("hand", 1, true) or cn:find("sleeve", 1, true) or cn:find("cuff", 1, true) or cn:find("glove", 1, true)) then
							localHatchetSet[cand] = true
							localHatchetBaseTrans[cand] = cand.Transparency < 0.95 and cand.Transparency or 0
							table.insert(localHatchetParts, cand)
							if hasRealMesh(cand) then localHatchetHasRealMesh = true end
						end
					end
				end
			end
		end
	end
	if isJaneDoeSkin then
		local function hideJDPropInit(list)
			for _, lp in ipairs(list) do
				if lp and lp.Parent and not lp:GetAttribute("__SCDW") then
					lp.Transparency = 1
					for _, sub in ipairs(lp:GetDescendants()) do
						if sub:IsA("Decal") or sub:IsA("Texture") then
							sub.Transparency = 1
						elseif sub:IsA("ParticleEmitter") or sub:IsA("Trail") or sub:IsA("Beam") or sub:IsA("Light") then
							sub.Enabled = false
						end
					end
				end
			end
		end
		hideJDPropInit(localCrystalParts)
		hideJDPropInit(localHatchetParts)
	end
	local localBackHatchetHasRealMesh = false
	for _, bp in ipairs(localBackHatchetParts) do
		if hasRealMesh(bp) then
			localBackHatchetHasRealMesh = true
			break
		end
	end
	local localDaggerHasRealMesh = false
	for _, dp in ipairs(localDaggerParts) do
		if hasRealMesh(dp) then
			localDaggerHasRealMesh = true
			break
		end
	end
	local localGunHasRealMesh = false
	for _, gp in ipairs(localGunParts) do
		if hasRealMesh(gp) then
			localGunHasRealMesh = true
			break
		end
	end
	local function isAnchorPlaceholder(part, isGunGroup)
		if part.ClassName == "Part" and part.Size.Magnitude < 0.05 and part:FindFirstChildWhichIsA("DataModelMesh") == nil then
			return true
		end
		if isGunGroup and localGunHasRealMesh and not hasRealMesh(part) then
			return true
		end
		return false
	end
	for _, bp in ipairs(localBackGunParts) do
		if bp and bp.Parent and not bp:GetAttribute("__SCDW") then
			bp.Transparency = 0
		end
	end

	local isolateReal = IO.IsJason(skinData)
	local keepRealProps = {}
	local propSyncPairs = {}
	local propHandled = {}
	local propGraceEnd = os.clock() + 8

	local function bindRealProp(d)
		if not d:IsA("BasePart") then return end
		if IO.IsForcedMeshPart(d, skinData) then return end
		if isChanceSkin then
			local curC = d
			local isRealCoinEarly = false
			for _ = 1, 4 do
				if not curC or curC == character then break end
				local cn = curC.Name:lower()
				if cn:find("coin", 1, true) or cn:find("penny", 1, true) or cn:find("token", 1, true) or cn:find("chip", 1, true) then
					isRealCoinEarly = true
					break
				end
				curC = curC.Parent
			end
			if isRealCoinEarly then
				propHandled[d] = true
				if not realCoinSet[d] then
					realCoinSet[d] = true
					table.insert(realCoinParts, d)
				end
				State.HiddenRealParts[d] = true
				d.LocalTransparencyModifier = 1
				for _, sub in ipairs(d:GetDescendants()) do
					if sub:IsA("Decal") or sub:IsA("Texture") then
						if State.HiddenRealDecals[sub] == nil then State.HiddenRealDecals[sub] = sub.Transparency end
						sub.Transparency = 1
					elseif sub:IsA("SurfaceGui") or sub:IsA("BillboardGui") then
						if State.HiddenRealGuis[sub] == nil then State.HiddenRealGuis[sub] = sub.Enabled end
						sub.Enabled = false
					elseif VFX_CLASSES[sub.ClassName] then
						if State.HiddenRealVFX[sub] == nil then
							local isSeq = sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail")
							State.HiddenRealVFX[sub] = isSeq and { Enabled = sub.Enabled, Transparency = sub.Transparency } or sub.Enabled
						end
						sub.Enabled = false
						if sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail") then
							sub.Transparency = INVIS_NUM_SEQ
						end
					end
				end
				return
			end
		end
		if isRealAccessoryOrCosmetic(d, character) then return end
		local low = d.Name:lower()
		local pLow = d.Parent and d.Parent.Name:lower() or ""
		if isTwoTimeSkin and not DYNAMIC_PART_SKIP[low] then
			local curD = d
			local isRealDag = false
			for _ = 1, 5 do
				if not curD or curD == character then break end
				if isDaggerName(curD.Name:lower()) then
					isRealDag = true
					break
				end
				curD = curD.Parent
			end
			if isRealDag then
				propHandled[d] = true
				if low ~= "ghostfirehandle" and not realDaggerSet[d] then
					realDaggerSet[d] = true
					table.insert(realDaggerParts, d)
				end
				State.HiddenRealParts[d] = true
				d.LocalTransparencyModifier = 1
				for _, sub in ipairs(d:GetDescendants()) do
					if sub:IsA("Decal") or sub:IsA("Texture") then
						if State.HiddenRealDecals[sub] == nil then State.HiddenRealDecals[sub] = sub.Transparency end
						sub.Transparency = 1
					elseif VFX_CLASSES[sub.ClassName] then
						if not realDaggerVFXSet[sub] then
							realDaggerVFXSet[sub] = true
							table.insert(realDaggerVFX, sub)
						end
						if sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail") then
							if State.HiddenRealVFX[sub] == nil then
								State.HiddenRealVFX[sub] = { Enabled = sub.Enabled, Transparency = sub.Transparency }
							end
							sub.Transparency = INVIS_NUM_SEQ
						elseif sub:IsA("Light") then
							if State.HiddenRealVFX[sub] == nil then State.HiddenRealVFX[sub] = sub.Enabled end
							sub.Enabled = false
						end
					end
				end
				return
			end
		end
		if low:find("arm", 1, true) or low:find("hand", 1, true) or low:find("leg", 1, true) or low:find("torso", 1, true) or low:find("head", 1, true) or low:find("limb", 1, true) then
			return
		end
		local function hideRealPropCompletely(part)
			State.HiddenRealParts[part] = true
			part.LocalTransparencyModifier = 1
			for _, sub in ipairs(part:GetDescendants()) do
				if sub:IsA("Decal") or sub:IsA("Texture") then
					if State.HiddenRealDecals[sub] == nil then State.HiddenRealDecals[sub] = sub.Transparency end
					sub.Transparency = 1
				elseif sub:IsA("SurfaceGui") or sub:IsA("BillboardGui") then
					if State.HiddenRealGuis[sub] == nil then State.HiddenRealGuis[sub] = sub.Enabled end
					sub.Enabled = false
				elseif VFX_CLASSES[sub.ClassName] then
					if State.HiddenRealVFX[sub] == nil then
						local isSeq = sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail")
						State.HiddenRealVFX[sub] = isSeq and { Enabled = sub.Enabled, Transparency = sub.Transparency } or sub.Enabled
					end
					sub.Enabled = false
					if sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail") then
						sub.Transparency = INVIS_NUM_SEQ
					end
				end
			end
		end
		if isJaneDoeSkin then
			local curJ = d
			local realKind = nil
			for _ = 1, 4 do
				if not curJ or curJ == character then break end
				local jn = curJ.Name:lower()
				if isHatchetOnlyName(jn) then
					realKind = "hatchet"
					break
				elseif isCrystalOnlyName(jn) then
					realKind = "crystal"
					break
				end
				curJ = curJ.Parent
			end
			if realKind == "hatchet" then
				propHandled[d] = true
				if not realHatchetSet[d] then
					realHatchetSet[d] = true
					table.insert(realHatchetParts, d)
				end
				if #localHatchetParts > 0 then
					hideRealPropCompletely(d)
				else
					keepRealProps[d] = true
					State.HiddenRealParts[d] = nil
					d.LocalTransparencyModifier = 0
				end
				return
			elseif realKind == "crystal" then
				propHandled[d] = true
				if not realCrystalSet[d] then
					realCrystalSet[d] = true
					table.insert(realCrystalParts, d)
				end
				if #localCrystalParts > 0 then
					hideRealPropCompletely(d)
				else
					keepRealProps[d] = true
					State.HiddenRealParts[d] = nil
					d.LocalTransparencyModifier = 0
				end
				return
			end
		end
		if not (isDynamicPropName(low) or isDynamicPropName(pLow)) then return end
		propHandled[d] = true

		local matched = nil
		local isGunPair = false

		if (isGunName(low) or isGunName(pLow)) and #localGunParts > 0 then
			matched = localGunParts
			isGunPair = true
		elseif (low:find("coin", 1, true) or pLow:find("coin", 1, true)) and #localCoinParts > 0 then
			matched = localCoinParts
		else
			matched = localPropMap[low] or localPropMap[pLow]
		end

		if matched and #matched > 0 then
			table.insert(propSyncPairs, { realPart = d, localParts = matched, isGun = isGunPair })
			State.HiddenRealParts[d] = true
			d.LocalTransparencyModifier = 1
		else
			-- Never leak default skin props onto the custom skin
			State.HiddenRealParts[d] = true
			d.LocalTransparencyModifier = 1
		end
	end

	for _, d in ipairs(character:GetDescendants()) do
		bindRealProp(d)
	end
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(bindRealProp))
	if isChanceSkin and #localCoinParts > 0 then
		local wsPlayersCoin = workspace:FindFirstChild("Players")
		local function isOtherPlayerDesc(inst)
			if not wsPlayersCoin then return false end
			if inst:IsDescendantOf(wsPlayersCoin) and not inst:IsDescendantOf(character) then
				return true
			end
			return false
		end
		local function hideWorkspaceCoinPart(inst)
			if not inst or not inst.Parent or realCoinSet[inst] then return end
			realCoinSet[inst] = true
			table.insert(realCoinParts, inst)
			State.HiddenRealParts[inst] = true
			inst.LocalTransparencyModifier = 1
			for _, sub in ipairs(inst:GetDescendants()) do
				if sub:IsA("Decal") or sub:IsA("Texture") then
					if State.HiddenRealDecals[sub] == nil then State.HiddenRealDecals[sub] = sub.Transparency end
					sub.Transparency = 1
				elseif sub:IsA("SurfaceGui") or sub:IsA("BillboardGui") then
					if State.HiddenRealGuis[sub] == nil then State.HiddenRealGuis[sub] = sub.Enabled end
					sub.Enabled = false
				elseif VFX_CLASSES[sub.ClassName] then
					if State.HiddenRealVFX[sub] == nil then
						local isSeq = sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail")
						State.HiddenRealVFX[sub] = isSeq and { Enabled = sub.Enabled, Transparency = sub.Transparency } or sub.Enabled
					end
					sub.Enabled = false
					if sub:IsA("ParticleEmitter") or sub:IsA("Beam") or sub:IsA("Trail") then
						sub.Transparency = INVIS_NUM_SEQ
					end
				end
			end
		end
		local function checkWorkspaceCoin(inst)
			if not inst or not inst.Parent or not inst:IsA("BasePart") then return end
			if inst:IsDescendantOf(localRig) or inst:IsDescendantOf(character) or isOtherPlayerDesc(inst) then return end
			if realCoinSet[inst] then return end
			local isNamedCoin = false
			local cur = inst
			for _ = 1, 4 do
				if not cur or cur == workspace then break end
				local n = cur.Name:lower()
				if n:find("coin", 1, true) or n:find("flipcoin", 1, true) or n:find("penny", 1, true) or n:find("token", 1, true) then
					isNamedCoin = true
					break
				end
				cur = cur.Parent
			end
			local function evalDistAndHide()
				if not inst or not inst.Parent or realCoinSet[inst] or not realHRP or not realHRP.Parent then return end
				local dist = (inst.Position - realHRP.Position).Magnitude
				if isNamedCoin and dist <= 32 then
					hideWorkspaceCoinPart(inst)
				elseif (not isNamedCoin) and (os.clock() < coinFlipAnimUntil) and dist <= 16 and inst.Size.Magnitude <= 4.0 then
					hideWorkspaceCoinPart(inst)
				end
			end
			evalDistAndHide()
			if not realCoinSet[inst] and (isNamedCoin or os.clock() < coinFlipAnimUntil) then
				task.defer(evalDistAndHide)
			end
		end
		table.insert(State.ActiveConnections, workspace.DescendantAdded:Connect(checkWorkspaceCoin))
	end

	local dynamicGraceEnd = os.clock() + 8
	local dynamicParts = {}
	local dynamicBound = {}
	local localPartIndex = {}

	local function dynParentKey(p)
		local par = p.Parent
		if not par or par == character or par == localRig then return "" end
		return par.Name:lower()
	end

	local function indexLocalPart(p)
		local nl = p.Name:lower()
		if DYNAMIC_PART_SKIP[nl] then return end
		local pk = nl .. "|" .. dynParentKey(p)
		localPartIndex[pk] = localPartIndex[pk] or {}
		table.insert(localPartIndex[pk], p)
		if not DYNAMIC_GENERIC_NAMES[nl] then
			localPartIndex[nl] = localPartIndex[nl] or {}
			table.insert(localPartIndex[nl], p)
		end
	end

	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("BasePart") then indexLocalPart(d) end
	end

	local function isTransformFormPart(inst)
		local cur = inst
		for _ = 1, 4 do
			if not cur or cur == character or cur == localRig then break end
			local n = cur.Name:lower()
			if n:find("bat", 1, true) or n:find("ascension", 1, true) or n:find("ascend", 1, true) then
				return true
			end
			cur = cur.Parent
		end
		return false
	end

	local function bindDynamicPart(d, isInitial)
		if not d:IsA("BasePart") or dynamicBound[d] or propHandled[d] then return end
		if d:IsDescendantOf(localRig) then return end
		if IO.IsForcedMeshPart(d, skinData) then return end
		local nl = d.Name:lower()
		local pl = d.Parent and d.Parent.Name:lower() or ""
		local isForm = isTransformFormPart(d)
		if DYNAMIC_PART_SKIP[nl] or nl:find("hitbox", 1, true) or nl:find("camera", 1, true)
			or (not isForm and (nl:find("arm", 1, true) or nl:find("hand", 1, true) or nl:find("leg", 1, true) or nl:find("torso", 1, true) or nl:find("limb", 1, true))) then
			return
		end
		if not isForm and (nl:find("face", 1, true) or nl:find("expr", 1, true) or nl:find("eye", 1, true) or nl:find("mouth", 1, true)
			or pl == "head" or pl:find("face", 1, true) or pl:find("expr", 1, true)) then
			return
		end
		if isNarratorVoidstarArtifact(d, skinData) then return end
		if not isForm and isRealAccessoryOrCosmetic(d, character) then return end

		local invisible = d.Transparency >= 0.95
		if isInitial then
			if not invisible and not isForm then return end
		elseif not invisible and not isForm and os.clock() <= dynamicGraceEnd then
			return
		end

		local locals = localPartIndex[nl .. "|" .. dynParentKey(d)]
		if not locals and not DYNAMIC_GENERIC_NAMES[nl] then
			locals = localPartIndex[nl]
		end
		if not isForm and not locals then return end
		dynamicBound[d] = true
		local baseTrans = {}
		if locals then
			for _, lp in ipairs(locals) do baseTrans[lp] = lp.Transparency end
		end
		if isForm then
			keepRealProps[d] = true
			State.HiddenRealParts[d] = nil
			pcall(function() d.LocalTransparencyModifier = 0 end)
		else
			State.HiddenRealParts[d] = true
			pcall(function() d.LocalTransparencyModifier = 1 end)
		end
		table.insert(dynamicParts, { Real = d, Locals = locals, Base = baseTrans, Applied = false, IsForm = isForm })
	end

	for _, d in ipairs(character:GetDescendants()) do
		bindDynamicPart(d, true)
	end
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(function(d)
		bindDynamicPart(d, false)
	end))

	hideRealCharacterLocally(character, keepRealProps, skinData)

	local isNarrator = isNarratorSkin(skinData)
	local narratorHandParts = {}
	local narratorHandDecals = {}
	local narratorHandVFX = {}
	local narratorHandTrack = nil
	local narratorHandRevealToken = 0

	if isNarrator then
		for _, d in ipairs(localRig:GetDescendants()) do
			if d:IsA("BasePart") and d ~= localHRP then
				local nl = d.Name:lower()
				local pl = d.Parent and d.Parent.Name:lower() or ""
				local isCore = DYNAMIC_PART_SKIP[nl] or nl:find("hitbox", 1, true) or nl:find("camera", 1, true)
					or nl:find("voidstar", 1, true) or pl:find("voidstar", 1, true)
				local isHandName = nl:find("hand", 1, true) or nl:find("finger", 1, true) or nl:find("palm", 1, true)
					or nl:find("wrist", 1, true) or nl:find("glove", 1, true) or nl:find("ring", 1, true)
					or nl:find("puppet", 1, true) or nl:find("claw", 1, true) or nl:find("giant", 1, true)
					or pl:find("hand", 1, true) or pl:find("puppet", 1, true) or pl:find("glove", 1, true)
					or pl:find("claw", 1, true) or pl:find("giant", 1, true)
				if not isCore and (d.Transparency >= 0.95 or isHandName) then
					table.insert(narratorHandParts, { Part = d, BaseTrans = d.Transparency })
					for _, sub in ipairs(d:GetDescendants()) do
						if sub:IsA("Decal") or sub:IsA("Texture") then
							table.insert(narratorHandDecals, { Inst = sub, BaseTrans = sub.Transparency })
						elseif sub:IsA("ParticleEmitter") or sub:IsA("Trail") or sub:IsA("Beam") then
							table.insert(narratorHandVFX, { Inst = sub, BaseEnabled = sub.Enabled })
						end
					end
				end
			end
		end
	end

	local function setNarratorHandsVisible(visible)
		if not isNarrator or #narratorHandParts == 0 then return end
		for _, entry in ipairs(narratorHandParts) do
			if entry.Part and entry.Part.Parent then
				entry.Part.Transparency = visible and 0 or entry.BaseTrans
				entry.Part.LocalTransparencyModifier = 0
			end
		end
		for _, entry in ipairs(narratorHandDecals) do
			if entry.Inst and entry.Inst.Parent then
				entry.Inst.Transparency = visible and 0 or entry.BaseTrans
			end
		end
		for _, entry in ipairs(narratorHandVFX) do
			if entry.Inst and entry.Inst.Parent then
				entry.Inst.Enabled = visible and true or entry.BaseEnabled
			end
		end
	end

	local function pulseNarratorHands(duration)
		if not isNarrator or #narratorHandParts == 0 then return end
		narratorHandRevealToken += 1
		local tok = narratorHandRevealToken
		setNarratorHandsVisible(true)
		task.delay(duration or 2.4, function()
			if narratorHandRevealToken == tok and narratorHandTrack == nil then
				setNarratorHandsVisible(false)
			end
		end)
	end

	if isNarrator then
		local lastPos = realHRP.Position
		local nextNarrCheck = 0
		table.insert(State.ActiveConnections, RunService.Heartbeat:Connect(function()
			local now = os.clock()
			if now < nextNarrCheck then return end
			nextNarrCheck = now + 0.1
			if not realHRP or not realHRP.Parent then return end
			local curPos = realHRP.Position
			local dist = (curPos - lastPos).Magnitude
			lastPos = curPos
			if dist > 20 then
				pulseNarratorHands(2.2)
				spawnNarratorHandsForAction("Teleport", realHRP, skinData, mergedCfg, nil)
			end
		end))
	end

	local origExecs = extractExecutionConfigs(origMergedCfg)
	local newExecs = extractExecutionConfigs(mergedCfg)
	local execByOrigKillerId = {}
	local origExecPlayerIds = {}
	local defaultNewExec = newExecs["Execution"]
	if not defaultNewExec then
		for _, e in pairs(newExecs) do defaultNewExec = e; break end
	end
	for k, oExec in pairs(origExecs) do
		if oExec.PlayerId then origExecPlayerIds[oExec.PlayerId] = true end
		local targetExec = newExecs[k] or (oExec.IsExec and defaultNewExec) or nil
		if targetExec then
			execByOrigKillerId[oExec.KillerId] = targetExec
		end
	end

	local animObjCache = {}
	local trackPool = {}
	local preloadList = {}
	local MAX_TRACKS_PER_ANIM = 8

	local function loadTrackSlot(targetId)
		local animObj = animObjCache[targetId]
		if not animObj then
			animObj = Instance.new("Animation")
			animObj.AnimationId = targetId
			animObjCache[targetId] = animObj
			table.insert(preloadList, animObj)
		end
		local okLoad, tr = pcall(function() return localAnimator:LoadAnimation(animObj) end)
		if okLoad and tr then
			local pool = trackPool[targetId]
			if not pool then
				pool = {}
				trackPool[targetId] = pool
			end
			local slot = { Track = tr, Busy = false }
			table.insert(pool, slot)
			table.insert(State.LocalRigTracks, tr)
			return slot
		end
		return nil
	end

	local function acquireTrackSlot(targetId)
		local pool = trackPool[targetId]
		if pool then
			for _, slot in ipairs(pool) do
				if not slot.Busy and (not slot.Track or not slot.Track.IsPlaying) then
					slot.Busy = true
					return slot
				end
			end
			for _, slot in ipairs(pool) do
				if not slot.Busy then
					slot.Busy = true
					return slot
				end
			end
		end
		if not pool or #pool < MAX_TRACKS_PER_ANIM then
			local slot = loadTrackSlot(targetId)
			if slot then
				slot.Busy = true
				return slot
			end
		end
		local extra = loadTrackSlot(targetId)
		if extra then
			extra.Busy = true
			return extra
		end
		return pool and pool[1] or nil
	end

	local function queuePreload(targetId)
		if targetId and targetId ~= "rbxassetid://0" and not animObjCache[targetId] then
			local anim = Instance.new("Animation")
			anim.AnimationId = targetId
			animObjCache[targetId] = anim
			table.insert(preloadList, anim)
		end
	end
	for _, targetId in pairs(animIdMap) do
		queuePreload(targetId)
	end
	if mergedCfg and type(mergedCfg.Animations) == "table" then
		local newAnimFlat = flattenAssetTable(mergedCfg.Animations, "")
		for _, targetId in pairs(newAnimFlat) do
			queuePreload(targetId)
		end
	end
	for _, e in pairs(newExecs) do
		queuePreload(e.KillerId)
		queuePreload(e.PlayerId)
	end
	if #preloadList > 0 then
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync(preloadList) end)
		end)
	end

	local isDoughJohnDoe = canonicalCharName(skinData.CharName) == "johndoe"
		and ((skinData.IdLower and skinData.IdLower:find("dough", 1, true) ~= nil)
			or (skinData.NameLower and skinData.NameLower:find("dough", 1, true) ~= nil))
	local doughShakerParts = {}
	local doughShakerDecals = {}
	local doughShakerVFX = {}
	local doughShakerTrack = nil

	if isDoughJohnDoe then
		for _, d in ipairs(localRig:GetDescendants()) do
			if d:IsA("BasePart") and d ~= localHRP then
				local nl = d.Name:lower()
				local pl = d.Parent and d.Parent.Name:lower() or ""
				local isCore = DYNAMIC_PART_SKIP[nl] or nl:find("hitbox", 1, true) or nl:find("camera", 1, true)
				local isShakerName = nl:find("salt", 1, true) or nl:find("shaker", 1, true) or nl:find("pepper", 1, true)
					or nl:find("spice", 1, true) or nl:find("season", 1, true) or nl:find("flour", 1, true)
					or nl:find("sugar", 1, true) or nl:find("jar", 1, true) or nl:find("bottle", 1, true)
					or pl:find("salt", 1, true) or pl:find("shaker", 1, true) or pl:find("season", 1, true)
					or pl:find("flour", 1, true) or pl:find("sugar", 1, true)
				if not isCore and (isShakerName or d.Transparency >= 0.95) then
					d:SetAttribute("__SCDoughShaker", true)
					table.insert(doughShakerParts, { Part = d, BaseTrans = d.Transparency })
					for _, sub in ipairs(d:GetDescendants()) do
						if sub:IsA("Decal") or sub:IsA("Texture") then
							table.insert(doughShakerDecals, { Inst = sub, BaseTrans = sub.Transparency })
						elseif sub:IsA("ParticleEmitter") then
							table.insert(doughShakerVFX, { Inst = sub, BaseEnabled = sub.Enabled })
						end
					end
				end
			end
		end
	end

	local doughShakerVisibleUntil = 0

	local function setDoughShakerVisible(visible)
		if not isDoughJohnDoe or #doughShakerParts == 0 then return end
		for _, entry in ipairs(doughShakerParts) do
			if entry.Part and entry.Part.Parent then
				entry.Part.Transparency = visible and 0 or entry.BaseTrans
				entry.Part.LocalTransparencyModifier = 0
			end
		end
		for _, entry in ipairs(doughShakerDecals) do
			if entry.Inst and entry.Inst.Parent then
				entry.Inst.Transparency = visible and 0 or entry.BaseTrans
			end
		end
		for _, entry in ipairs(doughShakerVFX) do
			if entry.Inst and entry.Inst.Parent then
				entry.Inst.Enabled = visible and true or entry.BaseEnabled
			end
		end
	end

	if isDoughJohnDoe and #doughShakerParts > 0 then
		table.insert(State.ActiveConnections, workspace.DescendantAdded:Connect(function(inst)
			if inst:IsA("BasePart") and inst.Name:lower() == "shadow" and not inst:GetAttribute("__SC_JD_VFX") then
				if realHRP and realHRP.Parent and (inst.Position - realHRP.Position).Magnitude <= 16 then
					doughShakerVisibleUntil = os.clock() + 2.2
					setDoughShakerVisible(true)
				end
			end
		end))
	end

	local activeTrackMap = {}
	local activeVictimState = nil

	local isGuest1337Skin = canonicalCharName(skinData.CharName):gsub("[%s_%-]", "") == "guest1337"
	local guestNormalPunchId = nil
	local guestParryPunchId = nil
	local guestParryReadyUntil = 0
	local guestOrigSharedPunch = false
	if isGuest1337Skin and mergedCfg and type(mergedCfg.Animations) == "table" then
		local gNewFlat = flattenAssetTable(mergedCfg.Animations, "")
		for k, id in pairs(gNewFlat) do
			local kl = tostring(k):lower()
			if not (kl:find("victim", 1, true) or kl:find("camera", 1, true) or kl:find("intro", 1, true) or kl:find("victory", 1, true)) then
				if kl == "punch" or kl == "normalpunch" or kl == "punch1" then
					guestNormalPunchId = guestNormalPunchId or id
				elseif kl:find("parry", 1, true) or kl:find("chargedpunch", 1, true) or kl:find("charged_punch", 1, true)
					or kl:find("strongpunch", 1, true) or kl:find("heavypunch", 1, true) or kl:find("counterpunch", 1, true)
					or (kl:find("punch", 1, true) and (kl:find("charge", 1, true) or kl:find("block", 1, true) or kl:find("empower", 1, true))) then
					guestParryPunchId = guestParryPunchId or id
				end
			end
		end
		if guestNormalPunchId and guestParryPunchId and guestNormalPunchId ~= guestParryPunchId then
			local origNormId, origParryId = nil, nil
			if origMergedCfg and type(origMergedCfg.Animations) == "table" then
				local gOrigFlat = flattenAssetTable(origMergedCfg.Animations, "")
				for k, id in pairs(gOrigFlat) do
					local kl = tostring(k):lower()
					if kl == "punch" or kl == "normalpunch" or kl == "punch1" then
						origNormId = origNormId or id
					elseif kl:find("parry", 1, true) or kl:find("chargedpunch", 1, true) or (kl:find("punch", 1, true) and (kl:find("charge", 1, true) or kl:find("block", 1, true))) then
						origParryId = origParryId or id
					end
				end
			end
			guestOrigSharedPunch = (origNormId ~= nil and (origParryId == nil or origParryId == origNormId))
			local function hasGuestParryAttr()
				return character:GetAttribute("Parry") == true
					or character:GetAttribute("CanParry") == true
					or character:GetAttribute("ParryReady") == true
					or character:GetAttribute("ChargedPunch") == true
					or character:GetAttribute("PunchCharged") == true
					or character:GetAttribute("HasParry") == true
					or character:GetAttribute("BlockSuccess") == true
				end
			table.insert(State.ActiveConnections, character.AttributeChanged:Connect(function()
				if hasGuestParryAttr() then
					guestParryReadyUntil = math.max(guestParryReadyUntil, os.clock() + 3.5)
				end
			end))
			table.insert(State.ActiveConnections, character.DescendantAdded:Connect(function(inst)
				if inst:IsA("Sound") then
					local nl = inst.Name:lower()
					if nl:find("blockhit", 1, true) or nl:find("blocksuccess", 1, true) or nl:find("parry", 1, true) or nl:find("deflect", 1, true) then
						guestParryReadyUntil = math.max(guestParryReadyUntil, os.clock() + 3.5)
					end
				end
			end))
		end
	end

	local useDirectRetroLoco = (type(mergedCfg) == "table" and mergedCfg.__SCIsRetroLocomotion == true)
	local realAnimateLocoIds = {}
	do
		local animScript = character:FindFirstChild("Animate")
		if animScript then
			for _, d in ipairs(animScript:GetDescendants()) do
				if d:IsA("Animation") and d.AnimationId ~= "" then
					local nid = normalizeAssetId(d.AnimationId)
					if nid then realAnimateLocoIds[nid] = true end
				end
			end
		end
	end
	local retroLocoTracks = {}
	local activeRetroLocoKey = nil
	if useDirectRetroLoco then
		local skinAnimsFlat = (type(mergedCfg.Animations) == "table") and flattenAssetTable(mergedCfg.Animations, "") or {}
		local locoDefs = {
			Idle = { id = findAnimInSkinFlat(skinAnimsFlat, "Idle") or RETRO_R6_DEFAULTS.Idle, prio = Enum.AnimationPriority.Idle },
			Walk = { id = findAnimInSkinFlat(skinAnimsFlat, "Walk") or RETRO_R6_DEFAULTS.Walk, prio = Enum.AnimationPriority.Movement },
			Run = { id = findAnimInSkinFlat(skinAnimsFlat, "Run") or findAnimInSkinFlat(skinAnimsFlat, "Sprint") or RETRO_R6_DEFAULTS.Run, prio = Enum.AnimationPriority.Movement },
			InjuredIdle = { id = findAnimInSkinFlat(skinAnimsFlat, "InjuredIdle") or RETRO_R6_DEFAULTS.InjuredIdle, prio = Enum.AnimationPriority.Idle },
			InjuredWalk = { id = findAnimInSkinFlat(skinAnimsFlat, "InjuredWalk") or RETRO_R6_DEFAULTS.InjuredWalk, prio = Enum.AnimationPriority.Movement },
			InjuredRun = { id = findAnimInSkinFlat(skinAnimsFlat, "InjuredRun") or findAnimInSkinFlat(skinAnimsFlat, "InjuredSprint") or RETRO_R6_DEFAULTS.InjuredRun, prio = Enum.AnimationPriority.Movement },
		}
		for k, def in pairs(locoDefs) do
			if def.id then
				local aObj = animObjCache[def.id]
				if not aObj then
					aObj = Instance.new("Animation")
					aObj.AnimationId = def.id
					animObjCache[def.id] = aObj
					table.insert(preloadList, aObj)
				end
				local okL, trL = pcall(function() return localAnimator:LoadAnimation(aObj) end)
				if okL and trL then
					trL.Priority = def.prio
					trL.Looped = true
					retroLocoTracks[k] = trL
					table.insert(State.LocalRigTracks, trL)
				end
			end
		end
	end

	local function isNonLocoAbilityName(s)
		if type(s) ~= "string" or s == "" then return false end
		local l = s:lower()
		return l:find("crouch", 1, true) ~= nil or l:find("sk8", 1, true) ~= nil or l:find("skate", 1, true) ~= nil
			or l:find("block", 1, true) ~= nil or l:find("punch", 1, true) ~= nil or l:find("parry", 1, true) ~= nil
			or l:find("charge", 1, true) ~= nil or l:find("stab", 1, true) ~= nil or l:find("slash", 1, true) ~= nil
			or l:find("emote", 1, true) ~= nil or l:find("dance", 1, true) ~= nil or l:find("sit", 1, true) ~= nil
			or l:find("eat", 1, true) ~= nil or l:find("drink", 1, true) ~= nil or l:find("medkit", 1, true) ~= nil
			or l:find("stun", 1, true) ~= nil or l:find("exec", 1, true) ~= nil or l:find("kill", 1, true) ~= nil
	end

	local EXACT_MOVEMENT_KEYS = {
		idle = true, walk = true, run = true, sprint = true,
		injuredidle = true, injuredwalk = true, injuredrun = true, injuredsprint = true,
		walkanim = true, runanim = true, idleanim = true, stand = true,
		jump = true, fall = true, climb = true, jumpanim = true, fallanim = true, climbanim = true,
		animation1 = true, animation2 = true,
	}
	local function isMovementAnimKey(keyStr)
		if type(keyStr) ~= "string" then return false end
		local kl = keyStr:lower():gsub("[^%w]", "")
		return EXACT_MOVEMENT_KEYS[kl] == true
	end

	local function isIdleAnimKey(keyStr)
		if type(keyStr) ~= "string" then return false end
		local kl = keyStr:lower()
		return kl:find("idle", 1, true) ~= nil and not kl:find("walk", 1, true) and not kl:find("run", 1, true) and not kl:find("sprint", 1, true)
	end

	local function computeDesiredWeight(rTrack, isExec)
		if isExec then
			return (rTrack.WeightTarget > 0.001) and rTrack.WeightTarget or 1
		end
		local w = rTrack.WeightCurrent
		if w <= 0.005 and rTrack.WeightTarget <= 0.005 then
			return 0
		end
		return math.max(w, 0.001)
	end

	local function syncTrackStartPos(lTrack, rTrack, isExec, isLooped)
		local realPos = rTrack.TimePosition
		if realPos <= 0 then return end
		local rLen, lLen = rTrack.Length, lTrack.Length
		local startPos = realPos
		if not isExec and isLooped and rLen > 0 and lLen > 0 then
			startPos = ((realPos % rLen) / rLen) * lLen
		elseif lLen > 0 then
			startPos = math.clamp(realPos, 0, math.max(0, lLen - 0.01))
		end
		pcall(function() lTrack.TimePosition = startPos end)
	end

	local function getOrPlayLocalTrack(realTrack)
		if not realTrack or not realTrack.Animation then return end

		local rawId = normalizeAssetId(realTrack.Animation.AnimationId)
		if not rawId then return end

		local mappedKey = (origAnimIdToKey and origAnimIdToKey[rawId]) or ROBLOX_DEFAULT_R6_ANIMS[rawId]
		local execData = execByOrigKillerId[rawId]
		local isExec = execData ~= nil
		local keyOrName = mappedKey or realTrack.Animation.Name
		local isKnownLoco = (not isExec) and (
			isMovementAnimKey(keyOrName)
			or isMovementAnimKey(realTrack.Animation.Name)
			or ROBLOX_DEFAULT_R6_ANIMS[rawId] ~= nil
			or realAnimateLocoIds[rawId] == true
		)
		if useDirectRetroLoco and isKnownLoco then
			local isAbility = isNonLocoAbilityName(keyOrName) or isNonLocoAbilityName(realTrack.Animation.Name)
			if not isAbility then
				return
			end
		end
		local isMove = isKnownLoco
		local isIdle = isMove and (isIdleAnimKey(keyOrName) or (not isMovementAnimKey(keyOrName) and realTrack.Priority == Enum.AnimationPriority.Idle))
		local shouldLoop = (not isExec) and (realTrack.Looped or isMove)

		local existing = activeTrackMap[realTrack]
		if existing then
			local lt = existing.Track
			if lt then
				local targetPrio = isExec and Enum.AnimationPriority.Action4 or realTrack.Priority
				if isMove and not isIdle and targetPrio == Enum.AnimationPriority.Core then
					targetPrio = Enum.AnimationPriority.Movement
				end
				if lt.Priority ~= targetPrio then lt.Priority = targetPrio end
				if lt.Looped ~= shouldLoop then lt.Looped = shouldLoop end
				local w = computeDesiredWeight(realTrack, isExec)
				if w > 0 then
					if not lt.IsPlaying then
						pcall(function() lt:Play(0, w, realTrack.Speed) end)
						syncTrackStartPos(lt, realTrack, isExec, shouldLoop)
						existing.PosSynced = (lt.Length > 0)
					elseif (not shouldLoop) and realTrack.TimePosition < 0.08 and lt.TimePosition > 0.25 then
						syncTrackStartPos(lt, realTrack, isExec, shouldLoop)
					end
				end
			end
			return
		end

		local targetId = (execData and execData.KillerId) or resolveReplacementAnimId(skinData, mergedCfg, animIdMap, realTrack, mappedKey, isKnownLoco) or rawId
		if isGuest1337Skin and guestNormalPunchId and guestParryPunchId and guestNormalPunchId ~= guestParryPunchId then
			local klG = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			if klG:find("blockhit", 1, true) or klG:find("blocksuccess", 1, true) or klG:find("block_hit", 1, true) or klG:find("deflect", 1, true) then
				guestParryReadyUntil = math.max(guestParryReadyUntil, os.clock() + 3.5)
			elseif guestOrigSharedPunch and (targetId == guestNormalPunchId or targetId == guestParryPunchId) then
				local parryActive = (os.clock() < guestParryReadyUntil)
					or character:GetAttribute("Parry") == true
					or character:GetAttribute("CanParry") == true
					or character:GetAttribute("ParryReady") == true
					or character:GetAttribute("ChargedPunch") == true
					or character:GetAttribute("PunchCharged") == true
					or character:GetAttribute("HasParry") == true
				if parryActive then
					targetId = guestParryPunchId
					guestParryReadyUntil = 0
				else
					targetId = guestNormalPunchId
				end
			end
		end
		local isRetroIdle = (targetId == RETRO_R6_DEFAULTS.Idle or targetId == RETRO_R6_DEFAULTS.InjuredIdle)
		local isRetroWalk = (targetId == RETRO_R6_DEFAULTS.Walk or targetId == RETRO_R6_DEFAULTS.InjuredWalk or targetId == "rbxassetid://180426354")
		local isRetroRun = (targetId == RETRO_R6_DEFAULTS.Run or targetId == RETRO_R6_DEFAULTS.InjuredRun)
		local slot = acquireTrackSlot(targetId)
		if not slot then return end
		local lTrack = slot.Track

		local initPrio = isExec and Enum.AnimationPriority.Action4 or realTrack.Priority
		if isMove and not isIdle and initPrio == Enum.AnimationPriority.Core then
			initPrio = Enum.AnimationPriority.Movement
		end
		lTrack.Priority = initPrio
		lTrack.Looped = shouldLoop
		if lTrack.IsPlaying then
			pcall(function() lTrack:Stop(0) end)
		end

		local startWeight = computeDesiredWeight(realTrack, isExec)
		if startWeight > 0 then
			lTrack:Play(0, startWeight, realTrack.Speed)
			syncTrackStartPos(lTrack, realTrack, isExec, shouldLoop)
		end

		activeTrackMap[realTrack] = {
			Track = lTrack,
			Slot = slot,
			Exec = isExec,
			IsMove = isMove,
			IsIdle = isIdle,
			IsRetroIdle = isRetroIdle,
			IsRetroWalk = isRetroWalk,
			IsRetroRun = isRetroRun,
			PosSynced = (lTrack.Length > 0),
			StartedAt = os.clock(),
		}

		if isNarrator then
			local kl = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			local isKillAnim = execData ~= nil or kl:find("execution", 1, true) or kl:find("kill", 1, true)
			local isTeleportAnim = kl:find("teleport", 1, true)
			local isSlamAnim = kl:find("slam", 1, true)
			if isKillAnim or isTeleportAnim or isSlamAnim then
				if #narratorHandParts > 0 then
					narratorHandTrack = realTrack
					narratorHandRevealToken += 1
					setNarratorHandsVisible(true)
					local function hideHandsIfSame()
						if narratorHandTrack == realTrack then
							narratorHandTrack = nil
							setNarratorHandsVisible(false)
						end
					end
					realTrack.Stopped:Once(hideHandsIfSame)
					lTrack.Stopped:Once(hideHandsIfSame)
				end
				spawnNarratorHandsForAction(isTeleportAnim and "Teleport" or "Kill", realHRP, skinData, mergedCfg, targetId)
			end
		end

		if isChanceSkin then
			local kl = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			if kl:find("coin", 1, true) or kl:find("flip", 1, true) then
				local dur = (realTrack.Length and realTrack.Length > 0.2 and realTrack.Length < 6) and realTrack.Length or 2.2
				coinFlipAnimUntil = math.max(coinFlipAnimUntil, os.clock() + dur + 0.35)
			end
		end

		if isJaneDoeSkin then
			local kl = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			if #localCrystalParts > 0 and (kl:find("crystal", 1, true) or kl:find("pitch", 1, true) or kl:find("throw", 1, true) or kl:find("charge", 1, true)) then
				local dur = (realTrack.Length and realTrack.Length > 0.2 and realTrack.Length < 8) and realTrack.Length or 2.0
				crystalAnimTrack = realTrack
				crystalAnimVisibleUntil = math.max(crystalAnimVisibleUntil, os.clock() + dur)
				local function clearCr()
					if crystalAnimTrack == realTrack then
						crystalAnimTrack = nil
						crystalAnimVisibleUntil = 0
					end
				end
				realTrack.Stopped:Once(clearCr)
				lTrack.Stopped:Once(clearCr)
			elseif #localHatchetParts > 0 and (kl:find("hatchet", 1, true) or kl:find("axe", 1, true) or kl:find("swing", 1, true) or kl:find("slash", 1, true) or kl:find("chop", 1, true) or kl:find("attack", 1, true) or kl:find("melee", 1, true)) then
				local dur = (realTrack.Length and realTrack.Length > 0.2 and realTrack.Length < 6) and realTrack.Length or 1.4
				hatchetAnimTrack = realTrack
				hatchetAnimVisibleUntil = math.max(hatchetAnimVisibleUntil, os.clock() + dur)
				local function clearHt()
					if hatchetAnimTrack == realTrack then
						hatchetAnimTrack = nil
						hatchetAnimVisibleUntil = 0
					end
				end
				realTrack.Stopped:Once(clearHt)
				lTrack.Stopped:Once(clearHt)
			end
		end

		if isDoughJohnDoe and #doughShakerParts > 0 then
			local kl = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			if kl:find("digital", 1, true) or kl:find("footprint", 1, true)
				or kl:find("stomp", 1, true) or kl:find("puddle", 1, true)
				or kl:find("shadow", 1, true) or kl:find("trap", 1, true)
				or kl:find("salt", 1, true) or kl:find("shaker", 1, true) then
				doughShakerTrack = realTrack
				doughShakerVisibleUntil = os.clock() + 3.0
				setDoughShakerVisible(true)
				local function hideIfSame()
					if doughShakerTrack == realTrack then
						doughShakerTrack = nil
						doughShakerVisibleUntil = 0
						setDoughShakerVisible(false)
					end
				end
				realTrack.Stopped:Once(hideIfSame)
				lTrack.Stopped:Once(hideIfSame)
			end
		end

		if execData and execData.PlayerId then
			local victimChar = findNearestExecutionVictim(character, realHRP, origExecPlayerIds)
			if victimChar then
				activeVictimState = spawnLocalExecutionVictim(victimChar, realHRP, execData, realTrack)
			end
		end
	end

	if realAnimator then
		for _, tr in ipairs(realAnimator:GetPlayingAnimationTracks()) do
			getOrPlayLocalTrack(tr)
		end
		table.insert(State.ActiveConnections, realAnimator.AnimationPlayed:Connect(getOrPlayLocalTrack))
	end

	do
		local newExprMap = {}
		local origExprIdToKey = {}

		local function extractExprId(val)
			if type(val) == "string" or type(val) == "number" then
				return normalizeAssetId(val)
			elseif type(val) == "table" then
				return normalizeAssetId(val.Texture or val.Image or val.ID or val.Id or val.Face or val[1])
			end
			return nil
		end

		if mergedCfg and type(mergedCfg.Expressions) == "table" then
			for k, v in pairs(mergedCfg.Expressions) do
				local id = extractExprId(v)
				if id then
					newExprMap[tostring(k):lower()] = id
				end
			end
		end
		if origMergedCfg and type(origMergedCfg.Expressions) == "table" then
			for k, v in pairs(origMergedCfg.Expressions) do
				local id = extractExprId(v)
				if id then
					origExprIdToKey[id] = tostring(k):lower()
				end
			end
		end

		local defaultFaceId = newExprMap["default"] or newExprMap["idle"] or newExprMap["normal"]
		if not defaultFaceId then
			if localFaceDecal and localFaceDecal.Texture ~= "" then
				defaultFaceId = normalizeAssetId(localFaceDecal.Texture) or localFaceDecal.Texture
			elseif #localFaceImages > 0 and localFaceImages[1].Image ~= "" then
				defaultFaceId = normalizeAssetId(localFaceImages[1].Image) or localFaceImages[1].Image
			end
		end

		local hasCustomExpressions = next(newExprMap) ~= nil and (localFaceDecal ~= nil or #localFaceImages > 0)
		if hasCustomExpressions then
			local currentAppliedFaceId = defaultFaceId
			local exprPulseToken = 0
			local isInPulse = false

			local function pickSkinExpr(...)
				for i = 1, select("#", ...) do
					local key = select(i, ...)
					if key then
						local id = newExprMap[key:lower()]
						if id then return id end
					end
				end
				return nil
			end

			local function applyFaceTexture(assetId)
				if not assetId or assetId == "" or assetId == currentAppliedFaceId then return end
				currentAppliedFaceId = assetId
				if localFaceDecal and localFaceDecal.Parent then
					pcall(function() localFaceDecal.Texture = assetId end)
				end
				for _, img in ipairs(localFaceImages) do
					if img and img.Parent then
						pcall(function() img.Image = assetId end)
					end
				end
			end

			local function getBaseFaceId()
				if realHum and realHum.Parent then
					if realHum.Health <= 0 then
						return pickSkinExpr("dead", "died", "death", "hurt", "injured") or defaultFaceId
					elseif realHum.Health <= (realHum.MaxHealth * 0.35) then
						return pickSkinExpr("lowhp", "low_hp", "injured", "hurt", "tired", "sad") or defaultFaceId
					end
				end
				return defaultFaceId
			end

			local function pulseExpression(assetId, duration)
				if not assetId then return end
				exprPulseToken += 1
				local tok = exprPulseToken
				isInPulse = true
				applyFaceTexture(assetId)
				task.delay(duration or 1.4, function()
					if exprPulseToken == tok then
						isInPulse = false
						applyFaceTexture(getBaseFaceId())
					end
				end)
			end

			local realHead = character:FindFirstChild("Head")
			local function onRealFaceIdChanged(rawTex)
				local norm = normalizeAssetId(rawTex)
				if not norm then return end
				local key = origExprIdToKey[norm]
				if key then
					local mapped = newExprMap[key]
					if mapped then
						applyFaceTexture(mapped)
					elseif key == "default" or key == "idle" or key == "normal" then
						if not isInPulse then
							applyFaceTexture(getBaseFaceId())
						end
					end
				end
			end

			local function watchRealFaceObj(obj)
				if obj:IsA("Decal") then
					onRealFaceIdChanged(obj.Texture)
					table.insert(State.ActiveConnections, obj:GetPropertyChangedSignal("Texture"):Connect(function()
						onRealFaceIdChanged(obj.Texture)
					end))
				elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
					onRealFaceIdChanged(obj.Image)
					table.insert(State.ActiveConnections, obj:GetPropertyChangedSignal("Image"):Connect(function()
						onRealFaceIdChanged(obj.Image)
					end))
				end
			end

			local function isRealExprContainer(obj)
				if realHead and obj:IsDescendantOf(realHead) then return true end
				local cur = obj
				for _ = 1, 3 do
					if not cur then break end
					local nl = cur.Name:lower()
					if nl:find("expr", 1, true) or nl == "face" or nl:find("faceholder", 1, true) then
						return true
					end
					cur = cur.Parent
				end
				return false
			end
			for _, d in ipairs(character:GetDescendants()) do
				if (d:IsA("Decal") or d:IsA("ImageLabel") or d:IsA("ImageButton")) and isRealExprContainer(d) then
					watchRealFaceObj(d)
				end
			end
			table.insert(State.ActiveConnections, character.DescendantAdded:Connect(function(d)
				if (d:IsA("Decal") or d:IsA("ImageLabel") or d:IsA("ImageButton")) and isRealExprContainer(d) then
					watchRealFaceObj(d)
				end
			end))

			if realHum then
				local prevExprHp = realHum.Health
				table.insert(State.ActiveConnections, realHum.HealthChanged:Connect(function(newHp)
					local oldHp = prevExprHp
					prevExprHp = newHp
					if newHp <= 0 then
						isInPulse = false
						applyFaceTexture(getBaseFaceId())
						return
					end
					if newHp < oldHp and (oldHp - newHp) >= 2 then
						local hurtId = pickSkinExpr("hurt", "pain", "injured", "hit", "shocked", "surprised")
						if hurtId then
							pulseExpression(hurtId, 1.2)
							return
						end
					end
					if not isInPulse then
						applyFaceTexture(getBaseFaceId())
					end
				end))
			end

			if realAnimator then
				table.insert(State.ActiveConnections, realAnimator.AnimationPlayed:Connect(function(track)
					local rawAnim = track and track.Animation
					local animId = rawAnim and normalizeAssetId(rawAnim.AnimationId)
					local mappedKey = animId and origAnimIdToKey and origAnimIdToKey[animId]
					local nm = ((mappedKey and tostring(mappedKey)) or (rawAnim and rawAnim.Name) or ""):lower()
					local dur = (track.Length and track.Length > 0.25 and track.Length < 6) and track.Length or 1.4
					if nm:find("eat", 1, true) or nm:find("chicken", 1, true) or nm:find("pizza", 1, true) or nm:find("burger", 1, true) then
						pulseExpression(pickSkinExpr("eating", "eat", "chewing", "happy", "smiling"), dur)
					elseif nm:find("drink", 1, true) or nm:find("cola", 1, true) or nm:find("potion", 1, true) then
						pulseExpression(pickSkinExpr("drinking", "drink", "eating", "happy"), dur)
					elseif nm:find("slash", 1, true) or nm:find("punch", 1, true) or nm:find("stab", 1, true) or nm:find("shoot", 1, true) or nm:find("attack", 1, true) or nm:find("hit", 1, true) then
						pulseExpression(pickSkinExpr("attack", "angry", "slash", "concentrating", "happy", "smiling"), math.min(dur, 1.3))
					elseif nm:find("stun", 1, true) then
						pulseExpression(pickSkinExpr("stunned", "hurt", "shocked", "surprised"), dur)
					end
				end))
			end
		end
	end

	local boundLocalTracks = {}
	local nextVisualEnforcePass = 0
	local FP_ARMS = {
		["Left Arm"] = true, ["Right Arm"] = true,
		["LeftUpperArm"] = true, ["RightUpperArm"] = true,
		["LeftLowerArm"] = true, ["RightLowerArm"] = true,
		["LeftHand"] = true, ["RightHand"] = true,
	}
	local hiddenPropConns = setmetatable({}, { __mode = "k" })
	local function watchHiddenPart(part, isHead)
		if not part or hiddenPropConns[part] then return end
		local prop = isHead and "Transparency" or "LocalTransparencyModifier"
		local conn = part:GetPropertyChangedSignal(prop):Connect(function()
			if isHead then
				if State.HiddenRealHeadParts[part] ~= nil and part.Transparency ~= 1 then
					part.Transparency = 1
				end
			else
				if State.HiddenRealParts[part] and part.LocalTransparencyModifier ~= 1 then
					part.LocalTransparencyModifier = 1
				end
			end
		end)
		hiddenPropConns[part] = conn
		table.insert(State.ActiveConnections, conn)
	end
	for part in pairs(State.HiddenRealParts) do watchHiddenPart(part, false) end
	for part in pairs(State.HiddenRealHeadParts) do watchHiddenPart(part, true) end
	local function setTrackTime(t, pos)
		t.TimePosition = pos
	end

	pcall(RunService.UnbindFromRenderStep, RunService, RENDER_STEP_NAME)

	-- Sync Noli's Voidstar frame-by-frame to the real character's Voidstar
	local localVoidstarRoot = nil
	local localVoidstarPart = nil
	local localVoidstarParts = {}
	local localVoidstarVFX = {}
	local realVoidstarPart = nil
	local lastVoidstarScan = 0
	local function bindLocalVoidstar(vs)
		localVoidstarRoot = nil
		localVoidstarPart = nil
		table.clear(localVoidstarParts)
		table.clear(localVoidstarVFX)
		if not vs or not vs.Parent then return end
		localVoidstarRoot = vs
		localVoidstarPart = vs:IsA("BasePart") and vs or vs:FindFirstChildWhichIsA("BasePart", true)
		if localVoidstarPart then
			for _, j in ipairs(localRig:GetDescendants()) do
				if (j:IsA("Motor6D") or j:IsA("Weld") or j:IsA("WeldConstraint")) and (j.Part1 == localVoidstarPart or j.Part0 == localVoidstarPart) then
					if not (localVoidstarRoot ~= localVoidstarPart and j.Part0 and j.Part0:IsDescendantOf(localVoidstarRoot) and j.Part1 and j.Part1:IsDescendantOf(localVoidstarRoot)) then
						j:Destroy()
					end
				end
			end
			localVoidstarPart.Anchored = true
			localVoidstarPart.CanCollide = false
			localVoidstarPart.CanQuery = false
			localVoidstarPart.CanTouch = false
			local function collectVsNode(node)
				if node:IsA("BasePart") then
					table.insert(localVoidstarParts, { Part = node, BaseTrans = node.Transparency })
				elseif node:IsA("ParticleEmitter") or node:IsA("Highlight") or node:IsA("Beam") or node:IsA("Trail") or node:IsA("Light") then
					if node.Enabled then
						table.insert(localVoidstarVFX, node)
					end
				end
			end
			collectVsNode(localVoidstarRoot)
			for _, d in ipairs(localVoidstarRoot:GetDescendants()) do
				collectVsNode(d)
			end
		end
	end
	if canonicalCharName(skinData.CharName) == "noli" and not isNarrator then
		bindLocalVoidstar(localRig:FindFirstChild("Voidstar", true))
		local vsVariants = BUNDLED_SKINS.GetVoidstarVariants(skinData.Id)
		if vsVariants and #vsVariants > 1 and realAnimator then
			local vsVariantIdx = 1
			local lastM1Swap = 0
			local function swapToNextVoidstarVariant()
				if not localRig or not localRig.Parent then return end
				local now = os.clock()
				if (now - lastM1Swap) < 0.25 then return end
				lastM1Swap = now
				vsVariantIdx = (vsVariantIdx % #vsVariants) + 1
				local tpl = vsVariants[vsVariantIdx]
				if not tpl then return end
				local okClone, newVs = pcall(function() return tpl:Clone() end)
				if not okClone or not newVs then return end
				local prevCF = (localVoidstarPart and localVoidstarPart.Parent) and localVoidstarPart.CFrame or nil
				if localVoidstarRoot and localVoidstarRoot.Parent then
					pcall(function() localVoidstarRoot:Destroy() end)
				end
				newVs.Name = "Voidstar"
				local newPart = newVs:IsA("BasePart") and newVs or newVs:FindFirstChildWhichIsA("BasePart", true)
				if newPart and prevCF then
					pcall(function() newPart.CFrame = prevCF end)
				end
				newVs.Parent = localRig
				bindLocalVoidstar(newVs)
			end
			table.insert(State.ActiveConnections, realAnimator.AnimationPlayed:Connect(function(track)
				local rawAnim = track and track.Animation
				local animId = rawAnim and normalizeAssetId(rawAnim.AnimationId)
				local mappedKey = animId and origAnimIdToKey and origAnimIdToKey[animId]
				local nm = ((mappedKey and tostring(mappedKey)) or (rawAnim and rawAnim.Name) or ""):lower()
				if nm:find("voidrush", 1, true) or nm:find("void_rush", 1, true) or nm:find("nova", 1, true)
					or nm:find("observant", 1, true) or nm:find("exec", 1, true) or nm:find("kill", 1, true)
					or nm:find("stun", 1, true) or nm:find("intro", 1, true) or nm:find("victory", 1, true) then
					return
				end
				if nm:find("swing", 1, true) or nm:find("slash", 1, true) or nm == "m1"
					or nm:find("basic", 1, true) or nm:find("stab", 1, true) or nm:find("attack", 1, true) then
					swapToNextVoidstarVariant()
				end
			end))
		end
	end

	local function findRealVoidstar()
		for _, d in ipairs(character:GetDescendants()) do
			if d:IsA("BasePart") then
				local nl = d.Name:lower()
				if nl ~= "voidstarcrown" and (nl == "voidstar" or nl:find("voidstar", 1, true)) then
					return d
				end
			end
		end
		return nil
	end
	local scaleSync = { BaseRealScale = 1, BaseRealY = 2.0, BaseLoc = 1, Last = 1 }
	do
		local okR, rSc = pcall(function() return character:GetScale() end)
		scaleSync.BaseRealScale = (okR and type(rSc) == "number" and rSc > 0.05) and rSc or 1
		scaleSync.BaseRealY = (realHRP.Size.Y > 0.05) and realHRP.Size.Y or 2.0
		local okL, lSc = pcall(function() return localRig:GetScale() end)
		scaleSync.BaseLoc = (okL and type(lSc) == "number" and lSc > 0.05) and lSc or 1
		scaleSync.Last = scaleSync.BaseLoc
	end

	local RAGDOLL_LIMB_NAMES = {
		"Torso", "UpperTorso", "LowerTorso", "Head",
		"Left Arm", "Right Arm", "Left Leg", "Right Leg",
		"LeftUpperArm", "LeftLowerArm", "LeftHand",
		"RightUpperArm", "RightLowerArm", "RightHand",
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
		"RightUpperLeg", "RightLowerLeg", "RightFoot",
	}
	local ragdollLimbPairs = {}
	local ragdollLimbSet = {}
	for _, nm in ipairs(RAGDOLL_LIMB_NAMES) do
		local rPart = character:FindFirstChild(nm)
		local lPart = localRig:FindFirstChild(nm)
		if rPart and rPart:IsA("BasePart") and lPart and lPart:IsA("BasePart") then
			table.insert(ragdollLimbPairs, { Real = rPart, Local = lPart, Name = nm })
			ragdollLimbSet[lPart] = true
		end
	end
	local ragdollLocalMotors = {}
	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part1 and ragdollLimbSet[d.Part1] then
			table.insert(ragdollLocalMotors, { Motor = d, OrigEnabled = d.Enabled })
		end
	end
	local realCoreMotors = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part1 and d.Part1 ~= realHRP then
			local p1n = d.Part1.Name
			if p1n == "Head" or p1n == "Left Arm" or p1n == "Right Arm" or p1n == "Left Leg" or p1n == "Right Leg"
				or p1n == "LeftUpperArm" or p1n == "RightUpperArm" or p1n == "LeftUpperLeg" or p1n == "RightUpperLeg" then
				table.insert(realCoreMotors, d)
			end
		end
	end
	local isRagdollActive = false

	local function checkRealRagdolled()
		if character:GetAttribute("Ragdolled") == true
			or character:GetAttribute("Ragdoll") == true
			or character:GetAttribute("IsRagdolled") == true then
			return true
		end
		if realHum and realHum.Parent then
			if realHum.PlatformStand or realHum.Health <= 0 then
				return true
			end
			local st = realHum:GetState()
			if st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.Dead then
				return true
			end
		end
		for i = 1, #realCoreMotors do
			local m = realCoreMotors[i]
			if m and m.Parent and not m.Enabled then
				return true
			end
		end
		return false
	end

	local function setLocalRagdollMode(active)
		if active == isRagdollActive then return end
		isRagdollActive = active
		if active then
			for i = 1, #ragdollLocalMotors do
				local entry = ragdollLocalMotors[i]
				if entry.Motor and entry.Motor.Parent then
					entry.OrigEnabled = entry.Motor.Enabled
					entry.Motor.Enabled = false
				end
			end
			for i = 1, #ragdollLimbPairs do
				local lp = ragdollLimbPairs[i].Local
				if lp and lp.Parent then
					lp.Anchored = true
				end
			end
		else
			for i = 1, #ragdollLimbPairs do
				local lp = ragdollLimbPairs[i].Local
				if lp and lp.Parent and lp ~= localHRP then
					lp.Anchored = false
				end
			end
			for i = 1, #ragdollLocalMotors do
				local entry = ragdollLocalMotors[i]
				if entry.Motor and entry.Motor.Parent then
					entry.Motor.Enabled = entry.OrigEnabled
				end
			end
		end
	end

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value - 1, function()
		if not character.Parent or not realHRP.Parent or not localRig.Parent then
			destroyLocalRig()
			return
		end

		local okRealSc, realModelScale = pcall(function() return character:GetScale() end)
		local relModelScale = (okRealSc and type(realModelScale) == "number" and scaleSync.BaseRealScale > 0.05)
			and (realModelScale / scaleSync.BaseRealScale)
			or 1
		local sizeRatio = (scaleSync.BaseRealY > 0.05) and (realHRP.Size.Y / scaleSync.BaseRealY) or 1
		local scaleFactor = (math.abs(relModelScale - 1) > 0.02) and relModelScale or sizeRatio
		local targetScale = math.clamp(scaleSync.BaseLoc * scaleFactor, 0.15, 6.0)
		if math.abs(targetScale - scaleSync.Last) > 0.01 then
			scaleSync.Last = targetScale
			pcall(function() localRig:ScaleTo(targetScale) end)
		end

		localHRP.CFrame = realHRP.CFrame
		local ragNow = checkRealRagdolled()
		if ragNow ~= isRagdollActive then
			setLocalRagdollMode(ragNow)
		end
		if isRagdollActive then
			for i = 1, #ragdollLimbPairs do
				local pair = ragdollLimbPairs[i]
				if pair.Real and pair.Real.Parent and pair.Local and pair.Local.Parent then
					pair.Local.CFrame = pair.Real.CFrame
				end
			end
		end
		if localVoidstarPart and localVoidstarPart.Parent then
			if (not realVoidstarPart or not realVoidstarPart.Parent) and (os.clock() - lastVoidstarScan) > 0.35 then
				lastVoidstarScan = os.clock()
				realVoidstarPart = findRealVoidstar()
			end
			if realVoidstarPart and realVoidstarPart.Parent then
				localVoidstarPart.CFrame = realVoidstarPart.CFrame
				local isHidden = realVoidstarPart.Transparency >= 0.95
				for _, entry in ipairs(localVoidstarParts) do
					if entry.Part and entry.Part.Parent then
						local targetT = isHidden and 1 or entry.BaseTrans
						if entry.Part.Transparency ~= targetT then
							entry.Part.Transparency = targetT
						end
					end
				end
				for _, vfx in ipairs(localVoidstarVFX) do
					if vfx and vfx.Parent then
						vfx.Enabled = not isHidden
					end
				end
			else
				local ra = localRig:FindFirstChild("Right Arm") or localHRP
				local t = os.clock()
				localVoidstarPart.CFrame = ra.CFrame * CFrame.new(0, -1.25 + math.sin(t * 3) * 0.12, -0.45) * CFrame.Angles(0, t * 2.2, 0)
			end
		end
		local nowT = os.clock()

		if nowT >= nextVisualEnforcePass then
			nextVisualEnforcePass = nowT + 2.0
			for part in pairs(State.HiddenRealParts) do
				if part and part.Parent then
					watchHiddenPart(part, false)
					if part.LocalTransparencyModifier ~= 1 then
						part.LocalTransparencyModifier = 1
					end
				else
					State.HiddenRealParts[part] = nil
				end
			end
			for part in pairs(State.HiddenRealHeadParts) do
				if part and part.Parent then
					watchHiddenPart(part, true)
					if part.Transparency ~= 1 then
						part.Transparency = 1
					end
				else
					State.HiddenRealHeadParts[part] = nil
				end
			end
			for decal in pairs(State.HiddenRealDecals) do
				if decal and decal.Parent then
					if decal.Transparency ~= 1 then decal.Transparency = 1 end
				else
					State.HiddenRealDecals[decal] = nil
				end
			end
			for gui in pairs(State.HiddenRealGuis) do
				if gui and gui.Parent then
					if gui.Enabled then gui.Enabled = false end
				else
					State.HiddenRealGuis[gui] = nil
				end
			end
			for vfx, saved in pairs(State.HiddenRealVFX) do
				if vfx and vfx.Parent then
					if vfx.Enabled then vfx.Enabled = false end
					if type(saved) == "table" then
						vfx.Transparency = INVIS_NUM_SEQ
					end
				else
					State.HiddenRealVFX[vfx] = nil
				end
			end
		end

		if #realBodyRefParts > 0 then
			local sumAlpha, cntAlpha = 0, 0
			local slateDetected, slateMat, slateColor = false, nil, nil
			for i = #realBodyRefParts, 1, -1 do
				local ref = realBodyRefParts[i]
				local rp = ref.Part
				if rp and rp.Parent then
					if State.HiddenRealHeadParts[rp] == nil and rp.Name ~= "Head" then
						local denom = 1 - ref.Base
						if denom > 0.05 then
							local a = math.clamp((rp.Transparency - ref.Base) / denom, 0, 1)
							sumAlpha += a
							cntAlpha += 1
						end
					end
					if not slateDetected and STONE_MATERIALS[rp.Material] and rp.Material ~= ref.BaseMat then
						slateDetected = true
						slateMat = rp.Material
						slateColor = rp.Color
					end
				else
					table.remove(realBodyRefParts, i)
				end
			end
			if not slateDetected and (character:GetAttribute("Slateskin") == true or character:GetAttribute("SlateSkin") == true) then
				slateDetected = true
				slateMat = Enum.Material.Slate
				slateColor = Color3.fromRGB(115, 115, 115)
			end
			setPetrifiedState(slateDetected, slateMat, slateColor)

			local targetAlpha = (cntAlpha > 0) and (sumAlpha / cntAlpha) or 0
			if AZURE_GOLEM.Active and AZURE_GOLEM.ShouldHideLocalRig(character, realHRP) then
				targetAlpha = 1
			end
			local fpAlpha = 0
			do
				local cam = workspace.CurrentCamera
				if cam then
					local zoomDist = (cam.CFrame.Position - cam.Focus.Position).Magnitude
					if zoomDist < 1.05 then
						fpAlpha = 1
					elseif zoomDist < 1.45 then
						fpAlpha = math.clamp((1.45 - zoomDist) / 0.4, 0, 1)
					end
				end
			end
			if isStalkerSkin and #stalkerRigVFX > 0 then
				local vfxOff = targetAlpha > 0.25
				if vfxOff ~= lastStalkerVFXOff then
					lastStalkerVFXOff = vfxOff
					for i = #stalkerRigVFX, 1, -1 do
						local v = stalkerRigVFX[i]
						if v and v.Parent then
							v.Enabled = not vfxOff
						else
							table.remove(stalkerRigVFX, i)
						end
					end
				end
			end
			if math.abs(targetAlpha - lastInvisAlpha) > 0.005 or math.abs(fpAlpha - lastFpAlpha) > 0.005 then
				lastInvisAlpha = targetAlpha
				lastFpAlpha = fpAlpha
				for i = #localRigParts, 1, -1 do
					local lp = localRigParts[i]
					if lp and lp.Parent then
						if not lp:GetAttribute("__SCDW") and not lp:GetAttribute("__SCDynVisible") then
							local partAlpha = (fpAlpha > 0 and not FP_ARMS[lp.Name]) and math.max(targetAlpha, fpAlpha) or targetAlpha
							lp.LocalTransparencyModifier = partAlpha
						end
					else
						table.remove(localRigParts, i)
					end
				end
				for i = #localRigDecals, 1, -1 do
					local entry = localRigDecals[i]
					local ld = entry.Inst
					if ld and ld.Parent then
						local par = ld.Parent
						if not (par and par:GetAttribute("__SCDynVisible")) then
							local decAlpha = (fpAlpha > 0 and (not par or not FP_ARMS[par.Name])) and math.max(targetAlpha, fpAlpha) or targetAlpha
							ld.Transparency = math.clamp(entry.Base + (1 - entry.Base) * decAlpha, 0, 1)
						end
					else
						table.remove(localRigDecals, i)
					end
				end
			end
		end

		for i = #State.ExtraHandRigs, 1, -1 do
			local hEntry = State.ExtraHandRigs[i]
			if not hEntry.Model or not hEntry.Model.Parent or os.clock() >= hEntry.ExpiresAt then
				if hEntry.Track then pcall(function() hEntry.Track:Stop(0.05) end) end
				if hEntry.Model and hEntry.Model.Parent then pcall(function() hEntry.Model:Destroy() end) end
				table.remove(State.ExtraHandRigs, i)
			elseif hEntry.Primary and hEntry.Primary.Parent then
				hEntry.Primary.CFrame = realHRP.CFrame * hEntry.Offset
			end
		end

		for i = #dynamicParts, 1, -1 do
			local e = dynamicParts[i]
			local rp = e.Real
			if not rp or not rp.Parent then
				if e.Applied then
					for lp, bt in pairs(e.Base) do
						if lp.Parent and not lp:GetAttribute("__SCDW") then
							lp:SetAttribute("__SCDynVisible", nil)
							lp.Transparency = bt
							lp.LocalTransparencyModifier = math.max(lastInvisAlpha, 0)
						end
					end
				end
				table.remove(dynamicParts, i)
			elseif e.Locals then
				if rp.Transparency < 0.95 then
					State.HiddenRealParts[rp] = true
					if rp.LocalTransparencyModifier ~= 1 then rp.LocalTransparencyModifier = 1 end
					local t = rp.Transparency
					for _, lp in ipairs(e.Locals) do
						if lp.Parent and not lp:GetAttribute("__SCDW") then
							if not lp:GetAttribute("__SCDynVisible") then
								lp:SetAttribute("__SCDynVisible", true)
							end
							if lp.Transparency ~= t then lp.Transparency = t end
							if lp.LocalTransparencyModifier ~= 0 then lp.LocalTransparencyModifier = 0 end
						end
					end
					e.Applied = true
				elseif e.Applied then
					e.Applied = false
					if e.IsForm then
						State.HiddenRealParts[rp] = nil
						rp.LocalTransparencyModifier = 0
					else
						State.HiddenRealParts[rp] = true
						if rp.LocalTransparencyModifier ~= 1 then rp.LocalTransparencyModifier = 1 end
					end
					for lp, bt in pairs(e.Base) do
						if lp.Parent and not lp:GetAttribute("__SCDW") then
							lp:SetAttribute("__SCDynVisible", nil)
							lp.Transparency = bt
							lp.LocalTransparencyModifier = math.max(lastInvisAlpha, 0)
						end
					end
				end
			elseif not e.IsForm then
				State.HiddenRealParts[rp] = true
				if rp.LocalTransparencyModifier ~= 1 then rp.LocalTransparencyModifier = 1 end
			elseif rp.LocalTransparencyModifier ~= 0 or State.HiddenRealParts[rp] then
				State.HiddenRealParts[rp] = nil
				rp.LocalTransparencyModifier = 0
			end
		end

		for i = #propSyncPairs, 1, -1 do
			local pair = propSyncPairs[i]
			local rp = pair.realPart
			if not rp or not rp.Parent then
				table.remove(propSyncPairs, i)
			else
				local t = rp.Transparency
				local isGun = pair.isGun == true
				for _, lp in ipairs(pair.localParts) do
					if lp and lp.Parent and not lp:GetAttribute("__SCDW") and not lp:GetAttribute("__SCDoughShaker") then
						local targetT = isAnchorPlaceholder(lp, isGun) and 1 or t
						if lp.Transparency ~= targetT then
							lp.Transparency = targetT
						end
						if targetT < 0.95 then
							local wantMod = math.max(lastInvisAlpha, 0)
							if lp.LocalTransparencyModifier ~= wantMod then
								lp.LocalTransparencyModifier = wantMod
							end
						end
					end
				end
				if isGun and #localBackGunParts > 0 then
					local backT = (t < 0.95) and 1 or 0
					for _, bp in ipairs(localBackGunParts) do
						if bp and bp.Parent and not bp:GetAttribute("__SCDW") then
							if bp.Transparency ~= backT then
								bp.Transparency = backT
							end
							if backT < 0.95 then
								local wantMod = math.max(lastInvisAlpha, 0)
								if bp.LocalTransparencyModifier ~= wantMod then
									bp.LocalTransparencyModifier = wantMod
								end
							end
						end
					end
				end
			end
		end

		if isChanceSkin and #localCoinParts > 0 then
			local minRealCoinT = 1
			for i = #realCoinParts, 1, -1 do
				local rc = realCoinParts[i]
				if not rc or not rc.Parent then
					table.remove(realCoinParts, i)
				else
					if rc.LocalTransparencyModifier ~= 1 then rc.LocalTransparencyModifier = 1 end
					if rc.Transparency < minRealCoinT then minRealCoinT = rc.Transparency end
				end
			end
			local showCoin = (#realCoinParts > 0) and (minRealCoinT < 0.95)
			if showCoin then
				coinFlipAnimUntil = math.max(coinFlipAnimUntil, os.clock() + 1.5)
			end
			for _, lp in ipairs(localCoinParts) do
				if lp and lp.Parent and not lp:GetAttribute("__SCDW") then
					local targetT = showCoin and math.max(minRealCoinT, localCoinBaseTrans[lp] or 0) or 1
					if lp.Transparency ~= targetT then
						lp.Transparency = targetT
					end
					if targetT < 0.95 then
						local wantMod = math.max(lastInvisAlpha, 0)
						if lp.LocalTransparencyModifier ~= wantMod then
							lp.LocalTransparencyModifier = wantMod
						end
					end
					for _, sub in ipairs(lp:GetDescendants()) do
						if sub:IsA("Decal") or sub:IsA("Texture") then
							sub.Transparency = showCoin and 0 or 1
						elseif sub:IsA("ParticleEmitter") or sub:IsA("Trail") or sub:IsA("Beam") or sub:IsA("Light") then
							sub.Enabled = showCoin
						end
					end
				end
			end
		end

		if isJaneDoeSkin then
			local function applyJDPropVis(localList, baseTransMap, hasMeshFlag, visible, effT)
				for _, lp in ipairs(localList) do
					if lp and lp.Parent and not lp:GetAttribute("__SCDW") then
						local isPh = (lp.ClassName == "Part" and lp.Size.Magnitude < 0.05 and lp:FindFirstChildWhichIsA("DataModelMesh") == nil)
							or (hasMeshFlag and not hasRealMesh(lp))
						local targetT = (visible and not isPh) and math.max(effT or 0, baseTransMap[lp] or 0) or 1
						if lp.Transparency ~= targetT then
							lp.Transparency = targetT
						end
						if targetT < 0.95 then
							local wantMod = math.max(lastInvisAlpha, 0)
							if lp.LocalTransparencyModifier ~= wantMod then
								lp.LocalTransparencyModifier = wantMod
							end
						end
						for _, sub in ipairs(lp:GetDescendants()) do
							if sub:IsA("Decal") or sub:IsA("Texture") then
								sub.Transparency = (visible and not isPh) and 0 or 1
							elseif sub:IsA("ParticleEmitter") or sub:IsA("Trail") or sub:IsA("Beam") or sub:IsA("Light") then
								sub.Enabled = visible
							end
						end
					end
				end
			end

			-- 1. Crystal Pitch: hide automatically the instant it is thrown (real part goes invisible or anim ends)
			if #localCrystalParts > 0 then
				local minRealCrT = 1
				for i = #realCrystalParts, 1, -1 do
					local rc = realCrystalParts[i]
					if not rc or not rc.Parent then
						table.remove(realCrystalParts, i)
					else
						if rc.LocalTransparencyModifier ~= 1 then rc.LocalTransparencyModifier = 1 end
						if rc.Transparency < minRealCrT then minRealCrT = rc.Transparency end
					end
				end
				local showCrystal = false
				local effCrT = 0
				if #realCrystalParts > 0 then
					if minRealCrT < 0.95 then
						crystalRealWasVisible = true
						showCrystal = true
						effCrT = minRealCrT
					else
						if crystalRealWasVisible then
							-- Just thrown! Immediately clear any anim hold so it disappears from hand
							crystalRealWasVisible = false
							crystalAnimTrack = nil
							crystalAnimVisibleUntil = 0
						end
						showCrystal = false
					end
				else
					showCrystal = (crystalAnimTrack ~= nil and crystalAnimTrack.IsPlaying)
				end
				applyJDPropVis(localCrystalParts, localCrystalBaseTrans, localCrystalHasRealMesh, showCrystal, effCrT)
			end

			-- 2. Hatchet (Hand vs Back): on back when idle, moves to hand during attack, returns to back after attack
			if #localHatchetParts > 0 or #localBackHatchetParts > 0 then
				local minRealHtT = 1
				for i = #realHatchetParts, 1, -1 do
					local rh = realHatchetParts[i]
					if not rh or not rh.Parent then
						table.remove(realHatchetParts, i)
					else
						if rh.LocalTransparencyModifier ~= 1 then rh.LocalTransparencyModifier = 1 end
						if rh.Transparency < minRealHtT then minRealHtT = rh.Transparency end
					end
				end
				if (#realHatchetParts > 0) and minRealHtT >= 0.95 then
					realHatchetSawInvis = true
				end
				local htAnimActive = (hatchetAnimTrack ~= nil and hatchetAnimTrack.IsPlaying) or (os.clock() < hatchetAnimVisibleUntil)
				local htRealTriggered = (#realHatchetParts > 0) and (minRealHtT < 0.95) and realHatchetSawInvis
				local showHandHatchet = htRealTriggered or htAnimActive
				local effHtT = htRealTriggered and minRealHtT or 0
				if #localHatchetParts > 0 then
					applyJDPropVis(localHatchetParts, localHatchetBaseTrans, localHatchetHasRealMesh, showHandHatchet, effHtT)
				end
				if #localBackHatchetParts > 0 then
					applyJDPropVis(localBackHatchetParts, localBackHatchetBaseTrans, localBackHatchetHasRealMesh, not showHandHatchet, 0)
				end
			end
		end

		if isTwoTimeSkin and #localDaggerParts > 0 then
			local minRealT = 1
			for i = #realDaggerParts, 1, -1 do
				local rd = realDaggerParts[i]
				if not rd or not rd.Parent then
					table.remove(realDaggerParts, i)
				else
					if rd.LocalTransparencyModifier ~= 1 then rd.LocalTransparencyModifier = 1 end
					if rd.Transparency < minRealT then minRealT = rd.Transparency end
				end
			end
			local showDagger = (#realDaggerParts > 0) and (minRealT < 0.95)
			local anyRealVFXOn = false
			for i = #realDaggerVFX, 1, -1 do
				local rv = realDaggerVFX[i]
				if not rv or not rv.Parent then
					table.remove(realDaggerVFX, i)
				else
					if rv.Enabled then anyRealVFXOn = true end
				end
			end
			for _, lp in ipairs(localDaggerParts) do
				if lp and lp.Parent and not lp:GetAttribute("__SCDW") then
					local isPh = (lp.ClassName == "Part" and lp.Size.Magnitude < 0.05 and lp:FindFirstChildWhichIsA("DataModelMesh") == nil)
						or (localDaggerHasRealMesh and not hasRealMesh(lp) and lp.Transparency >= 0.95)
					local targetT = (showDagger and not isPh) and math.max(minRealT, localDaggerBaseTrans[lp] or 0) or 1
					if lp.Transparency ~= targetT then
						lp.Transparency = targetT
					end
					if targetT < 0.95 then
						local wantMod = math.max(lastInvisAlpha, 0)
						if lp.LocalTransparencyModifier ~= wantMod then
							lp.LocalTransparencyModifier = wantMod
						end
					end
				end
			end
			if #localDaggerVFX > 0 then
				local vfxOn = showDagger and anyRealVFXOn
				for _, lv in ipairs(localDaggerVFX) do
					if lv and lv.Parent and lv.Enabled ~= vfxOn then
						lv.Enabled = vfxOn
					end
				end
			end
		end

		if isDoughJohnDoe and #doughShakerParts > 0 then
			local shouldShow = (doughShakerTrack ~= nil and doughShakerTrack.IsPlaying) or (os.clock() < doughShakerVisibleUntil)
			if shouldShow then
				setDoughShakerVisible(true)
			elseif doughShakerVisibleUntil > 0 then
				doughShakerVisibleUntil = 0
				setDoughShakerVisible(false)
			end
		end

		if activeVictimState then
			local kt = activeVictimState.KillerTrack
			if not kt or not kt.IsPlaying or not activeVictimState.Rig or not activeVictimState.Rig.Parent then
				destroyLocalVictimRig()
				activeVictimState = nil
			else
				activeVictimState.HRP.CFrame = realHRP.CFrame * activeVictimState.Offset
				for vPart in pairs(State.HiddenVictimParts) do
					if vPart and vPart.Parent then
						vPart.LocalTransparencyModifier = 1
					end
				end
				local vt = activeVictimState.Track
				if vt and vt.IsPlaying and vt.Length > 0 then
					if math.abs(vt.Speed - kt.Speed) > 0.02 then
						pcall(vt.AdjustSpeed, vt, kt.Speed)
					end
					if math.abs(vt.TimePosition - kt.TimePosition) > 0.12 then
						pcall(setTrackTime, vt, math.clamp(kt.TimePosition, 0, vt.Length))
					end
				end
			end
		end

		if realAnimator and realAnimator.Parent then
			for _, tr in ipairs(realAnimator:GetPlayingAnimationTracks()) do
				if not activeTrackMap[tr] then
					getOrPlayLocalTrack(tr)
				end
			end
		end

		table.clear(boundLocalTracks)

		local maxActiveLocomotionW = 0
		for rTrack, entry in pairs(activeTrackMap) do
			if entry.IsMove and not entry.IsIdle and rTrack and rTrack.IsPlaying then
				local w = rTrack.WeightCurrent or 0
				if w > maxActiveLocomotionW then maxActiveLocomotionW = w end
			end
		end
		local vel = realHRP.AssemblyLinearVelocity
		local horizSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)

		local hasNonLocoPlaying = false
		if useDirectRetroLoco then
			for rTrack, entry in pairs(activeTrackMap) do
				if not entry.IsMove and rTrack and rTrack.IsPlaying and (rTrack.WeightCurrent or 0) > 0.1 then
					hasNonLocoPlaying = true
					break
				end
			end
		end

		if useDirectRetroLoco and not isRagdollActive and not (hasNonLocoPlaying and horizSpeed < 0.8) then
			local isInjured = (realHum and realHum.Parent and realHum.Health > 0 and realHum.Health <= (realHum.MaxHealth * 0.5))
				or character:GetAttribute("Injured") == true
			local isSprinting = character:GetAttribute("Sprinting") == true
				or character:GetAttribute("IsSprinting") == true
				or horizSpeed >= 16.5
				or (realHum and realHum.WalkSpeed >= 18 and horizSpeed >= 13.5)
			local locoState
			local locoSpeed = 1.0
			if horizSpeed < 0.8 then
				locoState = isInjured and "InjuredIdle" or "Idle"
				locoSpeed = 1.0
			elseif isSprinting then
				locoState = isInjured and "InjuredRun" or "Run"
				locoSpeed = math.clamp(horizSpeed / 26.0, 0.78, 1.05)
			else
				locoState = isInjured and "InjuredWalk" or "Walk"
				locoSpeed = math.clamp(horizSpeed / 12.0, 0.78, 1.35)
			end
			local wantTrack = retroLocoTracks[locoState] or retroLocoTracks["Idle"]
			if wantTrack then
				boundLocalTracks[wantTrack] = true
				if activeRetroLocoKey ~= locoState then
					for k, tr in pairs(retroLocoTracks) do
						if tr ~= wantTrack and tr.IsPlaying then
							pcall(tr.Stop, tr, 0.12)
						end
					end
					activeRetroLocoKey = locoState
				end
				if not wantTrack.IsPlaying then
					pcall(wantTrack.Play, wantTrack, 0.12, 1.0, locoSpeed)
				elseif math.abs(wantTrack.Speed - locoSpeed) > 0.01 then
					pcall(wantTrack.AdjustSpeed, wantTrack, locoSpeed)
				end
			end
		end

		for rTrack, entry in pairs(activeTrackMap) do
			local lTrack = entry.Track
			local rWeight = rTrack and rTrack.WeightCurrent or 0
			local rAlive = false
			if rTrack and rTrack.IsPlaying then
				entry.FadeStallFrames = 0
				rAlive = true
			elseif rTrack and (not entry.Exec) and rWeight > 0.005 then
				if entry.LastWeight ~= nil and rWeight < (entry.LastWeight - 0.0005) then
					entry.FadeStallFrames = 0
					rAlive = true
				else
					entry.FadeStallFrames = (entry.FadeStallFrames or 0) + 1
					if entry.FadeStallFrames < 2 then
						rAlive = true
					end
				end
			end
			entry.LastWeight = rWeight
			if not rAlive then
				if lTrack and lTrack.IsPlaying then
					pcall(lTrack.Stop, lTrack, 0)
				end
				if entry.Slot then entry.Slot.Busy = false end
				activeTrackMap[rTrack] = nil
			else
				boundLocalTracks[lTrack] = true

				local shouldLoop = (not entry.Exec) and (rTrack.Looped or entry.IsMove)
				if lTrack.Looped ~= shouldLoop then
					lTrack.Looped = shouldLoop
				end

				local targetPrio = entry.Exec and Enum.AnimationPriority.Action4 or rTrack.Priority
				if entry.IsRetroIdle and targetPrio == Enum.AnimationPriority.Core then
					targetPrio = Enum.AnimationPriority.Idle
				elseif entry.IsMove and not entry.IsIdle and targetPrio == Enum.AnimationPriority.Core then
					targetPrio = Enum.AnimationPriority.Movement
				end
				if lTrack.Priority ~= targetPrio then
					lTrack.Priority = targetPrio
				end

				local targetW = computeDesiredWeight(rTrack, entry.Exec)
				if entry.IsIdle and maxActiveLocomotionW >= 0.85 and targetW < 0.08 then
					targetW = 0
				end

				local desiredSpeed = rTrack.Speed
				if entry.IsRetroIdle then
					desiredSpeed = 1.0
				elseif entry.IsRetroRun then
					desiredSpeed = horizSpeed > 0.5 and math.clamp(horizSpeed / 28.0, 0.78, 0.98) or 0.88
				elseif entry.IsRetroWalk then
					desiredSpeed = horizSpeed > 0.5 and math.clamp(horizSpeed / 12.0, 0.80, 1.35) or 1.0
				end

				if targetW <= 0 then
					if lTrack.IsPlaying then
						pcall(lTrack.Stop, lTrack, 0)
					end
				elseif not lTrack.IsPlaying then
					if shouldLoop then
						pcall(lTrack.Play, lTrack, 0, targetW, desiredSpeed)
						syncTrackStartPos(lTrack, rTrack, entry.Exec, true)
						entry.PosSynced = (lTrack.Length > 0)
					elseif rTrack.IsPlaying and lTrack.TimePosition <= 0.01 and rTrack.TimePosition < 0.2 then
						pcall(lTrack.Play, lTrack, 0, targetW, desiredSpeed)
						syncTrackStartPos(lTrack, rTrack, entry.Exec, false)
						entry.PosSynced = (lTrack.Length > 0)
					end
				end

				if lTrack.IsPlaying then
					if math.abs(lTrack.Speed - desiredSpeed) > 0.005 then
						pcall(lTrack.AdjustSpeed, lTrack, desiredSpeed)
					end

					if not entry.Exec then
						if math.abs(lTrack.WeightCurrent - targetW) > 0.001 then
							pcall(lTrack.AdjustWeight, lTrack, targetW, 0)
						end
					end

					local rLen, lLen = rTrack.Length, lTrack.Length
					if not entry.PosSynced and lLen > 0 then
						entry.PosSynced = true
						syncTrackStartPos(lTrack, rTrack, entry.Exec, shouldLoop)
					elseif rLen > 0 and lLen > 0 and not shouldLoop then
						local ratio = lLen / rLen
						if entry.Exec or (ratio > 0.85 and ratio < 1.18) then
							local drift = math.abs(lTrack.TimePosition - rTrack.TimePosition)
							if drift > 0.12 and drift < (rLen - 0.15) then
								pcall(setTrackTime, lTrack, math.clamp(rTrack.TimePosition, 0, lLen))
							end
						end
					end
				end
			end
		end

		if localAnimator and localAnimator.Parent then
			for _, lt in ipairs(localAnimator:GetPlayingAnimationTracks()) do
				if not boundLocalTracks[lt] then
					pcall(lt.Stop, lt, 0)
				end
			end
		end
	end)

	return true
end

local function hookAndPurgeSounds(character, soundIdMap, soundNameMap, origSoundFlat, newSoundFlat, newVols, foreignAudioIds)
	if not next(soundIdMap) and not next(soundNameMap) and not next(origSoundFlat or {}) and not next(foreignAudioIds or {}) then
		return
	end

	local origSoundSet = {}
	for _, id in pairs(origSoundFlat or {}) do origSoundSet[id] = true end
	for id in pairs(foreignAudioIds or {}) do origSoundSet[id] = true end

	local protectedSet = {}
	for _, id in pairs(newSoundFlat or {}) do protectedSet[id] = true end

	local function saveAudio(inst)
		if State.OriginalAudioState[inst] then return end
		if inst:IsA("Sound") then
			State.OriginalAudioState[inst] = { id = inst.SoundId, volume = inst.Volume }
		elseif inst:IsA("AudioPlayer") then
			State.OriginalAudioState[inst] = { id = inst.AssetId, volume = inst.Volume }
		end
	end

	local function isMinionAudio(inst)
		local n = inst.Name:lower()
		local p = inst.Parent and inst.Parent.Name:lower() or ""
		return n:find("minion") or n:find("pizza") or p:find("minion") or p:find("pizzadelivery")
	end

	local voicelineGroup = SoundService:FindFirstChild("Voicelines")
	local function isStrayOriginalVoiceline(inst, isLocalScope)
		if inst.Name == "__SkinChangerVoiceline" or inst.Name == "__SkinChangerChasePreview" or inst.Name == "__SkinChangerCustomChase" or inst.Name == "__SkinChangerGoldenLMS" then
			return false
		end
		local nl = inst.Name:lower()
		if isLocalScope then
			if nl:find("voiceline", 1, true) or nl:find("voice", 1, true) or nl:find("dialog", 1, true) or nl:find("speech", 1, true) or nl:find("laugh", 1, true) or nl:find("taunt", 1, true) then
				return true
			end
			if inst:IsA("Sound") and voicelineGroup and inst.SoundGroup == voicelineGroup then
				return true
			end
		end
		return false
	end

	local function processAudio(inst, isLocalScope)
		if not inst or not inst.Parent then return end
		if inst.Name == "__SkinChangerVoiceline" or inst.Name == "__SkinChangerChasePreview" or inst.Name == "__SkinChangerCustomChase" or inst.Name == "__SkinChangerGoldenLMS" then return end
		local isSound = inst:IsA("Sound")
		local isAudioPlayer = inst:IsA("AudioPlayer")
		if not isSound and not isAudioPlayer then return end

		local rawId = isSound and inst.SoundId or inst.AssetId
		local curId = normalizeAssetId(rawId)

		if curId and inst:GetAttribute("__SCSwappedId") == curId then
			return
		end

		local newId = nil
		if isLocalScope then
			local nl = inst.Name:lower()
			if not UNSAFE_SOUND_NAMES[nl] and #nl >= 3 and soundNameMap[nl] then
				newId = soundNameMap[nl]
			end
		end
		if not newId then
			newId = curId and soundIdMap[curId]
		end

		if newId and curId ~= newId then
			saveAudio(inst)
			inst:SetAttribute("__SCSwappedId", newId)

			local targetVol = (newVols and newVols[newId]) or (State.OriginalAudioState[inst] and State.OriginalAudioState[inst].volume) or inst.Volume
			if isMinionAudio(inst) then
				targetVol = math.clamp(targetVol, 0, 0.75)
			else
				targetVol = math.clamp(targetVol, 0, 1.5)
			end

			pcall(function() inst.Volume = targetVol end)
			inst:SetAttribute("__SCMuted", nil)

			local wasPlaying = inst.IsPlaying
			if isSound then inst.SoundId = newId else inst.AssetId = newId end
			if wasPlaying then
				pcall(function()
					inst:Stop()
					inst:Play()
				end)
			end
			if isSound and not isStrayOriginalVoiceline(inst, isLocalScope) then
				local origSaved = State.OriginalAudioState[inst]
				if origSaved and origSaved.id and origSaved.id ~= "" and origSaved.id ~= newId then
					task.delay(1.8, function()
						if inst and inst.Parent and inst.SoundId == newId and not inst.IsLoaded and inst.TimeLength == 0 then
							pcall(function()
								inst:SetAttribute("__SCSwappedId", origSaved.id)
								inst.SoundId = origSaved.id
								if inst.IsPlaying or wasPlaying then
									inst:Stop()
									inst:Play()
								end
							end)
						end
					end)
				end
			end
		elseif curId and (origSoundSet[curId] or isStrayOriginalVoiceline(inst, isLocalScope)) and not protectedSet[curId] then
			saveAudio(inst)
			inst:SetAttribute("__SCMuted", true)
			pcall(function() inst.Volume = 0 end)
			if inst.IsPlaying then pcall(function() inst:Stop() end) end
		elseif inst:GetAttribute("__SCMuted") and curId and not origSoundSet[curId] then
			local saved = State.OriginalAudioState[inst]
			if saved then pcall(function() inst.Volume = saved.volume end) end
			inst:SetAttribute("__SCMuted", nil)
		end
	end

	local scanAlive = true
	local function watchAudio(inst, isLocalScope)
		if not scanAlive then return end
		local cls = inst.ClassName
		if cls ~= "Sound" and cls ~= "AudioPlayer" then return end
		if State.AudioWatcherConns[inst] then return end

		processAudio(inst, isLocalScope)
		local propName = (cls == "Sound") and "SoundId" or "AssetId"

		local c1 = inst:GetPropertyChangedSignal(propName):Connect(function()
			processAudio(inst, isLocalScope)
		end)
		local c2 = inst:GetPropertyChangedSignal("IsPlaying"):Connect(function()
			if inst.IsPlaying then processAudio(inst, isLocalScope) end
		end)
		local c3 = inst:GetPropertyChangedSignal("Volume"):Connect(function()
			if inst:GetAttribute("__SCMuted") and inst.Volume > 0 then
				pcall(function() inst.Volume = 0 end)
				if inst.IsPlaying then pcall(function() inst:Stop() end) end
			end
		end)
		State.AudioWatcherConns[inst] = { c1, c2, c3 }
	end

	local function scanContainer(container, isLocalScope, asyncBatch)
		if not container then return end
		table.insert(State.ActiveConnections, container.DescendantAdded:Connect(function(d)
			local cls = d.ClassName
			if cls == "Sound" or cls == "AudioPlayer" then
				watchAudio(d, isLocalScope)
			end
		end))
		if asyncBatch then
			task.spawn(function()
				local list = container:GetDescendants()
				for i = 1, #list do
					if not scanAlive then return end
					local d = list[i]
					local cls = d.ClassName
					if cls == "Sound" or cls == "AudioPlayer" then
						watchAudio(d, isLocalScope)
					end
					if i % CONFIG.AudioScanBatch == 0 then
						task.wait()
					end
				end
			end)
		else
			for _, d in ipairs(container:GetDescendants()) do
				local cls = d.ClassName
				if cls == "Sound" or cls == "AudioPlayer" then
					watchAudio(d, isLocalScope)
				end
			end
		end
	end

	table.insert(State.ActiveConnections, {
		Disconnect = function()
			scanAlive = false
		end,
	})

	scanContainer(character, true, false)
	scanContainer(SoundService, false, false)
	scanContainer(workspace, false, true)
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	if pgui then scanContainer(pgui, false, true) end
end

local function reloadChaseTheme(actorInfo)
	if not actorInfo or not ChaseThemesMod then return end
	if type(actorInfo.ActorType) ~= "string" or not actorInfo.ActorType:find("Killer") then return end
	pcall(function()
		if type(ChaseThemesMod.KillerRemoved) == "function" then
			ChaseThemesMod:KillerRemoved(actorInfo)
		end
	end)
	task.defer(function()
		pcall(function()
			if actorInfo.Rig and actorInfo.Rig.Parent and type(ChaseThemesMod.KillerAdded) == "function" then
				ChaseThemesMod:KillerAdded(actorInfo)
			end
		end)
	end)
end

local Cut

local function startConfigGuard(character, newMergedCfg, skinData)
	State.ConfigGuardToken += 1
	local myToken = State.ConfigGuardToken
	if type(newMergedCfg) ~= "table" then return end

	task.spawn(function()
		local deadline = os.clock() + CONFIG.ConfigGuardDuration
		local patchedTable = nil
		local patchedInfo = nil
		local patchCount = 0
		while os.clock() < deadline and myToken == State.ConfigGuardToken and character.Parent do
			local info = getLiveActorInfo(character)
			local liveCfg = info and info.Config
			if type(liveCfg) == "table" then
				local isNewTable = (liveCfg ~= patchedTable)
				if (isNewTable or configNeedsPatch(liveCfg, newMergedCfg)) and patchCount < CONFIG.ConfigGuardMaxPatches then
					patchCount += 1
					applyMergedConfigInPlace(liveCfg, newMergedCfg)
					patchedTable = liveCfg
					if isNewTable then
						if CUSTOM_AUDIO.HasChase(skinData) then
							if ChaseThemesMod and type(ChaseThemesMod.KillerRemoved) == "function" then
								pcall(function() ChaseThemesMod:KillerRemoved(info) end)
							end
						else
							reloadChaseTheme(info)
						end
					end
				end
			end
			if info and skinData and info ~= patchedInfo then
				patchedInfo = info
				if typeof(skinData.Folder) == "Instance" and rawget(info, "SkinFolder") ~= skinData.Folder then
					recordConfigWrite(info, "SkinFolder", skinData.Folder)
				end
			end
			task.wait(CONFIG.ConfigGuardInterval)
		end
	end)
end

Cut = { Templates = {}, Configs = {}, Pending = {}, Failed = {}, Count = {}, Errors = {}, Hooked = {} }

function Cut.Key(skin)
	return skin.Category .. "/" .. skin.SourceCharName .. "/" .. skin.Id
end

function Cut.Note(name, err)
	Cut.Errors[name] = tostring(err):sub(1, 120)
	warn("[SC Cut] " .. tostring(name) .. ": " .. Cut.Errors[name])
end

function Cut.SkinForActor(actorName)
	if State.Settings and State.Settings.EnableCutscenes == false then return nil end
	local want = canonicalCharName(tostring(actorName or ""))
	if want == "" then return nil end
	for _, skin in pairs(State.EquippedByChar) do
		if canonicalCharName(skin.CharName) == want or canonicalCharName(skin.SourceCharName) == want then
			if not isExcludedChar(skin.SourceCharName) and not isExcludedChar(skin.CharName)
				and not isExcludedSkin(skin.Id, skin.Name, skin.CharName) then
				return skin
			end
		end
	end
	return nil
end

function Cut.IsLocalInfo(info)
	if type(info) ~= "table" then return false end
	local ok, plr = pcall(function() return info.Player end)
	return ok and plr == LocalPlayer
end

function Cut.Config(skin)
	local key = Cut.Key(skin)
	local cached = Cut.Configs[key]
	if cached then return cached end
	local merged = getMergedConfigForSkin(skin.Category, skin.SourceCharName, skin.Folder or skin.Config)
	if type(merged) ~= "table" then merged = {} end
	local ioCfg = IO.Build(skin, merged)
	local over = IO.Overlay(merged, ioCfg)
	if typeof(skin.Folder) == "Instance" then
		local cfgMod = skin.Folder:FindFirstChild("Config")
		if cfgMod then
			over.Instances = type(over.Instances) == "table" and IO.Shallow(over.Instances) or {}
			for _, assetName in ipairs({ "IntroLighting", "OutroLighting", "IntroScreen", "ScreenGui", "IntroHeadTemplate", "OutroVictim", "OutroDummy", "IntroSky", "JDFrame", "DisplayThing" }) do
				local found = cfgMod:FindFirstChild(assetName)
				if found then
					if over[assetName] == nil then over[assetName] = found end
					if over.Instances[assetName] == nil then over.Instances[assetName] = found end
				end
			end
		end
	end
	Cut.Configs[key] = over
	return over
end

local function cutEnsureAnimator(rig)
	local host = rig:FindFirstChildOfClass("Humanoid") or rig:FindFirstChildOfClass("AnimationController")
	if not host then
		host = Instance.new("AnimationController")
		host.Parent = rig
	end
	if not host:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = host
	end
end

local function cutPrepRigParts(rig, rootName, neverAnchorName)
	if typeof(rig) ~= "Instance" then return end
	local root = (rootName and rig:FindFirstChild(rootName))
		or rig:FindFirstChild("HumanoidRootPart")
		or rig:FindFirstChild("RootPart")
		or rig.PrimaryPart
	if neverAnchorName and root and root.Name == neverAnchorName then
		root = nil
	end
	for _, d in ipairs(rig:GetDescendants()) do
		if d:IsA("BasePart") then
			local isRoot = (root ~= nil and d == root)
			d.Anchored = isRoot
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if not isRoot then
				d.Massless = true
			end
		end
	end
end

local function cutPreloadAnims(cfg)
	if type(cfg) ~= "table" or type(cfg.Animations) ~= "table" then return end
	local anims = {}
	for _, key in ipairs(IO.ANIM_KEYS) do
		local tbl = cfg.Animations[key]
		if type(tbl) == "table" then
			for _, v in pairs(tbl) do
				local id = normalizeAssetId(v)
				if id then
					local a = Instance.new("Animation")
					a.AnimationId = id
					anims[#anims + 1] = a
				end
			end
		end
	end
	if #anims > 0 then
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync(anims) end)
			for _, a in ipairs(anims) do pcall(function() a:Destroy() end) end
		end)
	end
end

function Cut.Prepare(skin)
	if not skin then return end
	local key = Cut.Key(skin)
	if Cut.Templates[key] or Cut.Pending[key] then return end
	Cut.Pending[key] = true
	Cut.Failed[key] = nil
	task.spawn(function()
		local ok, err = pcall(function()
			local rig, life = getSkinRig3D(skin, { Timeout = CONFIG.PreviewTimeout, AllowBaseFallback = false })
			if not rig then
				Cut.Failed[key] = State.RigReason[key] or "no rig for this skin"
				return
			end
			local clone = rig:Clone()
			IO.PurgeDefaultWeapon(clone, skin)
			local merged = Cut.Config(skin)
			if RigBuilderMod and type(RigBuilderMod.SanitizeRig) == "function" then
				pcall(RigBuilderMod.SanitizeRig, clone)
			end
			if life then
				applyLifeAppearanceSafe(clone, life)
			end
			if isNarratorSkin(skin) then
				purgeNarratorVoidstarFromRig(clone)
			elseif skin.CharName == "Noli" and not clone:FindFirstChild("Voidstar") then
				pcall(attachNoliVoidstarToRig, clone, merged, skin)
			end
			if RigBuilderMod and type(RigBuilderMod.ApplyExpression) == "function" then
				pcall(RigBuilderMod.ApplyExpression, clone, merged)
			end
			pcall(Yourself.Apply, clone, skin)
			pcall(fixGreenbeltHeadband, clone, skin)
			local root = getRigRootPart(clone)
			if not root then
				Cut.Failed[key] = "rig without a root part"
				clone:Destroy()
				return
			end
			pcall(function() clone.PrimaryPart = root end)
			cutPrepRigParts(clone, root.Name)
			cutEnsureAnimator(clone)
			cutPreloadAnims(merged)
			Cut.Templates[key] = { Rig = clone }
		end)
		Cut.Pending[key] = nil
		if not ok then Cut.Failed[key] = tostring(err):sub(1, 90) end
	end)
end

function Cut.Template(skin, maxWait)
	local key = Cut.Key(skin)
	if Cut.Templates[key] then return Cut.Templates[key] end
	Cut.Prepare(skin)
	local deadline = os.clock() + (maxWait or 0)
	while not Cut.Templates[key] and Cut.Pending[key] and os.clock() < deadline do
		task.wait(0.05)
	end
	return Cut.Templates[key]
end

local function cutScheduleIntroCleanup(duration)
	local waitTime = (type(duration) == "number" and duration > 0 and duration < 20) and (duration + 0.6) or 7.5
	task.delay(waitTime, function()
		pcall(function() LocalPlayer:SetAttribute("FOVMultipliersDisabled", nil) end)
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		if pgui then
			for _, n in ipairs({ "IntroVideoUI", "IntroScreen" }) do
				local ui = pgui:FindFirstChild(n)
				if ui then pcall(function() ui:Destroy() end) end
			end
		end
	end)
end

function Cut.MakeBehaviorProxy(info, skin, proxy)
	local skinBeh = ensureSkinBehavior(skin)
	local origBeh = info and info.Behavior
	local behProxy = {}

	local introFn = (type(skinBeh) == "table" and type(skinBeh.OnIntroduction) == "function" and skinBeh.OnIntroduction)
		or (type(origBeh) == "table" and type(origBeh.OnIntroduction) == "function" and origBeh.OnIntroduction)
	local introSelf = (type(skinBeh) == "table" and skinBeh.OnIntroduction == introFn) and skinBeh or origBeh
	if introFn then
		behProxy.OnIntroduction = function(_, _, actorRig, duration, ...)
			cutScheduleIntroCleanup(duration)
			local ok, err = pcall(introFn, introSelf, proxy, actorRig, duration, ...)
			if not ok then
				Cut.Note("OnIntroduction", err)
			end
		end
	else
		behProxy.OnIntroduction = function() end
	end

	local vicFn = (type(skinBeh) == "table" and type(skinBeh.OnVictory) == "function" and skinBeh.OnVictory)
		or (type(origBeh) == "table" and type(origBeh.OnVictory) == "function" and origBeh.OnVictory)
	local vicSelf = (type(skinBeh) == "table" and skinBeh.OnVictory == vicFn) and skinBeh or origBeh
	if vicFn then
		behProxy.OnVictory = function(_, phase, _, actorRig, duration, ...)
			local ok, err = pcall(vicFn, vicSelf, phase, proxy, actorRig, duration, ...)
			if not ok then
				Cut.Note("OnVictory", err)
			end
		end
	end

	if type(origBeh) == "table" then
		setmetatable(behProxy, { __index = origBeh })
	elseif type(skinBeh) == "table" then
		setmetatable(behProxy, { __index = skinBeh })
	end
	return behProxy
end

function Cut.MakeProxy(info, skin, wantRig)
	local over = Cut.Config(skin)
	local cfg = {}
	for k, v in pairs(over) do cfg[k] = v end
	if type(cfg.Videos) ~= "table" then cfg.Videos = {} end
	local live = info.Config
	if type(live) == "table" then
		setmetatable(cfg, { __index = live })
		if type(live.Animations) == "table" and type(cfg.Animations) == "table" then
			local skinEntry = IO.Find(skin)
			local skinAnims = (skinEntry and type(skinEntry.Animations) == "table" and skinEntry.Animations)
				or (type(skin.Config) == "table" and type(skin.Config.Animations) == "table" and skin.Config.Animations)
				or nil
			local animsCopy = IO.Shallow(cfg.Animations)
			for _, ak in ipairs(IO.ANIM_KEYS) do
				if (not skinAnims or skinAnims[ak] == nil) and live.Animations[ak] ~= nil then
					animsCopy[ak] = live.Animations[ak]
				end
			end
			cfg.Animations = animsCopy
		end
	end
	local proxy = setmetatable({ Config = cfg }, {
		__index = info,
		__newindex = function(_, k, v) info[k] = v end,
	})
	if typeof(skin.Folder) == "Instance" then
		rawset(proxy, "SkinFolder", skin.Folder)
	end
	rawset(proxy, "Behavior", Cut.MakeBehaviorProxy(info, skin, proxy))
	local rigCopy = nil
	if wantRig then
		local tpl = Cut.Template(skin, 4)
		if tpl and tpl.Rig then
			local okC, c = pcall(function() return tpl.Rig:Clone() end)
			if okC and c then
				rigCopy = c
				local real = info.Rig
				if typeof(real) == "Instance" then
					pcall(function() c.Name = real.Name end)
					local okA, attrs = pcall(function() return real:GetAttributes() end)
					if okA and type(attrs) == "table" then
						for k, v in pairs(attrs) do
							pcall(function() c:SetAttribute(k, v) end)
						end
					end
				end
				pcall(function() c:SetAttribute("SkinName", skin.Id) end)
				rawset(proxy, "Rig", c)
			end
		end
	end
	return proxy, rigCopy
end

local function cutFindInfoArg(args)
	for i = 1, math.min(args.n, 2) do
		local a = args[i]
		if type(a) == "table" and a ~= ActorsMod and Cut.IsLocalInfo(a) then
			return i, a
		end
	end
	return nil, nil
end

local function cutOriginal(name, owner)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	env.__SCCutOrig = env.__SCCutOrig or {}
	local saved = env.__SCCutOrig[name]
	if type(saved) == "function" then
		return saved
	end
	local orig = owner[name]
	if type(orig) ~= "function" then return nil end
	env.__SCCutOrig[name] = orig
	return orig
end

local function cutClearMiscRigs()
	local misc = workspace:FindFirstChild("Misc")
	if not misc then return end
	for _, n in ipairs({ LocalPlayer.Name .. "ActorRig", LocalPlayer.Name .. "CameraRig" }) do
		local o = misc:FindFirstChild(n)
		if o then pcall(function() o:Destroy() end) end
	end
end

local function cutFindBackgroundTemplate(skin, sceneKind)
	if not skin then return nil end
	local kindRoot = resolvePath(ReplicatedStorage, { "Assets", "Instances", "KillerBackgrounds", sceneKind })
	if not kindRoot then return nil end
	local idLow = tostring(skin.IdLower or skin.Id or ""):lower()
	local candidates = { skin.SourceCharName, skin.CharName }
	if typeof(Cut.LocalRig) == "Instance" then
		table.insert(candidates, Cut.LocalRig.Name)
	end
	for _, cname in ipairs(candidates) do
		local charFolder = cname and kindRoot:FindFirstChild(cname)
		if charFolder then
			local exact = charFolder:FindFirstChild(skin.Id)
			if exact then return exact end
			for _, child in ipairs(charFolder:GetChildren()) do
				if child.Name:lower() == idLow then
					return child
				end
			end
		end
	end
	return nil
end

Cut.SceneData = nil
DATA_CACHE.OnUpdated.cutscenes = function() Cut.SceneData = nil end

local function cutLoadEmbeddedScenes()
	if Cut.SceneData then return Cut.SceneData end
	local decoded = DATA_CACHE.Load("cutscenes")
	if type(decoded) == "table" then
		Cut.SceneData = decoded
		return Cut.SceneData
	end
	return {}
end

local function cutLoadDiskScene(skin)
	if not skin or type(isfile) ~= "function" or type(readfile) ~= "function" then return nil end
	local charClean = tostring(skin.SourceCharName or skin.CharName or ""):gsub("[^%w_%-]", "")
	local idClean = tostring(skin.Id or ""):gsub("[^%w_%-]", "")
	local paths = {
		CONFIG.Folder .. "/Scenes/" .. charClean .. "_" .. idClean .. ".txt",
		CONFIG.Folder .. "/Scenes/" .. idClean .. ".txt",
	}
	for _, p in ipairs(paths) do
		local okEx, exists = pcall(isfile, p)
		if okEx and exists then
			local okR, raw = pcall(readfile, p)
			if okR and type(raw) == "string" and #raw > 2 then
				local okJ, parsed = pcall(function() return HttpService:JSONDecode(raw) end)
				if okJ and type(parsed) == "table" then
					return parsed.nodes or parsed
				end
			end
		end
	end
	return nil
end

local function cutBuildScene(nodes)
	if type(nodes) ~= "table" or #nodes == 0 then return nil end
	local created = {}
	local pendingLinks = {}
	local hasSetHidden = type(sethiddenproperty) == "function"

	for _, nd in ipairs(nodes) do
		local cls = nd.c
		local inst = nil

		if cls == "Model" or cls == "Folder" then
			inst = Instance.new(cls)
			inst.Name = nd.n
		elseif cls == "Part" or cls == "MeshPart" then
			local useMeshPart = false
			if cls == "MeshPart" and nd.mid and hasSetHidden then
				local okMp, mp = pcall(Instance.new, "MeshPart")
				if okMp and mp then
					local okId = pcall(sethiddenproperty, mp, "MeshId", nd.mid)
					if okId then
						inst = mp
						useMeshPart = true
						if nd.tid then pcall(function() mp.TextureID = nd.tid end) end
					else
						pcall(function() mp:Destroy() end)
					end
				end
			end
			if not inst then
				inst = Instance.new("Part")
				if cls == "MeshPart" and nd.mid then
					local sm = Instance.new("SpecialMesh")
					sm.MeshType = Enum.MeshType.FileMesh
					sm.MeshId = nd.mid
					if nd.tid then sm.TextureId = nd.tid end
					sm.Parent = inst
				end
			end
			inst.Name = nd.n
			if not useMeshPart and nd.sh then
				pcall(function() inst.Shape = jdEnum(Enum.PartType, nd.sh, Enum.PartType.Block) end)
			end
			if nd.sz then pcall(function() inst.Size = jdVec3(nd.sz) end) end
			if nd.cf then pcall(function() inst.CFrame = jdCFrame(nd.cf) end) end
			if nd.col then pcall(function() inst.Color = jdColor3(nd.col) end) end
			if nd.mat then pcall(function() inst.Material = jdEnum(Enum.Material, nd.mat, Enum.Material.Plastic) end) end
			if nd.mv then pcall(function() inst.MaterialVariant = nd.mv end) end
			if nd.tr ~= nil then inst.Transparency = nd.tr end
			if nd.rf ~= nil then inst.Reflectance = nd.rf end
			if nd.cs == false then inst.CastShadow = false end
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
		elseif cls == "Attachment" then
			inst = Instance.new("Attachment")
			inst.Name = nd.n
			if nd.cf then pcall(function() inst.CFrame = jdCFrame(nd.cf) end) end
		elseif cls == "Decal" or cls == "Texture" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.fc then pcall(function() inst.Face = jdEnum(Enum.NormalId, nd.fc, Enum.NormalId.Front) end) end
			if nd.col then inst.Color3 = jdColor3(nd.col) end
			if nd.tr ~= nil then inst.Transparency = nd.tr end
			if cls == "Texture" then
				if nd.su then inst.StudsPerTileU = nd.su end
				if nd.sv then inst.StudsPerTileV = nd.sv end
			end
		elseif cls == "SpecialMesh" then
			inst = Instance.new("SpecialMesh")
			inst.Name = nd.n
			if nd.mt then pcall(function() inst.MeshType = jdEnum(Enum.MeshType, nd.mt, Enum.MeshType.FileMesh) end) end
			if nd.mid then pcall(function() inst.MeshId = nd.mid end) end
			if nd.tid then pcall(function() inst.TextureId = nd.tid end) end
			if nd.sc then pcall(function() inst.Scale = jdVec3(nd.sc) end) end
			if nd.off then pcall(function() inst.Offset = jdVec3(nd.off) end) end
		elseif cls == "SurfaceAppearance" then
			local okSa, sa = pcall(Instance.new, "SurfaceAppearance")
			if okSa and sa then
				inst = sa
				inst.Name = nd.n
				if nd.cm then pcall(function() sa.ColorMap = nd.cm end) end
				if nd.mm then pcall(function() sa.MetalnessMap = nd.mm end) end
				if nd.nm then pcall(function() sa.NormalMap = nd.nm end) end
				if nd.rm then pcall(function() sa.RoughnessMap = nd.rm end) end
				if nd.am then pcall(function() sa.AlphaMode = jdEnum(Enum.AlphaMode, nd.am, Enum.AlphaMode.Overlay) end) end
			end
		elseif cls == "ParticleEmitter" then
			inst = Instance.new("ParticleEmitter")
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.sz then pcall(function() inst.Size = jdNumSeq(nd.sz, false) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if nd.rt ~= nil then pcall(function() inst.Rate = nd.rt end) end
			if nd.lt then pcall(function() inst.Lifetime = jdNumRange(nd.lt) end) end
			if nd.sp then pcall(function() inst.Speed = jdNumRange(nd.sp) end) end
			if nd.rs then pcall(function() inst.RotSpeed = jdNumRange(nd.rs) end) end
			if nd.ro then pcall(function() inst.Rotation = jdNumRange(nd.ro) end) end
			if nd.sa then pcall(function() inst.SpreadAngle = jdVec2(nd.sa) end) end
			if nd.ac then pcall(function() inst.Acceleration = jdVec3(nd.ac) end) end
			if nd.dg ~= nil then pcall(function() inst.Drag = nd.dg end) end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			if nd.li ~= nil then pcall(function() inst.LightInfluence = nd.li end) end
			if nd.zo ~= nil then pcall(function() inst.ZOffset = nd.zo end) end
			if nd.lp ~= nil then pcall(function() inst.LockedToPart = (nd.lp == true) end) end
			if nd.ori then pcall(function() inst.Orientation = jdEnum(Enum.ParticleOrientation, nd.ori, Enum.ParticleOrientation.FacingCamera) end) end
			if nd.ed then pcall(function() inst.EmissionDirection = jdEnum(Enum.NormalId, nd.ed, Enum.NormalId.Top) end) end
			if nd.sq then pcall(function() inst.Squash = jdNumSeq(nd.sq, true) end) end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Beam" or cls == "Trail" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.tx then pcall(function() inst.Texture = nd.tx end) end
			if nd.col then pcall(function() inst.Color = jdColSeq(nd.col) end) end
			if nd.tr then pcall(function() inst.Transparency = jdNumSeq(nd.tr, false) end) end
			if nd.le ~= nil then pcall(function() inst.LightEmission = nd.le end) end
			if cls == "Beam" then
				if nd.w0 then inst.Width0 = nd.w0 end
				if nd.w1 then inst.Width1 = nd.w1 end
				if nd.c0 then inst.CurveSize0 = nd.c0 end
				if nd.c1 then inst.CurveSize1 = nd.c1 end
			else
				if nd.lt then inst.Lifetime = nd.lt end
			end
			inst.Enabled = (nd.en ~= false)
			pendingLinks[#pendingLinks + 1] = { inst = inst, nd = nd, kind = "att" }
		elseif cls == "PointLight" or cls == "SpotLight" or cls == "SurfaceLight" then
			inst = Instance.new(cls)
			inst.Name = nd.n
			if nd.col then inst.Color = jdColor3(nd.col) end
			if nd.br ~= nil then inst.Brightness = nd.br end
			if nd.rg ~= nil then inst.Range = nd.rg end
			if cls ~= "PointLight" then
				if nd.ang ~= nil then inst.Angle = nd.ang end
				if nd.fc then pcall(function() inst.Face = jdEnum(Enum.NormalId, nd.fc, Enum.NormalId.Front) end) end
			end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Highlight" then
			inst = Instance.new("Highlight")
			inst.Name = nd.n
			if nd.fc then inst.FillColor = jdColor3(nd.fc) end
			if nd.ft ~= nil then inst.FillTransparency = nd.ft end
			if nd.oc then inst.OutlineColor = jdColor3(nd.oc) end
			if nd.ot ~= nil then inst.OutlineTransparency = nd.ot end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "Sky" then
			inst = Instance.new("Sky")
			inst.Name = nd.n
			if nd.bk then inst.SkyboxBk = nd.bk end
			if nd.dn then inst.SkyboxDn = nd.dn end
			if nd.ft then inst.SkyboxFt = nd.ft end
			if nd.lf then inst.SkyboxLf = nd.lf end
			if nd.rt then inst.SkyboxRt = nd.rt end
			if nd.up then inst.SkyboxUp = nd.up end
		elseif cls == "Atmosphere" then
			inst = Instance.new("Atmosphere")
			inst.Name = nd.n
			if nd.dn ~= nil then inst.Density = nd.dn end
			if nd.off ~= nil then inst.Offset = nd.off end
			if nd.col then inst.Color = jdColor3(nd.col) end
			if nd.dc then inst.Decay = jdColor3(nd.dc) end
			if nd.gl ~= nil then inst.Glare = nd.gl end
			if nd.hz ~= nil then inst.Haze = nd.hz end
		elseif cls == "ColorCorrectionEffect" then
			inst = Instance.new("ColorCorrectionEffect")
			inst.Name = nd.n
			if nd.br ~= nil then inst.Brightness = nd.br end
			if nd.ct ~= nil then inst.Contrast = nd.ct end
			if nd.st ~= nil then inst.Saturation = nd.st end
			if nd.tc then inst.TintColor = jdColor3(nd.tc) end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "BloomEffect" then
			inst = Instance.new("BloomEffect")
			inst.Name = nd.n
			if nd.it ~= nil then inst.Intensity = nd.it end
			if nd.sz ~= nil then inst.Size = nd.sz end
			if nd.th ~= nil then inst.Threshold = nd.th end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "BlurEffect" then
			inst = Instance.new("BlurEffect")
			inst.Name = nd.n
			if nd.sz ~= nil then inst.Size = nd.sz end
			inst.Enabled = (nd.en ~= false)
		elseif cls == "DepthOfFieldEffect" or cls == "SunRaysEffect" then
			local okFx, fx = pcall(Instance.new, cls)
			if okFx and fx then
				inst = fx
				inst.Name = nd.n
			end
		end

		if inst then
			created[nd.i] = inst
		end
	end

	for _, nd in ipairs(nodes) do
		local inst = created[nd.i]
		local par = nd.p and nd.p > 0 and created[nd.p] or nil
		if inst and par and inst ~= par then
			pcall(function() inst.Parent = par end)
		end
	end

	for _, lk in ipairs(pendingLinks) do
		local a0 = lk.nd.a0 and created[lk.nd.a0]
		local a1 = lk.nd.a1 and created[lk.nd.a1]
		if a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment") then
			pcall(function()
				lk.inst.Attachment0 = a0
				lk.inst.Attachment1 = a1
			end)
		else
			lk.inst:Destroy()
		end
	end

	local root = created[1]
	if root and root:IsA("Model") then
		local rp = root:FindFirstChild("Root")
		if rp and rp:IsA("BasePart") then
			root.PrimaryPart = rp
		end
	end
	return root
end

function Cut.SpawnBackground(skin, cutType)
	if not skin then return false end
	local ctLow = tostring(cutType or "Intro"):lower()
	local sceneKind = (ctLow:find("victory", 1, true) or ctLow:find("outro", 1, true)) and "Outro" or "Intro"
	local template = cutFindBackgroundTemplate(skin, sceneKind)
	local sceneNodes = nil
	if not template then
		sceneNodes = cutLoadDiskScene(skin)
		if not sceneNodes then
			local idLow = tostring(skin.IdLower or skin.Id or ""):lower()
			local embedded = cutLoadEmbeddedScenes()
			sceneNodes = embedded[idLow]
		end
	end
	if not template and not sceneNodes then return false end

	local misc = workspace:FindFirstChild("Misc") or workspace:WaitForChild("Misc", 3)
	if not misc then return false end

	if Cut.BgGuardConn then
		pcall(function() Cut.BgGuardConn:Disconnect() end)
		Cut.BgGuardConn = nil
	end
	if Cut.BgMaterials and Cut.BgMaterials.Parent then
		pcall(function() Cut.BgMaterials:Destroy() end)
		Cut.BgMaterials = nil
	end

	for _, ch in ipairs(misc:GetChildren()) do
		if ch.Name == "KillerCutsceneBackground" then
			pcall(function() ch:Destroy() end)
		end
	end

	local bg = nil
	local needsPivot = false
	if template then
		local okClone, cloned = pcall(function() return template:Clone() end)
		if okClone and cloned then
			bg = cloned
			needsPivot = true
		end
	elseif sceneNodes then
		local okBuild, built = pcall(cutBuildScene, sceneNodes)
		if okBuild and built then
			bg = built
		end
	end
	if not bg then return false end

	bg.Name = "KillerCutsceneBackground"
	bg:SetAttribute("__SCBg", true)
	bg.Parent = misc
	if needsPivot then
		pcall(function() bg:PivotTo(CFrame.new(0, 10000, 0)) end)
	end
	Cut.ActiveBg = bg

	local lightingFolder = bg:FindFirstChild("Lighting")
	if lightingFolder then
		local LightingMod = safeRequire({ "Modules", "Schematics", "Lighting" })
		if LightingMod and type(LightingMod.SetCustomLighting) == "function" then
			pcall(function()
				LightingMod.isInCutscene = true
				LightingMod:SetCustomLighting(lightingFolder)
			end)
		end
	end

	local matsFolder = bg:FindFirstChild("Materials")
	if matsFolder then
		local okM, matClone = pcall(function() return matsFolder:Clone() end)
		if okM and matClone then
			matClone.Parent = game:GetService("MaterialService")
			Cut.BgMaterials = matClone
		end
	end

	Cut.BgGuardConn = misc.ChildAdded:Connect(function(ch)
		if ch ~= bg and ch.Name == "KillerCutsceneBackground" and not ch:GetAttribute("__SCBg") then
			task.defer(function()
				if ch and ch.Parent then pcall(function() ch:Destroy() end) end
			end)
		end
	end)

	task.delay(14, function()
		if Cut.BgGuardConn then
			pcall(function() Cut.BgGuardConn:Disconnect() end)
			Cut.BgGuardConn = nil
		end
	end)

	task.delay(30, function()
		if bg and bg.Parent then pcall(function() bg:Destroy() end) end
		if Cut.BgMaterials and Cut.BgMaterials.Parent then
			pcall(function() Cut.BgMaterials:Destroy() end)
			Cut.BgMaterials = nil
		end
	end)

	return true
end

function Cut.HookActors()
	if not ActorsMod then return end

	local origApply = cutOriginal("ApplySkinDataToActorInfo", ActorsMod)
	if origApply then
		Cut.Count.ApplySkinDataToActorInfo = 0
		ActorsMod.ApplySkinDataToActorInfo = function(self, info, ...)
			local skin = (type(info) == "table" and Cut.IsLocalInfo(info)) and Cut.SkinForActor(info.ActorName) or nil
			if not skin then
				return origApply(self, info, ...)
			end
			local res = origApply(self, info, ...)
			if type(info.Config) == "table" then
				local liveMerged = getMergedConfigForSkin(skin.Category, skin.SourceCharName, skin.Folder or skin.Config)
				local ioCfg = IO.Build(skin, liveMerged or info.Config)
				info.Config = IO.Overlay(info.Config, ioCfg)
			end
			Cut.LocalSkin = skin
			Cut.Count.ApplySkinDataToActorInfo += 1
			return res
		end
		Cut.Hooked.ApplySkinDataToActorInfo = true
	end

	local origCreate = cutOriginal("CreateCutsceneActor", ActorsMod)
	if origCreate then
		Cut.Count.CreateCutsceneActor = 0
		ActorsMod.CreateCutsceneActor = function(...)
			local args = table.pack(...)
			local idx, info = cutFindInfoArg(args)
			local skin = idx and Cut.SkinForActor(info.ActorName) or nil
			if not skin then return origCreate(...) end
			Cut.LocalRig = info.Rig
			Cut.LocalSkin = skin
			local cutTypeArg = (type(args[idx + 1]) == "string" and args[idx + 1]) or "Introduction"
			pcall(Cut.SpawnBackground, skin, cutTypeArg)
			local okP, proxy, rigCopy = pcall(Cut.MakeProxy, info, skin, true)
			if not okP then
				Cut.Note("CreateCutsceneActor", proxy)
				return origCreate(...)
			end
			args[idx] = proxy
			local res = table.pack(pcall(origCreate, table.unpack(args, 1, args.n)))
			if rigCopy then
				task.delay(60, function() pcall(function() rigCopy:Destroy() end) end)
			end
			if res[1] then
				local actorRig, camRig, tracks = res[2], res[3], res[4]
				if type(info) == "table" and type(info.Config) == "table" and type(proxy) == "table" and type(proxy.Config) == "table" then
					pcall(applyMergedConfigInPlace, info.Config, proxy.Config)
				end
				if typeof(actorRig) == "Instance" then
					cutPrepRigParts(actorRig, "HumanoidRootPart")
					cutEnsureAnimator(actorRig)
					local aHum = actorRig:FindFirstChildOfClass("Humanoid")
					if aHum then
						pcall(function()
							aHum.PlatformStand = false
							aHum.EvaluateStateMachine = true
						end)
					end
				end

				if type(tracks) == "table" then
					local cutType = (type(args[idx + 1]) == "string" and args[idx + 1]) or "Introduction"
					local camLen = (tracks.CameraRig and tracks.CameraRig.Length) or 0
					local kilLen = (tracks.KillerRig and tracks.KillerRig.Length) or 0
					if camLen <= 0.1 or kilLen <= 0.1 then
						local baseCfg = safeRequire({ "Assets", skin.Category, skin.CharName, "Config" })
						local baseAnim = type(baseCfg) == "table" and type(baseCfg.Animations) == "table" and baseCfg.Animations[cutType]
						if type(baseAnim) == "table" and UtilMod and type(UtilMod.LoadAnimationFromID) == "function" then
							if kilLen <= 0.1 and baseAnim.KillerRig and typeof(actorRig) == "Instance" then
								local okF, trF = pcall(UtilMod.LoadAnimationFromID, UtilMod, actorRig, baseAnim.KillerRig, true)
								if okF and trF and trF.Length > 0.1 then
									if tracks.KillerRig then pcall(function() tracks.KillerRig:Stop(0) end) end
									tracks.KillerRig = trF
									kilLen = trF.Length
								end
							end
							if camLen <= 0.1 and baseAnim.CameraRig and typeof(camRig) == "Instance" then
								local okF, trF = pcall(UtilMod.LoadAnimationFromID, UtilMod, camRig, baseAnim.CameraRig, true)
								if okF and trF and trF.Length > 0.1 then
									if tracks.CameraRig then pcall(function() tracks.CameraRig:Stop(0) end) end
									tracks.CameraRig = trF
									camLen = trF.Length
								end
							end
						end
					end
					warn(string.format("[SC Cut] %s | camLen=%.2f kilLen=%.2f", tostring(skin.Id), camLen, kilLen))
					local needsRescue = camLen <= 0.1 or kilLen <= 0.1
					if needsRescue and type(info.Config) == "table" and not info.Config.ForcedIntroTime then
						info.Config.ForcedIntroTime = 5.5
					end
					local function kickTracks()
						for _, tr in pairs(tracks) do
							if typeof(tr) == "Instance" and tr:IsA("AnimationTrack") then
								pcall(function()
									tr.Priority = Enum.AnimationPriority.Action4
									if not tr.IsPlaying then tr:Play(0, 1, 1) end
									if tr.Speed == 0 then tr:AdjustSpeed(1) end
								end)
							end
						end
					end
					kickTracks()
					task.defer(kickTracks)
					task.delay(0.15, kickTracks)
					pcall(function()
						local cutCfg = Cut.Config(skin)
						local vlRoot = type(cutCfg) == "table" and cutCfg.Voicelines
						if type(vlRoot) == "table" then
							local ctLow = tostring(cutType or "Introduction"):lower()
							local isOutro = ctLow:find("victory", 1, true) ~= nil or ctLow:find("outro", 1, true) ~= nil
							local node = isOutro and (vlRoot.Victory or vlRoot.Outro) or (vlRoot.Introduction or vlRoot.Intro)
							if node and node ~= false then
								local lines = {}
								collectLinesFromNode(node, lines, 1.15, {})
								if #lines > 0 then
									local pick = lines[math.random(1, #lines)]
									if pick and pick.id then
										local s = Instance.new("Sound")
										s.Name = "__SCCutVoiceline"
										s.SoundId = pick.id
										s.Volume = pick.vol or 1.15
										s.Parent = SoundService
										s:Play()
										s.Ended:Once(function() pcall(function() s:Destroy() end) end)
										task.delay(12, function() pcall(function() s:Destroy() end) end)
									end
								end
							end
						end
					end)
					if needsRescue then
						task.spawn(function()
							local deadline = os.clock() + 3.0
							while os.clock() < deadline and typeof(camRig) == "Instance" and camRig.Parent do
								kickTracks()
								if tracks.CameraRig and tracks.CameraRig.Length > 0.1 and tracks.CameraRig.Speed > 0
									and (not tracks.KillerRig or (tracks.KillerRig.Length > 0.1 and tracks.KillerRig.Speed > 0)) then
									break
								end
								task.wait(0.05)
							end
						end)
					end
				end
				Cut.Count.CreateCutsceneActor += 1
				return table.unpack(res, 2, res.n)
			end
			Cut.Note("CreateCutsceneActor", res[2])
			cutClearMiscRigs()
			return origCreate(...)
		end
		Cut.Hooked.CreateCutsceneActor = true
	end

	local origVideo = cutOriginal("GetCutsceneVideo", ActorsMod)
	if origVideo then
		Cut.Count.GetCutsceneVideo = 0
		ActorsMod.GetCutsceneVideo = function(...)
			local args = table.pack(...)
			local idx, info = cutFindInfoArg(args)
			local skin = idx and Cut.SkinForActor(info.ActorName) or nil
			if not skin then return origVideo(...) end
			Cut.LocalRig = info.Rig
			Cut.LocalSkin = skin
			local okP, proxy = pcall(Cut.MakeProxy, info, skin, false)
			if not okP then
				Cut.Note("GetCutsceneVideo", proxy)
				return origVideo(...)
			end
			args[idx] = proxy
			local res = table.pack(pcall(origVideo, table.unpack(args, 1, args.n)))
			if res[1] then
				Cut.Count.GetCutsceneVideo += 1
				return table.unpack(res, 2, res.n)
			end
			Cut.Note("GetCutsceneVideo", res[2])
			return origVideo(...)
		end
		Cut.Hooked.GetCutsceneVideo = true
	end
end

function Cut.HookMaps()
	local MapsMod = safeRequire({ "Modules", "Gameplay", "Maps" })
	if not MapsMod then return end
	local orig = cutOriginal("GenerateKillerScene", MapsMod)
	if not orig then return end
	Cut.Count.GenerateKillerScene = 0
	MapsMod.GenerateKillerScene = function(...)
		local args = table.pack(...)
		local rig, kind = nil, nil
		for i = 1, math.min(args.n, 3) do
			local a = args[i]
			if typeof(a) == "Instance" and not rig then rig = a end
			if type(a) == "string" and not kind then kind = a end
		end
		local skin = nil
		if rig and kind then
			local localActor = ActorsMod and type(ActorsMod.CurrentActors) == "table" and ActorsMod.CurrentActors[LocalPlayer]
			local isLocal = (rig == Cut.LocalRig)
				or (rig == LocalPlayer.Character)
				or (localActor and localActor.Rig == rig)
				or (rig:GetAttribute("Username") == LocalPlayer.Name)
			if isLocal then
				skin = (rig == Cut.LocalRig and Cut.LocalSkin) or Cut.SkinForActor(getCharacterActorName(rig) or rig.Name)
			end
		end
		local previous, changed = nil, false
		if skin then
			local kindRoot = resolvePath(ReplicatedStorage, { "Assets", "Instances", "KillerBackgrounds", kind })
			local hasCustomBg = false
			if kindRoot then
				for _, cname in ipairs({ rig.Name, skin.SourceCharName, skin.CharName }) do
					local bgChar = cname and kindRoot:FindFirstChild(cname)
					if bgChar and bgChar:FindFirstChild(skin.Id) then
						hasCustomBg = true
						break
					end
				end
			end
			previous = rig:GetAttribute("SkinName")
			local targetAttr = hasCustomBg and skin.Id or nil
			if previous ~= targetAttr then
				changed = pcall(function() rig:SetAttribute("SkinName", targetAttr) end)
			end
		end
		local res = table.pack(pcall(orig, table.unpack(args, 1, args.n)))
		if changed then
			pcall(function() rig:SetAttribute("SkinName", previous) end)
			Cut.Count.GenerateKillerScene += 1
		end
		if not res[1] then error(res[2], 0) end
		return table.unpack(res, 2, res.n)
	end
	Cut.Hooked.GenerateKillerScene = true
end

function Cut.Install()
	pcall(Cut.HookActors)
	pcall(Cut.HookMaps)
	local n = 0
	for _ in pairs(Cut.Hooked) do n += 1 end
	Cut.HookCount = n
	return n
end
Cut.Install()

local function applySkinToCharacter(character, skinData)
	if not character or not skinData then return false, "No character" end
	if isExcludedChar(skinData.SourceCharName) or isExcludedChar(skinData.CharName) or isExcludedSkin(skinData.Id, skinData.Name, skinData.CharName) then
		return false, "Disabled character/skin"
	end
	if not isInMatch(character) then return false, "Match only (Saved)" end
	if not isSameCharacter(character, skinData.CharName) then return false, "Saved for " .. skinData.CharName end

	clearActiveHooks(true)
	restorePatchedConfigs()
	local myApply = State.ApplyToken

	local origSkinId = character:GetAttribute("__OriginalSkinName")
	if type(origSkinId) ~= "string" or origSkinId == "" then
		local cand = character:GetAttribute("SkinName")
			or character:GetAttribute("ActorSkin")
			or character:GetAttribute("Skin")
		if type(cand) ~= "string" or cand == "" then
			local liveInfo = getLiveActorInfo(character)
			if type(liveInfo) == "table" then
				cand = liveInfo.ActorSkin or liveInfo.SkinName or (typeof(liveInfo.SkinFolder) == "Instance" and liveInfo.SkinFolder.Name)
			end
		end
		origSkinId = (type(cand) == "string") and cand or ""
		pcall(function() character:SetAttribute("__OriginalSkinName", origSkinId) end)
	end

	local origSkinFolder = nil
	if origSkinId ~= "" then
		origSkinFolder = resolvePath(ReplicatedStorage, { "Assets", "Skins", skinData.Category, skinData.CharName, origSkinId })
			or resolvePath(ReplicatedStorage, { "Assets", "Skins", skinData.Category, skinData.SourceCharName, origSkinId })
		if not origSkinFolder then
			local origLow = origSkinId:lower()
			local charBucket = State.Index[skinData.Category] and State.Index[skinData.Category][skinData.CharName]
			if charBucket and charBucket.Skins then
				for _, s in ipairs(charBucket.Skins) do
					if s.IdLower == origLow or s.NameLower == origLow then
						origSkinFolder = s.Folder
						break
					end
				end
			end
		end
	end

	local origMergedCfg = getMergedConfigForSkin(skinData.Category, skinData.CharName, origSkinFolder)
	local newMergedCfg = getMergedConfigForSkin(skinData.Category, skinData.SourceCharName, skinData.Folder or skinData.Config)
	local ioCfg, ioCounts = IO.Build(skinData, newMergedCfg)
	newMergedCfg = IO.Overlay(newMergedCfg, ioCfg)

	local hasCustomChase = CUSTOM_AUDIO.HasChase(skinData)
	if hasCustomChase then
		if type(newMergedCfg) == "table" then
			newMergedCfg.Sounds = type(newMergedCfg.Sounds) == "table" and newMergedCfg.Sounds or {}
			newMergedCfg.Sounds.TerrorRadiusThemes = {}
			newMergedCfg.Sounds.ChaseTheme = nil
		end
	elseif type(newMergedCfg.Sounds) == "table" and not newMergedCfg.Sounds.TerrorRadiusThemes then
		local baseCfg = safeRequire({ "Assets", skinData.Category, skinData.SourceCharName, "Config" })
		if baseCfg and type(baseCfg.Sounds) == "table" and baseCfg.Sounds.TerrorRadiusThemes then
			newMergedCfg.Sounds.TerrorRadiusThemes = baseCfg.Sounds.TerrorRadiusThemes
		end
	end
	newMergedCfg = applyCustomChaseOverride(skinData, newMergedCfg)

	collectFolderAnimations(skinData, newMergedCfg)

	local animMap = buildReverseIdMap(
		origMergedCfg and origMergedCfg.Animations,
		newMergedCfg and newMergedCfg.Animations,
		false
	)
	if newMergedCfg and type(newMergedCfg.Animations) == "table" then
		local newFlat = flattenAssetTable(newMergedCfg.Animations, "")
		for r6Id, r6Key in pairs(ROBLOX_DEFAULT_R6_ANIMS) do
			if not animMap[r6Id] then
				local rep = findAnimInSkinFlat(newFlat, r6Key)
				if rep then animMap[r6Id] = rep end
			end
		end
		if origMergedCfg and type(origMergedCfg.Animations) == "table" then
			local origFlat = flattenAssetTable(origMergedCfg.Animations, "")
			for origKey, origId in pairs(origFlat) do
				if not animMap[origId] then
					local kl = tostring(origKey):lower()
					if not (kl:find("playerrig", 1, true) or kl:find("victimrig", 1, true) or kl:find("camerarig", 1, true)) then
						local rep = findAnimInSkinFlat(newFlat, origKey)
						if rep and rep ~= origId then
							animMap[origId] = rep
						end
					end
				end
			end
		end
	end

	local origAudioCombined = {
		Sounds = origMergedCfg and origMergedCfg.Sounds or {},
		Voicelines = origMergedCfg and origMergedCfg.Voicelines or {},
	}
	local customBlockedTRIds = nil
	do
		local customChaseId, customChaseVol = CUSTOM_AUDIO.GetChaseAsset(skinData)
		if customChaseId then
			local chaseSound = Instance.new("Sound")
			chaseSound.Name = "__SkinChangerCustomChase"
			chaseSound.SoundId = customChaseId
			chaseSound.Looped = true
			chaseSound.Volume = 0
			chaseSound.Parent = SoundService

			local baseTRIds = {}
			local function collectTRIds(tbl)
				if type(tbl) ~= "table" then return end
				local flat = flattenAssetTable(tbl, "")
				for _, id in pairs(flat) do
					if id then baseTRIds[id] = true end
				end
			end
			local function collectFromSounds(snds)
				if type(snds) ~= "table" then return end
				collectTRIds(snds.TerrorRadiusThemes)
				local ct = snds.ChaseTheme
				if type(ct) == "table" then
					collectTRIds(ct)
				else
					local ctId = normalizeAssetId(ct)
					if ctId then baseTRIds[ctId] = true end
				end
			end
			if origMergedCfg then collectFromSounds(origMergedCfg.Sounds) end
			local baseCfgTR = safeRequire({ "Assets", skinData.Category, skinData.SourceCharName, "Config" })
			if baseCfgTR then collectFromSounds(baseCfgTR.Sounds) end
			local liveInfoTR = getLiveActorInfo(character)
			if liveInfoTR then
				if type(liveInfoTR.Config) == "table" then
					collectFromSounds(liveInfoTR.Config.Sounds)
				end
				if ChaseThemesMod and type(ChaseThemesMod.KillerRemoved) == "function" then
					pcall(function() ChaseThemesMod:KillerRemoved(liveInfoTR) end)
				end
			end
			customBlockedTRIds = baseTRIds

			local targetVol = math.clamp(customChaseVol or 0.85, 0.1, 1.5)
			local nextCheck = 0
			local inChase = false
			local stopped = false
			local sawMultipleSurvivors = false
			local trackedTRSounds = setmetatable({}, { __mode = "k" })
			local trConns = {}

			local function isBaseTRSound(inst)
				if inst == chaseSound then return false end
				if inst.Name == "__SkinChangerVoiceline" or inst.Name == "__SkinChangerChasePreview" or inst.Name == "__SkinChangerCustomChase" or inst.Name == "__SkinChangerGoldenLMS" then
					return false
				end
				local isS = inst:IsA("Sound")
				local isA = inst:IsA("AudioPlayer")
				if not isS and not isA then return false end
				local sid = normalizeAssetId(isS and inst.SoundId or inst.AssetId)
				if sid and baseTRIds[sid] then return true end
				local nl = inst.Name:lower()
				if nl:find("terrorradius", 1, true) or nl:find("chasetheme", 1, true) or nl:find("chase_theme", 1, true) then
					return true
				end
				return false
			end

			local function silenceTRSound(inst)
				pcall(function()
					inst.Volume = 0
					if inst.IsPlaying then inst:Stop() end
				end)
			end

			local function watchTRSound(inst)
				if stopped or trackedTRSounds[inst] or not isBaseTRSound(inst) then return end
				trackedTRSounds[inst] = true
				silenceTRSound(inst)
				local c1 = inst:GetPropertyChangedSignal("Volume"):Connect(function()
					if not stopped and inst.Volume > 0 then
						silenceTRSound(inst)
					end
				end)
				local c2 = inst:GetPropertyChangedSignal("IsPlaying"):Connect(function()
					if not stopped and inst.IsPlaying then
						silenceTRSound(inst)
					end
				end)
				table.insert(trConns, c1)
				table.insert(trConns, c2)
			end

			local function scanTRContainer(container, asyncBatch)
				if not container then return end
				table.insert(trConns, container.DescendantAdded:Connect(watchTRSound))
				if asyncBatch then
					task.spawn(function()
						local list = container:GetDescendants()
						for i = 1, #list do
							if stopped then return end
							watchTRSound(list[i])
							if i % CONFIG.AudioScanBatch == 0 then task.wait() end
						end
					end)
				else
					for _, d in ipairs(container:GetDescendants()) do
						watchTRSound(d)
					end
				end
			end

			scanTRContainer(SoundService, false)
			scanTRContainer(character, false)
			scanTRContainer(workspace.CurrentCamera, false)
			scanTRContainer(workspace, true)
			local pguiTR = LocalPlayer:FindFirstChild("PlayerGui")
			if pguiTR then scanTRContainer(pguiTR, false) end

			local function stopCustomChaseNow()
				inChase = false
				if chaseSound and chaseSound.Parent then
					pcall(function()
						chaseSound.Volume = 0
						chaseSound:Stop()
					end)
				end
			end

			local myHum = character:FindFirstChildOfClass("Humanoid")
			if myHum then
				table.insert(State.ActiveConnections, myHum.Died:Connect(stopCustomChaseNow))
			end
			table.insert(State.ActiveConnections, character.AncestryChanged:Connect(function(_, newParent)
				if not newParent then
					stopCustomChaseNow()
				end
			end))

			local chaseConn = RunService.RenderStepped:Connect(function(dt)
				if stopped or not chaseSound or not chaseSound.Parent then
					return
				end
				local alive = character and character.Parent ~= nil and LocalPlayer.Character == character and isInMatch(character)
				if alive then
					local h = character:FindFirstChildOfClass("Humanoid")
					if h and h.Health <= 0 then
						alive = false
					end
				end
				if not alive then
					stopCustomChaseNow()
					return
				end

				for s in pairs(trackedTRSounds) do
					if s and s.Parent and (s.Volume > 0 or s.IsPlaying) then
						silenceTRSound(s)
					end
				end

				local now = os.clock()
				if now >= nextCheck then
					nextCheck = now + 0.10
					local li = getLiveActorInfo(character)
					if li and ChaseThemesMod and type(ChaseThemesMod.KillerRemoved) == "function" then
						pcall(function() ChaseThemesMod:KillerRemoved(li) end)
					end
					local wsPlayers = workspace:FindFirstChild("Players")
					local survFolder = wsPlayers and wsPlayers:FindFirstChild("Survivors")
					local aliveSurvivors = 0
					if survFolder then
						for _, surv in ipairs(survFolder:GetChildren()) do
							if surv ~= character and surv:IsA("Model") then
								local hum = surv:FindFirstChildOfClass("Humanoid")
								if not hum or hum.Health > 0 then
									aliveSurvivors += 1
								end
							end
						end
					end
					if aliveSurvivors >= 2 then
						sawMultipleSurvivors = true
					end
					if sawMultipleSurvivors and aliveSurvivors <= 1 then
						stopCustomChaseNow()
						nextCheck = now + 0.25
						return
					end

					local minDist = math.huge
					local okPos, myPos = pcall(function() return character:GetPivot().Position end)
					if okPos and myPos and survFolder then
						for _, surv in ipairs(survFolder:GetChildren()) do
							if surv ~= character and surv:IsA("Model") then
								local hum = surv:FindFirstChildOfClass("Humanoid")
								if not hum or hum.Health > 0 then
									local okS, sPos = pcall(function() return surv:GetPivot().Position end)
									if okS and sPos then
										local d = (sPos - myPos).Magnitude
										if d < minDist then minDist = d end
									end
								end
							end
						end
					end
					if minDist <= 42 then
						inChase = true
					elseif minDist >= 55 then
						inChase = false
					end
				end

				local goal = inChase and targetVol or 0
				if goal > 0 and not chaseSound.IsPlaying then
					pcall(function() chaseSound:Play() end)
				end
				local step = math.min(1, dt * 4.0)
				local newV = chaseSound.Volume + (goal - chaseSound.Volume) * step
				if math.abs(newV - goal) < 0.01 then newV = goal end
				chaseSound.Volume = newV
				if newV == 0 and chaseSound.IsPlaying then
					pcall(function() chaseSound:Stop() end)
				end
			end)

			table.insert(State.ActiveConnections, chaseConn)
			table.insert(State.ActiveConnections, {
				Disconnect = function()
					stopped = true
					for _, c in ipairs(trConns) do
						pcall(function() c:Disconnect() end)
					end
					table.clear(trConns)
					if chaseSound and chaseSound.Parent then
						pcall(function()
							chaseSound:Stop()
							chaseSound:Destroy()
						end)
					end
				end,
			})
		end
	end
	-- Prevent base character voicelines (e.g. default c00lkidd) from bleeding into skins that override, replace, or disable voicelines
	do
		local rawSkinCfg = type(skinData.Config) == "table" and skinData.Config or nil
		if not rawSkinCfg and typeof(skinData.Folder) == "Instance" then
			local cm = skinData.Folder:FindFirstChild("Config")
			if cm and cm:IsA("ModuleScript") then
				local okC, resC = pcall(require, cm)
				if okC and type(resC) == "table" then rawSkinCfg = resC end
			end
		end
		local rawVl = rawSkinCfg and rawSkinCfg.Voicelines
		local rawSoundsVl = rawSkinCfg and type(rawSkinCfg.Sounds) == "table" and rawSkinCfg.Sounds.Voicelines
		local rawExplicitDisable = rawSkinCfg ~= nil and (
			rawVl == false
			or rawSoundsVl == false
			or rawSkinCfg.DisableVoicelines == true
			or rawSkinCfg.NoVoicelines == true
			or rawSkinCfg.MuteVoicelines == true
			or (type(rawVl) == "table" and next(rawVl) == nil)
		)
		local rawOwnVl = (type(rawVl) == "table" and next(rawVl) ~= nil and rawVl)
			or (type(rawSoundsVl) == "table" and next(rawSoundsVl) ~= nil and rawSoundsVl)
			or nil

		if type(newMergedCfg) == "table" then
			if CUSTOM_AUDIO.HasVoices(skinData) or rawExplicitDisable then
				newMergedCfg.Voicelines = {}
				if type(newMergedCfg.Sounds) == "table" and newMergedCfg.Sounds.Voicelines ~= nil then
					local sCopy = IO.Shallow(newMergedCfg.Sounds)
					sCopy.Voicelines = nil
					newMergedCfg.Sounds = sCopy
				end
			elseif rawOwnVl then
				newMergedCfg.Voicelines = IO.Copy(rawOwnVl)
				if type(newMergedCfg.Sounds) == "table" and newMergedCfg.Sounds.Voicelines ~= nil then
					local sCopy = IO.Shallow(newMergedCfg.Sounds)
					sCopy.Voicelines = nil
					newMergedCfg.Sounds = sCopy
				end
			end
		end
	end

	local newAudioCombined = {
		Sounds = newMergedCfg and newMergedCfg.Sounds or {},
		Voicelines = newMergedCfg and newMergedCfg.Voicelines or {},
	}
	local soundMap, soundNameMap, origSoundFlat, newSoundFlat, newVols = buildReverseIdMap(
		origAudioCombined,
		newAudioCombined,
		true
	)

	if canonicalCharName(skinData.CharName) == "johndoe" then
		local jdTrail = JD_VFX.GetTemplate(skinData, "t", newMergedCfg)
		local jdShadow = JD_VFX.GetTemplate(skinData, "s", newMergedCfg)
		if jdTrail or jdShadow then
			newMergedCfg.Instances = type(newMergedCfg.Instances) == "table" and newMergedCfg.Instances or {}
			if jdTrail then newMergedCfg.Instances.Trail = jdTrail end
			if jdShadow then newMergedCfg.Instances.Shadow = jdShadow end
		end
	end
	if canonicalCharName(skinData.CharName) == "twotime" then
		local ttDagger = resolveTwoTimeDaggerTemplate(skinData, newMergedCfg, origMergedCfg)
		if ttDagger then
			newMergedCfg.Instances = type(newMergedCfg.Instances) == "table" and newMergedCfg.Instances or {}
			newMergedCfg.Instances.DaggerTemplate = ttDagger
		end
	end

	startConfigGuard(character, newMergedCfg, skinData)

	local vlBank = buildVoicelineBank(newMergedCfg)
	if CUSTOM_AUDIO.HasVoices(skinData) then
		vlBank = CUSTOM_AUDIO.BuildVoiceBank(skinData)
		CUSTOM_AUDIO.WarmupVoices(skinData)
	end
	local foreignAudioIds = {}
	if customBlockedTRIds then
		for id in pairs(customBlockedTRIds) do
			foreignAudioIds[id] = true
		end
	end
	do
		local charBucket = State.Index[skinData.Category] and State.Index[skinData.Category][skinData.CharName]
		if charBucket and charBucket.Skins then
			for _, otherSkin in ipairs(charBucket.Skins) do
				if otherSkin.Id ~= skinData.Id then
					local oCfg = otherSkin.Config
					if type(oCfg) ~= "table" and typeof(otherSkin.Folder) == "Instance" then
						local cm = otherSkin.Folder:FindFirstChild("Config")
						if cm and cm:IsA("ModuleScript") then
							local okC, resC = pcall(require, cm)
							if okC and type(resC) == "table" then
								oCfg = resC
								otherSkin.Config = resC
							end
						end
					end
					if type(oCfg) == "table" then
						local oSnd = flattenAssetTable(oCfg.Sounds, "")
						for _, id in pairs(oSnd) do foreignAudioIds[id] = true end
						local oVl = flattenAssetTable(oCfg.Voicelines, "")
						for _, id in pairs(oVl) do foreignAudioIds[id] = true end
						if type(oCfg.Sounds) == "table" and type(oCfg.Sounds.Voicelines) == "table" then
							local oVl2 = flattenAssetTable(oCfg.Sounds.Voicelines, "")
							for _, id in pairs(oVl2) do foreignAudioIds[id] = true end
						end
					end
				end
			end
		end
		-- Also include base voicelines if the selected skin has no voicelines or replaces them
		local baseCfgForMute = safeRequire({ "Assets", skinData.Category, skinData.CharName, "Config" })
		if type(baseCfgForMute) == "table" then
			if type(baseCfgForMute.Voicelines) == "table" then
				local bVl = flattenAssetTable(baseCfgForMute.Voicelines, "")
				for _, id in pairs(bVl) do foreignAudioIds[id] = true end
			end
			if type(baseCfgForMute.Sounds) == "table" and type(baseCfgForMute.Sounds.Voicelines) == "table" then
				local bVl2 = flattenAssetTable(baseCfgForMute.Sounds.Voicelines, "")
				for _, id in pairs(bVl2) do foreignAudioIds[id] = true end
			end
		end
		-- Ensure every ID in our skin's vlBank is in newSoundFlat so it's protected
		for evk, list in pairs(vlBank) do
			for idx, item in ipairs(list) do
				if item and item.id then
					newSoundFlat["__vl_" .. tostring(evk) .. "_" .. tostring(idx)] = item.id
				end
			end
		end
		-- Also map any foreign voiceline IDs out of soundMap if target skin has no voicelines
		local hasNewVoicelines = next(vlBank) ~= nil
		if not hasNewVoicelines then
			for id in pairs(foreignAudioIds) do
				if soundMap[id] and not newSoundFlat[id] then
					-- keep SFX remaps if target is in newSoundFlat, otherwise let it mute
				end
			end
		end
	end
	local origAnimIdToKey = {}
	if origMergedCfg and type(origMergedCfg.Animations) == "table" then
		local origAnimFlat = flattenAssetTable(origMergedCfg.Animations, "")
		local origAnimKeyPrio = {}
		for key, id in pairs(origAnimFlat) do
			local prio = animKeyPriority(key)
			if origAnimKeyPrio[id] == nil or prio < origAnimKeyPrio[id] then
				origAnimIdToKey[id] = key
				origAnimKeyPrio[id] = prio
			end
		end
	end

	local sourceRig, lifeModel = getSkinRig3D(skinData, { Timeout = CONFIG.PreviewTimeout, AllowBaseFallback = true })
	if myApply ~= State.ApplyToken or not character.Parent then
		return false, ""
	end
	local okRig = false
	if sourceRig then
		okRig = spawnClientOnlyVisualRig(character, sourceRig, lifeModel, skinData, origMergedCfg, newMergedCfg, animMap, origAnimIdToKey)
	end

	JD_VFX.Hook(character, skinData, newMergedCfg)
	AZURE_GOLEM.Hook(character, skinData, origMergedCfg, newMergedCfg, animMap)
	CUSTOM_AUDIO.HookSFX(character, skinData, origAnimIdToKey, origSoundFlat, soundMap, soundNameMap, newSoundFlat, newVols)
	hookAndPurgeSounds(character, soundMap, soundNameMap, origSoundFlat, newSoundFlat, newVols, foreignAudioIds)
	hookVoiceActedAndVoicelines(character, newMergedCfg, vlBank, origAnimIdToKey)

	return true, okRig and "Applied" or "Applied (audio and theme only)"
end

local lastAppliedChar = nil
local lastAppliedRevision = nil

local function onCharacterReady(char)
	if not char then return end
	local t0 = tick()
	while char.Parent and tick() - t0 < 2.5 do
		if char:FindFirstChild("HumanoidRootPart") and char:FindFirstChildOfClass("Humanoid") then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum:FindFirstChildOfClass("Animator") then
				break
			end
		end
		task.wait(0.1)
	end
	if not char.Parent or not isInMatch(char) then return end

	local rev = char:GetAttribute("SpawnRevision")
	if char == lastAppliedChar and rev ~= nil and rev == lastAppliedRevision then return end

	local actorName = getCharacterActorName(char)
	local saved = (actorName and State.EquippedByChar[actorName])
		or State.EquippedByChar[char.Name]
		or (canonicalCharName(actorName or char.Name) == "slasher" and State.EquippedByChar["Slasher"])

	if saved and not isExcludedChar(saved.SourceCharName) and not isExcludedChar(saved.CharName) and not isExcludedSkin(saved.Id, saved.Name, saved.CharName) and isSameCharacter(char, saved.CharName) then
		lastAppliedChar = char
		lastAppliedRevision = rev
		applySkinToCharacter(char, saved)
	end
end

do
	local readyInProgress = setmetatable({}, { __mode = "k" })
	local readyRetried = setmetatable({}, { __mode = "k" })
	local watchedFolders = setmetatable({}, { __mode = "k" })

	local function scheduleCharacterReady(char, delayTime)
		if not char or readyInProgress[char] then return end
		readyInProgress[char] = true
		task.spawn(function()
			if delayTime and delayTime > 0 then
				task.wait(delayTime)
			end
			pcall(onCharacterReady, char)
			readyInProgress[char] = nil
			if char.Parent and lastAppliedChar ~= char and not readyRetried[char] and isInMatch(char) then
				readyRetried[char] = true
				scheduleCharacterReady(char, 0.2)
			end
		end)
	end

	LocalPlayer.CharacterAdded:Connect(function(char)
		scheduleCharacterReady(char)
		char.AncestryChanged:Connect(function()
			if char.Parent and lastAppliedChar ~= char and isInMatch(char) then
				scheduleCharacterReady(char, 0.2)
			end
		end)
	end)

	local function watchMatchFolder(folder)
		if not folder or watchedFolders[folder] then return end
		watchedFolders[folder] = true
		folder.ChildAdded:Connect(function(child)
			task.spawn(function()
				task.wait(0.35)
				if child.Parent and (child == LocalPlayer.Character or child:GetAttribute("Username") == LocalPlayer.Name) then
					scheduleCharacterReady(child)
				end
			end)
		end)
	end

	task.spawn(function()
		local playersFolder = workspace:WaitForChild("Players", 60)
		if not playersFolder then return end
		local function tryWatch(child)
			if child.Name == "Killers" or child.Name == "Survivors" then
				watchMatchFolder(child)
			end
		end
		for _, child in ipairs(playersFolder:GetChildren()) do
			tryWatch(child)
		end
		playersFolder.ChildAdded:Connect(tryWatch)
	end)
end


local UIHooks = {
	SetStatus = function(_) end,
	UpdateActionButtons = function() end,
	UpdateFavTab = function() end,
	UpdateFavButton = function() end,
}

local GameInv

local function equipSkinData(skin)
	State.EquippedByChar[skin.CharName] = skin
	Fav.SaveEquipped()
	Cut.Prepare(skin)

	local msg
	local char = LocalPlayer.Character
	if char and isInMatch(char) then
		if isSameCharacter(char, skin.CharName) then
			local _, applyMsg = applySkinToCharacter(char, skin)
			msg = applyMsg
		else
			msg = "Saved for " .. skin.CharName
		end
	else
		msg = "Saved for Match (" .. skin.CharName .. ")"
	end
	UIHooks.UpdateActionButtons()
	if GameInv and GameInv.OnSkinEquipped then GameInv.OnSkinEquipped(skin) end
	return msg
end

local function resetSkinData(skin)
	State.EquippedByChar[skin.CharName] = nil
	Fav.SaveEquipped()
	local char = LocalPlayer.Character
	clearActiveHooks(true)
	restorePatchedConfigs()
	if char then
		local actorInfo = getLiveActorInfo(char)
		if actorInfo then
			reloadChaseTheme(actorInfo)
		end
	end
	lastAppliedChar = nil
	lastAppliedRevision = nil
	UIHooks.UpdateActionButtons()
	if GameInv and GameInv.OnSkinReset then GameInv.OnSkinReset(skin) end
	return "Original skin restored"
end

GameInv = {
	Injected = setmetatable({}, { __mode = "k" }),
	InjectedKeys = {},
	SkinByKey = {},
	SkinByCharAndId = {},
	SkinByCharAndName = {},
	AllRenderImages = {},
	DesiredEquipped = {},
	SyncingFav = false,
	SyncingEquip = false,
	HookedNetwork = false,
	Installed = false,
	LastEquipAction = {},
	LastClickedCardByChar = {},
	WatchedProfiles = setmetatable({}, { __mode = "k" }),
	WatchedInvButtons = setmetatable({}, { __mode = "k" }),
	WatchedEqIndicators = setmetatable({}, { __mode = "k" }),
	InvCards = setmetatable({}, { __mode = "k" }),
	NotifContainers = setmetatable({}, { __mode = "k" }),
	ProfilePatchSeq = 0,
	BadgePatchSeq = 0,
	SuppressNotifsUntil = 0,
	NotifWatcherInstalled = false,
}

-- === Notification Suppressor ("Received '...' Skin") ===
function GameInv.IsReceivedSkinNotifText(txt)
	if type(txt) ~= "string" or txt == "" then return false end
	local clean = txt:gsub("<[^>]+>", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
	return (clean:find("received '", 1, true) ~= nil and clean:find("' skin", 1, true) ~= nil)
		or (clean:find("received ", 1, true) ~= nil and clean:find(" skin", 1, true) ~= nil)
end

function GameInv.IsFullScreenContainer(guiObj)
	if not guiObj or not guiObj:IsA("GuiObject") then return true end
	local sz = guiObj.AbsoluteSize
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	if guiObj.Size.X.Scale >= 0.85 and guiObj.Size.Y.Scale >= 0.85 then
		return true
	end
	if sz.X >= vp.X * 0.82 and sz.Y >= vp.Y * 0.82 then
		return true
	end
	return false
end

function GameInv.FindNotificationCard(lbl)
	if not lbl or not lbl.Parent then return nil, nil end
	local chain = {}
	local cur = lbl
	while cur and not cur:IsA("ScreenGui") and not cur:IsA("PlayerGui") do
		table.insert(chain, cur)
		cur = cur.Parent
	end
	if #chain == 0 then return nil, nil end

	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local maxCardH = math.max(180, vp.Y * 0.30)

	-- Prefer the OUTERMOST ancestor whose parent is a list/grid notification holder
	local bestCard = nil
	for i = #chain, 1, -1 do
		local node = chain[i]
		local par = node.Parent
		if par and par:IsA("GuiObject") and node:IsA("GuiObject") then
			local parHasLayout = par:FindFirstChildOfClass("UIListLayout") ~= nil
				or par:FindFirstChildOfClass("UIGridLayout") ~= nil
			local parNameLow = par.Name:lower()
			local parLooksHolder = parNameLow:find("notif", 1, true) ~= nil
				or parNameLow:find("toast", 1, true) ~= nil
				or parNameLow:find("alert", 1, true) ~= nil
				or parNameLow:find("banner", 1, true) ~= nil
			local notTooTall = (node.AbsoluteSize.Y == 0 or node.AbsoluteSize.Y <= maxCardH)
				and node.Size.Y.Scale < 0.45
			if (parHasLayout or parLooksHolder) and notTooTall and not GameInv.IsFullScreenContainer(node) then
				bestCard = node
				break
			end
		end
	end

	-- Fallback: pick the outermost non-fullscreen GuiObject under ScreenGui
	if not bestCard then
		for i = #chain, 1, -1 do
			local node = chain[i]
			if node:IsA("GuiObject") and not GameInv.IsFullScreenContainer(node) then
				local notTooTall = (node.AbsoluteSize.Y == 0 or node.AbsoluteSize.Y <= maxCardH)
					and node.Size.Y.Scale < 0.45
				if notTooTall then
					bestCard = node
					break
				end
			end
		end
	end

	bestCard = bestCard or lbl
	return bestCard, bestCard.Parent
end

function GameInv.DestroyNotifCard(card)
	if not card or not card.Parent then return end
	if State.ScreenGui and card:IsDescendantOf(State.ScreenGui) then return end
	pcall(function()
		if card:IsA("GuiObject") then
			card.Visible = false
			card.Size = UDim2.new(0, 0, 0, 0)
			if card:IsA("CanvasGroup") then
				card.GroupTransparency = 1
			end
		end
	end)
	pcall(function() card:Destroy() end)
end

function GameInv.WatchNotifContainer(holder)
	if not holder or not holder:IsA("GuiObject") or GameInv.NotifContainers[holder] then return end
	if State.ScreenGui and holder:IsDescendantOf(State.ScreenGui) then return end
	GameInv.NotifContainers[holder] = true

	holder.ChildAdded:Connect(function(child)
		if os.clock() > GameInv.SuppressNotifsUntil then return end
		if not child:IsA("GuiObject") then return end
		-- Check immediately and on text changes inside this newly spawned notification card
		local function checkCard()
			if not child or not child.Parent then return end
			for _, d in ipairs(child:GetDescendants()) do
				if d:IsA("TextLabel") and GameInv.IsReceivedSkinNotifText(d.Text) then
					GameInv.DestroyNotifCard(child)
					return true
				end
			end
			if child:IsA("TextLabel") and GameInv.IsReceivedSkinNotifText(child.Text) then
				GameInv.DestroyNotifCard(child)
				return true
			end
			return false
		end
		if checkCard() then return end
		task.defer(checkCard)
		task.delay(0.06, checkCard)
	end)
end

function GameInv.HideNotifFromLabel(lbl)
	if not lbl or not lbl.Parent then return end
	if State.ScreenGui and lbl:IsDescendantOf(State.ScreenGui) then return end
	local card, holder = GameInv.FindNotificationCard(lbl)
	if holder and holder:IsA("GuiObject") then
		GameInv.WatchNotifContainer(holder)
	end
	if card then
		GameInv.DestroyNotifCard(card)
	end
end

function GameInv.CheckNotifInstance(inst)
	if os.clock() > GameInv.SuppressNotifsUntil then return end
	if not inst or not inst.Parent then return end
	if State.ScreenGui and inst:IsDescendantOf(State.ScreenGui) then return end
	if inst:IsA("TextLabel") then
		if GameInv.IsReceivedSkinNotifText(inst.Text) then
			GameInv.HideNotifFromLabel(inst)
		else
			local conn
			conn = inst:GetPropertyChangedSignal("Text"):Connect(function()
				if os.clock() > GameInv.SuppressNotifsUntil then
					if conn then conn:Disconnect() end
					return
				end
				if GameInv.IsReceivedSkinNotifText(inst.Text) then
					if conn then conn:Disconnect() end
					GameInv.HideNotifFromLabel(inst)
				end
			end)
			task.delay(12.0, function()
				if conn then pcall(function() conn:Disconnect() end) end
			end)
		end
	end
end

function GameInv.SweepSkinNotifs()
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	if not pgui then return end
	for _, d in ipairs(pgui:GetDescendants()) do
		if d:IsA("TextLabel") and GameInv.IsReceivedSkinNotifText(d.Text) then
			GameInv.HideNotifFromLabel(d)
		end
	end
end

function GameInv.StartNotifSuppression(duration)
	if State.Settings and State.Settings.SuppressNotifications == false then return end
	GameInv.SuppressNotifsUntil = math.max(GameInv.SuppressNotifsUntil, os.clock() + (duration or 12.0))
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	if not pgui then return end
	if not GameInv.NotifWatcherInstalled then
		GameInv.NotifWatcherInstalled = true
		pgui.DescendantAdded:Connect(function(d)
			if os.clock() <= GameInv.SuppressNotifsUntil then
				GameInv.CheckNotifInstance(d)
			end
		end)
	end
	task.defer(GameInv.SweepSkinNotifs)
	task.delay(0.08, GameInv.SweepSkinNotifs)
	task.delay(0.25, GameInv.SweepSkinNotifs)
	task.delay(0.65, GameInv.SweepSkinNotifs)
	task.delay(1.4, GameInv.SweepSkinNotifs)
end

function GameInv.BuildLookup()
	table.clear(GameInv.SkinByKey)
	table.clear(GameInv.SkinByCharAndId)
	table.clear(GameInv.SkinByCharAndName)
	table.clear(GameInv.AllRenderImages)
	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for _, entry in pairs(State.Index[catName] or {}) do
			if entry.Icon and entry.Icon ~= "" then
				local nIcon = normalizeAssetId(entry.Icon)
				if nIcon then GameInv.AllRenderImages[nIcon] = true end
			end
			for _, skin in ipairs(entry.Skins) do
				GameInv.SkinByKey[Fav.Key(skin)] = skin
				local c1 = tostring(skin.SourceCharName or ""):lower()
				local c2 = tostring(skin.CharName or ""):lower()
				local c3 = canonicalCharName(skin.CharName or skin.SourceCharName or "")
				local idLow = skin.IdLower or tostring(skin.Id or ""):lower()
				local nameLow = skin.NameLower or tostring(skin.Name or ""):lower()
				for _, ch in ipairs({ c1, c2, c3 }) do
					if ch ~= "" then
						GameInv.SkinByCharAndId[ch .. "/" .. idLow] = skin
						if nameLow ~= "" then
							GameInv.SkinByCharAndName[ch .. "/" .. nameLow] = skin
						end
					end
				end
				if skin.Image and skin.Image ~= "" then
					local nImg = normalizeAssetId(skin.Image)
					if nImg then GameInv.AllRenderImages[nImg] = true end
				end
			end
		end
	end
end

function GameInv.FindSkin(charName, skinIdOrName)
	if type(skinIdOrName) ~= "string" or skinIdOrName == "" then return nil end
	local low = skinIdOrName:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if low == "" or low == "default" or low == "none" then return nil end
	if type(charName) == "string" and charName ~= "" then
		local cLow = charName:lower()
		local cCan = canonicalCharName(charName)
		local hit = GameInv.SkinByCharAndId[cLow .. "/" .. low]
			or GameInv.SkinByCharAndId[cCan .. "/" .. low]
			or GameInv.SkinByCharAndName[cLow .. "/" .. low]
			or GameInv.SkinByCharAndName[cCan .. "/" .. low]
		if hit then return hit end
	end
	for _, skin in pairs(GameInv.SkinByKey) do
		if (skin.IdLower or tostring(skin.Id):lower()) == low then
			return skin
		end
	end
	for _, skin in pairs(GameInv.SkinByKey) do
		if (skin.NameLower or tostring(skin.Name):lower()) == low then
			return skin
		end
	end
	return nil
end

function GameInv.FindSkinFromArgs(args)
	local strings = {}
	local charHint = nil
	local directHit = nil

	local function isKnownChar(s)
		if type(s) ~= "string" or s == "" then return false end
		local sl = canonicalCharName(s)
		for _, catName in ipairs({ "Killers", "Survivors" }) do
			for chName in pairs(State.Index[catName] or {}) do
				if canonicalCharName(chName) == sl then
					return true
				end
			end
		end
		return false
	end

	local function scan(val, depth)
		if directHit or depth > 4 or val == nil then return end
		local t = type(val)
		if t == "string" then
			if isKnownChar(val) and not charHint then
				charHint = val
			end
			table.insert(strings, val)
		elseif typeof(val) == "Instance" then
			local parentName = val.Parent and val.Parent.Name or nil
			local hit = GameInv.FindSkin(parentName, val.Name)
			if hit then
				directHit = hit
				return
			end
			if isKnownChar(val.Name) and not charHint then
				charHint = val.Name
			elseif parentName and isKnownChar(parentName) and not charHint then
				charHint = parentName
			end
			table.insert(strings, val.Name)
		elseif t == "table" then
			for k, v in pairs(val) do
				local kl = tostring(k):lower()
				if type(v) == "string" and (kl == "character" or kl == "actor" or kl == "char" or kl == "killer" or kl == "survivor") then
					if isKnownChar(v) then charHint = v end
				end
				scan(v, depth + 1)
				if directHit then return end
			end
		end
	end

	scan(args, 1)
	if directHit then return directHit end

	if charHint then
		for _, s in ipairs(strings) do
			if s ~= charHint then
				local hit = GameInv.FindSkin(charHint, s)
				if hit then return hit end
			end
		end
	end
	for i = 1, #strings do
		for j = 1, #strings do
			if i ~= j then
				local hit = GameInv.FindSkin(strings[i], strings[j])
				if hit then return hit end
			end
		end
	end
	for _, s in ipairs(strings) do
		local hit = GameInv.FindSkin(nil, s)
		if hit then return hit end
	end
	return nil
end

function GameInv.IsInjectedSkin(skin)
	if not skin then return false end
	return GameInv.InjectedKeys[Fav.Key(skin)] == true
end

function GameInv.FindSkinsRoots(playerData)
	local roots = {}
	local seen = {}
	local function add(inst)
		if inst and not seen[inst] then
			seen[inst] = true
			table.insert(roots, inst)
		end
	end
	local candidates = {
		{ "Purchased", "Skins" },
		{ "Inventory", "Skins" },
		{ "Owned", "Skins" },
		{ "Skins" },
	}
	for _, path in ipairs(candidates) do
		local found = resolvePath(playerData, path)
		if found then add(found) end
	end
	return roots
end

function GameInv.FindFavoriteRoots(playerData)
	local roots = {}
	local seen = {}
	local function add(inst)
		if inst and not seen[inst] then
			seen[inst] = true
			table.insert(roots, inst)
		end
	end
	local candidates = {
		{ "Favorites", "Skins" },
		{ "Favorited", "Skins" },
		{ "FavoriteSkins" },
		{ "Favorites" },
	}
	for _, path in ipairs(candidates) do
		local found = resolvePath(playerData, path)
		if found then add(found) end
	end
	return roots
end

function GameInv.FindEquippedSkinsRoots(playerData)
	local roots = {}
	local seen = {}
	local function add(inst)
		if inst and not seen[inst] then
			seen[inst] = true
			table.insert(roots, inst)
		end
	end
	local candidates = {
		{ "Equipped", "Skins" },
		{ "EquippedSkins" },
		{ "Equipped" },
	}
	for _, path in ipairs(candidates) do
		local found = resolvePath(playerData, path)
		if found then add(found) end
	end
	return roots
end

function GameInv.DetectEntryClass(container)
	if not container then return "BoolValue" end
	for _, child in ipairs(container:GetChildren()) do
		if not child:GetAttribute("__SCInjected") then
			if child:IsA("BoolValue") or child:IsA("StringValue") or child:IsA("IntValue") or child:IsA("NumberValue") then
				return child.ClassName
			end
		end
	end
	for _, d in ipairs(container:GetDescendants()) do
		if not d:GetAttribute("__SCInjected") then
			if d:IsA("BoolValue") or d:IsA("StringValue") or d:IsA("IntValue") or d:IsA("NumberValue") then
				return d.ClassName
			end
		end
	end
	return "BoolValue"
end

function GameInv.ResolveCharFolder(root, skin, createIfMissing, preferSourceName)
	if not root then return nil end
	local parent = root
	local hasKillers = root:FindFirstChild("Killers")
	local hasSurvivors = root:FindFirstChild("Survivors")
	if (hasKillers and hasKillers:IsA("Folder")) or (hasSurvivors and hasSurvivors:IsA("Folder")) then
		local catFolder = root:FindFirstChild(skin.Category)
		if not catFolder and createIfMissing then
			catFolder = Instance.new("Folder")
			catFolder.Name = skin.Category
			catFolder:SetAttribute("__SCInjectedFolder", true)
			catFolder.Parent = root
		end
		if catFolder and catFolder:IsA("Folder") then
			parent = catFolder
		end
	end

	local targetName = preferSourceName and (skin.SourceCharName or skin.CharName) or (skin.CharName or skin.SourceCharName)
	local altName = preferSourceName and (skin.CharName or skin.SourceCharName) or (skin.SourceCharName or skin.CharName)
	local charFolder = parent:FindFirstChild(targetName) or (not preferSourceName and parent:FindFirstChild(altName))
	if not charFolder then
		local lowA = tostring(targetName):lower()
		local lowB = tostring(altName):lower()
		for _, c in ipairs(parent:GetChildren()) do
			local cl = c.Name:lower()
			if cl == lowA or (not preferSourceName and cl == lowB) then
				charFolder = c
				break
			end
		end
	end
	if not charFolder and createIfMissing then
		charFolder = Instance.new("Folder")
		charFolder.Name = targetName
		charFolder:SetAttribute("__SCInjectedFolder", true)
		charFolder.Parent = parent
	end
	return charFolder
end

function GameInv.FindOrCreateEquippedValue(root, skin, createIfMissing)
	if not root or not skin then return nil end
	local parent = root
	local catFolder = root:FindFirstChild(skin.Category)
	if catFolder and catFolder:IsA("Folder") then
		parent = catFolder
	end
	local names = { skin.CharName, skin.SourceCharName }
	for _, nm in ipairs(names) do
		if type(nm) == "string" and nm ~= "" then
			local found = parent:FindFirstChild(nm)
			if found and found:IsA("StringValue") then
				return found
			end
		end
	end
	local targetCan = canonicalCharName(skin.CharName or skin.SourceCharName or "")
	for _, c in ipairs(parent:GetChildren()) do
		if c:IsA("StringValue") and canonicalCharName(c.Name) == targetCan then
			return c
		end
	end
	if createIfMissing and (root.Name == "Skins" or root.Name == "EquippedSkins") then
		local sv = Instance.new("StringValue")
		sv.Name = skin.CharName or skin.SourceCharName
		sv:SetAttribute("__SCInjectedEquipVal", true)
		sv.Value = ""
		sv.Parent = parent
		return sv
	end
	return nil
end

function GameInv.ApplyExternalEquipState(charName, skinId)
	local val = type(skinId) == "string" and skinId or ""
	local low = val:lower():gsub("^%s+", ""):gsub("%s+$", "")
	local charCan = canonicalCharName(charName or "")

	if low == "" or low == "default" or low == "none" then
		local existing = nil
		for cName, eqSkin in pairs(State.EquippedByChar) do
			if canonicalCharName(cName) == charCan then
				existing = eqSkin
				break
			end
		end
		if existing and not GameInv.IsInjectedSkin(existing) then
			State.EquippedByChar[existing.CharName] = nil
			GameInv.DesiredEquipped[charCan] = ""
			Fav.SaveEquipped()
			UIHooks.UpdateActionButtons()
		end
		return
	end

	local foundSkin = GameInv.FindSkin(charName, val)
	if not foundSkin then return end
	if State.EquippedByChar[foundSkin.CharName] ~= foundSkin then
		State.EquippedByChar[foundSkin.CharName] = foundSkin
		GameInv.DesiredEquipped[charCan] = foundSkin.Id
		Fav.SaveEquipped()
		Cut.Prepare(foundSkin)
		UIHooks.UpdateActionButtons()
		UIHooks.SetStatus("Equipped: " .. foundSkin.Name)
		local char = LocalPlayer.Character
		if char and isInMatch(char) and isSameCharacter(char, foundSkin.CharName) then
			task.defer(function()
				pcall(applySkinToCharacter, char, foundSkin)
			end)
		end
	end
end

function GameInv.ImportEquippedFromPlayerData(playerData)
	if not playerData then return end
	local importedAny = false

	for _, root in ipairs(GameInv.FindEquippedSkinsRoots(playerData)) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("StringValue") then
				GameInv.WatchEquippedValue(desc, desc.Name)
				if desc.Value ~= "" then
					local foundSkin = GameInv.FindSkin(desc.Name, desc.Value)
					if foundSkin and not State.EquippedByChar[foundSkin.CharName] then
						State.EquippedByChar[foundSkin.CharName] = foundSkin
						GameInv.DesiredEquipped[canonicalCharName(foundSkin.CharName)] = foundSkin.Id
						importedAny = true
					end
				end
			end
		end
	end

	local eqFolder = playerData:FindFirstChild("Equipped")
	if eqFolder then
		for _, roleKey in ipairs({ "Killer", "Survivor" }) do
			local roleVal = eqFolder:FindFirstChild(roleKey)
			local roleSkinVal = eqFolder:FindFirstChild(roleKey .. "Skin")
			if roleVal and roleVal:IsA("StringValue") and roleSkinVal and roleSkinVal:IsA("StringValue") then
				if roleVal.Value ~= "" and roleSkinVal.Value ~= "" then
					local foundSkin = GameInv.FindSkin(roleVal.Value, roleSkinVal.Value)
					if foundSkin and not State.EquippedByChar[foundSkin.CharName] then
						State.EquippedByChar[foundSkin.CharName] = foundSkin
						GameInv.DesiredEquipped[canonicalCharName(foundSkin.CharName)] = foundSkin.Id
						importedAny = true
					end
				end
				if not roleSkinVal:GetAttribute("__SCRoleSkinWatched") then
					roleSkinVal:SetAttribute("__SCRoleSkinWatched", true)
					roleSkinVal:GetPropertyChangedSignal("Value"):Connect(function()
						if GameInv.SyncingEquip then return end
						if roleVal and roleVal.Parent and roleVal.Value ~= "" then
							GameInv.ApplyExternalEquipState(roleVal.Value, roleSkinVal.Value)
						end
						GameInv.ScheduleProfilePatch()
						GameInv.ScheduleInventoryBadgeRefresh()
					end)
				end
			end
		end
	end

	if importedAny then
		Fav.SaveEquipped()
		UIHooks.UpdateActionButtons()
	end
end

function GameInv.WatchEquippedValue(sv, charName)
	if not sv or not sv:IsA("StringValue") or sv:GetAttribute("__SCEqWatched") then return end
	sv:SetAttribute("__SCEqWatched", true)
	local charCan = canonicalCharName(charName or sv.Name)
	sv:GetPropertyChangedSignal("Value"):Connect(function()
		if GameInv.SyncingEquip then return end
		local desired = GameInv.DesiredEquipped[charCan]
		if type(desired) == "string" and desired ~= "" and sv.Value ~= desired then
			local desiredSkin = GameInv.FindSkin(charName or sv.Name, desired)
			if desiredSkin and GameInv.IsInjectedSkin(desiredSkin) then
				local curSkin = GameInv.FindSkin(charName or sv.Name, sv.Value)
				if not curSkin or sv.Value == "" then
					GameInv.SyncingEquip = true
					pcall(function() sv.Value = desired end)
					GameInv.SyncingEquip = false
					return
				end
			end
		end
		GameInv.ApplyExternalEquipState(charName or sv.Name, sv.Value)
		GameInv.ScheduleProfilePatch()
		GameInv.ScheduleInventoryBadgeRefresh()
	end)
end

function GameInv.SyncEquippedToPlayerData(skin, isUnequip)
	if not skin then return end
	local charCan = canonicalCharName(skin.CharName or skin.SourceCharName or "")
	GameInv.DesiredEquipped[charCan] = isUnequip and "" or skin.Id

	local playerData = LocalPlayer:FindFirstChild("PlayerData")
	if not playerData then return end

	GameInv.SyncingEquip = true
	pcall(function()
		for _, root in ipairs(GameInv.FindEquippedSkinsRoots(playerData)) do
			local sv = GameInv.FindOrCreateEquippedValue(root, skin, not isUnequip)
			if sv then
				GameInv.WatchEquippedValue(sv, skin.CharName)
				sv.Value = isUnequip and "" or skin.Id
			end
		end
		local eqFolder = playerData:FindFirstChild("Equipped")
		if eqFolder then
			local roleKey = (skin.Category == "Killers") and "Killer" or "Survivor"
			local roleVal = eqFolder:FindFirstChild(roleKey)
			local roleSkinVal = eqFolder:FindFirstChild(roleKey .. "Skin")
			if roleVal and roleVal:IsA("StringValue") and roleSkinVal and roleSkinVal:IsA("StringValue") then
				if canonicalCharName(roleVal.Value) == charCan then
					roleSkinVal.Value = isUnequip and "" or skin.Id
				end
			end
		end
	end)
	GameInv.SyncingEquip = false
end

local scheduleSurvivorHudRefresh = function() end

function GameInv.OnSkinEquipped(skin)
	if not skin then return end
	GameInv.SyncEquippedToPlayerData(skin, false)
	GameInv.ScheduleProfilePatch()
	GameInv.ScheduleInventoryBadgeRefresh()
	pcall(scheduleSurvivorHudRefresh)
end

function GameInv.OnSkinReset(skin)
	if not skin then return end
	GameInv.LastClickedCardByChar[skin.CharName] = nil
	GameInv.SyncEquippedToPlayerData(skin, true)
	GameInv.ScheduleProfilePatch()
	GameInv.ScheduleInventoryBadgeRefresh()
	pcall(scheduleSurvivorHudRefresh)
end

function GameInv.HandleNativeEquipClick(skin, forceUnequip, clickedCard)
	if not skin then return end
	if clickedCard then
		GameInv.LastClickedCardByChar[skin.CharName] = clickedCard
	end
	local key = Fav.Key(skin)
	local now = os.clock()
	if GameInv.LastEquipAction[key] and (now - GameInv.LastEquipAction[key]) < 0.35 then
		GameInv.ScheduleInventoryBadgeRefresh()
		return
	end
	GameInv.LastEquipAction[key] = now

	local isCurrentlyEquipped = (State.EquippedByChar[skin.CharName] == skin)
	if forceUnequip or isCurrentlyEquipped then
		pcall(resetSkinData, skin)
		UIHooks.SetStatus("Unequipped: " .. skin.Name)
	else
		local msg = equipSkinData(skin)
		if msg and msg ~= "" then
			UIHooks.SetStatus(msg)
		end
	end
end

function GameInv.ApplyFavoriteToEntry(entry, isFav)
	if not entry or not entry.Parent then return end
	pcall(function()
		entry:SetAttribute("Favorited", isFav and true or false)
		entry:SetAttribute("Favorite", isFav and true or false)
	end)
	local favChild = entry:FindFirstChild("Favorited") or entry:FindFirstChild("Favorite")
	if favChild and favChild:IsA("BoolValue") then
		favChild.Value = isFav and true or false
	end
end

function GameInv.SyncFavorite(skin, isFav)
	if not skin or GameInv.SyncingFav then return end
	local playerData = LocalPlayer:FindFirstChild("PlayerData")
	if not playerData then return end

	GameInv.SyncingFav = true
	pcall(function()
		for _, root in ipairs(GameInv.FindSkinsRoots(playerData)) do
			local charFolder = GameInv.ResolveCharFolder(root, skin, false)
			if charFolder then
				local entry = charFolder:FindFirstChild(skin.Id)
				if entry then
					GameInv.ApplyFavoriteToEntry(entry, isFav)
				end
			end
		end

		for _, favRoot in ipairs(GameInv.FindFavoriteRoots(playerData)) do
			local charFolder = GameInv.ResolveCharFolder(favRoot, skin, isFav)
			if charFolder then
				local existing = charFolder:FindFirstChild(skin.Id)
				if isFav then
					if not existing then
						local cls = GameInv.DetectEntryClass(charFolder)
						local v = Instance.new(cls)
						v.Name = skin.Id
						v:SetAttribute("__SCInjected", true)
						if v:IsA("BoolValue") then
							v.Value = true
						elseif v:IsA("StringValue") then
							v.Value = skin.Id
						elseif v:IsA("IntValue") or v:IsA("NumberValue") then
							v.Value = 1
						end
						v.Parent = charFolder
					end
				elseif existing and existing:GetAttribute("__SCInjected") then
					existing:Destroy()
				end
			end
		end
	end)
	GameInv.SyncingFav = false
end

function GameInv.HandleExternalFavorite(skin, newState)
	if not skin or GameInv.SyncingFav then return end
	local key = Fav.Key(skin)
	local cur = State.Favorites[key] == true
	local target = (newState ~= nil) and (newState == true) or (not cur)
	if target ~= cur then
		if target then
			State.Favorites[key] = true
		else
			State.Favorites[key] = nil
		end
		Fav.Save()
		Fav.Rebuild()
		UIHooks.UpdateFavTab()
		UIHooks.UpdateFavButton()
		local ref = Fav.CardRefs[skin]
		if ref and ref.Card and ref.Card.Parent then
			ref.Star.Text = target and "★" or "☆"
			ref.Star.TextColor3 = target and THEME.Gold or THEME.TextMuted
			ref.Card.LayoutOrder = target and (ref.Index - 100000) or ref.Index
		end
	end
	GameInv.SyncFavorite(skin, target)
end

function GameInv.WatchEntryAttributes(entry, skin)
	if not entry or entry:GetAttribute("__SCFavWatched") then return end
	entry:SetAttribute("__SCFavWatched", true)
	entry.AttributeChanged:Connect(function(attrName)
		if GameInv.SyncingFav then return end
		if attrName == "Favorited" or attrName == "Favorite" then
			local val = entry:GetAttribute(attrName)
			if type(val) == "boolean" then
				GameInv.HandleExternalFavorite(skin, val)
			end
		end
	end)
end

function GameInv.UnhideSkinConfig(skin)
	local cfg = skin and skin.Config
	if type(cfg) ~= "table" then return end
	if type(table.isfrozen) == "function" and table.isfrozen(cfg) then return end
	pcall(function()
		if cfg.Hidden == true then cfg.Hidden = false end
		if cfg.HideInInventory == true then cfg.HideInInventory = false end
		if cfg.NotInInventory == true then cfg.NotInInventory = false end
		if cfg.HideFromInventory == true then cfg.HideFromInventory = false end
		if cfg.Unlisted == true then cfg.Unlisted = false end
		if cfg.Disabled == true then cfg.Disabled = false end
	end)
end

function GameInv.EnsureSkinEntryInFolder(charFolder, skin, fallbackClass)
	if not charFolder or not charFolder.Parent or not skin then return false end
	local existing = charFolder:FindFirstChild(skin.Id)
	if not existing then
		local cls = GameInv.DetectEntryClass(charFolder)
		if cls == "BoolValue" and fallbackClass and fallbackClass ~= "BoolValue" then
			cls = fallbackClass
		end
		local item = Instance.new(cls)
		item.Name = skin.Id
		item:SetAttribute("__SCInjected", true)
		if item:IsA("BoolValue") then
			item.Value = true
		elseif item:IsA("StringValue") then
			item.Value = skin.Id
		elseif item:IsA("IntValue") or item:IsA("NumberValue") then
			item.Value = 1
		end
		GameInv.ApplyFavoriteToEntry(item, Fav.Is(skin))
		item.Parent = charFolder
		GameInv.Injected[item] = skin
		GameInv.InjectedKeys[Fav.Key(skin)] = true
		GameInv.WatchEntryAttributes(item, skin)
		return true
	else
		local unlockedExisting = false
		pcall(function()
			if existing:IsA("BoolValue") and existing.Value ~= true then
				existing.Value = true
				unlockedExisting = true
			elseif (existing:IsA("IntValue") or existing:IsA("NumberValue")) and existing.Value <= 0 then
				existing.Value = 1
				unlockedExisting = true
			elseif existing:IsA("StringValue") and existing.Value == "" then
				existing.Value = skin.Id
				unlockedExisting = true
			end
		end)
		if unlockedExisting then
			existing:SetAttribute("__SCInjected", true)
		end
		if existing:GetAttribute("__SCInjected") then
			GameInv.Injected[existing] = skin
			GameInv.InjectedKeys[Fav.Key(skin)] = true
		end
		if Fav.Is(skin) then
			GameInv.ApplyFavoriteToEntry(existing, true)
		end
		GameInv.WatchEntryAttributes(existing, skin)
		return unlockedExisting
	end
end

function GameInv.MirrorJasonSkinsToSlasher()
	local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
	local killersFolder = skinsRoot and skinsRoot:FindFirstChild(CONFIG.KillersFolder)
	if not killersFolder then return 0 end

	local jasonFolder = killersFolder:FindFirstChild("Jason")
	local slasherFolder = killersFolder:FindFirstChild("Slasher")
	if not jasonFolder or not slasherFolder then return 0 end

	local mirrored = 0
	for _, skinFolder in ipairs(jasonFolder:GetChildren()) do
		if not slasherFolder:FindFirstChild(skinFolder.Name) then
			local okClone, cloned = pcall(function() return skinFolder:Clone() end)
			if okClone and cloned then
				cloned:SetAttribute("__SCMirroredJason", true)
				cloned.Parent = slasherFolder
				mirrored += 1
			end
		end
	end
	return mirrored
end

function GameInv.InjectIntoRoot(root)
	if not root or not root.Parent then return 0 end
	GameInv.StartNotifSuppression(12.0)
	local entryClass = GameInv.DetectEntryClass(root)
	local injectedCount = 0

	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for _, charEntry in pairs(State.Index[catName] or {}) do
			for _, skin in ipairs(charEntry.Skins) do
				if not skin.__SkipInventoryInjection and isCCNoliInventoryTarget(skin) then
					GameInv.UnhideSkinConfig(skin)
					local charFolder = GameInv.ResolveCharFolder(root, skin, true, false)
					if charFolder and GameInv.EnsureSkinEntryInFolder(charFolder, skin, entryClass) then
						injectedCount += 1
					end
				end
			end
		end
	end
	return injectedCount
end

function GameInv.HookNetwork()
	if GameInv.HookedNetwork or not NetworkMod then
		return
	end
	GameInv.HookedNetwork = true

	local function wrapMethod(methodName)
		local origFn = NetworkMod[methodName]
		if type(origFn) ~= "function" then return end
		NetworkMod[methodName] = function(self, eventName, connType, ...)
			local args = { ... }
			local evName = type(eventName) == "string" and eventName or ""
			local evLow = evName:lower()

			if evLow:find("favorite", 1, true) then
				local skin = GameInv.FindSkinFromArgs(args)
				local explicitState = nil
				for _, a in ipairs(args) do
					if type(a) == "boolean" then explicitState = a end
				end
				if skin then
					task.defer(function()
						GameInv.HandleExternalFavorite(skin, explicitState)
					end)
					if GameInv.IsInjectedSkin(skin) and (connType == "REMOTE_FUNCTION" or methodName:lower():find("invoke", 1, true)) then
						return true
					end
				end
			elseif evLow:find("equip", 1, true) or evLow:find("skin", 1, true) then
				local skin = GameInv.FindSkinFromArgs(args)
				if skin then
					local forceUnequip = evLow:find("unequip", 1, true) ~= nil
					task.defer(function()
						GameInv.HandleNativeEquipClick(skin, forceUnequip, nil)
					end)
					if GameInv.IsInjectedSkin(skin) and (connType == "REMOTE_FUNCTION" or methodName:lower():find("invoke", 1, true)) then
						return true
					end
				end
			end
			return origFn(self, eventName, connType, ...)
		end
	end

	wrapMethod("FireServerConnection")
	wrapMethod("InvokeServerConnection")
end

-- === Profile Panel Render & Skin Name Sync ===
function GameInv.GetEquippedSkinForCategory(category, charHint)
	local targetChar = charHint
	if (not targetChar or targetChar == "") then
		local pd = LocalPlayer:FindFirstChild("PlayerData")
		local eq = pd and pd:FindFirstChild("Equipped")
		local roleKey = (category == "Killers") and "Killer" or "Survivor"
		local rv = eq and eq:FindFirstChild(roleKey)
		if rv and rv:IsA("StringValue") and rv.Value ~= "" then
			targetChar = rv.Value
		end
	end
	if type(targetChar) == "string" and targetChar ~= "" then
		local targetCan = canonicalCharName(targetChar)
		local targetClean = targetChar:lower():gsub("[%s_%-]", "")
		for chName, skin in pairs(State.EquippedByChar) do
			if skin and skin.Category == category then
				local cCan = canonicalCharName(chName)
				local cClean = chName:lower():gsub("[%s_%-]", "")
				if cCan == targetCan or cClean == targetClean then
					return skin
				end
			end
		end
	end
	return nil
end

function GameInv.IsLocalProfilePanel(panel)
	if not panel or not panel:IsA("GuiObject") or not panel.Visible then return false end
	if State.ScreenGui and panel:IsDescendantOf(State.ScreenGui) then return false end

	local userLow = LocalPlayer.Name:lower()
	local dispLow = LocalPlayer.DisplayName:lower()
	local hasMe = false
	local hasKiller = false
	local hasSurvivor = false

	for _, d in ipairs(panel:GetDescendants()) do
		if d:IsA("TextLabel") then
			local txt = tostring(d.Text or ""):lower():gsub("<[^>]+>", ""):gsub("^%s+", ""):gsub("%s+$", "")
			if txt == userLow or txt == ("@" .. userLow) or txt == ("(@" .. userLow .. ")") or txt == dispLow then
				hasMe = true
			elseif txt == "killer" then
				hasKiller = true
			elseif txt == "survivor" then
				hasSurvivor = true
			end
			if hasMe and hasKiller and hasSurvivor then
				return true
			end
		end
	end
	return false
end

function GameInv.PatchSingleProfilePanel(panel)
	if not GameInv.IsLocalProfilePanel(panel) then return end

	local panelCenterX = panel.AbsolutePosition.X + (panel.AbsoluteSize.X * 0.5)
	local panelCenterY = panel.AbsolutePosition.Y + (panel.AbsoluteSize.Y * 0.65)
	local userTagLow = "(@" .. LocalPlayer.Name:lower() .. ")"

	local function sideOf(guiObj)
		local cur = guiObj
		while cur and cur ~= panel do
			local nl = cur.Name:lower()
			if nl:find("killer", 1, true) and not nl:find("survivor", 1, true) then
				return "Killers"
			elseif nl:find("survivor", 1, true) and not nl:find("killer", 1, true) then
				return "Survivors"
			end
			cur = cur.Parent
		end
		local midX = guiObj.AbsolutePosition.X + (guiObj.AbsoluteSize.X * 0.5)
		return (midX < panelCenterX) and "Killers" or "Survivors"
	end

	local function isAboveShowcase(guiObj)
		local cur = guiObj
		while cur and cur ~= panel do
			local nl = cur.Name:lower()
			if nl:find("showcase", 1, true) or nl:find("achieve", 1, true) or nl:find("badge", 1, true) then
				return false
			end
			cur = cur.Parent
		end
		return guiObj.AbsolutePosition.Y < panelCenterY
	end

	local killerCharHint, survivorCharHint = nil, nil
	local skinTextLabels = { Killers = {}, Survivors = {} }
	local renderImages = { Killers = {}, Survivors = {} }

	local knownCharNames = { Killers = {}, Survivors = {} }
	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for chName in pairs(State.Index[catName] or {}) do
			knownCharNames[catName][chName:lower()] = chName
			knownCharNames[catName][chName:lower():gsub("[%s_%-]", "")] = chName
		end
	end

	for _, d in ipairs(panel:GetDescendants()) do
		if d:IsA("TextLabel") and isAboveShowcase(d) then
			local raw = tostring(d.Text or "")
			local clean = raw:gsub("<[^>]+>", ""):gsub("^%s+", ""):gsub("%s+$", "")
			local low = clean:lower()
			local side = sideOf(d)

			if clean:sub(1, 1) == "(" and clean:sub(-1) == ")" and low ~= userTagLow and not low:find("@", 1, true) then
				table.insert(skinTextLabels[side], d)
			else
				local noSpace = low:gsub("[%s_%-]", "")
				if side == "Killers" and knownCharNames.Killers[noSpace] then
					killerCharHint = knownCharNames.Killers[noSpace]
				elseif side == "Survivors" and knownCharNames.Survivors[noSpace] then
					survivorCharHint = knownCharNames.Survivors[noSpace]
				end
			end
		elseif d:IsA("ImageLabel") and isAboveShowcase(d) then
			local sz = d.AbsoluteSize
			local imgStr = tostring(d.Image or "")
			local nl = d.Name:lower()
			if sz.X >= 60 and sz.Y >= 60 and not imgStr:lower():find("rbxthumb", 1, true) and not nl:find("avatar", 1, true) and not nl:find("headshot", 1, true) then
				local normImg = normalizeAssetId(imgStr)
				local isKnownRender = (normImg and GameInv.AllRenderImages[normImg] == true)
				local isNamedRender = nl:find("render", 1, true) or nl:find("portrait", 1, true) or nl:find("killer", 1, true) or nl:find("survivor", 1, true) or nl:find("character", 1, true) or nl:find("skin", 1, true)
				local isDecor = nl:find("gradient", 1, true) or nl:find("vignette", 1, true) or nl:find("shadow", 1, true) or nl:find("border", 1, true) or nl:find("frame", 1, true) or nl:find("banner", 1, true) or nl:find("bg", 1, true) or nl:find("background", 1, true)
				if isKnownRender or (isNamedRender and not isDecor) then
					local side = sideOf(d)
					table.insert(renderImages[side], { Inst = d, Known = isKnownRender, Area = sz.X * sz.Y })
				end
			end
		end
	end

	local function applySide(category, charHint)
		local skin = GameInv.GetEquippedSkinForCategory(category, charHint)

		local imgs = renderImages[category]
		table.sort(imgs, function(a, b)
			if a.Known ~= b.Known then return a.Known end
			return a.Area > b.Area
		end)
		if #imgs > 0 then
			local targetImg = imgs[1].Inst
			if skin and skin.Image and skin.Image ~= "" then
				if targetImg:GetAttribute("__SCOrigImg") == nil then
					targetImg:SetAttribute("__SCOrigImg", targetImg.Image)
				end
				if targetImg.Image ~= skin.Image then
					targetImg.Image = skin.Image
				end
			else
				local orig = targetImg:GetAttribute("__SCOrigImg")
				if type(orig) == "string" then
					targetImg.Image = orig
					targetImg:SetAttribute("__SCOrigImg", nil)
				end
			end
		end

		for _, lbl in ipairs(skinTextLabels[category]) do
			if skin and skin.Name and skin.Name ~= "" then
				if lbl:GetAttribute("__SCOrigTxt") == nil then
					lbl:SetAttribute("__SCOrigTxt", lbl.Text)
				end
				local targetTxt = "(" .. skin.Name .. ")"
				if lbl.Text ~= targetTxt then
					lbl.Text = targetTxt
				end
			else
				local orig = lbl:GetAttribute("__SCOrigTxt")
				if type(orig) == "string" then
					lbl.Text = orig
					lbl:SetAttribute("__SCOrigTxt", nil)
				end
			end
		end
	end

	applySide("Killers", killerCharHint)
	applySide("Survivors", survivorCharHint)
end

function GameInv.PatchProfileUI()
	local pgui = LocalPlayer:FindFirstChild("PlayerGui")
	if not pgui then return end
	local patchedPanels = {}
	for _, gui in ipairs(pgui:GetChildren()) do
		if gui ~= State.ScreenGui and gui:IsA("ScreenGui") and gui.Enabled then
			local list = gui:GetDescendants()
			for i = 1, #list do
				local desc = list[i]
				if desc:IsA("Frame") or desc:IsA("CanvasGroup") or desc:IsA("ImageLabel") then
					local nl = desc.Name:lower()
					local panel = nil
					if nl:find("profile", 1, true) then
						panel = desc
					elseif nl == "showcase" or nl:find("showcase", 1, true) then
						local p = desc.Parent
						panel = (p and (p:IsA("Frame") or p:IsA("CanvasGroup") or p:IsA("ImageLabel"))) and p or desc
					end
					if panel and not patchedPanels[panel] then
						patchedPanels[panel] = true
						if not GameInv.WatchedProfiles[panel] then
							GameInv.WatchedProfiles[panel] = true
							panel:GetPropertyChangedSignal("Visible"):Connect(function()
								if panel.Visible then
									GameInv.ScheduleProfilePatch()
								end
							end)
						end
						if panel.Visible then
							pcall(GameInv.PatchSingleProfilePanel, panel)
						end
					end
				end
				if i % 600 == 0 then
					task.wait()
				end
			end
		end
	end
end

function GameInv.ScheduleProfilePatch()
	GameInv.ProfilePatchSeq += 1
	local seq = GameInv.ProfilePatchSeq
	task.delay(0.18, function()
		if GameInv.ProfilePatchSeq == seq then
			pcall(GameInv.PatchProfileUI)
		end
	end)
	task.delay(0.65, function()
		if GameInv.ProfilePatchSeq == seq then
			pcall(GameInv.PatchProfileUI)
		end
	end)
end

-- === Native Inventory UI Click Hook & Exclusive "EQUIPPED" Badge ===
function GameInv.GetInventoryCharContext(guiObj)
	local cur = guiObj
	for _ = 1, 8 do
		if not cur or cur:IsA("ScreenGui") then break end
		for _, child in ipairs(cur:GetChildren()) do
			if child:IsA("TextLabel") then
				local txt = tostring(child.Text or ""):gsub("<[^>]+>", "")
				local ch = txt:match("^%s*(.-)%s+[Ss]kins%s*$")
				if ch and ch ~= "" then
					return ch
				end
			end
		end
		cur = cur.Parent
	end
	return nil
end

function GameInv.GetCardRoot(btn)
	if not btn or not btn.Parent then return btn end
	local cur = btn
	for _ = 1, 4 do
		local par = cur.Parent
		if not par or par:IsA("ScreenGui") then break end
		if par:IsA("ScrollingFrame") or par:FindFirstChildOfClass("UIGridLayout") or par:FindFirstChildOfClass("UIListLayout") then
			return cur
		end
		cur = par
	end
	return btn
end

function GameInv.ResolveSkinForButton(btn)
	if not btn or not btn.Parent then return nil, nil end
	local charHint = GameInv.GetInventoryCharContext(btn)
	local card = GameInv.GetCardRoot(btn)
	local skin = GameInv.FindSkin(charHint, card.Name) or GameInv.FindSkin(charHint, btn.Name)
	if not skin and btn.Parent and btn.Parent ~= card then
		skin = GameInv.FindSkin(charHint, btn.Parent.Name)
	end
	if not skin then
		for _, d in ipairs(card:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text and d.Text ~= "" and d.Name ~= "__SCEquippedBadge" then
				local clean = d.Text:gsub("<[^>]+>", "")
				if clean:lower() ~= "equipped" then
					skin = GameInv.FindSkin(charHint, clean)
					if skin then break end
				end
			end
		end
	end
	return skin, card
end

function GameInv.FindNativeEquippedIndicators(card)
	local list = {}
	if not card or not card.Parent then return list end
	for _, d in ipairs(card:GetDescendants()) do
		if d:IsA("GuiObject") and d.Name ~= "__SCEquippedBadge" then
			local nl = d.Name:lower()
			local isEqName = (nl == "equipped" or nl == "equippedlabel" or nl == "equippedtag" or nl == "equippedbadge" or nl:find("equipped", 1, true) ~= nil)
			local isEqText = false
			if d:IsA("TextLabel") then
				local clean = tostring(d.Text or ""):gsub("<[^>]+>", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
				if clean == "equipped" then
					isEqText = true
				end
			end
			if isEqName or isEqText then
				table.insert(list, d)
			end
		end
	end
	return list
end

function GameInv.WatchEquippedIndicator(ind, card, charName)
	if not ind or GameInv.WatchedEqIndicators[ind] then return end
	GameInv.WatchedEqIndicators[ind] = true
	ind:GetPropertyChangedSignal("Visible"):Connect(function()
		if not ind.Visible then return end
		local eqSkin = State.EquippedByChar[charName]
		if not eqSkin then return end
		local info = GameInv.InvCards[card]
		local isWinner = (GameInv.LastClickedCardByChar[charName] == card)
			or (not GameInv.LastClickedCardByChar[charName] and info and info.Skin == eqSkin)
		if not isWinner then
			ind.Visible = false
		end
	end)
end

function GameInv.SetCardEquippedVisual(card, isEquipped, hasCustomForChar, charName)
	if not card or not card.Parent then return end
	local nativeList = GameInv.FindNativeEquippedIndicators(card)
	local customBadge = card:FindFirstChild("__SCEquippedBadge")

	if charName then
		for _, ind in ipairs(nativeList) do
			GameInv.WatchEquippedIndicator(ind, card, charName)
		end
	end

	if not hasCustomForChar then
		if customBadge then customBadge.Visible = false end
		return
	end

	if isEquipped then
		if #nativeList > 0 then
			for _, ind in ipairs(nativeList) do
				ind.Visible = true
				if ind.Parent and ind.Parent ~= card and ind.Parent:IsA("GuiObject") and ind.Parent.Name:lower():find("equip", 1, true) then
					ind.Parent.Visible = true
				end
			end
			if customBadge then customBadge.Visible = false end
		else
			if not customBadge then
				customBadge = Instance.new("TextLabel")
				customBadge.Name = "__SCEquippedBadge"
				customBadge.AnchorPoint = Vector2.new(0.5, 0)
				customBadge.Position = UDim2.new(0.5, 0, 0, 4)
				customBadge.Size = UDim2.new(0.92, 0, 0, 20)
				customBadge.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
				customBadge.BackgroundTransparency = 0.25
				customBadge.BorderSizePixel = 0
				customBadge.Font = Enum.Font.GothamMedium
				customBadge.Text = "EQUIPPED"
				customBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
				customBadge.TextScaled = true
				customBadge.ZIndex = 25
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 4)
				corner.Parent = customBadge
				local stroke = Instance.new("UIStroke")
				stroke.Color = Color3.fromRGB(255, 255, 255)
				stroke.Thickness = 1
				stroke.Transparency = 0.35
				stroke.Parent = customBadge
				customBadge.Parent = card
			end
			customBadge.Visible = true
		end
	else
		for _, ind in ipairs(nativeList) do
			ind.Visible = false
		end
		if customBadge then
			customBadge.Visible = false
		end
	end
end

function GameInv.RefreshInventoryBadges()
	local processedContainers = {}
	for card, info in pairs(GameInv.InvCards) do
		if not card or not card.Parent then
			GameInv.InvCards[card] = nil
		else
			local skin = info.Skin
			if skin then
				local charName = skin.CharName
				local eqSkin = State.EquippedByChar[charName]
				local hasCustom = (eqSkin ~= nil)
				local clickedCard = GameInv.LastClickedCardByChar[charName]
				local isThisEquipped = hasCustom and ((clickedCard and card == clickedCard and eqSkin == skin) or (not clickedCard and eqSkin == skin))
				pcall(GameInv.SetCardEquippedVisual, card, isThisEquipped, hasCustom, charName)

				-- Also force-clear any unregistered sibling cards in the same inventory grid/list
				local par = card.Parent
				if hasCustom and par and not processedContainers[par] then
					processedContainers[par] = true
					for _, sib in ipairs(par:GetChildren()) do
						if sib:IsA("GuiObject") and sib ~= card and not GameInv.InvCards[sib] then
							pcall(GameInv.SetCardEquippedVisual, sib, false, true, charName)
						end
					end
				end
			end
		end
	end
end

function GameInv.ScheduleInventoryBadgeRefresh()
	GameInv.BadgePatchSeq += 1
	local seq = GameInv.BadgePatchSeq
	task.delay(0.12, function()
		if GameInv.BadgePatchSeq == seq then pcall(GameInv.RefreshInventoryBadges) end
	end)
	task.delay(0.45, function()
		if GameInv.BadgePatchSeq == seq then pcall(GameInv.RefreshInventoryBadges) end
	end)
end

GameInv.PendingInvButtons = {}
GameInv.InvBatchRunning = false

function GameInv.FlushPendingInvButtons()
	if GameInv.InvBatchRunning then return end
	GameInv.InvBatchRunning = true
	task.spawn(function()
		task.wait(0.08)
		local processed = 0
		while #GameInv.PendingInvButtons > 0 do
			local btn = table.remove(GameInv.PendingInvButtons, 1)
			if btn and btn.Parent then
				local okRes, skin, card = pcall(GameInv.ResolveSkinForButton, btn)
				if okRes and skin and card then
					GameInv.InvCards[card] = { Skin = skin, Btn = btn }
					local eqSkin = State.EquippedByChar[skin.CharName]
					local hasCustom = (eqSkin ~= nil)
					local clickedCard = GameInv.LastClickedCardByChar[skin.CharName]
					local isThis = hasCustom and ((clickedCard and card == clickedCard and eqSkin == skin) or (not clickedCard and eqSkin == skin))
					pcall(GameInv.SetCardEquippedVisual, card, isThis, hasCustom, skin.CharName)
				end
			end
			processed += 1
			if processed % 25 == 0 then
				task.wait()
			end
		end
		GameInv.InvBatchRunning = false
	end)
end

function GameInv.TryBindInventoryButton(btn)
	if not btn or not btn:IsA("GuiButton") or GameInv.WatchedInvButtons[btn] then return end
	if State.ScreenGui and btn:IsDescendantOf(State.ScreenGui) then return end
	local nl = btn.Name:lower()
	if nl:find("fav", 1, true) or nl:find("star", 1, true) or nl:find("close", 1, true) or nl:find("info", 1, true) then
		return
	end
	local inInv = false
	local cur = btn.Parent
	for _ = 1, 10 do
		if not cur then break end
		local cl = cur.Name:lower()
		if cl:find("skin", 1, true) or cl:find("invent", 1, true) then
			inInv = true
			break
		end
		cur = cur.Parent
	end
	if not inInv then return end

	GameInv.WatchedInvButtons[btn] = true
	table.insert(GameInv.PendingInvButtons, btn)
	GameInv.FlushPendingInvButtons()

	btn.Activated:Connect(function()
		local skin, card = GameInv.ResolveSkinForButton(btn)
		if skin and card then
			GameInv.InvCards[card] = { Skin = skin, Btn = btn }
			GameInv.LastClickedCardByChar[skin.CharName] = card
			GameInv.HandleNativeEquipClick(skin, false, card)
		end
	end)
end

function GameInv.Install()
	if GameInv.Installed then return end
	GameInv.Installed = true
	-- Disabled: only Content Creator Noli should be touched by this build.
	-- pcall(GameInv.MirrorJasonSkinsToSlasher)
	GameInv.BuildLookup()
	GameInv.HookNetwork()
	GameInv.StartNotifSuppression(12.0)

	local function populatePlayerData(playerData)
		if not playerData then return end
		GameInv.StartNotifSuppression(12.0)
		for _, root in ipairs(GameInv.FindSkinsRoots(playerData)) do
			GameInv.InjectIntoRoot(root)
		end
		task.delay(2.0, function()
			if playerData and playerData.Parent then
				for _, root in ipairs(GameInv.FindSkinsRoots(playerData)) do
					GameInv.InjectIntoRoot(root)
				end
			end
		end)
		for _, favRoot in ipairs(GameInv.FindFavoriteRoots(playerData)) do
			for _, skin in pairs(GameInv.SkinByKey) do
				if Fav.Is(skin) and isCCNoliInventoryTarget(skin) then
					GameInv.SyncFavorite(skin, true)
				end
			end
			if not favRoot:GetAttribute("__SCFavRootWatched") then
				favRoot:SetAttribute("__SCFavRootWatched", true)
				favRoot.DescendantAdded:Connect(function(d)
					if GameInv.SyncingFav or d:GetAttribute("__SCInjected") then return end
					local skin = GameInv.FindSkin(d.Parent and d.Parent.Name, d.Name)
					if skin then GameInv.HandleExternalFavorite(skin, true) end
				end)
				favRoot.DescendantRemoving:Connect(function(d)
					if GameInv.SyncingFav or d:GetAttribute("__SCInjected") then return end
					local skin = GameInv.FindSkin(d.Parent and d.Parent.Name, d.Name)
					if skin then GameInv.HandleExternalFavorite(skin, false) end
				end)
			end
		end

		GameInv.ImportEquippedFromPlayerData(playerData)
		for _, skin in pairs(State.EquippedByChar) do
			if skin then
				GameInv.SyncEquippedToPlayerData(skin, false)
			end
		end
		local eqFolder = playerData:FindFirstChild("Equipped")
		if eqFolder and not eqFolder:GetAttribute("__SCEqFolderWatched") then
			eqFolder:SetAttribute("__SCEqFolderWatched", true)
			for _, roleKey in ipairs({ "Killer", "Survivor" }) do
				local rv = eqFolder:FindFirstChild(roleKey)
				if rv and rv:IsA("StringValue") then
					rv:GetPropertyChangedSignal("Value"):Connect(function()
						GameInv.ScheduleProfilePatch()
					end)
				end
			end
		end
		GameInv.ScheduleProfilePatch()
		GameInv.ScheduleInventoryBadgeRefresh()
	end

	task.spawn(function()
		local pd = LocalPlayer:FindFirstChild("PlayerData") or LocalPlayer:WaitForChild("PlayerData", 15)
		if pd then
			populatePlayerData(pd)
			pd.DescendantAdded:Connect(function(d)
				if d.Name == "Skins" and (d.Parent == pd or (d.Parent and (d.Parent.Name == "Purchased" or d.Parent.Name == "Inventory" or d.Parent.Name == "Owned"))) then
					task.defer(function() GameInv.InjectIntoRoot(d) end)
				end
			end)
		end
	end)

	LocalPlayer.ChildAdded:Connect(function(c)
		if c.Name == "PlayerData" then
			task.defer(function() populatePlayerData(c) end)
		end
	end)

	task.spawn(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15)
		if not pgui then return end
		local initDescs = pgui:GetDescendants()
		for i = 1, #initDescs do
			local d = initDescs[i]
			if d:IsA("GuiButton") then
				GameInv.TryBindInventoryButton(d)
			end
			if i % 400 == 0 then task.wait() end
		end
		pgui.DescendantAdded:Connect(function(d)
			if State.ScreenGui and d:IsDescendantOf(State.ScreenGui) then return end
			if d:IsA("GuiButton") then
				GameInv.TryBindInventoryButton(d)
			elseif d:IsA("Frame") or d:IsA("CanvasGroup") or d:IsA("ImageLabel") then
				local nl = d.Name:lower()
				if nl:find("profile", 1, true) or nl:find("showcase", 1, true) then
					GameInv.ScheduleProfilePatch()
				end
			end
		end)
		GameInv.ScheduleProfilePatch()
	end)
end



-- === Golden Skin LMS Music Replacer ("Profitable Passion") ===
do
local GOLDEN_LMS = {
	AllowedChars = {
		guest1337 = true,
		taph = true,
		chance = true,
		dusekkar = true,
		dussekar = true,
		shedletsky = true,
	},
	ExcludedTracks = {
		"we need a bigger grave",
		"plead",
		"survival for the fittest",
		"creation of hatred",
		"you and i",
		"dead ringer",
		"and the seraphim wept",
	},
	Sound = nil,
	Active = false,
	Starting = false,
	MutedSounds = setmetatable({}, { __mode = "k" }),
	MusicLabels = setmetatable({}, { __mode = "k" }),
	MutedConns = {},
	WatcherConns = {},
	Started = false,
}

local function normKey(s)
	if type(s) ~= "string" then return "" end
	return canonicalCharName(s):gsub("[%s_%-]", "")
end

local function normalizeTrackTitle(s)
	if type(s) ~= "string" then return "" end
	return s:gsub("<[^>]+>", ""):lower():gsub("[^%w%s]", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

function GOLDEN_LMS.IsExcludedTitle(text)
	local norm = normalizeTrackTitle(text)
	if norm == "" then return false end
	for _, pat in ipairs(GOLDEN_LMS.ExcludedTracks) do
		if norm:find(pat, 1, true) ~= nil then
			return true
		end
	end
	return false
end

function GOLDEN_LMS.GetCharKeys(char)
	local keys = {}
	local function add(v)
		local k = normKey(v)
		if k ~= "" then keys[k] = true end
	end
	if char then
		add(getCharacterActorName(char))
		add(char.Name)
		local liveInfo = getLiveActorInfo(char)
		if type(liveInfo) == "table" then
			add(liveInfo.ActorName)
			add(liveInfo.DisplayName)
		end
	end
	local pd = LocalPlayer:FindFirstChild("PlayerData")
	local eq = pd and pd:FindFirstChild("Equipped")
	local survVal = eq and eq:FindFirstChild("Survivor")
	if survVal and survVal:IsA("StringValue") then
		add(survVal.Value)
	end
	return keys
end

function GOLDEN_LMS.IsLoreSpecialMatchup(char)
	local charKeys = GOLDEN_LMS.GetCharKeys(char)
	if not charKeys["shedletsky"] then return false end
	local wsPlayers = workspace:FindFirstChild("Players")
	local killersFolder = wsPlayers and wsPlayers:FindFirstChild("Killers")
	if not killersFolder then return false end
	for _, k in ipairs(killersFolder:GetChildren()) do
		if k:IsA("Model") then
			local kn1 = normKey(getCharacterActorName(k) or "")
			local kn2 = normKey(k.Name)
			if kn1 == "1x1x1x1" or kn2 == "1x1x1x1" then
				return true
			end
		end
	end
	return false
end

function GOLDEN_LMS.IsUsingGoldenSkinInMatch(char)
	if not char or not char.Parent then return false end
	local wsPlayers = workspace:FindFirstChild("Players")
	local survFolder = wsPlayers and wsPlayers:FindFirstChild("Survivors")
	if not survFolder or not char:IsDescendantOf(survFolder) then return false end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end

	local charKeys = GOLDEN_LMS.GetCharKeys(char)
	local allowed = false
	for k in pairs(charKeys) do
		if GOLDEN_LMS.AllowedChars[k] then
			allowed = true
			break
		end
	end
	if not allowed then return false end

	for eqCharName, eqSkin in pairs(State.EquippedByChar) do
		if eqSkin and eqSkin.Category == "Survivors" then
			local k1 = normKey(eqCharName)
			local k2 = normKey(eqSkin.CharName)
			local k3 = normKey(eqSkin.SourceCharName)
			if isSameCharacter(char, eqCharName) or charKeys[k1] or charKeys[k2] or charKeys[k3] then
				local idLow = (eqSkin.IdLower or tostring(eqSkin.Id or "")):lower()
				local nameLow = (eqSkin.NameLower or tostring(eqSkin.Name or "")):lower()
				return idLow:find("gold", 1, true) ~= nil or nameLow:find("gold", 1, true) ~= nil
			end
		end
	end

	local nativeSkin = char:GetAttribute("SkinName")
		or char:GetAttribute("ActorSkin")
		or char:GetAttribute("Skin")
	if type(nativeSkin) ~= "string" or nativeSkin == "" then
		local liveInfo = getLiveActorInfo(char)
		if type(liveInfo) == "table" then
			nativeSkin = liveInfo.ActorSkin or liveInfo.SkinName or (typeof(liveInfo.SkinFolder) == "Instance" and liveInfo.SkinFolder.Name)
		end
	end
	if type(nativeSkin) ~= "string" or nativeSkin == "" then
		local pd = LocalPlayer:FindFirstChild("PlayerData")
		local eq = pd and pd:FindFirstChild("Equipped")
		local sv = eq and eq:FindFirstChild("SurvivorSkin")
		if sv and sv:IsA("StringValue") then
			nativeSkin = sv.Value
		end
	end
	if type(nativeSkin) == "string" and nativeSkin ~= "" then
		return nativeSkin:lower():find("gold", 1, true) ~= nil
	end
	return false
end

function GOLDEN_LMS.IsLocalInLMS(char)
	if not char or not char.Parent then return false end
	local wsPlayers = workspace:FindFirstChild("Players")
	local survFolder = wsPlayers and wsPlayers:FindFirstChild("Survivors")
	if not survFolder or not char:IsDescendantOf(survFolder) then return false end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end

	if char:GetAttribute("LastSurvivor") == true or char:GetAttribute("IsLastSurvivor") == true then
		return true
	end

	local killersFolder = wsPlayers:FindFirstChild("Killers")
	local hasKiller = killersFolder and #killersFolder:GetChildren() > 0
	if not hasKiller then return false end

	local aliveCount = 0
	for _, s in ipairs(survFolder:GetChildren()) do
		if s:IsA("Model") then
			local nl = s.Name:lower()
			local isClone = (s:GetAttribute("IsClone") == true or nl:find("clone", 1, true) ~= nil)
			if not isClone then
				local sh = s:FindFirstChildOfClass("Humanoid")
				if sh and sh.Health > 0 then
					aliveCount += 1
				end
			end
		end
	end
	return aliveCount == 1
end

function GOLDEN_LMS.GetAudioContainers()
	local list = { SoundService }
	local themes = workspace:FindFirstChild("Themes")
	if themes then table.insert(list, themes) end
	return list
end

local function isMusicHudLabel(lbl)
	if not lbl or not lbl:IsA("TextLabel") then return false end
	if State.ScreenGui and lbl:IsDescendantOf(State.ScreenGui) then return false end
	local cur = lbl
	for _ = 1, 5 do
		if not cur or cur:IsA("PlayerGui") then break end
		local nl = cur.Name:lower()
		if nl:find("chat", 1, true) or nl:find("inventory", 1, true) or nl:find("shop", 1, true) then
			return false
		end
		if nl:find("music", 1, true) or nl:find("song", 1, true) or nl:find("track", 1, true)
			or nl:find("theme", 1, true) or nl:find("nowplaying", 1, true) or nl:find("ost", 1, true) then
			return true
		end
		cur = cur.Parent
	end
	return false
end

function GOLDEN_LMS.WatchMusicLabel(lbl)
	if not isMusicHudLabel(lbl) or GOLDEN_LMS.MusicLabels[lbl] then return end
	GOLDEN_LMS.MusicLabels[lbl] = true
	lbl:GetPropertyChangedSignal("Text"):Connect(function()
		if GOLDEN_LMS.Active and lbl.Visible and GOLDEN_LMS.IsExcludedTitle(lbl.Text) then
			GOLDEN_LMS.Stop()
		end
	end)
end

function GOLDEN_LMS.IsExcludedAudioInst(inst)
	if not inst or not inst.Parent then return false end
	if inst.Name:sub(1, 13) == "__SkinChanger" then return false end
	local isS = inst:IsA("Sound")
	local isA = inst:IsA("AudioPlayer")
	if not isS and not isA then return false end
	if not inst.IsPlaying then return false end
	if GOLDEN_LMS.IsExcludedTitle(inst.Name) then return true end
	for _, attrName in ipairs({ "Title", "SongName", "TrackName", "ThemeName", "DisplayName", "MusicName" }) do
		local v = inst:GetAttribute(attrName)
		if type(v) == "string" and GOLDEN_LMS.IsExcludedTitle(v) then
			return true
		end
	end
	return false
end

function GOLDEN_LMS.IsExcludedLMSPlaying(char)
	if char and GOLDEN_LMS.IsLoreSpecialMatchup(char) then
		return true
	end
	for lbl in pairs(GOLDEN_LMS.MusicLabels) do
		if lbl and lbl.Parent and lbl.Visible and GOLDEN_LMS.IsExcludedTitle(lbl.Text) then
			return true
		end
	end
	for _, container in ipairs(GOLDEN_LMS.GetAudioContainers()) do
		for _, d in ipairs(container:GetDescendants()) do
			if GOLDEN_LMS.IsExcludedAudioInst(d) then
				return true
			end
		end
	end
	return false
end

function GOLDEN_LMS.IsGameLMSSound(inst)
	if not inst or not inst.Parent then return false end
	if inst == GOLDEN_LMS.Sound then return false end
	if inst.Name:sub(1, 13) == "__SkinChanger" then return false end
	local isS = inst:IsA("Sound")
	local isA = inst:IsA("AudioPlayer")
	if not isS and not isA then return false end

	local themes = workspace:FindFirstChild("Themes")
	if themes and inst:IsDescendantOf(themes) then
		return true
	end

	local nl = inst.Name:lower()
	if nl:find("lms", 1, true) or nl:find("lastman", 1, true) or nl:find("lastsurvivor", 1, true)
		or nl:find("last_survivor", 1, true) or nl:find("music", 1, true) or nl:find("theme", 1, true)
		or nl:find("ost", 1, true) or nl:find("chase", 1, true) or nl:find("terror", 1, true)
		or nl:find("grave", 1, true) or nl:find("standing", 1, true) then
		return true
	end

	if isS then
		local sg = inst.SoundGroup
		if sg then
			local sgn = sg.Name:lower()
			if sgn:find("music", 1, true) or sgn:find("ost", 1, true) or sgn:find("theme", 1, true) then
				return true
			end
		end
		if inst:IsDescendantOf(SoundService) and (inst.TimeLength == 0 or inst.TimeLength >= 25 or inst.Looped) then
			return true
		end
	end
	return false
end

function GOLDEN_LMS.MuteSound(inst)
	if GOLDEN_LMS.IsExcludedAudioInst(inst) then
		GOLDEN_LMS.Stop()
		return
	end
	if not GOLDEN_LMS.IsGameLMSSound(inst) then return end
	if GOLDEN_LMS.MutedSounds[inst] == nil then
		GOLDEN_LMS.MutedSounds[inst] = inst.Volume
		local c1 = inst:GetPropertyChangedSignal("Volume"):Connect(function()
			if GOLDEN_LMS.Active and inst.Volume > 0 then
				pcall(function() inst.Volume = 0 end)
			end
		end)
		table.insert(GOLDEN_LMS.MutedConns, c1)
	end
	pcall(function()
		inst.Volume = 0
	end)
end

function GOLDEN_LMS.EnforceMute()
	if not GOLDEN_LMS.Active then return end
	for inst in pairs(GOLDEN_LMS.MutedSounds) do
		if inst and inst.Parent and inst.Volume > 0 then
			pcall(function() inst.Volume = 0 end)
		end
	end
	if GOLDEN_LMS.Sound and GOLDEN_LMS.Sound.Parent and not GOLDEN_LMS.Sound.IsPlaying then
		pcall(function() GOLDEN_LMS.Sound:Play() end)
	end
end

function GOLDEN_LMS.Stop()
	if not GOLDEN_LMS.Active and not GOLDEN_LMS.Sound then return end
	GOLDEN_LMS.Active = false
	for _, c in ipairs(GOLDEN_LMS.MutedConns) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(GOLDEN_LMS.MutedConns)
	for _, c in ipairs(GOLDEN_LMS.WatcherConns) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(GOLDEN_LMS.WatcherConns)
	for inst, origVol in pairs(GOLDEN_LMS.MutedSounds) do
		if inst and inst.Parent then
			pcall(function() inst.Volume = origVol end)
		end
		GOLDEN_LMS.MutedSounds[inst] = nil
	end
	if GOLDEN_LMS.Sound and GOLDEN_LMS.Sound.Parent then
		pcall(function()
			GOLDEN_LMS.Sound:Stop()
			GOLDEN_LMS.Sound:Destroy()
		end)
	end
	GOLDEN_LMS.Sound = nil
end

function GOLDEN_LMS.Start()
	if GOLDEN_LMS.Active or GOLDEN_LMS.Starting then return end
	GOLDEN_LMS.Starting = true
	local assetId, vol = CUSTOM_AUDIO.GetEntryAsset(CUSTOM_AUDIO.GoldenLMSEntry, "__golden_lms")
	GOLDEN_LMS.Starting = false
	if not assetId then return end

	GOLDEN_LMS.Active = true

	local function scanAndWatch(container)
		if not container then return end
		for _, d in ipairs(container:GetDescendants()) do
			GOLDEN_LMS.MuteSound(d)
			if not GOLDEN_LMS.Active then return end
		end
		table.insert(GOLDEN_LMS.WatcherConns, container.DescendantAdded:Connect(function(d)
			if GOLDEN_LMS.Active then
				GOLDEN_LMS.MuteSound(d)
			end
		end))
	end

	for _, container in ipairs(GOLDEN_LMS.GetAudioContainers()) do
		scanAndWatch(container)
		if not GOLDEN_LMS.Active then return end
	end

	local s = Instance.new("Sound")
	s.Name = "__SkinChangerGoldenLMS"
	s.SoundId = assetId
	s.Looped = true
	s.Volume = math.clamp(vol or 0.85, 0.1, 1.5)
	s.Parent = SoundService
	GOLDEN_LMS.Sound = s
	pcall(function() s:Play() end)
end

function GOLDEN_LMS.Init()
	if GOLDEN_LMS.Started then return end
	GOLDEN_LMS.Started = true
	task.spawn(function()
		pcall(CUSTOM_AUDIO.GetEntryAsset, CUSTOM_AUDIO.GoldenLMSEntry, "__golden_lms")
		pcall(CUSTOM_AUDIO.GetEntryAsset, CUSTOM_AUDIO.YourselfChaseEntry, "__yourself_chase")
	end)
	task.spawn(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15)
		if not pgui then return end
		for _, d in ipairs(pgui:GetDescendants()) do
			if d:IsA("TextLabel") then GOLDEN_LMS.WatchMusicLabel(d) end
		end
		pgui.DescendantAdded:Connect(function(d)
			if d:IsA("TextLabel") then GOLDEN_LMS.WatchMusicLabel(d) end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(0.6)
			local char = LocalPlayer.Character
			local shouldPlay = char ~= nil
				and GOLDEN_LMS.IsLocalInLMS(char)
				and GOLDEN_LMS.IsUsingGoldenSkinInMatch(char)
				and not GOLDEN_LMS.IsExcludedLMSPlaying(char)
			if shouldPlay then
				if not GOLDEN_LMS.Active then
					GOLDEN_LMS.Start()
				else
					GOLDEN_LMS.EnforceMute()
				end
			else
				if GOLDEN_LMS.Active then
					GOLDEN_LMS.Stop()
				end
			end
		end
	end)
end

GOLDEN_LMS.Init()
end

-- === Mode Selector (Full Mode vs Lite Mode) ===
local LUCIDE_ICON_URLS = {
	"https://raw.githubusercontent.com/Footagesus/Icons/refs/heads/main/lucide/dist/Icons.lua",
	"https://raw.githubusercontent.com/dawid-scripts/Fluent/master/src/Icons.lua",
}
local LucidePacksCache = nil
local LucideLoading = false

local function getLucidePacks()
	if DATA_CACHE.Offline then return {} end
	if LucidePacksCache then return LucidePacksCache end
	if LucideLoading then
		local deadline = os.clock() + 4
		while LucideLoading and os.clock() < deadline do
			task.wait(0.05)
		end
		return LucidePacksCache or {}
	end
	LucideLoading = true
	local packs = {}
	for _, url in ipairs(LUCIDE_ICON_URLS) do
		local ok, data = pcall(function()
			if type(game.HttpGet) == "function" then
				return loadstring(game:HttpGet(url))()
			end
			return loadstring(HttpService:GetAsync(url))()
		end)
		if ok and type(data) == "table" then
			table.insert(packs, data)
			break
		end
	end
	LucidePacksCache = packs
	LucideLoading = false
	return packs
end

local function resolveLucideIconAsset(iconName)
	if type(iconName) ~= "string" or iconName == "" then return nil end
	local low = iconName:lower()
	for _, data in ipairs(getLucidePacks()) do
		local icons = type(data.Icons) == "table" and data.Icons or data
		local entry = icons[low] or icons[iconName] or icons["lucide-" .. low] or icons["lucide-" .. iconName]
		if type(entry) == "string" and entry ~= "" then
			return { Image = entry }
		elseif type(entry) == "table" then
			local img = entry.Image or entry.Id or entry[1]
			if type(img) == "number" then
				img = (type(data.Spritesheets) == "table" and data.Spritesheets[img]) or ("rbxassetid://" .. tostring(img))
			end
			if type(img) == "string" and img ~= "" then
				return {
					Image = img,
					ImageRectOffset = entry.ImageRectPosition or entry.ImageRectOffset or entry.RectOffset,
					ImageRectSize = entry.ImageRectSize or entry.RectSize,
				}
			end
		end
	end
	return nil
end

local function chooseExecutionMode()
	local Lighting = game:GetService("Lighting")
	local parentGui = getGuiParent()
	local oldSel = parentGui:FindFirstChild("ForsakenSC_ModeSelector")
	if oldSel then oldSel:Destroy() end
	local oldUi = parentGui:FindFirstChild("ForsakenSkinChangerUI")
	if oldUi then oldUi:Destroy() end
	local oldBlur = Lighting:FindFirstChild("__ForsakenSC_Blur")
	if oldBlur then oldBlur:Destroy() end

	local blur = nil
	pcall(function()
		blur = Instance.new("BlurEffect")
		blur.Name = "__ForsakenSC_Blur"
		blur.Size = 0
		blur.Parent = Lighting
		tweenProp(blur, 0.25, { Size = 10 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end)

	local selGui = create("ScreenGui", {
		Name = "ForsakenSC_ModeSelector",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
		DisplayOrder = 999,
	}, parentGui)

	local backdrop = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(5, 4, 8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, selGui)

	local cardW = IsMobile and 338 or 432
	local cardH = IsMobile and 292 or 306

	local card = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(cardW, cardH),
		BackgroundColor3 = THEME.BgMain,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, backdrop)
	addCorner(card, 12)
	addStroke(card, THEME.Border, 1.4)
	addGradient(card, Color3.fromRGB(24, 18, 24), Color3.fromRGB(11, 10, 14), 90)

	local cardScale = create("UIScale", { Scale = 0.90 }, card)

	local topBar = create("Frame", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = THEME.Accent,
		BorderSizePixel = 0,
	}, card)
	addCorner(topBar, 2)
	create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, THEME.AccentDark),
			ColorSequenceKeypoint.new(0.35, THEME.Accent),
			ColorSequenceKeypoint.new(0.65, THEME.AccentHover),
			ColorSequenceKeypoint.new(1, THEME.AccentDark),
		}),
	}, topBar)

	local brandPill = create("Frame", {
		Position = UDim2.fromOffset(18, 16),
		Size = UDim2.fromOffset(156, 20),
		BackgroundColor3 = THEME.AccentDark,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, card)
	addCorner(brandPill, 5)
	addStroke(brandPill, THEME.Accent, 1)

	create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "FORSAKEN • SKIN CHANGER",
		TextColor3 = THEME.AccentHover,
		TextSize = 9,
	}, brandPill)

	local verPill = create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 16),
		Size = UDim2.fromOffset(48, 20),
		BackgroundColor3 = THEME.BgPanel,
		BorderSizePixel = 0,
	}, card)
	addCorner(verPill, 5)
	addStroke(verPill, THEME.BorderSoft, 1)

	create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "v1.0.5",
		TextColor3 = THEME.TextMuted,
		TextSize = 10,
	}, verPill)

	create("TextLabel", {
		Position = UDim2.fromOffset(18, 44),
		Size = UDim2.new(1, -36, 0, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "Select Launch Mode",
		TextColor3 = THEME.TextMain,
		TextSize = IsMobile and 17 or 19,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)

	create("TextLabel", {
		Position = UDim2.fromOffset(18, 68),
		Size = UDim2.new(1, -36, 0, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "Choose how you want to initialize the script for this session.",
		TextColor3 = THEME.TextMuted,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)

	create("Frame", {
		Position = UDim2.fromOffset(18, 93),
		Size = UDim2.new(1, -36, 0, 1),
		BackgroundColor3 = THEME.BorderSoft,
		BorderSizePixel = 0,
	}, card)

	local function makeModeBtn(yPos, iconName, fallbackGlyph, title, badgeText, desc, accentColor, iconBg)
		local btn = create("TextButton", {
			Position = UDim2.fromOffset(18, yPos),
			Size = UDim2.new(1, -36, 0, IsMobile and 74 or 78),
			BackgroundColor3 = THEME.BgCard,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ClipsDescendants = true,
		}, card)
		addCorner(btn, 9)
		local st = addStroke(btn, THEME.BorderSoft, 1.2)
		addGradient(btn, Color3.fromRGB(30, 24, 31), Color3.fromRGB(19, 16, 22), 90)
		local btnScale = create("UIScale", { Scale = 1 }, btn)

		local strip = create("Frame", {
			Position = UDim2.fromOffset(4, 10),
			Size = UDim2.new(0, 4, 1, -20),
			BackgroundColor3 = accentColor,
			BorderSizePixel = 0,
		}, btn)
		addCorner(strip, 2)

		local iconBox = create("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			Size = UDim2.fromOffset(40, 40),
			BackgroundColor3 = iconBg,
			BorderSizePixel = 0,
		}, btn)
		addCorner(iconBox, 8)
		addStroke(iconBox, accentColor, 1.2)

		local iconFallback = create("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = fallbackGlyph,
			TextColor3 = accentColor,
			TextSize = 18,
		}, iconBox)

		local iconImg = create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(22, 22),
			BackgroundTransparency = 1,
			Image = "",
			ImageColor3 = accentColor,
			ScaleType = Enum.ScaleType.Fit,
			Visible = false,
		}, iconBox)

		task.spawn(function()
			local resolved = resolveLucideIconAsset(iconName)
			if resolved and iconImg and iconImg.Parent then
				iconImg.Image = resolved.Image
				if resolved.ImageRectOffset then
					iconImg.ImageRectOffset = resolved.ImageRectOffset
				end
				if resolved.ImageRectSize then
					iconImg.ImageRectSize = resolved.ImageRectSize
				end
				iconImg.Visible = true
				if iconFallback and iconFallback.Parent then
					iconFallback.Visible = false
				end
			end
		end)

		local titleRow = create("Frame", {
			Position = UDim2.fromOffset(68, 12),
			Size = UDim2.new(1, -98, 0, 20),
			BackgroundTransparency = 1,
		}, btn)
		create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}, titleRow)

		create("TextLabel", {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = title,
			TextColor3 = THEME.TextMain,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, titleRow)

		local pill = create("Frame", {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 17),
			BackgroundColor3 = iconBg,
			BorderSizePixel = 0,
		}, titleRow)
		addCorner(pill, 4)
		addStroke(pill, accentColor, 1)
		create("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}, pill)

		create("TextLabel", {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 17),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = badgeText,
			TextColor3 = accentColor,
			TextSize = 9,
		}, pill)

		create("TextLabel", {
			Position = UDim2.fromOffset(68, 35),
			Size = UDim2.new(1, -98, 0, 32),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = desc,
			TextColor3 = THEME.TextMuted,
			TextSize = 11,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, btn)

		local arrow = create("TextLabel", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(16, 20),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = "›",
			TextColor3 = THEME.TextMuted,
			TextSize = 20,
		}, btn)

		if not IsMobile then
			btn.MouseEnter:Connect(function()
				tweenProp(btn, 0.14, { BackgroundColor3 = THEME.BgCardHover })
				tweenProp(st, 0.14, { Color = accentColor, Thickness = 1.6 })
				tweenProp(arrow, 0.14, { Position = UDim2.new(1, -10, 0.5, 0), TextColor3 = accentColor })
			end)
			btn.MouseLeave:Connect(function()
				tweenProp(btn, 0.14, { BackgroundColor3 = THEME.BgCard })
				tweenProp(st, 0.14, { Color = THEME.BorderSoft, Thickness = 1.2 })
				tweenProp(arrow, 0.14, { Position = UDim2.new(1, -14, 0.5, 0), TextColor3 = THEME.TextMuted })
			end)
		end

		return btn, btnScale
	end

	local btnFull, scaleFull = makeModeBtn(
		106,
		"flame",
		"◈",
		"FULL MODE",
		"WITH UI",
		"Full menu with 3D skin preview, search, favorites, and in-game inventory skins.",
		THEME.AccentHover,
		THEME.AccentDark
	)

	local btnLite, scaleLite = makeModeBtn(
		IsMobile and 190 or 194,
		"zap",
		"⚡",
		"LITE MODE",
		"NO UI • FAST",
		"In-game inventory skins & profile renders only. Zero UI overhead for max FPS.",
		THEME.Success,
		Color3.fromRGB(16, 44, 28)
	)

	create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -32, 0, 14),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "Re-execute the script anytime to switch launch modes",
		TextColor3 = THEME.TextMuted,
		TextTransparency = 0.25,
		TextSize = 10,
	}, card)

	tweenProp(backdrop, 0.22, { BackgroundTransparency = 0.38 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	tweenProp(cardScale, 0.26, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	local chosen = nil
	local function pickMode(modeName, scObj)
		if chosen then return end
		chosen = modeName
		tweenProp(scObj, 0.08, { Scale = 0.97 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end

	btnFull.MouseButton1Click:Connect(function() pickMode("full", scaleFull) end)
	btnLite.MouseButton1Click:Connect(function() pickMode("lite", scaleLite) end)

	while not chosen and selGui.Parent do
		task.wait(0.05)
	end

	tweenProp(cardScale, 0.16, { Scale = 0.92 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tweenProp(backdrop, 0.16, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	if blur and blur.Parent then
		tweenProp(blur, 0.16, { Size = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	task.wait(0.17)

	if blur and blur.Parent then blur:Destroy() end
	if selGui and selGui.Parent then selGui:Destroy() end
	return chosen or "lite"
end

local runFullMode
local liteSwitchConn = nil
local litePillGui = nil

local function cleanupLiteSwitch()
	if liteSwitchConn then
		pcall(function() liteSwitchConn:Disconnect() end)
		liteSwitchConn = nil
	end
	if litePillGui then
		pcall(function() litePillGui:Destroy() end)
		litePillGui = nil
	end
end

local function runLiteMode(fromFull)
	cleanupLiteSwitch()
	State.Settings.Mode = "lite"
	Fav.SaveSettings()
	State.ScreenGui = nil

	local parentGui = getGuiParent()
	local oldFull = parentGui:FindFirstChild("ForsakenSkinChangerUI")
	if oldFull then oldFull:Destroy() end

	local pillGui = create("ScreenGui", {
		Name = "ForsakenSCLitePill",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
	}, parentGui)
	litePillGui = pillGui
	-- Content Creator Noli-only build: no full UI / mode switch.
	pillGui.Enabled = false

	local pillBtn = create("TextButton", {
		Size = UDim2.fromOffset(74, 24),
		Position = UDim2.new(0, 10, 0, 52),
		BackgroundColor3 = THEME.BgMain,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamMedium,
		Text = "FULL UI",
		TextColor3 = THEME.AccentHover,
		TextSize = 10,
		ZIndex = 20,
	}, pillGui)
	addCorner(pillBtn, 6)
	addStroke(pillBtn, THEME.Accent, 1.1)

	local function switchToFull()
		cleanupLiteSwitch()
		State.Settings.Mode = "full"
		Fav.SaveSettings()
		runFullMode(true)
	end

	-- Disabled: this build only exposes Content Creator Noli in the native inventory.

	if not fromFull and next(State.Index.Killers) == nil and next(State.Index.Survivors) == nil then
		task.spawn(function()
			local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
			if skinsRoot then
				scanCategory(skinsRoot:FindFirstChild(CONFIG.KillersFolder), "Killers", State.Index.Killers)
				scanCategory(skinsRoot:FindFirstChild(CONFIG.SurvivorsFolder), "Survivors", State.Index.Survivors)
			end
			Fav.Rebuild()
			local restoredCount = Fav.RestoreEquipped()
			GameInv.Install()
			if restoredCount > 0 then
				pcall(onCharacterReady, LocalPlayer.Character)
			end
		end)
	end
end

runFullMode = function(fromLite)
cleanupLiteSwitch()
State.Settings.Mode = "full" 
local parentGui = getGuiParent()
local old = parentGui:FindFirstChild("ForsakenSkinChangerUI")
if old then old:Destroy() end

local ScreenGui = create("ScreenGui", {
	Name = "ForsakenSkinChangerUI",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	IgnoreGuiInset = true,
}, parentGui)
State.ScreenGui = ScreenGui

local ToggleBtn = create("TextButton", {
	Name = "ToggleBtn",
	Size = UDim2.fromOffset(88, 30),
	Position = UDim2.new(0, 12, 0, 52),
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.06,
	Font = Enum.Font.GothamMedium,
	Text = "  SKINS",
	TextColor3 = THEME.TextMain,
	TextSize = 12,
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 20,
}, ScreenGui)
addCorner(ToggleBtn, 4)
local ToggleStroke = addStroke(ToggleBtn, THEME.Border, 1.2)
local ToggleDot = create("Frame", {
	Size = UDim2.new(0, 3, 1, -10),
	Position = UDim2.fromOffset(6, 5),
	BackgroundColor3 = THEME.AccentHover,
	BorderSizePixel = 0,
	ZIndex = 21,
}, ToggleBtn)
addCorner(ToggleDot, 1)
addStrokeHover(ToggleBtn, "AccentHover")

local function getViewportSize()
	local cam = workspace.CurrentCamera
	return (cam and cam.ViewportSize) or Vector2.new(1280, 720)
end

local function getDefaultWindowRect(compact)
	local vp = getViewportSize()
	if compact then
		local w = math.clamp(math.floor(vp.X * (IsMobile and 0.84 or 0.56)), IsMobile and 320 or 440, vp.X - 16)
		local h = math.clamp(math.floor(vp.Y * (IsMobile and 0.72 or 0.62)), IsMobile and 240 or 320, vp.Y - 64)
		local x = math.floor((vp.X - w) * 0.5)
		local y = math.max(IsMobile and 48 or 24, math.floor((vp.Y - h) * 0.5))
		return x, y, w, h
	end
	if IsMobile then
		local w = math.floor(vp.X * 0.97)
		local h = math.max(260, math.floor(vp.Y - 66))
		return math.floor(vp.X * 0.015), 56, w, h
	end
	local w = math.floor(vp.X * 0.78)
	local h = math.floor(vp.Y * 0.80)
	return math.floor(vp.X * 0.11), math.floor(vp.Y * 0.10), w, h
end

local function clampWindowRect(x, y, w, h)
	local vp = getViewportSize()
	local minW = IsMobile and 320 or 440
	local minH = IsMobile and 240 or 310
	local maxW = math.max(minW, math.floor(vp.X - 12))
	local maxH = math.max(minH, math.floor(vp.Y - 24))
	w = math.clamp(math.floor(w + 0.5), minW, maxW)
	h = math.clamp(math.floor(h + 0.5), minH, maxH)
	x = math.clamp(math.floor(x + 0.5), 6, math.max(6, math.floor(vp.X - w - 6)))
	y = math.clamp(math.floor(y + 0.5), 6, math.max(6, math.floor(vp.Y - h - 6)))
	return x, y, w, h
end

local openSize, openPos, closedSize, closedPos
local function computeWindowUDims(x, y, w, h)
	x, y, w, h = clampWindowRect(x, y, w, h)
	openSize = UDim2.fromOffset(w, h)
	openPos = UDim2.fromOffset(x, y)
	local cw = math.floor(w * 0.92)
	local ch = math.floor(h * 0.92)
	closedSize = UDim2.fromOffset(cw, ch)
	closedPos = UDim2.fromOffset(x + math.floor((w - cw) * 0.5), y + math.floor((h - ch) * 0.5))
	return x, y, w, h
end

do
	local dx, dy, dw, dh = getDefaultWindowRect(State.Settings.CompactMode)
	local sx = State.Settings.WindowX or dx
	local sy = State.Settings.WindowY or dy
	local sw = State.Settings.WindowW or dw
	local sh = State.Settings.WindowH or dh
	computeWindowUDims(sx, sy, sw, sh)
end

local MainFrame = create("Frame", {
	Name = "MainFrame",
	Size = openSize,
	Position = openPos,
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.02,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Visible = false,
}, ScreenGui)
addCorner(MainFrame, 8)
local MainStroke = addStroke(MainFrame, THEME.Border, 1.5)

local function pulseButton(btn)
	local scale = btn:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = btn
	end
	scale.Scale = 0.94
	tweenProp(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local LoadingFrame = create("Frame", {
	Name = "LoadingFrame",
	Size = IsMobile and UDim2.fromOffset(310, 96) or UDim2.fromOffset(360, 100),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.02,
	ZIndex = 30,
}, ScreenGui)
addCorner(LoadingFrame, 10)
addStroke(LoadingFrame, THEME.Accent, 1.5)
addGradient(LoadingFrame, Color3.fromRGB(255, 255, 255), Color3.fromRGB(168, 160, 170))

local BtnSkipLoad = create("TextButton", {
	Size = UDim2.fromOffset(54, 22),
	Position = UDim2.new(1, -66, 0, 13),
	BackgroundColor3 = THEME.AccentDark,
	Font = Enum.Font.GothamMedium,
	Text = "SKIP",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	AutoButtonColor = false,
	ZIndex = 32,
}, LoadingFrame)
addCorner(BtnSkipLoad, 5)
addStroke(BtnSkipLoad, THEME.Accent, 1)

local LblLoadPhase = create("TextLabel", {
	Size = UDim2.new(1, -80, 0, 16),
	Position = UDim2.fromOffset(14, 16),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Initializing modules...",
	TextColor3 = THEME.TextMain,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 31,
}, LoadingFrame)

local BarBg = create("Frame", {
	Size = UDim2.new(1, -28, 0, 10),
	Position = UDim2.fromOffset(14, 46),
	BackgroundColor3 = THEME.BgInput,
	ClipsDescendants = true,
	ZIndex = 31,
}, LoadingFrame)
addCorner(BarBg, 5)
addStroke(BarBg, THEME.Border, 1)

local BarFill = create("Frame", {
	Size = UDim2.fromScale(0.05, 1),
	BackgroundColor3 = THEME.Accent,
	BorderSizePixel = 0,
	ZIndex = 32,
}, BarBg)
addCorner(BarFill, 5)
create("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 150, 150)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	}),
}, BarFill)

local LblLoadDetail = create("TextLabel", {
	Size = UDim2.new(0.70, 0, 0, 16),
	Position = UDim2.fromOffset(14, 66),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Loading skins, audio & voicelines...",
	TextColor3 = THEME.TextMuted,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 31,
}, LoadingFrame)

local LblLoadPct = create("TextLabel", {
	Size = UDim2.new(0.25, 0, 0, 16),
	Position = UDim2.new(0.75, -14, 0, 66),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "0%",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 31,
}, LoadingFrame)

local P3D = {}
local loadingDismissed = false
local menuOpen = false
local previewIdleTrack = nil
local function setMenuOpen(open)
	if menuOpen == open then return end
	menuOpen = open
	if open then
		ToggleBtn.Visible = false
		MainFrame.Size = closedSize
		MainFrame.Position = closedPos
		MainFrame.Visible = true
		if P3D.SetActive then P3D.SetActive(true) end
		if P3D.Resume then P3D.Resume() end
		tweenProp(MainFrame, 0.22, { Size = openSize, Position = openPos }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	else
		if UIHooks and UIHooks.StopChasePreview then UIHooks.StopChasePreview() end
		if P3D.Suspend then P3D.Suspend() end
		if P3D.SetActive then P3D.SetActive(false) end
		local tw = tweenProp(MainFrame, 0.16, { Size = closedSize, Position = closedPos }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tw.Completed:Once(function()
			if not menuOpen then
				MainFrame.Visible = false
				ToggleBtn.Visible = true
			end
		end)
	end
end

ToggleBtn.MouseButton1Click:Connect(function() setMenuOpen(true) end)

local uiHidden = false
local tapCount = 0
local lastTapAt = 0
local activeTouches = {}
local gestureCounted = false

local function countActiveTouches()
	local n = 0
	for inp in pairs(activeTouches) do
		local st = inp.UserInputState
		if st == Enum.UserInputState.End or st == Enum.UserInputState.Cancel or st == Enum.UserInputState.None then
			activeTouches[inp] = nil
		else
			n += 1
		end
	end
	return n
end

local function setUIHidden(hidden)
	uiHidden = hidden
	ScreenGui.Enabled = not hidden
	if hidden then
		if UIHooks and UIHooks.StopChasePreview then UIHooks.StopChasePreview() end
		if P3D.Suspend then P3D.Suspend() end
		if P3D.SetActive then P3D.SetActive(false) end
	elseif menuOpen then
		if P3D.SetActive then P3D.SetActive(true) end
		if P3D.Resume then P3D.Resume() end
	end
end

UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == CONFIG.ToggleKey then
		if uiHidden then
			setUIHidden(false)
		else
			setMenuOpen(not menuOpen)
		end
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch then
		activeTouches[input] = true
		local fingers = countActiveTouches()
		if State.Settings.MultiTapHideEnabled and fingers >= 3 and not gestureCounted then
			gestureCounted = true
			local now = os.clock()
			if (now - lastTapAt) <= 0.65 then
				tapCount += 1
			else
				tapCount = 1
			end
			lastTapAt = now
			local target = math.clamp(tonumber(State.Settings.MultiTapHideCount) or 3, 2, 5)
			if tapCount >= target then
				tapCount = 0
				setUIHidden(not uiHidden)
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		activeTouches[input] = nil
		if countActiveTouches() == 0 then
			gestureCounted = false
		end
	end
end)

local TopBar = create("Frame", {
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = THEME.BgPanel,
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
}, MainFrame)
addCorner(TopBar, 8)

local TopBarBottomFill = create("Frame", {
	Size = UDim2.new(1, 0, 0, 10),
	Position = UDim2.new(0, 0, 1, -10),
	BackgroundColor3 = THEME.BgPanel,
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ZIndex = 1,
}, TopBar)

local TopBarDivider = create("Frame", {
	Size = UDim2.new(1, -16, 0, 1),
	Position = UDim2.new(0, 8, 1, -1),
	BackgroundColor3 = THEME.Border,
	BackgroundTransparency = 0.35,
	BorderSizePixel = 0,
	ZIndex = 2,
}, TopBar)

local TopLeft = create("ScrollingFrame", {
	Size = UDim2.new(1, -112, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 0,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ClipsDescendants = true,
	ZIndex = 2,
}, TopBar)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 8),
}, TopLeft)

local function setTopBtnText(btn, text)
	local lbl = btn and btn:FindFirstChild("Label")
	if lbl and lbl:IsA("TextLabel") then
		lbl.Text = text
	elseif btn then
		btn.Text = text
	end
end

local function makeTopBtn(text, w, active, order, tabName, iconName)
	local fg = active and THEME.TextDark or THEME.TextMuted
	local btn = create("TextButton", {
		Size = UDim2.fromOffset(w, 27),
		BackgroundColor3 = active and THEME.Accent or THEME.BgCard,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order or 2,
	}, TopLeft)
	addCorner(btn, 4)
	addStroke(btn, active and THEME.AccentHover or THEME.BorderSoft, 1)
	addStrokeHover(btn, "Accent", function() return State.ActiveTab == tabName end)

	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 5),
	}, btn)

	local iconImg = create("ImageLabel", {
		Name = "Icon",
		Size = UDim2.fromOffset(13, 13),
		BackgroundTransparency = 1,
		Image = "",
		ImageColor3 = fg,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
		LayoutOrder = 1,
	}, btn)

	local lbl = create("TextLabel", {
		Name = "Label",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = text,
		TextColor3 = fg,
		TextSize = 11,
		LayoutOrder = 2,
	}, btn)

	if type(iconName) == "string" and iconName ~= "" then
		task.spawn(function()
			local resolved = resolveLucideIconAsset(iconName)
			if resolved and iconImg and iconImg.Parent then
				iconImg.Image = resolved.Image
				if resolved.ImageRectOffset then
					iconImg.ImageRectOffset = resolved.ImageRectOffset
				end
				if resolved.ImageRectSize then
					iconImg.ImageRectSize = resolved.ImageRectSize
				end
				iconImg.Visible = true
				if tabName == "Favorites" and lbl and lbl.Parent then
					lbl.Text = lbl.Text:gsub("^★%s*", "")
				end
			end
		end)
	end

	return btn
end

local TabKillers = makeTopBtn("KILLERS (0)", 118, true, 2, "Killers", "skull")
local TabSurvivors = makeTopBtn("SURVIVORS (0)", 132, false, 3, "Survivors", "user")
local TabFav = makeTopBtn("★ FAVS (0)", 102, false, 4, "Favorites", "star")

local VersionBadge = create("Frame", {
	Name = "VersionBadge",
	Size = UDim2.fromOffset(52, 22),
	Position = UDim2.new(1, -94, 0.5, -11),
	BackgroundColor3 = THEME.BgInput,
	BorderSizePixel = 0,
	ZIndex = 2,
}, TopBar)
addCorner(VersionBadge, 3)
local VersionBadgeStroke = addStroke(VersionBadge, THEME.BorderSoft, 1)
local VersionBadgeLbl = create("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "v1.0.5",
	TextColor3 = THEME.AccentHover,
	TextSize = 11,
}, VersionBadge)

local BtnClose = create("TextButton", {
	Size = UDim2.fromOffset(26, 26),
	Position = UDim2.new(1, -36, 0.5, -13),
	BackgroundColor3 = THEME.BgCard,
	Font = Enum.Font.GothamMedium,
	Text = "×",
	TextColor3 = THEME.AccentHover,
	TextSize = 16,
	AutoButtonColor = false,
	ZIndex = 2,
}, TopBar)
addCorner(BtnClose, 4)
local BtnCloseStroke = addStroke(BtnClose, THEME.Accent, 1)
addStrokeHover(BtnClose, "TextMain")
BtnClose.MouseButton1Click:Connect(function() setMenuOpen(false) end)

local CharBar = create("ScrollingFrame", {
	Size = UDim2.new(1, -16, 0, 54),
	Position = UDim2.fromOffset(8, 50),
	BackgroundColor3 = THEME.BgPanel,
	ScrollBarThickness = 2,
	ScrollBarImageColor3 = THEME.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
}, MainFrame)
addCorner(CharBar, 5)
addStroke(CharBar, THEME.BorderSoft, 1)

create("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), PaddingTop = UDim.new(0, 5) }, CharBar)
create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, CharBar)

local Body = create("Frame", {
	Size = UDim2.new(1, -16, 1, -118),
	Position = UDim2.fromOffset(8, 110),
	BackgroundTransparency = 1,
}, MainFrame)

local ResizeHandle = create("TextButton", {
	Name = "ResizeHandle",
	Size = UDim2.fromOffset(IsMobile and 26 or 18, IsMobile and 26 or 18),
	Position = UDim2.new(1, IsMobile and -29 or -21, 1, IsMobile and -29 or -21),
	BackgroundColor3 = THEME.BgCard,
	BackgroundTransparency = 0.25,
	Text = "◢",
	Font = Enum.Font.GothamMedium,
	TextColor3 = THEME.TextMuted,
	TextSize = IsMobile and 14 or 11,
	AutoButtonColor = false,
	ZIndex = 28,
}, MainFrame)
addCorner(ResizeHandle, 5)
local ResizeStroke = addStroke(ResizeHandle, THEME.BorderSoft, 1)

local function applyCompactLayout(isCompact, applyPresetSize)
	State.Settings.CompactMode = isCompact == true
	if isCompact then
		CharBar.Size = UDim2.new(1, -16, 0, 42)
		Body.Position = UDim2.fromOffset(8, 98)
		Body.Size = UDim2.new(1, -16, 1, -106)
	else
		CharBar.Size = UDim2.new(1, -16, 0, 54)
		Body.Position = UDim2.fromOffset(8, 110)
		Body.Size = UDim2.new(1, -16, 1, -118)
	end
	if applyPresetSize then
		local dx, dy, dw, dh = getDefaultWindowRect(State.Settings.CompactMode)
		local x, y, w, h = computeWindowUDims(dx, dy, dw, dh)
		State.Settings.WindowX, State.Settings.WindowY = x, y
		State.Settings.WindowW, State.Settings.WindowH = w, h
		if menuOpen then
			tweenProp(MainFrame, 0.18, { Size = openSize, Position = openPos })
		else
			MainFrame.Size = openSize
			MainFrame.Position = openPos
		end
		Fav.SaveSettings()
	end
end
applyCompactLayout(State.Settings.CompactMode, false)

do
	local winDragging = false
	local winDragStart = Vector2.zero
	local winStartPos = Vector2.zero

	TopBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			winDragging = true
			winDragStart = Vector2.new(input.Position.X, input.Position.Y)
			winStartPos = Vector2.new(MainFrame.AbsolutePosition.X, MainFrame.AbsolutePosition.Y)
		end
	end)

	local winResizing = false
	local resStartMouse = Vector2.zero
	local resStartSize = Vector2.zero
	local resAnchorPos = Vector2.zero

	ResizeHandle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			winResizing = true
			resStartMouse = Vector2.new(input.Position.X, input.Position.Y)
			resStartSize = Vector2.new(MainFrame.AbsoluteSize.X, MainFrame.AbsoluteSize.Y)
			resAnchorPos = Vector2.new(MainFrame.AbsolutePosition.X, MainFrame.AbsolutePosition.Y)
			ResizeHandle.TextColor3 = THEME.AccentHover
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if winDragging then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - winDragStart
			local x, y, w, h = computeWindowUDims(
				winStartPos.X + delta.X,
				winStartPos.Y + delta.Y,
				MainFrame.AbsoluteSize.X,
				MainFrame.AbsoluteSize.Y
			)
			MainFrame.Position = UDim2.fromOffset(x, y)
			State.Settings.WindowX, State.Settings.WindowY = x, y
			State.Settings.WindowW, State.Settings.WindowH = w, h
		elseif winResizing then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - resStartMouse
			local x, y, w, h = computeWindowUDims(
				resAnchorPos.X,
				resAnchorPos.Y,
				resStartSize.X + delta.X,
				resStartSize.Y + delta.Y
			)
			MainFrame.Position = UDim2.fromOffset(x, y)
			MainFrame.Size = UDim2.fromOffset(w, h)
			State.Settings.WindowX, State.Settings.WindowY = x, y
			State.Settings.WindowW, State.Settings.WindowH = w, h
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if winDragging or winResizing then
				winDragging = false
				winResizing = false
				ResizeHandle.TextColor3 = THEME.TextMuted
				Fav.SaveSettings()
			end
		end
	end)
end

local LeftPanel = create("Frame", {
	Size = UDim2.new(0.56, -4, 1, 0),
	BackgroundColor3 = THEME.BgPanel,
	BorderSizePixel = 0,
}, Body)
addCorner(LeftPanel, 6)
addStroke(LeftPanel, THEME.BorderSoft, 1)

local SearchBox = create("TextBox", {
	Size = UDim2.new(1, -14, 0, 30),
	Position = UDim2.fromOffset(7, 7),
	BackgroundColor3 = THEME.BgInput,
	Font = Enum.Font.GothamMedium,
	PlaceholderText = "Search skins...",
	PlaceholderColor3 = THEME.TextMuted,
	Text = "",
	TextColor3 = THEME.TextMain,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
}, LeftPanel)
addCorner(SearchBox, 4)
local SearchStroke = addStroke(SearchBox, THEME.Border, 1)
create("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 66) }, SearchBox)
SearchBox.Focused:Connect(function()
	tweenProp(SearchStroke, 0.14, { Color = THEME.AccentHover, Thickness = 1.5 })
end)
SearchBox.FocusLost:Connect(function()
	tweenProp(SearchStroke, 0.14, { Color = THEME.Border, Thickness = 1 })
end)

local LblCount = create("TextLabel", {
	Size = UDim2.fromOffset(58, 28),
	Position = UDim2.new(1, -64, 0, 6),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "0 skins",
	TextColor3 = THEME.TextMuted,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 3,
}, LeftPanel)

local SkinGrid = create("ScrollingFrame", {
	Size = UDim2.new(1, -12, 1, -44),
	Position = UDim2.fromOffset(6, 39),
	BackgroundTransparency = 1,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = THEME.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, LeftPanel)

create("UIPadding", {
	PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
	PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
}, SkinGrid)

create("UIGridLayout", {
	CellSize = UDim2.new(0.325, -3, 0, 112),
	CellPadding = UDim2.fromOffset(5, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, SkinGrid)

local EmptyLabel = create("TextLabel", {
	Size = UDim2.new(1, -24, 0, 60),
	Position = UDim2.new(0, 12, 0.5, -30),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "No favorites yet.\nClick the star on any skin to add it here.",
	TextColor3 = THEME.TextMuted,
	TextSize = 11,
	TextWrapped = true,
	Visible = false,
	ZIndex = 2,
}, LeftPanel)

local RightPanel = create("Frame", {
	Size = UDim2.new(0.44, -4, 1, 0),
	Position = UDim2.new(0.56, 4, 0, 0),
	BackgroundColor3 = THEME.BgPanel,
	BorderSizePixel = 0,
}, Body)
addCorner(RightPanel, 6)
addStroke(RightPanel, THEME.BorderSoft, 1)

local PreviewBox = create("Frame", {
	Size = UDim2.new(1, -14, 0.65, 0),
	Position = UDim2.fromOffset(7, 7),
	BackgroundColor3 = THEME.BgInput,
	BorderSizePixel = 0,
	ClipsDescendants = true,
}, RightPanel)
addCorner(PreviewBox, 6)
addStroke(PreviewBox, THEME.Border, 1)

local PreviewBgGrad = create("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, THEME.PreviewTop or Color3.fromRGB(34, 18, 24)),
		ColorSequenceKeypoint.new(0.65, THEME.BgPanel),
		ColorSequenceKeypoint.new(1, THEME.BgMain),
	}),
}, PreviewBox)

local FloorGlow = create("Frame", {
	Size = UDim2.new(0.6, 0, 0, 16),
	Position = UDim2.new(0.2, 0, 1, -46),
	BackgroundColor3 = THEME.Accent,
	BackgroundTransparency = 0.82,
	BorderSizePixel = 0,
	ZIndex = 2,
}, PreviewBox)
addCorner(FloorGlow, 8)
create("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, FloorGlow)

local Viewport = create("ViewportFrame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(224, 218, 226),
	LightColor = Color3.fromRGB(255, 255, 255),
	LightDirection = Vector3.new(0.35, -0.45, 0.90),
	ZIndex = 3,
}, PreviewBox)

addCorner(Viewport, 6)
local PreviewWorld = create("WorldModel", {}, Viewport)
local PreviewCam = create("Camera", { FieldOfView = CONFIG.PreviewFOV }, Viewport)
Viewport.CurrentCamera = PreviewCam

local render3DPreview
local function setupPreview3D()
	local Lbl3DState = create("TextLabel", {
		Size = UDim2.new(1, -90, 0, 14),
		Position = UDim2.new(0, 9, 1, -22),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "",
		TextColor3 = THEME.TextMuted,
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 6,
	}, PreviewBox)

	local PoseBar = create("Frame", {
		Size = UDim2.new(0, 164, 0, 18),
		Position = UDim2.new(1, -172, 0, 8),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, PreviewBox)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, PoseBar)

	local poseButtons = {}
	local function makePoseButton(key, label, order)
		local b = create("TextButton", {
			Size = UDim2.fromOffset(38, 18),
			BackgroundColor3 = THEME.BgCard,
			Font = Enum.Font.GothamMedium,
			Text = label,
			TextColor3 = THEME.TextMuted,
			TextSize = 9,
			AutoButtonColor = false,
			LayoutOrder = order,
			ZIndex = 7,
		}, PoseBar)
		addCorner(b, 3)
		addStroke(b, THEME.BorderSoft, 1)
		poseButtons[key] = b
		return b
	end
	makePoseButton("Idle", "IDLE", 1)
	makePoseButton("Walk", "WALK", 2)
	makePoseButton("Run", "RUN", 3)
	makePoseButton("Spin", "SPIN", 4)

	local PreviewOverlay = create("Frame", {
		Size = UDim2.fromOffset(190, 80),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		ZIndex = 8,
	}, PreviewBox)

	local PreviewRing = create("Frame", {
		Size = UDim2.fromOffset(30, 30),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		BackgroundTransparency = 1,
		ZIndex = 9,
	}, PreviewOverlay)
	addCorner(PreviewRing, 15)
	local PreviewRingStroke = addStroke(PreviewRing, Color3.new(1, 1, 1), 3)
	local PreviewRingGradient = create("UIGradient", {
		Color = ColorSequence.new(THEME.AccentHover, THEME.AccentHover),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.65, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, PreviewRingStroke)

	local PreviewMsg = create("TextLabel", {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "Select a skin",
		TextColor3 = THEME.TextMuted,
		TextSize = 11,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 9,
	}, PreviewOverlay)

	local RetryBtn = create("TextButton", {
		Size = UDim2.fromOffset(60, 18),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -6),
		BackgroundColor3 = THEME.AccentDark,
		Font = Enum.Font.GothamMedium,
		Text = "RETRY",
		TextColor3 = THEME.AccentHover,
		TextSize = 9,
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 8,
	}, PreviewBox)
	addCorner(RetryBtn, 9)
	addStroke(RetryBtn, THEME.Accent, 1)

	local previewRequestId = 0
	local previewStatus = "idle"
	local previewModel = nil
	local previewFrameDims = nil
	local previewFitDist, previewCamY, previewFrontYaw = 8, 0.3, CONFIG.PreviewDefaultYaw
	local previewYaw, previewPitch, previewZoom = CONFIG.PreviewDefaultYaw, 0.08, 1
	local targetYaw, targetPitch, targetZoom = previewYaw, previewPitch, 1
	local previewAutoSpin = false
	local previewLastInteract = 0
	local previewHover = false
	local isDragging, dragLastPos, dragStartPos = false, Vector2.zero, Vector2.zero
	local lastTapTime = 0
	local previewAnimator = nil
	local previewPoseIds = {}
	local previewPoseTracks = {}
	local previewPoseAnims = {}
	local previewPose = "Idle"

	local function refreshPoseButtons()
		for key, b in pairs(poseButtons) do
			local available = (key == "Spin") or (previewPoseIds[key] ~= nil)
			b.Visible = available and previewModel ~= nil
			local active = (key == "Spin" and previewAutoSpin) or (key ~= "Spin" and previewPose == key)
			b.BackgroundColor3 = active and THEME.Accent or THEME.BgCard
			b.TextColor3 = active and THEME.TextDark or THEME.TextMuted
			local st = b:FindFirstChildOfClass("UIStroke")
			if st then st.Color = active and THEME.AccentHover or THEME.BorderSoft end
		end
	end

	local function setPreviewStatus(kind, text)
		previewStatus = kind
		pcall(function() PreviewOverlay.Visible = (kind == "loading" or kind == "error" or kind == "idle") end)
		pcall(function() PreviewRing.Visible = (kind == "loading") end)
		pcall(function()
			PreviewMsg.Text = text or ""
			PreviewMsg.TextColor3 = (kind == "error") and THEME.AccentHover or THEME.TextMuted
			PreviewMsg.Position = UDim2.fromOffset(0, kind == "loading" and 40 or 20)
		end)
		pcall(function() RetryBtn.Visible = (kind == "error" or kind == "fallback") end)
		pcall(function()
			if kind == "fallback" then
				Lbl3DState.Text = "Showing the character's base model"
			elseif kind == "error" then
				Lbl3DState.Text = "The model could not be loaded"
			else
				Lbl3DState.Text = ""
			end
		end)
		pcall(refreshPoseButtons)
	end

	local function stopPreviewIdle()
		for _, tr in pairs(previewPoseTracks) do
			pcall(function()
				tr:Stop(0)
				tr:Destroy()
			end)
		end
		for _, an in pairs(previewPoseAnims) do
			pcall(function() an:Destroy() end)
		end
		table.clear(previewPoseTracks)
		table.clear(previewPoseAnims)
		previewIdleTrack = nil
		previewAnimator = nil
	end

	local function setPreviewPose(name)
		local animator = previewAnimator
		local id = previewPoseIds[name]
		if not animator or not id then return end

		local tr = previewPoseTracks[name]
		if not tr then
			local an = Instance.new("Animation")
			an.AnimationId = id
			local ok, loaded = pcall(function() return animator:LoadAnimation(an) end)
			if not ok or not loaded then
				an:Destroy()
				return
			end
			loaded.Looped = true
			loaded.Priority = Enum.AnimationPriority.Action
			previewPoseTracks[name] = loaded
			previewPoseAnims[name] = an
			tr = loaded
		end

		if previewIdleTrack and previewIdleTrack ~= tr then
			pcall(function() previewIdleTrack:Stop(0.2) end)
		end
		pcall(function()
			tr:Play(previewIdleTrack and 0.2 or 0)
			tr:AdjustSpeed(menuOpen and 1 or 0)
		end)
		previewIdleTrack = tr
		previewPose = name
		refreshPoseButtons()
	end

	for key, b in pairs(poseButtons) do
		b.MouseButton1Click:Connect(function()
			pulseButton(b)
			if key == "Spin" then
				previewAutoSpin = not previewAutoSpin
				previewLastInteract = 0
				refreshPoseButtons()
			else
				setPreviewPose(key)
			end
		end)
	end

	RetryBtn.MouseButton1Click:Connect(function()
		pulseButton(RetryBtn)
		if State.SelectedSkin and render3DPreview then
			render3DPreview(State.SelectedSkin, true)
		end
	end)

	local PREVIEW_STRIP_CLASSES = {
		Script = true, LocalScript = true, Sound = true, AudioPlayer = true,
		ParticleEmitter = true, Trail = true, Beam = true, Fire = true,
		Smoke = true, Sparkles = true, Camera = true,
	}

	local BOUND_IGNORE_TOKENS = {
		"hitbox", "hurtbox", "collision", "bounding", "camerarig", "camera",
	}

	local CORE_LIMB_NAMES = {
		Head = true, Torso = true, UpperTorso = true, LowerTorso = true,
		["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
		LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
		RightUpperArm = true, RightLowerArm = true, RightHand = true,
		LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
		RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
	}

	local function shouldIgnoreBoundPart(part)
		if part.Name == "HumanoidRootPart" then return true end
		if part.Transparency >= 0.95 then return true end
		if part.Size.Magnitude > 45 then return true end
		local nl = part.Name:lower()
		for i = 1, #BOUND_IGNORE_TOKENS do
			if nl:find(BOUND_IGNORE_TOKENS[i], 1, true) then
				return true
			end
		end
		return false
	end

	local function collectConnectedParts(root, model)
		local adj = {}
		local function link(p0, p1)
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				adj[p0] = adj[p0] or {}
				adj[p1] = adj[p1] or {}
				table.insert(adj[p0], p1)
				table.insert(adj[p1], p0)
			end
		end
		for _, d in ipairs(model:GetDescendants()) do
			local cn = d.ClassName
			if cn == "Motor6D" or cn == "Weld" or cn == "WeldConstraint" then
				link(d.Part0, d.Part1)
			elseif cn == "RigidConstraint" then
				link(d.Attachment0 and d.Attachment0.Parent, d.Attachment1 and d.Attachment1.Parent)
			end
		end
		local connected = {}
		if not root then return connected end
		local queue, head = { root }, 1
		connected[root] = true
		while head <= #queue do
			local cur = queue[head]
			head += 1
			local nbrs = adj[cur]
			if nbrs then
				for i = 1, #nbrs do
					local nxt = nbrs[i]
					if not connected[nxt] then
						connected[nxt] = true
						table.insert(queue, nxt)
					end
				end
			end
		end
		return connected
	end

	local function partWorldExtents(d)
		local cf, sz = d.CFrame, d.Size
		local r, u, f = cf.RightVector * (sz.X * 0.5), cf.UpVector * (sz.Y * 0.5), cf.LookVector * (sz.Z * 0.5)
		return Vector3.new(
			math.abs(r.X) + math.abs(u.X) + math.abs(f.X),
			math.abs(r.Y) + math.abs(u.Y) + math.abs(f.Y),
			math.abs(r.Z) + math.abs(u.Z) + math.abs(f.Z)
		), cf.Position
	end

	local function computePreviewBounds(model, connected, root)
		local fMin, fMax = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		local cMin, cMax = fMin, fMax
		local fullFound, coreFound = false, false
		local hasConnected = connected and next(connected) ~= nil
		local rootPos = root and root.Position or Vector3.zero

		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and not shouldIgnoreBoundPart(d) then
				local isConn = (not hasConnected) or connected[d] == true
				if isConn or (d.Position - rootPos).Magnitude <= 16 then
					local ext, p = partWorldExtents(d)
					local lo, hi = p - ext, p + ext
					fMin = Vector3.new(math.min(fMin.X, lo.X), math.min(fMin.Y, lo.Y), math.min(fMin.Z, lo.Z))
					fMax = Vector3.new(math.max(fMax.X, hi.X), math.max(fMax.Y, hi.Y), math.max(fMax.Z, hi.Z))
					fullFound = true
					if CORE_LIMB_NAMES[d.Name] then
						cMin = Vector3.new(math.min(cMin.X, lo.X), math.min(cMin.Y, lo.Y), math.min(cMin.Z, lo.Z))
						cMax = Vector3.new(math.max(cMax.X, hi.X), math.max(cMax.Y, hi.Y), math.max(cMax.Z, hi.Z))
						coreFound = true
					end
				end
			end
		end

		if not fullFound then
			local bcf, bsz = model:GetBoundingBox()
			return bcf.Position, bsz.X, bsz.Y, bsz.Z, bcf.Position.Y - bsz.Y * 0.5
		end

		local fullCenter, fullSize = (fMin + fMax) * 0.5, fMax - fMin
		if coreFound then
			local coreCenter, coreSize = (cMin + cMax) * 0.5, cMax - cMin
			local cx = coreCenter.X * 0.78 + fullCenter.X * 0.22
			local cz = coreCenter.Z * 0.78 + fullCenter.Z * 0.22
			local cy = fullCenter.Y
			if fullSize.Y > coreSize.Y * 1.40 then
				cy = coreCenter.Y * 0.65 + fullCenter.Y * 0.35
			end
			local w = math.min(fullSize.X, math.max(coreSize.X * 1.55, coreSize.X + 1.5))
			local h = math.min(fullSize.Y, math.max(coreSize.Y * 1.40, coreSize.Y + 1.5))
			local d = math.min(fullSize.Z, math.max(coreSize.Z * 1.75, coreSize.Z + 1.5))
			return Vector3.new(cx, cy, cz), w, h, d, fMin.Y
		end
		return fullCenter, fullSize.X, fullSize.Y, fullSize.Z, fMin.Y
	end

	local function heroDistance(frameW, frameH, frameD, fov, aspect)
		local halfTan = math.tan(math.rad(fov) * 0.5)
		if halfTan <= 0 then return 8 end
		local halfH, halfW, halfD = math.max(frameH, 1) * 0.5, math.max(frameW, 1) * 0.5, math.max(frameD, 0.5) * 0.5
		local distH = (halfH / halfTan) * 1.10 + halfD * 0.30
		local distW = (halfW / (halfTan * math.max(aspect, 0.55))) * 1.14 + halfD * 0.30
		return math.clamp(math.max(distH, distW), 3.2, 28)
	end

	local function getViewportAspect()
		local absSize = Viewport.AbsoluteSize
		if absSize.X > 10 and absSize.Y > 10 then
			return absSize.X / absSize.Y
		end
		return 1.25
	end

	local function ensureRigAnimator(rig)
		local hum = rig:FindFirstChildOfClass("Humanoid")
		if not hum then
			hum = Instance.new("Humanoid")
			hum.Parent = rig
		end
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.PlatformStand = true
		hum.AutoRotate = false
		hum.EvaluateStateMachine = false
		local animator = hum:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = hum
		end
		return animator
	end

	local function preparePreviewClone(skinData, forceRetry)
		local rig, lifeModel, isFallback = getSkinRig3D(skinData, {
			ForceRetry = forceRetry == true,
			Timeout = CONFIG.PreviewTimeout,
			AllowBaseFallback = true,
		})
		if not rig then return nil end

		local okClone, clone = pcall(function() return rig:Clone() end)
		if not okClone or not clone then return nil end

		local mergedCfg = getMergedConfigForSkin(skinData.Category, skinData.SourceCharName, skinData.Folder or skinData.Config)

		if RigBuilderMod and type(RigBuilderMod.SanitizeRig) == "function" then
			pcall(RigBuilderMod.SanitizeRig, clone)
		end
		if lifeModel then
			applyLifeAppearanceSafe(clone, lifeModel)
		end
		if isNarratorSkin(skinData) then
			purgeNarratorVoidstarFromRig(clone)
		elseif skinData.CharName == "Noli" and not clone:FindFirstChild("Voidstar") then
			pcall(attachNoliVoidstarToRig, clone, mergedCfg, skinData)
		end
		if RigBuilderMod and type(RigBuilderMod.ApplyExpression) == "function" then
			pcall(RigBuilderMod.ApplyExpression, clone, mergedCfg)
		end
		pcall(Yourself.Apply, clone, skinData)
		pcall(fixGreenbeltHeadband, clone, skinData)

		IO.PurgeDefaultWeapon(clone, skinData)

		local root = getRigRootPart(clone)
		if not root then
			clone:Destroy()
			return nil
		end
		local connected = collectConnectedParts(root, clone)

		for _, d in ipairs(clone:GetDescendants()) do
			if PREVIEW_STRIP_CLASSES[d.ClassName] then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
				d.Anchored = (d == root) or not connected[d]
			end
		end

		if root:IsA("BasePart") then
			root.PivotOffset = CFrame.new()
		end
		clone.PrimaryPart = root
		clone.WorldPivot = CFrame.new()
		return clone, mergedCfg, isFallback == true, root, connected
	end

	local function applyPreviewCamera()
		if not previewModel then return end
		local dist = previewFitDist * previewZoom
		local cp, sp = math.cos(previewPitch), math.sin(previewPitch)
		local pos = Vector3.new(
			math.sin(previewYaw) * cp * dist,
			previewCamY + sp * dist,
			math.cos(previewYaw) * cp * dist
		)
		PreviewCam.CFrame = CFrame.lookAt(pos, Vector3.zero)
	end

	local function resetPreviewView()
		targetYaw = previewFrontYaw
		targetPitch = 0.08
		targetZoom = 1
		previewLastInteract = os.clock()
	end

	PreviewBox.MouseEnter:Connect(function() previewHover = true end)
	PreviewBox.MouseLeave:Connect(function() previewHover = false end)

	PreviewBox.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = true
			dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
			dragLastPos = dragStartPos
			previewLastInteract = os.clock()
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local cur = Vector2.new(input.Position.X, input.Position.Y)
			local delta = cur - dragLastPos
			dragLastPos = cur
			targetYaw -= delta.X * 0.012
			targetPitch = math.clamp(targetPitch + delta.Y * 0.006, -0.35, 0.75)
			previewLastInteract = os.clock()
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and previewHover and menuOpen then
			targetZoom = math.clamp(targetZoom - input.Position.Z * 0.09, 0.55, 1.6)
			previewLastInteract = os.clock()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if isDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			isDragging = false
			local moved = (Vector2.new(input.Position.X, input.Position.Y) - dragStartPos).Magnitude
			if moved < 6 then
				local now = os.clock()
				if now - lastTapTime < 0.32 then
					resetPreviewView()
					lastTapTime = 0
				else
					lastTapTime = now
				end
			end
		end
	end)

	local pinchBaseZoom = 1
	UserInputService.TouchPinch:Connect(function(positions, scale, _, state)
		if not menuOpen or not previewModel or not positions[1] then return end
		if state == Enum.UserInputState.Begin then
			pinchBaseZoom = targetZoom
		elseif scale > 0 then
			targetZoom = math.clamp(pinchBaseZoom / scale, 0.55, 1.6)
			previewLastInteract = os.clock()
		end
	end)

	local stepConn = nil
	local function onPreviewStep(dt)
		if PreviewRing.Visible then
			PreviewRingGradient.Rotation = (os.clock() * 420) % 360
		end
		if not previewModel then return end
		if previewAutoSpin and not isDragging and (os.clock() - previewLastInteract) > 1.2 then
			targetYaw += dt * 0.7
		end
		local dy, dp, dz = targetYaw - previewYaw, targetPitch - previewPitch, targetZoom - previewZoom
		if math.abs(dy) < 0.0004 and math.abs(dp) < 0.0004 and math.abs(dz) < 0.0004 then return end
		local a = 1 - math.exp(-dt * 13)
		previewYaw += dy * a
		previewPitch += dp * a
		previewZoom += dz * a
		applyPreviewCamera()
	end

	function P3D.SetActive(on)
		if on and menuOpen and not stepConn then
			stepConn = RunService.RenderStepped:Connect(onPreviewStep)
		elseif (not on or not menuOpen) and stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end

	function P3D.Suspend()
		P3D.SetActive(false)
		previewRequestId += 1
		stopPreviewIdle()
		PreviewWorld:ClearAllChildren()
		previewModel = nil
		previewFrameDims = nil
		Viewport.Visible = false
		Viewport.ImageTransparency = 1
	end

	function P3D.Resume()
		Viewport.Visible = true
		if State.SelectedSkin and not previewModel then
			render3DPreview(State.SelectedSkin, false)
		end
	end

	Viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if menuOpen and previewModel and previewFrameDims then
			previewFitDist = heroDistance(previewFrameDims.w, previewFrameDims.h, previewFrameDims.d, PreviewCam.FieldOfView, getViewportAspect())
			applyPreviewCamera()
		end
	end)

	render3DPreview = function(skinData, forceRetry)
		previewRequestId += 1
		local myReq = previewRequestId

		stopPreviewIdle()
		PreviewWorld:ClearAllChildren()
		previewModel = nil
		previewFrameDims = nil
		Viewport.ImageTransparency = 1

		if not skinData then
			setPreviewStatus("idle", "Select a skin")
			return
		end
		if not menuOpen then
			Viewport.Visible = false
			return
		end
		Viewport.Visible = true
		setPreviewStatus("loading", "Loading 3D model...")

		local function stale()
			return (not menuOpen) or myReq ~= previewRequestId or State.SelectedSkin ~= skinData
		end

		task.delay(CONFIG.PreviewTimeout + 3, function()
			if menuOpen and myReq == previewRequestId and previewStatus == "loading" then
				setPreviewStatus("error", "Timed out loading this model")
			end
		end)

		task.spawn(function()
			task.wait(0.03)
			if stale() then return end

			local okRun = pcall(function()
				local okPrep, prepRes = callWithTimeout(function()
					local c, mc, fb, rt, cn = preparePreviewClone(skinData, forceRetry == true)
					return { c, mc, fb, rt, cn }
				end, CONFIG.PreviewTimeout + 1.5)
				local clone, mergedCfg, isFallback, root, connected
				if okPrep and type(prepRes) == "table" then
					clone, mergedCfg, isFallback, root, connected = prepRes[1], prepRes[2], prepRes[3], prepRes[4], prepRes[5]
				end
				if stale() then
					if clone then clone:Destroy() end
					return
				end
				if not clone then
					local why = State.RigReason[skinData.Category .. "/" .. skinData.SourceCharName .. "/" .. skinData.Id]
					setPreviewStatus("error", "No 3D model available" .. (why and ("\n[" .. why .. "]") or ""))
					return
				end

				clone.Parent = PreviewWorld
				pcall(function() clone:PivotTo(CFrame.new()) end)

				previewFrontYaw = CONFIG.PreviewDefaultYaw
				local orient = clone:FindFirstChild("HumanoidRootPart") or clone:FindFirstChild("Torso")
					or clone:FindFirstChild("UpperTorso") or root
				if orient and orient:IsA("BasePart") then
					local lv = orient.CFrame.LookVector
					if math.abs(lv.X) > 0.01 or math.abs(lv.Z) > 0.01 then
						previewFrontYaw = math.atan2(lv.X, lv.Z)
					end
				end

				table.clear(previewPoseIds)
				local anims = mergedCfg and mergedCfg.Animations
				if type(anims) == "table" then
					for _, key in ipairs({ "Idle", "Walk", "Run" }) do
						previewPoseIds[key] = normalizeAssetId(anims[key])
					end
				end
				previewPoseIds.Idle = previewPoseIds.Idle or CONFIG.PreviewIdleFallback

				previewAnimator = ensureRigAnimator(clone)
				local keep = previewPose
				local startPose = ((keep == "Walk" or keep == "Run") and previewPoseIds[keep]) and keep or "Idle"
				previewPose = nil
				setPreviewPose(startPose)

				task.wait(0.08)
				if stale() then
					clone:Destroy()
					return
				end

				local center, fw, fh, fd, feetY = computePreviewBounds(clone, connected, root)
				if center.Magnitude ~= center.Magnitude then
					center, fw, fh, fd, feetY = Vector3.zero, 4.2, 5.5, 2.2, -2.75
				end
				pcall(function() clone:PivotTo(CFrame.new(-center)) end)
				previewFrameDims = { w = fw, h = fh, d = fd }
				previewFitDist = heroDistance(fw, fh, fd, PreviewCam.FieldOfView, getViewportAspect())
				previewCamY = math.clamp(fh * 0.05, 0.15, 0.7)

				local floorY = (feetY - center.Y) - 0.06
				local span = math.clamp(math.max(fw, fd) * 1.7, 4.5, 11)
				local disc = Instance.new("Part")
				disc.Name = "Floor"
				disc.Shape = Enum.PartType.Cylinder
				disc.Size = Vector3.new(0.18, span, span)
				disc.CFrame = CFrame.new(0, floorY - 0.09, 0) * CFrame.Angles(0, 0, math.rad(90))
				disc.Anchored, disc.CanCollide, disc.CanQuery, disc.CanTouch = true, false, false, false
				disc.Material = Enum.Material.SmoothPlastic
				disc.Color = Color3.fromRGB(20, 15, 22)
				disc.Parent = PreviewWorld
				local ring = disc:Clone()
				ring.Name = "FloorRing"
				ring.Size = Vector3.new(0.1, span * 1.1, span * 1.1)
				ring.CFrame = CFrame.new(0, floorY - 0.15, 0) * CFrame.Angles(0, 0, math.rad(90))
				ring.Material = Enum.Material.Neon
				ring.Color = THEME.Accent
				ring.Transparency = 0.5
				ring.Parent = PreviewWorld

				previewModel = clone
				previewYaw, previewPitch, previewZoom = previewFrontYaw + 0.5, 0.08, 1.15
				targetYaw, targetPitch, targetZoom = previewFrontYaw, 0.08, 1
				previewLastInteract = os.clock()
				applyPreviewCamera()

				tweenProp(Viewport, 0.28, { ImageTransparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				setPreviewStatus(isFallback and "fallback" or "ready", "")
			end)

			if not okRun and myReq == previewRequestId then
				setPreviewStatus("error", "Something went wrong loading this model")
			end
		end)
	end

	function P3D.ApplyTheme()
		Lbl3DState.TextColor3 = THEME.TextMuted
		PreviewRingGradient.Color = ColorSequence.new(THEME.AccentHover, THEME.AccentHover)
		PreviewMsg.TextColor3 = (previewStatus == "error") and THEME.AccentHover or THEME.TextMuted
		RetryBtn.BackgroundColor3 = THEME.AccentDark
		RetryBtn.TextColor3 = THEME.AccentHover
		local rSt = RetryBtn:FindFirstChildOfClass("UIStroke")
		if rSt then rSt.Color = THEME.Accent end
		refreshPoseButtons()
		local floorRing = PreviewWorld:FindFirstChild("FloorRing")
		if floorRing and floorRing:IsA("BasePart") then
			floorRing.Color = THEME.Accent
		end
	end

	setPreviewStatus("idle", "Select a skin")

end
setupPreview3D()

local ChasePreview = {
	Sound = nil,
	Playing = false,
	CurrentId = nil,
}

local function extractChaseFromTR(tr)
	if type(tr) ~= "table" then return nil, nil end
	local bestDist, bestId, bestVol = math.huge, nil, nil
	for k, v in pairs(tr) do
		local id = type(v) == "table" and normalizeAssetId(v.ID or v.SoundId) or normalizeAssetId(v)
		local vol = (type(v) == "table" and type(v.Volume) == "number") and v.Volume or nil
		if id then
			if type(v) == "table" and v.Chase == true then
				return id, vol
			end
			local dist = tonumber(k)
			if dist and dist < bestDist then
				bestDist, bestId, bestVol = dist, id, vol
			elseif not bestId then
				bestId, bestVol = id, vol
			end
		end
	end
	return bestId, bestVol
end

local function resolveChaseThemeForSkin(skinData)
	if not skinData then return nil, nil end
	if skinData._ChaseResolved then
		return skinData._ChaseId, skinData._ChaseVol
	end
	local id, vol = nil, nil
	local function tryCfg(cfg)
		if type(cfg) ~= "table" then return end
		local snds = cfg.Sounds
		if type(snds) ~= "table" then return end
		if snds.TerrorRadiusThemes then
			id, vol = extractChaseFromTR(snds.TerrorRadiusThemes)
		end
		if not id and snds.ChaseTheme then
			local ct = snds.ChaseTheme
			id = type(ct) == "table" and normalizeAssetId(ct.ID or ct.SoundId) or normalizeAssetId(ct)
			vol = (type(ct) == "table" and type(ct.Volume) == "number") and ct.Volume or nil
		end
	end
	local customId, customVol = CUSTOM_AUDIO.GetChaseAsset(skinData)
	if customId then
		id, vol = customId, customVol
	end
	if not id and isJasonM3OrM4(skinData) then
		local dex = getDexterChaseAudio()
		if dex then
			tryCfg({ Sounds = dex })
		end
	end
	if not id then
		tryCfg(skinData.Config)
	end
	if not id then
		local merged = getMergedConfigForSkin(skinData.Category, skinData.SourceCharName, skinData.Folder or skinData.Config)
		tryCfg(merged)
	end
	if not id then
		local baseCfg = safeRequire({ "Assets", skinData.Category, skinData.SourceCharName, "Config" })
		tryCfg(baseCfg)
	end
	skinData._ChaseResolved = true
	skinData._ChaseId = id
	skinData._ChaseVol = vol
	return id, vol
end

local BtnChaseTheme = create("TextButton", {
	Name = "BtnChaseTheme",
	Size = UDim2.fromOffset(92, 22),
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -8, 1, -8),
	BackgroundColor3 = THEME.BgCard,
	Font = Enum.Font.GothamMedium,
	Text = "▶ CHASE",
	TextColor3 = THEME.TextMain,
	TextSize = 10,
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 12,
}, PreviewBox)
addCorner(BtnChaseTheme, 11)
local BtnChaseThemeStroke = addStroke(BtnChaseTheme, THEME.Border, 1)

local function updateChaseButtonVisual()
	if not BtnChaseTheme then return end
	if ChasePreview.Playing then
		BtnChaseTheme.Text = "■ STOP"
		BtnChaseTheme.BackgroundColor3 = THEME.Accent
		BtnChaseTheme.TextColor3 = THEME.TextDark
		BtnChaseThemeStroke.Color = THEME.AccentHover
	else
		BtnChaseTheme.Text = "▶ CHASE"
		BtnChaseTheme.BackgroundColor3 = THEME.BgCard
		BtnChaseTheme.TextColor3 = THEME.TextMain
		BtnChaseThemeStroke.Color = THEME.Border
	end
end

local function stopChasePreview()
	ChasePreview.Playing = false
	ChasePreview.CurrentId = nil
	if ChasePreview.Sound then
		pcall(function() ChasePreview.Sound:Stop() end)
	end
	updateChaseButtonVisual()
end

local function playChasePreview(skinData)
	local id, vol = resolveChaseThemeForSkin(skinData)
	if not id then
		stopChasePreview()
		return false
	end
	if not ChasePreview.Sound or not ChasePreview.Sound.Parent then
		local s = Instance.new("Sound")
		s.Name = "__SkinChangerChasePreview"
		s.Looped = true
		s.Parent = SoundService
		ChasePreview.Sound = s
	end
	ChasePreview.Playing = true
	ChasePreview.CurrentId = id
	pcall(function()
		ChasePreview.Sound:Stop()
		ChasePreview.Sound.SoundId = id
		ChasePreview.Sound.Volume = math.clamp(vol or 0.7, 0.15, 1.5)
		ChasePreview.Sound:Play()
	end)
	updateChaseButtonVisual()
	task.delay(1.8, function()
		if ChasePreview.Playing and ChasePreview.CurrentId == id and ChasePreview.Sound and ChasePreview.Sound.Parent then
			if not ChasePreview.Sound.IsLoaded and ChasePreview.Sound.TimeLength == 0 then
				local baseCfg = skinData and safeRequire({ "Assets", skinData.Category, skinData.SourceCharName, "Config" })
				local fbId, fbVol = baseCfg and baseCfg.Sounds and extractChaseFromTR(baseCfg.Sounds.TerrorRadiusThemes) or nil, nil
				if fbId and fbId ~= id then
					ChasePreview.CurrentId = fbId
					pcall(function()
						ChasePreview.Sound:Stop()
						ChasePreview.Sound.SoundId = fbId
						ChasePreview.Sound.Volume = math.clamp(fbVol or 0.7, 0.15, 1.5)
						ChasePreview.Sound:Play()
					end)
					if UIHooks and UIHooks.SetStatus then
						UIHooks.SetStatus("Skin audio private on Roblox - playing base chase")
					end
				else
					stopChasePreview()
					if UIHooks and UIHooks.SetStatus then
						UIHooks.SetStatus("Audio blocked by Roblox (private asset)")
					end
				end
			end
		end
	end)
	return true
end

BtnChaseTheme.MouseButton1Click:Connect(function()
	pulseButton(BtnChaseTheme)
	if ChasePreview.Playing then
		stopChasePreview()
		if UIHooks and UIHooks.SetStatus then UIHooks.SetStatus("Chase theme stopped") end
	elseif State.SelectedSkin then
		if playChasePreview(State.SelectedSkin) then
			if UIHooks and UIHooks.SetStatus then UIHooks.SetStatus("Playing chase theme") end
		else
			if UIHooks and UIHooks.SetStatus then UIHooks.SetStatus("No chase theme found") end
		end
	end
end)

local InfoBox = create("Frame", {
	Size = UDim2.new(1, -12, 0.20, 0),
	Position = UDim2.new(0, 6, 0.65, 8),
	BackgroundTransparency = 1,
}, RightPanel)

local LblSkinName = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 20),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Select a skin",
	TextColor3 = THEME.TextMain,
	TextSize = 15,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, InfoBox)

local LblQuote = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.fromOffset(0, 21),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "",
	TextColor3 = THEME.TextMuted,
	TextSize = 10,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, InfoBox)

local LblStatus = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 14),
	Position = UDim2.new(0, 0, 1, -14),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Ready",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, InfoBox)

local ActionRow = create("Frame", {
	Size = UDim2.new(1, -12, 0, 34),
	Position = UDim2.new(0, 6, 1, -40),
	BackgroundTransparency = 1,
}, RightPanel)

local BtnApply = create("TextButton", {
	Size = UDim2.new(0.50, -3, 1, 0),
	BackgroundColor3 = THEME.Accent,
	Font = Enum.Font.GothamMedium,
	Text = "EQUIP",
	TextColor3 = THEME.TextDark,
	TextSize = 12,
	AutoButtonColor = false,
}, ActionRow)
addCorner(BtnApply, 4)
local BtnApplyStroke = addStroke(BtnApply, THEME.AccentHover, 1)
addStrokeHover(BtnApply, "TextMain")

local BtnReset = create("TextButton", {
	Size = UDim2.new(0.28, -3, 1, 0),
	Position = UDim2.new(0.72, 3, 0, 0),
	BackgroundColor3 = THEME.BgCard,
	Font = Enum.Font.GothamMedium,
	Text = "RESET",
	TextColor3 = THEME.AccentHover,
	TextSize = 11,
	AutoButtonColor = false,
}, ActionRow)
addCorner(BtnReset, 4)
local BtnResetStroke = addStroke(BtnReset, THEME.Border, 1)
addStrokeHover(BtnReset, "AccentHover")

local BtnFav = create("TextButton", {
	Size = UDim2.new(0.22, -6, 1, 0),
	Position = UDim2.new(0.5, 3, 0, 0),
	BackgroundColor3 = THEME.BgCard,
	Font = Enum.Font.GothamMedium,
	Text = "☆",
	TextColor3 = THEME.TextMuted,
	TextSize = 17,
	AutoButtonColor = false,
}, ActionRow)
addCorner(BtnFav, 4)
addStroke(BtnFav, THEME.BorderSoft, 1)

function Fav.UpdateButton()
	local s = State.SelectedSkin
	local fav = s ~= nil and Fav.Is(s)
	BtnFav.Text = fav and "★" or "☆"
	BtnFav.TextColor3 = fav and THEME.Gold or THEME.TextMuted
	local st = BtnFav:FindFirstChildOfClass("UIStroke")
	if st then st.Color = fav and THEME.Gold or THEME.BorderSoft end
end

local function isSkinEquipped(skin)
	local eq = State.EquippedByChar[skin.CharName]
	return eq ~= nil and eq.Id == skin.Id and eq.SourceCharName == skin.SourceCharName
end

local function refreshEquippedBadges()
	for skin, ref in pairs(Fav.CardRefs) do
		if ref.Badge and ref.Badge.Parent then
			ref.Badge.Visible = isSkinEquipped(skin)
		end
	end
end

local function updateActionButtons()
	refreshEquippedBadges()
	local s = State.SelectedSkin
	if not s then BtnApply.Text = "EQUIP"; return end
	local eq = State.EquippedByChar[s.CharName]
	BtnApply.Text = (eq and eq.Id == s.Id and eq.SourceCharName == s.SourceCharName) and "EQUIPPED" or "EQUIP"
end

local function selectSkin(skinData)
	stopChasePreview()
	State.SelectedSkin = skinData
	LblSkinName.Text = skinData.Name
	LblQuote.Text = skinData.Quote or ""
	Fav.UpdateButton()
	if GameInv and GameInv.SyncFavorite then GameInv.SyncFavorite(skin, nowFav) end
	local okChase, chaseId = pcall(resolveChaseThemeForSkin, skinData)
	BtnChaseTheme.Visible = (okChase and chaseId ~= nil)
	updateChaseButtonVisual()
	render3DPreview(skinData)
	updateActionButtons()
end

local selectedCardStroke = nil
local charBtnRefs = {}

local function refreshSkinGrid()
	selectedCardStroke = nil
	table.clear(Fav.CardRefs)
	for _, c in ipairs(SkinGrid:GetChildren()) do
		if c.ClassName == "TextButton" then c:Destroy() end
	end

	local bucket = State.Index[State.ActiveTab]
	local charData = State.SelectedChar and bucket and bucket[State.SelectedChar]
	EmptyLabel.Visible = (State.ActiveTab == "Favorites" and next(State.Index.Favorites) == nil)
	if not charData then
		LblCount.Text = "0 skins"
		return
	end

	local query = State.SearchText:lower()
	local hasQuery = query ~= ""
	local shownCount = 0
	for idx, skin in ipairs(charData.Skins) do
		if not skin.__InventoryOnlyAlias and (not hasQuery or skin.NameLower:find(query, 1, true) or skin.IdLower:find(query, 1, true)) then
			shownCount += 1
			local isFav = Fav.Is(skin)
			local card = create("TextButton", {
				BackgroundColor3 = THEME.BgCard,
				Text = "",
				AutoButtonColor = false,
				LayoutOrder = isFav and (idx - 100000) or idx,
			}, SkinGrid)
			addCorner(card, 5)
			local isSel = (State.SelectedSkin == skin)
			local stroke = addStroke(card, isSel and THEME.AccentHover or THEME.BorderSoft, isSel and 1.5 or 1)
			if isSel then selectedCardStroke = stroke end

			local thumb = create("ImageLabel", {
				Size = UDim2.new(1, -4, 1, -4),
				Position = UDim2.fromOffset(2, 2),
				BackgroundColor3 = THEME.BgInput,
				Image = skin.Image,
				ScaleType = Enum.ScaleType.Crop,
			}, card)
			addCorner(thumb, 3)

			local nameBar = create("Frame", {
				Size = UDim2.new(1, 0, 0, 38),
				Position = UDim2.new(0, 0, 1, -38),
				BackgroundColor3 = Color3.new(0, 0, 0),
				BorderSizePixel = 0,
				ZIndex = 2,
			}, thumb)
			addCorner(nameBar, 3)
			create("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(1, 0.08),
				}),
			}, nameBar)

			create("TextLabel", {
				Size = UDim2.new(1, -8, 0, 16),
				Position = UDim2.new(0, 5, 1, -18),
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamMedium,
				Text = skin.Name,
				TextColor3 = THEME.TextMain,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 3,
			}, thumb)

			local badge = create("TextLabel", {
				Name = "EquippedBadge",
				Size = UDim2.fromOffset(56, 14),
				Position = UDim2.fromOffset(7, 7),
				BackgroundColor3 = THEME.Success,
				Font = Enum.Font.GothamMedium,
				Text = "EQUIPPED",
				TextColor3 = Color3.fromRGB(10, 30, 18),
				TextSize = 8,
				Visible = isSkinEquipped(skin),
				ZIndex = 5,
			}, card)
			addCorner(badge, 3)

			local starBtn = create("TextButton", {
				Name = "FavStar",
				Size = UDim2.fromOffset(22, 22),
				Position = UDim2.new(1, -28, 0, 6),
				BackgroundColor3 = THEME.BgMain,
				BackgroundTransparency = 0.3,
				Font = Enum.Font.GothamMedium,
				Text = isFav and "★" or "☆",
				TextColor3 = isFav and THEME.Gold or THEME.TextMuted,
				TextSize = 15,
				AutoButtonColor = false,
				ZIndex = 5,
			}, card)
			addCorner(starBtn, 4)
			Fav.CardRefs[skin] = { Card = card, Star = starBtn, Index = idx, Badge = badge }

			starBtn.MouseButton1Click:Connect(function()
				pulseButton(starBtn)
				Fav.Toggle(skin)
			end)

			if not IsMobile then
				card.MouseEnter:Connect(function()
					if State.SelectedSkin ~= skin then
						tweenProp(card, 0.12, { BackgroundColor3 = THEME.BgCardHover })
					end
				end)
				card.MouseLeave:Connect(function()
					tweenProp(card, 0.12, { BackgroundColor3 = THEME.BgCard })
				end)
			end

			card.MouseButton1Click:Connect(function()
				pulseButton(card)
				if selectedCardStroke and selectedCardStroke ~= stroke and selectedCardStroke.Parent then
					tweenProp(selectedCardStroke, 0.14, { Color = THEME.BorderSoft, Thickness = 1 })
				end
				selectedCardStroke = stroke
				tweenProp(stroke, 0.14, { Color = THEME.AccentHover, Thickness = 1.6 })
				selectSkin(skin)
			end)
		end
	end
	LblCount.Text = string.format("%d skin%s", shownCount, shownCount == 1 and "" or "s")
end

local function updateCharBtnHighlight(newName, prevName)
	local prevRef = prevName and charBtnRefs[prevName]
	if prevRef and prevRef.Btn.Parent then
		tweenProp(prevRef.Btn, 0.16, { BackgroundColor3 = THEME.BgCard })
		tweenProp(prevRef.Stroke, 0.16, { Color = THEME.BorderSoft, Thickness = 1 })
		prevRef.Label.TextColor3 = THEME.TextMuted
	end
	local curRef = newName and charBtnRefs[newName]
	if curRef and curRef.Btn.Parent then
		pulseButton(curRef.Btn)
		tweenProp(curRef.Btn, 0.16, { BackgroundColor3 = THEME.AccentDark })
		tweenProp(curRef.Stroke, 0.16, { Color = THEME.AccentHover, Thickness = 1.6 })
		curRef.Label.TextColor3 = THEME.TextMain
	end
end

local function refreshCharBar()
	table.clear(charBtnRefs)
	for _, c in ipairs(CharBar:GetChildren()) do
		if c.ClassName == "TextButton" then c:Destroy() end
	end

	local bucket = State.Index[State.ActiveTab]
	local names = {}
	for name in pairs(bucket) do table.insert(names, name) end
	table.sort(names)

	if not State.SelectedChar or not bucket[State.SelectedChar] then
		State.SelectedChar = names[1]
	end

	for _, name in ipairs(names) do
		local data = bucket[name]
		local isSel = (name == State.SelectedChar)
		local btn = create("TextButton", {
			Size = UDim2.fromOffset(54, 44),
			BackgroundColor3 = isSel and THEME.AccentDark or THEME.BgCard,
			Text = "",
			AutoButtonColor = false,
		}, CharBar)
		addCorner(btn, 4)
		local stroke = addStroke(btn, isSel and THEME.AccentHover or THEME.BorderSoft, isSel and 1.5 or 1)
		addStrokeHover(btn, "Accent", function() return State.SelectedChar == name end)

		create("ImageLabel", {
			Size = UDim2.fromOffset(28, 26),
			Position = UDim2.new(0.5, -14, 0, 2),
			BackgroundTransparency = 1,
			Image = data.Icon,
			ScaleType = Enum.ScaleType.Fit,
		}, btn)

		local lbl = create("TextLabel", {
			Size = UDim2.new(1, -4, 0, 14),
			Position = UDim2.new(0, 2, 1, -15),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = name,
			TextColor3 = isSel and THEME.TextMain or THEME.TextMuted,
			TextSize = 9,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, btn)

		charBtnRefs[name] = { Btn = btn, Stroke = stroke, Label = lbl }

		btn.MouseButton1Click:Connect(function()
			if State.SelectedChar == name then return end
			local prev = State.SelectedChar
			State.SelectedChar = name
			updateCharBtnHighlight(name, prev)
			refreshSkinGrid()
			Fav.SaveSettings()
		end)
	end

	refreshSkinGrid()
end

function Fav.UpdateTabLabel()
	local favIcon = TabFav:FindFirstChild("Icon")
	local favPrefix = (favIcon and favIcon.Visible) and "FAVS (%d)" or "★ FAVS (%d)"
	setTopBtnText(TabFav, string.format(favPrefix, State.FavoritesCount or 0))
end

function Fav.Toggle(skin)
	if not skin then return end
	local key = Fav.Key(skin)
	local nowFav = State.Favorites[key] ~= true
	State.Favorites[key] = nowFav or nil
	Fav.Save()
	Fav.Rebuild()
	Fav.UpdateTabLabel()
	Fav.UpdateButton()

	if State.ActiveTab == "Favorites" then
		local savedPos = SkinGrid.CanvasPosition
		refreshCharBar()
		task.spawn(function()
			RunService.Heartbeat:Wait()
			RunService.Heartbeat:Wait()
			if SkinGrid.Parent then SkinGrid.CanvasPosition = savedPos end
		end)
	else
		local ref = Fav.CardRefs[skin]
		if ref and ref.Card.Parent then
			ref.Star.Text = nowFav and "★" or "☆"
			ref.Star.TextColor3 = nowFav and THEME.Gold or THEME.TextMuted
			ref.Card.LayoutOrder = nowFav and (ref.Index - 100000) or ref.Index
		end
	end
	LblStatus.Text = nowFav and ("Added to favorites: " .. skin.Name) or ("Removed from favorites: " .. skin.Name)
end

local TabSettings = makeTopBtn("SETTINGS", 92, false, 4, "Settings", "settings")

local SettingsPanel = create("ScrollingFrame", {
	Name = "SettingsPanel",
	Size = UDim2.new(1, -16, 1, -58),
	Position = UDim2.fromOffset(8, 50),
	BackgroundColor3 = THEME.BgPanel,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = THEME.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Visible = false,
	ZIndex = 12,
}, MainFrame)
addCorner(SettingsPanel, 8)
local SettingsPanelStroke = addStroke(SettingsPanel, THEME.BorderSoft, 1)
create("UIPadding", {
	PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
	PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12),
}, SettingsPanel)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 8),
}, SettingsPanel)

local settingsThemeRefs = {}

local function makeSettingsCard(order, title, desc, height)
	local card = create("Frame", {
		Size = UDim2.new(1, 0, 0, height or 54),
		BackgroundColor3 = THEME.BgCard,
		LayoutOrder = order,
	}, SettingsPanel)
	addCorner(card, 8)
	local st = addStroke(card, THEME.BorderSoft, 1)

	local lblTitle = create("TextLabel", {
		Size = UDim2.new(1, -120, 0, 18),
		Position = UDim2.fromOffset(12, 8),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = title,
		TextColor3 = THEME.TextMain,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, card)

	local lblDesc = create("TextLabel", {
		Size = UDim2.new(1, -120, 0, 16),
		Position = UDim2.fromOffset(12, 27),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = desc,
		TextColor3 = THEME.TextMuted,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, card)

	table.insert(settingsThemeRefs, { Card = card, Stroke = st, Title = lblTitle, Desc = lblDesc })
	return card, lblTitle, lblDesc
end

local function makeToggleRow(order, title, desc, getVal, setVal)
	local card = makeSettingsCard(order, title, desc, 52)
	local btn = create("TextButton", {
		Size = UDim2.fromOffset(52, 26),
		Position = UDim2.new(1, -64, 0.5, -13),
		BackgroundColor3 = THEME.BgInput,
		Text = "",
		AutoButtonColor = false,
	}, card)
	addCorner(btn, 13)
	local st = addStroke(btn, THEME.BorderSoft, 1)

	local knob = create("Frame", {
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.fromOffset(3, 3),
		BackgroundColor3 = THEME.TextMain,
		BorderSizePixel = 0,
	}, btn)
	addCorner(knob, 10)

	local function render(instant)
		local on = getVal() == true
		local targetBg = on and THEME.Accent or THEME.BgInput
		local targetPos = on and UDim2.fromOffset(29, 3) or UDim2.fromOffset(3, 3)
		st.Color = on and THEME.AccentHover or THEME.BorderSoft
		if instant then
			btn.BackgroundColor3 = targetBg
			knob.Position = targetPos
		else
			tweenProp(btn, 0.14, { BackgroundColor3 = targetBg })
			tweenProp(knob, 0.14, { Position = targetPos })
		end
	end
	render(true)

	btn.MouseButton1Click:Connect(function()
		setVal(not (getVal() == true))
		render(false)
		Fav.SaveSettings()
	end)

	table.insert(settingsThemeRefs, { ToggleRender = render, Knob = knob })
	return render
end

makeToggleRow(
	1,
	"Suppress Notifications",
	"Hides 'Received Skin' popups triggered by the native inventory",
	function() return State.Settings.SuppressNotifications end,
	function(v) State.Settings.SuppressNotifications = v end
)

makeToggleRow(
	2,
	"Enable Cutscenes",
	"Replaces Intro & Outro cutscene animations, audio, and backgrounds",
	function() return State.Settings.EnableCutscenes end,
	function(v) State.Settings.EnableCutscenes = v end
)

do
	local card = makeSettingsCard(3, "Voiceline Volume", "Adjusts custom skin voiceline volume (0% - 200%)", 68)
	local valLbl = create("TextLabel", {
		Size = UDim2.fromOffset(54, 18),
		Position = UDim2.new(1, -66, 0, 8),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = tostring(math.floor(State.Settings.VoicelineVolume * 100 + 0.5)) .. "%",
		TextColor3 = THEME.AccentHover,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, card)

	local track = create("TextButton", {
		Size = UDim2.new(1, -24, 0, 12),
		Position = UDim2.fromOffset(12, 46),
		BackgroundColor3 = THEME.BgInput,
		Text = "",
		AutoButtonColor = false,
	}, card)
	addCorner(track, 6)
	local trackSt = addStroke(track, THEME.BorderSoft, 1)

	local fill = create("Frame", {
		Size = UDim2.fromScale(math.clamp(State.Settings.VoicelineVolume / 2, 0, 1), 1),
		BackgroundColor3 = THEME.Accent,
		BorderSizePixel = 0,
	}, track)
	addCorner(fill, 6)

	local draggingVol = false
	local function applyVolFromX(absX)
		local w = math.max(1, track.AbsoluteSize.X)
		local pct = math.clamp((absX - track.AbsolutePosition.X) / w, 0, 1)
		local vol = math.floor(pct * 200 + 0.5) / 100
		State.Settings.VoicelineVolume = vol
		fill.Size = UDim2.fromScale(pct, 1)
		valLbl.Text = tostring(math.floor(vol * 100 + 0.5)) .. "%"
		if State.VoicelineSound and State.VoicelineSound.IsPlaying then
			pcall(function() State.VoicelineSound.Volume = math.clamp(1.25 * vol, 0, 2.5) end)
		end
	end

	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingVol = true
			applyVolFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if draggingVol and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			applyVolFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if draggingVol and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			draggingVol = false
			Fav.SaveSettings()
		end
	end)

	table.insert(settingsThemeRefs, { SliderTrack = track, SliderStroke = trackSt, SliderFill = fill, SliderVal = valLbl })
end

makeToggleRow(
	4,
	"Compact Mode",
	"Shrinks window size and spacing (ideal for mobile or smaller screens)",
	function() return State.Settings.CompactMode end,
	function(v) applyCompactLayout(v, true) end
)

makeToggleRow(
	5,
	"Multi-Tap Hide UI",
	"Hide or show the entire UI with consecutive 3-finger taps on screen",
	function() return State.Settings.MultiTapHideEnabled end,
	function(v)
		State.Settings.MultiTapHideEnabled = v
		if not v and uiHidden then setUIHidden(false) end
		Fav.SaveSettings()
	end
)

do
	local card = makeSettingsCard(6, "Consecutive Taps", "Number of rapid 3-finger taps required to hide/show the UI", 54)
	local row = create("Frame", {
		Size = UDim2.fromOffset(132, 28),
		Position = UDim2.new(1, -144, 0.5, -14),
		BackgroundTransparency = 1,
	}, card)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 4),
	}, row)
	local tapBtns = {}
	local function refreshTapBtns()
		local cur = State.Settings.MultiTapHideCount or 3
		for n, ref in pairs(tapBtns) do
			local act = (n == cur)
			ref.Btn.BackgroundColor3 = act and THEME.Accent or THEME.BgInput
			ref.Btn.TextColor3 = act and THEME.TextDark or THEME.TextMuted
			ref.St.Color = act and THEME.AccentHover or THEME.BorderSoft
		end
	end
	for _, n in ipairs({ 2, 3, 4, 5 }) do
		local b = create("TextButton", {
			Size = UDim2.fromOffset(29, 26),
			BackgroundColor3 = THEME.BgInput,
			Font = Enum.Font.GothamMedium,
			Text = tostring(n) .. "x",
			TextColor3 = THEME.TextMuted,
			TextSize = 10,
			AutoButtonColor = false,
		}, row)
		addCorner(b, 5)
		local st = addStroke(b, THEME.BorderSoft, 1)
		tapBtns[n] = { Btn = b, St = st }
		b.MouseButton1Click:Connect(function()
			State.Settings.MultiTapHideCount = n
			refreshTapBtns()
			Fav.SaveSettings()
		end)
	end
	refreshTapBtns()
end

do
	local card = makeSettingsCard(7, "Lite / Full Mode", "Switches to Lite Mode without restarting (RightShift or FULL UI returns)", 54)
	local btnLiteSwitch = create("TextButton", {
		Size = UDim2.fromOffset(104, 28),
		Position = UDim2.new(1, -116, 0.5, -14),
		BackgroundColor3 = THEME.Accent,
		Font = Enum.Font.GothamMedium,
		Text = "SWITCH TO LITE",
		TextColor3 = THEME.TextDark,
		TextSize = 10,
		AutoButtonColor = false,
	}, card)
	addCorner(btnLiteSwitch, 6)
	local st = addStroke(btnLiteSwitch, THEME.AccentHover, 1)
	btnLiteSwitch.MouseButton1Click:Connect(function()
		if UIHooks and UIHooks.StopChasePreview then UIHooks.StopChasePreview() end
		if P3D.Suspend then P3D.Suspend() end
		if P3D.SetActive then P3D.SetActive(false) end
		runLiteMode(true)
	end)
	table.insert(settingsThemeRefs, { ActionBtn = btnLiteSwitch, ActionStroke = st })
end

do
	local card = makeSettingsCard(8, "Window Position & Size", "Drag the top bar to move or the ◢ corner to resize", 54)
	local btnResetWin = create("TextButton", {
		Size = UDim2.fromOffset(104, 28),
		Position = UDim2.new(1, -116, 0.5, -14),
		BackgroundColor3 = THEME.BgInput,
		Font = Enum.Font.GothamMedium,
		Text = "RESET",
		TextColor3 = THEME.TextMain,
		TextSize = 10,
		AutoButtonColor = false,
	}, card)
	addCorner(btnResetWin, 6)
	local st = addStroke(btnResetWin, THEME.BorderSoft, 1)
	btnResetWin.MouseButton1Click:Connect(function()
		State.Settings.WindowX = nil
		State.Settings.WindowY = nil
		State.Settings.WindowW = nil
		State.Settings.WindowH = nil
		local dx, dy, dw, dh = getDefaultWindowRect(State.Settings.CompactMode)
		computeWindowUDims(dx, dy, dw, dh)
		tweenProp(MainFrame, 0.18, { Size = openSize, Position = openPos })
		Fav.SaveSettings()
	end)
	table.insert(settingsThemeRefs, { SecondaryBtn = btnResetWin, SecondaryStroke = st })
end

local refreshDiagnostics
do
	local card = makeSettingsCard(9, "Diagnostics", "Skins that failed to load and their error reasons", 184)
	local countLbl = create("TextLabel", {
		Size = UDim2.fromOffset(90, 18),
		Position = UDim2.new(1, -102, 0, 8),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "0 issues",
		TextColor3 = THEME.AccentHover,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, card)

	local logScroll = create("ScrollingFrame", {
		Size = UDim2.new(1, -24, 0, 92),
		Position = UDim2.fromOffset(12, 48),
		BackgroundColor3 = THEME.BgInput,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.Accent,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BorderSizePixel = 0,
	}, card)
	addCorner(logScroll, 6)
	local logStroke = addStroke(logScroll, THEME.BorderSoft, 1)
	create("UIPadding", {
		PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
		PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
	}, logScroll)

	local logBox = create("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		Text = "No failed skins recorded.",
		TextColor3 = THEME.TextMuted,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, logScroll)

	local btnCopy = create("TextButton", {
		Size = UDim2.fromOffset(96, 26),
		Position = UDim2.new(0, 12, 1, -34),
		BackgroundColor3 = THEME.Accent,
		Font = Enum.Font.GothamMedium,
		Text = "COPY LOG",
		TextColor3 = THEME.TextDark,
		TextSize = 10,
		AutoButtonColor = false,
	}, card)
	addCorner(btnCopy, 6)
	local copySt = addStroke(btnCopy, THEME.AccentHover, 1)

	local btnRefresh = create("TextButton", {
		Size = UDim2.fromOffset(82, 26),
		Position = UDim2.new(0, 116, 1, -34),
		BackgroundColor3 = THEME.BgInput,
		Font = Enum.Font.GothamMedium,
		Text = "REFRESH",
		TextColor3 = THEME.TextMain,
		TextSize = 10,
		AutoButtonColor = false,
	}, card)
	addCorner(btnRefresh, 6)
	local refSt = addStroke(btnRefresh, THEME.BorderSoft, 1)

	local btnClear = create("TextButton", {
		Size = UDim2.fromOffset(74, 26),
		Position = UDim2.new(0, 206, 1, -34),
		BackgroundColor3 = THEME.BgInput,
		Font = Enum.Font.GothamMedium,
		Text = "CLEAR",
		TextColor3 = THEME.TextMain,
		TextSize = 10,
		AutoButtonColor = false,
	}, card)
	addCorner(btnClear, 6)
	local clrSt = addStroke(btnClear, THEME.BorderSoft, 1)

	local lastLogText = ""
	local function buildDiagnosticLines()
		local lines = {}
		local seen = {}

		for key, reason in pairs(State.RigReason) do
			seen[key] = true
			table.insert(lines, "[Rig] " .. tostring(key) .. " -> " .. tostring(reason))
		end
		for key in pairs(State.RigFailedCache) do
			if not seen[key] then
				seen[key] = true
				table.insert(lines, "[Rig] " .. tostring(key) .. " -> failed to load rig")
			end
		end
		if Cut and type(Cut.Failed) == "table" then
			for key, reason in pairs(Cut.Failed) do
				table.insert(lines, "[Cutscene] " .. tostring(key) .. " -> " .. tostring(reason))
			end
		end
		if Cut and type(Cut.Errors) == "table" then
			for name, err in pairs(Cut.Errors) do
				table.insert(lines, "[Cutscene Error] " .. tostring(name) .. " -> " .. tostring(err))
			end
		end

		table.sort(lines)
		return lines
	end

	refreshDiagnostics = function()
		local lines = buildDiagnosticLines()
		local count = #lines
		countLbl.Text = (count == 1) and "1 issue" or (tostring(count) .. " issues")
		if count == 0 then
			lastLogText = "Forsaken Skin Changer v1.0.5 Diagnostics\nNo failed skins recorded."
			logBox.Text = "No failed skins recorded."
			logBox.TextColor3 = THEME.TextMuted
		else
			lastLogText = "Forsaken Skin Changer v1.0.5 Diagnostics (" .. tostring(count) .. " issues)\n" .. table.concat(lines, "\n")
			logBox.Text = table.concat(lines, "\n")
			logBox.TextColor3 = THEME.TextMain
		end
	end
	refreshDiagnostics()

	btnRefresh.MouseButton1Click:Connect(refreshDiagnostics)

	btnClear.MouseButton1Click:Connect(function()
		table.clear(State.RigReason)
		table.clear(State.RigFailedCache)
		if Cut and type(Cut.Failed) == "table" then table.clear(Cut.Failed) end
		if Cut and type(Cut.Errors) == "table" then table.clear(Cut.Errors) end
		refreshDiagnostics()
	end)

	btnCopy.MouseButton1Click:Connect(function()
		refreshDiagnostics()
		local clipFn = (type(setclipboard) == "function" and setclipboard)
			or (type(toclipboard) == "function" and toclipboard)
		if clipFn then
			local ok = pcall(clipFn, lastLogText)
			btnCopy.Text = ok and "COPIED!" or "COPY FAILED"
		else
			btnCopy.Text = "NO CLIPBOARD"
		end
		task.delay(1.5, function()
			if btnCopy and btnCopy.Parent then
				btnCopy.Text = "COPY LOG"
			end
		end)
	end)

	table.insert(settingsThemeRefs, { SliderTrack = logScroll, SliderStroke = logStroke, SliderVal = countLbl })
	table.insert(settingsThemeRefs, { ActionBtn = btnCopy, ActionStroke = copySt })
	table.insert(settingsThemeRefs, { SecondaryBtn = btnRefresh, SecondaryStroke = refSt })
	table.insert(settingsThemeRefs, { SecondaryBtn = btnClear, SecondaryStroke = clrSt })
end

local tabButtons = {
	Killers = TabKillers,
	Survivors = TabSurvivors,
	Favorites = TabFav,
	Settings = TabSettings,
}

local function setTab(tabName)
	State.ActiveTab = tabName
	if tabName ~= "Settings" then
		State.SelectedChar = nil
	end

	if tabName == "Favorites" then
		Fav.Rebuild()
		Fav.UpdateTabLabel()
	end

	for name, btn in pairs(tabButtons) do
		local active = (name == tabName)
		local fg = active and THEME.TextDark or THEME.TextMuted
		tweenProp(btn, 0.14, { BackgroundColor3 = active and THEME.Accent or THEME.BgCard })
		local lbl = btn:FindFirstChild("Label")
		if lbl and lbl:IsA("TextLabel") then lbl.TextColor3 = fg end
		local ic = btn:FindFirstChild("Icon")
		if ic and ic:IsA("ImageLabel") then ic.ImageColor3 = fg end
		local st = btn:FindFirstChildOfClass("UIStroke")
		if st then st.Color = active and THEME.AccentHover or THEME.BorderSoft end
	end

	local isSettings = (tabName == "Settings")
	SettingsPanel.Visible = isSettings
	CharBar.Visible = not isSettings
	Body.Visible = not isSettings

	if isSettings then
		if P3D.Suspend then P3D.Suspend() end
		if refreshDiagnostics then refreshDiagnostics() end
	else
		if P3D.Resume then P3D.Resume() end
		refreshCharBar()
		Fav.SaveSettings()
	end
end

TabKillers.MouseButton1Click:Connect(function() setTab("Killers") end)
TabSurvivors.MouseButton1Click:Connect(function() setTab("Survivors") end)
TabFav.MouseButton1Click:Connect(function() setTab("Favorites") end)
TabSettings.MouseButton1Click:Connect(function() setTab("Settings") end)

local BtnRandom = makeTopBtn("RANDOM", 88, false, 5, "Random", "shuffle")
BtnRandom.MouseButton1Click:Connect(function()
	local bucket = State.Index[State.ActiveTab]
	local charData = State.SelectedChar and bucket and bucket[State.SelectedChar]
	if not charData or #charData.Skins == 0 then return end
	local skin = charData.Skins[math.random(1, #charData.Skins)]
	if SearchBox.Text ~= "" then SearchBox.Text = "" end
	selectSkin(skin)
	refreshSkinGrid()
	local ref = Fav.CardRefs[skin]
	if ref and ref.Card.Parent then
		task.defer(function()
			pcall(function()
				SkinGrid.CanvasPosition = Vector2.new(0, math.max(0,
					ref.Card.AbsolutePosition.Y - SkinGrid.AbsolutePosition.Y + SkinGrid.CanvasPosition.Y - 4))
			end)
		end)
	end
end)

BtnFav.MouseButton1Click:Connect(function()
	pulseButton(BtnFav)
	if State.SelectedSkin then
		Fav.Toggle(State.SelectedSkin)
	end
end)

local searchSeq = 0
SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	State.SearchText = SearchBox.Text
	searchSeq += 1
	local mySeq = searchSeq
	task.delay(0.18, function()
		if mySeq == searchSeq then
			refreshSkinGrid()
		end
	end)
end)


UIHooks.SetStatus = function(txt)
	if LblStatus then LblStatus.Text = txt end
end
UIHooks.UpdateActionButtons = updateActionButtons
UIHooks.UpdateFavTab = Fav.UpdateTabLabel
UIHooks.UpdateFavButton = Fav.UpdateButton
UIHooks.StopChasePreview = stopChasePreview

-- === Header Layers Icon ===
do
	pcall(function()
		local logoMark = create("Frame", {
			Name = "LarpLogoMark",
			Position = UDim2.fromOffset(10, 7),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = THEME.BgCard,
			ZIndex = 6,
		}, TopBar)
		addCorner(logoMark, 6)
		addStroke(logoMark, THEME.Border, 1)
		create("ImageLabel", {
			Size = UDim2.fromOffset(14, 14),
			Position = UDim2.fromOffset(6, 6),
			BackgroundTransparency = 1,
			Image = "rbxassetid://7743868936",
			ImageColor3 = THEME.AccentHover,
			ZIndex = 7,
		}, logoMark)
		TopLeft.Position = UDim2.fromOffset(44, 0)
		TopLeft.Size = UDim2.new(1, -130, 1, 0)
	end)
end
BtnApply.MouseButton1Click:Connect(function()
	pulseButton(BtnApply)
	if not State.SelectedSkin then return end
	local statusMsg = equipSkinData(State.SelectedSkin)
	if statusMsg and statusMsg ~= "" then LblStatus.Text = statusMsg end
end)

BtnReset.MouseButton1Click:Connect(function()
	pulseButton(BtnReset)
	if not State.SelectedSkin then return end
	LblStatus.Text = resetSkinData(State.SelectedSkin)
end)

local function setLoadProgress(pct, phaseText, detailText)
	if loadingDismissed then return end
	local clamped = math.clamp(pct, 0, 1)
	LblLoadPhase.Text = phaseText
	LblLoadDetail.Text = detailText
	LblLoadPct.Text = tostring(math.floor(clamped * 100)) .. "%"
	tweenProp(BarFill, 0.15, { Size = UDim2.fromScale(math.max(0.04, clamped), 1) })
end

local function finishLoadingScreen()
	if loadingDismissed then return end
	loadingDismissed = true
	local tw = tweenProp(LoadingFrame, 0.18, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tw.Completed:Once(function()
		if LoadingFrame and LoadingFrame.Parent then
			LoadingFrame:Destroy()
		end
		setMenuOpen(true)
	end)
end

BtnSkipLoad.MouseButton1Click:Connect(finishLoadingScreen)


task.spawn(function()
	LblStatus.Text = "Indexing..."
	setLoadProgress(0.08, "Scanning Killers...", "Indexing skins, configs & rigs")

	local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
	local killersTotal, survivorsTotal = 0, 0
	if fromLite and (next(State.Index.Killers) ~= nil or next(State.Index.Survivors) ~= nil) then
		for _, e in pairs(State.Index.Killers) do killersTotal += #e.Skins end
		for _, e in pairs(State.Index.Survivors) do survivorsTotal += #e.Skins end
	elseif skinsRoot then
		killersTotal = scanCategory(skinsRoot:FindFirstChild(CONFIG.KillersFolder), "Killers", State.Index.Killers, function(n)
			LblStatus.Text = "Indexing... (" .. tostring(n) .. ")"
			setLoadProgress(0.08 + math.min(n / 600, 1) * 0.34, "Scanning Killers...", string.format("%d killer skins indexed", n))
		end)

		setLoadProgress(0.44, "Scanning Survivors...", "Indexing skins, voicelines & props")
		survivorsTotal = scanCategory(skinsRoot:FindFirstChild(CONFIG.SurvivorsFolder), "Survivors", State.Index.Survivors, function(n)
			local cur = killersTotal + n
			LblStatus.Text = "Indexing... (" .. tostring(cur) .. ")"
			setLoadProgress(0.44 + math.min(n / 900, 1) * 0.36, "Scanning Survivors...", string.format("%d total skins indexed", cur))
		end)
	end

	local total = killersTotal + survivorsTotal
	local kCount, sCount = 0, 0
	for _ in pairs(State.Index.Killers) do kCount += 1 end
	for _ in pairs(State.Index.Survivors) do sCount += 1 end
	setTopBtnText(TabKillers, string.format("KILLERS (%d)", kCount))
	setTopBtnText(TabSurvivors, string.format("SURVIVORS (%d)", sCount))
	Fav.Rebuild()
	Fav.UpdateTabLabel()
	local restoredCount = Fav.RestoreEquipped()
	GameInv.Install()
	local savedUi = Fav.ReadJson(CONFIG.SettingsFile)
	setLoadProgress(0.86, "Preparing UI & Audio...", "Warming up character icons")
	local iconBatch = {}
	for _, bucket in pairs(State.Index) do
		for _, entry in pairs(bucket) do
			if entry.Icon and entry.Icon ~= "" then
				table.insert(iconBatch, entry.Icon)
			end
		end
	end
	if #iconBatch > 0 then
		callWithTimeout(function()
			ContentProvider:PreloadAsync(iconBatch)
		end, CONFIG.IconPreloadTimeout)
	end

	if savedUi and tabButtons[savedUi.Tab] then
		setTab(savedUi.Tab)
		local bucket = State.Index[savedUi.Tab]
		if type(savedUi.Char) == "string" and bucket and bucket[savedUi.Char] then
			State.SelectedChar = savedUi.Char
			refreshCharBar()
		end
	else
		refreshCharBar()
	end
	LblStatus.Text = string.format("Ready! %d skins", total)
	setLoadProgress(1, "Ready!", string.format("%d skins loaded", total))
	task.wait(0.25)
	finishLoadingScreen()

	if restoredCount > 0 then
		pcall(updateActionButtons)
		pcall(onCharacterReady, LocalPlayer.Character)
	end

end)
end

task.spawn(function()
	-- Content Creator Noli-only build: run headless inventory mode directly.
	runLiteMode()
end)


do
	local trackedPortraits = setmetatable({}, { __mode = "k" })
	local watchedPortraitConns = setmetatable({}, { __mode = "k" })
	local refreshSeq = 0

	local BLOCKED_GUI_NAMES = {
		touchgui = true,
		chat = true,
		bubblechat = true,
		freecam = true,
		killerintroui = true,
	}

	local BLOCKED_ANCESTOR_TOKENS = {
		"sprint", "ability", "abilities", "button", "btn", "hotbar",
		"skill", "mobile", "touch", "sidebar", "shop", "inventory",
		"profile", "settings", "emote", "stamina", "crosshair",
		"status", "notif", "popup", "intro", "outro", "spectat",
		"showcase", "badge", "achieve", "topbar", "loading",
	}

	local function getActiveSurvivorSkinRender()
		local char = LocalPlayer.Character
		if not char or not char.Parent then return nil end
		local wsPlayers = workspace:FindFirstChild("Players")
		local survFolder = wsPlayers and wsPlayers:FindFirstChild("Survivors")
		if not survFolder or not char:IsDescendantOf(survFolder) then
			return nil
		end
		local activeCharName = getCharacterActorName(char)
		if type(activeCharName) ~= "string" or activeCharName == "" then
			return nil
		end
		local skin = GameInv.GetEquippedSkinForCategory("Survivors", activeCharName)
		if not skin then
			return nil
		end
		local img = skin.Image or (type(skin.Config) == "table" and skin.Config.RenderImage)
		if type(img) ~= "string" or img == "" then
			return nil
		end
		return normalizeAssetId(img) or img
	end

	local function hasBlockedAncestor(inst)
		local cur = inst
		while cur and not cur:IsA("PlayerGui") do
			if cur == State.ScreenGui then return true end
			if cur:IsA("GuiButton") then return true end
			local nl = cur.Name:lower()
			if cur:IsA("ScreenGui") and BLOCKED_GUI_NAMES[nl] then
				return true
			end
			for i = 1, #BLOCKED_ANCESTOR_TOKENS do
				if nl:find(BLOCKED_ANCESTOR_TOKENS[i], 1, true) then
					return true
				end
			end
			cur = cur.Parent
		end
		return false
	end

	local function isMultiPlayerContainer(guiObj)
		if not guiObj then return true end
		for _, ch in ipairs(guiObj:GetChildren()) do
			if ch:IsA("UIGridLayout") or ch:IsA("UIListLayout") or ch:IsA("UITableLayout") then
				return true
			end
		end
		local portraitCount = 0
		for _, d in ipairs(guiObj:GetDescendants()) do
			if d:IsA("ImageLabel") then
				local n = normalizeAssetId(d.Image)
				local o = d:GetAttribute("__SC_SURV_ORIG")
				if (n and GameInv.AllRenderImages[n]) or (type(o) == "string" and GameInv.AllRenderImages[normalizeAssetId(o) or ""]) then
					portraitCount += 1
					if portraitCount > 1 then
						return true
					end
				end
			end
		end
		return false
	end

	local function textMatchesLocalPlayer(rawText, userLow, dispLow)
		local t = tostring(rawText or ""):gsub("<[^>]+>", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
		if t == "" then return false end
		if t == userLow or t == (userLow .. " (you)") then return true end
		if dispLow ~= "" and (t == dispLow or t == (dispLow .. " (you)")) then return true end
		return false
	end

	local function cardMatchesLocalPlayer(img)
		local userLow = LocalPlayer.Name:lower()
		local dispLow = (LocalPlayer.DisplayName or ""):lower()
		local userIdStr = tostring(LocalPlayer.UserId)
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		local maxCardW = vp.X * 0.28
		local maxCardH = vp.Y * 0.18

		local cur = img.Parent
		for _ = 1, 3 do
			if not cur or cur:IsA("ScreenGui") or cur:IsA("PlayerGui") then break end
			if cur:IsA("GuiObject") then
				if isMultiPlayerContainer(cur) then
					break
				end
				local sz = cur.AbsoluteSize
				if sz.X > maxCardW or sz.Y > maxCardH then
					break
				end
				local cn = cur.Name:lower()
				if cn == userLow or cn == userIdStr or (dispLow ~= "" and cn == dispLow) then
					return true
				end
				for _, child in ipairs(cur:GetChildren()) do
					if child:IsA("TextLabel") then
						if textMatchesLocalPlayer(child.Text, userLow, dispLow) then
							return true
						end
					elseif child:IsA("Frame") or child:IsA("CanvasGroup") then
						if not isMultiPlayerContainer(child) then
							for _, sub in ipairs(child:GetChildren()) do
								if sub:IsA("TextLabel") and textMatchesLocalPlayer(sub.Text, userLow, dispLow) then
									return true
								end
							end
						end
					end
				end
			end
			cur = cur.Parent
		end
		return false
	end

	local function applyOrRestorePortrait(img, renderId)
		if not img or not img.Parent then return end
		if renderId then
			if img:GetAttribute("__SC_SURV_ORIG") == nil then
				img:SetAttribute("__SC_SURV_ORIG", img.Image)
			end
			if img.Image ~= renderId then
				img.Image = renderId
			end
		else
			local orig = img:GetAttribute("__SC_SURV_ORIG")
			if type(orig) == "string" then
				if img.Image ~= orig then
					img.Image = orig
				end
				img:SetAttribute("__SC_SURV_ORIG", nil)
			end
		end
	end

	local function trackPortrait(img)
		if trackedPortraits[img] then return end
		trackedPortraits[img] = true
		if not watchedPortraitConns[img] then
			watchedPortraitConns[img] = img:GetPropertyChangedSignal("Image"):Connect(function()
				local renderId = getActiveSurvivorSkinRender()
				if renderId and img.Image ~= renderId then
					local norm = normalizeAssetId(img.Image)
					if norm and GameInv.AllRenderImages[norm] then
						img:SetAttribute("__SC_SURV_ORIG", img.Image)
						img.Image = renderId
					end
				end
			end)
		end
	end

	local function inspectImageLabel(img, renderId)
		if not img or not img:IsA("ImageLabel") or not img.Parent then return end
		if hasBlockedAncestor(img) then return end
		local norm = normalizeAssetId(img.Image)
		local origAttr = img:GetAttribute("__SC_SURV_ORIG")
		local isKnownRender = (norm ~= nil and GameInv.AllRenderImages[norm] == true)
			or (type(origAttr) == "string" and GameInv.AllRenderImages[normalizeAssetId(origAttr) or ""] == true)
		if not isKnownRender then return end
		if not cardMatchesLocalPlayer(img) then return end

		trackPortrait(img)
		applyOrRestorePortrait(img, renderId)
	end

	local function sweepSurvivorPortraits()
		local renderId = getActiveSurvivorSkinRender()

		for img in pairs(trackedPortraits) do
			if img and img.Parent then
				applyOrRestorePortrait(img, renderId)
			end
		end

		if not renderId then return end
		local pgui = LocalPlayer:FindFirstChild("PlayerGui")
		if not pgui then return end

		for _, gui in ipairs(pgui:GetChildren()) do
			if gui ~= State.ScreenGui and gui:IsA("ScreenGui") and gui.Enabled and not BLOCKED_GUI_NAMES[gui.Name:lower()] then
				local descs = gui:GetDescendants()
				for i = 1, #descs do
					local d = descs[i]
					if d:IsA("ImageLabel") then
						inspectImageLabel(d, renderId)
					end
					if i % 400 == 0 then task.wait() end
				end
			end
		end
	end

	scheduleSurvivorHudRefresh = function()
		refreshSeq += 1
		local seq = refreshSeq
		task.delay(0.15, function()
			if refreshSeq == seq then
				pcall(sweepSurvivorPortraits)
			end
		end)
		task.delay(0.85, function()
			if refreshSeq == seq then
				pcall(sweepSurvivorPortraits)
			end
		end)
	end

	task.spawn(function()
		local pgui = LocalPlayer:WaitForChild("PlayerGui", 15)
		if not pgui then return end

		pgui.DescendantAdded:Connect(function(inst)
			if inst:IsA("ImageLabel") then
				local renderId = getActiveSurvivorSkinRender()
				if not renderId then return end
				task.defer(function()
					if inst and inst.Parent then
						inspectImageLabel(inst, getActiveSurvivorSkinRender())
					end
				end)
			elseif inst:IsA("TextLabel") then
				local renderId = getActiveSurvivorSkinRender()
				if not renderId then return end
				local t = tostring(inst.Text or ""):lower()
				if t:find(LocalPlayer.Name:lower(), 1, true) then
					local par = inst.Parent and inst.Parent.Parent
					if par and not par:IsA("ScreenGui") and not par:IsA("PlayerGui") then
						task.defer(function()
							if par and par.Parent then
								local rid = getActiveSurvivorSkinRender()
								for _, d in ipairs(par:GetDescendants()) do
									if d:IsA("ImageLabel") then
										inspectImageLabel(d, rid)
									end
								end
							end
						end)
					end
				end
			end
		end)

		LocalPlayer.CharacterAdded:Connect(function()
			scheduleSurvivorHudRefresh()
		end)

		local wsPlayers = workspace:FindFirstChild("Players")
		if wsPlayers then
			local survFolder = wsPlayers:FindFirstChild("Survivors")
			if survFolder then
				survFolder.ChildAdded:Connect(function(child)
					if child == LocalPlayer.Character then
						scheduleSurvivorHudRefresh()
					end
				end)
				survFolder.ChildRemoved:Connect(function(child)
					if child == LocalPlayer.Character then
						scheduleSurvivorHudRefresh()
					end
				end)
			end
		end

		scheduleSurvivorHudRefresh()
	end)
end

-- =====================================================================
-- Content Creator Noli: targeted native-inventory exposure
-- =====================================================================
task.spawn(function()
	local function isCCNoliText(s)
		if type(s) ~= "string" then return false end
		local l = s:lower()
		return l:find("ccnoli", 1, true) ~= nil
			or l:find("contentcreator", 1, true) ~= nil
			or l:find("content_creator", 1, true) ~= nil
			or l:find("content creator", 1, true) ~= nil
	end

	local function readSkinConfig(folder)
		local cfgScript = folder and folder:FindFirstChild("Config")
		if cfgScript and cfgScript:IsA("ModuleScript") then
			local ok, res = pcall(require, cfgScript)
			if ok and type(res) == "table" then
				return res
			end
		end
		return nil
	end

	local function makeSkinObject(folder, category, charName, cfgData)
		local displayName = (cfgData and (cfgData.DisplayName or cfgData.Name)) or folder.Name
		displayName = tostring(displayName)
		local img = (cfgData and (cfgData.RenderImage or cfgData.Icon or cfgData.Image)) or ""
		return {
			Id = folder.Name,
			Name = displayName,
			NameLower = displayName:lower(),
			IdLower = folder.Name:lower(),
			Quote = tostring((cfgData and (cfgData.Quote or cfgData.Description)) or ""),
			Image = tostring(img),
			Folder = folder,
			Config = cfgData,
			Behavior = nil,
			BehaviorScript = folder:FindFirstChild("Behavior"),
			BehaviorLoaded = false,
			CharName = charName,
			SourceCharName = charName,
			Category = category,
		}
	end

	local function unhideConfig(cfg)
		if type(cfg) ~= "table" then return false end
		if table.isfrozen(cfg) and type(setreadonly) == "function" then
			pcall(setreadonly, cfg, false)
		end
		return pcall(function()
			cfg.Hidden = false
			cfg.HideInInventory = false
			cfg.NotInInventory = false
			cfg.HideFromInventory = false
			cfg.Unlisted = false
			cfg.Disabled = false
		end)
	end

	local function setFolderVisibleAttributes(folder)
		if not folder then return end
		for _, attr in ipairs({ "Hidden", "HideInInventory", "NotInInventory", "HideFromInventory", "Unlisted", "Disabled" }) do
			pcall(function() folder:SetAttribute(attr, false) end)
		end
	end

	-- Wait for the main index/install pass.
	local deadline = os.clock() + 30
	while os.clock() < deadline do
		if GameInv and GameInv.Installed then break end
		task.wait(0.1)
	end
	deadline = os.clock() + 10
	while os.clock() < deadline do
		if (next(State.Index.Killers or {}) ~= nil) or (next(State.Index.Survivors or {}) ~= nil) then break end
		task.wait(0.1)
	end

	local originalSkin, originalCategory, originalChar, originalEntry = nil, nil, nil, nil
	for _, catName in ipairs({ "Killers", "Survivors" }) do
		for chName, entry in pairs(State.Index[catName] or {}) do
			for _, skin in ipairs(entry.Skins or {}) do
				if skin.CharName and canonicalCharName(skin.CharName) == "noli"
					and (isCCNoliText(skin.Id) or isCCNoliText(skin.Name)) then
					originalSkin = skin
					originalCategory = catName
					originalChar = chName
					originalEntry = entry
					break
				end
			end
			if originalSkin then break end
		end
		if originalSkin then break end
	end

	if not originalSkin then
		local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
		if skinsRoot then
			for _, catName in ipairs({ "Killers", "Survivors" }) do
				local catFolder = skinsRoot:FindFirstChild(catName)
				if catFolder then
					for _, charFolder in ipairs(catFolder:GetChildren()) do
						for _, sf in ipairs(charFolder:GetChildren()) do
							local cfg = readSkinConfig(sf)
							local display = (cfg and (cfg.DisplayName or cfg.Name)) or sf.Name
							if isCCNoliText(sf.Name) or isCCNoliText(display) then
								originalSkin = makeSkinObject(sf, catName, charFolder.Name, cfg)
								originalCategory = catName
								originalChar = charFolder.Name
								originalEntry = State.Index[catName] and State.Index[catName][charFolder.Name]
								if not originalEntry and State.Index[catName] then
									originalEntry = { Name = charFolder.Name, Icon = originalSkin.Image, Skins = {} }
									State.Index[catName][charFolder.Name] = originalEntry
								end
								if originalEntry then table.insert(originalEntry.Skins, originalSkin) end
								break
							end
						end
						if originalSkin then break end
					end
				end
				if originalSkin then break end
			end
		end
	end
	if not originalSkin then
		-- Last resort: the skin may live outside Assets/Skins in this game version.
		for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
			if (d:IsA("Folder") or d:IsA("Model")) and not d:GetAttribute("__SC_CCNoliAlias") then
				local cfg = readSkinConfig(d)
				local display = (cfg and (cfg.DisplayName or cfg.Name)) or ""
				if isCCNoliText(d.Name) or isCCNoliText(display) then
					local charName = "Noli"
					local category = "Killers"
					local cur = d.Parent
					for _ = 1, 4 do
						if not cur then break end
						local nl = cur.Name:lower()
						if nl == "survivors" then category = "Survivors" break end
						if nl == "killers" then category = "Killers" break end
						if cur:IsA("Folder") and nl ~= "skins" and nl ~= "assets" then charName = cur.Name end
						cur = cur.Parent
					end
					originalSkin = makeSkinObject(d, category, charName, cfg)
					originalCategory = category
					originalChar = charName
					originalEntry = State.Index[category] and State.Index[category][charName]
					if not originalEntry and State.Index[category] then
						originalEntry = { Name = charName, Icon = originalSkin.Image, Skins = {} }
						State.Index[category][charName] = originalEntry
					end
					if originalEntry then table.insert(originalEntry.Skins, originalSkin) end
					break
				end
			end
		end
	end

	if not originalSkin or not originalSkin.Folder then
		warn("[CCNoli] Content Creator Noli skin was not found in ReplicatedStorage or the skin index")
		return
	end

	local originalCfg = originalSkin.Config or readSkinConfig(originalSkin.Folder)
	originalSkin.Config = originalCfg
	unhideConfig(originalCfg)
	setFolderVisibleAttributes(originalSkin.Folder)

	local originalStillHidden = type(originalCfg) == "table" and (
		originalCfg.Hidden == true or originalCfg.HideInInventory == true
		or originalCfg.NotInInventory == true or originalCfg.HideFromInventory == true
		or originalCfg.Unlisted == true or originalCfg.Disabled == true
	)
	local originalId = tostring(originalSkin.Id or "")
	local needsAlias = originalId:sub(1, 1) == "#" or originalId:sub(1, 1) == "@"
		or originalStillHidden or originalId:lower():find("ccnoli", 1, true) ~= nil

	local targetSkin = originalSkin

	if needsAlias then
		local parentFolder = originalSkin.Folder.Parent
		local aliasId = "ContentCreatorNoli"
		local aliasFolder = parentFolder and parentFolder:FindFirstChild(aliasId)
		if aliasFolder and not aliasFolder:GetAttribute("__SC_CCNoliAlias") then
			local n = 2
			while parentFolder:FindFirstChild(aliasId .. "_" .. tostring(n)) do
				n += 1
			end
			aliasId = aliasId .. "_" .. tostring(n)
			aliasFolder = nil
		end

		if not aliasFolder then
			local okClone, cloned = pcall(function() return originalSkin.Folder:Clone() end)
			if okClone and cloned then
				cloned.Name = aliasId
				cloned:SetAttribute("__SC_CCNoliAlias", true)
				cloned:SetAttribute("Hidden", false)
				cloned.Parent = parentFolder
				aliasFolder = cloned
			end
		end

		if aliasFolder then
			local aliasCfg = nil
			local aliasCfgScript = aliasFolder:FindFirstChild("Config")
			if aliasCfgScript and aliasCfgScript:IsA("ModuleScript") then
				local okR, res = pcall(require, aliasCfgScript)
				if okR and type(res) == "table" and not table.isfrozen(res) then
					aliasCfg = res
				end
			end
			if not aliasCfg and type(originalCfg) == "table" and not table.isfrozen(originalCfg) then
				aliasCfg = originalCfg
			end
			if not aliasCfg then
				local backupCfg = aliasFolder:FindFirstChild("Config")
				if backupCfg then backupCfg = backupCfg:Clone() end
				local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
				local candidates = {}
				local baseCfgScript = resolvePath(ReplicatedStorage, { "Assets", originalCategory or "Killers", originalChar or "Noli", "Config" })
				if baseCfgScript and baseCfgScript:IsA("ModuleScript") then
					table.insert(candidates, baseCfgScript)
				end
				if skinsRoot then
					local catFolder = skinsRoot:FindFirstChild(originalCategory or "Killers")
					local charFolder = catFolder and catFolder:FindFirstChild(originalChar or "Noli")
					if charFolder then
						for _, sf in ipairs(charFolder:GetChildren()) do
							if sf ~= aliasFolder then
								local c = sf:FindFirstChild("Config")
								if c and c:IsA("ModuleScript") then table.insert(candidates, c) end
							end
						end
					end
				end
				for _, cand in ipairs(candidates) do
					local okC, donorRes = pcall(require, cand)
					if okC and type(donorRes) == "table" then
						local okD, donorClone = pcall(function() return cand:Clone() end)
						if okD and donorClone then
							local oldCfg = aliasFolder:FindFirstChild("Config")
							if oldCfg then oldCfg:Destroy() end
							donorClone.Name = "Config"
							donorClone.Parent = aliasFolder
							local okR, res = pcall(require, donorClone)
							if okR and type(res) == "table" and not table.isfrozen(res) and res ~= donorRes then
								aliasCfg = res
								break
							else
								pcall(function() donorClone:Destroy() end)
							end
						end
					end
				end
				if not aliasCfg and backupCfg then
					local curCfg = aliasFolder:FindFirstChild("Config")
					if curCfg then curCfg:Destroy() end
					backupCfg.Name = "Config"
					backupCfg.Parent = aliasFolder
				end
			end

			if aliasCfg then
				if type(originalCfg) == "table" then
					for k, v in pairs(originalCfg) do
						pcall(function() aliasCfg[k] = v end)
					end
				end
				local display = aliasCfg.DisplayName or aliasCfg.Name or originalSkin.Name or "Content Creator Noli"
				display = tostring(display)
				if not isCCNoliText(display) or display:sub(1, 1) == "#" or display:sub(1, 1) == "@"
					or display:lower() == originalId:lower() then
					display = "Content Creator Noli"
				end
				pcall(function()
					aliasCfg.DisplayName = display
					aliasCfg.Name = display
				end)
				unhideConfig(aliasCfg)
			else
				aliasCfg = originalCfg
			end

			local aliasSkin = {}
			for k, v in pairs(originalSkin) do aliasSkin[k] = v end
			aliasSkin.Id = aliasId
			aliasSkin.IdLower = aliasId:lower()
			aliasSkin.Folder = aliasFolder
			aliasSkin.Config = aliasCfg
			aliasSkin.Name = tostring(originalSkin.Name or "Content Creator Noli")
			if not isCCNoliText(aliasSkin.Name) or aliasSkin.Name:sub(1, 1) == "#" or aliasSkin.Name:sub(1, 1) == "@"
				or aliasSkin.Name:lower() == originalId:lower() then
				aliasSkin.Name = "Content Creator Noli"
			end
			aliasSkin.NameLower = aliasSkin.Name:lower()
			aliasSkin.Quote = originalSkin.Quote or ""
			aliasSkin.Image = originalSkin.Image or ""
			aliasSkin.Category = originalCategory or originalSkin.Category or "Killers"
			aliasSkin.CharName = originalChar or originalSkin.CharName or "Noli"
			aliasSkin.SourceCharName = aliasSkin.CharName
			aliasSkin.__InventoryOnlyAlias = true
			targetSkin = aliasSkin
			originalSkin.__SkipInventoryInjection = true
			setFolderVisibleAttributes(aliasFolder)

			if originalEntry then
				local exists = false
				for _, s in ipairs(originalEntry.Skins) do
					if s.Id == aliasSkin.Id then exists = true; break end
				end
				if not exists then table.insert(originalEntry.Skins, aliasSkin) end
			end
		end
	end

	if GameInv and type(GameInv.BuildLookup) == "function" then
		pcall(GameInv.BuildLookup)
	end

	local function injectTargetIntoRoot(root)
		if not root or not root.Parent then return end
		local entryClass = GameInv.DetectEntryClass(root)
		local charFolder = GameInv.ResolveCharFolder(root, targetSkin, true, false)
		if charFolder then
			GameInv.EnsureSkinEntryInFolder(charFolder, targetSkin, entryClass)
		end
	end

	local function removeOriginalInjectedEntries()
		if targetSkin == originalSkin then return end
		local pd = LocalPlayer:FindFirstChild("PlayerData")
		if not pd then return end
		for _, root in ipairs(GameInv.FindSkinsRoots(pd)) do
			local cf = GameInv.ResolveCharFolder(root, originalSkin, false, false)
			if cf then
				local e = cf:FindFirstChild(originalSkin.Id)
				if e and e:GetAttribute("__SCInjected") then
					pcall(function() e:Destroy() end)
				end
			end
		end
	end

	local function injectTargetIntoPlayerData(pd)
		if not pd then return end
		removeOriginalInjectedEntries()
		for _, root in ipairs(GameInv.FindSkinsRoots(pd)) do
			pcall(injectTargetIntoRoot, root)
		end
	end

	task.spawn(function()
		local pd = LocalPlayer:FindFirstChild("PlayerData") or LocalPlayer:WaitForChild("PlayerData", 30)
		if pd then
			injectTargetIntoPlayerData(pd)
			pd.DescendantAdded:Connect(function(d)
				if d.Name == "Skins" and (d.Parent == pd or (d.Parent and (d.Parent.Name == "Purchased" or d.Parent.Name == "Inventory" or d.Parent.Name == "Owned"))) then
					task.defer(function() pcall(injectTargetIntoRoot, d) end)
				end
			end)
			for _ = 1, 6 do
				task.wait(1.0)
				injectTargetIntoPlayerData(pd)
			end
		end
	end)

	print("[CCNoli] Content Creator Noli inventory entry prepared:", tostring(targetSkin.Id))
end)
