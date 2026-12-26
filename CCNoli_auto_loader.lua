local url = "https://raw.githubusercontent.com/lzzsnzl/Skins/refs/heads/main/Lzzsnz"
local src = game:HttpGet(url)
if type(src) ~= "string" or #src < 100000 then error("Failed to download base script") end
local function patch(old, new)
	local i, j = src:find(old, 1, true)
	if not i then error("Patch target not found") end
	src = src:sub(1, i - 1) .. new .. src:sub(j + 1)
end
patch([==[
	RepoApiUrl = "https://api.github.com/repos/lzzsnzl/Skin-changer-json/contents",
	MetaFile = CONFIG.DataFolder .. "/_manifest.json",
]==], [==[
	RepoApiUrl = "https://api.github.com/repos/lzzsnzl/Skin-changer-json/contents",
	Offline = true,
	MetaFile = CONFIG.DataFolder .. "/_manifest.json",
]==])
patch([==[
	local function httpFetchRaw(url)
		local ok, body = pcall(function() return game:HttpGet(url) end)
]==], [==[
	local function httpFetchRaw(url)
		if DATA_CACHE.Offline then return nil end
		local ok, body = pcall(function() return game:HttpGet(url) end)
]==])
patch([==[
	local function fetchRepoIndex()
		local body = nil
]==], [==[
	local function fetchRepoIndex()
		if DATA_CACHE.Offline then return nil end
		local body = nil
]==])
patch([==[
	function DATA_CACHE.CheckForUpdates(force)
		if DATA_CACHE.Updating or not canFS() then return 0 end
]==], [==[
	function DATA_CACHE.CheckForUpdates(force)
		if DATA_CACHE.Offline then return 0 end
		if DATA_CACHE.Updating or not canFS() then return 0 end
]==])
patch([==[
local function customAudioFetchRaw(url, fileName)
	local ok, body = pcall(function() return game:HttpGet(url) end)
]==], [==[
local function customAudioFetchRaw(url, fileName)
	if DATA_CACHE.Offline then return nil end
	local ok, body = pcall(function() return game:HttpGet(url) end)
]==])
patch([==[

	local protectedSet = {}
]==], [==[

	local muteSet = {}
	for id in pairs(foreignAudioIds or {}) do muteSet[id] = true end
	for k, id in pairs(origSoundFlat or {}) do
		local kl = tostring(k):lower()
		if kl:find("voiceline", 1, true) or kl:find("voice", 1, true)
			or kl:find("dialog", 1, true) or kl:find("speech", 1, true) then
			muteSet[id] = true
		end
	end

	local protectedSet = {}
]==])
patch([==[
			end
		elseif curId and (origSoundSet[curId] or isStrayOriginalVoiceline(inst, isLocalScope)) and not protectedSet[curId] then
			saveAudio(inst)
]==], [==[
			end
		elseif curId and (muteSet[curId] or isStrayOriginalVoiceline(inst, isLocalScope)) and not protectedSet[curId] then
			saveAudio(inst)
]==])
patch([==[
			if inst.IsPlaying then pcall(function() inst:Stop() end) end
		elseif inst:GetAttribute("__SCMuted") and curId and not origSoundSet[curId] then
			local saved = State.OriginalAudioState[inst]
]==], [==[
			if inst.IsPlaying then pcall(function() inst:Stop() end) end
		elseif inst:GetAttribute("__SCMuted") and curId and not muteSet[curId] and not isStrayOriginalVoiceline(inst, isLocalScope) then
			local saved = State.OriginalAudioState[inst]
]==])
patch([==[
					newMergedCfg.Sounds = sCopy
				end
			end
		end
]==], [==[
					newMergedCfg.Sounds = sCopy
				end
			end
		end
	end
	if isContentCreatorNoli(skinData) and type(newMergedCfg) == "table" then
		local rawCfg = type(skinData.Config) == "table" and skinData.Config or nil
		local explicitlyDisabled = rawCfg ~= nil and (
			rawCfg.Voicelines == false
			or rawCfg.DisableVoicelines == true
			or rawCfg.NoVoicelines == true
			or rawCfg.MuteVoicelines == true
		)
		if not explicitlyDisabled then
			local baseCfg = safeRequire({ "Assets", skinData.Category, skinData.CharName, "Config" })
			local baseVl = baseCfg and baseCfg.Voicelines
			if type(baseVl) ~= "table" and baseCfg and type(baseCfg.Sounds) == "table" then
				baseVl = baseCfg.Sounds.Voicelines
			end
			if type(baseVl) == "table" then
				local dst = type(newMergedCfg.Voicelines) == "table" and newMergedCfg.Voicelines or {}
				for evName, evVal in pairs(baseVl) do
					if dst[evName] == nil then
						dst[evName] = IO.Copy(evVal)
					end
				end
				newMergedCfg.Voicelines = dst
			end
		end
]==])
patch([==[
	GameInv.Installed = true
	pcall(GameInv.MirrorJasonSkinsToSlasher)
	GameInv.BuildLookup()
]==], [==[
	GameInv.Installed = true
	GameInv.BuildLookup()
]==])
patch([==[

GOLDEN_LMS.Init()
end
]==], [==[

end
]==])
patch([==[
local function getLucidePacks()
	if LucidePacksCache then return LucidePacksCache end
]==], [==[
local function getLucidePacks()
	if DATA_CACHE.Offline then return {} end
	if LucidePacksCache then return LucidePacksCache end
]==])
patch([==[

task.spawn(function()
	local mode = chooseExecutionMode()
	if mode == "full" then
		runFullMode()
	else
		runLiteMode()
	end
end)

]==], [==[

task.spawn(function() end)

]==])
patch([==[
		scheduleSurvivorHudRefresh()
	end)
end
]==], [==[
		scheduleSurvivorHudRefresh()
	end)
end

task.spawn(function()
	task.spawn(function()
		local pgui = LocalPlayer:FindFirstChild("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 10)
		if not pgui then return end
		local oldToast = pgui:FindFirstChild("CCNoliLoadedToast")
		if oldToast then oldToast:Destroy() end
		local gui = Instance.new("ScreenGui")
		gui.Name = "CCNoliLoadedToast"
		gui.ResetOnSpawn = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 999999
		gui.Parent = pgui
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.Position = UDim2.new(0.5, 0, 0, 60)
		frame.Size = UDim2.fromOffset(340, 40)
		frame.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		frame.BackgroundTransparency = 0.1
		frame.BorderSizePixel = 0
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(228, 228, 234)
		stroke.Thickness = 1
		stroke.Transparency = 0.3
		stroke.Parent = frame
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -16, 1, 0)
		label.Position = UDim2.fromOffset(8, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamMedium
		label.Text = "ccnoli已加载by 飞机带翅膀"
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextScaled = true
		label.Parent = frame
		local tweenService = game:GetService("TweenService")
		task.delay(4, function()
			local tw1 = tweenService:Create(frame, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
			local tw2 = tweenService:Create(label, TweenInfo.new(0.25), { TextTransparency = 1 })
			local tw3 = tweenService:Create(stroke, TweenInfo.new(0.25), { Transparency = 1 })
			tw1:Play()
			tw2:Play()
			tw3:Play()
			task.delay(0.35, function()
				if gui.Parent then gui:Destroy() end
			end)
		end)
	end)

	local function isCCNoliText(s)
		if type(s) ~= "string" then return false end
		local l = s:lower()
		return l:find("ccnoli", 1, true) ~= nil
			or l:find("contentcreator", 1, true) ~= nil
			or l:find("content_creator", 1, true) ~= nil
			or l:find("content creator", 1, true) ~= nil
	end

	local function readConfig(folder)
		local cfgScript = folder and folder:FindFirstChild("Config")
		if cfgScript and cfgScript:IsA("ModuleScript") then
			local ok, res = pcall(require, cfgScript)
			if ok and type(res) == "table" then return res end
		end
		return nil
	end

	local function unhideCfg(cfg)
		if type(cfg) ~= "table" then return end
		if table.isfrozen(cfg) and type(setreadonly) == "function" then
			pcall(setreadonly, cfg, false)
		end
		pcall(function()
			cfg.Hidden = false
			cfg.HideInInventory = false
			cfg.NotInInventory = false
			cfg.HideFromInventory = false
			cfg.Unlisted = false
			cfg.Disabled = false
			local d = cfg.DisplayName or cfg.Name
			if type(d) ~= "string" or d == "" or d:sub(1, 1) == "#" or d:sub(1, 1) == "@" then
				cfg.DisplayName = "Content Creator Noli"
			end
		end)
	end

	local originalFolder, originalCfg, catName, charName = nil, nil, nil, nil
	local deadline = os.clock() + 15
	while os.clock() < deadline and not originalFolder do
		local skinsRoot = resolvePath(ReplicatedStorage, CONFIG.SkinsPath)
		if skinsRoot then
			for _, cn in ipairs({ "Killers", "Survivors" }) do
				local catFolder = skinsRoot:FindFirstChild(cn)
				if catFolder then
					for _, ch in ipairs(catFolder:GetChildren()) do
						if canonicalCharName(ch.Name) == "noli" then
							for _, sf in ipairs(ch:GetChildren()) do
								local cfg = readConfig(sf)
								local display = (cfg and (cfg.DisplayName or cfg.Name)) or sf.Name
								if isCCNoliText(sf.Name) or isCCNoliText(tostring(display)) then
									originalFolder = sf
									originalCfg = cfg
									catName = cn
									charName = ch.Name
									break
								end
							end
						end
						if originalFolder then break end
					end
				end
				if originalFolder then break end
			end
		end
		if not originalFolder then task.wait(0.5) end
	end

	if not originalFolder then
		warn("[CCNoli] Content Creator Noli was not found in ReplicatedStorage")
		return
	end

	local parentFolder = originalFolder.Parent
	local aliasId = "ContentCreatorNoli"
	local aliasFolder = nil
	for _, child in ipairs(parentFolder:GetChildren()) do
		if child:GetAttribute("__SC_CCNoliAlias") then
			aliasFolder = child
			break
		end
	end
	if not aliasFolder then
		if parentFolder:FindFirstChild(aliasId) then
			local n = 2
			while parentFolder:FindFirstChild(aliasId .. "_" .. tostring(n)) do
				n += 1
			end
			aliasId = aliasId .. "_" .. tostring(n)
		end
		local okClone, cloned = pcall(function() return originalFolder:Clone() end)
		if okClone and cloned then
			cloned.Name = aliasId
			cloned:SetAttribute("__SC_CCNoliAlias", true)
			cloned:SetAttribute("Hidden", false)
			cloned.Parent = parentFolder
			aliasFolder = cloned
		end
	end
	if not aliasFolder then
		warn("[CCNoli] failed to create the visible alias folder")
		return
	end
	aliasId = aliasFolder.Name

	local aliasCfg = readConfig(aliasFolder)
	local origRead = originalCfg or readConfig(originalFolder)
	local backupCfgScript = aliasFolder:FindFirstChild("Config")
	if backupCfgScript then backupCfgScript = backupCfgScript:Clone() end
	local donorActive = false
	if aliasCfg and table.isfrozen(aliasCfg) then
		local candidates = {}
		local baseCfg = resolvePath(ReplicatedStorage, { "Assets", catName, charName, "Config" })
		if baseCfg and baseCfg:IsA("ModuleScript") then table.insert(candidates, baseCfg) end
		for _, sf in ipairs(parentFolder:GetChildren()) do
			if sf ~= aliasFolder then
				local c = sf:FindFirstChild("Config")
				if c and c:IsA("ModuleScript") then table.insert(candidates, c) end
			end
		end
		for _, cand in ipairs(candidates) do
			local okD, donorRes = pcall(require, cand)
			if okD and type(donorRes) == "table" then
				local okCl, dclone = pcall(function() return cand:Clone() end)
				if okCl and dclone then
					local old = aliasFolder:FindFirstChild("Config")
					if old then old:Destroy() end
					dclone.Name = "Config"
					dclone.Parent = aliasFolder
					local okR, res = pcall(require, dclone)
					if okR and type(res) == "table" and not table.isfrozen(res) and res ~= donorRes then
						aliasCfg = res
						donorActive = true
						break
					else
						pcall(function() dclone:Destroy() end)
					end
				end
			end
		end
		if not donorActive and backupCfgScript then
			local cur = aliasFolder:FindFirstChild("Config")
			if cur then cur:Destroy() end
			backupCfgScript.Name = "Config"
			backupCfgScript.Parent = aliasFolder
		end
	end
	if type(origRead) == "table" and aliasCfg ~= origRead then
		if aliasCfg == nil then aliasCfg = origRead end
		if type(aliasCfg) == "table" then
			for k, v in pairs(origRead) do
				pcall(function() aliasCfg[k] = v end)
			end
		end
	end
	unhideCfg(aliasCfg)
	for _, attr in ipairs({ "Hidden", "HideInInventory", "NotInInventory", "HideFromInventory", "Unlisted", "Disabled" }) do
		pcall(function() aliasFolder:SetAttribute(attr, false) end)
	end

	local display = (aliasCfg and (aliasCfg.DisplayName or aliasCfg.Name)) or originalFolder.Name
	display = tostring(display)
	if display == "" or display:sub(1, 1) == "#" or display:sub(1, 1) == "@" then
		display = "Content Creator Noli"
	end
	local img = (origRead and (origRead.RenderImage or origRead.Icon or origRead.Image)) or ""
	local skin = {
		Id = aliasId,
		Name = display,
		NameLower = display:lower(),
		IdLower = aliasId:lower(),
		Quote = tostring((origRead and (origRead.Quote or origRead.Description)) or ""),
		Image = tostring(img),
		Folder = originalFolder,
		Config = aliasCfg,
		Behavior = nil,
		BehaviorScript = originalFolder:FindFirstChild("Behavior"),
		BehaviorLoaded = false,
		CharName = charName,
		SourceCharName = charName,
		Category = catName,
	}
	State.Index[catName] = State.Index[catName] or {}
	State.Index[catName][charName] = { Name = charName, Icon = tostring(img), Skins = { skin } }

	if GameInv and type(GameInv.Install) == "function" then
		pcall(GameInv.Install)
	end
	print("[CCNoli] injected into native inventory:", aliasId)

	task.spawn(function()
		local pd = LocalPlayer:FindFirstChild("PlayerData") or LocalPlayer:WaitForChild("PlayerData", 30)
		if not pd then return end
		for _, root in ipairs(GameInv.FindSkinsRoots(pd)) do
			pcall(GameInv.InjectIntoRoot, root)
		end
		for _ = 1, 6 do
			task.wait(1)
			if not pd.Parent then break end
			for _, root in ipairs(GameInv.FindSkinsRoots(pd)) do
				pcall(GameInv.InjectIntoRoot, root)
			end
		end
	end)
end)
]==])
loadstring(src)()
