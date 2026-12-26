local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local LocalPlayer = Players.LocalPlayer
local IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local CONFIG = {
	ToggleKey = Enum.KeyCode.RightShift,
	SkinsPath = { "Assets", "Skins" },
	KillersFolder = "Killers",
	SurvivorsFolder = "Survivors",
	YieldEvery = 45,
	BuilderTimeout = 2.2,
	PreviewTimeout = 6.0,
	DescendantsWait = 1.8,
	FailedCacheTTL = 8,
	MaxRigCache = 24,
	IconPreloadTimeout = 2.0,
	AudioScanBatch = 2000,
	PreviewIdleFallback = "rbxassetid://104076320791914",
	PreviewDefaultYaw = math.rad(180),
	PreviewFOV = 38,
}

local THEME = {
	BgMain      = Color3.fromRGB(11, 11, 15),
	BgPanel     = Color3.fromRGB(17, 16, 21),
	BgCard      = Color3.fromRGB(24, 20, 26),
	BgCardHover = Color3.fromRGB(36, 22, 28),
	BgInput     = Color3.fromRGB(13, 12, 17),
	Border      = Color3.fromRGB(64, 22, 30),
	BorderSoft  = Color3.fromRGB(44, 18, 24),
	Accent      = Color3.fromRGB(220, 38, 48),
	AccentHover = Color3.fromRGB(244, 63, 74),
	AccentDark  = Color3.fromRGB(56, 14, 22),
	TextMain    = Color3.fromRGB(245, 240, 242),
	TextMuted   = Color3.fromRGB(165, 148, 154),
	TextDark    = Color3.fromRGB(255, 255, 255),
}

local CHARACTER_ALIASES = {
	jason = "slasher",
	slasher = "slasher",
	["!slasher_friday"] = "slasher",
}

local EXCLUDED_CHARS = {
	cat = true,
	horse = true,
	stalker = true,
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
	SelectedChar = nil,
	SelectedSkin = nil,
	SearchText = "",
	EquippedByChar = {},
	ActiveConnections = {},
	ConfigUndoLog = {},
	OriginalAudioState = setmetatable({}, { __mode = "k" }),
	HiddenRealParts = setmetatable({}, { __mode = "k" }),
	HiddenRealDecals = setmetatable({}, { __mode = "k" }),
	HiddenRealVFX = setmetatable({}, { __mode = "k" }),
	LocalRig = nil,
	LocalRigTracks = {},
	LocalVictimRig = nil,
	HiddenVictimParts = setmetatable({}, { __mode = "k" }),
	HiddenVictimDecals = setmetatable({}, { __mode = "k" }),
	ExtraHandRigs = {},
	VoicelineSound = nil,
	VoicelineCooldowns = {},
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
	InFlightRigs = {},
	AudioWatcherConns = {},
	ScreenGui = nil,
	Index = {
		Killers = {},
		Survivors = {},
	},
}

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
	return stripped:find("stalker", 1, true) ~= nil
end

local function isExcludedSkin(skinId, displayName, charName)
	local idLow = type(skinId) == "string" and skinId:lower() or ""
	local dnLow = type(displayName) == "string" and displayName:lower() or ""
	local chLow = type(charName) == "string" and charName:lower() or ""
	if chLow == "noli" and (dnLow == "fanart" or idLow:find("painter", 1, true)) then
		return true
	end
	if idLow:find("trueplayer", 1, true) or dnLow:find("trueplayer", 1, true) then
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

local function normalizeAssetId(id)
	if type(id) == "number" then
		if id <= 0 then return nil end
		return "rbxassetid://" .. tostring(id)
	end
	if type(id) ~= "string" then return nil end
	local num = id:match("%d+")
	if num and tonumber(num) and tonumber(num) > 0 then
		return "rbxassetid://" .. num
	end
	return nil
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
	if l == "idle" or l == "walk" or l == "run" or l == "stab" or l == "slash" then return 1 end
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

local function syncTableInPlace(targetTbl, newTbl)
	if type(targetTbl) ~= "table" or type(newTbl) ~= "table" then return end
	local toClear = {}
	for k in pairs(targetTbl) do
		if newTbl[k] == nil then
			table.insert(toClear, k)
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
	local nestedKeys = {
		Sounds = true,
		Instances = true,
		Expressions = true,
		Voicelines = true,
	}

	for key, newVal in pairs(mergedCfg) do
		if key ~= "Animations" then
			local curVal = rawget(targetCfg, key)
			if nestedKeys[key] and type(curVal) == "table" and type(newVal) == "table" then
				syncTableInPlace(curVal, newVal)
			elseif curVal ~= newVal then
				recordConfigWrite(targetCfg, key, newVal)
			end
		end
	end
end

local function getMergedConfigForSkin(category, charName, skinFolder)
	if RigBuilderMod and type(RigBuilderMod.ResolveSkin) == "function" and type(RigBuilderMod.GetMergedConfig) == "function" and skinFolder then
		local okRes, resolved = pcall(RigBuilderMod.ResolveSkin, skinFolder)
		if okRes and resolved then
			local okCfg, merged = pcall(RigBuilderMod.GetMergedConfig, resolved)
			if okCfg and type(merged) == "table" then
				return merged, resolved
			end
		end
	end

	local baseCfg = safeRequire({ "Assets", category, charName, "Config" })
	local skinCfg = skinFolder and skinFolder:FindFirstChild("Config")
	local skinData = nil
	if skinCfg and skinCfg:IsA("ModuleScript") then
		local ok, res = pcall(require, skinCfg)
		if ok and type(res) == "table" then skinData = res end
	end

	if UtilMod and type(UtilMod.CopyTable) == "function" and type(UtilMod.MergeTables) == "function" then
		local copy = baseCfg and UtilMod:CopyTable(baseCfg) or {}
		if skinData then
			copy = UtilMod:MergeTables(copy, skinData, { "DisplayName", "TextInteractions" })
		end
		return copy, nil
	end

	return skinData or baseCfg or {}, nil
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
		return false, nil, nil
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

	local flight = State.InFlightRigs[cacheKey]
	if flight and (os.clock() - flight.StartedAt) < (timeout + 5) then
		local deadline = os.clock() + timeout
		while not flight.Done and os.clock() < deadline do
			task.wait(0.04)
		end
		return flight.Rig
	end

	flight = { Done = false, Rig = nil, StartedAt = os.clock() }
	State.InFlightRigs[cacheKey] = flight

	task.spawn(function()
		local resultRig = nil
		local halfTimeout = math.max(2.0, (timeout or CONFIG.PreviewTimeout) * 0.5)

		if PreviewRigsMod and type(PreviewRigsMod.Get) == "function" then
			local ok, got = callWithTimeout(PreviewRigsMod.Get, halfTimeout, skinFolder, actorFolder)
			if ok and typeof(got) == "Instance" and got.ClassName == "Model" then
				waitForPreviewDescendants(got, CONFIG.DescendantsWait)
				if isValidCharacterRig(got) then
					resultRig = got
				end
			end
		end

		if not resultRig and NetworkMod and type(NetworkMod.FireServerConnection) == "function" then
			local ok, got = callWithTimeout(function()
				return NetworkMod:FireServerConnection("RequestPreviewRig", "REMOTE_FUNCTION", skinFolder, actorFolder)
			end, halfTimeout)
			if ok and typeof(got) == "Instance" and got.ClassName == "Model" then
				waitForPreviewDescendants(got, CONFIG.DescendantsWait)
				if isValidCharacterRig(got) then
					resultRig = got
					if PreviewRigsMod and type(PreviewRigsMod.RigCache) == "table" and not PreviewRigsMod.RigCache[skinFolder] then
						PreviewRigsMod.RigCache[skinFolder] = got
					end
				end
			end
		end

		flight.Rig = resultRig
		flight.Done = true
		State.InFlightRigs[cacheKey] = nil
	end)

	local deadline = os.clock() + timeout
	while not flight.Done and os.clock() < deadline do
		task.wait(0.04)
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
	return nil
end

local function resolveLifeAppearance(skinData)
	local cfg = skinData.Config
	if type(cfg) ~= "table" then return nil end
	local lifeList = cfg.LifeAppearances
	if type(lifeList) == "table" and lifeList[1] then
		local item = lifeList[1]
		if typeof(item) == "Instance" then
			if item.ClassName == "Folder" then
				item = item:GetChildren()[1]
			end
			if item and item.ClassName == "Model" then
				return item
			end
		end
	end
	return nil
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
			local fb = opts.AllowBaseFallback ~= false and findEmbeddedRig(actorFolder) or nil
			return fb, nil, true
		end
	else
		State.RigFailedCache[cacheKey] = nil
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

	if skinData.Folder then
		local gotServer = fetchRigFromServer(cacheKey, skinData.Folder, actorFolder, opts.Timeout or CONFIG.PreviewTimeout)
		if gotServer and isValidCharacterRig(gotServer) then
			local life = resolveLifeAppearance(skinData)
			local stored = cacheSkinRig(cacheKey, gotServer, life)
			return stored or gotServer, life, false
		end
	end

	local embedded = findEmbeddedRig(skinData.Folder)
	if embedded then
		local life = resolveLifeAppearance(skinData)
		local stored = cacheSkinRig(cacheKey, embedded, life)
		return stored or embedded, life, false
	end

	State.RigFailedCache[cacheKey] = os.clock() + CONFIG.FailedCacheTTL

	if opts.AllowBaseFallback ~= false then
		local fallbackRig = findEmbeddedRig(actorFolder)
		if fallbackRig then
			return fallbackRig, nil, true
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
				if charEntry.Icon == "" and skinObj.Image ~= "" then
					charEntry.Icon = skinObj.Image
				end

				if step % CONFIG.YieldEvery == 0 then
					if onProgress then onProgress(total) end
					task.wait()
				end
			end
		end
	end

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
end

local function extractExecutionConfigs(mergedCfg)
	local anims = mergedCfg and mergedCfg.Animations
	if type(anims) ~= "table" then return {} end
	local result = {}
	for k, v in pairs(anims) do
		if type(k) == "string" and k:lower():find("execution") and type(v) == "table" then
			local killerId = normalizeAssetId(v.KillerRig)
			local playerId = normalizeAssetId(v.PlayerRig)
			if killerId then
				local offsetCF = typeof(v.PlayerCFrameOffset) == "CFrame" and v.PlayerCFrameOffset or CFrame.new()
				result[k] = {
					Key = k,
					KillerId = killerId,
					PlayerId = playerId,
					Offset = offsetCF,
				}
			end
		end
	end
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

	for _, d in ipairs(victimChar:GetDescendants()) do
		if d:IsA("BasePart") then
			State.HiddenVictimParts[d] = true
			pcall(function() d.LocalTransparencyModifier = 1 end)
		elseif d:IsA("Decal") or d:IsA("Texture") then
			if State.HiddenVictimDecals[d] == nil then
				State.HiddenVictimDecals[d] = d.Transparency
			end
			pcall(function() d.Transparency = 1 end)
		end
	end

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

	for decal, origTrans in pairs(State.HiddenRealDecals) do
		if decal and decal.Parent then
			pcall(function() decal.Transparency = origTrans end)
		end
	end
	table.clear(State.HiddenRealDecals)

	for vfx, origEnabled in pairs(State.HiddenRealVFX) do
		if vfx and vfx.Parent then
			pcall(function() vfx.Enabled = origEnabled end)
		end
	end
	table.clear(State.HiddenRealVFX)
end

local PROP_KEYWORDS = {
	"gun", "flintlock", "revolver", "pistol", "rifle", "sniper", "blaster", "weapon",
	"coin", "sword", "dagger", "knife", "machete", "chainsaw", "pizza", "chicken",
	"cola", "medkit", "burger", "potion", "staff", "wand", "hammer", "wrench",
	"spray", "skateboard", "sk8", "board",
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

local function isNarratorVoidstarArtifact(inst, skinData)
	if not isNarratorSkin(skinData) then return false end
	local n = inst.Name:lower()
	local p = inst.Parent and inst.Parent.Name:lower() or ""
	if n:find("voidstar", 1, true) or p:find("voidstar", 1, true) or n == "voidstar" or p == "voidstar" then
		return true
	end
	if n == "voidstarmotor" or p == "voidstarmotor" then
		return true
	end
	if inst:IsA("BasePart") or inst:IsA("MeshPart") or inst:IsA("SpecialMesh") or VFX_CLASSES[inst.ClassName] then
		if (n:find("star", 1, true) and n:find("void", 1, true)) or (p:find("star", 1, true) and p:find("void", 1, true)) then
			return true
		end
	end
	return false
end

local function hideRealInstance(inst, keepPropSet, skinData)
	if keepPropSet and (keepPropSet[inst] or (inst.Parent and keepPropSet[inst.Parent])) then
		return
	end
	if isNarratorVoidstarArtifact(inst, skinData) then
		if inst:IsA("BasePart") then
			State.HiddenRealParts[inst] = true
			inst.LocalTransparencyModifier = 1
		elseif inst.ClassName == "Decal" or inst.ClassName == "Texture" then
			if State.HiddenRealDecals[inst] == nil then
				State.HiddenRealDecals[inst] = inst.Transparency
			end
			inst.Transparency = 1
		elseif VFX_CLASSES[inst.ClassName] then
			if State.HiddenRealVFX[inst] == nil then
				State.HiddenRealVFX[inst] = inst.Enabled
			end
			inst.Enabled = false
		end
		return
	end
	if inst:IsA("BasePart") then
		State.HiddenRealParts[inst] = true
		if inst.LocalTransparencyModifier ~= 1 then
			inst.LocalTransparencyModifier = 1
		end
	elseif inst.ClassName == "Decal" or inst.ClassName == "Texture" then
		if State.HiddenRealDecals[inst] == nil then
			State.HiddenRealDecals[inst] = inst.Transparency
		end
		inst.Transparency = 1
	elseif VFX_CLASSES[inst.ClassName] then
		if State.HiddenRealVFX[inst] == nil then
			State.HiddenRealVFX[inst] = inst.Enabled
		end
		inst.Enabled = false
	end
end

local function hideRealCharacterLocally(character, keepPropSet, skinData)
	for _, d in ipairs(character:GetDescendants()) do
		hideRealInstance(d, keepPropSet, skinData)
	end
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(function(d)
		hideRealInstance(d, keepPropSet, skinData)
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
}

local function destroyVoicelineEngine()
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

	local cdKey = eventName:lower()
	local now = os.clock()
	local cooldown = opts.Cooldown or 1.4
	if State.VoicelineCooldowns[cdKey] and (now - State.VoicelineCooldowns[cdKey]) < cooldown then
		return false
	end

	local pick = chosenList[math.random(1, #chosenList)]
	if not pick or not pick.id then return false end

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
	local finalVol = math.clamp(rawVol * settingScale * (opts.VolumeMult or 1), 0.05, 2.5)

	State.VoicelineCooldowns[cdKey] = now
	pcall(function()
		State.VoicelineSound:Stop()
		State.VoicelineSound.SoundId = pick.id
		State.VoicelineSound.Volume = finalVol
		State.VoicelineSound:Play()
	end)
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
		if State.ScreenGui and inst:IsDescendantOf(State.ScreenGui) then
			return
		end
		if inst.ClassName == "Sound" then
			local nl = inst.Name:lower()
			for evName, aliases in pairs(VA_EVENT_ALIASES) do
				for _, al in ipairs(aliases) do
					if nl == al:lower() or nl:find(al:lower(), 1, true) then
						triggerVoicelineEvent(character, bank, evName, { Cooldown = 1.3 })
						return
					end
				end
			end
		elseif inst:IsA("TextLabel") or inst:IsA("TextButton") then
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
			if animName:find("slash") then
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

	State.IdleVoicelineThread = task.spawn(function()
		while character.Parent and isInMatch(character) do
			task.wait(math.random(10, 22))
			if not character.Parent or not isInMatch(character) then break end
			if State.VoicelineSound and State.VoicelineSound.IsPlaying then
				continue
			end
			local h = character:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then
				if h.Health <= (h.MaxHealth * 0.35) then
					triggerVoicelineEvent(character, bank, "LowHPIdle", { Cooldown = 6 })
				else
					triggerVoicelineEvent(character, bank, "Idle", { Cooldown = 8 })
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
	for _, conn in ipairs(State.ActiveConnections) do
		if typeof(conn) == "RBXScriptConnection" or (type(conn) == "table" and type(conn.Disconnect) == "function") then
			conn:Disconnect()
		end
	end
	table.clear(State.ActiveConnections)
	clearAudioWatchers()
	destroyLocalRig()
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

local function attachNoliVoidstarToRig(rig, mergedCfg, skinData)
	if isNarratorSkin(skinData) then
		purgeNarratorVoidstarFromRig(rig)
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

	local oldStar = rig:FindFirstChild("Voidstar")
	if oldStar then oldStar:Destroy() end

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
		motor.Name = "VoidstarMotor"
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

local function isVoidRushAnimKeyOrId(keyStr, animId, mergedCfg)
	if type(keyStr) == "string" then
		local kl = keyStr:lower()
		if kl:find("voidrush", 1, true) or kl:find("void_rush", 1, true) or kl:find("void rush", 1, true) or kl:find("rush", 1, true) then
			return true
		end
	end
	local normId = normalizeAssetId(animId)
	if normId and mergedCfg and type(mergedCfg.Animations) == "table" then
		local flat = flattenAssetTable(mergedCfg.Animations, "")
		for k, v in pairs(flat) do
			if v == normId then
				local kl = tostring(k):lower()
				if kl:find("voidrush", 1, true) or kl:find("void_rush", 1, true) or kl:find("void rush", 1, true) or kl:find("rush", 1, true) then
					return true
				end
			end
		end
	end
	return false
end

local function resolveReplacementAnimId(skinData, mergedCfg, animIdMap, realTrack, mappedKey)
	local rawId = realTrack and realTrack.Animation and normalizeAssetId(realTrack.Animation.AnimationId)
	if not rawId then return nil end

	local keyStr = mappedKey
	if not keyStr and mergedCfg and type(mergedCfg.Animations) == "table" then
		local flat = flattenAssetTable(mergedCfg.Animations, "")
		for k, id in pairs(flat) do
			if id == rawId then
				keyStr = k
				break
			end
		end
	end

	-- Fix Content Creator Noli Void Rush walking like a normal walk cycle:
	-- never fall back to a Walk animation for Void Rush; prefer VoidRush/Rush/Run/Idle skin animations.
	if isContentCreatorNoli(skinData) and isVoidRushAnimKeyOrId(keyStr, rawId, mergedCfg) then
		local flat = (mergedCfg and type(mergedCfg.Animations) == "table") and flattenAssetTable(mergedCfg.Animations, "") or {}
		local voidRushCandidate = nil
		local rushCandidate = nil
		local idleCandidate = nil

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

		local mapped = animIdMap[rawId]
		if mapped and not isWalkLikeAnimKey(mapped) then
			return mapped
		end
		return voidRushCandidate or rushCandidate or idleCandidate or rawId
	end

	return animIdMap[rawId] or rawId
end

local function spawnClientOnlyVisualRig(character, sourceRig, lifeModel, skinData, origMergedCfg, mergedCfg, animIdMap, vlBank, origAnimIdToKey)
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
	if lifeModel and RigBuilderMod and type(RigBuilderMod.ApplyLifeAppearance) == "function" then
		pcall(RigBuilderMod.ApplyLifeAppearance, localRig, lifeModel)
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

	if isNarratorSkin(skinData) then
		purgeNarratorVoidstarFromRig(localRig)
	elseif skinData.CharName == "Noli" then
		attachNoliVoidstarToRig(localRig, mergedCfg, skinData)
	end

	if RigBuilderMod and type(RigBuilderMod.ApplyExpression) == "function" then
		pcall(RigBuilderMod.ApplyExpression, localRig, mergedCfg)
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
	for _, d in ipairs(localRig:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(localRigParts, d)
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
		end
	end))
	table.insert(State.ActiveConnections, RunService.Stepped:Connect(function()
		if not localRig.Parent then return end
		for i = #localRigParts, 1, -1 do
			local p = localRigParts[i]
			if p and p.Parent then
				if p.CanCollide then p.CanCollide = false end
			else
				table.remove(localRigParts, i)
			end
		end
	end))

	localRig.Parent = workspace.CurrentCamera or workspace
	localRig:PivotTo(realHRP.CFrame)
	State.LocalRig = localRig

	local localPropMap = {}
	local localHasGun = false
	local localHasCoin = false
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
				if low:find("gun") or low:find("flint") or low:find("revolver") or low:find("pistol") or low:find("rifle") or pLow:find("gun") or pLow:find("flint") then
					localHasGun = true
				end
				if low:find("coin") or pLow:find("coin") then
					localHasCoin = true
				end
			end
		end
	end

	local keepRealProps = {}
	local propSyncPairs = {}

	local function bindRealProp(d)
		if not d:IsA("BasePart") then return end
		local low = d.Name:lower()
		local pLow = d.Parent and d.Parent.Name:lower() or ""
		if not (isDynamicPropName(low) or isDynamicPropName(pLow)) then return end

		local matched = localPropMap[low] or localPropMap[pLow]
		if not matched then
			if (low:find("gun") or low:find("flint") or low:find("revolver") or low:find("pistol") or pLow:find("gun")) and localHasGun then
				for k, list in pairs(localPropMap) do
					if k:find("gun") or k:find("flint") or k:find("revolver") or k:find("pistol") or k:find("rifle") then
						matched = list
						break
					end
				end
			elseif (low:find("coin") or pLow:find("coin")) and localHasCoin then
				for k, list in pairs(localPropMap) do
					if k:find("coin") then
						matched = list
						break
					end
				end
			end
		end

		if matched and #matched > 0 then
			table.insert(propSyncPairs, { realPart = d, localParts = matched })
		else
			keepRealProps[d] = true
			State.HiddenRealParts[d] = nil
			d.LocalTransparencyModifier = 0
		end
	end

	for _, d in ipairs(character:GetDescendants()) do
		bindRealProp(d)
	end
	table.insert(State.ActiveConnections, character.DescendantAdded:Connect(bindRealProp))

	hideRealCharacterLocally(character, keepRealProps, skinData)

	-- Narrator generator teleport (Observant) hand effect
	if isNarratorSkin(skinData) then
		local lastPos = realHRP.Position
		table.insert(State.ActiveConnections, RunService.Heartbeat:Connect(function()
			if not realHRP or not realHRP.Parent then return end
			local curPos = realHRP.Position
			local dist = (curPos - lastPos).Magnitude
			lastPos = curPos
			if dist > 28 then
				spawnNarratorHandsForAction("Teleport", realHRP, skinData, mergedCfg, nil)
			end
		end))

		table.insert(State.ActiveConnections, character.AttributeChanged:Connect(function(attrName)
			local low = attrName:lower()
			if low:find("observant", 1, true) or low:find("teleport", 1, true) or low:find("generator", 1, true) then
				local val = character:GetAttribute(attrName)
				if val == true or (type(val) == "string" and val ~= "") then
					spawnNarratorHandsForAction("Teleport", realHRP, skinData, mergedCfg, nil)
				end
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
		local targetExec = newExecs[k] or defaultNewExec
		if targetExec then
			execByOrigKillerId[oExec.KillerId] = targetExec
		end
	end

	local animObjCache = {}
	local trackPool = {}
	local preloadList = {}

	local function getAnimObject(targetId)
		local animObj = animObjCache[targetId]
		if not animObj then
			animObj = Instance.new("Animation")
			animObj.AnimationId = targetId
			animObjCache[targetId] = animObj
			table.insert(preloadList, animObj)
		end
		return animObj
	end

	local function createAnimTrack(targetId)
		local animObj = getAnimObject(targetId)
		local okLoad, tr = pcall(function() return localAnimator:LoadAnimation(animObj) end)
		if okLoad and tr then
			table.insert(State.LocalRigTracks, tr)
			return tr
		end
		return nil
	end

	local function poolAnimTrack(targetId, tr)
		if not targetId or not tr then return end
		local pool = trackPool[targetId]
		if not pool then
			pool = {}
			trackPool[targetId] = pool
		end
		table.insert(pool, tr)
	end

	-- Each real animation track gets its own local track. Reusing one track for every
	-- real track caused a Stop() from an old track to cut off the new walk/run track.
	local function acquireAnimTrack(targetId)
		local pool = trackPool[targetId]
		if pool and #pool > 0 then
			return table.remove(pool)
		end
		return createAnimTrack(targetId)
	end

	local function releaseAnimTrack(targetId, tr, fadeTime)
		if not tr then return end
		pcall(function() tr:Stop(fadeTime or 0.04) end)
		poolAnimTrack(targetId, tr)
	end

	for _, targetId in pairs(animIdMap) do
		poolAnimTrack(targetId, createAnimTrack(targetId))
	end
	for _, e in pairs(newExecs) do
		if e.KillerId then
			getAnimObject(e.KillerId)
		end
		if e.PlayerId then
			getAnimObject(e.PlayerId)
		end
	end
	if vlBank then
		for _, list in pairs(vlBank) do
			for _, item in ipairs(list) do
				if item.id then
					table.insert(preloadList, item.id)
				end
			end
		end
	end
	if #preloadList > 0 then
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync(preloadList) end)
		end)
	end

	local activeTrackMap = {}
	local activeVictimState = nil

	-- Sync by normalized phase (0..1 of the cycle) instead of raw seconds.
	-- Different skins have walk/run clips with different lengths. Comparing raw
	-- TimePosition used to snap the local animation back every time the two loop
	-- lengths disagreed, which looked like stuttering/jerky walking and running.
	local function computeTargetSpeed(realTrack, lTrack)
		local rLen = realTrack and realTrack.Length
		local lLen = lTrack and lTrack.Length
		if type(rLen) == "number" and rLen > 0 and type(lLen) == "number" and lLen > 0 then
			return (realTrack.Speed or 1) * (lLen / rLen)
		end
		return realTrack and (realTrack.Speed or 1) or 1
	end

	local function realTrackWeight(realTrack)
		local w = realTrack and realTrack.WeightCurrent
		if type(w) ~= "number" then w = realTrack and realTrack.WeightTarget end
		if type(w) ~= "number" then w = 0 end
		return math.clamp(w, 0, 1)
	end

	local function followTrackWeight(entry, realTrack)
		local lTrack = entry.Track
		if not lTrack then return end
		local w = realTrackWeight(realTrack)
		local last = entry.WeightApplied
		if type(last) ~= "number" or math.abs(last - w) > 0.005 then
			entry.WeightApplied = w
			-- Follow the real track's *current* weight, not its target weight.
			-- The original character blends idle -> walk -> run over ~0.1-0.2s;
			-- using WeightTarget made the skin jump straight to full run weight.
			pcall(function() lTrack:AdjustWeight(w, 0.03) end)
		end
	end

	local function applyTrackPhase(entry, realTrack, forceSnap)
		local lTrack = entry.Track
		if not lTrack or not lTrack.IsPlaying or not realTrack.IsPlaying then return end
		local rLen = realTrack.Length
		local lLen = lTrack.Length
		if not rLen or rLen <= 0 or not lLen or lLen <= 0 then return end

		local rPhase = realTrack.TimePosition / rLen
		local lPhase = lTrack.TimePosition / lLen
		if realTrack.Looped then
			rPhase = rPhase - math.floor(rPhase)
			lPhase = lPhase - math.floor(lPhase)
		else
			rPhase = math.clamp(rPhase, 0, 1)
			lPhase = math.clamp(lPhase, 0, 1)
		end
		local diff = lPhase - rPhase
		if realTrack.Looped then
			if diff > 0.5 then diff = diff - 1 elseif diff < -0.5 then diff = diff + 1 end
		end
		local baseSpeed = entry.BaseSpeed or (realTrack.Speed or 1)

		if forceSnap or math.abs(diff) > 0.18 then
			entry.Correcting = false
			local targetTime = rPhase * lLen
			if realTrack.Looped then targetTime = targetTime % lLen end
			pcall(function()
				lTrack.TimePosition = math.clamp(targetTime, 0, math.max(lLen - 0.001, 0))
			end)
		elseif (not entry.Correcting and math.abs(diff) > 0.04)
			or (entry.Correcting and math.abs(diff) > 0.015) then
			-- Small drift: gently speed up / slow down instead of teleporting the pose.
			entry.Correcting = true
			local factor = 1 - math.clamp(diff * 1.5, -0.15, 0.15)
			pcall(function() lTrack:AdjustSpeed(baseSpeed * factor) end)
		elseif entry.Correcting then
			entry.Correcting = false
			pcall(function() lTrack:AdjustSpeed(baseSpeed) end)
		end
	end

	local function syncEntryToReal(entry, realTrack, fadeTime, restart)
		local lTrack = entry.Track
		if not lTrack then return end
		-- Play the local clip at a speed that makes one cycle take the same time
		-- as the original clip's cycle.
		local targetSpeed = computeTargetSpeed(realTrack, lTrack)
		entry.BaseSpeed = targetSpeed
		entry.Correcting = false
		entry.Stopping = false
		entry.StopTime = nil
		lTrack.Priority = entry.ExecData and Enum.AnimationPriority.Action4 or realTrack.Priority
		lTrack.Looped = realTrack.Looped
		local weight = realTrackWeight(realTrack)
		if weight <= 0 then weight = 0.001 end
		pcall(function() lTrack:Stop(0) end)
		-- Fade-in is driven by followTrackWeight so the skin copies the original
		-- track's smooth blend instead of doing its own short 0.02s pop-in.
		lTrack:Play(0, weight, targetSpeed)
		entry.WeightApplied = weight
		applyTrackPhase(entry, realTrack, true)
	end

	local function getOrPlayLocalTrack(realTrack)
		if not realTrack or not realTrack.Animation then return end

		local existing = activeTrackMap[realTrack]
		if existing then
			-- The game replayed the same AnimationTrack object. If it is still
			-- playing, keep the blend alive and let phase sync correct the offset;
			-- only restart the local track if it had finished/faded out.
			if existing.Stopping or not existing.Track or not existing.Track.IsPlaying then
				syncEntryToReal(existing, realTrack, 0, true)
			else
				existing.BaseSpeed = computeTargetSpeed(realTrack, existing.Track)
				applyTrackPhase(existing, realTrack, false)
			end
			return
		end

		local rawId = normalizeAssetId(realTrack.Animation.AnimationId)
		if not rawId then return end

		local mappedKey = origAnimIdToKey and origAnimIdToKey[rawId]
		local execData = execByOrigKillerId[rawId]
		local targetId = (execData and execData.KillerId) or resolveReplacementAnimId(skinData, mergedCfg, animIdMap, realTrack, mappedKey) or rawId
		local lTrack = acquireAnimTrack(targetId)
		if not lTrack then return end

		local fadeTime = 0
		local entry = {
			Track = lTrack,
			TargetId = targetId,
			ExecData = execData,
			FadeTime = fadeTime,
			Correcting = false,
			WeightApplied = nil,
			Stopping = false,
		}
		activeTrackMap[realTrack] = entry
		syncEntryToReal(entry, realTrack, fadeTime, true)

		if isNarratorSkin(skinData) then
			local kl = tostring(mappedKey or realTrack.Animation.Name or ""):lower()
			if execData or kl:find("kill", 1, true) or kl:find("execution", 1, true) or kl:find("stab", 1, true) then
				spawnNarratorHandsForAction("Kill", realHRP, skinData, mergedCfg, targetId)
			elseif kl:find("observant", 1, true) or kl:find("teleport", 1, true) or kl:find("generator", 1, true) then
				spawnNarratorHandsForAction("Teleport", realHRP, skinData, mergedCfg, targetId)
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

	pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP_NAME) end)
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Last.Value, function()
		if not character.Parent or not realHRP.Parent or not localRig.Parent then
			destroyLocalRig()
			return
		end

		localHRP.CFrame = realHRP.CFrame

		for part in pairs(State.HiddenRealParts) do
			if part and part.Parent then
				if part.LocalTransparencyModifier ~= 1 then
					part.LocalTransparencyModifier = 1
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

		for i = #propSyncPairs, 1, -1 do
			local pair = propSyncPairs[i]
			local rp = pair.realPart
			if not rp or not rp.Parent then
				table.remove(propSyncPairs, i)
			else
				local t = rp.Transparency
				for _, lp in ipairs(pair.localParts) do
					if lp and lp.Parent and lp.Transparency ~= t then
						lp.Transparency = t
					end
				end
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
						pcall(function() vt:AdjustSpeed(kt.Speed) end)
					end
					if math.abs(vt.TimePosition - kt.TimePosition) > 0.12 then
						pcall(function() vt.TimePosition = math.clamp(kt.TimePosition, 0, vt.Length) end)
					end
				end
			end
		end

		for rTrack, entry in pairs(activeTrackMap) do
			local lTrack = entry.Track
			if not rTrack or not rTrack.IsPlaying then
				-- The real track stopped. Let the local copy fade out over the
				-- same short window instead of cutting the pose off abruptly.
				if not entry.Stopping then
					entry.Stopping = true
					entry.StopTime = os.clock()
					entry.WeightApplied = 0
					if lTrack then
						pcall(function() lTrack:AdjustWeight(0, 0.12) end)
					end
				end
				if not lTrack or os.clock() - (entry.StopTime or 0) >= 0.14 then
					activeTrackMap[rTrack] = nil
					if lTrack then
						releaseAnimTrack(entry.TargetId, lTrack, 0)
					end
				end
			elseif lTrack then
				entry.Stopping = false
				entry.StopTime = nil
				local baseSpeed = computeTargetSpeed(rTrack, lTrack)
				entry.BaseSpeed = baseSpeed
				if not entry.ExecData and lTrack.Priority ~= rTrack.Priority then
					lTrack.Priority = rTrack.Priority
				end
				if lTrack.Looped ~= rTrack.Looped then
					lTrack.Looped = rTrack.Looped
				end
				local realFinished = not rTrack.Looped and type(rTrack.Length) == "number"
					and rTrack.Length > 0 and rTrack.TimePosition >= rTrack.Length - 0.01
				if not lTrack.IsPlaying then
					if not realFinished then
						syncEntryToReal(entry, rTrack, 0, true)
					end
				else
					followTrackWeight(entry, rTrack)
					applyTrackPhase(entry, rTrack, false)
					if not entry.Correcting and math.abs(lTrack.Speed - baseSpeed) > 0.01 then
						pcall(function() lTrack:AdjustSpeed(baseSpeed) end)
					end
				end
			else
				activeTrackMap[rTrack] = nil
			end
		end
	end)

	return true
end

local function hookAndPurgeSounds(character, soundIdMap, soundNameMap, origSoundFlat, newSoundFlat, newVols)
	if not next(soundIdMap) and not next(soundNameMap) and not next(origSoundFlat or {}) then
		return
	end

	local origSoundSet = {}
	for _, id in pairs(origSoundFlat or {}) do origSoundSet[id] = true end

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

	local function processAudio(inst, isLocalScope)
		if not inst or not inst.Parent then return end
		local isSound = inst:IsA("Sound")
		local isAudioPlayer = inst:IsA("AudioPlayer")
		if not isSound and not isAudioPlayer then return end

		local rawId = isSound and inst.SoundId or inst.AssetId
		local curId = normalizeAssetId(rawId)

		if curId and inst:GetAttribute("__SCSwappedId") == curId then
			return
		end

		local newId = curId and soundIdMap[curId]
		if not newId and isLocalScope then
			local nl = inst.Name:lower()
			if not UNSAFE_SOUND_NAMES[nl] and #nl >= 3 then
				newId = soundNameMap[nl]
			end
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
		elseif curId and origSoundSet[curId] and not protectedSet[curId] then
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
		local c3
		c3 = inst.Destroying:Connect(function()
			c1:Disconnect()
			c2:Disconnect()
			c3:Disconnect()
			State.AudioWatcherConns[inst] = nil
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
	scanContainer(workspace.CurrentCamera, false, false)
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

local function applySkinToCharacter(character, skinData)
	if not character or not skinData then return false, "No character" end
	if isExcludedChar(skinData.SourceCharName) or isExcludedChar(skinData.CharName) or isExcludedSkin(skinData.Id, skinData.Name, skinData.CharName) then
		return false, "Disabled character/skin"
	end
	if not isInMatch(character) then return false, "Match only (Saved)" end
	if not isSameCharacter(character, skinData.CharName) then return false, "Saved for " .. skinData.CharName end

	clearActiveHooks(true)
	restorePatchedConfigs()

	local origSkinId = character:GetAttribute("__OriginalSkinName")
	if type(origSkinId) ~= "string" then
		origSkinId = character:GetAttribute("SkinName") or ""
		pcall(function() character:SetAttribute("__OriginalSkinName", origSkinId) end)
	end

	local origSkinFolder = (origSkinId ~= "")
		and resolvePath(ReplicatedStorage, { "Assets", "Skins", skinData.Category, skinData.CharName, origSkinId })
		or nil

	local origMergedCfg = getMergedConfigForSkin(skinData.Category, skinData.CharName, origSkinFolder)
	local newMergedCfg = getMergedConfigForSkin(skinData.Category, skinData.SourceCharName, skinData.Folder)

	if type(newMergedCfg.Sounds) == "table" and not newMergedCfg.Sounds.TerrorRadiusThemes then
		local baseCfg = safeRequire({ "Assets", skinData.Category, skinData.CharName, "Config" })
		if baseCfg and type(baseCfg.Sounds) == "table" and baseCfg.Sounds.TerrorRadiusThemes then
			newMergedCfg.Sounds.TerrorRadiusThemes = baseCfg.Sounds.TerrorRadiusThemes
		end
	end

	local animMap = buildReverseIdMap(
		origMergedCfg and origMergedCfg.Animations,
		newMergedCfg and newMergedCfg.Animations,
		false
	)

	local origAudioCombined = {
		Sounds = origMergedCfg and origMergedCfg.Sounds or {},
		Voicelines = origMergedCfg and origMergedCfg.Voicelines or {},
	}
	local newAudioCombined = {
		Sounds = newMergedCfg and newMergedCfg.Sounds or {},
		Voicelines = newMergedCfg and newMergedCfg.Voicelines or {},
	}
	local soundMap, soundNameMap, origSoundFlat, newSoundFlat, newVols = buildReverseIdMap(
		origAudioCombined,
		newAudioCombined,
		true
	)

	local actorInfo = getLiveActorInfo(character)
	if actorInfo and type(actorInfo.Config) == "table" then
		applyMergedConfigInPlace(actorInfo.Config, newMergedCfg)
		reloadChaseTheme(actorInfo)
	end

	local vlBank = buildVoicelineBank(newMergedCfg)
	local origAnimIdToKey = {}
	if origMergedCfg and type(origMergedCfg.Animations) == "table" then
		local origAnimFlat = flattenAssetTable(origMergedCfg.Animations, "")
		for key, id in pairs(origAnimFlat) do
			origAnimIdToKey[id] = key
		end
	end

	local sourceRig, lifeModel = getSkinRig3D(skinData, { Timeout = CONFIG.PreviewTimeout, AllowBaseFallback = true })
	local okRig = false
	if sourceRig then
		okRig = spawnClientOnlyVisualRig(character, sourceRig, lifeModel, skinData, origMergedCfg, newMergedCfg, animMap, vlBank, origAnimIdToKey)
	end

	hookAndPurgeSounds(character, soundMap, soundNameMap, origSoundFlat, newSoundFlat, newVols)
	hookVoiceActedAndVoicelines(character, newMergedCfg, vlBank, origAnimIdToKey)

	if okRig then
		return true, "Applied (Client-Only 3D + Audio)"
	end
	return true, "Applied (Audio + Theme)"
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

LocalPlayer.CharacterAdded:Connect(function(char)
	task.spawn(onCharacterReady, char)
end)

local function watchMatchFolder(folder)
	if not folder then return end
	folder.ChildAdded:Connect(function(child)
		task.spawn(function()
			task.wait(0.35)
			if child == LocalPlayer.Character or child:GetAttribute("Username") == LocalPlayer.Name then
				onCharacterReady(child)
			end
		end)
	end)
end

local wsPlayers = workspace:FindFirstChild("Players")
if wsPlayers then
	watchMatchFolder(wsPlayers:FindFirstChild("Killers"))
	watchMatchFolder(wsPlayers:FindFirstChild("Survivors"))
end

--// UI Construction (Obsidian Blood Moon Theme)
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
	Size = UDim2.fromOffset(78, 30),
	Position = UDim2.new(0, 10, 0, 52),
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.08,
	Font = Enum.Font.GothamBold,
	Text = "SKINS",
	TextColor3 = THEME.AccentHover,
	TextSize = 11,
	Visible = false,
	ZIndex = 20,
}, ScreenGui)
addCorner(ToggleBtn, 7)
addStroke(ToggleBtn, THEME.Accent, 1.4)

local openSize = IsMobile and UDim2.new(0.97, 0, 1, -66) or UDim2.fromScale(0.78, 0.80)
local openPos = IsMobile and UDim2.new(0.015, 0, 0, 56) or UDim2.fromScale(0.11, 0.10)
local closedSize = IsMobile and UDim2.new(0.91, 0, 0.92, -66) or UDim2.fromScale(0.72, 0.72)
local closedPos = IsMobile and UDim2.new(0.045, 0, 0.04, 56) or UDim2.fromScale(0.14, 0.14)

local MainFrame = create("Frame", {
	Name = "MainFrame",
	Size = openSize,
	Position = openPos,
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.02,
	ClipsDescendants = true,
	Visible = false,
}, ScreenGui)
addCorner(MainFrame, 12)
addStroke(MainFrame, THEME.Accent, 1.5)

local TopGlowLine = create("Frame", {
	Size = UDim2.new(1, 0, 0, 2),
	Position = UDim2.fromOffset(0, 0),
	BackgroundColor3 = THEME.AccentHover,
	BorderSizePixel = 0,
	ZIndex = 10,
}, MainFrame)
create("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, THEME.AccentDark),
		ColorSequenceKeypoint.new(0.5, THEME.AccentHover),
		ColorSequenceKeypoint.new(1, THEME.AccentDark),
	}),
}, TopGlowLine)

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
	Size = IsMobile and UDim2.fromOffset(310, 128) or UDim2.fromOffset(360, 136),
	Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = THEME.BgMain,
	BackgroundTransparency = 0.02,
	ZIndex = 30,
}, ScreenGui)
addCorner(LoadingFrame, 10)
addStroke(LoadingFrame, THEME.Accent, 1.5)

create("TextLabel", {
	Size = UDim2.new(1, -80, 0, 24),
	Position = UDim2.fromOffset(14, 12),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "SKIN CHANGER",
	TextColor3 = THEME.AccentHover,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 31,
}, LoadingFrame)

local BtnSkipLoad = create("TextButton", {
	Size = UDim2.fromOffset(54, 22),
	Position = UDim2.new(1, -66, 0, 13),
	BackgroundColor3 = THEME.AccentDark,
	Font = Enum.Font.GothamBold,
	Text = "SKIP",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	AutoButtonColor = false,
	ZIndex = 32,
}, LoadingFrame)
addCorner(BtnSkipLoad, 5)
addStroke(BtnSkipLoad, THEME.Accent, 1)

local LblLoadPhase = create("TextLabel", {
	Size = UDim2.new(1, -28, 0, 16),
	Position = UDim2.fromOffset(14, 42),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamSemibold,
	Text = "Initializing modules...",
	TextColor3 = THEME.TextMain,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 31,
}, LoadingFrame)

local BarBg = create("Frame", {
	Size = UDim2.new(1, -28, 0, 10),
	Position = UDim2.fromOffset(14, 68),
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

local LblLoadDetail = create("TextLabel", {
	Size = UDim2.new(0.70, 0, 0, 16),
	Position = UDim2.fromOffset(14, 88),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "Loading skins, audio & voicelines...",
	TextColor3 = THEME.TextMuted,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 31,
}, LoadingFrame)

local LblLoadPct = create("TextLabel", {
	Size = UDim2.new(0.25, 0, 0, 16),
	Position = UDim2.new(0.75, -14, 0, 88),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "0%",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 31,
}, LoadingFrame)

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
		if previewIdleTrack then
			pcall(function() previewIdleTrack:AdjustSpeed(1) end)
		end
		tweenProp(MainFrame, 0.22, { Size = openSize, Position = openPos }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	else
		if previewIdleTrack then
			pcall(function() previewIdleTrack:AdjustSpeed(0) end)
		end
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

UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == CONFIG.ToggleKey then
		setMenuOpen(not menuOpen)
	end
end)

local TopBar = create("Frame", {
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundColor3 = THEME.BgPanel,
	BorderSizePixel = 0,
}, MainFrame)

create("Frame", {
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = THEME.Border,
	BorderSizePixel = 0,
}, TopBar)

local TopLeft = create("Frame", {
	Size = UDim2.new(1, -50, 1, 0),
	Position = UDim2.fromOffset(10, 0),
	BackgroundTransparency = 1,
}, TopBar)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 8),
}, TopLeft)

create("TextLabel", {
	Size = UDim2.fromOffset(102, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "SKIN CHANGER",
	TextColor3 = THEME.AccentHover,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
}, TopLeft)

local function makeTopBtn(text, w, active)
	local btn = create("TextButton", {
		Size = UDim2.fromOffset(w, 26),
		BackgroundColor3 = active and THEME.Accent or THEME.BgCard,
		Font = Enum.Font.GothamBold,
		Text = text,
		TextColor3 = active and THEME.TextDark or THEME.TextMuted,
		TextSize = 11,
		AutoButtonColor = false,
	}, TopLeft)
	addCorner(btn, 6)
	addStroke(btn, active and THEME.AccentHover or THEME.BorderSoft, 1)
	return btn
end

local TabKillers = makeTopBtn("KILLERS (0)", 108, true)
local TabSurvivors = makeTopBtn("SURVIVORS (0)", 120, false)

local BtnClose = create("TextButton", {
	Size = UDim2.fromOffset(28, 26),
	Position = UDim2.new(1, -36, 0.5, -13),
	BackgroundColor3 = THEME.AccentDark,
	Font = Enum.Font.GothamBold,
	Text = "X",
	TextColor3 = THEME.AccentHover,
	TextSize = 12,
	AutoButtonColor = false,
}, TopBar)
addCorner(BtnClose, 6)
addStroke(BtnClose, THEME.Accent, 1)
BtnClose.MouseButton1Click:Connect(function() setMenuOpen(false) end)

local CharBar = create("ScrollingFrame", {
	Size = UDim2.new(1, -12, 0, 54),
	Position = UDim2.fromOffset(6, 44),
	BackgroundColor3 = THEME.BgPanel,
	ScrollBarThickness = 2,
	ScrollBarImageColor3 = THEME.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
}, MainFrame)
addCorner(CharBar, 7)
addStroke(CharBar, THEME.BorderSoft, 1)

create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 5) }, CharBar)
create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, CharBar)

local Body = create("Frame", {
	Size = UDim2.new(1, -12, 1, -108),
	Position = UDim2.fromOffset(6, 102),
	BackgroundTransparency = 1,
}, MainFrame)

local LeftPanel = create("Frame", {
	Size = UDim2.new(0.56, -3, 1, 0),
	BackgroundColor3 = THEME.BgPanel,
}, Body)
addCorner(LeftPanel, 7)
addStroke(LeftPanel, THEME.BorderSoft, 1)

local SearchBox = create("TextBox", {
	Size = UDim2.new(1, -12, 0, 28),
	Position = UDim2.fromOffset(6, 6),
	BackgroundColor3 = THEME.BgInput,
	Font = Enum.Font.Gotham,
	PlaceholderText = "Search skins...",
	PlaceholderColor3 = THEME.TextMuted,
	Text = "",
	TextColor3 = THEME.TextMain,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
}, LeftPanel)
addCorner(SearchBox, 6)
addStroke(SearchBox, THEME.Border, 1)
create("UIPadding", { PaddingLeft = UDim.new(0, 10) }, SearchBox)

local SkinGrid = create("ScrollingFrame", {
	Size = UDim2.new(1, -12, 1, -44),
	Position = UDim2.fromOffset(6, 39),
	BackgroundTransparency = 1,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = THEME.Accent,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, LeftPanel)

create("UIGridLayout", {
	CellSize = UDim2.new(0.325, -3, 0, 104),
	CellPadding = UDim2.fromOffset(5, 5),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, SkinGrid)

local RightPanel = create("Frame", {
	Size = UDim2.new(0.44, -3, 1, 0),
	Position = UDim2.new(0.56, 3, 0, 0),
	BackgroundColor3 = THEME.BgPanel,
}, Body)
addCorner(RightPanel, 7)
addStroke(RightPanel, THEME.BorderSoft, 1)

local PreviewBox = create("Frame", {
	Size = UDim2.new(1, -12, 0.65, 0),
	Position = UDim2.fromOffset(6, 6),
	BackgroundColor3 = THEME.BgInput,
	ClipsDescendants = true,
}, RightPanel)
addCorner(PreviewBox, 7)
addStroke(PreviewBox, THEME.Border, 1)

create("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(34, 18, 24)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(16, 13, 18)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 9, 13)),
	}),
}, PreviewBox)

local Viewport = create("ViewportFrame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(224, 218, 226),
	LightColor = Color3.fromRGB(255, 255, 255),
	LightDirection = Vector3.new(0.35, -0.45, 0.90),
	ZIndex = 3,
}, PreviewBox)

local PreviewWorld = create("WorldModel", {}, Viewport)
local PreviewCam = create("Camera", { FieldOfView = CONFIG.PreviewFOV }, Viewport)
Viewport.CurrentCamera = PreviewCam

local Lbl3DTitle = create("TextLabel", {
	Size = UDim2.fromOffset(120, 16),
	Position = UDim2.fromOffset(7, 5),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "3D Preview",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 4,
}, PreviewBox)

local Lbl3DState = create("TextLabel", {
	Size = UDim2.new(1, -14, 0, 16),
	Position = UDim2.new(0, 7, 1, -19),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "Drag to rotate",
	TextColor3 = THEME.TextMuted,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 4,
}, PreviewBox)

local isDragging, dragStartX, lastX, currentYaw, previewModel, previewDist, previewTargetDist, previewCamY = false, 0, 0, CONFIG.PreviewDefaultYaw, nil, 8.5, 8.5, 0.35
local previewIdleAnim = nil
local previewCanRetry = false
local previewFrameDims = nil
local render3DPreview

local function stopPreviewIdle()
	if previewIdleTrack then
		pcall(function()
			previewIdleTrack:Stop(0)
			previewIdleTrack:Destroy()
		end)
		previewIdleTrack = nil
	end
	if previewIdleAnim then
		pcall(function() previewIdleAnim:Destroy() end)
		previewIdleAnim = nil
	end
end

local function updatePreviewCamera()
	if not previewModel then return end
	local camPos = Vector3.new(math.sin(currentYaw) * previewDist, previewCamY, math.cos(currentYaw) * previewDist)
	PreviewCam.CFrame = CFrame.lookAt(camPos, Vector3.new(0, 0, 0))
end

PreviewBox.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDragging = true
		dragStartX = input.Position.X
		lastX = input.Position.X
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position.X - lastX
		lastX = input.Position.X
		currentYaw -= delta * 0.015
		updatePreviewCamera()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if isDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		local moved = math.abs(input.Position.X - dragStartX)
		isDragging = false
		if moved < 6 and previewCanRetry and State.SelectedSkin and render3DPreview then
			render3DPreview(State.SelectedSkin, true)
		end
	end
end)

local previewRequestId = 0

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
	for _, d in ipairs(model:GetDescendants()) do
		if d.ClassName == "Motor6D" or d.ClassName == "Weld" or d.ClassName == "WeldConstraint" then
			local p0, p1 = d.Part0, d.Part1
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				adj[p0] = adj[p0] or {}
				adj[p1] = adj[p1] or {}
				table.insert(adj[p0], p1)
				table.insert(adj[p1], p0)
			end
		elseif d.ClassName == "RigidConstraint" then
			local a0, a1 = d.Attachment0, d.Attachment1
			local p0 = a0 and a0.Parent
			local p1 = a1 and a1.Parent
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				adj[p0] = adj[p0] or {}
				adj[p1] = adj[p1] or {}
				table.insert(adj[p0], p1)
				table.insert(adj[p1], p0)
			end
		end
	end
	local connected = {}
	if not root then return connected end
	local queue = { root }
	connected[root] = true
	local head = 1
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

local function computePreviewBounds(model, connected, root)
	local fullMinX, fullMinY, fullMinZ = math.huge, math.huge, math.huge
	local fullMaxX, fullMaxY, fullMaxZ = -math.huge, -math.huge, -math.huge
	local coreMinX, coreMinY, coreMinZ = math.huge, math.huge, math.huge
	local coreMaxX, coreMaxY, coreMaxZ = -math.huge, -math.huge, -math.huge
	local fullFound, coreFound = false, false

	local hasConnected = connected and next(connected) ~= nil
	local rootPos = root and root.Position or Vector3.new(0, 0, 0)

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not shouldIgnoreBoundPart(d) then
			local isConn = (not hasConnected) or connected[d] == true
			if isConn or (d.Position - rootPos).Magnitude <= 16 then
				local cfPart = d.CFrame
				local sz = d.Size
				local r = cfPart.RightVector * (sz.X * 0.5)
				local u = cfPart.UpVector * (sz.Y * 0.5)
				local f = cfPart.LookVector * (sz.Z * 0.5)

				local extX = math.abs(r.X) + math.abs(u.X) + math.abs(f.X)
				local extY = math.abs(r.Y) + math.abs(u.Y) + math.abs(f.Y)
				local extZ = math.abs(r.Z) + math.abs(u.Z) + math.abs(f.Z)
				local p = cfPart.Position

				local minX, maxX = p.X - extX, p.X + extX
				local minY, maxY = p.Y - extY, p.Y + extY
				local minZ, maxZ = p.Z - extZ, p.Z + extZ

				if minX < fullMinX then fullMinX = minX end
				if minY < fullMinY then fullMinY = minY end
				if minZ < fullMinZ then fullMinZ = minZ end
				if maxX > fullMaxX then fullMaxX = maxX end
				if maxY > fullMaxY then fullMaxY = maxY end
				if maxZ > fullMaxZ then fullMaxZ = maxZ end
				fullFound = true

				if CORE_LIMB_NAMES[d.Name] then
					if minX < coreMinX then coreMinX = minX end
					if minY < coreMinY then coreMinY = minY end
					if minZ < coreMinZ then coreMinZ = minZ end
					if maxX > coreMaxX then coreMaxX = maxX end
					if maxY > coreMaxY then coreMaxY = maxY end
					if maxZ > coreMaxZ then coreMaxZ = maxZ end
					coreFound = true
				end
			end
		end
	end

	if not fullFound then
		local bcf, bsz = model:GetBoundingBox()
		return bcf.Position, bsz.X, bsz.Y, bsz.Z
	end

	local fullCenter = Vector3.new((fullMinX + fullMaxX) * 0.5, (fullMinY + fullMaxY) * 0.5, (fullMinZ + fullMaxZ) * 0.5)
	local fullSize = Vector3.new(fullMaxX - fullMinX, fullMaxY - fullMinY, fullMaxZ - fullMinZ)

	if coreFound then
		local coreCenter = Vector3.new((coreMinX + coreMaxX) * 0.5, (coreMinY + coreMaxY) * 0.5, (coreMinZ + coreMaxZ) * 0.5)
		local coreSize = Vector3.new(coreMaxX - coreMinX, coreMaxY - coreMinY, coreMaxZ - coreMinZ)

		local centerX = coreCenter.X * 0.78 + fullCenter.X * 0.22
		local centerZ = coreCenter.Z * 0.78 + fullCenter.Z * 0.22
		local centerY = fullCenter.Y
		if fullSize.Y > coreSize.Y * 1.40 then
			centerY = coreCenter.Y * 0.65 + fullCenter.Y * 0.35
		end

		local frameW = math.min(fullSize.X, math.max(coreSize.X * 1.55, coreSize.X + 1.5))
		local frameH = math.min(fullSize.Y, math.max(coreSize.Y * 1.40, coreSize.Y + 1.5))
		local frameD = math.min(fullSize.Z, math.max(coreSize.Z * 1.75, coreSize.Z + 1.5))

		return Vector3.new(centerX, centerY, centerZ), frameW, frameH, frameD
	end

	return fullCenter, fullSize.X, fullSize.Y, fullSize.Z
end

local function getViewportAspect()
	local absSize = Viewport.AbsoluteSize
	if absSize.X > 10 and absSize.Y > 10 then
		return absSize.X / absSize.Y
	end
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local approxW = (IsMobile and (vp.X * 0.97) or (vp.X * 0.78)) * 0.44 - 18
	local approxH = ((IsMobile and (vp.Y - 66) or (vp.Y * 0.80)) - 108) * 0.65
	if approxW > 10 and approxH > 10 then
		return approxW / approxH
	end
	return 1.25
end

local function computeHeroDistance(frameW, frameH, frameD)
	local fovRad = math.rad(PreviewCam.FieldOfView)
	local halfTan = math.tan(fovRad * 0.5)
	if halfTan <= 0 then return 8.0 end

	local aspect = getViewportAspect()
	local halfH = math.max(frameH, 1) * 0.5
	local halfW = math.max(frameW, 1) * 0.5
	local halfD = math.max(frameD, 0.5) * 0.5

	local distH = (halfH / halfTan) * 1.10 + (halfD * 0.30)
	local distW = (halfW / (halfTan * math.max(aspect, 0.55))) * 1.14 + (halfD * 0.30)
	return math.clamp(math.max(distH, distW), 3.2, 24.0)
end

Viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if previewModel and previewFrameDims then
		previewTargetDist = computeHeroDistance(previewFrameDims.w, previewFrameDims.h, previewFrameDims.d)
		previewDist = previewTargetDist
		updatePreviewCamera()
	end
end)

render3DPreview = function(skinData, forceRetry)
	previewRequestId += 1
	local myReq = previewRequestId
	previewCanRetry = false
	previewFrameDims = nil

	stopPreviewIdle()
	PreviewWorld:ClearAllChildren()
	previewModel = nil

	if not skinData then
		Lbl3DTitle.Text = "3D Preview"
		Lbl3DState.Text = "Drag to rotate"
		return
	end
	Lbl3DTitle.Text = "Loading 3D..."
	Lbl3DState.Text = "Drag to rotate"

	task.delay(CONFIG.PreviewTimeout + 2.5, function()
		if myReq == previewRequestId and Lbl3DTitle.Text == "Loading 3D..." then
			previewCanRetry = true
			Lbl3DTitle.Text = "3D Preview"
			Lbl3DState.Text = "3D timeout (tap to retry)"
		end
	end)

	task.spawn(function()
		task.wait(0.04)
		if myReq ~= previewRequestId or State.SelectedSkin ~= skinData then return end

		local okRun = pcall(function()
			local rig, lifeModel, isFallback = getSkinRig3D(skinData, {
				ForceRetry = forceRetry == true,
				Timeout = CONFIG.PreviewTimeout,
				AllowBaseFallback = true,
			})
			if myReq ~= previewRequestId or State.SelectedSkin ~= skinData then return end

			if not rig then
				previewCanRetry = true
				Lbl3DTitle.Text = "3D Preview"
				Lbl3DState.Text = "3D unavailable (tap to retry)"
				return
			end

			local okClone, clone = pcall(function() return rig:Clone() end)
			if myReq ~= previewRequestId or State.SelectedSkin ~= skinData then
				if okClone and clone then pcall(function() clone:Destroy() end) end
				return
			end
			if not okClone or not clone then
				previewCanRetry = true
				Lbl3DTitle.Text = "3D Preview"
				Lbl3DState.Text = "3D clone failed (tap to retry)"
				return
			end

			local mergedCfg = getMergedConfigForSkin(skinData.Category, skinData.SourceCharName, skinData.Folder)

			if RigBuilderMod and type(RigBuilderMod.SanitizeRig) == "function" then
				pcall(RigBuilderMod.SanitizeRig, clone)
			end
			if lifeModel and RigBuilderMod and type(RigBuilderMod.ApplyLifeAppearance) == "function" then
				pcall(RigBuilderMod.ApplyLifeAppearance, clone, lifeModel)
			end
			if isNarratorSkin(skinData) then
				purgeNarratorVoidstarFromRig(clone)
			elseif skinData.CharName == "Noli" and not clone:FindFirstChild("Voidstar") then
				pcall(attachNoliVoidstarToRig, clone, mergedCfg, skinData)
			end
			if RigBuilderMod and type(RigBuilderMod.ApplyExpression) == "function" then
				pcall(RigBuilderMod.ApplyExpression, clone, mergedCfg)
			end

			local root = getRigRootPart(clone)
			local connected = collectConnectedParts(root, clone)

			for _, d in ipairs(clone:GetDescendants()) do
				if PREVIEW_STRIP_CLASSES[d.ClassName] then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
					if d == root or not connected[d] then
						d.Anchored = true
					else
						d.Anchored = false
					end
				elseif d.ClassName == "Humanoid" then
					d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					d.PlatformStand = true
					d.AutoRotate = false
					d.EvaluateStateMachine = false
				end
			end

			if myReq ~= previewRequestId or State.SelectedSkin ~= skinData then
				clone:Destroy()
				return
			end

			if root then
				if root:IsA("BasePart") then
					root.PivotOffset = CFrame.new()
				end
				clone.PrimaryPart = root
			end
			clone.WorldPivot = CFrame.new()
			clone.Parent = PreviewWorld
			pcall(function() clone:PivotTo(CFrame.new(0, 0, 0)) end)

			local frontYaw = CONFIG.PreviewDefaultYaw
			local orientPart = clone:FindFirstChild("HumanoidRootPart")
				or clone:FindFirstChild("Torso")
				or clone:FindFirstChild("UpperTorso")
				or root
			if orientPart and orientPart:IsA("BasePart") then
				local lv = orientPart.CFrame.LookVector
				if math.abs(lv.X) > 0.01 or math.abs(lv.Z) > 0.01 then
					frontYaw = math.atan2(lv.X, lv.Z)
				end
			end

			local idleId = nil
			if mergedCfg and type(mergedCfg.Animations) == "table" then
				idleId = normalizeAssetId(mergedCfg.Animations.Idle)
			end
			idleId = idleId or CONFIG.PreviewIdleFallback

			local hum = clone:FindFirstChildOfClass("Humanoid")
			if not hum then
				hum = Instance.new("Humanoid")
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				hum.PlatformStand = true
				hum.AutoRotate = false
				hum.EvaluateStateMachine = false
				hum.Parent = clone
			end
			local animator = hum:FindFirstChildOfClass("Animator")
			if not animator then
				animator = Instance.new("Animator")
				animator.Parent = hum
			end

			local animObj = Instance.new("Animation")
			animObj.AnimationId = idleId
			local okTrack, track = pcall(function() return animator:LoadAnimation(animObj) end)
			if okTrack and track then
				track.Looped = true
				track.Priority = Enum.AnimationPriority.Idle
				track:Play(0)
				if not menuOpen then
					pcall(function() track:AdjustSpeed(0) end)
				end
				previewIdleAnim = animObj
				previewIdleTrack = track
				task.wait(0.05)
				if myReq ~= previewRequestId or State.SelectedSkin ~= skinData then
					stopPreviewIdle()
					clone:Destroy()
					return
				end
			else
				animObj:Destroy()
			end

			local centerPos, frameW, frameH, frameD = computePreviewBounds(clone, connected, root)
			if centerPos.Magnitude == centerPos.Magnitude then
				pcall(function() clone:PivotTo(CFrame.new(-centerPos)) end)
				previewFrameDims = { w = frameW, h = frameH, d = frameD }
				previewTargetDist = computeHeroDistance(frameW, frameH, frameD)
				previewCamY = math.clamp(frameH * 0.06, 0.2, 0.65)
			else
				previewFrameDims = { w = 4.2, h = 5.5, d = 2.2 }
				previewTargetDist = 8.0
				previewCamY = 0.35
			end

			previewModel = clone
			currentYaw = frontYaw
			previewDist = previewTargetDist * 1.05
			updatePreviewCamera()
			Lbl3DTitle.Text = "3D Preview"

			task.spawn(function()
				local startTime = os.clock()
				local dur = 0.14
				while myReq == previewRequestId and previewModel == clone do
					local alpha = math.clamp((os.clock() - startTime) / dur, 0, 1)
					local eased = 1 - (1 - alpha) ^ 3
					previewDist = previewTargetDist * (1.05 - 0.05 * eased)
					updatePreviewCamera()
					if alpha >= 1 then break end
					RunService.RenderStepped:Wait()
				end
			end)

			if isFallback then
				previewCanRetry = true
				Lbl3DState.Text = "Base rig (tap to retry)"
			else
				previewCanRetry = false
				Lbl3DState.Text = "Drag to rotate"
			end
		end)

		if not okRun and myReq == previewRequestId then
			previewCanRetry = true
			Lbl3DTitle.Text = "3D Preview"
			Lbl3DState.Text = "3D error (tap to retry)"
		end
	end)
end

local InfoBox = create("Frame", {
	Size = UDim2.new(1, -12, 0.20, 0),
	Position = UDim2.new(0, 6, 0.65, 8),
	BackgroundTransparency = 1,
}, RightPanel)

local LblSkinName = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "Select a skin",
	TextColor3 = THEME.TextMain,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, InfoBox)

local LblQuote = create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.fromOffset(0, 19),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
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
	Font = Enum.Font.GothamSemibold,
	Text = "Ready",
	TextColor3 = THEME.AccentHover,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
}, InfoBox)

local ActionRow = create("Frame", {
	Size = UDim2.new(1, -12, 0, 34),
	Position = UDim2.new(0, 6, 1, -40),
	BackgroundTransparency = 1,
}, RightPanel)

local BtnApply = create("TextButton", {
	Size = UDim2.new(0.65, -3, 1, 0),
	BackgroundColor3 = THEME.Accent,
	Font = Enum.Font.GothamBold,
	Text = "EQUIP",
	TextColor3 = THEME.TextDark,
	TextSize = 12,
	AutoButtonColor = false,
}, ActionRow)
addCorner(BtnApply, 7)
addStroke(BtnApply, THEME.AccentHover, 1)

local BtnReset = create("TextButton", {
	Size = UDim2.new(0.35, -3, 1, 0),
	Position = UDim2.new(0.65, 3, 0, 0),
	BackgroundColor3 = THEME.AccentDark,
	Font = Enum.Font.GothamBold,
	Text = "RESET",
	TextColor3 = THEME.AccentHover,
	TextSize = 11,
	AutoButtonColor = false,
}, ActionRow)
addCorner(BtnReset, 6)
addStroke(BtnReset, THEME.Accent, 1)

local function updateActionButtons()
	local s = State.SelectedSkin
	if not s then BtnApply.Text = "EQUIP"; return end
	local eq = State.EquippedByChar[s.CharName]
	BtnApply.Text = (eq and eq.Id == s.Id and eq.SourceCharName == s.SourceCharName) and "EQUIPPED" or "EQUIP"
end

local function selectSkin(skinData)
	State.SelectedSkin = skinData
	LblSkinName.Text = skinData.Name
	LblQuote.Text = skinData.Quote ~= "" and skinData.Quote or "No description"
	render3DPreview(skinData)
	updateActionButtons()
end

local selectedCardStroke = nil
local charBtnRefs = {}

local function refreshSkinGrid()
	selectedCardStroke = nil
	for _, c in ipairs(SkinGrid:GetChildren()) do
		if c.ClassName == "TextButton" then c:Destroy() end
	end

	local bucket = State.Index[State.ActiveTab]
	local charData = State.SelectedChar and bucket[State.SelectedChar]
	if not charData then return end

	local query = State.SearchText:lower()
	local hasQuery = query ~= ""
	for _, skin in ipairs(charData.Skins) do
		if not hasQuery or skin.NameLower:find(query, 1, true) or skin.IdLower:find(query, 1, true) then
			local card = create("TextButton", {
				BackgroundColor3 = THEME.BgCard,
				Text = "",
				AutoButtonColor = false,
			}, SkinGrid)
			addCorner(card, 6)
			local isSel = (State.SelectedSkin == skin)
			local stroke = addStroke(card, isSel and THEME.AccentHover or THEME.BorderSoft, isSel and 1.6 or 1)
			if isSel then selectedCardStroke = stroke end

			local thumb = create("ImageLabel", {
				Size = UDim2.new(1, -6, 1, -24),
				Position = UDim2.fromOffset(3, 3),
				BackgroundColor3 = THEME.BgInput,
				Image = skin.Image,
				ScaleType = Enum.ScaleType.Crop,
			}, card)
			addCorner(thumb, 4)

			create("TextLabel", {
				Size = UDim2.new(1, -6, 0, 18),
				Position = UDim2.new(0, 3, 1, -19),
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamSemibold,
				Text = skin.Name,
				TextColor3 = THEME.TextMain,
				TextSize = 10,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, card)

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
		addCorner(btn, 6)
		local stroke = addStroke(btn, isSel and THEME.AccentHover or THEME.BorderSoft, isSel and 1.6 or 1)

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
			Font = Enum.Font.GothamSemibold,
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
		end)
	end

	refreshSkinGrid()
end

local function setTab(tabName)
	State.ActiveTab = tabName
	State.SelectedChar = nil
	local isK = (tabName == "Killers")

	tweenProp(TabKillers, 0.14, { BackgroundColor3 = isK and THEME.Accent or THEME.BgCard })
	TabKillers.TextColor3 = isK and THEME.TextDark or THEME.TextMuted
	local stK = TabKillers:FindFirstChildOfClass("UIStroke")
	if stK then stK.Color = isK and THEME.AccentHover or THEME.BorderSoft end

	tweenProp(TabSurvivors, 0.14, { BackgroundColor3 = (not isK) and THEME.Accent or THEME.BgCard })
	TabSurvivors.TextColor3 = (not isK) and THEME.TextDark or THEME.TextMuted
	local stS = TabSurvivors:FindFirstChildOfClass("UIStroke")
	if stS then stS.Color = (not isK) and THEME.AccentHover or THEME.BorderSoft end

	refreshCharBar()
end

TabKillers.MouseButton1Click:Connect(function() setTab("Killers") end)
TabSurvivors.MouseButton1Click:Connect(function() setTab("Survivors") end)

local searchSeq = 0
SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	State.SearchText = SearchBox.Text
	searchSeq += 1
	local mySeq = searchSeq
	task.delay(0.08, function()
		if mySeq == searchSeq then
			refreshSkinGrid()
		end
	end)
end)

BtnApply.MouseButton1Click:Connect(function()
	pulseButton(BtnApply)
	if not State.SelectedSkin then return end
	State.EquippedByChar[State.SelectedSkin.CharName] = State.SelectedSkin

	local char = LocalPlayer.Character
	if char and isInMatch(char) then
		if isSameCharacter(char, State.SelectedSkin.CharName) then
			local _, msg = applySkinToCharacter(char, State.SelectedSkin)
			LblStatus.Text = msg
		else
			LblStatus.Text = "Saved for " .. State.SelectedSkin.CharName
		end
	else
		LblStatus.Text = "Saved for Match (" .. State.SelectedSkin.CharName .. ")"
	end
	updateActionButtons()
end)

BtnReset.MouseButton1Click:Connect(function()
	pulseButton(BtnReset)
	if not State.SelectedSkin then return end
	State.EquippedByChar[State.SelectedSkin.CharName] = nil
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
	updateActionButtons()
	LblStatus.Text = "Original skin restored"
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
	if skinsRoot then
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
	TabKillers.Text = string.format("KILLERS (%d)", kCount)
	TabSurvivors.Text = string.format("SURVIVORS (%d)", sCount)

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

	refreshCharBar()
	LblStatus.Text = string.format("Ready! %d skins", total)
	setLoadProgress(1, "Ready!", string.format("%d skins loaded", total))
	task.wait(0.25)
	finishLoadingScreen()
end)
