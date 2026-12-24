local PreviousConfig = {}
local savedConfig = _G.MM2 and _G.MM2.Config or _G.MM2Config
if type(savedConfig) == "table" then
    for name, group in pairs(savedConfig) do
        if type(group) == "table" then PreviousConfig[name] = table.clone(group) end
    end
end

if _G.MM2 and type(_G.MM2.Unload) == "function" then
	pcall(_G.MM2.Unload)
	_G.MM2 = nil
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Reborn = loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)))()

local roundModule: any = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CurrentRoundClient")
local moduleLoaded, CurrentRoundClient = pcall(require, roundModule)
assert(moduleLoaded, CurrentRoundClient)
local GameplayRemotes = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Gameplay")

local Window
local Unload
local Running = true

local RoleColors = {
	Murderer = Color3.fromRGB(255, 64, 64),
	Sheriff = Color3.fromRGB(64, 132, 255),
	Hero = Color3.fromRGB(255, 214, 64),
	Innocent = Color3.fromRGB(72, 220, 96),
	Zombie = Color3.fromRGB(150, 200, 50),
	Survivor = Color3.fromRGB(110, 200, 240),
	Freezer = Color3.fromRGB(150, 220, 250),
	Runner = Color3.fromRGB(60, 220, 120),
	Red = Color3.fromRGB(217, 35, 35),
	Blue = Color3.fromRGB(63, 176, 224),
	Juggernaut = Color3.fromRGB(217, 35, 35),
	Gladiator = Color3.fromRGB(63, 176, 224),
	Team1 = Color3.fromRGB(217, 35, 35),
	Team2 = Color3.fromRGB(63, 176, 224),
}

local HostileRoles = {
	Murderer = true,
	Zombie = true,
	Freezer = true,
	Juggernaut = true,
}

local LawRoles = {
	Sheriff = true,
	Hero = true,
	Survivor = true,
	Gladiator = true,
}

local Config = {
	ESP = {
		Enabled = false,
		Murderer = true,
		Sheriff = true,
		Innocent = true,
		Highlights = true,
		GunHighlight = true,
        Teammates = true,
        Opponents = true,
		Names = true,
		Distance = true,
		Tracers = false,
	},
	Movement = {
		SpeedEnabled = false,
		SpeedValue = 24,
		JumpEnabled = false,
		JumpValue = 60,
		InfJump = false,
		Noclip = false,
		Fly = false,
		FlySpeed = 80,
		ClickTp = false,
		ClickTpDist = 500,
	},
	Combat = {
		AutoThrow = false,
        AutoDodge = false,
		AutoShoot = false,
        LeadMarker = true,
		ShootRadius = 120,
		ThrowRadius = 120,
		AimRadius = 360,
	},
	Misc = {
		AntiTrap = false,
        FPSMode = false,
	},
}

for name, group in pairs(Config) do
    local previous = PreviousConfig[name]
    if previous then
        for key, value in pairs(previous) do
            if type(group[key]) == type(value) then group[key] = value end
        end
    end
end
local State: {[string]: any} = {
    PlayerData = {},
    KnifeSpeed = 96,
    Attacks = 0,
    Errors = 0,
}

local Connections = {}

local function connect(signal, fn)
	local connection = signal:Connect(function(...)
		if Running then
			local ok, err = pcall(fn, ...)
			if not ok then
				State.Errors += 1
				State.LastError = tostring(err)
			end
		end
	end)
	table.insert(Connections, connection)
	return connection
end

local Lighting = game:GetService("Lighting")
local fpsOriginals = setmetatable({}, {__mode = "k"})

local function reduceProperty(instance, property, value)
    local ok, current = pcall(function() return instance[property] end)
    if not ok or current == value then return end
    local properties = fpsOriginals[instance]
    if not properties then properties = {}; fpsOriginals[instance] = properties end
    if not properties[property] then properties[property] = {Original = current, Applied = value} end
    pcall(function() instance[property] = value end)
end

local function protectedEffect(instance)
    local parent = instance.Parent
    while parent and parent ~= Workspace do
        if parent:IsA("Tool") or parent:HasTag("ThrowingKnife") then return true end
        if parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid") then return true end
        parent = parent.Parent
    end
    return false
end

local function reduceEffect(instance)
    if instance:IsA("BloomEffect") or instance:IsA("DepthOfFieldEffect")
        or instance:IsA("SunRaysEffect") or instance:IsA("Clouds") then
        reduceProperty(instance, "Enabled", false)
    elseif instance:IsA("ParticleEmitter") and not protectedEffect(instance) then
        reduceProperty(instance, "Enabled", false)
    end
end

local function setFPSMode(enabled)
    Config.Misc.FPSMode = enabled == true
    if Config.Misc.FPSMode then
        reduceProperty(Lighting, "GlobalShadows", false)
        reduceProperty(Lighting, "EnvironmentSpecularScale", 0)
        local terrain = Workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            reduceProperty(terrain, "WaterWaveSize", 0)
            reduceProperty(terrain, "WaterWaveSpeed", 0)
            reduceProperty(terrain, "WaterReflectance", 0)
        end
        local ok, settings = pcall(function() return UserSettings():GetService("UserGameSettings") end)
        if ok then reduceProperty(settings, "SavedQualityLevel", Enum.SavedQualitySetting.QualityLevel1) end
        for _, instance in ipairs(Workspace:GetDescendants()) do reduceEffect(instance) end
        for _, instance in ipairs(Lighting:GetDescendants()) do reduceEffect(instance) end
    else
        for instance, properties in pairs(fpsOriginals) do
            for property, values in pairs(properties) do
                pcall(function()
                    if instance[property] == values.Applied then instance[property] = values.Original end
                end)
            end
        end
        table.clear(fpsOriginals)
    end
end

connect(Workspace.DescendantAdded, function(instance)
    if Config.Misc.FPSMode then reduceEffect(instance) end
end)
connect(Lighting.DescendantAdded, function(instance)
    if Config.Misc.FPSMode then reduceEffect(instance) end
end)

local function getCamera()
	return Workspace.CurrentCamera
end

local function getCharacter()
	return LocalPlayer.Character
end

local function getHumanoid()
	local character = getCharacter()
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local character = getCharacter()
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function getPlayerData(player)
	local data = State.PlayerData[player.Name] or State.PlayerData[tostring(player.UserId)] or State.PlayerData[player.UserId]
	if type(data) == "table" then
		return data
	end
	return nil
end

local RoleAliases = {
    innocent = "Innocent", sheriff = "Sheriff", hero = "Hero", murderer = "Murderer",
    zombie = "Zombie", survivor = "Survivor", freezer = "Freezer", runner = "Runner",
    red = "Red", redteam = "Red", teamred = "Red", blue = "Blue", blueteam = "Blue", teamblue = "Blue",
    team1 = "Team1", team2 = "Team2", juggernaut = "Juggernaut", gladiator = "Gladiator",
    vampire = "Vampire", hunter = "Hunter", assassin = "Assassin",
}
local function canonicalRole(value)
    if type(value) ~= "string" then return nil end
    local trimmed = value:match("^%s*(.-)%s*$")
    if trimmed == "" then return nil end
    return RoleAliases[trimmed:lower():gsub("[%s_%-]","")] or trimmed
end

local function getRole(player)
	local data = getPlayerData(player)
	local role = canonicalRole(data and data.Role) or canonicalRole(player:GetAttribute("Role"))
	if type(role) == "string" and role ~= "" then
		return role
	end
	return nil
end

local function isAlive(player)
    if player:GetAttribute("Alive") == false then return false end
    local data = getPlayerData(player)
    if not data and player:GetAttribute("Alive") ~= true then return false end
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    return (not data or data.Dead ~= true) and humanoid ~= nil and humanoid.Health > 0
end

local ModeAliases = {
    classic = "Classic", classicmode = "Classic", standard = "Classic", disguises = "Classic",
    assassin = "Assassin", assassinmode = "Assassin", infection = "Infection",
    freezetag = "FreezeTag", versus = "Versus", versusmode = "Versus", teams = "Teams",
    teamdeathmatch = "Teams", duel = "DuelMode", duels = "DuelMode", duelmode = "DuelMode",
    knifevsgun = "KnifeVsGun", gunvsgun = "GunVsGun", knifevsknife = "KnifeVsKnife",
    bothvsboth = "BothVsBoth", juggernaut = "Juggernaut", vampirehunt = "VampireHunt",
    lobby = "Lobby", lobbymode = "Lobby",
}
local TeamModes = {Versus = true, Teams = true, DuelMode = true, KnifeVsGun = true,
    GunVsGun = true, KnifeVsKnife = true, BothVsBoth = true, Infection = true,
    FreezeTag = true, Juggernaut = true, VampireHunt = true}
local RoleModes = {Red = "Versus", Blue = "Versus", Team1 = "DuelMode", Team2 = "DuelMode",
    Zombie = "Infection", Survivor = "Infection", Freezer = "FreezeTag", Runner = "FreezeTag",
    Juggernaut = "Juggernaut", Gladiator = "Juggernaut", Vampire = "VampireHunt", Hunter = "VampireHunt"}
local FactionRoles = {Red = "Team1", Blue = "Team2", Team1 = "Team1", Team2 = "Team2",
    Zombie = "Zombie", Survivor = "Survivor", Freezer = "Freezer", Runner = "Runner",
    Juggernaut = "Juggernaut", Gladiator = "Gladiator", Vampire = "Vampire", Hunter = "Hunter"}

local function modeKey(value)
    if type(value) ~= "string" or value == "" then return nil end
    return ModeAliases[value:lower():gsub("[%s_%-]", "")] or value
end

local function getMode()
    if game.PlaceId == 636649648 or game.PlaceId == 594100598 then return "Assassin" end
    local configured = modeKey(Workspace:GetAttribute("GameMode"))
    if State.RoundEnded then return configured or "Classic" end
    local eventMode = modeKey(State.Mode)
    if eventMode and eventMode ~= "Classic" then return eventMode end
    if configured == "Assassin" then return configured end
    local inferred = RoleModes[getRole(LocalPlayer)]
    if inferred then return inferred end
    if configured and configured ~= "Classic" then return configured end
    if State.TeamMode then
        if State.TeamSource == "Duel" then return "DuelMode" end
        return configured and TeamModes[configured] and configured or "Teams"
    end
    return eventMode or configured or "Classic"
end

local function teamKey(value)
    if typeof(value) == "Instance" and value:IsA("Team") then value = value.Name end
    if type(value) ~= "string" and type(value) ~= "number" then return nil end
    local key = tostring(value):lower():gsub("[%s_%-]", "")
    if key == "" or key == "0" or key == "none" or key == "neutral" or key == "lobby"
        or key == "waiting" or key == "spectator" or key == "spectators" or key == "playing" then return nil end
    if key == "red" or key == "redteam" or key == "teamred" or key == "team1" or key == "1" then return "Team1" end
    if key == "blue" or key == "blueteam" or key == "teamblue" or key == "team2" or key == "2" then return "Team2" end
    return key
end

local function getTeam(player)
    if State.RoundEnded then return nil end
    local data = getPlayerData(player)
    local explicit = data and (teamKey(data.Team) or teamKey(data.TeamName))
    if explicit then return explicit end
    local attribute = teamKey(player:GetAttribute("Team")) or teamKey(player:GetAttribute("TeamName"))
    if attribute then return attribute end
    local faction = FactionRoles[getRole(player)]
    if faction then return faction end
    local roster = State.Teams and State.Teams[player.Name]
    if roster then return roster end
    if not player.Neutral and player.Team then return teamKey(player.Team) end
    return nil
end

local function isTeamMode()
    if State.RoundEnded then return false end
    return State.TeamMode == true or TeamModes[getMode()] == true or getTeam(LocalPlayer) ~= nil
end

local function teamRelation(player)
    if not isTeamMode() then return nil end
    if player == LocalPlayer then return true end
    local mine, theirs = getTeam(LocalPlayer), getTeam(player)
    if mine and theirs then return mine == theirs end
    if State.TeamMates and State.TeamMates[player.Name] then return true end
    if State.TeamRosterKnown and isAlive(player) then return false end
    return nil
end

local function clearTeams(ended)
    State.RoleNotified, State.PendingRoleNotification = false, nil
    State.Teams, State.TeamMates = {}, {}
    State.TeamRosterKnown, State.TeamMode = false, false
    State.TeamSource, State.Mode = nil, nil
    State.TargetName, State.TargetId = nil, nil
    State.RoundEnded = ended == true
end

local function rosterPlayer(key, value)
    if typeof(value) == "Instance" and value:IsA("Player") then return value end
    local function resolve(identifier)
        if type(identifier) ~= "string" and type(identifier) ~= "number" then return nil end
        local named = Players:FindFirstChild(tostring(identifier))
        if named then return named end
        local id = tonumber(identifier)
        if id then
            for _, player in ipairs(Players:GetPlayers()) do if player.UserId == id then return player end end
        end
        return nil
    end
    if type(value) == "table" then
        local direct = resolve(value.UserId) or resolve(value.Name) or resolve(value.PlayerName)
        if direct then return direct end
    elseif type(value) == "string" or type(value) == "number" then
        local direct = resolve(value)
        if direct then return direct end
    end
    if value == true or type(value) == "table" then return resolve(key) end
    return nil
end

local function setTeamRoster(roster)
    if type(roster) ~= "table" then return end
    local teams, recognized = {}, false
    local groups = type(roster.Teams) == "table" and roster.Teams or roster
    for name, members in pairs(groups) do
        local side = teamKey(name)
        if (side == "Team1" or side == "Team2") and type(members) == "table" then
            recognized = true
            for key, value in pairs(members) do
                local player = rosterPlayer(key,value)
                if player then teams[player.Name] = side end
            end
        end
    end
    if not recognized then return end
    State.Teams = teams
    State.TeamMode, State.TeamSource = next(teams) ~= nil, next(teams) and "Duel" or nil
    State.TeamRosterKnown, State.TeamMates = false, {}
    if next(teams) then State.RoundEnded = false end
end

local function setTeamMates(list, complete)
    if type(list) ~= "table" then return end
    local names, hasAlly = {}, false
    local wasTeamMode = isTeamMode()
    for key, value in pairs(list) do
        local player = rosterPlayer(key,value)
        if player then names[player.Name] = true; if player ~= LocalPlayer then hasAlly = true end end
    end
    names[LocalPlayer.Name] = true
    State.TeamMates = names
    State.TeamRosterKnown = complete ~= false
    State.TeamMode = State.TeamMode or hasAlly or wasTeamMode
    if State.TeamMode then State.RoundEnded = false end
    if complete ~= false then State.TeamSource = State.TeamSource or "Teammates" end
end

local function recoverTeams()
    if State.RoundEnded then return end
    local cross = PlayerGui:FindFirstChild("CrossPlatform")
    local duels = cross and cross:FindFirstChild("Duels")
    local round = duels and duels:FindFirstChild("DuelRound")
    local container = round and round:FindFirstChild("Container")
    local display = container and container:FindFirstChild("DuelDisplay")
    if round and round.Visible and display and display.Visible then
        local roster = {}
        for _, name in ipairs({"Team1", "Team2"}) do
            roster[name] = {}
            local frame = display:FindFirstChild(name)
            if frame then
                for _, row in ipairs(frame:GetChildren()) do
                    if row:IsA("Frame") and Players:FindFirstChild(row.Name) then roster[name][row.Name] = true end
                end
            end
        end
        setTeamRoster(roster)
    elseif not State.TeamRosterKnown and not (State.Teams and State.Teams[LocalPlayer.Name]) then
        local names = {}
        for _, player in ipairs(Players:GetPlayers()) do
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            local marker = root and root:FindFirstChild("TeamMate")
            if isAlive(player) and marker and marker:IsA("BillboardGui") and marker.Enabled then names[#names + 1] = player.Name end
        end
        if #names > 0 then setTeamMates(names,false) end
    end
end

local allyColor = Color3.fromRGB(55, 190, 255)
local enemyColor = Color3.fromRGB(255, 85, 80)
local function playerColor(player, role)
    if isTeamMode() then
        local relation = teamRelation(player)
        local side = getTeam(player)
        local color = side == "Team1" and RoleColors.Red or side == "Team2" and RoleColors.Blue
        if not color and FactionRoles[role] then color = RoleColors[role] end
        if relation == true then return color or allyColor, "Ally" end
        if relation == false then return color or enemyColor, "Enemy" end
        return color or Color3.fromRGB(180,180,190), "Unknown team"
    end
    return RoleColors[role] or Color3.new(1,1,1), nil
end

local showTeammates = GameplayRemotes:FindFirstChild("ShowTeammates")
if showTeammates then connect(showTeammates.OnClientEvent,function(list) setTeamMates(list,true) end) end
local customGames = ReplicatedStorage.Remotes:FindFirstChild("CustomGames")
local duelStarted = customGames and customGames:FindFirstChild("DuelStarted")
if duelStarted then connect(duelStarted.OnClientEvent,setTeamRoster) end
local roundEnd = GameplayRemotes:FindFirstChild("RoundEndFade")
if roundEnd then connect(roundEnd.OnClientEvent,function() clearTeams(true) end) end
local loadingMap = GameplayRemotes:FindFirstChild("LoadingMap")
if loadingMap then connect(loadingMap.OnClientEvent,function() clearTeams(false) end) end
connect(Workspace:GetAttributeChangedSignal("GameMode"),function() clearTeams(false) end)
recoverTeams()

local function getDisplayRole(player)
    local role = getRole(player)
    if role ~= "Innocent" then return role or getTeam(player) end
    for _, parent in ipairs({player.Character, player:FindFirstChildOfClass("Backpack")}) do
        if parent then
            for _, tool in ipairs(parent:GetChildren()) do
                if tool:IsA("Tool") and tool:HasTag("Weapon_Gun") and tool.Name ~= "FakeGun" then return "Hero" end
            end
        end
    end
    return role
end

local function getTools()
	local knife, gun
	local function scan(parent)
		if not parent then
			return
		end
		for _, child in ipairs(parent:GetChildren()) do
			if child:IsA("Tool") then
				if child:HasTag("Weapon_Knife") then
					knife = knife or child
				elseif child:HasTag("Weapon_Gun") and child.Name ~= "FakeGun" then
					gun = gun or child
				end
			end
		end
	end
	scan(getCharacter())
	scan(LocalPlayer:FindFirstChildOfClass("Backpack"))
	return knife, gun
end

local function ensureEquipped(tool)
	if not tool then
		return false
	end
	local character = getCharacter()
	if not character then
		return false
	end
	if tool.Parent == character then
		return true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	humanoid:EquipTool(tool)
	local started = os.clock()
	while Running and tool.Parent ~= character and os.clock() - started < 0.5 do
		task.wait()
	end
	return Running and tool.Parent == character and getCharacter() == character
end


local function parseNumber(text, min, max, fallback)
	local value = tonumber(text)
	if not value or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.clamp(value, min, max)
end

local function notifyAssignedRole(value)
    if not Running or State.RoleNotified then return end
    local role = canonicalRole(value)
    if role ~= "Murderer" and role ~= "Innocent" and role ~= "Sheriff" then return end
    if not Window then State.PendingRoleNotification = role; return end
    Window:Notify({Title = "Your role", Description = role, Type = "info", Duration = 3})
    State.RoleNotified, State.PendingRoleNotification = true, nil
end

local ESP = {}
ESP.Entries = {}

local highlightFolder

local function getHighlightFolder()
	if highlightFolder and highlightFolder.Parent == Workspace then
		return highlightFolder
	end
	if highlightFolder then
		highlightFolder:Destroy()
	end
	highlightFolder = Instance.new("Folder")
	highlightFolder.Name = "MM2Highlights"
	highlightFolder.Parent = Workspace
	return highlightFolder
end

local function clearHighlight(entry)
	if entry.Highlight then
		entry.Highlight:Destroy()
		entry.Highlight = nil
	end
end

local function updateHighlight(entry, character, color)
	if not Config.ESP.Highlights then
		clearHighlight(entry)
		return
	end

	local folder = getHighlightFolder()
	local highlight = entry.Highlight
	if not highlight or highlight.Parent ~= folder then
		clearHighlight(entry)
		highlight = Instance.new("Highlight")
		highlight.Name = "MM2Highlight"
		highlight.FillTransparency = 0.55
		highlight.OutlineTransparency = 0
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Adornee = character
		highlight.FillColor = color
		highlight.OutlineColor = color
		highlight.Enabled = true
		highlight.Parent = folder
		entry.Highlight = highlight
		return
	end

	if highlight.Adornee ~= character then
		highlight.Adornee = character
	end
	if highlight.FillColor ~= color then
		highlight.FillColor = color
	end
	if highlight.OutlineColor ~= color then
		highlight.OutlineColor = color
	end
	if not highlight.Enabled then
		highlight.Enabled = true
	end
end

local function createEspEntry(player)
	local entry = {
		Player = player,
		Billboard = Instance.new("BillboardGui"),
		NameLabel = Instance.new("TextLabel"),
		DistanceLabel = Instance.new("TextLabel"),
	}
	entry.Billboard.Name = "MM2Esp"
	entry.Billboard.Size = UDim2.new(0, 240, 0, 44)
	entry.Billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
	entry.Billboard.AlwaysOnTop = true
	entry.Billboard.MaxDistance = 3000
	entry.Billboard.Enabled = false
	entry.Billboard.ResetOnSpawn = false
	entry.Billboard.Parent = PlayerGui

	entry.NameLabel.BackgroundTransparency = 1
	entry.NameLabel.Size = UDim2.new(1, 0, 0, 22)
	entry.NameLabel.Font = Enum.Font.GothamBold
	entry.NameLabel.TextSize = 14
	entry.NameLabel.TextStrokeTransparency = 0.2
	entry.NameLabel.TextColor3 = Color3.new(1, 1, 1)
	entry.NameLabel.Text = ""
	entry.NameLabel.Parent = entry.Billboard

	entry.DistanceLabel.BackgroundTransparency = 1
	entry.DistanceLabel.Size = UDim2.new(1, 0, 0, 18)
	entry.DistanceLabel.Position = UDim2.new(0, 0, 0, 24)
	entry.DistanceLabel.Font = Enum.Font.Gotham
	entry.DistanceLabel.TextSize = 12
	entry.DistanceLabel.TextStrokeTransparency = 0.3
	entry.DistanceLabel.TextColor3 = Color3.new(1, 1, 1)
	entry.DistanceLabel.Text = ""
	entry.DistanceLabel.Parent = entry.Billboard

	return entry
end

function ESP.Attach(player)
	if ESP.Entries[player] then
		return
	end
	ESP.Entries[player] = createEspEntry(player)
end

function ESP.Detach(player)
	local entry = ESP.Entries[player]
	if not entry then
		return
	end
	clearHighlight(entry)
	entry.Billboard:Destroy()
	ESP.Entries[player] = nil
end

function ESP.Clear()
	for player in pairs(ESP.Entries) do
		ESP.Detach(player)
	end
	if highlightFolder then
		highlightFolder:Destroy()
		highlightFolder = nil
	end
end

function ESP.WantedRole(role, player)
	if not Config.ESP.Enabled then
		return false
	end
    if player and isTeamMode() then
        local relation = teamRelation(player)
        if relation == true then return Config.ESP.Teammates end
        if relation == false then return Config.ESP.Opponents end
    end
	if role == "Murderer" or HostileRoles[role] then
		return Config.ESP.Murderer
	end
	if LawRoles[role] then
		return Config.ESP.Sheriff
	end
	return Config.ESP.Innocent
end

function ESP.Update()
	for player, entry in pairs(ESP.Entries) do
		if not entry.Billboard.Parent then
			ESP.Detach(player)
			ESP.Attach(player)
			entry = ESP.Entries[player]
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			clearHighlight(entry)
			entry.Billboard.Adornee = nil
			entry.Billboard.Enabled = false
			continue
		end

		local role = getDisplayRole(player)
		entry.Role = role
		local wanted = isAlive(player) and role ~= nil and ESP.WantedRole(role, player)
		if not wanted then
			clearHighlight(entry)
			entry.Billboard.Adornee = nil
			entry.Billboard.Enabled = false
			continue
		end

		local color, relation = playerColor(player, role)
        entry.Color = color
		updateHighlight(entry, character, color)

		entry.Billboard.Adornee = character:FindFirstChild("Head") or root
		entry.Billboard.Enabled = Config.ESP.Names or Config.ESP.Distance

		if Config.ESP.Names then
			entry.NameLabel.Text = player.DisplayName .. " | " .. (relation and relation .. " | " .. role or role)
			entry.NameLabel.TextColor3 = color
		else
			entry.NameLabel.Text = ""
		end

		if Config.ESP.Distance then
			local myRoot = getRoot()
			if myRoot then
				entry.DistanceLabel.Text = string.format("%d studs", math.floor((root.Position - myRoot.Position).Magnitude))
			else
				entry.DistanceLabel.Text = ""
			end
		else
			entry.DistanceLabel.Text = ""
		end
	end
end

for _, player in ipairs(Players:GetPlayers()) do
	if player ~= LocalPlayer then
		ESP.Attach(player)
	end
end
connect(Players.PlayerAdded, function(player)
	if player ~= LocalPlayer then
		ESP.Attach(player)
	end
end)
connect(Players.PlayerRemoving, ESP.Detach)

local Tracers = {}
Tracers.Entries = {}
Tracers.Active = false

if Drawing then
	local function attachTracer(player)
		if player == LocalPlayer or Tracers.Entries[player] then
			return
		end
		local line
		local ok = pcall(function()
			line = Drawing.new("Line")
			line.Thickness = 1
			line.Transparency = 0.7
			line.Visible = false
		end)
		if ok and line then
			Tracers.Entries[player] = line
		elseif line then
			pcall(function()
				line:Remove()
			end)
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		attachTracer(player)
	end
	connect(Players.PlayerAdded, attachTracer)
	connect(Players.PlayerRemoving, function(player)
		local line = Tracers.Entries[player]
		if line then
			Tracers.Entries[player] = nil
			pcall(function()
				line:Remove()
			end)
		end
	end)
end

function Tracers.Clear()
	for player, line in pairs(Tracers.Entries) do
		pcall(function()
			line:Remove()
		end)
		Tracers.Entries[player] = nil
	end
end

function Tracers.Update()
    if not Config.ESP.Enabled or not Config.ESP.Tracers then
        if Tracers.Active then
            for _, line in pairs(Tracers.Entries) do line.Visible = false end
            Tracers.Active = false
        end
        return
    end
    Tracers.Active = true
	local camera = getCamera()
	local myRoot = getRoot()
	if not camera or not myRoot then
		for _, line in pairs(Tracers.Entries) do
			line.Visible = false
		end
		return
	end
	local origin = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y)
	for player, line in pairs(Tracers.Entries) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local entry = ESP.Entries[player]
		local role = entry and entry.Role or getRole(player)
		local wanted = root and isAlive(player) and role ~= nil and ESP.WantedRole(role, player)
		if wanted and Config.ESP.Tracers then
			local point, onScreen = camera:WorldToViewportPoint(root.Position)
			if onScreen then
				line.Visible = true
				line.From = origin
				line.To = Vector2.new(point.X, point.Y)
				line.Color = entry and entry.Color or RoleColors[role] or Color3.new(1, 1, 1)
			else
				line.Visible = false
			end
		else
			line.Visible = false
		end
	end
end

local Movement = {}
local flyBodyVelocity = nil
local speedOriginals = setmetatable({}, {__mode = "k"})
local jumpOriginals = setmetatable({}, {__mode = "k"})
local collisionOriginals = setmetatable({}, {__mode = "k"})
local platformOriginals = setmetatable({}, {__mode = "k"})

local function applySpeed(humanoid)
	if speedOriginals[humanoid] == nil then
		speedOriginals[humanoid] = humanoid.WalkSpeed
	end
	humanoid.WalkSpeed = Config.Movement.SpeedValue
end

local function applyJump(humanoid)
	local original = jumpOriginals[humanoid]
	if not original then
		original = {}
		jumpOriginals[humanoid] = original
	end
	if humanoid.UseJumpPower then
		if original.JumpPower == nil then
			original.JumpPower = humanoid.JumpPower
		end
		humanoid.JumpPower = Config.Movement.JumpValue
	else
		if original.JumpHeight == nil then
			original.JumpHeight = humanoid.JumpHeight
		end
		humanoid.JumpHeight = Config.Movement.JumpValue / 7.2
	end
end

local function restoreSpeed()
	for humanoid, original in pairs(speedOriginals) do
		if humanoid.Parent then
			humanoid.WalkSpeed = original
		end
		speedOriginals[humanoid] = nil
	end
end

local function restoreJump()
	for humanoid, original in pairs(jumpOriginals) do
		if humanoid.Parent then
			if original.JumpPower ~= nil then
				humanoid.JumpPower = original.JumpPower
			end
			if original.JumpHeight ~= nil then
				humanoid.JumpHeight = original.JumpHeight
			end
		end
		jumpOriginals[humanoid] = nil
	end
end

local function restoreCollision()
	for part, original in pairs(collisionOriginals) do
		if part.Parent then
			part.CanCollide = original
		end
		collisionOriginals[part] = nil
	end
end

local function applyPlatformStand(humanoid)
	if humanoid and platformOriginals[humanoid] == nil then
		platformOriginals[humanoid] = humanoid.PlatformStand
	end
	if humanoid then
		humanoid.PlatformStand = true
	end
end

local function restorePlatformStand()
	for humanoid, original in pairs(platformOriginals) do
		if humanoid.Parent then
			humanoid.PlatformStand = original
		end
		platformOriginals[humanoid] = nil
	end
end
local mobileFly: {[string]: boolean} = {}
local mobileControls = {}
local flyKeys = {
	W = Vector3.new(0, 0, -1),
	S = Vector3.new(0, 0, 1),
	A = Vector3.new(-1, 0, 0),
	D = Vector3.new(1, 0, 0),
}

function Movement.Apply()
	local humanoid = getHumanoid()
	if Config.Movement.SpeedEnabled then
		if humanoid then
			applySpeed(humanoid)
		end
	else
		restoreSpeed()
	end
	if Config.Movement.JumpEnabled then
		if humanoid then
			applyJump(humanoid)
		end
	else
		restoreJump()
	end
end

local lastSpeedRequest = 0
local lastJumpRequest = 0

local function movementHeartbeat()
	local humanoid = getHumanoid()
	if not humanoid then
		return
	end
	local now = os.clock()
	if Config.Movement.SpeedEnabled and math.abs(humanoid.WalkSpeed - Config.Movement.SpeedValue) > 0.05 and now - lastSpeedRequest > 0.2 then
		lastSpeedRequest = now
		applySpeed(humanoid)
	end
	if Config.Movement.JumpEnabled and now - lastJumpRequest > 0.2 then
		local current = humanoid.UseJumpPower and humanoid.JumpPower or humanoid.JumpHeight * 7.2
		if math.abs(current - Config.Movement.JumpValue) > 0.05 then
			lastJumpRequest = now
			applyJump(humanoid)
		end
	end
	if Config.Movement.Noclip then
		local character = getCharacter()
		if character then
			for _, part in ipairs(character:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					if collisionOriginals[part] == nil then
						collisionOriginals[part] = part.CanCollide
					end
					part.CanCollide = false
				end
			end
		end
	end
end

local function onJumpRequest()
	if Config.Movement.InfJump then
		local humanoid = getHumanoid()
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end

local function ensureFlyPart()
	local root = getRoot()
	if not root then
		return
	end
	if flyBodyVelocity and flyBodyVelocity.Parent == root then
		return
	end
	if flyBodyVelocity then
		flyBodyVelocity:Destroy()
		flyBodyVelocity = nil
	end
	flyBodyVelocity = Instance.new("BodyVelocity")
	flyBodyVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
	flyBodyVelocity.Velocity = Vector3.zero
	flyBodyVelocity.Parent = root
end

local function removeFlyPart()
	if flyBodyVelocity then
		flyBodyVelocity:Destroy()
		flyBodyVelocity = nil
	end
end

local function flyRenderStep()
	if not Config.Movement.Fly then
		return
	end
	local root = getRoot()
	local camera = getCamera()
	if not root then
		removeFlyPart()
		restorePlatformStand()
		return
	end
	if not camera then
		if flyBodyVelocity and flyBodyVelocity.Parent then
			flyBodyVelocity.Velocity = Vector3.zero
		end
		return
	end
	ensureFlyPart()
	if not flyBodyVelocity then
		return
	end
	local humanoid = getHumanoid()
	if humanoid and platformOriginals[humanoid] == nil then
		applyPlatformStand(humanoid)
	end
	local move = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or mobileFly.W then
		move = move + flyKeys.W
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or mobileFly.S then
		move = move + flyKeys.S
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or mobileFly.A then
		move = move + flyKeys.A
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or mobileFly.D then
		move = move + flyKeys.D
	end
	local vertical = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) or mobileFly.Space then
		vertical = vertical + 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or mobileFly.LeftControl then
		vertical = vertical - 1
	end
	local worldMove = camera.CFrame:VectorToWorldSpace(move)
	worldMove = Vector3.new(worldMove.X, 0, worldMove.Z) + Vector3.new(0, vertical, 0)
	if worldMove.Magnitude > 0.01 then
		flyBodyVelocity.Velocity = worldMove.Unit * Config.Movement.FlySpeed
	else
		flyBodyVelocity.Velocity = Vector3.zero
	end
end

local function setFly(enabled)
	Config.Movement.Fly = enabled
    table.clear(mobileFly)
    for _, control in ipairs(mobileControls) do control:SetMobileButton(enabled) end
	if enabled then
		ensureFlyPart()
		local root = getRoot()
		if root and flyBodyVelocity and flyBodyVelocity.Parent == root then
			applyPlatformStand(getHumanoid())
		end
	else
		removeFlyPart()
		restorePlatformStand()
	end
end

connect(UserInputService.WindowFocusReleased, function() table.clear(mobileFly) end)
connect(LocalPlayer.CharacterRemoving, function()
    table.clear(mobileFly)
	removeFlyPart()
	restorePlatformStand()
	restoreSpeed()
	restoreJump()
	restoreCollision()
	lastSpeedRequest = 0
	lastJumpRequest = 0
end)

local function teleportToPoint(point)
    if not Config.Movement.ClickTp then return end
    local root, camera = getRoot(), getCamera()
    if not root or not camera then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {getCharacter()}
    local unitRay = camera:ViewportPointToRay(point.X, point.Y)
    local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 5000, params)
    if result then root.CFrame = CFrame.new(result.Position + Vector3.new(0, 3, 0)) end
end

local function onInputBegan(inputObject, gameProcessed)
	if gameProcessed then
		return
	end
	if Config.Movement.ClickTp and inputObject.UserInputType == Enum.UserInputType.MouseButton1 and UserInputService:IsKeyDown(Enum.KeyCode.T) then
        teleportToPoint(UserInputService:GetMouseLocation())
	end
end

local Opponents = {
    Zombie = {Survivor = true},
    Survivor = {Zombie = true},
    Freezer = {Runner = true},
    Runner = {Freezer = true},
    Red = {Blue = true},
    Blue = {Red = true},
    Team1 = {Team2 = true},
    Team2 = {Team1 = true},
    Juggernaut = {Gladiator = true},
    Gladiator = {Juggernaut = true},
}
local function identifierMatches(value, player)
    if typeof(value) == "Instance" then return value == player or value == player.Character end
    if type(value) == "number" then return value == player.UserId end
    if type(value) == "string" then
        return value == player.Name or tonumber(value) == player.UserId
    end
    return false
end

local function allowedTarget(myRole, role, weapon, mode, assigned, teammate)
    myRole, role, mode = canonicalRole(myRole), canonicalRole(role), modeKey(mode)
    if teammate then return false end
    if mode == "Assassin" then return assigned == true end
    local opponents = Opponents[myRole]
    if opponents then return opponents[role] == true end
    if myRole == "Murderer" then
        return role == "Innocent" or role == "Sheriff" or role == "Hero"
    end
    if weapon == "Gun" and (myRole == "Sheriff" or myRole == "Hero" or myRole == "Innocent") then
        return role == "Murderer"
    end
    return false
end

local function assignedTarget()
    if State.TargetId or State.TargetName then return State.TargetId or State.TargetName end
    local mine = getPlayerData(LocalPlayer)
    if mine and mine.Target ~= nil then return mine.Target end
    local main = PlayerGui:FindFirstChild("MainGUI")
    local gameUI = main and main:FindFirstChild("Game")
    local target = gameUI and gameUI:FindFirstChild("Target3")
    local label = target and target:FindFirstChild("TargetName")
    if target and target.Visible and label and label:IsA("TextLabel") then return label.Text end
    return nil
end

local function isEnemy(player, weapon)
    if State.RoundEnded or player == LocalPlayer or not isAlive(player) then return false end
    local mode = getMode()
    if mode == "Lobby" then return false end
    if mode == "Assassin" then return identifierMatches(assignedTarget(), player) end
    local relation = teamRelation(player)
    if relation ~= nil then return relation == false end
    if isTeamMode() then return false end
    local myRole, role = getRole(LocalPlayer), getRole(player)
    if getMode() ~= "Assassin" and (not myRole or not role) then return false end
    return allowedTarget(myRole, role, weapon, getMode(), identifierMatches(assignedTarget(), player), false)
end

local function interceptTime(offset, velocity, speed)
    local a = velocity:Dot(velocity) - speed * speed
    local b = 2 * offset:Dot(velocity)
    local c = offset:Dot(offset)
    if c < 0.000001 then return 0 end
    if math.abs(a) < 0.000001 then
        if math.abs(b) < 0.000001 then return nil end
        local t = -c / b
        return t >= 0 and t or nil
    end
    local discriminant = b * b - 4 * a * c
    if discriminant < 0 then return nil end
    local root = math.sqrt(discriminant)
    local t1, t2 = (-b - root) / (2 * a), (-b + root) / (2 * a)
    if t1 >= 0 and t2 >= 0 then return math.min(t1, t2) end
    if t1 >= 0 then return t1 end
    if t2 >= 0 then return t2 end
    return nil
end

local motion = setmetatable({}, {__mode = "k"})
local function validVelocity(value)
    if typeof(value) ~= "Vector3" then return Vector3.zero end
    local magnitude = value.Magnitude
    return magnitude == magnitude and magnitude <= 300 and value or Vector3.zero
end

local function estimateMotion(previous, position, reported, now, grounded)
    reported = validVelocity(reported)
    local dt = previous and now - previous.t or 0
    local velocity, measured, acceleration = reported, reported, Vector3.zero
    local reset = not previous or dt <= 0 or dt > .3
        or (position - previous.position).Magnitude > math.max(10, dt * 180)
    if not reset then
        local raw = (position - previous.position) / dt
        if reported.Magnitude > 1 and (raw - reported).Magnitude > 40 then raw = reported end
        measured = previous.measured:Lerp(raw, 1 - math.exp(-24 * dt))
        local changed = (reported - previous.reported).Magnitude > 8
        local stopped = reported.Magnitude < .5 and previous.reported.Magnitude > 3
        if stopped then velocity = Vector3.zero
        elseif changed then velocity = reported
        elseif reported.Magnitude < .1 then velocity, measured = raw, raw
        else velocity = reported:Lerp(measured, .18) end
        if not changed and not stopped and reported.Magnitude >= .1 then velocity = previous.velocity:Lerp(velocity, 1 - math.exp(-36 * dt)) end
        if stopped then measured = Vector3.zero end
        local delta = (velocity - previous.velocity) * Vector3.new(1, 0, 1) / dt
        if delta.Magnitude > 60 then delta = delta.Unit * 60 end
        if not stopped and delta:Dot(previous.acceleration) > 0 then
            acceleration = previous.acceleration:Lerp(delta, 1 - math.exp(-18 * dt))
        end
        if previous.acceleration.Magnitude < .1 and delta.Magnitude > .1 and not stopped then acceleration = delta * .25 end
    end
    if grounded then velocity = Vector3.new(velocity.X, 0, velocity.Z) end
    return {t = now, position = position, reported = reported, velocity = validVelocity(velocity),
        measured = validVelocity(measured), acceleration = acceleration, grounded = grounded,
        groundY = not reset and previous.groundY or nil, groundAt = not reset and previous.groundAt or 0}
end

local function predictPosition(position, velocity, acceleration, airborne, gravity, floorY, time)
    local bend = math.min(time, .12)
    local horizontal = position + velocity * Vector3.new(1, 0, 1) * time + acceleration * (.5 * bend * bend)
    local y = airborne and position.Y + velocity.Y * time - .5 * gravity * time * time or position.Y
    if airborne and floorY then y = math.max(floorY, y) end
    return Vector3.new(horizontal.X, y, horizontal.Z)
end

local function constrainedPosition(position, velocity, acceleration, airborne, gravity, floorY, time, limits)
    if not limits then return predictPosition(position, velocity, acceleration, airborne, gravity, floorY, time) end
    local point = predictPosition(position, velocity, acceleration, false, gravity, nil, time)
    if limits.wallTime and time > limits.wallTime then
        local contact = predictPosition(position, velocity, acceleration, false, gravity, nil, limits.wallTime)
        local duration = math.min(time - limits.wallTime, limits.slideDuration or math.huge)
        point = contact + limits.slideVelocity * duration
    end
    local fall = not airborne and limits.fallTime
    local falling = airborne and velocity.Y - gravity * time <= 0 or fall and time >= fall
    local y = position.Y
    if airborne then y += velocity.Y * time - .5 * gravity * time * time
    elseif fall and time > fall then y -= .5 * gravity * (time - fall) ^ 2 end
    local ceiling = position.Y + (airborne and math.max(velocity.Y, 0) ^ 2 / (2 * math.max(gravity, .001)) or .5)
    if falling and floorY and floorY <= ceiling then y = math.max(y, floorY) end
    return Vector3.new(point.X, y, point.Z)
end

local function knifeIntercept(origin, position, velocity, acceleration, airborne, gravity, floorY, speed, latency, limits)
    if type(speed) ~= "number" or speed ~= speed or speed <= 0 or speed == math.huge then return nil end
    local initial = position + velocity * latency
    local time = interceptTime(initial - origin, velocity, speed) or (position - origin).Magnitude / speed
    local point
    for _ = 1, 8 do
        if time > 3.2 then break end
        point = constrainedPosition(position, velocity, acceleration, airborne, gravity, floorY, latency + time, limits)
        local nextTime = (point - origin).Magnitude / speed
        if math.abs(nextTime - time) < .00005 then return point, nextTime end
        time = nextTime
    end
    local low, high = 0, 3.2
    local endPoint = constrainedPosition(position, velocity, acceleration, airborne, gravity, floorY, latency + high, limits)
    if (endPoint - origin).Magnitude > speed * high then return nil end
    for _ = 1, 20 do
        time = (low + high) * .5
        point = constrainedPosition(position, velocity, acceleration, airborne, gravity, floorY, latency + time, limits)
        if (point - origin).Magnitude > speed * time then low = time else high = time end
    end
    time = (low + high) * .5
    return constrainedPosition(position, velocity, acceleration, airborne, gravity, floorY, latency + time, limits), time
end

local function smoothLead(position, velocity, goal, dt, rate)
    local offset = position - goal
    local term = (velocity + offset * rate) * dt
    local decay = math.exp(-rate * dt)
    return goal + (offset + term) * decay, (velocity - term * rate) * decay
end

local function sampleMotion(now)
    for _, player in ipairs(Players:GetPlayers()) do
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if root and isAlive(player) then
            local previous = motion[player]
            local reported = validVelocity(root.AssemblyLinearVelocity)
            if previous and previous.root ~= root then previous = nil end
            if not previous or now - previous.t >= 1 / 120 then
                local humanoid = character.FindFirstChildOfClass and character:FindFirstChildOfClass("Humanoid")
                local grounded = humanoid and humanoid.FloorMaterial ~= Enum.Material.Air and math.abs(reported.Y) < 8
                    and humanoid:GetState() ~= Enum.HumanoidStateType.Jumping or not humanoid and math.abs(reported.Y) < 3
                local sample = estimateMotion(previous, root.Position, reported, now, grounded)
                sample.root = root
                if grounded then sample.groundY = root.Position.Y; sample.groundAt = now end
                motion[player] = sample
            end
        else motion[player] = nil end
    end
end

local function targetVelocity(player, part)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local reported = validVelocity(root and root.AssemblyLinearVelocity or part.AssemblyLinearVelocity)
    local sample = motion[player]
    if not sample or sample.root ~= root or os.clock() - sample.t > 0.18 then return reported end
    if (reported - sample.reported).Magnitude > 8 then return reported end
    if reported.Magnitude > 0.05 then return sample.velocity:Lerp(reported, 0.6) end
    return sample.velocity
end

local motionGeometry: {[string]: any} = {nextRefresh = 0}
local function motionCastParams()
    local now = os.clock()
    if motionGeometry.params and now < motionGeometry.nextRefresh then return motionGeometry.params end
    local ignore = {}
    for _, active in ipairs(Players:GetPlayers()) do if active.Character then ignore[#ignore + 1] = active.Character end end
    for _, item in ipairs(CollectionService:GetTagged("WeaponPassthrough")) do ignore[#ignore + 1] = item end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    params.RespectCanCollide = true
    motionGeometry.params, motionGeometry.nextRefresh = params, now + .25
    return params
end

local function targetGround(player, root, sample, position, params)
    local character = player.Character
    local humanoid = character and character.FindFirstChildOfClass and character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return sample.groundY end
    local leg = character:FindFirstChild("Left Leg")
    local height = root.Size.Y * .5 + humanoid.HipHeight + (leg and leg:IsA("BasePart") and leg.Size.Y or 0)
    local start = Vector3.new(position.X, root.Position.Y + .4, position.Z)
    local hit = Workspace:Raycast(start, Vector3.new(0, -160, 0), params or motionCastParams())
    sample.groundY = hit and hit.Normal.Y > .55 and hit.Position.Y + height or nil
    sample.groundAt = os.clock()
    return sample.groundY
end

local function targetTrajectory(player, root, sample, velocity, acceleration, airborne, horizon)
    local character = player.Character
    if not character or not character.FindFirstChildOfClass or not character:FindFirstChildOfClass("Humanoid") then return nil, sample.groundY end
    local params = motionCastParams()
    local limits = {}
    local horizontal = velocity * Vector3.new(1, 0, 1)
    local speed = horizontal.Magnitude
    local displacement = horizontal * horizon + acceleration * (.5 * math.min(horizon, .12) ^ 2)
    if not airborne and displacement.Magnitude > .05 then
        local radius = math.clamp(math.max(root.Size.X, root.Size.Z) * .45, .35, 1.1)
        local hit = Workspace:Spherecast(root.Position, radius, displacement, params)
        if hit and math.abs(hit.Normal.Y) < .65 and speed > .1 then
            local low, high = 0, horizon
            for _ = 1, 12 do
                local mid = (low + high) * .5
                local travel = horizontal * mid + acceleration * (.5 * math.min(mid, .12) ^ 2)
                if travel.Magnitude < math.max(0, hit.Distance - .04) then low = mid else high = mid end
            end
            limits.wallTime = (low + high) * .5
            local normal = (hit.Normal * Vector3.new(1, 0, 1)).Unit
            limits.slideVelocity = horizontal - normal * math.min(0, horizontal:Dot(normal))
            local duration = math.max(0, horizon - limits.wallTime)
            local tangent = limits.slideVelocity * duration
            if tangent.Magnitude > .05 then
                local contact = root.Position + displacement.Unit * math.max(0, hit.Distance - .04)
                local second = Workspace:Spherecast(contact, radius, tangent, params)
                if second then limits.slideDuration = math.max(0, second.Distance - .04) / limits.slideVelocity.Magnitude end
            end
        end
    end
    local endpoint = constrainedPosition(root.Position, velocity, acceleration, false, 0, nil, horizon, limits)
    local ground = targetGround(player, root, sample, endpoint, params)
    if not airborne and (not ground or ground < root.Position.Y - 1.25) and speed > .1 then
        local low, high = 0, horizon
        for _ = 1, 5 do
            local mid = (low + high) * .5
            local point = constrainedPosition(root.Position, velocity, acceleration, false, 0, nil, mid, limits)
            local support = targetGround(player, root, sample, point, params)
            if support and support >= root.Position.Y - 1.25 then low = mid else high = mid end
        end
        limits.fallTime = (low + high) * .5
    end
    sample.groundY = ground
    return limits, ground
end

local function observeKnifeSpeed(model)
    if not Running or not model.Parent then return end
    local link = model:FindFirstChild("HandleLink")
    local handle = link and link:IsA("ObjectValue") and link.Value
    local character, backpack = getCharacter(), LocalPlayer:FindFirstChildOfClass("Backpack")
    if not handle or not ((character and handle:IsDescendantOf(character)) or (backpack and handle:IsDescendantOf(backpack))) then return end
    local speed = tonumber(model:GetAttribute("ThrowSpeed"))
    if speed and speed == speed and speed > 0 and speed < math.huge then State.KnifeSpeed = speed end
end

local function clearPath(origin, position, character, ignoreTarget)
    local ignore = {getCharacter()}
    if ignoreTarget then ignore[#ignore + 1] = character end
    for _, item in ipairs(CollectionService:GetTagged("WeaponPassthrough")) do ignore[#ignore + 1] = item end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    for _ = 1, 12 do
        params.FilterDescendantsInstances = ignore
        local hit = Workspace:Raycast(origin, position - origin, params)
        if not hit then return true end
        if hit.Instance:IsDescendantOf(character) then return true end
        if hit.Instance.Transparency < 1 then return false end
        ignore[#ignore + 1] = hit.Instance
    end
    return false
end

local function getOrigin(tool, weapon)
    local root = getRoot()
    if not root then return nil end
    if weapon == "Gun" then
        local attachment = root:FindFirstChild("GunRaycastAttachment")
        return attachment and attachment:IsA("Attachment") and attachment.WorldCFrame or nil
    end
    local handle = tool:FindFirstChild("Handle")
    return handle and handle:IsA("BasePart") and handle.CFrame or nil
end

local function aimAt(player, part, origin, weapon, _release)
    local velocity = targetVelocity(player, part)
    local ping = LocalPlayer:GetNetworkPing()
    local latency = type(ping) == "number" and ping == ping and math.clamp(ping, 0, .15) or 0
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local sample = motion[player]
    if not sample or sample.root ~= root or os.clock() - sample.t > .2 then
        sample = estimateMotion(nil, root.Position, velocity, os.clock(), math.abs(velocity.Y) < 3)
        sample.root = root
        motion[player] = sample
    end
    local acceleration = sample.acceleration
    if (validVelocity(root.AssemblyLinearVelocity) - sample.reported).Magnitude > 8 then acceleration = Vector3.zero end
    local airborne = not sample.grounded or math.abs(velocity.Y) > 8
    local floorY = sample.groundY and sample.groundY + part.Position.Y - root.Position.Y
    local gravity = tonumber(Workspace.Gravity) or 196.2
    local horizon = latency
    if weapon == "Knife" then
        local _, flight = knifeIntercept(origin, part.Position, velocity, acceleration, airborne, gravity, floorY, State.KnifeSpeed, latency)
        horizon += flight or math.min(3.2, (part.Position - origin).Magnitude / State.KnifeSpeed)
    end
    local limits, ground = targetTrajectory(player, root, sample, velocity, acceleration, airborne, horizon)
    if limits then floorY = ground and ground + part.Position.Y - root.Position.Y end
    if weapon == "Gun" then return constrainedPosition(part.Position, velocity, acceleration, airborne, gravity, floorY, latency, limits) end
    local point, flight = knifeIntercept(origin, part.Position, velocity, acceleration, airborne, gravity, floorY, State.KnifeSpeed, latency, limits)
    if limits and flight and flight + latency > horizon + .05 then
        limits, ground = targetTrajectory(player, root, sample, velocity, acceleration, airborne, flight + latency)
        floorY = ground and ground + part.Position.Y - root.Position.Y
        return knifeIntercept(origin, part.Position, velocity, acceleration, airborne, gravity, floorY, State.KnifeSpeed, latency, limits)
    end
    return point, flight
end

local function chooseTarget(tool, weapon, manual, release)
    local origin = getOrigin(tool, weapon)
    if not origin then return nil end
    local radius = weapon == "Gun" and Config.Combat.ShootRadius or Config.Combat.ThrowRadius
    local camera = getCamera()
    local head = getCharacter() and getCharacter():FindFirstChild("Head")
    if weapon == "Gun" and head and not clearPath(head.Position, origin.Position, getCharacter()) then return nil end
    local root = getRoot()
    if not root then return nil end
    local best, bestScore
    local cursor = UserInputService:GetMouseLocation()
    local mouseLock = LocalPlayer.PlayerScripts:FindFirstChild("MouseLock")
    local locked = camera and (UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
        or mouseLock and mouseLock:GetAttribute("Enabled") == true)
    if locked then cursor = camera.ViewportSize * 0.5 end
    for _, player in ipairs(Players:GetPlayers()) do
        if isEnemy(player, weapon) then
            local character = player.Character
            local targetRoot = character and character:FindFirstChild("HumanoidRootPart")
            if targetRoot then
                local distance = (targetRoot.Position - root.Position).Magnitude
                if distance <= radius and (manual or not bestScore or distance < bestScore) then
                    local parts = {character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or targetRoot,
                        targetRoot, character:FindFirstChild("Head")}
                    for _, part in ipairs(parts) do
                        if part then
                            local score = distance
                            if manual and camera then
                                local screen, visible
                                if locked then screen, visible = camera:WorldToViewportPoint(part.Position)
                                else screen, visible = camera:WorldToScreenPoint(part.Position) end
                                score = visible and (Vector2.new(screen.X, screen.Y) - cursor).Magnitude or math.huge
                            end
                            if (not manual or score <= Config.Combat.AimRadius) and (not bestScore or score < bestScore)
                                and clearPath(origin.Position, part.Position, character) then
                                local point = aimAt(player, part, origin.Position, weapon, release)
                                if point and clearPath(origin.Position, point, character, true) then
                                    bestScore = score
                                    best = {Player = player, Part = part, Position = point, Distance = distance, Origin = origin}
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local attackBusy = false
local nextAttack = setmetatable({}, {__mode = "k"})
local function attack(weapon, manual)
    if attackBusy or not isAlive(LocalPlayer) or UserInputService:GetFocusedTextBox() then return false end
    local knife, gun = getTools()
    local tool = weapon == "Gun" and gun or knife
    if not tool or not tool.Enabled or (nextAttack[tool] or 0) > os.clock() then return false end
    local character = getCharacter()
    if weapon == "Knife" and character and character:GetAttribute("Zombie") == true then return false end
    attackBusy = true
    local ok, fired = pcall(function()
        if not ensureEquipped(tool) or not Running or not isAlive(LocalPlayer) then return false end
        if weapon == "Gun" and not getOrigin(tool, weapon) then
            local root = getRoot()
            if root then root:WaitForChild("GunRaycastAttachment", 0.35) end
        end
        if not Running or getCharacter() ~= character or tool.Parent ~= character or not tool.Enabled then return false end
        sampleMotion(os.clock())
        local target = chooseTarget(tool, weapon, manual, true)
        if not target or not isEnemy(target.Player, weapon) then return false end
        local remote
        if weapon == "Gun" then remote = tool:FindFirstChild("Shoot")
        else
            local events = tool:FindFirstChild("Events")
            remote = events and events:FindFirstChild("KnifeThrown")
        end
        if not remote or not remote:IsA("RemoteEvent") then return false end
        local now = os.clock()
        local cooldown = weapon == "Knife" and 2 * (tonumber(tool:GetAttribute("ThrowSpeed")) or 1)
            or tonumber(tool:GetAttribute("Cooldown")) or 2.8
        nextAttack[tool] = now + math.max(0.2, cooldown)
        remote:FireServer(target.Origin, CFrame.new(target.Position))
        State.LastAttack = {Weapon = weapon, Target = target.Player.Name, Position = target.Position, Time = now}
        State.Attacks += 1
        return true
    end)
    attackBusy = false
    if not ok then State.LastError = tostring(fired); State.Errors += 1 end
    return ok and fired == true
end

local nextCombat = 0
local function combatTick(now)
    if now < nextCombat or attackBusy then return end
    nextCombat = now + 1 / 60
    if Config.Combat.AutoShoot then attack("Gun", false) end
    if Config.Combat.AutoThrow then attack("Knife", false) end
end

local leadMarkers = {}
local leadBinding = "MM2Lead" .. tostring(LocalPlayer.UserId)
State.LeadPreview = {}

local function markerVisible(marker, value)
    for _, object in ipairs(marker.objects) do object.Visible = value end
end

local function makeLeadMarker(weapon)
    local marker = {nextSelect = 0, seen = 0, velocity = Vector3.zero, objects = {}}
    local color = weapon == "Gun" and Color3.fromRGB(95, 196, 255) or Color3.fromRGB(255, 187, 81)
    local function object(kind)
        local item = Drawing.new(kind)
        item.Visible = false
        item.Transparency = 1
        marker.objects[#marker.objects + 1] = item
        return item
    end
    marker.outline = object("Circle")
    marker.outline.Radius = 7
    marker.outline.Thickness = 4
    marker.outline.Color = Color3.new(0, 0, 0)
    marker.outline.Filled = false
    marker.ring = object("Circle")
    marker.ring.Radius = 7
    marker.ring.Thickness = 1.8
    marker.ring.Color = color
    marker.ring.Filled = false
    marker.dot = object("Circle")
    marker.dot.Radius = 2
    marker.dot.Filled = true
    marker.dot.Color = color
    marker.line = object("Line")
    marker.line.Thickness = 1
    marker.line.Color = color
    marker.label = object("Text")
    marker.label.Size = 13
    marker.label.Center = true
    marker.label.Outline = true
    marker.label.Color = color
    return marker
end

local function clearLeadMarkers()
    for _, marker in pairs(leadMarkers) do
        for _, object in ipairs(marker.objects) do pcall(function() object:Remove() end) end
    end
    table.clear(leadMarkers)
    table.clear(State.LeadPreview)
end

local function updateLeadMarkers(dt)
    local camera = getCamera()
    if not Config.Combat.LeadMarker or not camera or not isAlive(LocalPlayer) or UserInputService:GetFocusedTextBox() then
        for _, marker in pairs(leadMarkers) do markerVisible(marker, false); marker.position = nil; marker.velocity = Vector3.zero end
        table.clear(State.LeadPreview)
        return
    end
    local knife, gun = getTools()
    local now = os.clock()
    for _, weapon in ipairs({"Knife", "Gun"}) do
        local tool = weapon == "Gun" and gun or knife
        local marker = leadMarkers[weapon]
        local origin = tool and getOrigin(tool, weapon)
        if origin then
            if not marker then marker = makeLeadMarker(weapon); leadMarkers[weapon] = marker end
            local manual = weapon == "Gun" and not Config.Combat.AutoShoot or weapon == "Knife" and not Config.Combat.AutoThrow
            if marker.tool ~= tool or marker.manual ~= manual or now >= marker.nextSelect
                or marker.target and not isEnemy(marker.target.Player, weapon) then
                marker.tool, marker.manual = tool, manual
                marker.target = chooseTarget(tool, weapon, manual)
                marker.nextSelect = now + .05
            end
            local target = marker.target
            local point = target and target.Part.Parent and isEnemy(target.Player, weapon)
                and aimAt(target.Player, target.Part, origin.Position, weapon)
            if point then
                marker.seen = now
                marker.position = marker.position or point
                marker.position, marker.velocity = smoothLead(marker.position, marker.velocity, point, math.clamp(dt, 0, .25), 45)
                local screen, visible = camera:WorldToViewportPoint(marker.position)
                markerVisible(marker, visible)
                if visible then
                    local position = Vector2.new(screen.X, screen.Y)
                    marker.outline.Position = position
                    marker.ring.Position = position
                    marker.dot.Position = position
                    marker.label.Position = position + Vector2.new(0, 13)
                    marker.label.Text = weapon .. " | " .. (target.Player.DisplayName or target.Player.Name)
                    local body, bodyVisible = camera:WorldToViewportPoint(target.Part.Position)
                    local bodyPosition = Vector2.new(body.X, body.Y)
                    marker.line.From, marker.line.To = bodyPosition, position
                    marker.line.Visible = bodyVisible and (bodyPosition - position).Magnitude > 9
                    for _, item in ipairs(marker.objects) do item.Transparency = 1 end
                end
                State.LeadPreview[weapon] = {Target = target.Player.Name, Position = point}
            else
                local age = now - marker.seen
                if age >= .1 then markerVisible(marker, false); marker.position = nil; marker.velocity = Vector3.zero
                else for _, object in ipairs(marker.objects) do object.Transparency = math.clamp(1 - age / .1, 0, 1) end end
                State.LeadPreview[weapon] = nil
            end
        elseif marker then
            markerVisible(marker, false)
            marker.position, marker.target = nil, nil
            marker.velocity = Vector3.zero
            State.LeadPreview[weapon] = nil
        end
    end
end

local function stopLeadMarkers()
    RunService:UnbindFromRenderStep(leadBinding)
    clearLeadMarkers()
end

local dodgeProjectiles = {}
local dodgePlan, dodgeControls
local dodgeBinding = "MM2Dodge" .. tostring(LocalPlayer.UserId)
local nextDodgeScan = 0
State.DodgeStats = {Scans = 0, Steps = 0, MaxScanMs = 0, Tracked = 0}

local function trackKnife(instance)
    observeKnifeSpeed(instance)
    task.delay(0.1, function() observeKnifeSpeed(instance) end)
    if not dodgeProjectiles[instance] and State.DodgeStats.Tracked < 128 then
        dodgeProjectiles[instance] = {}
        State.DodgeStats.Tracked += 1
    end
end
for _, instance in ipairs(CollectionService:GetTagged("ThrowingKnife")) do trackKnife(instance) end
connect(CollectionService:GetInstanceAddedSignal("ThrowingKnife"), trackKnife)
connect(CollectionService:GetInstanceRemovedSignal("ThrowingKnife"), function(instance)
    if dodgeProjectiles[instance] then
        dodgeProjectiles[instance] = nil
        State.DodgeStats.Tracked -= 1
    end
end)

local function closestPassValues(ox, oy, oz, vx, vy, vz, horizon, halfHeight)
    local low, high = 0, horizon
    if math.abs(vy) < 0.001 then
        if math.abs(oy) > halfHeight then return nil end
    else
        local a, b = (-halfHeight - oy) / vy, (halfHeight - oy) / vy
        low, high = math.max(0, math.min(a, b)), math.min(horizon, math.max(a, b))
        if low > high then return nil end
    end
    local speed = vx * vx + vz * vz
    local t = speed > 0.001 and math.clamp(-(ox * vx + oz * vz) / speed, low, high) or low
    local x, z = ox + vx * t, oz + vz * t
    return t, math.sqrt(x * x + z * z)
end

local function closestPass(offset, relative, horizon, halfHeight)
    return closestPassValues(offset.X, offset.Y, offset.Z, relative.X, relative.Y, relative.Z, horizon, halfHeight)
end

local function dodgeClearanceValues(ox, oy, oz, vx, vy, vz, fx, fy, fz, rx, ry, rz, duration, horizon, halfHeight)
    local dx, dy, dz = vx - fx, vy - fy, vz - fz
    local _, firstDistance = closestPassValues(ox, oy, oz, dx, dy, dz, math.min(duration, horizon), halfHeight)
    local secondDistance
    if duration < horizon then
        _, secondDistance = closestPassValues(ox + dx * duration, oy + dy * duration, oz + dz * duration,
            vx - rx, vy - ry, vz - rz, horizon - duration, halfHeight)
    end
    return math.min(firstDistance or math.huge, secondDistance or math.huge)
end

local function dodgeClearance(offset, velocity, first, resume, duration, horizon, halfHeight)
    return dodgeClearanceValues(offset.X, offset.Y, offset.Z, velocity.X, velocity.Y, velocity.Z,
        first.X, first.Y, first.Z, resume.X, resume.Y, resume.Z, duration, horizon, halfHeight)
end

local function blendDodge(move, side, amount)
    amount = math.clamp(amount, 0, 1)
    local direction = move:Lerp(side, amount)
    return direction.Magnitude > 1 and direction.Unit or direction
end

local function limitMovement(move)
    local flat = Vector3.new(move.X, 0, move.Z)
    return flat.Magnitude > 1 and flat.Unit or flat
end

local function userMovement(humanoid, root)
    if not dodgeControls then
        local module = LocalPlayer.PlayerScripts:FindFirstChild("PlayerModule")
        if module then
            local ok, playerModule = pcall(require, module)
            if ok and type(playerModule.GetControls) == "function" then
                local ready, value = pcall(playerModule.GetControls, playerModule)
                if ready then dodgeControls = value end
            end
        end
    end
    if dodgeControls and type(dodgeControls.GetMoveVector) == "function" then
        local ok, move = pcall(dodgeControls.GetMoveVector, dodgeControls)
        if ok and typeof(move) == "Vector3" then
            local controller = dodgeControls.activeController
            local relative = true
            if controller and type(controller.IsMoveVectorCameraRelative) == "function" then
                local ready, value = pcall(controller.IsMoveVectorCameraRelative, controller)
                if ready then relative = value end
            end
            if not relative then return limitMovement(move) end
            local camera = getCamera()
            local frame = camera and camera.CFrame or root.CFrame
            local forward = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z)
            if forward.Magnitude < 0.01 then forward = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z) end
            local right = Vector3.new(-forward.Z, 0, forward.X).Unit
            return limitMovement(right * move.X - forward.Unit * move.Z)
        end
    end
    return limitMovement(humanoid.MoveDirection)
end

local function knifeOwner(instance)
    local link = instance:FindFirstChild("HandleLink")
    local handle = link and link:IsA("ObjectValue") and link.Value
    local parent = handle and handle.Parent
    while parent do
        if parent:IsA("Player") then return parent end
        if parent:IsA("Model") then
            local player = Players:GetPlayerFromCharacter(parent)
            if player then return player end
        end
        parent = parent.Parent
    end
    return nil
end

local function knifeMotion(instance)
    local part = instance:FindFirstChild("KnifeVisual") or instance:FindFirstChild("BladePosition")
    if not part and instance:IsA("BasePart") then part = instance end
    if not part or not part:IsA("BasePart") then return nil end
    local direction = instance:GetAttribute("Direction") or part:GetAttribute("Direction")
    if typeof(direction) ~= "Vector3" then
        local value = instance:FindFirstChild("ThrowDirection")
        direction = value and value:IsA("Vector3Value") and value.Value or nil
    end
    local speed = tonumber(instance:GetAttribute("ThrowSpeed")) or tonumber(part:GetAttribute("ThrowSpeed")) or 96
    if typeof(direction) ~= "Vector3" or direction.Magnitude < 0.01 or speed <= 0 then return nil end
    return part.Position, direction.Unit * math.min(speed, 500)
end

local function dodgeParams(character, projectile)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {character, projectile}
    params.IgnoreWater = true
    return params
end

local function knifePathClear(position, target, character, projectile)
    local params = dodgeParams(character, projectile)
    local ignore = {character, projectile}
    for _, instance in ipairs(CollectionService:GetTagged("WeaponPassthrough")) do ignore[#ignore + 1] = instance end
    for _ = 1, 10 do
        params.FilterDescendantsInstances = ignore
        local hit = Workspace:Raycast(position, target - position, params)
        if not hit then return true end
        if hit.Instance.Transparency < 1 then return false end
        ignore[#ignore + 1] = hit.Instance
    end
    return false
end

local function safeDodge(root, direction, duration, speed, character, projectile)
    local travel = direction * speed * duration
    if travel.Magnitude < 0.2 then return false end
    local params = dodgeParams(character, projectile)
    params.RespectCanCollide = true
    params.CollisionGroup = root.CollisionGroup
    local size = Vector3.new(math.max(2.3, root.Size.X + 0.2), math.max(3.6, root.Size.Y + 1.5), math.max(2.1, root.Size.Z + 0.4))
    if Workspace:Blockcast(root.CFrame, size, travel, params) then return false end
    local down = Vector3.new(0, -9, 0)
    local start = Workspace:Raycast(root.Position + Vector3.yAxis, down, params)
    if not start or start.Normal.Y < 0.5 then return false end
    local samples = math.clamp(math.ceil(travel.Magnitude / 1.25), 2, 8)
    for index = 1, samples do
        local hit = Workspace:Raycast(root.Position + travel * (index / samples) + Vector3.yAxis, down, params)
        if not hit or hit.Normal.Y < 0.5 or hit.Position.Y < start.Position.Y - 1.5 or hit.Position.Y > start.Position.Y + 2 then return false end
    end
    return true
end

local function findDodge(root, humanoid, move, now, previous)
    local started = os.clock()
    local ping = math.clamp(LocalPlayer:GetNetworkPing(), 0, 0.2)
    local horizon = 0.95 + ping * 0.5
    local baseVelocity = Vector3.new(move.X * humanoid.WalkSpeed, root.AssemblyLinearVelocity.Y, move.Z * humanoid.WalkSpeed)
    local halfHeight = math.max(2.9, humanoid.HipHeight + root.Size.Y * 0.5 + 0.25)
    local radius = math.max(2.05, root.Size.X * 0.5 + 0.9) + math.min(0.4, humanoid.WalkSpeed * ping * 0.12)
    local threats, primary = {}, nil
    State.DodgeStats.Scans += 1
    for instance in pairs(dodgeProjectiles) do
        if not instance.Parent then
            dodgeProjectiles[instance] = nil
            State.DodgeStats.Tracked = math.max(0, State.DodgeStats.Tracked - 1)
        else
            local position, velocity = knifeMotion(instance)
            local owner = knifeOwner(instance)
            if position and owner ~= LocalPlayer and (not owner or teamRelation(owner) ~= true) then
                local offset, relative = position - root.Position, velocity - baseVelocity
                if offset.X * relative.X + offset.Z * relative.Z < 0 then
                    local t, distance = closestPass(offset, relative, horizon, halfHeight)
                    if t and distance < radius + 5 and knifePathClear(position, root.Position + baseVelocity * t, humanoid.Parent, instance) then
                        local threat = {Source = instance, Position = position, Velocity = velocity, Time = t, Distance = distance}
                        threats[#threats + 1] = threat
                        if distance < radius and (not primary or t < primary.Time) then primary = threat end
                    end
                end
            end
        end
    end
    if not primary then
        State.DodgeStats.MaxScanMs = math.max(State.DodgeStats.MaxScanMs, (os.clock() - started) * 1000)
        return nil
    end
    table.sort(threats, function(a, b) return a.Time < b.Time end)
    while #threats > 8 do table.remove(threats) end
    if not table.find(threats, primary) then threats[#threats] = primary end
    local heading = Vector3.new(primary.Velocity.X, 0, primary.Velocity.Z)
    if heading.Magnitude < 0.01 then return nil end
    heading = heading.Unit
    local side = Vector3.new(-heading.Z, 0, heading.X)
    local candidates = {}
    local reaction = math.min(math.clamp(0.025 + ping * 0.35, 0.025, 0.085), primary.Time * 0.25)
    local goal = radius + 0.85
    local rx, ry, rz = baseVelocity.X, baseVelocity.Y, baseVelocity.Z
    for _, threat in ipairs(threats) do
        local delayed = threat.Position - root.Position + (threat.Velocity - baseVelocity) * reaction
        threat.OX, threat.OY, threat.OZ = delayed.X, delayed.Y, delayed.Z
        threat.VX, threat.VY, threat.VZ = threat.Velocity.X, threat.Velocity.Y, threat.Velocity.Z
    end
    for _, sign in ipairs({1, -1}) do
        for _, bias in ipairs({0, 0.35, -0.35}) do
            local direction = (side * sign + heading * bias).Unit
            local fx, fy, fz = direction.X * humanoid.WalkSpeed, baseVelocity.Y, direction.Z * humanoid.WalkSpeed
            for _, duration in ipairs({0.16, 0.26, 0.38, 0.5}) do
                local clearance = math.huge
                for _, threat in ipairs(threats) do
                    local distance = dodgeClearanceValues(threat.OX, threat.OY, threat.OZ, threat.VX, threat.VY, threat.VZ,
                        fx, fy, fz, rx, ry, rz, duration, horizon - reaction, halfHeight)
                    clearance = math.min(clearance, distance)
                end
                if clearance > primary.Distance + 0.1 or (primary.Time < 0.16 and clearance >= primary.Distance - 0.02) then
                    local continuity = previous and previous.Side:Dot(direction) or 0
                    local score = math.min(clearance, goal) * 10 - duration * 1.5 + continuity * 0.3 + direction:Dot(move) * 0.08
                    candidates[#candidates + 1] = {Direction = direction, Duration = duration, Clearance = clearance, Score = score}
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.Score > b.Score end)
    local selected
    for _, candidate in ipairs(candidates) do
        if safeDodge(root, candidate.Direction, candidate.Duration, humanoid.WalkSpeed, humanoid.Parent, primary.Source) then selected = candidate; break end
    end
    State.DodgeStats.MaxScanMs = math.max(State.DodgeStats.MaxScanMs, (os.clock() - started) * 1000)
    if not selected then return nil end
    primary.Side, primary.Start, primary.Finish = selected.Direction, now, now + selected.Duration
    primary.HoldUntil = now + math.min(0.1, selected.Duration)
    State.DodgeStats.LastClearance = selected.Clearance
    State.DodgeStats.Threats = #threats
    return primary
end

local function releaseDodge()
    if dodgePlan then
        local humanoid, root = getHumanoid(), getRoot()
        if humanoid and root and humanoid.Health > 0 then humanoid:Move(userMovement(humanoid, root), false) end
    end
    dodgePlan = nil
end

local function setAutoDodge(enabled)
    Config.Combat.AutoDodge = enabled == true
    if not Config.Combat.AutoDodge then releaseDodge() end
end

local function dodgeStep()
    if not Config.Combat.AutoDodge or not next(dodgeProjectiles) then releaseDodge(); return end
    local humanoid, root = getHumanoid(), getRoot()
    if not isAlive(LocalPlayer) or not humanoid or not root or humanoid.SeatPart or humanoid.PlatformStand or Config.Movement.Fly
        or UserInputService:GetFocusedTextBox() or humanoid.WalkSpeed < 5 then releaseDodge(); return end
    local now = os.clock()
    local move = userMovement(humanoid, root)
    if dodgePlan and (now >= dodgePlan.Finish or not dodgePlan.Source.Parent) then releaseDodge() end
    if now >= nextDodgeScan then
        nextDodgeScan = now + 1 / 40
        local previous = dodgePlan
        local selected = findDodge(root, humanoid, move, now, previous)
        if selected then
            if previous and previous.Source == selected.Source and previous.Side:Dot(selected.Side) > 0.94 then
                selected.Start = previous.Start
            else State.DodgeStats.Steps += 1 end
            dodgePlan = selected
        elseif previous and now >= previous.HoldUntil then releaseDodge() end
    end
    if dodgePlan then
        local ramp = math.min(1, (now - dodgePlan.Start + 1 / 120) / 0.012)
        humanoid:Move(blendDodge(move, dodgePlan.Side, ramp), false)
    end
end

RunService:BindToRenderStep(dodgeBinding, Enum.RenderPriority.Input.Value + 1, function()
    if Running then
        local ok, err = pcall(dodgeStep)
        if not ok then State.Errors += 1; State.LastError = tostring(err); releaseDodge() end
    end
end)

local function stopDodge()
    RunService:UnbindFromRenderStep(dodgeBinding)
    releaseDodge()
end

local function requestAttack(weapon)
    if UserInputService:GetFocusedTextBox() then return end
    State.LastManualWeapon = weapon
    State.ManualRequests = (State.ManualRequests or 0) + 1
    task.spawn(attack, weapon, true)
end

local function getDroppedGunHandle(instance)
    if not instance or not instance:IsDescendantOf(Workspace) or instance.Name == "FakeGun" then return nil end
    local ancestor = instance.Parent
    while ancestor and ancestor ~= Workspace do
        if ancestor:IsA("Model") and (Players:GetPlayerFromCharacter(ancestor)
            or ancestor:FindFirstChildOfClass("Humanoid")) then return nil end
        ancestor = ancestor.Parent
    end
    if instance:IsA("Tool") and not instance:HasTag("Weapon_Gun")
        and instance:GetAttribute("IsGun") ~= true then return nil end
    if instance:IsA("BasePart") then return instance end
    local handle = instance:FindFirstChild("Handle", true)
    if handle and handle:IsA("BasePart") then return handle end
    if instance:IsA("Model") then return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true) end
    return nil
end

local GunESP = {Entries = {}, Candidates = setmetatable({}, {__mode = "k"})}
local gunColor = Color3.fromRGB(255, 214, 64)
local function trackGun(instance)
    if instance:HasTag("Weapon_Gun") or instance.Name == "GunDrop" or instance.Name == "DroppedGun" then
        GunESP.Candidates[instance] = true
    end
end
for _, gun in ipairs(CollectionService:GetTagged("Weapon_Gun")) do trackGun(gun) end
for _, instance in ipairs(Workspace:GetDescendants()) do
    if instance.Name == "GunDrop" or instance.Name == "DroppedGun" then trackGun(instance) end
end
connect(CollectionService:GetInstanceAddedSignal("Weapon_Gun"), trackGun)
connect(Workspace.DescendantAdded, function(instance)
    if instance.Name == "GunDrop" or instance.Name == "DroppedGun" then trackGun(instance) end
end)

local function removeGunEntry(gun)
    local entry = GunESP.Entries[gun]
    if not entry then return end
    entry.Highlight:Destroy()
    entry.Billboard:Destroy()
    entry.Box:Destroy()
    GunESP.Entries[gun] = nil
end
function GunESP.Clear()
    for gun in pairs(GunESP.Entries) do removeGunEntry(gun) end
end
local nextGunScan = 0
function GunESP.Update(force)
    local now = os.clock()
    if not force and now < nextGunScan then return end
    nextGunScan = now + 0.15
    if not Config.ESP.Enabled or not Config.ESP.GunHighlight then GunESP.Clear(); return end
    local root, seen = getRoot(), {}
    for gun in pairs(GunESP.Candidates) do
        local handle = getDroppedGunHandle(gun)
        if handle then
            seen[gun] = true
            local entry = GunESP.Entries[gun]
            if entry and (not entry.Billboard.Parent or not entry.Highlight.Parent or not entry.Box.Parent) then removeGunEntry(gun); entry = nil end
            if not entry then
                local highlight = Instance.new("Highlight")
                highlight.Name = "DroppedGun"
                highlight.FillColor, highlight.OutlineColor = gunColor, gunColor
                highlight.FillTransparency, highlight.OutlineTransparency = 0.35, 0
                highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                highlight.Parent = getHighlightFolder()
                local billboard = Instance.new("BillboardGui")
                billboard.Name = "MM2Gun"
                billboard.Size = UDim2.fromOffset(180, 30)
                billboard.StudsOffsetWorldSpace = Vector3.new(0, 1.5, 0)
                billboard.AlwaysOnTop = true
                billboard.ResetOnSpawn = false
                billboard.MaxDistance = 3000
                billboard.Parent = LocalPlayer:WaitForChild("PlayerGui")
                local label = Instance.new("TextLabel")
                label.Size = UDim2.fromScale(1, 1)
                label.BackgroundTransparency = 1
                label.Font = Enum.Font.GothamBold
                label.TextSize = 14
                label.TextStrokeTransparency = 0.15
                label.TextColor3 = gunColor
                label.Parent = billboard
                local box = Instance.new("SelectionBox")
                box.Name = "GunOutline"
                box.Color3 = gunColor
                box.LineThickness = 0.035
                box.SurfaceTransparency = 1
                box.Parent = getHighlightFolder()
                entry = {Highlight = highlight, Billboard = billboard, Label = label, Box = box}
                GunESP.Entries[gun] = entry
            end
            entry.Highlight.Adornee = handle
            entry.Box.Adornee = handle
            entry.Billboard.Adornee = handle
            entry.Label.Text = root and string.format("Gun | %d studs", math.floor((handle.Position - root.Position).Magnitude)) or "Gun"
        end
    end
    for gun in pairs(GunESP.Entries) do if not seen[gun] then removeGunEntry(gun) end end
end
local function antiTrapTick()
	if not Config.Misc.AntiTrap then
		return
	end
	local humanoid = getHumanoid()
	if not humanoid then
		return
	end
	if humanoid.WalkSpeed < 1 then
		humanoid.WalkSpeed = 16
	end
	if humanoid.UseJumpPower and humanoid.JumpPower < 2 then
		humanoid.JumpPower = 50
	end
end

local dataEventRevision = 0
local refreshRequestId = 0
local appliedRefreshId = 0

local function refreshPlayerData()
	if not Running then
		return false
	end
	refreshRequestId = refreshRequestId + 1
	local requestId = refreshRequestId
	local eventRevision = dataEventRevision
	local ok, data = pcall(function()
		return GameplayRemotes.GetCurrentPlayerData:InvokeServer()
	end)
	if not Running or not ok or type(data) ~= "table" then
		return false
	end
	if eventRevision == dataEventRevision and requestId > appliedRefreshId then
		State.PlayerData = data
		appliedRefreshId = requestId
	end
	return true
end

local function applyClientPlayerData()
	dataEventRevision = dataEventRevision + 1
	local data = CurrentRoundClient.PlayerData
	State.PlayerData = type(data) == "table" and data or {}
end

applyClientPlayerData()
connect(CurrentRoundClient.PlayerDataChanged.Event, applyClientPlayerData)

local refreshThread = task.spawn(function()
	while Running do
		task.wait(15)
		if Running then
			refreshPlayerData()
		end
	end
end)

connect(GameplayRemotes.RoundStart.OnClientEvent, function()
    State.RoundEnded = false
end)
local roleSelect = GameplayRemotes:FindFirstChild("RoleSelect")
if roleSelect then
    connect(roleSelect.OnClientEvent, function(role, _, _, _, mode, name, _, _, userId)
        State.Mode = modeKey(mode)
        State.RoundEnded = false
        State.TargetName = State.Mode == "Assassin" and name or nil
        State.TargetId = State.Mode == "Assassin" and userId or nil
        notifyAssignedRole(role)
    end)
end
local changeTarget = GameplayRemotes:FindFirstChild("ChangeTarget")
if changeTarget then
    connect(changeTarget.OnClientEvent, function(name, _, _, userId)
        State.TargetName, State.TargetId = name, userId
    end)
end
local victory = GameplayRemotes:FindFirstChild("VictoryScreen")
if victory then
    connect(victory.OnClientEvent, function() clearTeams(true) end)
end


local nextMotion, nextESP, nextTeamRecover = 0, 0, 0
connect(RunService.Heartbeat, function()
    local now = os.clock()
    local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if gui then PlayerGui = gui end
    if now >= nextTeamRecover then
        nextTeamRecover = now + 1
        recoverTeams()
    end
    movementHeartbeat()
    if now >= nextMotion and (Config.Combat.LeadMarker or Config.Combat.AutoThrow or Config.Combat.AutoShoot) then
        sampleMotion(now)
        nextMotion = now + 1 / 120
    end
    combatTick(now)
    antiTrapTick()
    if now >= nextESP then ESP.Update(); GunESP.Update(); nextESP = now + 0.1 end
end)
connect(RunService.RenderStepped, Tracers.Update)

connect(UserInputService.JumpRequest, onJumpRequest)
connect(UserInputService.InputBegan, onInputBegan)
connect(RunService.RenderStepped, flyRenderStep)
RunService:BindToRenderStep(leadBinding, Enum.RenderPriority.Camera.Value + 3, function(dt)
    if not Running then return end
    local ok, err = pcall(updateLeadMarkers, dt)
    if not ok then State.Errors += 1; State.LastError = tostring(err) end
end)

local autoFireControls = {}
local function notifyAutomatic(weapon, enabled)
    if not Running or not Window then return end
    Window:Notify({Title = weapon == "Gun" and "Auto shoot" or "Auto throw", Description = enabled and "On" or "Off", Type = "info", Duration = 1.5})
end

local function toggleAutomatic(weapon)
    if not Running or UserInputService:GetFocusedTextBox() then return end
    local key = weapon == "Gun" and "AutoShoot" or "AutoThrow"
    local value = not Config.Combat[key]
    local control = autoFireControls[weapon]
    if control then control:Set(value, true)
    else Config.Combat[key] = value; notifyAutomatic(weapon, value) end
    return value
end

local function buildWindow()
    Window = Reborn:CreateWindow({Title = "MM2", Size = Vector2.new(540, 370), AutoScale = true, ToggleKey = "Right Shift"})
    local visuals = Window:Tab("ESP", "eye")
    local movement = Window:Tab("Movement", "move")
    local combat = Window:Tab("Combat", "crosshair")
    local misc = Window:Tab("Misc", "settings")
    for _, tab in ipairs({visuals, movement, combat, misc}) do tab:SetColumns(2) end
    do
        (function(owner, profile)
            local Http = game:GetService("HttpService")
            local path = "reborn-backgrounds/" .. profile .. ".json"
            local preferences = {Source = "", Blur = 0, Dim = .2, Opacity = 1}
            local function bounded(value, fallback, low, high)
                local number = tonumber(value)
                if not number or number ~= number or math.abs(number) == math.huge then return fallback end
                return math.clamp(number, low, high)
            end
            if type(readfile) == "function" and type(isfile) == "function" then
                local ok, stored = pcall(function()
                    if isfile(path) then return Http:JSONDecode(readfile(path)) end
                    return nil
                end)
                if ok and type(stored) == "table" then
                    if type(stored.Source) == "string" then preferences.Source = stored.Source end
                    preferences.Blur = bounded(stored.Blur, 0, 0, 10)
                    preferences.Dim = bounded(stored.Dim, .2, 0, .85)
                    preferences.Opacity = bounded(stored.Opacity, 1, 0, 1)
                end
            end
            local function save()
                if type(writefile) ~= "function" then return end
                local ok, content = pcall(Http.JSONEncode, Http, preferences)
                if not ok then return end
                if type(isfolder) == "function" and type(makefolder) == "function" then
                    pcall(function()
                        if not isfolder("reborn-backgrounds") then makefolder("reborn-backgrounds") end
                    end)
                end
                pcall(writefile, path, content)
            end
            local appearance = owner:Tab("Background", "image")
            appearance:SetColumns(2)
            local media = appearance:Section("Source")
            local display = appearance:Section("Display")
            local errorText = display:Paragraph("")
            errorText:SetVisible(false)
            local controller = owner:SetBackground({})
            local background = media:Background({
                AllowUserChange = true,
                Source = preferences.Source,
                Images = preferences.Source ~= "" and {{Name = "Saved background", Source = preferences.Source}} or {},
                Blur = preferences.Blur,
                Dim = preferences.Dim,
                Opacity = preferences.Opacity,
                Fit = "Crop",
                OnError = function(message)
                    errorText:Set(tostring(message))
                    errorText:SetVisible(true)
                end,
                Callback = function(source)
                    preferences.Source = type(source) == "string" and source or ""
                    local failure = controller:GetError()
                    errorText:SetVisible(failure ~= nil)
                    if failure then errorText:Set(tostring(failure)) end
                    save()
                end,
            })
            local setBlur = controller.SetBlur
            function controller:SetBlur(value)
                local result = setBlur(self, value)
                local amount = bounded(value, 0, 0, 10)
                if preferences.Blur ~= amount then preferences.Blur = amount; save() end
                return result
            end
            display:Slider({
                Text = "Dim", Min = 0, Max = 85, Step = 1, Value = preferences.Dim * 100, Suffix = "%",
                Callback = function(value)
                    preferences.Dim = bounded(value, 20, 0, 85) / 100
                    background:SetDim(preferences.Dim)
                    save()
                end,
            })
            display:Slider({
                Text = "Opacity", Min = 0, Max = 100, Step = 1, Value = preferences.Opacity * 100, Suffix = "%",
                Callback = function(value)
                    preferences.Opacity = bounded(value, 100, 0, 100) / 100
                    background:SetOpacity(preferences.Opacity)
                    save()
                end,
            })
            return background
        end)(Window, "MM2")
    end
    local function toggle(section, text, group, key, changed)
        return section:Toggle({Text = text, Value = group[key], Callback = function(value)
            group[key] = value == true
            if changed then changed(value) end
        end})
    end
    local function slider(section, text, group, key, low, high, suffix)
        return section:Slider({Text = text, Value = group[key], Min = low, Max = high, Step = 1,
            Suffix = suffix, Callback = function(value) group[key] = value end})
    end
    local function input(section, text, key, low, high)
        return section:Input({Text = text, Value = tostring(Config.Movement[key]),
            Placeholder = tostring(low) .. " - " .. tostring(high), Callback = function(value)
                Config.Movement[key] = parseNumber(value, low, high, Config.Movement[key])
                Movement.Apply()
            end})
    end
    local roles, display = visuals:Section("Players"), visuals:Section("Display")
    toggle(roles, "Enabled", Config.ESP, "Enabled", function() ESP.Update(); GunESP.Update(true) end)
    toggle(roles, "Knife roles", Config.ESP, "Murderer")
    toggle(roles, "Gun roles", Config.ESP, "Sheriff")
    toggle(roles, "Others", Config.ESP, "Innocent")
    toggle(display, "Highlights", Config.ESP, "Highlights")
    toggle(display, "Dropped gun", Config.ESP, "GunHighlight", function() GunESP.Update(true) end)
    toggle(display, "Names", Config.ESP, "Names")
    toggle(display, "Distance", Config.ESP, "Distance")
    toggle(display, "Tracers", Config.ESP, "Tracers")
    local teams = visuals:Section("Teams")
    toggle(teams, "Teammates", Config.ESP, "Teammates")
    toggle(teams, "Opponents", Config.ESP, "Opponents")
    local move, fly = movement:Section("Movement"), movement:Section("Fly")
    toggle(move, "Speed", Config.Movement, "SpeedEnabled", Movement.Apply)
    input(move, "Speed", "SpeedValue", 16, 100)
    toggle(move, "Jump power", Config.Movement, "JumpEnabled", Movement.Apply)
    input(move, "Jump power", "JumpValue", 50, 300)
    toggle(move, "Infinite jump", Config.Movement, "InfJump")
    toggle(move, "Noclip", Config.Movement, "Noclip", function(value) if not value then restoreCollision() end end)
    local teleportControl
    toggle(move, "Click teleport", Config.Movement, "ClickTp", function(value) if teleportControl then teleportControl:SetMobileButton(value) end end)
    teleportControl = move:Keybind({Text = "Teleport", Value = "None", MobileButton = Config.Movement.ClickTp, MobileLabel = "TP", Callback = function()
        local camera = getCamera()
        if camera then teleportToPoint(camera.ViewportSize / 2) end
    end})
    toggle(fly, "Fly", Config.Movement, "Fly", setFly)
    input(fly, "Fly speed", "FlySpeed", 20, 300)
    for _, spec in ipairs({{"Forward","W"},{"Back","S"},{"Left","A"},{"Right","D"},{"Up","Space"},{"Down","LeftControl"}}) do
        table.insert(mobileControls, fly:Keybind({Text = spec[1], Value = "None", Mode = "Hold", MobileButton = Config.Movement.Fly, MobileLabel = spec[1], Callback = function(held)
            mobileFly[spec[2]] = held and Config.Movement.Fly or false
        end}))
    end
    local throwing, shooting = combat:Section("Throw"), combat:Section("Shoot")
    autoFireControls.Knife = toggle(throwing, "Auto throw", Config.Combat, "AutoThrow", function(value) notifyAutomatic("Knife", value) end)
    throwing:Keybind({Text = "Auto throw key", Value = "Q", Mode = "Press", MobileButton = false, Callback = function() toggleAutomatic("Knife") end})
    throwing:Keybind({Text = "Throw", Value = "C", Mode = "Press", MobileButton = true, MobileLabel = "Throw", Callback = function() requestAttack("Knife") end})
    slider(throwing, "Range", Config.Combat, "ThrowRadius", 10, 300, " studs")
    autoFireControls.Gun = toggle(shooting, "Auto shoot", Config.Combat, "AutoShoot", function(value) notifyAutomatic("Gun", value) end)
    shooting:Keybind({Text = "Auto shoot key", Value = "R", Mode = "Press", MobileButton = false, Callback = function() toggleAutomatic("Gun") end})
    shooting:Keybind({Text = "Shoot", Value = "G", Mode = "Press", MobileButton = true, MobileLabel = "Shoot", Callback = function() requestAttack("Gun") end})
    slider(shooting, "Range", Config.Combat, "ShootRadius", 10, 300, " studs")
    slider(shooting, "Aim radius", Config.Combat, "AimRadius", 80, 800, " px")
    local defence = combat:Section("Dodge")
    toggle(defence, "Auto dodge", Config.Combat, "AutoDodge", setAutoDodge)
    local prediction = combat:Section("Aim")
    toggle(prediction, "Lead marker", Config.Combat, "LeadMarker")
    local utility, scriptControls = misc:Section("Utility"), misc:Section("Script")
    toggle(utility, "FPS mode", Config.Misc, "FPSMode", setFPSMode)
    toggle(utility, "Anti trap", Config.Misc, "AntiTrap")
    scriptControls:Button({Text = "Refresh", Callback = function() task.spawn(refreshPlayerData) end})
    scriptControls:Button({Text = "Unload", Callback = function() if Unload then Unload() end end})
end

Unload = function()
	if not Running then
		return
	end
    local snapshot = {}
    for name, group in pairs(Config) do snapshot[name] = table.clone(group) end
    _G.MM2Config = snapshot
	Running = false
	if refreshThread then
		pcall(task.cancel, refreshThread)
		refreshThread = nil
	end
	for _, connection in ipairs(Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(Connections)
	Config.Movement.Fly = false
	local cleanup = {
        stopLeadMarkers,
        stopDodge,
        function() setFPSMode(false) end,
		GunESP.Clear,
		ESP.Clear,
		Tracers.Clear,
		removeFlyPart,
		restorePlatformStand,
		restoreSpeed,
		restoreJump,
		restoreCollision,
		function()
			Reborn:Unload()
		end,
	}
	for _, action in ipairs(cleanup) do
		local ok, err = pcall(action)
		if not ok then
			warn(err)
		end
	end
	Window = nil
	_G.MM2 = nil
end

local ready, uiError = pcall(buildWindow)
if not ready then
	Unload()
	error(uiError, 0)
end

setFPSMode(Config.Misc.FPSMode)
if State.PendingRoleNotification then notifyAssignedRole(State.PendingRoleNotification) end

_G.MM2 = {
    Unload = Unload,
    FPSMode = setFPSMode,
    AutoDodge = setAutoDodge,
    Config = Config,
    Refresh = refreshPlayerData,
    Build = "2.9",
    State = State,
    Actions = {
        ToggleAutoShoot = function() return toggleAutomatic("Gun") end,
        ToggleAutoThrow = function() return toggleAutomatic("Knife") end,
        Throw = function() return attack("Knife", true) end,
        Shoot = function() return attack("Gun", true) end,
    },
    Helpers = {AllowedTarget = allowedTarget, InterceptTime = interceptTime, ClosestPass = closestPass,
        EstimateMotion = estimateMotion, PredictPosition = predictPosition, ConstrainedPosition = constrainedPosition,
        KnifeIntercept = knifeIntercept, SmoothLead = smoothLead,
        BlendDodge = blendDodge, DodgeClearance = dodgeClearance, TeamRelation = teamRelation,
        GetMode = getMode, GetTeam = getTeam, IsEnemy = isEnemy, PlayerColor = playerColor},
    Preview = function(weapon)
        local knife, gun = getTools()
        local tool = weapon == "Gun" and gun or knife
        return tool and chooseTarget(tool, weapon, true) or nil
    end,
    Diagnostics = function()
        local players, guns = 0, 0
        for _, entry in pairs(ESP.Entries) do
            if entry.Billboard.Enabled then players += 1 end
        end
        for _ in pairs(GunESP.Entries) do guns += 1 end
        return {Players = players, Guns = guns, Errors = State.Errors, LastError = State.LastError,
            Mode = getMode(), Role = getRole(LocalPlayer), Alive = isAlive(LocalPlayer),
            Team = getTeam(LocalPlayer), TeamMode = isTeamMode(), TeamSource = State.TeamSource,
            RoundEnded = State.RoundEnded == true, DodgeActive = dodgePlan ~= nil, Dodge = State.DodgeStats}
    end,
}



