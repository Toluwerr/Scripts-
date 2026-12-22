local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local VERSION = "2.0"

local AIMLOCK_BIND_NAME = "__PlayerToolsAimlock"
local FLY_BIND_NAME = "__PlayerToolsFly"
local VEHICLE_FLY_BIND_NAME = "__PlayerToolsVehicleFly"

local LocalPlayer = Players.LocalPlayer
local Mouse = LocalPlayer:GetMouse()
local Global = (getgenv and getgenv()) or _G

if type(Global.__PlayerToolsCleanup) == "function" then
        pcall(Global.__PlayerToolsCleanup)
elseif type(Global.__AxiomCleanup) == "function" then
        pcall(Global.__AxiomCleanup)
elseif type(Global.__ProjectESPCleanup) == "function" then
        pcall(Global.__ProjectESPCleanup)
end

local Reborn
do
        local ok, library = pcall(function()
                return loadstring(game:HttpGet(
                        "https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)
                ))()
        end)

        if not ok or type(library) ~= "table" or type(library.CreateWindow) ~= "function" then
                warn("[PlayerTools] Failed to load the Reborn UI library.")
                return
        end

        Reborn = library
end

local Settings = {
        Enabled = false,
        TeamCheck = true,
        Highlight = true,
        ThroughWalls = true,
        ShowName = true,
        ShowHealth = true,
        ShowDistance = true,
        MaxDistance = 1500,
        FillTransparency = 0.74,
        Color = Color3.fromRGB(255, 255, 255)
}

local MovementSettings = {
        Enabled = false,
        Speed = 16,
        InfiniteJump = false,
        Noclip = false,
        Humanoid = nil,
        OriginalSpeed = nil,
        Updating = false,
        WatchConnection = nil,
        NoclipConnection = nil,
        CollisionStates = setmetatable({}, {__mode = "k"})
}

local ClickTeleportSettings = {
        Enabled = false,
        Cooldown = 0.12,
        LastTeleport = 0
}

local PlatformSettings = {
        Enabled = false,
        Part = nil,
        Connection = nil,
        UpHeld = false,
        DownHeld = false,
        ForwardHeld = false,
        MoveSpeed = 42,
        TrackHorizontalSpeed = 220,
        TrackUpSpeed = 150,
        TrackDownSpeed = 460,
        TrackSwoopSpeed = 760,
        TrackSnapDistance = 120,
        Size = Vector3.new(12, 1, 12)
}

local AimlockSettings = {
        Enabled = false,
        TeamCheck = true,
        Holding = false,
        CursorRadius = 180,
        MaxDistance = 2500,
        TargetPlayer = nil,
        TargetCharacter = nil,
        TargetHumanoid = nil,
        TargetPart = nil
}

local FlingSettings = {
        Enabled = false,
        Power = 100,
        Mover = nil,
        RespawnConnection = nil,
        NoclipConnection = nil,
        BurstConnection = nil,
        PartCooldowns = setmetatable({}, {__mode = "k"}),
        NextPartScan = 0,
        DensitySaved = setmetatable({}, { __mode = "k" }),
        BurstStartedAt = 0,
        CooldownUntil = 0,
        Generation = 0,
        AntiFling = false,
        AntiFlingConnections = {},
        StripStates = setmetatable({}, { __mode = "k" }),
        StripCaches = setmetatable({}, { __mode = "k" }),
        SafeRoot = nil,
        SafeCFrame = nil,
        SafeVelocity = nil
}

local FlySettings = {
        Enabled = false,
        Speed = 50,
        Acceleration = 8,
        Deceleration = 12,
        Root = nil,
        Humanoid = nil,
        BodyVelocity = nil,
        BodyGyro = nil,
        CurrentVelocity = Vector3.zero,
        CurrentOrientation = nil,
        OriginalAutoRotate = nil,
        OriginalPlatformStand = nil,
        AnimationConnection = nil,
        AnimateScript = nil,
        OriginalAnimateDisabled = nil
}

local VehicleSettings = {
        Speed = 60,
        SteeringStrength = 8,
        CurrentSeat = nil,
        CurrentModel = nil,
        CurrentRoot = nil,
        OriginalMaxSpeed = setmetatable({}, {__mode = "k"}),
        OriginalTurnSpeed = setmetatable({}, {__mode = "k"}),
        SeatedConnection = nil,
        SpeedWatchConnection = nil,
        BoostConnection = nil,
        FlipGyro = nil,
        FlipRoot = nil,
        Updating = false
}

local VehicleFlySettings = {
        Enabled = false,
        Speed = 60,
        Acceleration = 8,
        Deceleration = 12,
        Root = nil,
        Seat = nil,
        BodyVelocity = nil,
        BodyGyro = nil,
        CurrentVelocity = Vector3.zero,
        CurrentOrientation = nil
}

local VehicleJumpSettings = {
        Power = 90,
        Cooldown = 0.65,
        LastJump = 0,
        Stabilizer = nil,
        StabilizerToken = 0
}

local VehicleTeleportSettings = {
        Enabled = false,
        Cooldown = 0.12,
        LastTeleport = 0,
        ReinforceDuration = 1.5,
        NearbyRadius = 70,
        ReinforceConnection = nil,
        ReinforceToken = 0,
        ReinforceRoot = nil,
        ReinforceSeat = nil,
        ReinforceParts = nil,
        ReinforceOffsets = nil
}

local VehicleFlingSettings = {
        Enabled = false,
        Power = 100,
        WorkerToken = 0
}

local VehicleSpeedBoostSettings = {
        Power = 160,
        Cooldown = 0.65,
        Duration = 0.42,
        LastBoost = 0,
        ActiveUntil = 0
}

local ObjectHoldSettings = {
        Enabled = false,
        Responsiveness = 35,
        Root = nil,
        Rig = nil,
        HoveredRoot = nil,
        PickerRoot = nil,
        PickerHighlights = {},
        HoldHighlights = {},
        HeldParts = nil,
        HoldBottomOffset = nil,
        HoldCharacter = nil,
        PickerConnection = nil,
        InputConnection = nil,
        HeartbeatConnection = nil,
        FollowVelocity = nil,
        LastHeadPosition = nil,
        NextGlowRefresh = 0,
        NextPickerRun = 0,
        HoldBrokenSince = nil,
        NextClaimAt = 0,
        NextWakeNudge = 0,
        WakeToggle = false,
        ArrivingShown = false,
        ClickConsumedAt = 0,
        LastStatus = nil,
        ErrorCount = 0
}

local ObjectHold = {}

local ObjectPullSettings = {
        Enabled = false,
        KeepDistance = 7,
        SimBoost = false,
        Connection = nil,
        LastStatus = nil,
        NextEnvAt = 0,
        NextPassAt = 0
}

local ObjectPull = {}

local ShakerSettings = {
        Enabled = false,
        SimBoost = false,
        Connection = nil,
        LastStatus = nil,
        NextEnvAt = 0,
        NextScanAt = 0
}

local Shaker = {}

local RingSettings = {
        Enabled = false,
        Radius = 25,
        Speed = 90,
        Height = 5,
        Tilt = 0,
        Layers = 1,
        Spacing = 8,
        Connection = nil,
        LastStatus = nil
}

local RingParts = {}

local Preferences = {
        path = "PlayerTools.settings.json",
        values = {},
        entries = {
                {key = "Settings.Enabled", state = Settings, field = "Enabled"},
                {key = "Settings.TeamCheck", state = Settings, field = "TeamCheck"},
                {key = "Settings.Highlight", state = Settings, field = "Highlight"},
                {key = "Settings.ThroughWalls", state = Settings, field = "ThroughWalls"},
                {key = "Settings.ShowName", state = Settings, field = "ShowName"},
                {key = "Settings.ShowHealth", state = Settings, field = "ShowHealth"},
                {key = "Settings.ShowDistance", state = Settings, field = "ShowDistance"},
                {key = "Settings.MaxDistance", state = Settings, field = "MaxDistance", min = 100, max = 5000},
                {key = "Settings.FillTransparency", state = Settings, field = "FillTransparency", min = 0, max = 1},
                {key = "Settings.Color", state = Settings, field = "Color"},
                {key = "MovementSettings.Enabled", state = MovementSettings, field = "Enabled", active = true},
                {key = "MovementSettings.Speed", state = MovementSettings, field = "Speed", min = 0},
                {key = "MovementSettings.InfiniteJump", state = MovementSettings, field = "InfiniteJump"},
                {key = "MovementSettings.Noclip", state = MovementSettings, field = "Noclip", active = true},
                {key = "ClickTeleportSettings.Enabled", state = ClickTeleportSettings, field = "Enabled"},
                {key = "PlatformSettings.Enabled", state = PlatformSettings, field = "Enabled", active = true},
                {key = "ObjectHoldSettings.Enabled", state = ObjectHoldSettings, field = "Enabled", active = true},
                {key = "ObjectHoldSettings.Responsiveness", state = ObjectHoldSettings, field = "Responsiveness", min = 10, max = 60},
                {key = "ObjectPullSettings.Enabled", state = ObjectPullSettings, field = "Enabled", active = true},
                {key = "ObjectPullSettings.KeepDistance", state = ObjectPullSettings, field = "KeepDistance", min = 3, max = 50},
                {key = "ShakerSettings.Enabled", state = ShakerSettings, field = "Enabled", active = true},
                {key = "RingSettings.Enabled", state = RingSettings, field = "Enabled", active = true},
                {key = "RingSettings.Radius", state = RingSettings, field = "Radius", min = 5, max = 300},
                {key = "RingSettings.Speed", state = RingSettings, field = "Speed", min = 0, max = 360},
                {key = "RingSettings.Height", state = RingSettings, field = "Height", min = -100, max = 100},
                {key = "RingSettings.Tilt", state = RingSettings, field = "Tilt", min = -90, max = 90},
                {key = "RingSettings.Layers", state = RingSettings, field = "Layers", min = 1, max = 5},
                {key = "RingSettings.Spacing", state = RingSettings, field = "Spacing", min = 0, max = 40},
                {key = "FlySettings.Enabled", state = FlySettings, field = "Enabled", active = true},
                {key = "FlySettings.Speed", state = FlySettings, field = "Speed", min = 10, max = 250},
                {key = "AimlockSettings.Enabled", state = AimlockSettings, field = "Enabled", active = true},
                {key = "AimlockSettings.TeamCheck", state = AimlockSettings, field = "TeamCheck"},
                {key = "AimlockSettings.CursorRadius", state = AimlockSettings, field = "CursorRadius", min = 50, max = 600},
                {key = "AimlockSettings.MaxDistance", state = AimlockSettings, field = "MaxDistance", min = 100, max = 5000},
                {key = "FlingSettings.Enabled", state = FlingSettings, field = "Enabled", active = true},
                {key = "FlingSettings.AntiFling", state = FlingSettings, field = "AntiFling", active = true},
                {key = "FlingSettings.Power", state = FlingSettings, field = "Power", min = 1, max = 1000},
                {key = "VehicleSettings.Speed", state = VehicleSettings, field = "Speed", min = 0},
                {key = "VehicleSettings.SteeringStrength", state = VehicleSettings, field = "SteeringStrength", min = 0},
                {key = "VehicleFlySettings.Enabled", state = VehicleFlySettings, field = "Enabled", active = true},
                {key = "VehicleFlySettings.Speed", state = VehicleFlySettings, field = "Speed", min = 0},
                {key = "VehicleJumpSettings.Power", state = VehicleJumpSettings, field = "Power", min = 0},
                {key = "VehicleSpeedBoostSettings.Power", state = VehicleSpeedBoostSettings, field = "Power", min = 0},
                {key = "VehicleFlingSettings.Enabled", state = VehicleFlingSettings, field = "Enabled", active = true},
                {key = "VehicleFlingSettings.Power", state = VehicleFlingSettings, field = "Power", min = 0},
                {key = "VehicleTeleportSettings.Enabled", state = VehicleTeleportSettings, field = "Enabled", active = true},
        }
}

do
        local http = game:GetService("HttpService")
        local saved = Global.__PlayerToolsPreferences
        if type(saved) ~= "table" and type(readfile) == "function" then
                local ok, data = pcall(function()
                        return http:JSONDecode(readfile(Preferences.path))
                end)
                if ok and type(data) == "table" then saved = data end
        end
        if type(saved) ~= "table" then saved = {} end

        local function normalize(entry, value)
                local default = entry.state[entry.field]
                if typeof(default) == "Color3" then
                        if type(value) == "string" and value:match("^%x%x%x%x%x%x$") then
                                local ok, color = pcall(Color3.fromHex, value)
                                if ok then return color:ToHex(), color end
                        end
                        return default:ToHex(), default
                elseif type(default) == "boolean" then
                        local result = if type(value) == "boolean" then value else default
                        return result, result
                elseif type(default) == "number" then
                        if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
                                value = entry.default
                        end
                        if entry.min then value = math.max(entry.min, value) end
                        if entry.max then value = math.min(entry.max, value) end
                        return value, value
                end
        end

        for _, entry in ipairs(Preferences.entries) do
                entry.default = entry.state[entry.field]
                local serialized, value = normalize(entry, saved[entry.key])
                Preferences.values[entry.key] = serialized
                if not entry.active then entry.state[entry.field] = value end
        end

        function Preferences.save()
                local snapshot = {}
                local changed = Preferences.lastSaved == nil
                for _, entry in ipairs(Preferences.entries) do
                        local value = entry.state[entry.field]
                        if typeof(value) == "Color3" then value = value:ToHex() end
                        local serialized = normalize(entry, value)
                        snapshot[entry.key] = serialized
                        if not changed and Preferences.lastSaved[entry.key] ~= serialized then
                                changed = true
                        end
                end
                if changed then
                        Global.__PlayerToolsPreferences = snapshot
                        Preferences.lastSaved = snapshot
                        Preferences.diskPending = true
                end
                if Preferences.diskPending and type(writefile) == "function" then
                        local ok = pcall(function()
                                writefile(Preferences.path, http:JSONEncode(Preferences.lastSaved))
                        end)
                        if ok then Preferences.diskPending = false end
                end
        end
end

local Window
local stopVehicleFlyRuntime
local restartVehicleFly

local HIGHLIGHT_NAME = "__ProjectESPHighlight"
local TAG_NAME = "__ProjectESPLabel"
local TEXT_NAME = "__ProjectESPText"

local running = true
local connections = {}
local aimStatusLabel = nil

local function track(connection)
        table.insert(connections, connection)
        return connection
end

local function disconnect(connection)
        if connection then
                pcall(function()
                        connection:Disconnect()
                end)
        end
end

local function getRoot(character)
        if not character then
                return nil
        end

        return character:FindFirstChild("HumanoidRootPart")
                or character:FindFirstChild("UpperTorso")
                or character:FindFirstChild("Torso")
end

local function isAimTeammate(player)
        return AimlockSettings.TeamCheck
                and LocalPlayer.Team ~= nil
                and player.Team == LocalPlayer.Team
end

local function updateAimStatus()
        if not aimStatusLabel then
                return
        end

        if AimlockSettings.TargetPlayer then
                aimStatusLabel:Set("Target: " .. AimlockSettings.TargetPlayer.DisplayName)
        else
                aimStatusLabel:Set("Target: None")
        end
end

local function clearAimTarget()
        AimlockSettings.TargetPlayer = nil
        AimlockSettings.TargetCharacter = nil
        AimlockSettings.TargetHumanoid = nil
        AimlockSettings.TargetPart = nil
        updateAimStatus()
end

local function getAimCursorDistance(camera, screenPosition, character)
        local closestDistance = nil
        local candidateNames = {
                "Head",
                "UpperTorso",
                "Torso",
                "HumanoidRootPart",
                "LowerTorso"
        }

        for _, name in ipairs(candidateNames) do
                local part = character:FindFirstChild(name)

                if part and part:IsA("BasePart") then
                        local projected, onScreen = camera:WorldToScreenPoint(part.Position)

                        if onScreen and projected.Z > 0 then
                                local distance = (
                                        Vector2.new(projected.X, projected.Y)
                                        - screenPosition
                                ).Magnitude

                                if not closestDistance or distance < closestDistance then
                                        closestDistance = distance
                                end
                        end
                end
        end

        return closestDistance
end

local function getPlayerUnderPointer(fromButton)
        local camera = Workspace.CurrentCamera
        local localRoot = getRoot(LocalPlayer.Character)

        if not camera then
                return nil
        end

        local mouseLocation = UserInputService:GetMouseLocation()
        local screenPosition = fromButton == true and camera.ViewportSize / 2 + game:GetService("GuiService"):GetGuiInset() or Vector2.new(mouseLocation.X, mouseLocation.Y)
        local closestPlayer = nil
        local closestCharacter = nil
        local closestHumanoid = nil
        local closestTargetPart = nil
        local closestDistance = AimlockSettings.CursorRadius

        for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer and not isAimTeammate(player) then
                        local character = player.Character
                        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                        local targetPart = character and (
                                character:FindFirstChild("Head")
                                or getRoot(character)
                        )
                        local root = character and getRoot(character)

                        if humanoid
                                and humanoid.Health > 0
                                and targetPart
                                and targetPart:IsA("BasePart")
                                and root
                                and root:IsA("BasePart") then
                                local worldDistance = localRoot
                                        and (root.Position - localRoot.Position).Magnitude
                                        or (root.Position - camera.CFrame.Position).Magnitude

                                if worldDistance <= AimlockSettings.MaxDistance then
                                        local cursorDistance = getAimCursorDistance(
                                                camera,
                                                screenPosition,
                                                character
                                        )

                                        if cursorDistance and cursorDistance <= closestDistance then
                                                closestPlayer = player
                                                closestCharacter = character
                                                closestHumanoid = humanoid
                                                closestTargetPart = targetPart
                                                closestDistance = cursorDistance
                                        end
                                end
                        end
                end
        end

        return closestPlayer, closestCharacter, closestHumanoid, closestTargetPart
end

local function beginAimlock(fromButton)
        if not running
                or not AimlockSettings.Enabled
                or AimlockSettings.Holding then
                return
        end

        AimlockSettings.Holding = true
        clearAimTarget()

        local player, character, humanoid, targetPart = getPlayerUnderPointer(fromButton)

        if player then
                AimlockSettings.TargetPlayer = player
                AimlockSettings.TargetCharacter = character
                AimlockSettings.TargetHumanoid = humanoid
                AimlockSettings.TargetPart = targetPart
                updateAimStatus()
        end
end

local function endAimlock()
        AimlockSettings.Holding = false
        clearAimTarget()
end

local function setAimlockEnabled(value)
        AimlockSettings.Enabled = value and true or false

        if not AimlockSettings.Enabled then
                endAimlock()
        else
                updateAimStatus()
        end
end

local function updateAimlockCamera()
        if not running
                or not AimlockSettings.Enabled
                or not AimlockSettings.Holding
                or not AimlockSettings.TargetPlayer then
                return
        end

        local player = AimlockSettings.TargetPlayer
        local character = AimlockSettings.TargetCharacter
        local humanoid = AimlockSettings.TargetHumanoid
        local targetPart = AimlockSettings.TargetPart

        if player.Parent ~= Players
                or not character
                or not character.Parent
                or not humanoid
                or not humanoid.Parent
                or humanoid.Health <= 0
                or not targetPart
                or not targetPart.Parent then
                clearAimTarget()
                return
        end

        local camera = Workspace.CurrentCamera
        if camera then
                camera.CFrame = CFrame.lookAt(camera.CFrame.Position, targetPart.Position)
        end
end

local function removeESP(character)
        if not character then
                return
        end

        local highlight = character:FindFirstChild(HIGHLIGHT_NAME)
        if highlight then
                highlight:Destroy()
        end

        local tag = character:FindFirstChild(TAG_NAME)
        if tag then
                tag:Destroy()
        end
end

local function isTeammate(player)
        return Settings.TeamCheck
                and LocalPlayer.Team ~= nil
                and player.Team == LocalPlayer.Team
end

local function ensureESP(character, root)
        local highlight = character:FindFirstChild(HIGHLIGHT_NAME)

        if highlight and not highlight:IsA("Highlight") then
                highlight:Destroy()
                highlight = nil
        end

        if not highlight then
                highlight = Instance.new("Highlight")
                highlight.Name = HIGHLIGHT_NAME
                highlight.Parent = character
        end

        local tag = character:FindFirstChild(TAG_NAME)

        if tag and not tag:IsA("BillboardGui") then
                tag:Destroy()
                tag = nil
        end

        if not tag then
                tag = Instance.new("BillboardGui")
                tag.Name = TAG_NAME
                tag.Size = UDim2.fromOffset(220, 64)
                tag.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
                tag.LightInfluence = 0
                tag.Parent = character
        end

        local label = tag:FindFirstChild(TEXT_NAME)

        if label and not label:IsA("TextLabel") then
                label:Destroy()
                label = nil
        end

        if not label then
                label = Instance.new("TextLabel")
                label.Name = TEXT_NAME
                label.BackgroundTransparency = 1
                label.Size = UDim2.fromScale(1, 1)
                label.Font = Enum.Font.GothamBold
                label.TextSize = 13
                label.TextWrapped = true
                label.TextXAlignment = Enum.TextXAlignment.Center
                label.TextYAlignment = Enum.TextYAlignment.Center
                label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
                label.TextStrokeTransparency = 0.25
                label.Parent = tag
        end

        highlight.Adornee = character
        tag.Adornee = root

        return highlight, tag, label
end

local function updatePlayer(player)
        if player == LocalPlayer then
                return
        end

        local character = player.Character

        if not Settings.Enabled or not character or isTeammate(player) then
                removeESP(character)
                return
        end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local root = getRoot(character)
        local localRoot = getRoot(LocalPlayer.Character)

        if not humanoid or humanoid.Health <= 0 or not root or not localRoot then
                removeESP(character)
                return
        end

        local distance = (root.Position - localRoot.Position).Magnitude

        if distance > Settings.MaxDistance then
                removeESP(character)
                return
        end

        local showLabels = Settings.ShowName or Settings.ShowHealth or Settings.ShowDistance

        if not Settings.Highlight and not showLabels then
                removeESP(character)
                return
        end

        local highlight, tag, label = ensureESP(character, root)

        highlight.Enabled = Settings.Highlight
        highlight.FillColor = Settings.Color
        highlight.OutlineColor = Settings.Color
        highlight.FillTransparency = Settings.FillTransparency
        highlight.OutlineTransparency = 0
        highlight.DepthMode = Settings.ThroughWalls
                and Enum.HighlightDepthMode.AlwaysOnTop
                or Enum.HighlightDepthMode.Occluded

        tag.Enabled = showLabels
        tag.AlwaysOnTop = Settings.ThroughWalls
        label.TextColor3 = Settings.Color

        local lines = {}

        if Settings.ShowName then
                table.insert(lines, player.DisplayName ~= "" and player.DisplayName or player.Name)
        end

        if Settings.ShowHealth then
                table.insert(lines, string.format(
                        "%d / %d HP",
                        math.floor(humanoid.Health + 0.5),
                        math.floor(humanoid.MaxHealth + 0.5)
                ))
        end

        if Settings.ShowDistance then
                table.insert(lines, string.format("%d studs", math.floor(distance + 0.5)))
        end

        label.Text = table.concat(lines, "\n")
end

local function refreshAll()
        for _, player in ipairs(Players:GetPlayers()) do
                updatePlayer(player)
        end
end

local function clearSpeedWatcher()
        disconnect(MovementSettings.WatchConnection)
        MovementSettings.WatchConnection = nil
end

local function applySpeed()
        local humanoid = MovementSettings.Humanoid

        if not running
                or not MovementSettings.Enabled
                or not humanoid
                or not humanoid.Parent then
                return
        end

        if humanoid.WalkSpeed == MovementSettings.Speed then
                return
        end

        MovementSettings.Updating = true
        humanoid.WalkSpeed = MovementSettings.Speed
        MovementSettings.Updating = false
end

local function watchSpeed()
        clearSpeedWatcher()

        local humanoid = MovementSettings.Humanoid
        if not humanoid or not humanoid.Parent then
                return
        end

        MovementSettings.WatchConnection = humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
                if running
                        and MovementSettings.Enabled
                        and not MovementSettings.Updating
                        and humanoid.WalkSpeed ~= MovementSettings.Speed then
                        task.defer(applySpeed)
                end
        end)
end

local function applyNoclip()
        if not running or not MovementSettings.Noclip then
                return
        end

        local character = LocalPlayer.Character

        if not character or not character.Parent then
                return
        end

        for _, object in ipairs(character:GetDescendants()) do
                if object:IsA("BasePart") then
                        if MovementSettings.CollisionStates[object] == nil then
                                MovementSettings.CollisionStates[object] = object.CanCollide
                        end

                        if object.CanCollide then
                                object.CanCollide = false
                        end
                end
        end
end

local function clearNoclip()
        disconnect(MovementSettings.NoclipConnection)
        MovementSettings.NoclipConnection = nil

        for part, originalCanCollide in pairs(MovementSettings.CollisionStates) do
                if part and part.Parent then
                        pcall(function()
                                part.CanCollide = originalCanCollide
                        end)
                end
        end

        MovementSettings.CollisionStates = setmetatable({}, {__mode = "k"})
end

local function setNoclipEnabled(value)
        MovementSettings.Noclip = value and true or false

        clearNoclip()

        if not MovementSettings.Noclip then
                return
        end

        applyNoclip()

        MovementSettings.NoclipConnection = RunService.Stepped:Connect(function()
                applyNoclip()
        end)
end

local function clearPlatform()
        disconnect(PlatformSettings.Connection)
        PlatformSettings.Connection = nil

        local platform = PlatformSettings.Part
        PlatformSettings.Part = nil
        PlatformSettings.UpHeld = false
        PlatformSettings.DownHeld = false
        PlatformSettings.ForwardHeld = false

        if platform and platform.Parent then
                pcall(function()
                        platform:Destroy()
                end)
        end
end

local function getPlatformCharacterData()
        local character = LocalPlayer.Character

        if not character or not character.Parent then
                return nil, nil, nil
        end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local root = getRoot(character)

        if not humanoid
                or not humanoid.Parent
                or not root
                or not root.Parent then
                return nil, nil, nil
        end

        return character, humanoid, root
end

local function getPlatformStartCFrame()
        local _, humanoid, root = getPlatformCharacterData()

        if not humanoid or not root then
                return nil
        end

        local platformHalfHeight = PlatformSettings.Size.Y * 0.5
        local offset = humanoid.HipHeight + root.Size.Y * 0.5 + platformHalfHeight

        return CFrame.new(root.Position - Vector3.new(0, offset, 0))
end

local function shouldCarryCharacter(platform, root, humanoid)
        if not platform
                or not platform.Parent
                or not root
                or not root.Parent
                or not humanoid
                or not humanoid.Parent then
                return false
        end

        local point = platform.CFrame:PointToObjectSpace(root.Position)
        local expectedY = humanoid.HipHeight
                + root.Size.Y * 0.5
                + platform.Size.Y * 0.5

        return math.abs(point.X) <= platform.Size.X * 0.5 + 1
                and math.abs(point.Z) <= platform.Size.Z * 0.5 + 1
                and math.abs(point.Y - expectedY) <= 6
end

local function movePlatformBy(offset)
        local platform = PlatformSettings.Part

        if not platform or not platform.Parent then
                return
        end

        local nextCFrame = platform.CFrame + offset
        platform.CFrame = nextCFrame

        local _, humanoid, root = getPlatformCharacterData()

        if shouldCarryCharacter(platform, root, humanoid) then
                root.CFrame = root.CFrame + offset
                root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        end
end

local function getPlatformMoveDirection()
        local direction = Vector3.new(0, 0, 0)

        if PlatformSettings.UpHeld then
                direction += Vector3.new(0, 1, 0)
        end

        if PlatformSettings.DownHeld then
                direction -= Vector3.new(0, 1, 0)
        end

        if PlatformSettings.ForwardHeld then
                local camera = Workspace.CurrentCamera
                local look = camera and camera.CFrame.LookVector or Vector3.new(0, 0, -1)
                local forward = Vector3.new(look.X, 0, look.Z)

                if forward.Magnitude > 0.001 then
                        direction += forward.Unit
                end
        end

        return direction
end

local function updatePlatform(deltaTime)
        if not running
                or not PlatformSettings.Enabled
                or not PlatformSettings.Part
                or not PlatformSettings.Part.Parent then
                return
        end

        local duration = math.max(tonumber(deltaTime) or 0, 0)

        if duration <= 0 then
                return
        end

        local direction = getPlatformMoveDirection()

        if direction.Magnitude > 0.001 then
                movePlatformBy(direction.Unit * PlatformSettings.MoveSpeed * duration)
        end

        local platform = PlatformSettings.Part
        local _, humanoid, root = getPlatformCharacterData()

        if not platform
                or not platform.Parent
                or not humanoid
                or not root then
                return
        end

        local footOffset = humanoid.HipHeight
                + root.Size.Y * 0.5
                + platform.Size.Y * 0.5
        local targetPosition = root.Position - Vector3.new(0, footOffset, 0)
        local currentPosition = platform.Position
        local horizontalDelta = Vector3.new(
                targetPosition.X - currentPosition.X,
                0,
                targetPosition.Z - currentPosition.Z
        )
        local horizontalDistance = horizontalDelta.Magnitude
        local verticalDelta = targetPosition.Y - currentPosition.Y

        if horizontalDistance > PlatformSettings.TrackSnapDistance
                or math.abs(verticalDelta) > PlatformSettings.TrackSnapDistance then
                platform.CFrame = CFrame.new(targetPosition)
                return
        end

        local horizontalOffset = Vector3.new(0, 0, 0)

        if horizontalDistance > 0.001 then
                local horizontalStep = math.min(
                        horizontalDistance,
                        PlatformSettings.TrackHorizontalSpeed * duration
                )
                horizontalOffset = horizontalDelta.Unit * horizontalStep
        end

        local downwardVelocity = math.max(-root.AssemblyLinearVelocity.Y, 0)
        local verticalSpeed = PlatformSettings.TrackUpSpeed

        if verticalDelta < 0 then
                verticalSpeed = PlatformSettings.TrackDownSpeed + downwardVelocity * 5

                if root.Position.Y < currentPosition.Y - 3 then
                        verticalSpeed = math.max(
                                verticalSpeed,
                                PlatformSettings.TrackSwoopSpeed + downwardVelocity * 6
                        )
                end
        end

        local verticalOffset = math.clamp(
                verticalDelta,
                -verticalSpeed * duration,
                verticalSpeed * duration
        )

        if horizontalOffset.Magnitude > 0.001
                or math.abs(verticalOffset) > 0.001 then
                platform.CFrame = platform.CFrame + horizontalOffset
                        + Vector3.new(0, verticalOffset, 0)
        end
end

local function startPlatformForCharacter()
        clearPlatform()

        if not running or not PlatformSettings.Enabled then
                return
        end

        local cframe = getPlatformStartCFrame()

        if not cframe then
                return
        end

        local platform = Instance.new("Part")
        platform.Name = "__PlayerToolsPlatform"
        platform.Anchored = true
        platform.CanCollide = true
        platform.CanTouch = true
        platform.CanQuery = false
        platform.Size = PlatformSettings.Size
        platform.CFrame = cframe
        platform.Material = Enum.Material.Plastic
        platform.Color = Color3.fromRGB(90, 130, 205)
        platform.TopSurface = Enum.SurfaceType.Studs
        platform.Parent = Workspace

        PlatformSettings.Part = platform
        PlatformSettings.Connection = RunService.Heartbeat:Connect(function(deltaTime)
                local ok = pcall(updatePlatform, deltaTime)

                if not ok then
                        clearPlatform()
                end
        end)
end

local function setPlatformEnabled(value)
        PlatformSettings.Enabled = value and true or false

        if not PlatformSettings.Enabled then
                clearPlatform()
                return
        end

        startPlatformForCharacter()
end

local function clearVehicleSeatedConnection()
        disconnect(VehicleSettings.SeatedConnection)
        VehicleSettings.SeatedConnection = nil
end

local function clearVehicleSpeedWatch()
        disconnect(VehicleSettings.SpeedWatchConnection)
        VehicleSettings.SpeedWatchConnection = nil
end

local function clearVehicleBoost()
        disconnect(VehicleSettings.BoostConnection)
        VehicleSettings.BoostConnection = nil
end

local function findVehicleModel(seat)
        local current = seat and seat.Parent

        while current and current ~= Workspace do
                if current:IsA("Model") then
                        return current
                end

                current = current.Parent
        end

        return nil
end

local function getVehicleRoot(seat, model)
        if seat and seat:IsA("BasePart") then
                local assemblyRoot = seat.AssemblyRootPart

                if assemblyRoot and assemblyRoot:IsA("BasePart") then
                        return assemblyRoot
                end
        end

        if model and model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
                return model.PrimaryPart
        end

        if model then
                for _, object in ipairs(model:GetDescendants()) do
                        if object:IsA("BasePart") then
                                local assemblyRoot = object.AssemblyRootPart

                                if assemblyRoot and assemblyRoot:IsA("BasePart") then
                                        return assemblyRoot
                                end

                                return object
                        end
                end
        end

        return seat
end

local function isVehicleSeatPart(seat)
        return seat
                and seat:IsA("BasePart")
                and (seat:IsA("Seat") or seat:IsA("VehicleSeat"))
end

local function clearVehicleJumpStabilizer()
        VehicleJumpSettings.StabilizerToken += 1

        if VehicleJumpSettings.Stabilizer then
                pcall(function()
                        VehicleJumpSettings.Stabilizer:Destroy()
                end)
        end

        VehicleJumpSettings.Stabilizer = nil
end

local function clearVehicleFlipAssist()
        if VehicleSettings.FlipGyro then
                pcall(function()
                        VehicleSettings.FlipGyro:Destroy()
                end)
        end

        VehicleSettings.FlipGyro = nil
        VehicleSettings.FlipRoot = nil
end

local function getVehicleUprightCFrame(root, seat)
        local heading = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)

        if heading.Magnitude < 0.001 then
                heading = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
        end

        if heading.Magnitude < 0.001 then
                heading = Vector3.zAxis
        else
                heading = heading.Unit
        end

        return CFrame.lookAt(root.Position, root.Position + heading, Vector3.yAxis)
end

local function clearVehicleTeleportReinforcement()
        VehicleTeleportSettings.ReinforceToken += 1
        disconnect(VehicleTeleportSettings.ReinforceConnection)
        VehicleTeleportSettings.ReinforceConnection = nil
        VehicleTeleportSettings.ReinforceRoot = nil
        VehicleTeleportSettings.ReinforceSeat = nil
        VehicleTeleportSettings.ReinforceParts = nil
        VehicleTeleportSettings.ReinforceOffsets = nil
end

local function restoreVehicleSpeed()
        clearVehicleSpeedWatch()
        clearVehicleBoost()
        clearVehicleJumpStabilizer()
        clearVehicleFlipAssist()
        clearVehicleTeleportReinforcement()

        if stopVehicleFlyRuntime then
                stopVehicleFlyRuntime()
        end

        local seat = VehicleSettings.CurrentSeat

        if seat
                and seat.Parent
                and seat:IsA("VehicleSeat") then
                pcall(function()
                        if VehicleSettings.OriginalMaxSpeed[seat] ~= nil then
                                seat.MaxSpeed = VehicleSettings.OriginalMaxSpeed[seat]
                        end

                        if VehicleSettings.OriginalTurnSpeed[seat] ~= nil then
                                seat.TurnSpeed = VehicleSettings.OriginalTurnSpeed[seat]
                        end
                end)
        end

        VehicleSettings.CurrentSeat = nil
        VehicleSettings.CurrentModel = nil
        VehicleSettings.CurrentRoot = nil
        VehicleSettings.Updating = false
end

local function applyVehicleSeatSpeed()
        local seat = VehicleSettings.CurrentSeat

        if not running
                or not seat
                or not seat.Parent
                or not seat:IsA("VehicleSeat") then
                return
        end

        local speed = tonumber(VehicleSettings.Speed) or 60

        pcall(function()
                if VehicleSettings.OriginalMaxSpeed[seat] == nil then
                        VehicleSettings.OriginalMaxSpeed[seat] = seat.MaxSpeed
                end

                if seat.MaxSpeed ~= speed then
                        VehicleSettings.Updating = true
                        seat.MaxSpeed = speed
                        VehicleSettings.Updating = false
                end
        end)
end

local function applyVehicleSeatSteering()
        local seat = VehicleSettings.CurrentSeat

        if not running
                or not seat
                or not seat.Parent
                or not seat:IsA("VehicleSeat") then
                return
        end

        local strength = tonumber(VehicleSettings.SteeringStrength) or 8

        pcall(function()
                if VehicleSettings.OriginalTurnSpeed[seat] == nil then
                        VehicleSettings.OriginalTurnSpeed[seat] = seat.TurnSpeed
                end

                if seat.TurnSpeed ~= strength then
                        VehicleSettings.Updating = true
                        seat.TurnSpeed = strength
                        VehicleSettings.Updating = false
                end
        end)
end

local function getVehicleSteer(seat)
        if seat and seat:IsA("VehicleSeat") then
                local steer = 0

                pcall(function()
                        steer = tonumber(seat.SteerFloat) or 0
                end)

                if math.abs(steer) > 0.01 then
                        return math.clamp(steer, -1, 1)
                end

                pcall(function()
                        steer = tonumber(seat.Steer) or 0
                end)

                if math.abs(steer) > 0.01 then
                        return math.clamp(steer, -1, 1)
                end
        end

        local steer = 0

        if UserInputService:IsKeyDown(Enum.KeyCode.D)
                or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
                steer += 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.A)
                or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
                steer -= 1
        end

        return math.clamp(steer, -1, 1)
end

local function stabilizeVehicle(root, seat, deltaTime)
        if VehicleFlySettings.Enabled then
                clearVehicleFlipAssist()
                return
        end

        local upVector = root.CFrame.UpVector
        local needsCorrection = upVector.Y < 0.35
        local gyro = VehicleSettings.FlipGyro

        if not needsCorrection and gyro and upVector.Y >= 0.88 then
                clearVehicleFlipAssist()
                return
        end

        if not needsCorrection and not gyro then
                return
        end

        if not gyro
                or not gyro.Parent
                or VehicleSettings.FlipRoot ~= root then
                clearVehicleFlipAssist()

                gyro = Instance.new("BodyGyro")
                gyro.Name = "__PlayerToolsVehicleFlipStabilizer"
                gyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
                gyro.P = 50000
                gyro.D = 2200
                gyro.Parent = root

                VehicleSettings.FlipGyro = gyro
                VehicleSettings.FlipRoot = root
        end

        gyro.CFrame = getVehicleUprightCFrame(root, seat)

        local angularVelocity = root.AssemblyAngularVelocity
        root.AssemblyAngularVelocity = Vector3.new(
                angularVelocity.X * 0.2,
                angularVelocity.Y * 0.8,
                angularVelocity.Z * 0.2
        )
end

local function getVehicleThrottle(seat)
        if seat and seat:IsA("VehicleSeat") then
                local throttle = 0

                pcall(function()
                        throttle = tonumber(seat.ThrottleFloat) or 0
                end)

                if math.abs(throttle) > 0.01 then
                        return math.clamp(throttle, -1, 1)
                end

                pcall(function()
                        throttle = tonumber(seat.Throttle) or 0
                end)

                if math.abs(throttle) > 0.01 then
                        return math.clamp(throttle, -1, 1)
                end
        end

        local throttle = 0

        if UserInputService:IsKeyDown(Enum.KeyCode.W)
                or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
                throttle += 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.S)
                or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
                throttle -= 1
        end

        return math.clamp(throttle, -1, 1)
end

local function isVehicleSpeedBoostActive()
        return os.clock() < VehicleSpeedBoostSettings.ActiveUntil
end

local function updateVehicleBoost(deltaTime)
        if not running then
                return
        end

        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        if not seat
                or not seat.Parent
                or not root
                or not root.Parent
                or not humanoid
                or not humanoid.Parent
                or not isVehicleSeatPart(seat)
                or seat.Occupant ~= humanoid then
                clearVehicleFlipAssist()
                return
        end

        local delta = math.max(tonumber(deltaTime) or 0, 0)

        if not VehicleFlySettings.Enabled then
                applyVehicleSeatSpeed()
                applyVehicleSeatSteering()

                local forward = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)

                if forward.Magnitude > 0.001 then
                        forward = forward.Unit

                        local throttle = getVehicleThrottle(seat)
                        local speed = tonumber(VehicleSettings.Speed) or 60
                        local velocity = root.AssemblyLinearVelocity
                        local forwardSpeed = velocity:Dot(forward)
                        local targetSpeed = throttle * speed

                        if isVehicleSpeedBoostActive() then
                                targetSpeed = math.max(
                                        targetSpeed,
                                        tonumber(VehicleSpeedBoostSettings.Power) or 160
                                )
                        end

                        local alpha = 1 - math.exp(-18 * delta)
                        local nextForwardSpeed = forwardSpeed + (targetSpeed - forwardSpeed) * alpha
                        local lateralVelocity = velocity - forward * forwardSpeed

                        root.AssemblyLinearVelocity = lateralVelocity + forward * nextForwardSpeed

                        local steer = getVehicleSteer(seat)
                        local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
                        local movementFactor = math.clamp(horizontalSpeed / math.max(speed, 1), 0, 1)
                        local targetYaw = -steer
                                * (tonumber(VehicleSettings.SteeringStrength) or 8)
                                * movementFactor
                        local angularVelocity = root.AssemblyAngularVelocity
                        local steeringAlpha = 1 - math.exp(-14 * delta)

                        root.AssemblyAngularVelocity = Vector3.new(
                                angularVelocity.X,
                                angularVelocity.Y + (targetYaw - angularVelocity.Y) * steeringAlpha,
                                angularVelocity.Z
                        )
                end
        end

        local jumpStabilizer = VehicleJumpSettings.Stabilizer

        if jumpStabilizer and jumpStabilizer.Parent then
                jumpStabilizer.CFrame = getVehicleUprightCFrame(root, seat)
        end

        stabilizeVehicle(root, seat, delta)
end

local function canVehicleJump()
        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        return running
                and seat
                and seat.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
                and isVehicleSeatPart(seat)
                and seat.Occupant == humanoid
end

local function jumpVehicle()
        if not canVehicleJump() then
                return
        end

        local now = os.clock()

        if now - VehicleJumpSettings.LastJump < VehicleJumpSettings.Cooldown then
                return
        end

        VehicleJumpSettings.LastJump = now

        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local power = tonumber(VehicleJumpSettings.Power) or 90
        local velocity = root.AssemblyLinearVelocity
        local forward = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)

        if forward.Magnitude > 0.001 then
                forward = forward.Unit
        else
                forward = Vector3.zero
        end

        local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
        local forwardKick = math.clamp(horizontalSpeed * 0.12, power * 0.08, power * 0.28)
        local upwardSpeed = math.max(velocity.Y, power)

        root.AssemblyLinearVelocity = Vector3.new(
                velocity.X,
                upwardSpeed,
                velocity.Z
        ) + forward * forwardKick

        local angularVelocity = root.AssemblyAngularVelocity
        root.AssemblyAngularVelocity = Vector3.new(
                0,
                angularVelocity.Y * 0.55,
                0
        )

        if not VehicleFlySettings.Enabled then
                clearVehicleJumpStabilizer()

                local heading = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)

                if heading.Magnitude < 0.001 then
                        heading = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
                end

                if heading.Magnitude > 0.001 then
                        heading = heading.Unit

                        local stabilizer = Instance.new("BodyGyro")
                        stabilizer.Name = "__PlayerToolsVehicleJumpStabilizer"
                        stabilizer.MaxTorque = Vector3.new(1e8, 0, 1e8)
                        stabilizer.P = 30000
                        stabilizer.D = 1600
                        stabilizer.CFrame = CFrame.lookAt(
                                root.Position,
                                root.Position + heading,
                                Vector3.yAxis
                        )
                        stabilizer.Parent = root

                        VehicleJumpSettings.Stabilizer = stabilizer
                        local token = VehicleJumpSettings.StabilizerToken
                        local holdTime = 0.45 + math.clamp(power / 250, 0, 1) * 0.55

                        task.delay(holdTime, function()
                                if VehicleJumpSettings.StabilizerToken == token
                                        and VehicleJumpSettings.Stabilizer == stabilizer then
                                        VehicleJumpSettings.Stabilizer = nil
                                        pcall(function()
                                                stabilizer:Destroy()
                                        end)
                                end
                        end)
                end
        end
end

local function canClickTeleport()
        local character = LocalPlayer.Character
        local root = getRoot(character)
        local humanoid = MovementSettings.Humanoid

        return running
                and ClickTeleportSettings.Enabled
                and character
                and character.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
end

local function getClickTeleportTarget(screenPosition)
        local camera = Workspace.CurrentCamera
        local character = LocalPlayer.Character

        if not camera then
                return nil
        end

        local position = screenPosition or UserInputService:GetMouseLocation()
        local ray = camera:ScreenPointToRay(position.X, position.Y)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = character and {character} or {}
        params.IgnoreWater = false

        local result = Workspace:Raycast(ray.Origin, ray.Direction * 10000, params)

        if not result then
                return nil
        end

        return result.Position
end

local function teleportCharacterToMouse(screenPosition)
        if not canClickTeleport() then
                return
        end

        local now = os.clock()

        if now - ClickTeleportSettings.LastTeleport < ClickTeleportSettings.Cooldown then
                return
        end

        local destination = getClickTeleportTarget(screenPosition)

        if not destination then
                return
        end

        local root = getRoot(LocalPlayer.Character)

        if not root or not root.Parent then
                return
        end

        local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)

        if look.Magnitude < 0.001 then
                look = Vector3.zAxis
        else
                look = look.Unit
        end

        local lift = math.max(root.Size.Y * 0.5 + 2, 3)
        local position = destination + Vector3.yAxis * lift

        root.CFrame = CFrame.lookAt(position, position + look)
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        ClickTeleportSettings.LastTeleport = now
end

local function canVehicleSpeedBoost()
        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        return running
                and seat
                and seat.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
                and not VehicleFlySettings.Enabled
                and not VehicleFlingSettings.Enabled
                and not VehicleTeleportSettings.ReinforceConnection
                and isVehicleSeatPart(seat)
                and seat.Occupant == humanoid
end

local function boostVehicleSpeed()
        if not canVehicleSpeedBoost() then
                return
        end

        local now = os.clock()

        if now - VehicleSpeedBoostSettings.LastBoost < VehicleSpeedBoostSettings.Cooldown then
                return
        end

        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local forward = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z)

        if forward.Magnitude < 0.001 then
                return
        end

        forward = forward.Unit

        local power = tonumber(VehicleSpeedBoostSettings.Power) or 160
        local velocity = root.AssemblyLinearVelocity
        local forwardSpeed = velocity:Dot(forward)
        local lateralVelocity = velocity - forward * forwardSpeed
        local targetSpeed = math.max(forwardSpeed, power)

        root.AssemblyLinearVelocity = lateralVelocity + forward * targetSpeed
        VehicleSpeedBoostSettings.LastBoost = now
        VehicleSpeedBoostSettings.ActiveUntil = now + VehicleSpeedBoostSettings.Duration
end

local function canVehicleFling()
        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        return running
                and VehicleFlingSettings.Enabled
                and seat
                and seat.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
                and isVehicleSeatPart(seat)
                and seat.Occupant == humanoid
end

local function setVehicleFlingEnabled(value)
        local enabled = value and true or false

        if VehicleFlingSettings.Enabled == enabled then
                return
        end

        VehicleFlingSettings.Enabled = enabled
        VehicleFlingSettings.WorkerToken += 1

        if not enabled then
                return
        end

        local workerToken = VehicleFlingSettings.WorkerToken

        task.spawn(function()
                local verticalJitter = 0.1

                while running
                        and VehicleFlingSettings.Enabled
                        and workerToken == VehicleFlingSettings.WorkerToken do
                        RunService.Heartbeat:Wait()

                        if not running
                                or not VehicleFlingSettings.Enabled
                                or workerToken ~= VehicleFlingSettings.WorkerToken then
                                break
                        end

                        if not VehicleFlySettings.Enabled
                                and not VehicleTeleportSettings.ReinforceConnection
                                and canVehicleFling() then
                                local root = VehicleSettings.CurrentRoot

                                if root and root.Parent then
                                        local savedVelocity = root.AssemblyLinearVelocity
                                        local power = math.clamp(
                                                tonumber(VehicleFlingSettings.Power) or 100,
                                                1,
                                                1000
                                        )

                                        root.AssemblyLinearVelocity = savedVelocity * power
                                                + Vector3.new(0, power, 0)

                                        RunService.RenderStepped:Wait()

                                        if running
                                                and VehicleFlingSettings.Enabled
                                                and workerToken == VehicleFlingSettings.WorkerToken
                                                and root
                                                and root.Parent
                                                and VehicleSettings.CurrentRoot == root then
                                                root.AssemblyLinearVelocity = savedVelocity
                                        end

                                        RunService.Stepped:Wait()

                                        if running
                                                and VehicleFlingSettings.Enabled
                                                and workerToken == VehicleFlingSettings.WorkerToken
                                                and root
                                                and root.Parent
                                                and VehicleSettings.CurrentRoot == root then
                                                root.AssemblyLinearVelocity = savedVelocity
                                                        + Vector3.new(0, verticalJitter, 0)
                                                verticalJitter = -verticalJitter
                                        end
                                end
                        end
                end
        end)
end

local function canVehicleTeleport()
        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        return running
                and VehicleTeleportSettings.Enabled
                and seat
                and seat.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
                and isVehicleSeatPart(seat)
                and seat.Occupant == humanoid
end

local function getVehicleTeleportTarget(screenPosition)
        local root = VehicleSettings.CurrentRoot
        local model = VehicleSettings.CurrentModel
        local target = Mouse.Target

        if target
                and target:IsA("BasePart")
                and root
                and root.Parent
                and (not model or not target:IsDescendantOf(model))
                and target.AssemblyRootPart ~= root.AssemblyRootPart
                and Mouse.Hit then
                return Mouse.Hit.Position
        end

        local camera = Workspace.CurrentCamera

        if not camera then
                return nil
        end

        local position = screenPosition or UserInputService:GetMouseLocation()
        local ray = camera:ScreenPointToRay(position.X, position.Y)
        local filter = {}

        if LocalPlayer.Character then
                table.insert(filter, LocalPlayer.Character)
        end

        if model then
                table.insert(filter, model)
        end

        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = filter
        params.IgnoreWater = false

        local result = Workspace:Raycast(ray.Origin, ray.Direction * 10000, params)

        return result and result.Position or nil
end

local function hasHumanoidAncestor(instance)
        local current = instance

        while current and current ~= Workspace do
                if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
                        return true
                end

                current = current.Parent
        end

        return false
end

local function countModelBaseParts(model, limit)
        local count = 0

        for _, object in ipairs(model:GetDescendants()) do
                if object:IsA("BasePart") then
                        count += 1

                        if limit and count > limit then
                                return count
                        end
                end
        end

        return count
end

local function collectVehicleTeleportModels(root, model)
        local models = {}
        local seen = {}

        local function addModel(candidate)
                if candidate
                        and candidate:IsA("Model")
                        and candidate.Parent
                        and not seen[candidate]
                        and not hasHumanoidAncestor(candidate) then
                        seen[candidate] = true
                        table.insert(models, candidate)
                end
        end

        local current = root

        while current and current ~= Workspace do
                if current:IsA("Model") then
                        local partCount = countModelBaseParts(current, 450)

                        if partCount <= 450 then
                                addModel(current)
                        elseif #models > 0 then
                                break
                        end
                end

                current = current.Parent
        end

        if model and model.Parent then
                addModel(model)
        end

        return models
end

local function collectVehicleTeleportParts(root, model)
        local parts = {}
        local seen = {}
        local queue = {}
        local nearbyRadius = math.clamp(
                tonumber(VehicleTeleportSettings.NearbyRadius) or 70,
                25,
                150
        )

        local function addPart(part)
                if part
                        and part:IsA("BasePart")
                        and part.Parent
                        and not seen[part]
                        and not hasHumanoidAncestor(part) then
                        seen[part] = true
                        table.insert(parts, part)
                        table.insert(queue, part)
                end
        end

        addPart(root)

        for _, vehicleModel in ipairs(collectVehicleTeleportModels(root, model)) do
                for _, object in ipairs(vehicleModel:GetDescendants()) do
                        if object:IsA("BasePart") then
                                addPart(object)
                        end
                end
        end

        local queueIndex = 1

        while queueIndex <= #queue do
                local part = queue[queueIndex]
                queueIndex += 1

                pcall(function()
                        for _, connected in ipairs(part:GetConnectedParts(true)) do
                                addPart(connected)
                        end
                end)
        end

        local overlap = OverlapParams.new()
        overlap.FilterType = Enum.RaycastFilterType.Exclude
        overlap.FilterDescendantsInstances = LocalPlayer.Character and {LocalPlayer.Character} or {}
        overlap.MaxParts = 0

        local nearbyParts = {}

        pcall(function()
                nearbyParts = Workspace:GetPartBoundsInRadius(
                        root.Position,
                        nearbyRadius,
                        overlap
                )
        end)

        for _, part in ipairs(nearbyParts) do
                if part
                        and part:IsA("BasePart")
                        and not part.Anchored
                        and not hasHumanoidAncestor(part)
                        and (part.Position - root.Position).Magnitude <= nearbyRadius then
                        addPart(part)
                end
        end

        queueIndex = 1

        while queueIndex <= #queue do
                local part = queue[queueIndex]
                queueIndex += 1

                pcall(function()
                        for _, connected in ipairs(part:GetConnectedParts(true)) do
                                addPart(connected)
                        end
                end)
        end

        return parts
end

local function captureVehicleTeleportOffsets(root, parts)
        local offsets = {}

        for _, part in ipairs(parts) do
                if part and part.Parent then
                        offsets[part] = root.CFrame:ToObjectSpace(part.CFrame)
                end
        end

        return offsets
end

local function applyVehicleTeleportState(root, desiredRoot, parts, offsets)
        if not root or not root.Parent then
                return
        end

        local movingParts = {}
        local targetCFrames = {}

        for _, part in ipairs(parts) do
                local offset = offsets[part]

                if part
                        and part.Parent
                        and offset then
                        table.insert(movingParts, part)
                        table.insert(targetCFrames, desiredRoot * offset)
                end
        end

        local moved = false

        if #movingParts > 0 then
                moved = pcall(function()
                        Workspace:BulkMoveTo(
                                movingParts,
                                targetCFrames,
                                Enum.BulkMoveMode.FireCFrameChanged
                        )
                end)
        end

        if not moved then
                for index, part in ipairs(movingParts) do
                        pcall(function()
                                part.CFrame = targetCFrames[index]
                        end)
                end
        end

        for _, part in ipairs(movingParts) do
                pcall(function()
                        part.AssemblyLinearVelocity = Vector3.zero
                        part.AssemblyAngularVelocity = Vector3.zero
                end)
        end

        pcall(function()
                root.CFrame = desiredRoot
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
        end)
end

local function startVehicleTeleportReinforcement(root, seat, desiredRoot, parts, offsets)
        clearVehicleTeleportReinforcement()

        VehicleTeleportSettings.ReinforceRoot = root
        VehicleTeleportSettings.ReinforceSeat = seat
        VehicleTeleportSettings.ReinforceParts = parts
        VehicleTeleportSettings.ReinforceOffsets = offsets

        local token = VehicleTeleportSettings.ReinforceToken
        local expiresAt = os.clock() + VehicleTeleportSettings.ReinforceDuration

        VehicleTeleportSettings.ReinforceConnection = RunService.Heartbeat:Connect(function()
                local humanoid = MovementSettings.Humanoid

                if not running
                        or not VehicleTeleportSettings.Enabled
                        or token ~= VehicleTeleportSettings.ReinforceToken
                        or os.clock() >= expiresAt
                        or not root
                        or not root.Parent
                        or not seat
                        or not seat.Parent
                        or not humanoid
                        or not humanoid.Parent
                        or VehicleSettings.CurrentRoot ~= root
                        or VehicleSettings.CurrentSeat ~= seat
                        or seat.Occupant ~= humanoid then
                        clearVehicleTeleportReinforcement()
                        return
                end

                applyVehicleTeleportState(root, desiredRoot, parts, offsets)
        end)

        applyVehicleTeleportState(root, desiredRoot, parts, offsets)
end

local function teleportVehicleToMouse(screenPosition)
        if not canVehicleTeleport() then
                return
        end

        local now = os.clock()

        if now - VehicleTeleportSettings.LastTeleport < VehicleTeleportSettings.Cooldown then
                return
        end

        local destination = getVehicleTeleportTarget(screenPosition)

        if not destination then
                return
        end

        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local model = VehicleSettings.CurrentModel
        local lift = math.max(root.Size.Y * 0.5 + 1, 2)

        if model and model.Parent then
                local ok, _, size = pcall(function()
                        return model:GetBoundingBox()
                end)

                if ok and size then
                        lift = math.max(size.Y * 0.5 + 1, lift)
                end
        end

        local upright = getVehicleUprightCFrame(root, seat)
        local desiredRoot = CFrame.new(destination + Vector3.yAxis * lift)
                * (upright - upright.Position)
        local parts = collectVehicleTeleportParts(root, model)
        local offsets = captureVehicleTeleportOffsets(root, parts)

        clearVehicleFlipAssist()
        startVehicleTeleportReinforcement(root, seat, desiredRoot, parts, offsets)
        VehicleTeleportSettings.LastTeleport = now
end

local function setVehicleTeleportEnabled(value)
        VehicleTeleportSettings.Enabled = value and true or false

        if not VehicleTeleportSettings.Enabled then
                clearVehicleTeleportReinforcement()
        end
end

local function startVehicleBoost()
        clearVehicleBoost()

        VehicleSettings.BoostConnection = RunService.Heartbeat:Connect(updateVehicleBoost)
end

local function setVehicleSeat(seat)
        if seat == VehicleSettings.CurrentSeat then
                applyVehicleSeatSpeed()
                return
        end

        restoreVehicleSpeed()

        if not isVehicleSeatPart(seat) then
                return
        end

        VehicleSettings.CurrentSeat = seat
        VehicleSettings.CurrentModel = findVehicleModel(seat)
        VehicleSettings.CurrentRoot = getVehicleRoot(seat, VehicleSettings.CurrentModel)

        if not VehicleSettings.CurrentRoot or not VehicleSettings.CurrentRoot:IsA("BasePart") then
                restoreVehicleSpeed()
                return
        end

        if seat:IsA("VehicleSeat") then
                VehicleSettings.OriginalMaxSpeed[seat] = seat.MaxSpeed
                VehicleSettings.OriginalTurnSpeed[seat] = seat.TurnSpeed

                VehicleSettings.SpeedWatchConnection = seat:GetPropertyChangedSignal("MaxSpeed"):Connect(function()
                        if running
                                and VehicleSettings.CurrentSeat == seat
                                and not VehicleSettings.Updating
                                and seat.MaxSpeed ~= VehicleSettings.Speed then
                                task.defer(applyVehicleSeatSpeed)
                        end
                end)
        end

        applyVehicleSeatSpeed()
        applyVehicleSeatSteering()
        startVehicleBoost()

        if restartVehicleFly then
                restartVehicleFly()
        end
end

local function bindVehicleHumanoid(humanoid)
        clearVehicleSeatedConnection()
        restoreVehicleSpeed()

        if not running or not humanoid or not humanoid.Parent then
                return
        end

        VehicleSettings.SeatedConnection = humanoid.Seated:Connect(function(isSeated, seatPart)
                if isSeated then
                        setVehicleSeat(seatPart)
                else
                        setVehicleSeat(nil)
                end
        end)

        setVehicleSeat(humanoid.SeatPart)
end

local function bindMovementCharacter(character)
        clearSpeedWatcher()
        MovementSettings.Humanoid = nil
        MovementSettings.OriginalSpeed = nil

        if not character then
                return
        end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if not humanoid then
                humanoid = character:WaitForChild("Humanoid", 10)
        end

        if not running or not humanoid or not humanoid:IsA("Humanoid") then
                return
        end

        MovementSettings.Humanoid = humanoid
        bindVehicleHumanoid(humanoid)

        if MovementSettings.Noclip then
                applyNoclip()
        end

        if PlatformSettings.Enabled then
                task.defer(function()
                        if running
                                and PlatformSettings.Enabled
                                and LocalPlayer.Character == character then
                                startPlatformForCharacter()
                        end
                end)
        end

        if MovementSettings.Enabled then
                MovementSettings.OriginalSpeed = humanoid.WalkSpeed
                applySpeed()
                watchSpeed()
        end
end

local function setSpeedEnabled(value)
        MovementSettings.Enabled = value and true or false

        local humanoid = MovementSettings.Humanoid

        if not MovementSettings.Enabled then
                clearSpeedWatcher()

                if humanoid
                        and humanoid.Parent
                        and MovementSettings.OriginalSpeed ~= nil then
                        MovementSettings.Updating = true
                        humanoid.WalkSpeed = MovementSettings.OriginalSpeed
                        MovementSettings.Updating = false
                end

                MovementSettings.OriginalSpeed = nil
                return
        end

        if not humanoid or not humanoid.Parent then
                bindMovementCharacter(LocalPlayer.Character)
                humanoid = MovementSettings.Humanoid
        end

        if humanoid and humanoid.Parent then
                MovementSettings.OriginalSpeed = humanoid.WalkSpeed
                applySpeed()
                watchSpeed()
        end
end

local function clearFlyAnimationLock()
        disconnect(FlySettings.AnimationConnection)
        FlySettings.AnimationConnection = nil

        local animateScript = FlySettings.AnimateScript

        if animateScript
                and animateScript.Parent
                and FlySettings.OriginalAnimateDisabled ~= nil then
                pcall(function()
                        animateScript.Disabled = FlySettings.OriginalAnimateDisabled
                end)
        end

        FlySettings.AnimateScript = nil
        FlySettings.OriginalAnimateDisabled = nil
end

local function stopFlyAnimationTrack(track)
        if track then
                pcall(function()
                        track:Stop(0)
                end)
        end
end

local function lockFlyAnimations(character, humanoid)
        clearFlyAnimationLock()

        if not character
                or not character.Parent
                or not humanoid
                or not humanoid.Parent then
                return
        end

        local animateScript = character:FindFirstChild("Animate")

        if animateScript and animateScript:IsA("LocalScript") then
                FlySettings.AnimateScript = animateScript
                FlySettings.OriginalAnimateDisabled = animateScript.Disabled
                animateScript.Disabled = true
        end

        local animator = humanoid:FindFirstChildOfClass("Animator")

        if not animator then
                local candidate = humanoid:FindFirstChild("Animator")

                if candidate and candidate:IsA("Animator") then
                        animator = candidate
                end
        end

        if not animator then
                return
        end

        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                stopFlyAnimationTrack(track)
        end

        FlySettings.AnimationConnection = animator.AnimationPlayed:Connect(function(track)
                if running
                        and FlySettings.Enabled
                        and FlySettings.Humanoid == humanoid then
                        task.defer(stopFlyAnimationTrack, track)
                end
        end)
end

local function destroyFlyBodyMovers()
        if FlySettings.BodyVelocity then
                pcall(function()
                        FlySettings.BodyVelocity:Destroy()
                end)
        end

        if FlySettings.BodyGyro then
                pcall(function()
                        FlySettings.BodyGyro:Destroy()
                end)
        end

        FlySettings.BodyVelocity = nil
        FlySettings.BodyGyro = nil
end

local function stopFlyRuntime()
        pcall(function()
                RunService:UnbindFromRenderStep(FLY_BIND_NAME)
        end)

        clearFlyAnimationLock()

        local root = FlySettings.Root
        local humanoid = FlySettings.Humanoid
        local carriedVelocity = FlySettings.CurrentVelocity

        destroyFlyBodyMovers()

        if root and root.Parent then
                root.AssemblyLinearVelocity = carriedVelocity * 0.15
                root.AssemblyAngularVelocity = Vector3.zero
        end

        if humanoid and humanoid.Parent then
                if FlySettings.OriginalAutoRotate ~= nil then
                        humanoid.AutoRotate = FlySettings.OriginalAutoRotate
                end

                if FlySettings.OriginalPlatformStand ~= nil then
                        humanoid.PlatformStand = FlySettings.OriginalPlatformStand
                end

                if humanoid.Health > 0 then
                        humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
                end
        end

        FlySettings.Root = nil
        FlySettings.Humanoid = nil
        FlySettings.CurrentVelocity = Vector3.zero
        FlySettings.CurrentOrientation = nil
        FlySettings.OriginalAutoRotate = nil
        FlySettings.OriginalPlatformStand = nil
end

FlySettings.MobileInput = {}
local function getFlyInput(camera)
        if UserInputService:GetFocusedTextBox() then
                return Vector3.zero, 0, 0
        end

        local forwardInput = 0
        local strafeInput = 0
        local verticalInput = 0

        if UserInputService:IsKeyDown(Enum.KeyCode.W) or FlySettings.MobileInput.W then
                forwardInput += 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.S) or FlySettings.MobileInput.S then
                forwardInput -= 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.D) or FlySettings.MobileInput.D then
                strafeInput += 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.A) or FlySettings.MobileInput.A then
                strafeInput -= 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.Space) or FlySettings.MobileInput.Space then
                verticalInput += 1
        end

        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
                or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) or FlySettings.MobileInput.Down then
                verticalInput -= 1
        end

        local direction = (camera.CFrame.LookVector * forwardInput)
                + (camera.CFrame.RightVector * strafeInput)
                + (Vector3.yAxis * verticalInput)

        if direction.Magnitude > 0 then
                direction = direction.Unit
        end

        return direction, forwardInput, strafeInput
end

local function updateFly(deltaTime)
        if not running or not FlySettings.Enabled then
                return
        end

        local root = FlySettings.Root
        local humanoid = FlySettings.Humanoid
        local bodyVelocity = FlySettings.BodyVelocity
        local bodyGyro = FlySettings.BodyGyro
        local camera = Workspace.CurrentCamera

        if not root
                or not root.Parent
                or not humanoid
                or not humanoid.Parent
                or humanoid.Health <= 0
                or not bodyVelocity
                or not bodyVelocity.Parent
                or not bodyGyro
                or not bodyGyro.Parent
                or not camera then
                return
        end

        deltaTime = tonumber(deltaTime) or (1 / 60)

        local animator = humanoid:FindFirstChildOfClass("Animator")

        if animator then
                for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                        stopFlyAnimationTrack(track)
                end
        end

        local direction, _, strafeInput = getFlyInput(camera)
        local targetVelocity = direction * FlySettings.Speed
        local currentVelocity = FlySettings.CurrentVelocity
        local response = targetVelocity.Magnitude > currentVelocity.Magnitude
                and FlySettings.Acceleration
                or FlySettings.Deceleration
        local velocityAlpha = 1 - math.exp(-response * deltaTime)

        FlySettings.CurrentVelocity = currentVelocity:Lerp(targetVelocity, velocityAlpha)
        bodyVelocity.Velocity = FlySettings.CurrentVelocity

        local lookVector = camera.CFrame.LookVector

        if lookVector.Magnitude > 0.001 then
                local velocityRatio = math.clamp(
                        FlySettings.CurrentVelocity.Magnitude / math.max(FlySettings.Speed, 1),
                        0,
                        1
                )
                local roll = -math.clamp(strafeInput, -1, 1) * math.rad(12) * velocityRatio
                local targetOrientation = CFrame.lookAt(
                        root.Position,
                        root.Position + lookVector,
                        camera.CFrame.UpVector
                ) * CFrame.Angles(0, 0, roll)

                if not FlySettings.CurrentOrientation then
                        FlySettings.CurrentOrientation = targetOrientation
                else
                        local orientationAlpha = 1 - math.exp(-18 * deltaTime)
                        FlySettings.CurrentOrientation = FlySettings.CurrentOrientation:Lerp(targetOrientation, orientationAlpha)
                end

                bodyGyro.CFrame = FlySettings.CurrentOrientation
        end
end

local function startFlyForCharacter(character)
        stopFlyRuntime()

        if not running or not FlySettings.Enabled or not character then
                return
        end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        local root = getRoot(character)

        if not humanoid then
                humanoid = character:WaitForChild("Humanoid", 10)
        end

        if not root then
                root = character:WaitForChild("HumanoidRootPart", 10)
        end

        if not running
                or not FlySettings.Enabled
                or not humanoid
                or not humanoid:IsA("Humanoid")
                or not root
                or not root:IsA("BasePart") then
                return
        end

        FlySettings.Root = root
        FlySettings.Humanoid = humanoid
        FlySettings.CurrentVelocity = Vector3.zero
        FlySettings.OriginalAutoRotate = humanoid.AutoRotate
        FlySettings.OriginalPlatformStand = humanoid.PlatformStand

        humanoid.AutoRotate = false
        humanoid.PlatformStand = true
        lockFlyAnimations(character, humanoid)
        humanoid:ChangeState(Enum.HumanoidStateType.Physics)

        local camera = Workspace.CurrentCamera
        if camera and camera.CFrame.LookVector.Magnitude > 0.001 then
                FlySettings.CurrentOrientation = CFrame.lookAt(
                        root.Position,
                        root.Position + camera.CFrame.LookVector,
                        camera.CFrame.UpVector
                )
        else
                FlySettings.CurrentOrientation = root.CFrame
        end

        local bodyVelocity = Instance.new("BodyVelocity")
        bodyVelocity.Name = "__PlayerToolsFlyVelocity"
        bodyVelocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
        bodyVelocity.P = 8000
        bodyVelocity.Velocity = Vector3.zero
        bodyVelocity.Parent = root
        FlySettings.BodyVelocity = bodyVelocity

        local bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "__PlayerToolsFlyGyro"
        bodyGyro.MaxTorque = Vector3.new(1e7, 1e7, 1e7)
        bodyGyro.P = 7000
        bodyGyro.D = 600
        bodyGyro.CFrame = FlySettings.CurrentOrientation
        bodyGyro.Parent = root
        FlySettings.BodyGyro = bodyGyro

        pcall(function()
                RunService:UnbindFromRenderStep(FLY_BIND_NAME)
        end)

        RunService:BindToRenderStep(FLY_BIND_NAME, Enum.RenderPriority.Character.Value + 1, updateFly)
end

local function setFlyEnabled(value)
        local enabled = value and true or false

        if FlySettings.Enabled == enabled then
                return
        end

        FlySettings.Enabled = enabled

        if not enabled then
                stopFlyRuntime()
                return
        end

        startFlyForCharacter(LocalPlayer.Character)
end

local function destroyVehicleFlyBodyMovers()
        if VehicleFlySettings.BodyVelocity then
                pcall(function()
                        VehicleFlySettings.BodyVelocity:Destroy()
                end)
        end

        if VehicleFlySettings.BodyGyro then
                pcall(function()
                        VehicleFlySettings.BodyGyro:Destroy()
                end)
        end

        VehicleFlySettings.BodyVelocity = nil
        VehicleFlySettings.BodyGyro = nil
end

stopVehicleFlyRuntime = function()
        pcall(function()
                RunService:UnbindFromRenderStep(VEHICLE_FLY_BIND_NAME)
        end)

        local root = VehicleFlySettings.Root
        local carriedVelocity = VehicleFlySettings.CurrentVelocity

        destroyVehicleFlyBodyMovers()

        if root and root.Parent then
                root.AssemblyLinearVelocity = carriedVelocity * 0.15
                root.AssemblyAngularVelocity = Vector3.zero
        end

        VehicleFlySettings.Root = nil
        VehicleFlySettings.Seat = nil
        VehicleFlySettings.CurrentVelocity = Vector3.zero
        VehicleFlySettings.CurrentOrientation = nil
end

local function isVehicleFlyValid()
        local seat = VehicleFlySettings.Seat
        local root = VehicleFlySettings.Root
        local humanoid = MovementSettings.Humanoid

        return running
                and VehicleFlySettings.Enabled
                and seat
                and seat.Parent
                and root
                and root.Parent
                and humanoid
                and humanoid.Parent
                and isVehicleSeatPart(seat)
                and VehicleSettings.CurrentSeat == seat
                and VehicleSettings.CurrentRoot == root
                and seat.Occupant == humanoid
end

local function updateVehicleFly(deltaTime)
        if not isVehicleFlyValid() then
                if VehicleFlySettings.Root then
                        stopVehicleFlyRuntime()
                end
                return
        end

        local root = VehicleFlySettings.Root
        local bodyVelocity = VehicleFlySettings.BodyVelocity
        local bodyGyro = VehicleFlySettings.BodyGyro
        local camera = Workspace.CurrentCamera

        if not bodyVelocity
                or not bodyVelocity.Parent
                or not bodyGyro
                or not bodyGyro.Parent
                or not camera then
                stopVehicleFlyRuntime()
                return
        end

        deltaTime = math.max(tonumber(deltaTime) or (1 / 60), 0)

        local direction, _, strafeInput = getFlyInput(camera)
        local targetVelocity = direction * VehicleFlySettings.Speed
        local currentVelocity = VehicleFlySettings.CurrentVelocity
        local response = targetVelocity.Magnitude > currentVelocity.Magnitude
                and VehicleFlySettings.Acceleration
                or VehicleFlySettings.Deceleration
        local velocityAlpha = 1 - math.exp(-response * deltaTime)

        VehicleFlySettings.CurrentVelocity = currentVelocity:Lerp(targetVelocity, velocityAlpha)
        bodyVelocity.Velocity = VehicleFlySettings.CurrentVelocity

        local lookVector = camera.CFrame.LookVector

        if lookVector.Magnitude > 0.001 then
                local velocityRatio = math.clamp(
                        VehicleFlySettings.CurrentVelocity.Magnitude / math.max(VehicleFlySettings.Speed, 1),
                        0,
                        1
                )
                local roll = -math.clamp(strafeInput, -1, 1) * math.rad(12) * velocityRatio
                local targetOrientation = CFrame.lookAt(
                        root.Position,
                        root.Position + lookVector,
                        camera.CFrame.UpVector
                ) * CFrame.Angles(0, 0, roll)

                if not VehicleFlySettings.CurrentOrientation then
                        VehicleFlySettings.CurrentOrientation = targetOrientation
                else
                        local orientationAlpha = 1 - math.exp(-18 * deltaTime)
                        VehicleFlySettings.CurrentOrientation = VehicleFlySettings.CurrentOrientation:Lerp(
                                targetOrientation,
                                orientationAlpha
                        )
                end

                bodyGyro.CFrame = VehicleFlySettings.CurrentOrientation
        end
end

local function startVehicleFly()
        stopVehicleFlyRuntime()

        if not running
                or not VehicleFlySettings.Enabled
                or not VehicleSettings.CurrentSeat
                or not VehicleSettings.CurrentRoot
                or not MovementSettings.Humanoid then
                return
        end

        local seat = VehicleSettings.CurrentSeat
        local root = VehicleSettings.CurrentRoot
        local humanoid = MovementSettings.Humanoid

        if not isVehicleSeatPart(seat)
                or not root:IsA("BasePart")
                or not humanoid.Parent
                or seat.Occupant ~= humanoid then
                return
        end

        VehicleFlySettings.Seat = seat
        VehicleFlySettings.Root = root
        VehicleFlySettings.CurrentVelocity = Vector3.zero

        local camera = Workspace.CurrentCamera

        if camera and camera.CFrame.LookVector.Magnitude > 0.001 then
                VehicleFlySettings.CurrentOrientation = CFrame.lookAt(
                        root.Position,
                        root.Position + camera.CFrame.LookVector,
                        camera.CFrame.UpVector
                )
        else
                VehicleFlySettings.CurrentOrientation = root.CFrame
        end

        local bodyVelocity = Instance.new("BodyVelocity")
        bodyVelocity.Name = "__PlayerToolsVehicleFlyVelocity"
        bodyVelocity.MaxForce = Vector3.new(1e8, 1e8, 1e8)
        bodyVelocity.P = 8000
        bodyVelocity.Velocity = Vector3.zero
        bodyVelocity.Parent = root
        VehicleFlySettings.BodyVelocity = bodyVelocity

        local bodyGyro = Instance.new("BodyGyro")
        bodyGyro.Name = "__PlayerToolsVehicleFlyGyro"
        bodyGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
        bodyGyro.P = 7000
        bodyGyro.D = 600
        bodyGyro.CFrame = VehicleFlySettings.CurrentOrientation
        bodyGyro.Parent = root
        VehicleFlySettings.BodyGyro = bodyGyro

        pcall(function()
                RunService:UnbindFromRenderStep(VEHICLE_FLY_BIND_NAME)
        end)

        RunService:BindToRenderStep(
                VEHICLE_FLY_BIND_NAME,
                Enum.RenderPriority.Character.Value + 2,
                updateVehicleFly
        )
end

restartVehicleFly = function()
        if VehicleFlySettings.Enabled then
                startVehicleFly()
        else
                stopVehicleFlyRuntime()
        end
end

local function setVehicleFlyEnabled(value)
        local enabled = value and true or false

        if VehicleFlySettings.Enabled == enabled then
                return
        end

        VehicleFlySettings.Enabled = enabled

        if not enabled then
                stopVehicleFlyRuntime()
                return
        end

        startVehicleFly()
end

local function disconnectAntiFlingConnections()
        for _, connection in ipairs(FlingSettings.AntiFlingConnections) do
                disconnect(connection)
        end

        table.clear(FlingSettings.AntiFlingConnections)
end

-- Fling: a touch fling rebuilt from the pattern working fling
-- scripts actually ship. While it is on, three protections make us
-- the immovable one. Our parts get near-infinite density, so the
-- contact reaction on us rounds to zero. Our collisions are also
-- stripped locally every Stepped - a CanCollide write is local
-- only, so every other client still sees us solid and resolves the
-- contact on their side (that is the half that flings THEM), while
-- our own client never resolves it at all (that is the half that
-- stops us flinging OURSELVES). And our velocities are zeroed the
-- moment a burst ends. The spin itself is a BodyAngularVelocity
-- mover enforced by the solver every step, but it only exists while
-- someone is actually in touch range - no idle spinning - so we
-- whirl for a fraction of a second per contact and stand still the
-- rest of the time while they get launched.
local FLING_SPIN_PER_POWER = 100
local FLING_TOUCH_RANGE = 9
local FLING_BURST_CAP = 1
local FLING_COOLDOWN = 0.35
local FLING_PHYSICS = PhysicalProperties.new(math.huge, 0.3, 0.5)

local function getFlingSpin()
        return math.clamp(tonumber(FlingSettings.Power) or 100, 1, 1000)
                * FLING_SPIN_PER_POWER
end

local function applyFlingCharacterSetup(character)
        local root = getRoot(character)

        if not root or not root.Parent then
                return
        end

        -- Near-infinite density on every part of us: contact impulses
        -- land on everyone else and the reaction on us approaches
        -- nothing. The original properties are remembered so disable
        -- puts everything back exactly as it was.
        for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") then
                        if FlingSettings.DensitySaved[part] == nil then
                                FlingSettings.DensitySaved[part] = {
                                        physics = part.CustomPhysicalProperties,
                                        canCollide = part.CanCollide
                                }
                        end

                        pcall(function()
                                part.CustomPhysicalProperties = FLING_PHYSICS
                        end)
                end
        end

        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if humanoid then
                pcall(function()
                        humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                        humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
                end)
        end
end

local function createFlingMover(root)
        local mover = Instance.new("BodyAngularVelocity")
        mover.Name = "FlingSpin"
        mover.AngularVelocity = Vector3.new(0, getFlingSpin(), 0)
        mover.MaxTorque = Vector3.new(0, math.huge, 0)
        mover.P = 1e9
        mover.Parent = root
        FlingSettings.Mover = mover
end

local function destroyFlingMover()
        local mover = FlingSettings.Mover
        FlingSettings.Mover = nil

        if mover then
                pcall(function()
                        mover:Destroy()
                end)
        end

        local root = getRoot(LocalPlayer.Character)

        if root and root.Parent then
                pcall(function()
                        root.AssemblyAngularVelocity = Vector3.zero
                        root.AssemblyLinearVelocity = Vector3.zero
                end)
        end
end

local function findFlingTouch(root)
        local position = root.Position
        local rangeSq = FLING_TOUCH_RANGE * FLING_TOUCH_RANGE

        for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LocalPlayer then
                        local target = getRoot(player.Character)

                        if target and target.Parent then
                                local offset = target.Position - position

                                if offset:Dot(offset) <= rangeSq then
                                        return true
                                end
                        end
                end
        end

        return false
end

local flingOverlap = OverlapParams.new()
flingOverlap.FilterType = Enum.RaycastFilterType.Exclude
flingOverlap.MaxParts = 128

local function isFlingPart(part)
        if not part or not part.Parent or part.Anchored then return false end
        if part == PlatformSettings.Part then return false end
        if ObjectHoldSettings.Root == part
                or (ObjectPull.IsClaimed and ObjectPull.IsClaimed(part))
                or (Shaker.IsClaimed and Shaker.IsClaimed(part))
                or (RingParts.IsClaimed and RingParts.IsClaimed(part)) then
                return false
        end
        local vehicle = VehicleSettings.CurrentModel
        if vehicle and vehicle.Parent and part:IsDescendantOf(vehicle) then return false end
        local ancestor = part.Parent
        while ancestor and ancestor ~= Workspace do
                if ancestor:IsA("Tool") or ancestor:IsA("Accessory")
                        or (ancestor:IsA("Model") and ancestor:FindFirstChildOfClass("Humanoid")) then
                        return false
                end
                ancestor = ancestor.Parent
        end
        return true
end

local function flingNearbyParts(root, now)
        if now < FlingSettings.NextPartScan then return end
        FlingSettings.NextPartScan = now + 0.1
        flingOverlap.FilterDescendantsInstances = {root.Parent}

        local parts = Workspace:GetPartBoundsInRadius(root.Position, FLING_TOUCH_RANGE, flingOverlap)
        local seen = {}
        local speed = math.clamp((tonumber(FlingSettings.Power) or 100) * 2, 2, 400)
        for _, part in ipairs(parts) do
                local assembly = part.AssemblyRootPart
                if not assembly or seen[assembly] then continue end
                seen[assembly] = true
                if not isFlingPart(part) or not isFlingPart(assembly) then continue end
                if now < (FlingSettings.PartCooldowns[assembly] or 0) then continue end

                local eligible = true
                for _, connected in ipairs(assembly:GetConnectedParts(true)) do
                        if not isFlingPart(connected) then
                                eligible = false
                                break
                        end
                end
                if not eligible then continue end

                local offset = assembly.Position - root.Position
                local horizontal = Vector3.new(offset.X, 0, offset.Z)
                local direction = if horizontal.Magnitude > 0.05 then horizontal.Unit
                        else root.CFrame.LookVector
                local mass = assembly.AssemblyMass
                if mass <= 0 or mass ~= mass or mass == math.huge then continue end
                FlingSettings.PartCooldowns[assembly] = now + FLING_COOLDOWN
                pcall(function()
                        assembly:ApplyImpulse((direction * speed + Vector3.new(0, speed * 0.25, 0)) * mass)
                end)
        end
end

local function stopFling()
        FlingSettings.Enabled = false
        FlingSettings.Generation += 1
        FlingSettings.BurstStartedAt = 0
        FlingSettings.CooldownUntil = 0
        FlingSettings.NextPartScan = 0
        table.clear(FlingSettings.PartCooldowns)
        disconnect(FlingSettings.RespawnConnection)
        FlingSettings.RespawnConnection = nil
        disconnect(FlingSettings.NoclipConnection)
        FlingSettings.NoclipConnection = nil
        disconnect(FlingSettings.BurstConnection)
        FlingSettings.BurstConnection = nil

        destroyFlingMover()

        for part, saved in pairs(FlingSettings.DensitySaved) do
                pcall(function() part.CustomPhysicalProperties = saved.physics end)
                pcall(function() part.CanCollide = saved.canCollide end)
        end

        table.clear(FlingSettings.DensitySaved)

        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")

        if humanoid then
                pcall(function()
                        humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                        humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                end)
        end
end

local function startFling()
        stopFling()
        FlingSettings.Enabled = true
        local generation = FlingSettings.Generation
        applyFlingCharacterSetup(LocalPlayer.Character)

        FlingSettings.RespawnConnection = LocalPlayer.CharacterAdded:Connect(
                function(character)
                        if not running or not FlingSettings.Enabled or FlingSettings.Generation ~= generation then
                                return
                        end

                        local root = character:WaitForChild("HumanoidRootPart", 10)

                        if running and FlingSettings.Enabled and FlingSettings.Generation == generation
                                and LocalPlayer.Character == character and root and root.Parent == character then
                                applyFlingCharacterSetup(character)
                        end
                end
        )

        -- The local collision strip. Re-applied every physics step
        -- because the humanoid re-enables collisions on its own every
        -- frame; without the loop the protection lasts one step.
        FlingSettings.NoclipConnection = RunService.Stepped:Connect(function()
                local character = LocalPlayer.Character

                if not character or not character.Parent then
                        return
                end

                for _, part in ipairs(character:GetDescendants()) do
                        if part:IsA("BasePart") and part.CanCollide then
                                pcall(function()
                                        if FlingSettings.DensitySaved[part] == nil then
                                                FlingSettings.DensitySaved[part] = {
                                                        physics = part.CustomPhysicalProperties,
                                                        canCollide = part.CanCollide
                                                }
                                        end
                                        part.CanCollide = false
                                end)
                        end
                end
        end
        )

        -- Burst driver: spin only while someone is touching us. They
        -- leave - usually because they just got launched - and the
        -- mover comes straight off with our velocities zeroed, so we
        -- never drift and never self-fling. Continuous contact is
        -- capped and cycled so a hug cannot pin the spin on forever.
        FlingSettings.BurstConnection = RunService.Heartbeat:Connect(function()
                if not FlingSettings.Enabled then
                        return
                end

                local root = getRoot(LocalPlayer.Character)

                if not root or not root.Parent then
                        return
                end

                local now = os.clock()
                local touching = findFlingTouch(root)
                pcall(flingNearbyParts, root, now)

                if FlingSettings.Mover then
                        if FlingSettings.Mover.Parent ~= root or not touching
                                or now - FlingSettings.BurstStartedAt >= FLING_BURST_CAP then
                                destroyFlingMover()
                                FlingSettings.BurstStartedAt = 0
                                FlingSettings.CooldownUntil = now + FLING_COOLDOWN
                        end
                elseif touching and now >= FlingSettings.CooldownUntil then
                        createFlingMover(root)
                        FlingSettings.BurstStartedAt = now
                end
        end
        )
end

local function setFlingEnabled(value)
        if value then
                startFling()
        else
                stopFling()
        end
end

-- Anti Fling: two layers. The structural one is what working
-- scripts ship: a fling is a physics contact, and a contact needs
-- two collidable sides, so every other player's character parts
-- get CanCollide stripped locally at 20 Hz - a local write that
-- does not replicate, so they still collide normally with the
-- world and each other, but their spin can never resolve a contact
-- against us on our client, and only owners resolve contacts on
-- their own assembly. Nothing to resolve, nothing to fling us.
-- The watchdog layer stays underneath for everything that is not a
-- player contact - disaster physics, NaN exploits, loose debris:
-- we always own our own character, so any fling aimed at us ends
-- up as a sudden huge jump in root velocity or spin between two
-- frames, and legit motion (walking, falling, our Fly) never jumps
-- like that. Snap the root back to the last safe pose; because we
-- own the assembly the correction replicates and nobody sees us
-- move. The spin check is skipped while our own Fling is running,
-- since our spin mover would trip it - enemy spin flings still
-- shove us linearly, and that half of the watchdog keeps working.
local ANTI_FLING_SPEED_JUMP = 300
local ANTI_FLING_SPIN = 250
local ANTI_FLING_SWEEP = 3

local function disableAntiFling()
        FlingSettings.AntiFling = false
        disconnectAntiFlingConnections()

        for part, originalCanCollide in pairs(FlingSettings.StripStates) do
                if part and part.Parent then
                        pcall(function()
                                part.CanCollide = originalCanCollide
                        end)
                end
        end

        table.clear(FlingSettings.StripStates)
        table.clear(FlingSettings.StripCaches)

        FlingSettings.SafeRoot = nil
        FlingSettings.SafeCFrame = nil
        FlingSettings.SafeVelocity = nil
end

local function enableAntiFling()
        disableAntiFling()
        FlingSettings.AntiFling = true

        table.insert(FlingSettings.AntiFlingConnections, RunService.Heartbeat:Connect(function()
                if not FlingSettings.AntiFling then
                        return
                end

                local character = LocalPlayer.Character
                local root = getRoot(character)

                if not root or not root.Parent then
                        return
                end

                local velocity = root.AssemblyLinearVelocity
                local spin = root.AssemblyAngularVelocity.Magnitude
                local nan = velocity.X ~= velocity.X
                        or velocity.Y ~= velocity.Y
                        or velocity.Z ~= velocity.Z

                if root ~= FlingSettings.SafeRoot then
                        -- fresh or respawned character: re-baseline
                        FlingSettings.SafeRoot = root
                        FlingSettings.SafeCFrame = root.CFrame
                        FlingSettings.SafeVelocity = velocity
                        return
                end

                local humanoid = character:FindFirstChildOfClass("Humanoid")
                local seated = humanoid ~= nil and humanoid.SeatPart ~= nil

                if not seated
                        and (nan
                                or (velocity - FlingSettings.SafeVelocity).Magnitude > ANTI_FLING_SPEED_JUMP
                                or (not FlingSettings.Enabled
                                        and (spin > ANTI_FLING_SPIN or spin ~= spin))) then
                        root.CFrame = FlingSettings.SafeCFrame
                        root.AssemblyLinearVelocity = FlingSettings.SafeVelocity
                        root.AssemblyAngularVelocity = Vector3.zero

                        if humanoid then
                                pcall(function()
                                        humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
                                end)
                        end
                else
                        FlingSettings.SafeCFrame = root.CFrame
                        FlingSettings.SafeVelocity = velocity
                end
        end))

        -- Structural shield: strip collisions off every other
        -- player's character locally. 20 Hz is plenty - the server
        -- does not re-enable them every frame. Caches are weak and
        -- per character, a DescendantAdded hook catches parts that
        -- stream in later (accessories), and the strip only ever
        -- remembers parts that were collidable when found, so
        -- disable restores exactly what was taken.
        local sweep = 0

        table.insert(FlingSettings.AntiFlingConnections, RunService.Stepped:Connect(function()
                if not FlingSettings.AntiFling then
                        return
                end

                sweep += 1

                if sweep % ANTI_FLING_SWEEP ~= 0 then
                        return
                end

                for _, player in ipairs(Players:GetPlayers()) do
                        if player ~= LocalPlayer then
                                local character = player.Character

                                if character and character.Parent then
                                        local cache = FlingSettings.StripCaches[character]

                                        if not cache then
                                                cache = { parts = {} }

                                                for _, part in ipairs(character:GetDescendants()) do
                                                        if part:IsA("BasePart") then
                                                                table.insert(cache.parts, part)
                                                        end
                                                end

                                                local connection = character.DescendantAdded:Connect(
                                                        function(descendant)
                                                                if descendant:IsA("BasePart") then
                                                                        table.insert(cache.parts, descendant)
                                                                end
                                                        end
                                                )

                                                table.insert(FlingSettings.AntiFlingConnections, connection)
                                                FlingSettings.StripCaches[character] = cache
                                        end

                                        for index = #cache.parts, 1, -1 do
                                                local part = cache.parts[index]

                                                if not part or not part.Parent then
                                                        table.remove(cache.parts, index)
                                                elseif part.CanCollide then
                                                        if FlingSettings.StripStates[part] == nil then
                                                                FlingSettings.StripStates[part] = true
                                                        end

                                                        pcall(function()
                                                                part.CanCollide = false
                                                        end)
                                                end
                                        end
                                end
                        end
                end
        end))
end

local function setAntiFlingEnabled(value)
        if value then
                enableAntiFling()
        else
                disableAntiFling()
        end
end

local function makeStatusUpdater(feature, state, fallback)
        return function(text)
                local message = tostring(text or fallback)
                if state.LastStatus == message then return end
                state.LastStatus = message
                if type(feature.OnStatusChanged) == "function" then
                        pcall(feature.OnStatusChanged, message)
                end
        end
end

local Environment = {
        records = setmetatable({}, {__mode = "k"}),
        sleepUsers = {},
        sleepOriginal = nil
}

function Environment.read(object, key, hidden)
        if hidden and type(gethiddenproperty) == "function" then
                local ok, value = pcall(gethiddenproperty, object, key)
                if ok then return true, value end
        end
        return pcall(function() return object[key] end)
end

function Environment.write(object, key, value, hidden)
        if hidden and type(sethiddenproperty) == "function" then
                local ok = pcall(sethiddenproperty, object, key, value)
                if ok then return true end
        end
        return pcall(function() object[key] = value end)
end

function Environment.remember(owner, object, key, value, hidden)
        local fields = Environment.records[object]
        if not fields then
                fields = {}
                Environment.records[object] = fields
        end
        local record = fields[key]
        if not record then
                local ok, original = Environment.read(object, key, hidden)
                if not ok then return false end
                record = {original = original, hidden = hidden, users = {}}
                fields[key] = record
        end
        if not Environment.write(object, key, value, hidden) then
                if not next(record.users) then fields[key] = nil end
                return false
        end
        record.users[owner] = {value = value}
        return true
end

function Environment.keepAwake(owner)
        if not next(Environment.sleepUsers) then
                local ok, value = pcall(function() return settings().Physics.AllowSleep end)
                if not ok then return end
                Environment.sleepOriginal = value
        end
        local ok = pcall(function() settings().Physics.AllowSleep = false end)
        if ok then Environment.sleepUsers[owner] = true end
end

function Environment.release(owner)
        for object, fields in pairs(Environment.records) do
                for key, record in pairs(fields) do
                        if record.users[owner] then
                                record.users[owner] = nil
                                local _, remaining = next(record.users)
                                if remaining then
                                        Environment.write(object, key, remaining.value, record.hidden)
                                else
                                        Environment.write(object, key, record.original, record.hidden)
                                        fields[key] = nil
                                end
                        end
                end
                if not next(fields) then Environment.records[object] = nil end
        end
        if Environment.sleepUsers[owner] then
                Environment.sleepUsers[owner] = nil
                if not next(Environment.sleepUsers) then
                        pcall(function() settings().Physics.AllowSleep = Environment.sleepOriginal end)
                        Environment.sleepOriginal = nil
                end
        end
end

function Environment.boostActive()
        local ok, radius = Environment.read(LocalPlayer, "SimulationRadius", true)
        if ok and type(radius) == "number" and radius >= 1e6 then return true end
        local readable, maximum = Environment.read(LocalPlayer, "MaximumSimulationRadius", false)
        return readable and type(maximum) == "number" and maximum >= 1e6
end

local PhysicsRig = {
        partStates = setmetatable({}, {__mode = "k"})
}

function PhysicsRig.assemblyParts(root)
        local parts = {root}
        local seen = {[root] = true}
        pcall(function()
                for _, part in ipairs(root:GetConnectedParts(true)) do
                        if part:IsA("BasePart") and part.Parent and not seen[part] then
                                seen[part] = true
                                table.insert(parts, part)
                        end
                end
        end)
        return parts
end

function PhysicsRig.captureParts(record, root, physicalProperties)
        local characters = {}
        for _, player in ipairs(Players:GetPlayers()) do
                if player.Character then
                        table.insert(characters, player.Character)
                end
        end

        record.lightened = physicalProperties ~= nil
        for _, part in ipairs(PhysicsRig.assemblyParts(root)) do
                if not part.Parent then continue end
                local inCharacter = false
                for _, character in ipairs(characters) do
                        if part:IsDescendantOf(character) then
                                inCharacter = true
                                break
                        end
                end
                if inCharacter then continue end

                local saved = PhysicsRig.partStates[part]
                if not saved then
                        saved = {canCollide = part.CanCollide, refs = 0, physicsRefs = 0}
                        PhysicsRig.partStates[part] = saved
                end

                if record.lightened and saved.physicsRefs == 0 then
                        saved.physics = part.CustomPhysicalProperties
                end
                saved.refs += 1
                if record.lightened then saved.physicsRefs += 1 end
                table.insert(record.parts, part)

                if saved.refs == 1 then part.CanCollide = false end
                if record.lightened and saved.physicsRefs == 1 then
                        part.CustomPhysicalProperties = physicalProperties
                end
        end
end

function PhysicsRig.restoreParts(record)
        for _, part in ipairs(record.parts) do
                local saved = PhysicsRig.partStates[part]
                if not saved then continue end
                saved.refs -= 1
                if record.lightened then
                        saved.physicsRefs -= 1
                        if saved.physicsRefs == 0 then
                                pcall(function() part.CustomPhysicalProperties = saved.physics end)
                                saved.physics = nil
                        end
                end
                if saved.refs <= 0 then
                        PhysicsRig.partStates[part] = nil
                        pcall(function() part.CanCollide = saved.canCollide end)
                end
        end
        table.clear(record.parts)
end

function PhysicsRig.destroy(rig)
        if not rig then return end
        for _, key in ipairs({"align", "orient", "attachment", "targetAttachment", "target"}) do
                local object = rig[key]
                rig[key] = nil
                if object then
                        pcall(function() object:Destroy() end)
                end
        end
end

function PhysicsRig.create(rig, root, options)
        local targetAttachment
        if options.folder then
                local target = Instance.new("Part")
                rig.target = target
                target.Name = options.targetName
                target.Size = Vector3.new(0.2, 0.2, 0.2)
                target.Transparency = 1
                target.Anchored = true
                target.CanCollide = false
                target.CanTouch = false
                target.CanQuery = false
                target.CastShadow = false
                target.CFrame = root.CFrame
                target.Parent = options.folder

                targetAttachment = Instance.new("Attachment")
                rig.targetAttachment = targetAttachment
                targetAttachment.Parent = target
        end

        local attachment = Instance.new("Attachment")
        rig.attachment = attachment
        if options.attachmentName then attachment.Name = options.attachmentName end
        attachment.Parent = root

        local align = Instance.new("AlignPosition")
        rig.align = align
        if options.positionName then align.Name = options.positionName end
        align.Mode = if targetAttachment then Enum.PositionAlignmentMode.TwoAttachment
                else Enum.PositionAlignmentMode.OneAttachment
        align.Attachment0 = attachment
        if targetAttachment then align.Attachment1 = targetAttachment
        else align.Position = root.Position end
        align.MaxForce = math.huge
        align.MaxVelocity = options.maxVelocity
        align.Responsiveness = options.positionResponsiveness
        align.ApplyAtCenterOfMass = true
        align.RigidityEnabled = false
        align.Parent = root

        local orient = Instance.new("AlignOrientation")
        rig.orient = orient
        if options.orientationName then orient.Name = options.orientationName end
        orient.Mode = if targetAttachment then Enum.OrientationAlignmentMode.TwoAttachment
                else Enum.OrientationAlignmentMode.OneAttachment
        orient.Attachment0 = attachment
        if targetAttachment then orient.Attachment1 = targetAttachment
        else orient.CFrame = options.holdCFrame end
        orient.MaxTorque = math.huge
        if options.maxAngularVelocity then orient.MaxAngularVelocity = options.maxAngularVelocity end
        orient.Responsiveness = options.orientationResponsiveness
        orient.RigidityEnabled = false
        orient.Parent = root
end

function PhysicsRig.valid(rig, root)
        if not rig or not rig.align or rig.align.Parent ~= root
                or not rig.orient or rig.orient.Parent ~= root
                or not rig.attachment or rig.attachment.Parent ~= root
                or rig.align.Attachment0 ~= rig.attachment
                or rig.orient.Attachment0 ~= rig.attachment then
                return false
        end
        if rig.target then
                return rig.target.Parent ~= nil and rig.targetAttachment ~= nil
                        and rig.targetAttachment.Parent == rig.target
                        and rig.align.Attachment1 == rig.targetAttachment
                        and rig.orient.Attachment1 == rig.targetAttachment
        end
        return true
end

do
        -- Object Hover: direct position and orientation constraints.

        local updateHoldStatus = makeStatusUpdater(ObjectHold, ObjectHoldSettings, "Object Hover off")

        local function hasHoldBlockedAncestor(instance)
                local current = instance

                while current and current ~= Workspace do
                        if current:IsA("Tool") then
                                return true
                        end

                        if current:IsA("Model")
                                and current:FindFirstChildOfClass("Humanoid") then
                                return true
                        end

                        current = current.Parent
                end

                return false
        end

        local function isHoldableRoot(root)
                if not root
                        or not root:IsA("BasePart")
                        or not root.Parent
                        or root.Anchored
                        or root:IsA("Seat")
                        or root:IsA("VehicleSeat")
                        or root.AssemblyRootPart ~= root then
                        return false
                end

                if LocalPlayer.Character
                        and root:IsDescendantOf(LocalPlayer.Character) then
                        return false
                end

                if VehicleSettings.CurrentModel
                        and VehicleSettings.CurrentModel.Parent
                        and root:IsDescendantOf(VehicleSettings.CurrentModel) then
                        return false
                end

                if hasHoldBlockedAncestor(root) then
                        return false
                end

                if (ObjectPull.IsClaimed and ObjectPull.IsClaimed(root))
                        or (Shaker.IsClaimed and Shaker.IsClaimed(root))
                        or (RingParts.IsClaimed and RingParts.IsClaimed(root)) then
                        return false
                end

                return true
        end

        -- Cap well under the engine's 31-live-Highlight rendering
        -- limit (hold glow + picker glow together): going over it
        -- makes highlights drop out and churns render cost.
        local MAX_GLOW_PARTS = 8

        local function clearGlowList(list)
                for index = #list, 1, -1 do
                        local highlight = list[index]
                        list[index] = nil

                        if highlight then
                                pcall(function()
                                        highlight:Destroy()
                                end)
                        end
                end
        end

        local function syncGlow(parts, list, name, fillColor, outlineColor, fillTransparency, depthMode)
                local count = math.min(#parts, MAX_GLOW_PARTS)

                for index = #list, count + 1, -1 do
                        local highlight = list[index]
                        list[index] = nil
                        pcall(function() highlight:Destroy() end)
                end

                for index = 1, count do
                        local highlight = list[index]
                        if not highlight or highlight.Parent ~= Workspace then
                                if highlight then
                                        pcall(function() highlight:Destroy() end)
                                end
                                highlight = Instance.new("Highlight")
                                list[index] = highlight
                                highlight.Name = name
                                highlight.DepthMode = depthMode
                                highlight.FillColor = fillColor
                                highlight.FillTransparency = fillTransparency
                                highlight.OutlineColor = outlineColor
                                highlight.OutlineTransparency = 0.05
                                highlight.Adornee = parts[index]
                                highlight.Parent = Workspace
                        elseif highlight.Adornee ~= parts[index] then
                                highlight.Adornee = parts[index]
                        end
                end
        end

        local function refreshHoldGlow(root)
                local parts = PhysicsRig.assemblyParts(root)
                ObjectHoldSettings.HeldParts = parts

                -- Project each oriented part's half-extents onto the vertical axis.
                local rootY = root.Position.Y
                local lowest = 0
                for index = 1, math.min(#parts, 2000) do
                        local part = parts[index]
                        local frame, size = part.CFrame, part.Size
                        local halfHeight = (
                                math.abs(frame.RightVector.Y) * size.X
                                + math.abs(frame.UpVector.Y) * size.Y
                                + math.abs(frame.LookVector.Y) * size.Z
                        ) * 0.5
                        local offset = frame.Position.Y - rootY - halfHeight
                        if offset == offset and offset < lowest then
                                lowest = offset
                        end
                end

                ObjectHoldSettings.HoldBottomOffset = lowest
                syncGlow(
                        parts,
                        ObjectHoldSettings.HoldHighlights,
                        "__PlayerToolsHoldGlow",
                        Color3.fromRGB(64, 170, 255),
                        Color3.fromRGB(140, 210, 255),
                        0.78,
                        Enum.HighlightDepthMode.Occluded
                )
        end

        local function castForHoldTarget(includeHeld,fromButton)
                local camera = Workspace.CurrentCamera

                if not camera then
                        return nil
                end

                local mouseLocation = UserInputService:GetMouseLocation()
                local unitRay = fromButton and camera:ViewportPointToRay(camera.ViewportSize.X / 2,camera.ViewportSize.Y / 2) or camera:ScreenPointToRay(
                        mouseLocation.X,
                        mouseLocation.Y
                )
                local filter = {}

                if LocalPlayer.Character then
                        table.insert(filter, LocalPlayer.Character)
                end

                local held = ObjectHoldSettings.Root

                if held and held.Parent and not includeHeld then
                        table.insert(filter, held)

                        -- Cached at grab time and refreshed on the
                        -- slow glow tick: walking GetConnectedParts on
                        -- a big held assembly every frame was a real
                        -- framerate killer.
                        local heldParts = ObjectHoldSettings.HeldParts

                        if heldParts then
                                for _, connected in ipairs(heldParts) do
                                        if connected ~= held
                                                and connected.Parent then
                                                table.insert(filter, connected)
                                        end
                                end
                        end
                end

                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = filter
                params.IgnoreWater = false

                local direction = unitRay.Direction * 10000

                -- Cast through anything that can never be picked: a
                -- player standing on the liftable object eats the first
                -- hit, so each dead end joins the filter and the ray
                -- continues behind it.
                for _ = 1, 6 do
                        local result = Workspace:Raycast(
                                unitRay.Origin,
                                direction,
                                params
                        )
                        local part = result and result.Instance

                        if not part or not part:IsA("BasePart") then
                                return nil
                        end

                        local root = part.AssemblyRootPart

                        if root == ObjectHoldSettings.Root then
                                return includeHeld and root or nil
                        end

                        if isHoldableRoot(root) then
                                return root
                        end

                        pcall(function()
                                table.insert(filter, root or part)

                                if root and root.Parent then
                                        for _, connected in ipairs(root:GetConnectedParts(true)) do
                                                if connected.Parent then
                                                        table.insert(filter, connected)
                                                end
                                        end
                                end
                        end)

                        params.FilterDescendantsInstances = filter
                end

                return nil
        end

        local function computeLevelHoldCFrame(root)
                local look = root.CFrame.LookVector
                local horizontal = Vector3.new(look.X, 0, look.Z)

                if horizontal.Magnitude < 0.05 then
                        return CFrame.lookAt(Vector3.zero, Vector3.new(0, 0, -1))
                end

                return CFrame.lookAt(Vector3.zero, horizontal.Unit)
        end

        local function buildHoldRig(root, holdCFrame)
                local rig = {}
                local ok, err = pcall(PhysicsRig.create, rig, root, {
                        attachmentName = "__PlayerToolsHoldAttachment",
                        positionName = "__PlayerToolsHoldPosition",
                        orientationName = "__PlayerToolsHoldOrientation",
                        maxVelocity = 200,
                        positionResponsiveness = math.clamp(tonumber(ObjectHoldSettings.Responsiveness) or 35, 5, 100),
                        orientationResponsiveness = 25,
                        holdCFrame = holdCFrame
                })
                if not ok then
                        PhysicsRig.destroy(rig)
                        return nil, err
                end
                return rig
        end

        local function destroyHoldRig()
                local rig = ObjectHoldSettings.Rig
                ObjectHoldSettings.Rig = nil
                PhysicsRig.destroy(rig)
        end

        local function releaseObject(message)
                destroyHoldRig()
                Environment.release(ObjectHold)

                ObjectHoldSettings.Root = nil
                ObjectHoldSettings.HoldCharacter = nil
                ObjectHoldSettings.FollowVelocity = nil
                ObjectHoldSettings.LastHeadPosition = nil
                ObjectHoldSettings.ErrorCount = 0
                ObjectHoldSettings.NextGlowRefresh = 0
                ObjectHoldSettings.HoldBrokenSince = nil
                ObjectHoldSettings.NextClaimAt = 0
                ObjectHoldSettings.NextWakeNudge = 0
                ObjectHoldSettings.WakeToggle = false
                ObjectHoldSettings.ArrivingShown = false
                ObjectHoldSettings.HeldParts = nil
                ObjectHoldSettings.HoldBottomOffset = nil

                clearGlowList(ObjectHoldSettings.HoldHighlights)
                updateHoldStatus(message or "Released - click an object")
        end

        -- Best-effort ownership claim. Claiming every physics step
        -- (the previous attempt) started a war with the server's
        -- auto-assignment: whenever a rider stood on the object,
        -- simulation ping-ponged between machines every step and the
        -- whole thing stuttered. The calm contract instead: claim
        -- once on grab, and afterwards only when the convergence
        -- watchdog in updateObjectHold sees the hold actually break.
        local function claimHoldOwnership(root)
                pcall(function()
                        root:SetNetworkOwner(LocalPlayer)
                end)

                Environment.remember(ObjectHold, LocalPlayer, "SimulationRadius", math.huge, true)
        end

        local function grabObject(root)
                local character = LocalPlayer.Character
                local head = character and character:FindFirstChild("Head")
                if not head or not head:IsA("BasePart") or not isHoldableRoot(root) then
                        return false
                end
                if ObjectHoldSettings.Root == root and ObjectHoldSettings.Rig then
                        return true
                end

                local rig, err = buildHoldRig(root, computeLevelHoldCFrame(root))
                if not rig then
                        updateHoldStatus("Could not grab: " .. tostring(err):sub(1, 80))
                        return false
                end

                releaseObject()
                ObjectHoldSettings.Root = root
                ObjectHoldSettings.HoldCharacter = character
                ObjectHoldSettings.LastHeadPosition = head.Position
                ObjectHoldSettings.Rig = rig

                -- Ownership assist: auto-assignment already favors
                -- this client because the slot floats right above
                -- the head; claim directly where the environment
                -- allows it so far-away grabs engage replication
                -- immediately too.
                claimHoldOwnership(root)

                local ok = pcall(refreshHoldGlow, root)
                if not ok then
                        releaseObject("Could not initialize hold")
                        return false
                end
                ObjectHoldSettings.NextGlowRefresh = os.clock() + 1.25
                updateHoldStatus("Holding: " .. tostring(root.Name):sub(1, 32))
                return true
        end

        local function finiteNumber(value)
                return type(value) == "number" and value == value and math.abs(value) < math.huge
        end

        local function finiteVector(value)
                return typeof(value) == "Vector3"
                        and finiteNumber(value.X) and finiteNumber(value.Y) and finiteNumber(value.Z)
        end

        local function updateFollowVelocity(position, deltaTime)
                local previous = ObjectHoldSettings.LastHeadPosition
                ObjectHoldSettings.LastHeadPosition = position
                if not finiteVector(previous) or not finiteVector(position)
                        or not finiteNumber(deltaTime) or deltaTime <= 0 or deltaTime >= 0.5 then
                        ObjectHoldSettings.FollowVelocity = nil
                        return Vector3.zero
                end

                local delta = position - previous
                if delta.Magnitude >= 100 then
                        ObjectHoldSettings.FollowVelocity = nil
                        return Vector3.zero
                end

                local measured = delta / deltaTime
                if not finiteVector(measured) then
                        ObjectHoldSettings.FollowVelocity = nil
                        return Vector3.zero
                end

                local prior = ObjectHoldSettings.FollowVelocity
                -- Match the previous 0.35 smoothing at 60 FPS.
                local alpha = 1 - math.exp(-25.8469749655 * deltaTime)
                local velocity = if finiteVector(prior) then prior:Lerp(measured, alpha) else measured
                ObjectHoldSettings.FollowVelocity = velocity
                return velocity
        end

        local function computeHoldGoal(root, head, responsiveness, velocity)
                local lead = velocity * math.clamp(2 / responsiveness, 0.02, 0.12)
                if lead.Magnitude > 15 then
                        lead = lead.Unit * 15
                end

                local bottomOffset = ObjectHoldSettings.HoldBottomOffset
                if not finiteNumber(bottomOffset) then
                        bottomOffset = -root.Size.Y / 2
                end

                local slotOffset = if MovementSettings.Noclip then 0
                        else math.clamp(head.Size.Y / 2 + 1 - math.clamp(bottomOffset, -40, 5), 1, 45)
                return head.Position + Vector3.new(0, slotOffset, 0) + lead
        end

        local function updateObjectHold(stepTime)
                if not running or not ObjectHoldSettings.Enabled then
                        return
                end

                local root = ObjectHoldSettings.Root

                if not root then
                        updateHoldStatus("Enabled - click an object")
                        return
                end

                if not isHoldableRoot(root) then
                        releaseObject("Object lost")
                        return
                end

                local character = LocalPlayer.Character
                local head = character and character:FindFirstChild("Head")

                if character ~= ObjectHoldSettings.HoldCharacter
                        or not head or not head.Parent or not head:IsA("BasePart") then
                        releaseObject("Character changed - object dropped")
                        return
                end

                local rig = ObjectHoldSettings.Rig

                if not PhysicsRig.valid(rig, root) then
                        releaseObject("Hold rig lost")
                        return
                end

                local velocity = updateFollowVelocity(head.Position, stepTime)
                local responsiveness = rig.align.Responsiveness
                if not finiteNumber(responsiveness) or responsiveness <= 0 then
                        releaseObject("Invalid hold responsiveness")
                        return
                end

                local goal = computeHoldGoal(root, head, responsiveness, velocity)
                if not finiteVector(goal) then
                        return
                end

                -- The single per-frame order: move the goal the
                -- constraint chases. Force, solver, replication - the
                -- engine does the rest.
                local ok = pcall(function()
                        rig.align.Position = goal
                end)

                if not ok then
                        ObjectHoldSettings.ErrorCount += 1

                        if ObjectHoldSettings.ErrorCount >= 30 then
                                releaseObject("Object unwritable - dropped")
                        end

                        return
                end

                ObjectHoldSettings.ErrorCount = 0

                local now = os.clock()
                local distance = (root.Position - goal).Magnitude

                -- Live speed cap, retuned every frame: fast enough
                -- to sit level at full fly speed and to reel in a
                -- far grab, bounded enough that a hard displacement
                -- (a rider landing on the object) glides back to the
                -- slot instead of rocketing through it.
                local followSpeed = velocity.Magnitude
                local wantedCap = math.clamp(
                        math.max(
                                followSpeed * 2.5 + 60,
                                (distance == distance and distance or 0) * 3
                        ),
                        80,
                        500
                )

                if math.abs(
                        (tonumber(rig.align.MaxVelocity) or 0)
                                - wantedCap
                ) >= 2 then
                        pcall(function()
                                rig.align.MaxVelocity = wantedCap
                        end)
                end

                -- Convergence watchdog: a hold only "breaks" when the
                -- object sits far off its slot - which is exactly
                -- what losing the ownership fight to a rider or the
                -- server looks like. While broken, re-claim at a
                -- calm 0.4s cadence until the servo wins control
                -- back. While healthy, zero ownership traffic at
                -- all - no war, no stutter.
                if distance == distance and distance > 10 then
                        if not ObjectHoldSettings.HoldBrokenSince then
                                ObjectHoldSettings.HoldBrokenSince = now
                        end

                        if now - ObjectHoldSettings.HoldBrokenSince > 0.6
                                and now >= (ObjectHoldSettings.NextClaimAt or 0) then
                                ObjectHoldSettings.NextClaimAt = now + 0.4
                                claimHoldOwnership(root)
                        end
                else
                        ObjectHoldSettings.HoldBrokenSince = nil
                end

                -- Anti-sleep, minimal edition: an assembly hovering
                -- in perfect equilibrium can be put to sleep by the
                -- engine, freezing replication for everyone else.
                -- Only a real physics touch keeps an assembly
                -- simulated, so nudge with a negligible alternating
                -- velocity - but only while the object is actually
                -- near-still, so flying in and carrying riders are
                -- never touched.
                if now >= (ObjectHoldSettings.NextWakeNudge or 0) then
                        ObjectHoldSettings.NextWakeNudge = now + 0.4
                        ObjectHoldSettings.WakeToggle =
                                not ObjectHoldSettings.WakeToggle

                        local currentVelocity = root.AssemblyLinearVelocity

                        if currentVelocity.Magnitude < 0.05 then
                                local nudge = ObjectHoldSettings.WakeToggle
                                        and Vector3.new(0, 0.01, 0)
                                        or Vector3.new(0, -0.01, 0)

                                pcall(function()
                                        root.AssemblyLinearVelocity =
                                                currentVelocity + nudge
                                end)
                        end
                end

                if now >= (ObjectHoldSettings.NextGlowRefresh or 0) then
                        ObjectHoldSettings.NextGlowRefresh = now + 1.25
                        refreshHoldGlow(root)
                end

                if distance == distance then
                        local arriving = ObjectHoldSettings.ArrivingShown

                        if arriving then
                                if distance < 5 then
                                        arriving = false
                                end
                        elseif distance > 10 then
                                arriving = true
                        end

                        ObjectHoldSettings.ArrivingShown = arriving
                end

                if ObjectHoldSettings.ArrivingShown then
                        updateHoldStatus(
                                "Holding: "
                                        .. tostring(root.Name):sub(1, 32)
                                        .. " (arriving)"
                        )
                else
                        updateHoldStatus(
                                "Holding: " .. tostring(root.Name):sub(1, 32)
                        )
                end
        end

        local function updateHoldPicker()
                if not running or not ObjectHoldSettings.Enabled then
                        return
                end

                local character = LocalPlayer.Character
                if not character or not character:FindFirstChild("Head") then
                        if ObjectHoldSettings.PickerRoot then
                                clearGlowList(ObjectHoldSettings.PickerHighlights)
                                ObjectHoldSettings.PickerRoot = nil
                        end
                        ObjectHoldSettings.HoveredRoot = nil
                        return
                end

                local root = castForHoldTarget(false)
                ObjectHoldSettings.HoveredRoot = root

                if root then
                        if ObjectHoldSettings.PickerRoot ~= root then
                                ObjectHoldSettings.PickerRoot = root
                                syncGlow(
                                        PhysicsRig.assemblyParts(root),
                                        ObjectHoldSettings.PickerHighlights,
                                        "__PlayerToolsHoldPick",
                                        Color3.fromRGB(64, 205, 98),
                                        Color3.fromRGB(120, 255, 160),
                                        0.72,
                                        Enum.HighlightDepthMode.AlwaysOnTop
                                )
                        end
                else
                        ObjectHoldSettings.PickerRoot = nil
                        clearGlowList(ObjectHoldSettings.PickerHighlights)
                end
        end

        local function isPointerOverInterface()
                local position = UserInputService:GetMouseLocation()
                local ok, objects = pcall(function()
                        return UserInputService:GetGuiObjectsAtPosition(
                                position.X,
                                position.Y
                        )
                end)

                if ok and objects and Window and Window.Gui then
                        for _, object in ipairs(objects) do
                                if object:IsDescendantOf(Window.Gui)
                                        or (Reborn._toastGui
                                                and object:IsDescendantOf(Reborn._toastGui)) then
                                        return true
                                end
                        end
                end

                return false
        end

        local function onHoldInput(input, gameProcessedEvent)
                if gameProcessedEvent
                        or not running
                        or not ObjectHoldSettings.Enabled
                        or UserInputService:GetFocusedTextBox() then
                        return
                end

                if input.UserInputType ~= Enum.UserInputType.MouseButton1
                        and input.UserInputType ~= Enum.UserInputType.Touch then
                        return
                end

                if isPointerOverInterface() then
                        return
                end

                local held = ObjectHoldSettings.Root

                if held and held.Parent then
                        -- Clicking the held object itself drops it; the
                        -- cast must include the held assembly to see it.
                        local clicked = castForHoldTarget(true)

                        if clicked == held then
                                ObjectHoldSettings.ClickConsumedAt = os.clock()
                                releaseObject("Dropped - click an object")
                                return
                        end
                end

                local root = castForHoldTarget(false)

                if root
                        and root ~= ObjectHoldSettings.Root
                        and isHoldableRoot(root) then
                        ObjectHoldSettings.ClickConsumedAt = os.clock()
                        grabObject(root)
                end
        end

        local function stopObjectHold()
                disconnect(ObjectHoldSettings.PickerConnection)
                ObjectHoldSettings.PickerConnection = nil
                disconnect(ObjectHoldSettings.InputConnection)
                ObjectHoldSettings.InputConnection = nil
                disconnect(ObjectHoldSettings.HeartbeatConnection)
                ObjectHoldSettings.HeartbeatConnection = nil

                releaseObject("Object Hover off")
                clearGlowList(ObjectHoldSettings.PickerHighlights)

                ObjectHoldSettings.HoveredRoot = nil
                ObjectHoldSettings.PickerRoot = nil
                ObjectHoldSettings.ErrorCount = 0
                ObjectHoldSettings.FollowVelocity = nil
                ObjectHoldSettings.LastHeadPosition = nil
                ObjectHoldSettings.HoldBrokenSince = nil
                ObjectHoldSettings.NextClaimAt = 0
                ObjectHoldSettings.NextWakeNudge = 0
                ObjectHoldSettings.WakeToggle = false
                ObjectHoldSettings.NextPickerRun = 0
        end

        ObjectHold.resetCharacter = function()
                releaseObject("Character unavailable")
                clearGlowList(ObjectHoldSettings.PickerHighlights)
                ObjectHoldSettings.HoveredRoot = nil
                ObjectHoldSettings.PickerRoot = nil
                ObjectHoldSettings.ClickConsumedAt = 0
                ObjectHoldSettings.NextPickerRun = 0
        end

        ObjectHold.grab = function()
                if not ObjectHoldSettings.Enabled or UserInputService:GetFocusedTextBox() then return end
                local target = castForHoldTarget(false,true)
                if target and isHoldableRoot(target) then grabObject(target) end
        end

        ObjectHold.release = function()
                if not ObjectHoldSettings.Enabled then
                        return
                end

                releaseObject("Released - click an object")
        end

        ObjectHold.setEnabled = function(value)
                local enabled = value and true or false

                if enabled and not running then
                        return
                end

                if enabled and ObjectHoldSettings.Enabled
                        and ObjectHoldSettings.PickerConnection and ObjectHoldSettings.PickerConnection.Connected
                        and ObjectHoldSettings.InputConnection and ObjectHoldSettings.InputConnection.Connected
                        and ObjectHoldSettings.HeartbeatConnection and ObjectHoldSettings.HeartbeatConnection.Connected then
                        return
                end

                ObjectHoldSettings.Enabled = false
                stopObjectHold()
                ObjectHoldSettings.Enabled = enabled

                if not enabled then
                        if type(ObjectHold.OnEnabledChanged) == "function" then
                                pcall(ObjectHold.OnEnabledChanged, false)
                        end
                        return
                end

                local started, err = pcall(function()
                        updateHoldStatus("Enabled - click an object")

                        ObjectHoldSettings.PickerConnection = RunService.RenderStepped:Connect(
                                function()
                                        -- 20 Hz is plenty for a hover glow;
                                        -- six raycasts every single frame was
                                        -- real per-frame cost.
                                        if os.clock()
                                                < (ObjectHoldSettings.NextPickerRun or 0) then
                                                return
                                        end

                                        ObjectHoldSettings.NextPickerRun = os.clock() + 0.05

                                        local ok, err = pcall(updateHoldPicker)

                                        if not ok then
                                                updateHoldStatus(
                                                        "Picker error: "
                                                                .. tostring(err):sub(1, 80)
                                                )
                                        end
                                end
                        )

                        ObjectHoldSettings.InputConnection = UserInputService.InputBegan:Connect(
                                function(input, gameProcessedEvent)
                                        local ok, err = pcall(
                                                onHoldInput,
                                                input,
                                                gameProcessedEvent
                                        )

                                        if not ok then
                                                updateHoldStatus(
                                                        "Input error: "
                                                                .. tostring(err):sub(1, 80)
                                                )
                                        end
                                end
                        )

                        ObjectHoldSettings.HeartbeatConnection = RunService.Heartbeat:Connect(
                                function(deltaTime)
                                        local ok, err = pcall(updateObjectHold, deltaTime)

                                        if not ok then
                                                updateHoldStatus(
                                                        "Engine error: "
                                                                .. tostring(err):sub(1, 80)
                                                )
                                        end
                                end
                        )
                end)
                if not started then
                        ObjectHoldSettings.Enabled = false
                        stopObjectHold()
                        updateHoldStatus("Initialization failed: " .. tostring(err):sub(1, 80))
                end
                if type(ObjectHold.OnEnabledChanged) == "function" then
                        pcall(ObjectHold.OnEnabledChanged, ObjectHoldSettings.Enabled)
                end
        end
end

-- Object Pull: bounded assembly discovery and target tracking.
do
        local ENV_INTERVAL = 0.5
        local SCAN_RADIUS = 1000
        local PASS_INTERVAL = 1.5
        local WALK_INSTANCES = 2000
        local WALK_SECONDS = 0.002
        local POKE_INTERVAL = 3
        local ALIGN_RESPONSIVENESS = 200
        local ALIGN_MAX_VELOCITY = 800
        local ANTI_SLEEP = Vector3.new(0.5, 0.5, 0.5)
        local MAX_DIMENSION = 120
        local DEFAULT_KEEP = 7
        local MIN_KEEP = 3
        local MAX_KEEP = 50
        local SIM_RADIUS = 9e9
        local LIGHT_PHYSICS = PhysicalProperties.new(0.001, 0, 0, 0, 0)

        local EXCLUDED_NAMES = {
                Terrain = true,
                Baseplate = true,
                HumanoidRootPart = true,
                Handle = true,
                ["__PlayerToolsPlatform"] = true,
                ["__ObjectShakerTarget"] = true
        }

        local claimedRoots = setmetatable({}, { __mode = "k" })
        local pullFolder = nil
        local walkStack = {}
        local walkSeen = setmetatable({}, { __mode = "k" })
        local frameTick = 0

        local updatePullStatus = makeStatusUpdater(ObjectPull, ObjectPullSettings, "Object Pull off")

        local function getKeepDistance()
                return math.clamp(
                        tonumber(ObjectPullSettings.KeepDistance) or DEFAULT_KEEP,
                        MIN_KEEP,
                        MAX_KEEP
                )
        end

        local function assertSelfBoost()
                Environment.remember(ObjectPull, LocalPlayer, "MaximumSimulationRadius", SIM_RADIUS)
                Environment.remember(ObjectPull, LocalPlayer, "SimulationRadius", SIM_RADIUS, true)
                Environment.remember(ObjectPull, LocalPlayer, "NetworkIsSleeping", false, true)
        end

        local function applyPullEnvironment()
                assertSelfBoost()
                Environment.keepAwake(ObjectPull)
                ObjectPullSettings.SimBoost = Environment.boostActive()
        end

        local function restorePullEnvironment()
                Environment.release(ObjectPull)
        end

        local function releasePullRoot(root)
                local rec = claimedRoots[root]
                if not rec then return end
                claimedRoots[root] = nil

                PhysicsRig.destroy(rec)

                PhysicsRig.restoreParts(rec)
        end

        local function claimPullRoot(root)
                if claimedRoots[root] then
                        return
                end

                if not pullFolder then
                        pullFolder = Instance.new("Folder")
                        pullFolder.Name = "__ObjectPullRuntime"
                        pullFolder.Parent = Workspace
                end

                local rec = {parts = {}, rotation = root.CFrame - root.CFrame.Position}
                claimedRoots[root] = rec
                local ok, err = pcall(function()
                        PhysicsRig.captureParts(rec, root, LIGHT_PHYSICS)

                        PhysicsRig.create(rec, root, {
                                folder = pullFolder,
                                targetName = "PullTarget",
                                maxVelocity = ALIGN_MAX_VELOCITY,
                                positionResponsiveness = ALIGN_RESPONSIVENESS,
                                orientationResponsiveness = ALIGN_RESPONSIVENESS,
                                maxAngularVelocity = math.huge
                        })

                end)

                if not ok then
                        releasePullRoot(root)
                        updatePullStatus("Object setup failed: " .. tostring(err):sub(1, 80))
                        return false
                end
                return true
        end

        local function isPullableRoot(root)
                if not root
                        or not root:IsA("BasePart")
                        or not root.Parent
                        or root.AssemblyRootPart ~= root then
                        return false
                end

                if pullFolder and root:IsDescendantOf(pullFolder) then
                        return false
                end

                -- Anchored means the server holds it static and no
                -- client can ever move it for real, so it is not ours
                -- to pull: the old seizure was client-side theatre.
                if root.Anchored then
                        return false
                end

                if EXCLUDED_NAMES[root.Name] then
                        return false
                end

                -- Giant slabs: oceans, tsunami water, lava planes.
                local size = root.Size

                if size.X > MAX_DIMENSION
                        or size.Y > MAX_DIMENSION
                        or size.Z > MAX_DIMENSION then
                        return false
                end

                -- Burning debris: NDS fire rides on parts as a Fire
                -- child, and pulling it in would set us on fire.
                if root:FindFirstChildOfClass("Fire") then
                        return false
                end

                -- Characters, NPCs, tools and accessories are never
                -- ours to pull: walk the ancestors and bail on any
                -- humanoid rig or gear.
                local target = root.Parent

                while target and target ~= Workspace and target ~= game do
                        if target:IsA("Accessory") or target:IsA("Tool") then
                                return false
                        end

                        if target:IsA("Model")
                                and (target:FindFirstChildOfClass("Humanoid")
                                        or target:FindFirstChildOfClass("AnimationController")) then
                                return false
                        end

                        target = target.Parent
                end

                if LocalPlayer.Character
                        and root:IsDescendantOf(LocalPlayer.Character) then
                        return false
                end

                if VehicleSettings.CurrentModel
                        and VehicleSettings.CurrentModel.Parent
                        and root:IsDescendantOf(VehicleSettings.CurrentModel) then
                        return false
                end

                local held = ObjectHoldSettings.Root

                if held and held.Parent and root == held then
                        return false
                end

                if (Shaker.IsClaimed and Shaker.IsClaimed(root))
                        or (RingParts.IsClaimed and RingParts.IsClaimed(root)) then
                        return false
                end

                return true
        end

        local function startWalkPass()
                table.clear(walkStack)
                table.clear(walkSeen)

                for _, child in ipairs(Workspace:GetChildren()) do
                        table.insert(walkStack, child)
                end
        end

        local function processWalk(center)
                -- The old radius query truncated at 8192 parts and never
                -- told anyone, which on a busy NDS island meant most of
                -- the map never even got claimed. A throttled walk of the
                -- whole workspace claims everything pullable within a
                -- hard per-frame budget instead.
                local deadline = os.clock() + WALK_SECONDS
                local processed = 0

                while #walkStack > 0
                        and processed < WALK_INSTANCES
                        and os.clock() < deadline do
                        local instance = walkStack[#walkStack]
                        walkStack[#walkStack] = nil
                        processed += 1

                        if not instance.Parent or instance == pullFolder then
                                continue
                        end

                        if instance:IsA("BasePart") then
                                local root = instance.AssemblyRootPart

                                if root and not walkSeen[root] then
                                        walkSeen[root] = true

                                        if not claimedRoots[root] and root.Parent and not root.Anchored then
                                                local offset = root.Position - center
                                                if offset:Dot(offset) <= SCAN_RADIUS * SCAN_RADIUS
                                                        and isPullableRoot(root) then
                                                        claimPullRoot(root)
                                                end
                                        end
                                end
                        else
                                local children = instance:GetChildren()

                                for index = #children, 1, -1 do
                                        walkStack[#walkStack + 1] = children[index]
                                end
                        end
                end

                return #walkStack > 0
        end

        local function finishWalkPass(center)
                -- Drop anything that left the range or got cleaned up
                -- while the pass was running.
                local limit = (SCAN_RADIUS + 100) * (SCAN_RADIUS + 100)

                for root in pairs(claimedRoots) do
                        if not root.Parent or root.Anchored or root.AssemblyRootPart ~= root then
                                releasePullRoot(root)
                        else
                                local offset = root.Position - center
                                if offset:Dot(offset) > limit or not isPullableRoot(root) then
                                        releasePullRoot(root)
                                end
                        end
                end
        end

        local function updatePullStatusCounts()
                -- ReceiveAge is zero only on assemblies our client
                -- actually simulates - the devforum-verified client side
                -- ownership check - so this counts what is really held
                -- instead of what was merely claimed.
                local held = 0
                local contested = 0

                for root in pairs(claimedRoots) do
                        if root.Parent then
                                if root.ReceiveAge == 0 then
                                        held += 1
                                else
                                        contested += 1
                                end
                        end
                end

                local suffix = ObjectPullSettings.SimBoost
                        and ""
                        or " (no sim boost - executor limited)"

                if held + contested == 0 then
                        updatePullStatus("No liftable objects in range" .. suffix)
                        return
                end

                local text = "Holding " .. held

                if contested > 0 then
                        text = text .. " + " .. contested .. " contested"
                end

                updatePullStatus(text .. suffix)
        end

        local function updateObjectPull()
                if not running or not ObjectPullSettings.Enabled then
                        return
                end

                local character = LocalPlayer.Character
                local rootPart = character
                        and character:FindFirstChild("HumanoidRootPart")

                if not rootPart or not rootPart.Parent then
                        updatePullStatus("Character unavailable")
                        return
                end

                local now = os.clock()

                frameTick += 1

                -- The boost is re-asserted every frame; the rest of the
                -- environment war runs on its own cadence.
                assertSelfBoost()

                if now >= (ObjectPullSettings.NextEnvAt or 0) then
                        ObjectPullSettings.NextEnvAt = now + ENV_INTERVAL
                        applyPullEnvironment()

                        -- Between passes only: the moment a pass is due,
                        -- let the walk start and speak through its own
                        -- results instead of flashing a zero count.
                        if #walkStack == 0
                                and now < (ObjectPullSettings.NextPassAt or 0) then
                                updatePullStatusCounts()
                        end
                end

                local center = rootPart.Position

                if #walkStack == 0
                        and now >= (ObjectPullSettings.NextPassAt or 0) then
                        ObjectPullSettings.NextPassAt = now + PASS_INTERVAL
                        startWalkPass()
                end

                if #walkStack > 0 then
                        processWalk(center)

                        if #walkStack == 0 then
                                finishWalkPass(center)
                                updatePullStatusCounts()
                        end
                end

                -- The puppet show: each target is placed on its own ring
                -- point, Keep Distance studs from us along the assembly's
                -- approach direction, and the aligns do the rest. Far
                -- objects race in at the MaxVelocity cap, arrivals brake
                -- on the responsiveness curve, and the hold has no
                -- gravity sag because the constraint never sleeps
                -- between frames. A small poke keeps the assembly from
                -- dozing off mid-flight.
                local keep = getKeepDistance()
                local poke = frameTick % POKE_INTERVAL == 0

                for root, rec in pairs(claimedRoots) do
                        if not root.Parent then
                                releasePullRoot(root)
                        elseif root.Anchored or root.AssemblyRootPart ~= root
                                or not rec.target or not PhysicsRig.valid(rec, root) then
                                releasePullRoot(root)
                        else
                                local toPlayer = center - root.Position
                                local gap = toPlayer.Magnitude

                                if gap == gap and gap > 0.01 then
                                        local ringPos = center - toPlayer.Unit * keep
                                        local current = rec.target.Position
                                        local shift = ringPos - current
                                        if shift:Dot(shift) > 0.0001 then
                                                rec.target.CFrame = CFrame.new(ringPos) * rec.rotation
                                        end
                                end

                                if poke then
                                        pcall(function()
                                                root.AssemblyLinearVelocity = ANTI_SLEEP
                                        end)
                                end
                        end
                end
        end

        local function resetPullCharacter()
                for root in pairs(claimedRoots) do
                        releasePullRoot(root)
                end
                frameTick = 0
                ObjectPullSettings.SimBoost = false
                ObjectPullSettings.NextEnvAt = 0
                ObjectPullSettings.NextPassAt = 0
                table.clear(walkStack)
                table.clear(walkSeen)
                restorePullEnvironment()
        end

        ObjectPull.resetCharacter = function()
                resetPullCharacter()
                updatePullStatus("Character unavailable")
        end

        local function stopObjectPull()
                disconnect(ObjectPullSettings.Connection)
                ObjectPullSettings.Connection = nil
                resetPullCharacter()

                if pullFolder then
                        local folder = pullFolder
                        pullFolder = nil
                        pcall(function() folder:Destroy() end)
                end
        end

        ObjectPull.IsClaimed = function(root)
                return claimedRoots[root] ~= nil
        end

        ObjectPull.setEnabled = function(value)
                local enabled = value and true or false

                if enabled and not running then return end
                if enabled and ObjectPullSettings.Enabled
                        and ObjectPullSettings.Connection and ObjectPullSettings.Connection.Connected then
                        return
                end

                ObjectPullSettings.Enabled = false
                stopObjectPull()
                ObjectPullSettings.Enabled = enabled

                if not enabled then
                        updatePullStatus("Object Pull off")
                        if type(ObjectPull.OnEnabledChanged) == "function" then
                                pcall(ObjectPull.OnEnabledChanged, false)
                        end
                        return
                end

                local started, err = pcall(function()
                        pullFolder = Instance.new("Folder")
                        pullFolder.Name = "__ObjectPullRuntime"
                        pullFolder.Parent = Workspace

                        local rootPart = LocalPlayer.Character
                                and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

                        if rootPart and rootPart.Parent then
                                applyPullEnvironment()
                        end

                        ObjectPullSettings.NextPassAt = 0

                        updatePullStatus("Scanning for objects...")

                        ObjectPullSettings.Connection = RunService.Heartbeat:Connect(
                                function()
                                        local ok, err = pcall(updateObjectPull)

                                        if not ok then
                                                updatePullStatus(
                                                        "Engine error: "
                                                                .. tostring(err):sub(1, 80)
                                                )
                                        end
                                end
                        )
                end)
                if not started then
                        ObjectPullSettings.Enabled = false
                        stopObjectPull()
                        updatePullStatus("Initialization failed: " .. tostring(err):sub(1, 80))
                end
                if type(ObjectPull.OnEnabledChanged) == "function" then
                        pcall(ObjectPull.OnEnabledChanged, ObjectPullSettings.Enabled)
                end
        end
end

-- Object Shaker: rotating target motion for nearby assemblies.
do
        local ENV_INTERVAL = 0.5
        local SHAKE_RADIUS = 100
        local RELEASE_SLACK = 40
        local SCAN_INTERVAL = 0.5
        local POKE_INTERVAL = 3
        local MAX_DIMENSION = 120
        local SIM_RADIUS = 9e9
        local WHIP_MIN_RADIUS = 10
        local WHIP_MAX_RADIUS = 26
        local WHIP_MIN_SECS = 0.2
        local WHIP_MAX_SECS = 0.45
        local SPIN_MIN_SPEED = 5
        local SPIN_MAX_SPEED = 13
        local ALIGN_RESPONSIVENESS = 200
        local ALIGN_MAX_VELOCITY = 800
        local ORIENT_MAX_ANGULAR = 40
        local ANTI_SLEEP = Vector3.new(0.5, 0.5, 0.5)

        local EXCLUDED_NAMES = {
                Terrain = true,
                Baseplate = true,
                HumanoidRootPart = true,
                Handle = true,
                ["__PlayerToolsPlatform"] = true
        }

        local claimedRoots = setmetatable({}, { __mode = "k" })
        local shakerFolder = nil
        local frameTick = 0

        -- A real MaxParts budget: the v40 default query cap silently
        -- truncated the storm on busy islands, so whole crowds of
        -- debris never got claimed at all.
        local overlapParams = OverlapParams.new()
        overlapParams.MaxParts = 100000

        local updateShakeStatus = makeStatusUpdater(Shaker, ShakerSettings, "Object Shaker off")

        local function randomUnit()
                local vector = Vector3.new(
                        math.random() * 2 - 1,
                        math.random() * 2 - 1,
                        math.random() * 2 - 1
                )

                if vector.Magnitude < 0.05 then
                        return Vector3.new(0, 1, 0)
                end

                return vector.Unit
        end

        local function randomWhipDirection()
                -- Always biased above the horizon so orbits ride up
                -- around the player instead of grinding the ground,
                -- and normalized so the shell stays a real 10-26
                -- studs out instead of collapsing into the player.
                local dir = randomUnit()
                local biased = Vector3.new(
                        dir.X,
                        math.abs(dir.Y) * 0.7 + 0.25,
                        dir.Z
                )

                return biased.Unit
        end

        local function randomWhipRotation()
                return CFrame.Angles(
                        math.random() * math.pi * 2,
                        math.random() * math.pi * 2,
                        math.random() * math.pi * 2
                )
        end

        local function assertSelfBoost()
                Environment.remember(Shaker, LocalPlayer, "MaximumSimulationRadius", SIM_RADIUS)
                Environment.remember(Shaker, LocalPlayer, "SimulationRadius", SIM_RADIUS, true)
                Environment.remember(Shaker, LocalPlayer, "NetworkIsSleeping", false, true)
        end

        local function applyShakeEnvironment()
                assertSelfBoost()
                Environment.keepAwake(Shaker)
                ShakerSettings.SimBoost = Environment.boostActive()
        end

        local function restoreShakeEnvironment()
                Environment.release(Shaker)
        end

        local function releaseShakeRoot(root)
                local rec = claimedRoots[root]
                if not rec then return end
                claimedRoots[root] = nil

                PhysicsRig.destroy(rec)

                PhysicsRig.restoreParts(rec)
        end

        local function claimShakeRoot(root)
                if claimedRoots[root] then
                        return
                end

                if not shakerFolder then
                        shakerFolder = Instance.new("Folder")
                        shakerFolder.Name = "__ObjectShakerRuntime"
                        shakerFolder.Parent = Workspace
                end

                local rec = {parts = {}}
                claimedRoots[root] = rec
                local ok, err = pcall(function()
                        PhysicsRig.captureParts(rec, root)

                        PhysicsRig.create(rec, root, {
                                folder = shakerFolder,
                                targetName = "__ObjectShakerTarget",
                                maxVelocity = ALIGN_MAX_VELOCITY,
                                positionResponsiveness = ALIGN_RESPONSIVENESS,
                                orientationResponsiveness = ALIGN_RESPONSIVENESS,
                                maxAngularVelocity = ORIENT_MAX_ANGULAR
                        })

                        rec.spinAxis = randomUnit()
                        rec.spinPhase = math.random() * math.pi * 2
                        rec.spinSpeed = SPIN_MIN_SPEED
                                + math.random() * (SPIN_MAX_SPEED - SPIN_MIN_SPEED)
                        rec.startOffset = randomWhipDirection()
                                * (WHIP_MIN_RADIUS + math.random() * (WHIP_MAX_RADIUS - WHIP_MIN_RADIUS))
                        rec.whipRotation = randomWhipRotation()
                        rec.nextWhipAt = os.clock()
                                + WHIP_MIN_SECS
                                + math.random() * (WHIP_MAX_SECS - WHIP_MIN_SECS)
                end)

                if not ok then
                        releaseShakeRoot(root)
                        updateShakeStatus("Object setup failed: " .. tostring(err):sub(1, 80))
                        return false
                end
                return true
        end

        local function isShakableRoot(root)
                if not root
                        or not root:IsA("BasePart")
                        or not root.Parent
                        or root.AssemblyRootPart ~= root then
                        return false
                end

                -- Anchored means the server holds it static and no
                -- client can ever move it for real, so it is not ours
                -- to shake: the v40 version locally unanchored these
                -- and shook them, which was pure client-side theatre.
                if root.Anchored then
                        return false
                end

                if EXCLUDED_NAMES[root.Name] then
                        return false
                end

                -- Giant slabs: oceans, tsunami water, lava planes.
                local size = root.Size

                if size.X > MAX_DIMENSION
                        or size.Y > MAX_DIMENSION
                        or size.Z > MAX_DIMENSION then
                        return false
                end

                -- Burning debris: NDS fire rides on parts as a Fire
                -- child, and whipping it past us would set us on fire.
                if root:FindFirstChildOfClass("Fire") then
                        return false
                end

                -- Characters, NPCs, tools and accessories are never ours
                -- to shake: walk the ancestors and bail on any humanoid
                -- rig or gear.
                local target = root.Parent

                while target and target ~= Workspace and target ~= game do
                        if target:IsA("Accessory") or target:IsA("Tool") then
                                return false
                        end

                        if target:IsA("Model")
                                and (target:FindFirstChildOfClass("Humanoid")
                                        or target:FindFirstChildOfClass("AnimationController")) then
                                return false
                        end

                        target = target.Parent
                end

                if LocalPlayer.Character
                        and root:IsDescendantOf(LocalPlayer.Character) then
                        return false
                end

                if VehicleSettings.CurrentModel
                        and VehicleSettings.CurrentModel.Parent
                        and root:IsDescendantOf(VehicleSettings.CurrentModel) then
                        return false
                end

                local held = ObjectHoldSettings.Root

                if held and held.Parent and root == held then
                        return false
                end

                if (ObjectPull.IsClaimed and ObjectPull.IsClaimed(root))
                        or (RingParts.IsClaimed and RingParts.IsClaimed(root)) then
                        return false
                end

                return true
        end

        local function updateShakeStatusCounts()
                -- ReceiveAge is zero only on assemblies our client
                -- actually simulates, so this counts what is really being
                -- shaken instead of what was merely claimed.
                local held = 0
                local contested = 0

                for root in pairs(claimedRoots) do
                        if root.Parent then
                                if root.ReceiveAge == 0 then
                                        held += 1
                                else
                                        contested += 1
                                end
                        end
                end

                local suffix = ShakerSettings.SimBoost
                        and ""
                        or " (no sim boost - executor limited)"

                if held + contested == 0 then
                        updateShakeStatus("Nothing to shake nearby" .. suffix)
                        return
                end

                local text = "Shaking " .. held

                if contested > 0 then
                        text = text .. " + " .. contested .. " contested"
                end

                updateShakeStatus(text .. suffix)
        end

        local function scanShakeRoots(center)
                local releaseRadius = SHAKE_RADIUS + RELEASE_SLACK
                local releaseLimit = releaseRadius * releaseRadius
                local claimLimit = SHAKE_RADIUS * SHAKE_RADIUS

                for root in pairs(claimedRoots) do
                        if not root.Parent or root.Anchored or root.AssemblyRootPart ~= root then
                                releaseShakeRoot(root)
                        else
                                local offset = root.Position - center
                                if offset:Dot(offset) > releaseLimit or not isShakableRoot(root) then
                                        releaseShakeRoot(root)
                                end
                        end
                end

                local seen = {}
                local found = Workspace:GetPartBoundsInRadius(center, SHAKE_RADIUS, overlapParams)
                for _, part in ipairs(found) do
                        local root = part.Parent and part.AssemblyRootPart
                        if root and not seen[root] then
                                seen[root] = true
                                if root.Parent and not root.Anchored and not claimedRoots[root] then
                                        local offset = root.Position - center
                                        if offset:Dot(offset) <= claimLimit and isShakableRoot(root) then
                                                claimShakeRoot(root)
                                        end
                                end
                        end
                end
        end

        local function updateObjectShaker(deltaTime)
                if not running or not ShakerSettings.Enabled then
                        return
                end

                local character = LocalPlayer.Character
                local rootPart = character
                        and character:FindFirstChild("HumanoidRootPart")

                if not rootPart or not rootPart.Parent then
                        updateShakeStatus("Character unavailable")
                        return
                end

                local now = os.clock()
                local dt = tonumber(deltaTime)
                if not dt or dt ~= dt or dt <= 0 or dt == math.huge then
                        dt = 1 / 60
                end
                dt = math.min(dt, 0.25)

                frameTick += 1

                assertSelfBoost()

                if now >= (ShakerSettings.NextEnvAt or 0) then
                        ShakerSettings.NextEnvAt = now + ENV_INTERVAL
                        applyShakeEnvironment()
                end

                local center = rootPart.Position

                if now >= (ShakerSettings.NextScanAt or 0) then
                        ShakerSettings.NextScanAt = now + SCAN_INTERVAL

                        scanShakeRoots(center)

                        updateShakeStatusCounts()
                end

                -- The storm: every claimed assembly's whip target orbits
                -- the player on its own axis, and each whip re-throws it
                -- onto a brand new orbit. The aligns drag the assembly
                -- along; on an assembly we do not simulate they no-op,
                -- so there is nothing to rubber-band.
                local poke = frameTick % POKE_INTERVAL == 0

                for root, rec in pairs(claimedRoots) do
                        if not root.Parent then
                                releaseShakeRoot(root)
                        elseif root.Anchored or root.AssemblyRootPart ~= root
                                or not rec.target or not PhysicsRig.valid(rec, root) then
                                releaseShakeRoot(root)
                        else
                                if now >= (rec.nextWhipAt or 0) then
                                        rec.spinAxis = randomUnit()
                                        rec.spinSpeed = SPIN_MIN_SPEED
                                                + math.random() * (SPIN_MAX_SPEED - SPIN_MIN_SPEED)
                                        rec.startOffset = randomWhipDirection()
                                                * (WHIP_MIN_RADIUS + math.random() * (WHIP_MAX_RADIUS - WHIP_MIN_RADIUS))
                                        rec.whipRotation = randomWhipRotation()
                                        rec.nextWhipAt = now + WHIP_MIN_SECS
                                                + math.random() * (WHIP_MAX_SECS - WHIP_MIN_SECS)
                                end

                                rec.spinPhase = (rec.spinPhase + rec.spinSpeed * dt) % (2 * math.pi)

                                local spin = CFrame.fromAxisAngle(rec.spinAxis, rec.spinPhase)
                                local anchor = center + spin:VectorToWorldSpace(rec.startOffset)

                                rec.target.CFrame = CFrame.new(anchor)
                                        * rec.whipRotation
                                        * spin

                                if poke then
                                        pcall(function()
                                                root.AssemblyLinearVelocity = ANTI_SLEEP
                                        end)
                                end
                        end
                end
        end

        local function resetShakeCharacter()
                for root in pairs(claimedRoots) do
                        releaseShakeRoot(root)
                end
                frameTick = 0
                ShakerSettings.SimBoost = false
                ShakerSettings.NextEnvAt = 0
                ShakerSettings.NextScanAt = 0
                restoreShakeEnvironment()
        end

        Shaker.resetCharacter = function()
                resetShakeCharacter()
                updateShakeStatus("Character unavailable")
        end

        local function stopObjectShaker()
                disconnect(ShakerSettings.Connection)
                ShakerSettings.Connection = nil
                resetShakeCharacter()

                if shakerFolder then
                        local folder = shakerFolder
                        shakerFolder = nil
                        pcall(function() folder:Destroy() end)
                end
        end

        Shaker.IsClaimed = function(root)
                return claimedRoots[root] ~= nil
        end

        Shaker.setEnabled = function(value)
                local enabled = value and true or false

                if enabled and not running then return end
                if enabled and ShakerSettings.Enabled
                        and ShakerSettings.Connection and ShakerSettings.Connection.Connected then
                        return
                end

                ShakerSettings.Enabled = false
                stopObjectShaker()
                ShakerSettings.Enabled = enabled

                if not enabled then
                        updateShakeStatus("Object Shaker off")
                        if type(Shaker.OnEnabledChanged) == "function" then
                                pcall(Shaker.OnEnabledChanged, false)
                        end
                        return
                end

                local started, err = pcall(function()
                        local rootPart = LocalPlayer.Character
                                and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

                        if rootPart and rootPart.Parent then
                                applyShakeEnvironment()
                        end

                        if not shakerFolder then
                                shakerFolder = Instance.new("Folder")
                                shakerFolder.Name = "__ObjectShakerRuntime"
                                shakerFolder.Parent = Workspace
                        end

                        ShakerSettings.NextScanAt = 0

                        updateShakeStatus("Scanning for objects...")

                        ShakerSettings.Connection = RunService.Heartbeat:Connect(
                                function(deltaTime)
                                        local ok, err = pcall(updateObjectShaker, deltaTime)

                                        if not ok then
                                                updateShakeStatus(
                                                        "Engine error: "
                                                                .. tostring(err):sub(1, 80)
                                                )
                                        end
                                end
                        )
                end)
                if not started then
                        ShakerSettings.Enabled = false
                        stopObjectShaker()
                        updateShakeStatus("Initialization failed: " .. tostring(err):sub(1, 80))
                end
                if type(Shaker.OnEnabledChanged) == "function" then
                        pcall(Shaker.OnEnabledChanged, ShakerSettings.Enabled)
                end
        end
end

do
        local SCAN_INTERVAL = 2
        local SCAN_BUDGET = 0.002
        local VALIDATION_BUDGET = 0.003
        local SCAN_BATCH = 400
        local CLAIM_BATCH = 8
        local VALIDATION_BATCH = 240
        local TAU = math.pi * 2
        local claims = {}
        local ordered = {}
        local stack = {}
        local seen = {}
        local targetParts = {}
        local targetFrames = {}
        local folder
        local characterRoot
        local removedCharacter
        local nextScan = 0
        local nextStatus = 0
        local cursor = 1
        local phase = 0
        local scanning = false
        local status = makeStatusUpdater(RingParts, RingSettings, "Ring Parts off")

        local function protected(part)
                if not part.Parent or part.Anchored or part == PlatformSettings.Part
                        or part:IsA("Seat") or part:IsA("VehicleSeat")
                        or part:FindFirstChildOfClass("Fire") then
                        return true
                end
                if folder and part:IsDescendantOf(folder) then return true end
                local vehicle = VehicleSettings.CurrentModel
                if vehicle and vehicle.Parent and part:IsDescendantOf(vehicle) then return true end
                local ancestor = part.Parent
                while ancestor and ancestor ~= Workspace do
                        if ancestor:IsA("Tool") or ancestor:IsA("Accessory")
                                or (ancestor:IsA("Model") and (ancestor:FindFirstChildOfClass("Humanoid")
                                        or ancestor:FindFirstChildOfClass("AnimationController"))) then
                                return true
                        end
                        ancestor = ancestor.Parent
                end
                return false
        end

        local function eligible(root)
                return root and root:IsA("BasePart") and root:IsDescendantOf(Workspace)
                        and root.AssemblyRootPart == root and not protected(root)
                        and root.ReceiveAge == 0
                        and ObjectHoldSettings.Root ~= root
                        and not (ObjectPull.IsClaimed and ObjectPull.IsClaimed(root))
                        and not (Shaker.IsClaimed and Shaker.IsClaimed(root))
        end

        local function release(root)
                local record = claims[root]
                if not record then return end
                claims[root] = nil
                local index = record.index
                local last = ordered[#ordered]
                ordered[index] = last
                ordered[#ordered] = nil
                if last ~= root then claims[last].index = index end
                PhysicsRig.destroy(record)
                PhysicsRig.restoreParts(record)
        end

        local function claim(root)
                if claims[root] or not eligible(root) then return false end
                for _, part in ipairs(PhysicsRig.assemblyParts(root)) do
                        if protected(part) then return false end
                end
                local record = {parts = {}, rotation = root.CFrame - root.Position, index = #ordered + 1}
                claims[root] = record
                ordered[record.index] = root
                local ok = pcall(function()
                        PhysicsRig.captureParts(record, root)
                        PhysicsRig.create(record, root, {
                                folder = folder,
                                targetName = "RingTarget",
                                maxVelocity = 800,
                                positionResponsiveness = 200,
                                orientationResponsiveness = 25,
                                maxAngularVelocity = 20
                        })
                end)
                if not ok then release(root) end
                return ok
        end

        local function clear()
                while #ordered > 0 do release(ordered[#ordered]) end
                table.clear(stack)
                table.clear(seen)
                table.clear(targetParts)
                table.clear(targetFrames)
                characterRoot = nil
                scanning = false
                nextScan = 0
                nextStatus = 0
                cursor = 1
                phase = 0
        end

        local function scan(now)
                if not scanning then
                        if now < nextScan then return end
                        for _, child in ipairs(Workspace:GetChildren()) do
                                stack[#stack + 1] = child
                        end
                        scanning = true
                end

                local deadline = os.clock() + SCAN_BUDGET
                local processed, added = 0, 0
                while #stack > 0 and processed < SCAN_BATCH and added < CLAIM_BATCH
                        and os.clock() < deadline do
                        local instance = stack[#stack]
                        stack[#stack] = nil
                        processed += 1
                        if not instance.Parent or instance == folder then continue end
                        if instance:IsA("BasePart") then
                                local root = instance.AssemblyRootPart
                                if root and not seen[root] then
                                        seen[root] = true
                                        if not claims[root] and claim(root) then added += 1 end
                                end
                        end
                        for _, child in ipairs(instance:GetChildren()) do
                                stack[#stack + 1] = child
                        end
                end

                if #stack == 0 then
                        table.clear(seen)
                        scanning = false
                        nextScan = now + SCAN_INTERVAL
                end
        end

        local function update(dt)
                if not running or not RingSettings.Enabled then return end
                local character = LocalPlayer.Character
                local root = character and getRoot(character)
                if character == removedCharacter or not root or not root.Parent then
                        if characterRoot then clear() end
                        status("Character unavailable")
                        return
                end
                removedCharacter = nil
                if characterRoot ~= root then
                        clear()
                        characterRoot = root
                end

                local now = os.clock()
                scan(now)
                dt = tonumber(dt) or 0
                if dt ~= dt or dt < 0 then dt = 0 end
                phase = (phase + math.rad(RingSettings.Speed) * math.min(dt, 0.1)) % TAU

                local budget = math.min(#ordered, VALIDATION_BATCH)
                local deadline = os.clock() + VALIDATION_BUDGET
                for _ = 1, budget do
                        if #ordered == 0 or os.clock() >= deadline then break end
                        if cursor > #ordered then cursor = 1 end
                        local assembly = ordered[cursor]
                        if not eligible(assembly) or not PhysicsRig.valid(claims[assembly], assembly) then
                                release(assembly)
                        else
                                cursor += 1
                        end
                end

                local count = #ordered
                table.clear(targetParts)
                table.clear(targetFrames)
                if count > 0 then
                        local layers = math.min(count, math.clamp(math.floor(RingSettings.Layers + 0.5), 1, 5))
                        local origin = root.Position + Vector3.new(0, RingSettings.Height, 0)
                        local tilt = CFrame.Angles(math.rad(RingSettings.Tilt), 0, 0)
                        local radius, spacing = RingSettings.Radius, RingSettings.Spacing

                        for index, assembly in ipairs(ordered) do
                                local record = claims[assembly]
                                if not record.target or record.target.Parent ~= folder
                                        or not assembly.Parent or assembly.Anchored or assembly.ReceiveAge ~= 0 then
                                        continue
                                end
                                local slot = index - 1
                                local layer = slot % layers
                                local layerCount = math.floor((count - 1 - layer) / layers) + 1
                                local angle = phase + TAU * math.floor(slot / layers) / layerCount
                                local offset = Vector3.new(math.cos(angle) * radius,
                                        (layer - (layers - 1) / 2) * spacing, math.sin(angle) * radius)
                                targetParts[#targetParts + 1] = record.target
                                targetFrames[#targetFrames + 1] = CFrame.new(origin + tilt:VectorToWorldSpace(offset))
                                        * record.rotation
                        end
                        if #targetParts > 0 then
                                Workspace:BulkMoveTo(targetParts, targetFrames, Enum.BulkMoveMode.FireCFrameChanged)
                        end
                end

                if now >= nextStatus then
                        nextStatus = now + 0.5
                        status("Orbiting " .. #ordered .. " assemblies" .. (scanning and " - scanning" or ""))
                end
        end

        RingParts.IsClaimed = function(root)
                return claims[root] ~= nil
        end

        RingParts.resetCharacter = function()
                removedCharacter = LocalPlayer.Character
                clear()
                status("Character unavailable")
        end

        local function stop()
                disconnect(RingSettings.Connection)
                RingSettings.Connection = nil
                clear()
                removedCharacter = nil
                if folder then
                        local old = folder
                        folder = nil
                        pcall(function() old:Destroy() end)
                end
        end

        RingParts.setEnabled = function(value)
                local enabled = value == true
                if enabled and not running then return end
                if enabled and RingSettings.Enabled and RingSettings.Connection
                        and RingSettings.Connection.Connected then return end
                RingSettings.Enabled = false
                stop()
                if enabled then
                        local ok, err = pcall(function()
                                folder = Instance.new("Folder")
                                folder.Name = "__RingPartsRuntime"
                                folder.Parent = Workspace
                                RingSettings.Connection = RunService.PreSimulation:Connect(function(dt)
                                        local success, failure = pcall(update, dt)
                                        if not success then
                                                RingSettings.Enabled = false
                                                stop()
                                                status("Ring error: " .. tostring(failure):sub(1, 80))
                                                if RingParts.OnEnabledChanged then
                                                        pcall(RingParts.OnEnabledChanged, false)
                                                end
                                        end
                                end)
                        end)
                        RingSettings.Enabled = ok
                        if ok then status("Scanning for objects...")
                        else
                                stop()
                                status("Initialization failed: " .. tostring(err):sub(1, 80))
                        end
                else
                        status("Ring Parts off")
                end
                if RingParts.OnEnabledChanged then
                        pcall(RingParts.OnEnabledChanged, RingSettings.Enabled)
                end
        end
end

local function cleanup()
        if not running then
                return
        end

        Preferences.save()
        running = false
        Settings.Enabled = false
        AimlockSettings.Enabled = false
        MovementSettings.Noclip = false
        ClickTeleportSettings.Enabled = false
        PlatformSettings.Enabled = false
        clearPlatform()
        ObjectHoldSettings.Enabled = false
        pcall(function()
                ObjectHold.setEnabled(false)
        end)
        ObjectPullSettings.Enabled = false
        pcall(function()
                ObjectPull.setEnabled(false)
        end)
        ShakerSettings.Enabled = false
        pcall(function()
                Shaker.setEnabled(false)
        end)
        pcall(RingParts.setEnabled, false)
        clearNoclip()
        stopFling()
        disableAntiFling()
        FlySettings.Enabled = false
        stopFlyRuntime()
        VehicleFlySettings.Enabled = false
        stopVehicleFlyRuntime()
        VehicleFlingSettings.Enabled = false
        VehicleFlingSettings.WorkerToken += 1
        VehicleSpeedBoostSettings.ActiveUntil = 0
        VehicleTeleportSettings.Enabled = false
        clearVehicleTeleportReinforcement()
        clearVehicleFlipAssist()
        AimlockSettings.Holding = false
        AimlockSettings.TargetPlayer = nil
        AimlockSettings.TargetCharacter = nil
        AimlockSettings.TargetHumanoid = nil
        AimlockSettings.TargetPart = nil

        pcall(function()
                RunService:UnbindFromRenderStep(AIMLOCK_BIND_NAME)
        end)

        pcall(function()
                RunService:UnbindFromRenderStep(FLY_BIND_NAME)
        end)

        pcall(function()
                RunService:UnbindFromRenderStep(VEHICLE_FLY_BIND_NAME)
        end)

        clearSpeedWatcher()
        clearVehicleSeatedConnection()
        restoreVehicleSpeed()

        if MovementSettings.Humanoid
                and MovementSettings.Humanoid.Parent
                and MovementSettings.OriginalSpeed ~= nil then
                MovementSettings.Humanoid.WalkSpeed = MovementSettings.OriginalSpeed
        end

        for _, player in ipairs(Players:GetPlayers()) do
                removeESP(player.Character)
        end

        for _, connection in ipairs(connections) do
                disconnect(connection)
        end

        table.clear(connections)

        if Window then
                pcall(function()
                        Window:Destroy()
                end)
        end
end

Global.__PlayerToolsCleanup = cleanup
Global.__AxiomCleanup = cleanup
Global.__ProjectESPCleanup = cleanup

for _, player in ipairs(Players:GetPlayers()) do
        removeESP(player.Character)
end

bindMovementCharacter(LocalPlayer.Character)

Window = Reborn:CreateWindow({
        Title = "PlayerTools - " .. VERSION,
        AutoScale = false,
        Size = Vector2.new(760, 560)
})

local ESPTab = Window:Tab("ESP", "eye")
local MovementTab = Window:Tab("Movement", "user")
local VehicleMovementTab = Window:Tab("Vehicle Movement", "gauge")
local FunTab = Window:Tab("Fun", "star")

ESPTab:SetColumns(2)
MovementTab:SetColumns(2)
VehicleMovementTab:SetColumns(2)
FunTab:SetColumns(2)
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
    end)(Window, "PlayerTools")
end

do
local MainSection = ESPTab:Section("Player ESP")

MainSection:Toggle({
        Text = "Enable ESP",
        Value = Preferences.values["Settings.Enabled"],
        Callback = function(value)
                Settings.Enabled = value
                refreshAll()
        end
})

MainSection:Toggle({
        Text = "Team Check",
        Value = Preferences.values["Settings.TeamCheck"],
        Callback = function(value)
                Settings.TeamCheck = value
                refreshAll()
        end
})

MainSection:Toggle({
        Text = "Through Walls",
        Value = Preferences.values["Settings.ThroughWalls"],
        Callback = function(value)
                Settings.ThroughWalls = value
                refreshAll()
        end
})

local LabelSection = ESPTab:Section("ESP Elements")

LabelSection:Toggle({
        Text = "Highlight",
        Value = Preferences.values["Settings.Highlight"],
        Callback = function(value)
                Settings.Highlight = value
                refreshAll()
        end
})

LabelSection:Toggle({
        Text = "Show Name",
        Value = Preferences.values["Settings.ShowName"],
        Callback = function(value)
                Settings.ShowName = value
                refreshAll()
        end
})

LabelSection:Toggle({
        Text = "Show Health",
        Value = Preferences.values["Settings.ShowHealth"],
        Callback = function(value)
                Settings.ShowHealth = value
                refreshAll()
        end
})

LabelSection:Toggle({
        Text = "Show Distance",
        Value = Preferences.values["Settings.ShowDistance"],
        Callback = function(value)
                Settings.ShowDistance = value
                refreshAll()
        end
})
end

do
local StyleSection = ESPTab:Section("Style")

StyleSection:ColorPicker({
        Text = "ESP Color",
        Value = Settings.Color,
        Callback = function(hex, color)
                Settings.Color = color
                refreshAll()
        end
})

StyleSection:Slider({
        Text = "Fill Opacity",
        Min = 0,
        Max = 100,
        Value = (1 - Settings.FillTransparency) * 100,
        Callback = function(value)
                Settings.FillTransparency = 1 - (value / 100)
                refreshAll()
        end
})

StyleSection:Slider({
        Text = "Maximum Distance",
        Min = 100,
        Max = 5000,
        Value = Settings.MaxDistance,
        Callback = function(value)
                Settings.MaxDistance = value
                refreshAll()
        end
})
end

do
local MovementSection = MovementTab:Section("Walk Speed")

local speedToggle = MovementSection:Toggle({
        Text = "Enable Speed",
        Value = Preferences.values["MovementSettings.Enabled"],
        Callback = function(value)
                setSpeedEnabled(value)
        end
})

local speedInput = MovementSection:Input({
        Text = "Walk Speed",
        Value = tostring(MovementSettings.Speed),
        Placeholder = "any number",
        Callback = function(text)
                -- Free-form entry: whatever number lands here is
                -- applied verbatim - the engine clamps nothing, and
                -- the input box clamps nothing. Anything that is not
                -- a non-negative number is bounced back to the
                -- current speed instead of silently zeroing it.
                local value = tonumber(tostring(text):match("^%s*(.-)%s*$"))

                if value == nil or value < 0 or value ~= value then
                        speedInput:Set(tostring(MovementSettings.Speed))
                        return
                end

                MovementSettings.Speed = value
                applySpeed()
                speedInput:Set(tostring(value))
        end
})

MovementSection:Button({
        Text = "Set Normal Speed",
        Callback = function()
                MovementSettings.Speed = 16
                applySpeed()
                speedInput:Set("16")
        end
})

MovementSection:Toggle({
        Text = "Infinite Jump",
        Value = Preferences.values["MovementSettings.InfiniteJump"],
        Callback = function(value)
                MovementSettings.InfiniteJump = value and true or false
        end
})

MovementSection:Toggle({
        Text = "Noclip",
        Value = Preferences.values["MovementSettings.Noclip"],
        Callback = function(value)
                setNoclipEnabled(value)
        end
})
end

do
local ClickTeleportSection = MovementTab:Section("Click Teleport")

ClickTeleportSection:Toggle({
        Text = "Enable Click Teleport",
        Value = Preferences.values["ClickTeleportSettings.Enabled"],
        Callback = function(value)
                ClickTeleportSettings.Enabled = value and true or false
        end
})
end

do
local PlatformSection = MovementTab:Section("Platform")

PlatformSection:Toggle({
        Text = "Enable Platform",
        Value = Preferences.values["PlatformSettings.Enabled"],
        Callback = function(value)
                setPlatformEnabled(value)
        end
})
end

do
local function bindFeature(name, feature, settings, preferenceKey)
        local section = FunTab:Section(name)
        local offStatus = name .. " off"
        local statusLabel = section:Paragraph({Text = offStatus})
        local enabled = settings.Enabled == true
        local toggle

        feature.OnStatusChanged = function(status)
                statusLabel:Set(tostring(status or offStatus))
        end

        toggle = section:Toggle({
                Text = "Enable " .. name,
                Value = Preferences.values[preferenceKey],
                Callback = function(value)
                        local desired = value == true
                        if desired == enabled then
                                return
                        end

                        local ok = pcall(feature.setEnabled, desired)
                        enabled = settings.Enabled == true
                        if not ok or enabled ~= desired then
                                toggle:Set(enabled)
                        end
                        Preferences.save()
                end
        })

        feature.OnEnabledChanged = function(value)
                local desired = value == true
                if enabled == desired then
                        return
                end

                enabled = desired
                toggle:Set(desired)
        end

        return section
end

local ObjectHoverSection = bindFeature("Object Hover", ObjectHold, ObjectHoldSettings, "ObjectHoldSettings.Enabled")

ObjectHoverSection:Button({
        Text = "Release Object",
        Callback = function()
                ObjectHold.release()
        end
})

ObjectHoverSection:Slider({
        Text = "Hold Snappiness",
        Min = 10,
        Max = 60,
        Value = ObjectHoldSettings.Responsiveness,
        Callback = function(value)
                ObjectHoldSettings.Responsiveness = value

                local rig = ObjectHoldSettings.Rig

                if rig and rig.align then
                        pcall(function()
                                rig.align.Responsiveness = math.clamp(
                                        tonumber(value) or 35,
                                        5,
                                        100
                                )
                        end)
                end
        end
})

local ObjectPullSection = bindFeature("Object Pull", ObjectPull, ObjectPullSettings, "ObjectPullSettings.Enabled")

ObjectPullSection:Slider({
        Text = "Keep Distance",
        Min = 3,
        Max = 50,
        Value = ObjectPullSettings.KeepDistance,
        Callback = function(value)
                ObjectPullSettings.KeepDistance = tonumber(value) or 7
        end
})

bindFeature("Object Shaker", Shaker, ShakerSettings, "ShakerSettings.Enabled")

local RingSection = bindFeature("Ring Parts", RingParts, RingSettings, "RingSettings.Enabled")
for _, spec in ipairs({
        {"Radius", "Radius", 5, 300},
        {"Speed (deg/s)", "Speed", 0, 360},
        {"Height", "Height", -100, 100},
        {"Tilt", "Tilt", -90, 90},
        {"Layers", "Layers", 1, 5},
        {"Layer Spacing", "Spacing", 0, 40}
}) do
        local field, minimum, maximum = spec[2], spec[3], spec[4]
        RingSection:Slider({
                Text = spec[1],
                Min = minimum,
                Max = maximum,
                Value = RingSettings[field],
                Callback = function(value)
                        local number = tonumber(value)
                        if number and number == number and math.abs(number) < math.huge then
                                RingSettings[field] = math.clamp(number, minimum, maximum)
                        end
                end
        })
end
end

do
local FlySection = MovementTab:Section("Fly")

FlySection:Toggle({
        Text = "Enable Fly",
        Value = Preferences.values["FlySettings.Enabled"],
        Callback = function(value)
                setFlyEnabled(value)
        end
})

FlySection:Slider({
        Text = "Fly Speed",
        Min = 10,
        Max = 250,
        Value = FlySettings.Speed,
        Callback = function(value)
                FlySettings.Speed = value
        end
})
end

do
local AimlockSection = MovementTab:Section("Aimlock")

AimlockSection:Toggle({
        Text = "Enable Aimlock",
        Value = Preferences.values["AimlockSettings.Enabled"],
        Callback = function(value)
                setAimlockEnabled(value)
        end
})

AimlockSection:Toggle({
        Text = "Team Check",
        Value = Preferences.values["AimlockSettings.TeamCheck"],
        Callback = function(value)
                AimlockSettings.TeamCheck = value
        end
})

AimlockSection:Slider({
        Text = "Cursor Radius",
        Min = 50,
        Max = 600,
        Value = AimlockSettings.CursorRadius,
        Callback = function(value)
                AimlockSettings.CursorRadius = value
        end
})

AimlockSection:Slider({
        Text = "Maximum Distance",
        Min = 100,
        Max = 5000,
        Value = AimlockSettings.MaxDistance,
        Callback = function(value)
                AimlockSettings.MaxDistance = value
        end
})

aimStatusLabel = AimlockSection:Paragraph({
        Text = "Target: None"
})
end

do
local FlingSection = MovementTab:Section("Fling")

FlingSection:Toggle({
        Text = "Fling",
        Value = Preferences.values["FlingSettings.Enabled"],
        Callback = function(value)
                setFlingEnabled(value)
        end
})

FlingSection:Toggle({
        Text = "Anti Fling",
        Value = Preferences.values["FlingSettings.AntiFling"],
        Callback = function(value)
                setAntiFlingEnabled(value)
        end
})

FlingSection:Input({
        Text = "Fling Power",
        Value = tostring(FlingSettings.Power),
        Placeholder = "100",
        Callback = function(value)
                local parsed = tonumber(value)

                if parsed then
                        FlingSettings.Power = math.clamp(parsed, 1, 1000)

                        if FlingSettings.Mover then
                                pcall(function()
                                        FlingSettings.Mover.AngularVelocity =
                                                Vector3.new(0, getFlingSpin(), 0)
                                end)
                        end
                end
        end
})
end

do
local VehicleSection = VehicleMovementTab:Section("Vehicle Speed")

VehicleSection:Input({
        Text = "Vehicle Speed",
        Value = tostring(VehicleSettings.Speed),
        Placeholder = "any number",
        Callback = function(value)
                -- Free-form entry, uncapped: the engine applies
                -- whatever it reads with no clamp of its own.
                local parsed = tonumber(tostring(value):match("^%s*(.-)%s*$"))

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleSettings.Speed = parsed
                applyVehicleSeatSpeed()
        end
})

VehicleSection:Input({
        Text = "Steering Strength",
        Value = tostring(VehicleSettings.SteeringStrength),
        Placeholder = "any number",
        Callback = function(value)
                local parsed = tonumber(tostring(value):match("^%s*(.-)%s*$"))

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleSettings.SteeringStrength = parsed
                applyVehicleSeatSteering()
        end
})
end

do
local VehicleFlySection = VehicleMovementTab:Section("Vehicle Fly")

VehicleFlySection:Toggle({
        Text = "Enable Vehicle Fly",
        Value = Preferences.values["VehicleFlySettings.Enabled"],
        Callback = function(value)
                setVehicleFlyEnabled(value)
        end
})

VehicleFlySection:Input({
        Text = "Vehicle Fly Speed",
        Value = tostring(VehicleFlySettings.Speed),
        Placeholder = "any number",
        Callback = function(value)
                local parsed = tonumber(tostring(value):match("^%s*(.-)%s*$"))

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleFlySettings.Speed = parsed
        end
})
end

do
local VehicleJumpSection = VehicleMovementTab:Section("Vehicle Jump")

VehicleJumpSection:Input({
        Text = "Jump Power",
        Value = tostring(VehicleJumpSettings.Power),
        Placeholder = "any number",
        Callback = function(value)
                local parsed = tonumber(tostring(value):match("^%s*(.-)%s*$"))

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleJumpSettings.Power = parsed
        end
})
end

do
local VehicleSpeedBoostSection = VehicleMovementTab:Section("Vehicle Speed Boost")

VehicleSpeedBoostSection:Input({
        Text = "Boost Speed",
        Value = tostring(VehicleSpeedBoostSettings.Power),
        Placeholder = "any number",
        Callback = function(value)
                local parsed = tonumber(tostring(value):match("^%s*(.-)%s*$"))

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleSpeedBoostSettings.Power = parsed
        end
})
end

do
local VehicleFlingSection = VehicleMovementTab:Section("Vehicle Fling")

VehicleFlingSection:Toggle({
        Text = "Vehicle Fling",
        Value = Preferences.values["VehicleFlingSettings.Enabled"],
        Callback = function(value)
                setVehicleFlingEnabled(value)
        end
})

VehicleFlingSection:Input({
        Text = "Vehicle Fling Power",
        Value = tostring(VehicleFlingSettings.Power),
        Placeholder = "100",
        Callback = function(value)
                local parsed = tonumber(value)

                if parsed == nil or parsed < 0 or parsed ~= parsed then
                        return
                end

                VehicleFlingSettings.Power = parsed
        end
})
end

do
local VehicleTeleportSection = VehicleMovementTab:Section("Vehicle Teleport")

VehicleTeleportSection:Toggle({
        Text = "Enable Vehicle Teleport",
        Value = Preferences.values["VehicleTeleportSettings.Enabled"],
        Callback = function(value)
                setVehicleTeleportEnabled(value)
        end
})
end

track(LocalPlayer.CharacterRemoving:Connect(function()
        if not running then return end
        if ObjectHoldSettings.Enabled then pcall(ObjectHold.resetCharacter) end
        if ObjectPullSettings.Enabled then pcall(ObjectPull.resetCharacter) end
        if ShakerSettings.Enabled then pcall(Shaker.resetCharacter) end
        if RingSettings.Enabled then pcall(RingParts.resetCharacter) end
end))

track(LocalPlayer.CharacterAdded:Connect(function(character)
        bindMovementCharacter(character)

        if FlySettings.Enabled then
                task.defer(function()
                        if running and FlySettings.Enabled then
                                startFlyForCharacter(character)
                        end
                end)
        end
end))

track(UserInputService.JumpRequest:Connect(function()
        if not running
                or not MovementSettings.InfiniteJump
                or UserInputService:GetFocusedTextBox() then
                return
        end

        local humanoid = MovementSettings.Humanoid

        if humanoid
                and humanoid.Parent
                and humanoid.Health > 0
                and humanoid:GetState() ~= Enum.HumanoidStateType.Seated then
                humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end
end))

do
    local actions = MovementTab:Section("Actions")
    local vehicleActions = VehicleMovementTab:Section("Actions")
    local records = {}
    local function action(section, text, callback, enabled, mode)
        local control = section:Keybind({Text = text, Value = "None", Mode = mode or "Press", MobileButton = enabled(), MobileLabel = text, Callback = callback})
        records[#records + 1] = {control = control, enabled = enabled, previous = enabled()}
    end
    local function flying() return FlySettings.Enabled or VehicleFlySettings.Enabled end
    for _, spec in ipairs({{"Forward","W"},{"Back","S"},{"Left","A"},{"Right","D"},{"Up","Space"},{"Down","Down"}}) do
        action(actions, spec[1], function(held) FlySettings.MobileInput[spec[2]] = held and flying() or false end, flying, "Hold")
    end
    action(actions, "Aim", function(held) if held then beginAimlock(true) else endAimlock() end end, function() return AimlockSettings.Enabled end, "Hold")
    action(actions, "Grab", function() ObjectHold.grab() end, function() return ObjectHoldSettings.Enabled end)
    action(actions, "Release", function() ObjectHold.release() end, function() return ObjectHoldSettings.Enabled end)
    action(actions, "Teleport", function()
        local camera = Workspace.CurrentCamera
        if not camera then return end
        local inset = game:GetService("GuiService"):GetGuiInset()
        local point = camera.ViewportSize / 2 + inset
        if canVehicleTeleport() then teleportVehicleToMouse(point) else teleportCharacterToMouse(point) end
    end, function() return ClickTeleportSettings.Enabled or VehicleTeleportSettings.Enabled end)
    for _, spec in ipairs({{"Platform up","UpHeld"},{"Platform down","DownHeld"},{"Platform forward","ForwardHeld"}}) do
        action(actions, spec[1], function(held) PlatformSettings[spec[2]] = held and PlatformSettings.Enabled or false end, function() return PlatformSettings.Enabled end, "Hold")
    end
    action(vehicleActions, "Boost", boostVehicleSpeed, function() return VehicleSpeedBoostSettings.Enabled end)
    action(vehicleActions, "Vehicle jump", jumpVehicle, function() return VehicleJumpSettings.Enabled end)
    local elapsed = 0
    track(RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.2 then return end
        elapsed = 0
        for _, record in ipairs(records) do
            local enabled = record.enabled()
            if enabled ~= record.previous then record.previous = enabled;record.control:SetMobileButton(enabled) end
        end
        if not flying() then table.clear(FlySettings.MobileInput) end
    end))
    local function reset()
        table.clear(FlySettings.MobileInput)
        PlatformSettings.UpHeld,PlatformSettings.DownHeld,PlatformSettings.ForwardHeld = false,false,false
        endAimlock()
    end
    track(UserInputService.WindowFocusReleased:Connect(reset))
    track(LocalPlayer.CharacterRemoving:Connect(reset))
end

track(UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
        if PlatformSettings.Enabled
                and not UserInputService:GetFocusedTextBox() then
                if input.KeyCode == Enum.KeyCode.E then
                        PlatformSettings.UpHeld = true
                        return
                end

                if input.KeyCode == Enum.KeyCode.Q then
                        PlatformSettings.DownHeld = true
                        return
                end

                if input.KeyCode == Enum.KeyCode.LeftShift
                        or input.KeyCode == Enum.KeyCode.RightShift then
                        PlatformSettings.ForwardHeld = true
                        return
                end
        end

        if input.KeyCode == Enum.KeyCode.K
                and not UserInputService:GetFocusedTextBox() then
                Window:Toggle()
                return
        end

        if input.KeyCode == Enum.KeyCode.E
                and not UserInputService:GetFocusedTextBox() then
                boostVehicleSpeed()
                return
        end

        if gameProcessedEvent or UserInputService:GetFocusedTextBox() then
                return
        end

        if input.KeyCode == Enum.KeyCode.J then
                jumpVehicle()
                return
        end

        if input.UserInputType == Enum.UserInputType.MouseButton2 then
                beginAimlock()
        end
end))

track(UserInputService.InputEnded:Connect(function(input)
        if input.KeyCode == Enum.KeyCode.E then
                PlatformSettings.UpHeld = false
                return
        end

        if input.KeyCode == Enum.KeyCode.Q then
                PlatformSettings.DownHeld = false
                return
        end

        if input.KeyCode == Enum.KeyCode.LeftShift
                or input.KeyCode == Enum.KeyCode.RightShift then
                PlatformSettings.ForwardHeld = false
                return
        end

        if input.UserInputType == Enum.UserInputType.MouseButton2 then
                endAimlock()
        end
end))

track(Mouse.Button1Down:Connect(function()
        if not running or UserInputService:GetFocusedTextBox() then
                return
        end

        local position = UserInputService:GetMouseLocation()
        local overInterface = false
        local ok, objects = pcall(function()
                return UserInputService:GetGuiObjectsAtPosition(position.X, position.Y)
        end)

        if ok and objects and Window and Window.Gui then
                for _, object in ipairs(objects) do
                        if object:IsDescendantOf(Window.Gui)
                                or (Reborn._toastGui and object:IsDescendantOf(Reborn._toastGui)) then
                                overInterface = true
                                break
                        end
                end
        end

        if overInterface then
                return
        end

        if ObjectHoldSettings.Enabled
                and os.clock() - (ObjectHoldSettings.ClickConsumedAt or 0) < 0.05 then
                -- Object Hover consumed this click (grab or drop);
                -- do not also teleport on it.
                return
        end

        if canVehicleTeleport() then
                teleportVehicleToMouse(position)
                return
        end

        teleportCharacterToMouse(position)
end))

pcall(function()
        RunService:UnbindFromRenderStep(AIMLOCK_BIND_NAME)
end)

RunService:BindToRenderStep(AIMLOCK_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, updateAimlockCamera)

track(Players.PlayerRemoving:Connect(function(player)
        removeESP(player.Character)
end))

local elapsed = 0
track(RunService.Heartbeat:Connect(function(deltaTime)
        if not running or not Settings.Enabled then
                return
        end

        elapsed = elapsed + deltaTime
        if elapsed < 0.1 then
                return
        end

        elapsed = 0
        refreshAll()
end))

track(Window.Gui.Destroying:Connect(cleanup))

updateAimStatus()

do
        if Preferences.values["MovementSettings.Enabled"] then pcall(setSpeedEnabled, true) end
        if Preferences.values["MovementSettings.Noclip"] then pcall(setNoclipEnabled, true) end
        if Preferences.values["PlatformSettings.Enabled"] then pcall(setPlatformEnabled, true) end
        if Preferences.values["ObjectHoldSettings.Enabled"] then pcall(ObjectHold.setEnabled, true) end
        if Preferences.values["ObjectPullSettings.Enabled"] then pcall(ObjectPull.setEnabled, true) end
        if Preferences.values["ShakerSettings.Enabled"] then pcall(Shaker.setEnabled, true) end
        if Preferences.values["RingSettings.Enabled"] then pcall(RingParts.setEnabled, true) end
        if Preferences.values["FlySettings.Enabled"] then pcall(setFlyEnabled, true) end
        if Preferences.values["AimlockSettings.Enabled"] then pcall(setAimlockEnabled, true) end
        if Preferences.values["FlingSettings.Enabled"] then pcall(setFlingEnabled, true) end
        if Preferences.values["FlingSettings.AntiFling"] then pcall(setAntiFlingEnabled, true) end
        if Preferences.values["VehicleFlySettings.Enabled"] then pcall(setVehicleFlyEnabled, true) end
        if Preferences.values["VehicleFlingSettings.Enabled"] then pcall(setVehicleFlingEnabled, true) end
        if Preferences.values["VehicleTeleportSettings.Enabled"] then pcall(setVehicleTeleportEnabled, true) end
        refreshAll()
        Preferences.save()

        local elapsed = 0
        track(RunService.Heartbeat:Connect(function(deltaTime)
                if not running then return end
                elapsed += deltaTime
                if elapsed < 0.5 then return end
                elapsed = 0
                Preferences.save()
        end))
end
