if game.GameId ~= 2499076778 then error("Open Breaking Point 2 first", 0) end

local previous = _G.BP2
local saved = previous and previous.Config and table.clone(previous.Config) or nil
if previous and previous.Unload then previous.Unload() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local libraryModule: any = RS:WaitForChild("library")
local loaded, Library = pcall(require, libraryModule)
assert(loaded, Library)
local deadline = os.clock() + 15
while not Library.Loaded and os.clock() < deadline do task.wait(.1) end
assert(Library.Loaded, "Game is still loading")

local Reborn = loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)))()
local Config = {
    AutoThrow = true, AutoShoot = true, Lead = true, Radius = 150,
    Highlights = true, Names = true, ThreatsOnly = false,
    TurnAlerts = true, KnifeWarnings = true, ArenaLight = false,
    FPS = false, AutoRewards = false,
}
local Defaults = table.clone(Config)
if saved then
    for key, value in pairs(saved) do
        if typeof(value) == typeof(Config[key]) then Config[key] = value end
    end
end

local State = {
    Gun = false, Potato = false, Goose = false, Vote = false,
    Busy = false, RewardBusy = false, LastAction = 0, LastWarning = 0, RewardRetry = 0,
    ThrowBusy = false, ThrowAfter = 0, Throws = 0, ThrowTarget = "", ShotId = nil, ShotUntil = 0,
    HitRequests = 0, LastHit = "",
    GunShots = 0, GunAccepted = 0, GunTarget = "",
    Errors = 0, LastError = "", Samples = 0, MaxScanMs = 0,
}
local Running = true
local Window
local Connections = {}
local Entries = {}
local Chairs = {}
local ActivePlayers = {}
local Incoming = {}
local Controls = {}
local Effects = setmetatable({}, {__mode = "k"})
local EffectQueue = {}
local EffectCursor = 1
local QualityGeneration = 0
local Light
local CurrentTarget
local Motion = setmetatable({}, {__mode = "k"})
local MarkerPosition
local MarkerVelocity = Vector3.zero
local MarkerSeen = 0
local MarkerSelectAt = 0
local LastBlade
local LastMode
local ModeLabel
local TurnLabel
local RewardLabel
local KNIFE_SPEED = 135

local function connect(signal, fn)
    local c = signal:Connect(fn)
    Connections[#Connections + 1] = c
    return c
end

local function protected(fn, ...)
    local ok, result = xpcall(fn, function(err)
        State.LastErrorTrace = debug.traceback(tostring(err), 2)
        return err
    end, ...)
    if not ok then
        State.Errors += 1
        State.LastError = tostring(result)
    end
    return ok, result
end

local function notify(title, description)
    if Running and Window then
        Window:Notify({Title = title, Description = description or "", Duration = 2.5, Type = "info"})
    end
end

local function finiteVector(v)
    return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z
        and math.abs(v.X) < 1e8 and math.abs(v.Y) < 1e8 and math.abs(v.Z) < 1e8
end

local function intercept(origin, position, velocity, speed)
    local delta = position - origin
    local a = velocity:Dot(velocity) - speed * speed
    local b = 2 * delta:Dot(velocity)
    local c = delta:Dot(delta)
    if c < 1e-8 then return 0 end
    if math.abs(a) < 1e-6 then
        local t = math.abs(b) > 1e-6 and -c / b or -1
        return t > 0 and t <= 5 and t or nil
    end
    local discriminant = b * b - 4 * a * c
    if discriminant < 0 then return nil end
    local root = math.sqrt(discriminant)
    local t1, t2 = (-b - root) / (2 * a), (-b + root) / (2 * a)
    local t = math.huge
    if t1 > 0 then t = t1 end
    if t2 > 0 then t = math.min(t, t2) end
    return t <= 5 and t or nil
end

local function closestApproach(relative, velocity, horizon)
    local length = velocity:Dot(velocity)
    local t = length > 1e-8 and math.clamp(-relative:Dot(velocity) / length, 0, horizon) or 0
    return (relative + velocity * t).Magnitude, t
end

local function smoothPoint(position, velocity, goal, dt, rate)
    local offset = position - goal
    local term = (velocity + offset * rate) * dt
    local decay = math.exp(-rate * dt)
    return goal + (offset + term) * decay, (velocity - term * rate) * decay
end

local function estimateMotion(previousSample, position, reported, now, grounded)
    if not finiteVector(reported) or reported.Magnitude > 300 then reported = Vector3.zero end
    local dt = previousSample and now - previousSample.Time or 0
    local velocity, measured, acceleration = reported, reported, Vector3.zero
    local reset = not previousSample or dt <= 0 or dt > .3
        or (position - previousSample.Position).Magnitude > math.max(10, dt * 180)
    if not reset then
        local raw = (position - previousSample.Position) / dt
        if reported.Magnitude > 1 and (raw - reported).Magnitude > 40 then raw = reported end
        measured = previousSample.Measured:Lerp(raw, 1 - math.exp(-24 * dt))
        local changed = (reported - previousSample.Reported).Magnitude > 6
        local stopped = reported.Magnitude < .5 and previousSample.Reported.Magnitude > 3
        if stopped then velocity = Vector3.zero
        elseif changed then velocity = reported
        elseif reported.Magnitude < .1 then velocity = measured
        else velocity = reported:Lerp(measured, .18) end
        if not changed and not stopped then
            velocity = previousSample.Velocity:Lerp(velocity, 1 - math.exp(-36 * dt))
        end
        if stopped then measured = Vector3.zero end
        local delta = (velocity - previousSample.Velocity) * Vector3.new(1, 0, 1) / dt
        if delta.Magnitude > 60 then delta = delta.Unit * 60 end
        if not stopped and delta:Dot(previousSample.Acceleration) > 0 then
            acceleration = previousSample.Acceleration:Lerp(delta, 1 - math.exp(-18 * dt))
        end
        if previousSample.Acceleration.Magnitude < .1 and delta.Magnitude > .1 and not stopped then acceleration = delta * .25 end
    end
    if grounded then velocity = Vector3.new(velocity.X, 0, velocity.Z) end
    return {Time = now, Position = position, Reported = reported, Velocity = velocity,
        Measured = measured, Acceleration = acceleration, Grounded = grounded,
        GroundY = not reset and previousSample.GroundY or nil,
        GroundAt = not reset and previousSample.GroundAt or 0}
end

local function futurePosition(position, velocity, acceleration, airborne, gravity, floorY, t)
    local bendTime = math.min(t, .12)
    local horizontal = position + velocity * Vector3.new(1, 0, 1) * t
        + acceleration * (.5 * bendTime * bendTime)
    local y = airborne and position.Y + velocity.Y * t - .5 * gravity * t * t or position.Y
    if airborne and floorY then y = math.max(floorY, y) end
    return Vector3.new(horizontal.X, y, horizontal.Z)
end

local function trajectoryIntercept(origin, position, velocity, acceleration, airborne, gravity, floorY, speed)
    local t = intercept(origin, position, velocity, speed) or (position - origin).Magnitude / speed
    if t > 5 then return nil end
    local point
    for _ = 1, 8 do
        point = futurePosition(position, velocity, acceleration, airborne, gravity, floorY, t)
        local nextTime = (point - origin).Magnitude / speed
        if nextTime > 5 then return nil end
        if math.abs(nextTime - t) < .00005 then return point, nextTime end
        t = nextTime
    end
    local low, high = 0, 5
    local endPoint = futurePosition(position, velocity, acceleration, airborne, gravity, floorY, high)
    if (endPoint - origin).Magnitude > speed * high then return nil end
    for _ = 1, 20 do
        t = (low + high) * .5
        point = futurePosition(position, velocity, acceleration, airborne, gravity, floorY, t)
        if (point - origin).Magnitude > speed * t then low = t else high = t end
    end
    t = (low + high) * .5
    return futurePosition(position, velocity, acceleration, airborne, gravity, floorY, t), t
end

local function rewardIndex(rewards, info)
    if type(rewards) ~= "table" or type(info) ~= "table" then return nil end
    local nextIndex = (tonumber(rewards.claimed) or 0) + 1
    local entry = info[nextIndex]
    if entry and type(entry.time) == "number" and (tonumber(rewards.time) or 0) >= entry.time then
        return nextIndex
    end
    return nil
end

local function mode()
    local value = Library.cache.get("gamemode")
    return type(value) == "string" and value ~= "" and value or "Intermission"
end

local function living(player)
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    return char and char.Parent == workspace and hum and hum.Health > 0
        and root and root:IsA("BasePart") and not char:FindFirstChildOfClass("ForceField")
end

local function blade(player)
    local char = player.Character
    local pack = player:FindFirstChildOfClass("Backpack")
    return (char and char:FindFirstChild("Blade")) or (pack and pack:FindFirstChild("Blade"))
end

local function friendly(player)
    local ownColor = Library.cache.get({"teamcolors", LocalPlayer.UserId})
    local theirColor = Library.cache.get({"teamcolors", player.UserId})
    if typeof(ownColor) == "Color3" and typeof(theirColor) == "Color3" then return ownColor == theirColor end
    return not LocalPlayer.Neutral and not player.Neutral and LocalPlayer.Team ~= nil
        and LocalPlayer.Team == player.Team
end

local function gunHolder(player)
    local holder = workspace:FindFirstChild("gunhold")
    return holder and holder:FindFirstChild(player.Name) ~= nil
end

local function usableTarget(player, knife)
    if player == LocalPlayer or friendly(player) or not living(player) then return false end
    local char = player.Character
    if knife then
        return not char:GetAttribute("seated") and not char:FindFirstChildOfClass("Humanoid").Sit
            and (blade(player) ~= nil or not not char:GetAttribute("kt"))
    end
    return Chairs[player.Name] ~= nil or gunHolder(player)
end

local function cursorPosition()
    local camera = workspace.CurrentCamera
    local screen = LocalPlayer.PlayerGui:FindFirstChild("ScreenGui")
    local cross = screen and screen:FindFirstChild("cross")
    local point = cross and cross:FindFirstChild("point")
    if cross and cross.Visible and point and point:IsA("GuiObject") then
        return point.AbsolutePosition, true
    end
    if UIS.PreferredInput == Enum.PreferredInput.Gamepad then
        return camera.ViewportSize / 2, false
    end
    return UIS:GetMouseLocation(), false
end

local function clearPath(origin, position, target)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignores = {LocalPlayer.Character}
    local ignore = workspace:FindFirstChild("ignore__")
    if ignore then ignores[#ignores + 1] = ignore end
    params.FilterDescendantsInstances = ignores
    local delta = position - origin
    local hit = workspace:Raycast(origin, delta, params)
    return not hit or hit.Instance:IsDescendantOf(target.Character)
end

local function groundHeight(player, root, sample, position)
    local now = os.clock()
    local char = player.Character
    local hum = char:FindFirstChildOfClass("Humanoid")
    local leg = char:FindFirstChild("Left Leg")
    local height = root.Size.Y * .5 + hum.HipHeight + (leg and leg:IsA("BasePart") and leg.Size.Y or 0)
    local filter = {}
    for _, active in ipairs(ActivePlayers) do if active.Character then filter[#filter + 1] = active.Character end end
    local ignore = workspace:FindFirstChild("ignore__")
    if ignore then filter[#filter + 1] = ignore end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = filter
    local start = Vector3.new(position.X, root.Position.Y + 3, position.Z)
    local hit = workspace:Raycast(start, Vector3.new(0, -100, 0), params)
    sample.GroundY = hit and hit.Position.Y + height or nil
    sample.GroundAt = now
    return sample.GroundY
end

local function sampleMotion(now)
    for _, player in ipairs(ActivePlayers) do
        if living(player) then
            local char = player.Character
            local root = char:FindFirstChild("HumanoidRootPart")
            local hum = char:FindFirstChildOfClass("Humanoid")
            local old = Motion[player]
            if old and old.Root ~= root then old = nil end
            if not old or now - old.Time >= 1 / 120 then
                local reported = root.AssemblyLinearVelocity
                local grounded = hum.FloorMaterial ~= Enum.Material.Air and math.abs(reported.Y) < 8
                    and hum:GetState() ~= Enum.HumanoidStateType.Jumping
                local sample = estimateMotion(old, root.Position, reported, now, grounded)
                sample.Root = root
                if grounded then sample.GroundY = root.Position.Y; sample.GroundAt = now end
                Motion[player] = sample
            end
        else Motion[player] = nil end
    end
end

local function leadPoint(player, origin, release)
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local torso = char and (char:FindFirstChild("Torso") or root)
    if not root or not torso or not root:IsA("BasePart") or not torso:IsA("BasePart") then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local sample = Motion[player]
    if not sample or sample.Root ~= root or os.clock() - sample.Time > .2 then
        local grounded = hum.FloorMaterial ~= Enum.Material.Air and math.abs(root.AssemblyLinearVelocity.Y) < 8
        sample = estimateMotion(nil, root.Position, root.AssemblyLinearVelocity, os.clock(), grounded)
        sample.Root = root
        Motion[player] = sample
    end
    local velocity, acceleration = sample.Velocity, sample.Acceleration
    local fresh = root.AssemblyLinearVelocity
    if finiteVector(fresh) and fresh.Magnitude < 300 and (fresh - sample.Reported).Magnitude > 6 then
        velocity, acceleration = fresh, Vector3.zero
    end
    local airborne = not sample.Grounded
    local floorY = sample.GroundY and sample.GroundY + torso.Position.Y - root.Position.Y
    if release or airborne and (not floorY or os.clock() - sample.GroundAt > .12) then
        local guessTime = (torso.Position - origin).Magnitude / KNIFE_SPEED
        local guess = torso.Position + velocity * Vector3.new(1, 0, 1) * guessTime
        local ground = groundHeight(player, root, sample, guess)
        floorY = ground and ground + torso.Position.Y - root.Position.Y
    end
    if floorY and floorY < torso.Position.Y - .8 then airborne = true end
    local point = trajectoryIntercept(origin, torso.Position, velocity, acceleration, airborne, workspace.Gravity, floorY, KNIFE_SPEED)
    return point
end

local function selectTarget(knife)
    local camera = workspace.CurrentCamera
    if not camera or not living(LocalPlayer) then return nil end
    local cursor, screenPoint = cursorPosition()
    local ownBlade = blade(LocalPlayer)
    local handle = ownBlade and ownBlade:FindFirstChild("Handle")
    local origin = handle and handle:IsA("BasePart") and handle.Position or camera.CFrame.Position
    local candidates = {}
    for _, player in ipairs(ActivePlayers) do
        if usableTarget(player, knife) then
            local char = player.Character
            local torso = char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
            if torso and torso:IsA("BasePart") then
                local position = knife and leadPoint(player, origin) or torso.Position
                if position then
                    local screen, visible
                    if screenPoint then screen, visible = camera:WorldToScreenPoint(torso.Position)
                    else screen, visible = camera:WorldToViewportPoint(torso.Position) end
                    local distance = (Vector2.new(screen.X, screen.Y) - cursor).Magnitude
                    if visible and distance <= Config.Radius * (CurrentTarget == player and 1.15 or 1) then
                        candidates[#candidates + 1] = {Player = player, Position = position, Score = distance * (CurrentTarget == player and .85 or 1)}
                    end
                end
            end
        end
    end
    table.sort(candidates, function(a, b) return a.Score < b.Score end)
    for _, candidate in ipairs(candidates) do
        if not knife or clearPath(origin, candidate.Position, candidate.Player) then
            return candidate.Player, candidate.Position
        end
    end
    return nil
end

local function ownKnife()
    local char = LocalPlayer.Character
    return living(LocalPlayer) and char:FindFirstChild("Blade") and not char:GetAttribute("seated")
end

local function nearestTarget(origin, release)
    local nearest, position, best = nil, nil, math.huge
    for _, player in ipairs(ActivePlayers) do
        if usableTarget(player, true) then
            local root = player.Character:FindFirstChild("HumanoidRootPart")
            local distance = (root.Position - origin).Magnitude
            if distance < best then
                local point = leadPoint(player, origin, release)
                if point and clearPath(origin, point, player) then
                    nearest, position, best = player, point, distance
                end
            end
        end
    end
    return nearest, position
end

local function autoThrowStep()
    if not Config.AutoThrow or State.ThrowBusy or UIS:GetFocusedTextBox()
        or not living(LocalPlayer) or LocalPlayer.Character:GetAttribute("seated")
        or Library.cache.get("stabonly") or os.clock() < State.ThrowAfter then return end
    if UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
    if State.ShotId and os.clock() < State.ShotUntil and not Library.knife.landed[State.ShotId] then return end
    local tool = blade(LocalPlayer)
    if not tool or not tool:IsA("Tool") then return end
    local handle = tool:FindFirstChild("Handle")
    local remote = tool:FindFirstChild("RemoteEvent")
    if not handle or not handle:IsA("BasePart") or not remote or not remote:IsA("RemoteEvent") then return end
    if handle:FindFirstChild("deathbeam") then return end
    local target = nearestTarget(handle.Position)
    if not target then return end
    local char = LocalPlayer.Character
    if tool.Parent ~= char then
        char:FindFirstChildOfClass("Humanoid"):EquipTool(tool)
        State.ThrowAfter = os.clock() + .2
        return
    end
    State.ThrowBusy = true
    local throwMode = mode()
    local previousShot = State.ShotId
    local id = Library.functions.generateuid()
    local ok = protected(function() remote:FireServer("hold", {attackID = id}) end)
    if not ok then State.ThrowBusy = false; State.ThrowAfter = os.clock() + 1; return end
    task.delay(.5, function()
        local success = protected(function()
            if not Running or not Config.AutoThrow or not living(LocalPlayer) or LocalPlayer.Character ~= char
                or tool.Parent ~= char or char:GetAttribute("seated") or Library.cache.get("stabonly")
                or mode() ~= throwMode or State.ShotId ~= previousShot
                or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
            local player, point = nearestTarget(handle.Position, true)
            if not player or not point then return end
            local origin = handle.Position
            State.ShotId = id
            State.ShotUntil = os.clock() + 5.2
            State.ThrowAfter = os.clock() + .65
            State.Throws += 1
            State.ThrowTarget = player.Name
            Library.signal.fire("new knife", {
                start = origin, target = point, player = LocalPlayer, attackID = id, handle = handle,
                damageRequest = function(packet)
                    State.HitRequests += 1
                    State.LastHit = packet.char and packet.char.Name or ""
                    Library.network.send("plz stawp hacking meh remotes ._.", Library.cache.get("damage_remote"), packet)
                end,
            })
            remote:FireServer("blade_event", {releaseType = "server", st = Library.tick(), start = origin, target = point, attackID = id})
        end)
        State.ThrowBusy = false
        if not success then State.ThrowAfter = os.clock() + 1 end
    end)
end

local function shootGun(target, shield)
    if not Running or State.Busy or not State.Gun or not living(LocalPlayer)
        or not usableTarget(target, false) or os.clock() - State.LastAction < 1 then return false end
    if mode() == "Gunslinger" and not gunHolder(target) then return false end
    State.LastAction = os.clock()
    State.Busy = true
    State.Gun = mode() == "Last Shot"
    State.GunShots += 1
    State.GunTarget = target.Name
    task.spawn(function()
        local ok, accepted = protected(Library.network.get, "gun kill", target, shield == true)
        if ok and accepted then State.GunAccepted += 1 end
        State.Busy = false
    end)
    return true
end

local function nearestGunTarget()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local nearest, distance = nil, math.huge
    for _, player in ipairs(ActivePlayers) do
        if usableTarget(player, false) and gunHolder(player)
            and not Library.ignore:FindFirstChild("e" .. tostring(player.UserId)) then
            local targetRoot = player.Character:FindFirstChild("HumanoidRootPart")
            local gap = (targetRoot.Position - root.Position).Magnitude
            if gap < distance then nearest, distance = player, gap end
        end
    end
    return nearest
end

local function autoShootStep()
    if not Running or not Config.AutoShoot or mode() ~= "Gunslinger" or not State.Gun
        or State.Busy or State.Potato or State.Goose or UIS:GetFocusedTextBox()
        or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or not living(LocalPlayer)
        or os.clock() - State.LastAction < 1 then return end
    local target = nearestGunTarget()
    if target then shootGun(target, false) end
end

local function quickAction()
    if not Running or State.Busy or UIS:GetFocusedTextBox() or not living(LocalPlayer) then return end
    if not State.Gun and not State.Potato and not State.Goose then return end
    if os.clock() - State.LastAction < 1 then return end
    local target = selectTarget(false)
    if not target then return end
    local shield = false
    if State.Gun and mode() == "Pillars" then
        local chair = Chairs[target.Name]
        local part = chair and chair:FindFirstChild("shield", true)
        if not part or not part.Parent or part.Parent:GetAttribute("xen") then return end
        shield = true
    end
    if not State.Potato and not State.Goose then shootGun(target, shield); return end
    State.LastAction = os.clock()
    State.Busy = true
    if State.Potato then
        State.Potato = false
        protected(Library.network.send, "toss", target)
        State.Busy = false
    elseif State.Goose then
        State.Goose = false
        protected(Library.network.send, "goose", target)
        State.Busy = false
    end
end

local Folder = Instance.new("Folder")
Folder.Name = "BP2Visuals"
Folder.Parent = workspace
local Marker = Instance.new("Part")
Marker.Name = "Lead"
Marker.Size = Vector3.new(.35, .35, .35)
Marker.Anchored = true
Marker.CanCollide = false
Marker.CanTouch = false
Marker.CanQuery = false
Marker.Transparency = 1
Marker.Parent = Folder
local MarkerGui = Instance.new("BillboardGui")
MarkerGui.Size = UDim2.fromOffset(16, 16)
MarkerGui.AlwaysOnTop = true
MarkerGui.Adornee = Marker
MarkerGui.Enabled = false
MarkerGui.Parent = Folder
local Ring = Instance.new("Frame")
Ring.Size = UDim2.fromScale(1, 1)
Ring.BackgroundTransparency = 1
Ring.Parent = MarkerGui
local Corner = Instance.new("UICorner")
Corner.CornerRadius = UDim.new(1, 0)
Corner.Parent = Ring
local Stroke = Instance.new("UIStroke")
Stroke.Thickness = 2
Stroke.Color = Color3.fromRGB(255, 211, 93)
Stroke.Parent = Ring

local function entryFor(player)
    local entry = Entries[player]
    if entry then return entry end
    local highlight = Instance.new("Highlight")
    highlight.FillTransparency = .86
    highlight.OutlineTransparency = .15
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Enabled = false
    highlight.Parent = Folder
    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromOffset(230, 35)
    gui.StudsOffset = Vector3.new(0, 2.5, 0)
    gui.AlwaysOnTop = true
    gui.MaxDistance = 400
    gui.Enabled = false
    gui.Parent = Folder
    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.TextSize = 12
    label.TextStrokeTransparency = .3
    label.Parent = gui
    entry = {Highlight = highlight, Gui = gui, Label = label}
    Entries[player] = entry
    return entry
end

local function updatePlayers()
    table.clear(Chairs)
    local chairs = workspace:FindFirstChild("chairs")
    if chairs then
        for _, chair in ipairs(chairs:GetChildren()) do
            local value = chair:FindFirstChild("Value")
            if value and value:IsA("StringValue") and value.Value ~= "" then Chairs[value.Value] = chair end
        end
    end
    ActivePlayers = Players:GetPlayers()
    for _, player in ipairs(ActivePlayers) do
        if player ~= LocalPlayer then
            local entry = entryFor(player)
            local char = player.Character
            local holder, hasBlade = gunHolder(player), blade(player) ~= nil
            local active = living(player) and (Chairs[player.Name] or holder or hasBlade)
            local show = active and (not Config.ThreatsOnly or holder or hasBlade)
            local color = friendly(player) and Color3.fromRGB(93, 207, 155)
                or holder and Color3.fromRGB(255, 177, 64)
                or hasBlade and Color3.fromRGB(255, 93, 106)
                or Color3.fromRGB(184, 203, 229)
            entry.Highlight.Adornee = char
            entry.Highlight.Enabled = Config.Highlights and not not show
            entry.Highlight.FillColor = color
            entry.Highlight.OutlineColor = color
            entry.Gui.Adornee = char and char:FindFirstChild("Head")
            entry.Gui.Enabled = Config.Names and not not show
            entry.Label.TextColor3 = color
            entry.Label.Text = player.DisplayName .. (holder and " | Gun" or hasBlade and " | Knife" or "")
        end
    end
    local own = blade(LocalPlayer)
    if own and own ~= LastBlade and living(LocalPlayer) and Config.TurnAlerts then
        notify("Knife ready")
    end
    LastBlade = own
end

local function setProperty(object, key, value)
    local values = Effects[object]
    if not values then values = {}; Effects[object] = values end
    if values[key] == nil then values[key] = {Before = object[key], Applied = value} end
    object[key] = value
end

local function reduceEffect(object)
    if not Config.FPS or not object.Parent then return end
    if object:IsDescendantOf(Folder) then return end
    if object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam") then
        setProperty(object, "Enabled", false)
    elseif object:IsA("BloomEffect") or object:IsA("DepthOfFieldEffect") or object:IsA("SunRaysEffect") then
        setProperty(object, "Enabled", false)
    end
end

local function restoreEffects()
    for object, properties in pairs(Effects) do
        if object.Parent then
            for key, record in pairs(properties) do
                pcall(function()
                    if object[key] == record.Applied then object[key] = record.Before end
                end)
            end
        end
    end
    table.clear(Effects)
    table.clear(EffectQueue)
    EffectCursor = 1
end

local function setFPS(enabled)
    Config.FPS = enabled
    QualityGeneration += 1
    restoreEffects()
    if not enabled then return end
    setProperty(Lighting, "GlobalShadows", false)
    local generation = QualityGeneration
    task.spawn(function()
        for _, root in ipairs({workspace, Lighting}) do
            for i, object in ipairs(root:GetDescendants()) do
                if not Running or generation ~= QualityGeneration then return end
                reduceEffect(object)
                if i % 150 == 0 then task.wait() end
            end
        end
    end)
end

local function updateLight()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not Config.ArenaLight or not root then
        if Light then Light:Destroy(); Light = nil end
        return
    end
    if not Light or Light.Parent ~= root then
        if Light then Light:Destroy() end
        Light = Instance.new("PointLight")
        Light.Name = "BP2Fill"
        Light.Range = 55
        Light.Brightness = 1.3
        Light.Shadows = false
        Light.Color = Color3.fromRGB(222, 235, 255)
        Light.Parent = root
    end
end

local function claimReward()
    if State.RewardBusy or not Running or os.clock() < State.RewardRetry then return end
    local save = Library.saves.get()
    local index = save and rewardIndex(save.playtimerewards, Library.directory.playtime.info)
    if not index then return end
    State.RewardRetry = os.clock() + 5
    State.RewardBusy = true
    task.spawn(function()
        protected(Library.network.get, "playtime", index)
        State.RewardBusy = false
    end)
end

local function resetTurn()
    State.Gun, State.Potato, State.Goose, State.Vote = false, false, false, false
    State.ShotId, State.ShotUntil = nil, 0
    State.ThrowAfter = os.clock() + .2
    CurrentTarget = nil
    table.clear(Incoming)
end

local function observe(name, packet)
    if name == "gun give" then
        local fresh = not State.Gun
        State.Gun = true
        if fresh and Config.TurnAlerts then
            notify("Your gun turn", Config.AutoShoot and mode() == "Gunslinger" and "Auto shoot ready" or "E uses the player nearest your cursor")
        end
    elseif name == "disable point" or name == "nopoint" then State.Gun = false
    elseif name == "givepotato" then
        if not State.Potato and Config.TurnAlerts then notify("You have the potato", "E passes it to the player nearest your cursor") end
        State.Potato = true
    elseif name == "takepotato" then State.Potato = false
    elseif name == "goose" then
        State.Goose = true
        if Config.TurnAlerts then notify("Choose a player", "E selects the player nearest your cursor") end
    elseif name == "nogoose" then State.Goose = false
    elseif name == "vote" then
        if not State.Vote and Config.TurnAlerts then notify("Voting open") end
        State.Vote = true
    elseif name == "no vote" then State.Vote = false
    elseif name == "results" then resetTurn()
    elseif name == "throw knife" and type(packet) == "table" and packet.player ~= LocalPlayer
        and finiteVector(packet.start) and finiteVector(packet.target) then
        local delta = packet.target - packet.start
        if delta.Magnitude > .01 then
            if #Incoming >= 32 then table.remove(Incoming, 1) end
            Incoming[#Incoming + 1] = {Origin = packet.start, Velocity = delta.Unit * KNIFE_SPEED, Since = os.clock()}
        end
    end
end

local function warningStep()
    local now = os.clock()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    for i = #Incoming, 1, -1 do
        local shot = Incoming[i]
        local elapsed = now - shot.Since
        if elapsed > 5 then table.remove(Incoming, i)
        elseif Config.KnifeWarnings and root and root:IsA("BasePart") and ownKnife() then
            local position = shot.Origin + shot.Velocity * elapsed
            local gap, time = closestApproach(position - root.Position, shot.Velocity - root.AssemblyLinearVelocity, .65)
            if gap < 3.2 and time > .025 and now - State.LastWarning > 1.3
                and clearPath(position, root.Position, LocalPlayer) then
                State.LastWarning = now
                notify("Incoming knife", string.format("%.1fs", time))
            end
        end
    end
end

local function render(dt)
    local camera = workspace.CurrentCamera
    if not Running or not camera then return end
    local valid = ownKnife() and not UIS:GetFocusedTextBox() and camera.CameraType ~= Enum.CameraType.Scriptable
    if not valid or not Config.Lead then
        CurrentTarget = nil
        MarkerPosition = nil
        MarkerVelocity = Vector3.zero
        MarkerGui.Enabled = false
        return
    end
    local tool = blade(LocalPlayer)
    local handle = tool and tool:FindFirstChild("Handle")
    local origin = handle and handle:IsA("BasePart") and handle.Position or camera.CFrame.Position
    local now = os.clock()
    if now >= MarkerSelectAt or not CurrentTarget or not usableTarget(CurrentTarget, true) then
        CurrentTarget = nearestTarget(origin)
        MarkerSelectAt = now + .05
    end
    local position = CurrentTarget and leadPoint(CurrentTarget, origin)
    if position then
        MarkerSeen = now
        if not MarkerPosition then MarkerPosition = position; MarkerVelocity = Vector3.zero end
        MarkerPosition, MarkerVelocity = smoothPoint(MarkerPosition, MarkerVelocity, position, math.clamp(dt, 0, .25), 45)
        Marker.Position = MarkerPosition
        Stroke.Transparency = 0
        MarkerGui.Enabled = true
    else
        local age = now - MarkerSeen
        MarkerGui.Enabled = MarkerPosition ~= nil and age < .12
        Stroke.Transparency = math.clamp(age / .12, 0, 1)
        if age >= .12 then MarkerPosition = nil; MarkerVelocity = Vector3.zero end
    end
end

local Unload
Window = Reborn:CreateWindow({Title = "Breaking Point 2", Size = Vector2.new(580, 390), AutoScale = true, ToggleKey = "K"})
local Combat = Window:Tab("Play", "crosshair")
local Visuals = Window:Tab("Visuals", "eye")
local Settings = Window:Tab("Settings", "settings")
for _, tab in ipairs({Combat, Visuals, Settings}) do tab:SetColumns(2) end

local function toggle(section, text, key, changed)
    local control = section:Toggle({Text = text, Value = Config[key], Flag = key, Callback = function(value)
        Config[key] = value
        if changed then changed(value) end
    end})
    Controls[key] = control
    return control
end

local Aim = Combat:Section("Knife")
toggle(Aim, "Auto throw", "AutoThrow")
toggle(Aim, "Lead marker", "Lead")
local Turn = Combat:Section("Your turn")
toggle(Turn, "Auto shoot", "AutoShoot"):SetTooltip("Gunslinger")
toggle(Turn, "Turn alerts", "TurnAlerts")
toggle(Turn, "Knife warning", "KnifeWarnings")
Turn:Keybind({Text = "Use turn", Value = "E", Mode = "Always", MobileButton = true, MobileLabel = "Use turn", Callback = quickAction})
Turn:Slider({Text = "Target radius", Min = 40, Max = 300, Value = Config.Radius, Suffix = "px", Flag = "Radius", Callback = function(v) Config.Radius = v end})
ModeLabel = Turn:Paragraph("Waiting")
TurnLabel = Turn:Paragraph("Waiting for your turn")

local PlayersSection = Visuals:Section("Players")
toggle(PlayersSection, "Highlights", "Highlights")
toggle(PlayersSection, "Names and weapons", "Names")
toggle(PlayersSection, "Armed players only", "ThreatsOnly")
local Arena = Visuals:Section("Arena")
toggle(Arena, "Arena light", "ArenaLight", updateLight)
toggle(Arena, "FPS mode", "FPS", setFPS)

local Rewards = Settings:Section("Rewards")
toggle(Rewards, "Claim ready rewards", "AutoRewards")
RewardLabel = Rewards:Paragraph("Checking rewards")
Rewards:Button({Text = "Claim now", Callback = claimReward})
local Preferences = Settings:Section("Preferences")
Preferences:Keybind({Text = "Toggle window", Value = "K", Mode = "Always", MobileButton = false, Callback = function() Window:Toggle() end})
Preferences:Button({Text = "Save settings", Callback = function() Window:SaveConfig("default") end})
Preferences:Button({Text = "Load settings", Callback = function()
    local values = Window:LoadConfig("default")
    if values then
        for key, value in pairs(values) do if typeof(value) == typeof(Config[key]) then Config[key] = value end end
        setFPS(Config.FPS)
        updateLight()
    end
end})
Preferences:Button({Text = "Reset settings", Callback = function()
    for key, value in pairs(Defaults) do Config[key] = value end
    Window:SetConfig(Defaults)
    setFPS(false)
    updateLight()
end})
Preferences:Button({Text = "Unload", Callback = function() if Unload then Unload() end end})

connect(RS.network.RemoteEvent.OnClientEvent, function(name, packet)
    if Running then protected(observe, name, packet) end
end)
connect(LocalPlayer.CharacterAdded, function() resetTurn(); LastBlade = nil end)
local modeConnection = Library.cache.changed("gamemode", function()
    resetTurn()
    LastMode = mode()
end)
if modeConnection then Connections[#Connections + 1] = modeConnection end
connect(Library.signal.fired("new knife"), function(packet)
    if type(packet) == "table" and packet.player == LocalPlayer then
        State.ShotId = packet.attackID
        State.ShotUntil = os.clock() + 5.2
        State.ThrowAfter = os.clock() + .65
    end
end)
connect(Players.PlayerRemoving, function(player)
    Motion[player] = nil
    local entry = Entries[player]
    if entry then entry.Highlight:Destroy(); entry.Gui:Destroy(); Entries[player] = nil end
    if CurrentTarget == player then CurrentTarget = nil end
end)
for _, root in ipairs({workspace, Lighting}) do
    connect(root.DescendantAdded, function(object)
        if Config.FPS and (object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam") or object:IsA("PostEffect")) then
            EffectQueue[#EffectQueue + 1] = object
        end
    end)
end

local scanAccumulator, slowAccumulator = 0, 0
connect(RunService.Heartbeat, function(dt)
    if not Running then return end
    scanAccumulator += dt
    slowAccumulator += dt
    if Config.AutoThrow or Config.Lead then protected(sampleMotion, os.clock()) end
    if scanAccumulator >= .15 then
        scanAccumulator = 0
        local start = os.clock()
        protected(updatePlayers)
        protected(autoThrowStep)
        protected(autoShootStep)
        protected(warningStep)
        for _ = 1, 40 do
            local object = EffectQueue[EffectCursor]
            if not object then break end
            EffectCursor += 1
            protected(reduceEffect, object)
        end
        if EffectCursor > #EffectQueue then table.clear(EffectQueue); EffectCursor = 1 end
        State.Samples += 1
        State.MaxScanMs = math.max(State.MaxScanMs, (os.clock() - start) * 1000)
    end
    if slowAccumulator >= 1 then
        slowAccumulator = 0
        protected(function()
            local currentMode = mode()
            if currentMode ~= LastMode then resetTurn(); LastMode = currentMode end
            ModeLabel:Set(currentMode)
            TurnLabel:Set(State.Potato and "Pass the potato | E" or State.Goose and "Choose a player | E" or State.Gun and "Gun ready | E" or ownKnife() and "Knife ready" or State.Vote and "Voting open" or "Waiting for your turn")
            updateLight()
            local save = Library.saves.get()
            local rewards = save and save.playtimerewards
            local info = Library.directory.playtime.info
            local ready = rewards and rewardIndex(rewards, info)
            local nextReward = rewards and info[(tonumber(rewards.claimed) or 0) + 1]
            RewardLabel:Set(ready and "Reward ready" or nextReward and string.format("Next reward | %dm %02ds", math.floor(math.max(0, nextReward.time - rewards.time) / 60), math.floor(math.max(0, nextReward.time - rewards.time) % 60)) or "All rewards claimed")
            if Config.AutoRewards and ready then claimReward() end
        end)
    end
end)
RunService:BindToRenderStep("BP2Aim", Enum.RenderPriority.Camera.Value + 2, function(dt)
    if Running then protected(render, dt) end
end)

Unload = function()
    if not Running then return end
    Running = false
    QualityGeneration += 1
    RunService:UnbindFromRenderStep("BP2Aim")
    for _, connection in ipairs(Connections) do connection:Disconnect() end
    restoreEffects()
    if Light then Light:Destroy(); Light = nil end
    Folder:Destroy()
    Reborn:Unload()
    _G.BP2 = nil
end
local reloadState = rawget(getfenv(), "STATE")
if reloadState and reloadState.onCleanup then reloadState.onCleanup(Unload) end

_G.BP2 = {
    Build = "1.2", Config = Config, State = State, Unload = Unload,
    Actions = {UseTurn = quickAction, ClaimReward = claimReward, SetFPS = setFPS},
    Helpers = {Intercept = intercept, ClosestApproach = closestApproach, RewardIndex = rewardIndex, UsableTarget = usableTarget,
        EstimateMotion = estimateMotion, FuturePosition = futurePosition, TrajectoryIntercept = trajectoryIntercept, SmoothPoint = smoothPoint},
    Diagnostics = function()
        local entries = 0
        for _ in pairs(Entries) do entries += 1 end
        return {Mode = mode(), Errors = State.Errors, LastError = State.LastError, Entries = entries,
            Samples = State.Samples, MaxScanMs = State.MaxScanMs, Gun = State.Gun, Potato = State.Potato,
            Target = CurrentTarget and CurrentTarget.Name or nil, KnifeSpeed = KNIFE_SPEED,
            Throws = State.Throws, ThrowTarget = State.ThrowTarget, ThrowBusy = State.ThrowBusy,
            HitRequests = State.HitRequests, LastHit = State.LastHit,
            GunShots = State.GunShots, GunAccepted = State.GunAccepted, GunTarget = State.GunTarget}
    end,
}
LastMode = mode()
updatePlayers()
if mode() == "Gunslinger" and gunHolder(LocalPlayer) then State.Gun = true end
updateLight()
if Config.FPS then setFPS(true) end
