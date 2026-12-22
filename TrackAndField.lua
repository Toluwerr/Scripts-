local reloadState = ...
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local VIM = game:GetService("VirtualInputManager")
local player = Players.LocalPlayer
local env = getgenv()
if env.TrackFieldV1 then env.TrackFieldV1.destroy() end
if game.PlaceId ~= 110449313866466 then return end

local configPath = "track-field-v1.json"

local function loadOptions()
    local options = {
        run = true,
        holdRun = false,
        pacing = true,
        start = true,
        hurdles = true,
        longJump = true,
        javelin = true,
        highJump = true,
        vault = true,
        effects = true,
        turnAlerts = true,
    }

    local ok, err = pcall(function()
        if not isfile(configPath) then return end
        local data = HttpService:JSONDecode(readfile(configPath))
        if type(data) ~= "table" then
            error("Expected a configuration table")
        end
        for key, default in pairs(options) do
            if type(data[key]) == type(default) then
                options[key] = data[key]
            end
        end
    end)

    if not ok then
        warn("Track & Field configuration load: " .. tostring(err))
    end

    if options.holdRun then
        options.run = false
    end

    return options
end

local options = loadOptions()

local function saveOptions()
    local ok, err = pcall(function()
        writefile(configPath, HttpService:JSONEncode(options))
    end)
    if not ok then
        warn("Track & Field configuration save: " .. tostring(err))
    end
end
local function module(name)
    local item = RS:FindFirstChild(name)
    if not item then return nil end
    local ok, value = pcall(require, item)
    return ok and value or nil
end
local raceMath = module("RaceMath")
local fieldMath = {
    LJ = module("LongJumpMath"), JV = module("JavelinMath"),
    HJ = module("HighJumpMath"), PV = module("VaultMath"),
}
local round = RS:FindFirstChild("RoundState")
local cfgFolder = RS:FindFirstChild("AthleteRagdoll")
local cfg = {}
if cfgFolder then
    local configModule = cfgFolder:FindFirstChild("Config")
    if configModule then
        local ok, value = pcall(require, configModule)
        if ok then cfg = value end
    end
end
local function number(key, fallback)
    return type(cfg[key]) == "number" and cfg[key] or fallback
end
local topSpeed = number("MaxSpeed", 64)
local jog = number("RaceJogSpeed", 18)
local boost = number("ClickBoost", 3)
local drag = number("SpeedDrag", 0.52)
local clickCost = number("StaminaClickCost", 0.0075)
local regen = number("StaminaRunRegen", 0.01)
local alive = true
local focused = true
local paused = false

local connections = {}
local effects = {}

local window
local library
local menuOpening = false
local heldMouse, heldSpace, mousePoint, releaseAt = false, false, nil, 0
local manualHeld, heldRunTrigger, triggerReleaseAt = false, false, 0
local mobileRunHeld = false
local manualBlockedByUI = false
local metrics = {clicks = 0, jumps = 0, target = 0, remaining = 0, errors = 0}
local frameMetrics = {samples = 0, heartbeatHz = 0, averageFrameMs = 0, worstFrameMs = 0, slowFrames = 0}
local frameCount, frameElapsed, frameWorst, frameSlow = 0, 0, 0, 0

local function recordFrame(dt)
    if dt <= 0 then return end
    frameCount += 1
    frameElapsed += dt
    if dt > frameWorst then frameWorst = dt end
    if dt > 1 / 30 then frameSlow += 1 end
    if frameElapsed < 1 then return end

    frameMetrics.samples = frameCount
    frameMetrics.heartbeatHz = frameCount / frameElapsed
    frameMetrics.averageFrameMs = frameElapsed * 1000 / frameCount
    frameMetrics.worstFrameMs = frameWorst * 1000
    frameMetrics.slowFrames = frameSlow
    frameCount, frameElapsed, frameWorst, frameSlow = 0, 0, 0, 0
end
local clock = os.clock
local lastTap, lastJump = -math.huge, -math.huge
local nextPlan, target = 0, topSpeed
local raceKey, unwrapped, attemptKey, actionDone = nil, nil, nil, false
local startKey, startDone, startHolding = nil, false, false
local startRaceTime, startCharacter, startReadyAt, startHeldAt = nil, nil, nil, nil
local startInitialX, startMoved, startRetryAt = 0, false, 0
local lastPosition, lastPositionAt, forwardSpeed = nil, nil, 0
local model = {costScale = 1, drag = drag, sample = nil}
local aimSamples = setmetatable({}, {__mode = "k"})
local tickDt = 1 / 60
local nextTurnCheck = 0
local standingsText, standingsOrder = nil, nil
local turnSeen = env.TrackFieldTurnAlertsSeen or {keys = {}, order = {}}
env.TrackFieldTurnAlertsSeen = turnSeen

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end
local function findPlayerGui(name)
    local pg = player:FindFirstChildOfClass("PlayerGui")
    return pg and pg:FindFirstChild(name)
end
local function isGuiVisible(item)
    if not item or not item.Parent then return false end
    local node = item
    while node and node ~= game do
        if node:IsA("ScreenGui") and not node.Enabled then return false end
        if node:IsA("GuiObject") and not node.Visible then return false end
        node = node.Parent
    end
    return true
end
local function releaseMouse()
    if heldMouse then
        heldMouse = false
        pcall(function() VIM:SendMouseButtonEvent(mousePoint.X, mousePoint.Y, 0, false, game, 0) end)
    end
end
local function space(down)
    if heldSpace == down then return end
    heldSpace = down
    VIM:SendKeyEvent(down, Enum.KeyCode.Space, false, game)
end
local function releaseAll()
    releaseMouse()
    manualHeld = false
    mobileRunHeld = false
    if heldRunTrigger then
        heldRunTrigger = false
        pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.ButtonR2, false, game) end)
    end
    if heldSpace then pcall(space, false) end
    if startHolding then startDone = true end
    startHolding = false
end
local blockingMenuAttributes = {
    "LocalCharacterSelectOpen",
    "LocalCustomizeMenuOpen",
    "LocalShopMenuOpen",
    "LocalStatsOpen",
    "LocalRankRevealOpen",
}

local function blocked()
    if paused or not focused or UIS:GetFocusedTextBox() or GuiService.MenuIsOpen then return true end
    for _, key in ipairs(blockingMenuAttributes) do
        if player:GetAttribute(key) then return true end
    end
    return false
end
local function mouseSafe(point)
    local pg = player:FindFirstChildOfClass("PlayerGui")
    if not pg then return false end
    for _, object in ipairs(pg:GetGuiObjectsAtPosition(point.X, point.Y)) do
        if (object:IsA("GuiButton") or object:IsA("TextBox") or object:IsA("ScrollingFrame")) and isGuiVisible(object) then return false end
    end
    local gui = window and window.Gui
    if gui and gui.Parent then
        local inset
        for _, item in ipairs(gui:GetChildren()) do
            if item:IsA("GuiObject") and isGuiVisible(item) then
                local p, s = item.AbsolutePosition, item.AbsoluteSize
                if not inset then
                    inset = gui.IgnoreGuiInset and Vector2.zero or GuiService:GetGuiInset()
                end
                p += inset
                if point.X >= p.X and point.X <= p.X + s.X and point.Y >= p.Y and point.Y <= p.Y + s.Y then return false end
            end
        end
    end
    return true
end
local function tap(now)
    if heldMouse or heldSpace or now - lastTap < 0.06 or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return false end
    local point = UIS:GetMouseLocation()
    if not mouseSafe(point) then return false end
    mousePoint, heldMouse, releaseAt = point, true, now + 0.018
    VIM:SendMouseButtonEvent(point.X, point.Y, 0, true, game, 0)
    lastTap = now
    metrics.clicks += 1
    return true
end
local function runningRequested()
    return options.holdRun and manualHeld or options.run and not options.holdRun
end
local function updateManualHold()
    local down = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
    if not down then manualBlockedByUI = false end
    manualHeld = options.holdRun and (mobileRunHeld or down and not manualBlockedByUI
        and mouseSafe(UIS:GetMouseLocation()))
end
local function runTap(now, fieldInput)
    if options.holdRun and not manualHeld then return false end
    if not options.holdRun and not fieldInput and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return tap(now) end
    if heldRunTrigger or heldSpace or now - lastTap < 0.06 then return false end
    if options.holdRun and not mobileRunHeld and not mouseSafe(UIS:GetMouseLocation()) then return false end
    heldRunTrigger, triggerReleaseAt = true, now + 0.018
    VIM:SendKeyEvent(true, Enum.KeyCode.ButtonR2, false, game)
    lastTap = now
    metrics.clicks += 1
    return true
end
local function manualRunStep(now)
    if not options.holdRun then return false end
    if manualHeld then runTap(now) end
    return true
end
local function jump(now)
    if heldSpace or now - lastJump < 0.35 or UIS:IsKeyDown(Enum.KeyCode.Space) then return false end
    releaseMouse()
    space(true)
    releaseAt = now + 0.025
    lastJump = now
    metrics.jumps += 1
    return true
end

local function simulate(distance, energy, speed, goal, longRace, scale)
    local left, t, lastClick, minEnergy = distance, 0, -1, energy
    local interval = 0.06
    local longMult = longRace and number("LongRaceStamina", 1.3) or 1
    local lowZone = number("StaminaLowZone", 0.2)
    local lowCost = number("StaminaLowClickMult", 2.5)
    local curve = number("StaminaEffortCurve", 2)
    local regenDelay = number("StaminaRegenDelay", 0.8)
    local restRegen = number("StaminaRegen", 0.12)
    while left > 0 and t < 360 do
        local dt = math.min(0.75, left / math.max(jog, speed))
        local loss = math.max(0, model.drag * math.max(0, speed - jog))
        local need = math.max(0, goal - speed + loss * dt)
        local taps = math.min(need / boost, dt / interval)
        local effort = math.clamp((speed - jog) / (topSpeed - jog), 0.05, 1)
        local lowMult = energy < lowZone and lowCost or 1
        local cost = clickCost * effort ^ curve * lowMult * scale / longMult
        if taps > 0 then lastClick = t end
        local recovery = t - lastClick > regenDelay and restRegen or regen
        energy = math.min(1, energy + recovery * dt - taps * cost)
        minEnergy = math.min(minEnergy, energy)
        if energy <= 0 then return math.huge, minEnergy end
        speed = math.clamp(speed - loss * dt + taps * boost, jog, topSpeed)
        left -= speed * dt
        t += dt
    end
    return t, minEnergy
end
local function chooseSpeed(distance, energy, speed, longRace)
    if distance <= 0 then return jog end
    local reserve = math.min(0.035, energy * 0.5)
    local _, fullMinimum = simulate(distance, energy, speed, topSpeed, longRace, model.costScale)
    if fullMinimum >= reserve then return topSpeed end
    local best, bestTime, lo, hi = jog, math.huge, jog, topSpeed
    for _ = 1, 7 do
        local goal = (lo + hi) * 0.5
        local time, minimum = simulate(distance, energy, speed, goal, longRace, model.costScale)
        if minimum >= reserve and time < bestTime then
            best, bestTime = goal, time
            lo = goal
        else
            hi = goal
        end
    end
    return math.floor(best * 2) * 0.5
end
local function stamina()
    local hud = findPlayerGui("AthleteHUD")
    local bar = hud and hud:FindFirstChild("Stamina", true)
    local fill = bar and bar:FindFirstChild("Frame")
    if fill and fill:IsA("Frame") then return math.clamp(fill.Size.X.Scale, 0, 1) end
    return nil
end
local function calibrate(now, energy, speed, longRace)
    local old = model.sample
    if not old then
        model.sample = {at = now, energy = energy, clicks = metrics.clicks, speed = speed}
        return
    end
    local dt = now - old.at
    if dt < 1.2 then return end
    local count = metrics.clicks - old.clicks
    local average = (old.speed + speed) * 0.5
    if count > 2 and energy < 0.98 and old.energy < 0.98 and old.energy > 0.22 and energy > 0.22 then
        local effort = math.clamp((average - jog) / (topSpeed - jog), 0.05, 1)
        local expected = count * clickCost * effort ^ 2 / (longRace and number("LongRaceStamina", 1.3) or 1)
        local spent = old.energy - energy + regen * dt
        if expected > 0.005 and spent > 0 then
            model.costScale = model.costScale * 0.8 + math.clamp(spent / expected, 0.5, 3) * 0.2
        end
    end
    if count == 0 and average > jog + 5 and old.speed > speed and now - lastTap < 0.8 then
        local observed = (old.speed - speed) / dt / (average - jog)
        model.drag = model.drag * 0.8 + math.clamp(observed, 0.2, 1.5) * 0.2
    end
    model.sample = {at = now, energy = energy, clicks = metrics.clicks, speed = speed}
end
local function ownActor(name, char)
    local item = round and round:FindFirstChild(name)
    return item and (item.Value == char or item.Value == player)
end
local function attr(name)
    return round and round:GetAttribute(name)
end
local function fieldState(char)
    for _, entry in ipairs({
        {"LJ", "Jumper", "LJ_T0", "LJ_RunAt", "longJump"},
        {"JV", "Thrower", "JV_T0", "JV_RunAt", "javelin"},
        {"HJ", "HighJumper", "HJ_T0", "HJ_RunAt", "highJump"},
        {"PV", "Vaulter", "VaultT0", "VaultRunAt", "vault"},
    }) do
        if ownActor(entry[2], char) and attr(entry[3]) then return entry, attr(entry[3]), attr(entry[4]) end
    end
    return nil
end
local function turnCandidate(state)
    local remaining = state.startsAt and state.startsAt - state.now
    if not remaining or remaining < 0 or remaining > 30 then return nil end
    if state.fieldOwn and state.attempt then
        return "field:" .. state.event .. ":" .. tostring(state.attempt),
            state.event .. " — get ready."
    end
    if state.inHeat and remaining > 0 then
        return "heat:" .. tostring(state.heatId or state.startsAt),
            state.event .. " — your heat starts in " .. tostring(math.max(1, math.ceil(remaining))) .. "s."
    end
    return nil
end
local function fieldQueueCandidate(state)
    if state.scoresEvent ~= state.event or type(state.order) ~= "table" then return nil end
    local ownIndex, activeIndex
    for i, row in ipairs(state.order) do
        if type(row) ~= "table" then return nil end
        if row.userId == state.ownId then ownIndex = i end
        if row.userId == state.actorId then activeIndex = i end
    end
    if not ownIndex or not activeIndex then return nil end
    if ownIndex == 1 and state.actorId == state.ownId then
        state.fieldOwn = true
        return turnCandidate(state)
    end
    if activeIndex >= ownIndex or not state.attempt then return nil end
    local ownRow = state.order[ownIndex]
    if ownRow.t ~= nil or (ownRow.disp ~= nil and ownRow.disp ~= "") then return nil end
    local nextIndex = activeIndex + 1
    while nextIndex < ownIndex and state.present and not state.present[state.order[nextIndex].userId] do
        nextIndex += 1
    end
    if nextIndex ~= ownIndex then return nil end
    return "nextfield:" .. state.event .. ":" .. tostring(state.heatId) .. ":" .. tostring(state.attempt),
        state.event .. " — you're next."
end
local function notifyTurn(description)
    if not library then return false end
    library.NotificationsEnabled = true
    local ok = pcall(function()
        library:Notify({Title = "Your turn is coming", Description = description, Duration = 6, Type = "info"})
    end)
    library.NotificationsEnabled = false
    return ok
end
local function turnWatcher(now)
    if now < nextTurnCheck then return end
    nextTurnCheck = now + 0.2
    if not options.turnAlerts or not round then return end
    local char = player.Character
    if not char then return end
    local event = tostring(attr("Event") or "")
    local phase = tostring(attr("Phase") or ""):upper()
    local state = {now = workspace:GetServerTimeNow(), event = event, heatId = attr("HeatId")}
    local definitions = {
        ["Long Jump"] = {"LJ", "Jumper", "LJ_T0", "LJ_RunAt"},
        ["Javelin"] = {"JV", "Thrower", "JV_T0", "JV_RunAt"},
        ["High Jump"] = {"HJ", "HighJumper", "HJ_T0", "HJ_RunAt"},
        ["Pole Vault"] = {"PV", "Vaulter", "VaultT0", "VaultRunAt"},
    }
    local definition = definitions[event]
    local key, description
    if definition then
        if phase:find(event:upper(), 1, true) ~= 1 or attr("ScoresEvent") ~= event then return end
        local ref = round:FindFirstChild(definition[2])
        local actor = ref and ref.Value
        local participant = actor and (actor:IsA("Player") and actor or Players:GetPlayerFromCharacter(actor))
        if not participant then return end
        local raw = attr("Standings")
        if raw ~= standingsText then
            standingsText, standingsOrder = raw, nil
            if type(raw) == "string" then
                local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
                if ok and type(decoded) == "table" then standingsOrder = decoded end
            end
        end
        local attempt, runAt = attr(definition[3]), attr(definition[4])
        if type(attempt) ~= "number" then return end
        local m = fieldMath[definition[1]]
        state.attempt = attempt
        state.startsAt = type(runAt) == "number" and runAt or attempt + (m and (m.READY or m.GO_DELAY) or 1.2)
        state.order, state.scoresEvent = standingsOrder, attr("ScoresEvent")
        state.ownId, state.actorId, state.present = player.UserId, participant.UserId, {}
        for _, person in ipairs(Players:GetPlayers()) do state.present[person.UserId] = true end
        key, description = fieldQueueCandidate(state)
    else
        state.inHeat = char:GetAttribute("InHeat") == true
        state.startsAt = attr("RaceStart")
        if type(state.startsAt) ~= "number" then return end
        key, description = turnCandidate(state)
    end
    if key and not turnSeen.keys[key] and notifyTurn(description) then
        turnSeen.keys[key] = true
        table.insert(turnSeen.order, key)
        if #turnSeen.order > 64 then turnSeen.keys[table.remove(turnSeen.order, 1)] = nil end
        metrics.turnAlerts = (metrics.turnAlerts or 0) + 1
    end
end
local function meterPosition(bar, needle)
    if bar.AbsoluteSize.X <= 0 then return nil end
    return (needle.AbsolutePosition.X + needle.AbsoluteSize.X * 0.5 - bar.AbsolutePosition.X) / bar.AbsoluteSize.X
end
local function aim(now, guiName)
    local gui = findPlayerGui(guiName)
    if not isGuiVisible(gui) then return false end
    local bar = gui:FindFirstChild("AimBar", true)
    if not bar or not isGuiVisible(bar) then return true end
    local needle = bar:FindFirstChild("Needle")
    if not needle then
        for _, item in ipairs(bar:GetChildren()) do
            if item:IsA("Frame") and item.Size.X.Offset > 0 and item.Size.X.Offset <= 6 and item.Size.Y.Offset >= 8 then needle = item end
        end
    end
    if not needle then return true end
    local x = meterPosition(bar, needle)
    if not x then return true end
    local old = aimSamples[bar]
    local velocity = old and (x - old.x) / math.max(1/240, now - old.t) or 0
    aimSamples[bar] = {x = x, t = now}
    local predicted = x + math.clamp(velocity, -4, 4) * tickDt
    if math.abs(predicted - 0.5) <= math.max(0.012, math.abs(velocity) * tickDt * 0.6) and now - lastJump > 0.7 then jump(now) end
    return true
end
local function startAssist(now, char)
    local heat, raceStart = attr("HeatId"), attr("RaceStart")
    if startKey ~= heat or startRaceTime ~= raceStart or startCharacter ~= char then
        if startHolding then space(false) end
        startKey, startRaceTime, startCharacter = heat, raceStart, char
        startDone, startHolding, startReadyAt, startHeldAt = false, false, nil, nil
        startRetryAt, startMoved = 0, false
    end
    local eligible = options.start and char:GetAttribute("InHeat") and type(raceStart) == "number" and workspace:GetServerTimeNow() < raceStart
    if not eligible then
        if startHolding then space(false); startHolding = false; startDone = true end
        startReadyAt = nil
        return false
    end
    local gui = findPlayerGui("StartCheck")
    local bar = gui and gui:FindFirstChild("SkillBar", true)
    local needle = bar and bar:FindFirstChild("Needle")
    local result = bar and bar:FindFirstChild("Result")
    if startDone then
        if result and isGuiVisible(bar) then metrics.startResult = result.Text end
        return false
    end
    if not bar or not needle or not isGuiVisible(bar) then
        if startHolding then space(false); startHolding = false end
        startReadyAt = nil
        return true
    end
    startReadyAt = startReadyAt or now
    local x = meterPosition(bar, needle)
    if not x then return true end
    local left = raceStart - workspace:GetServerTimeNow()
    if not startHolding then
        if now - startReadyAt < 0.65 or now < startRetryAt or left < 0.2 then return true end
        if UIS:IsKeyDown(Enum.KeyCode.Space) or heldSpace then return true end
        releaseMouse()
        startInitialX, startMoved, startHeldAt = x, false, now
        space(true)
        startHolding = true
        metrics.startHolds = (metrics.startHolds or 0) + 1
        return true
    end
    if math.abs(x - startInitialX) > 0.01 then startMoved = true end
    if not startMoved and now - startHeldAt > 0.3 then
        space(false)
        startHolding, startHeldAt = false, nil
        startRetryAt = now + 0.12
        metrics.startRetries = (metrics.startRetries or 0) + 1
        return true
    end
    local godly = bar:FindFirstChild("GODLY")
    local threshold = godly and godly.Position.X.Scale or 0.98
    if startMoved and now - startHeldAt >= 0.15 and (x >= threshold or (left < 0.4 and x >= 0.93)) then
        metrics.startReleaseX = x
        space(false)
        startHolding, startDone = false, true
    elseif left <= 0.03 then
        space(false)
        startHolding, startDone = false, true
    end
    return true
end
local function fieldAimVisible(name)
    local gui = findPlayerGui(name)
    local bar = gui and gui:FindFirstChild("AimBar", true)
    return bar and isGuiVisible(bar) or false
end
local function fieldStep(now, char, root, entry, attempt, runAt)
    local code = entry[1]
    local key = code .. tostring(attempt)
    if attemptKey ~= key then attemptKey, actionDone = key, false end
    metrics.fieldEvent, metrics.fieldAttempt = code, attempt
    local timingEnabled = options[entry[5]]
    if code == "JV" and fieldAimVisible("JavelinAim") then
        metrics.fieldStage = "aim"
        if timingEnabled then aim(now, "JavelinAim") end
        return
    end
    if code == "HJ" and fieldAimVisible("HighJumpAim") then
        metrics.fieldStage = "aim"
        if timingEnabled then aim(now, "HighJumpAim") end
        return
    end
    if type(runAt) ~= "number" or workspace:GetServerTimeNow() < runAt then metrics.fieldStage = "ready"; return end
    local m = fieldMath[code]
    if not m then return end
    local x = root.Position.X
    local speed = math.max(0, forwardSpeed)
    metrics.fieldStage, metrics.fieldSpeed = "run", speed
    local goalX
    if code == "LJ" then goalX = m.BOARD_X - m.PERFECT_D * 0.5
    elseif code == "HJ" then goalX = m.TO_X - m.SWEET
    elseif code == "PV" then goalX = m.XT - m.GODLY_D * 0.5
    elseif code == "JV" then goalX = m.RELEASE_X end
    if not goalX then return end
    if x > goalX + 5 then actionDone = true end
    if actionDone then metrics.fieldStage = "done" end
    if timingEnabled and not actionDone and code ~= "JV" and x + speed * tickDt >= goalX and speed > 1 then
        if jump(now) then actionDone = true; metrics.fieldStage = "jump" end
    end
    if runningRequested() and not actionDone and x < goalX and now - lastTap >= 0.06 then
        if speed < m.TOP - boost * 0.35 then runTap(now, true) end
    end
end
local function raceStep(now, char, root)
    if not raceMath or not char:GetAttribute("Racing") or char:GetAttribute("InHeat") then
        raceKey, unwrapped, model.sample = nil, nil, nil
        return
    end
    local raceStart = attr("RaceStart")
    if type(raceStart) == "number" and workspace:GetServerTimeNow() < raceStart then return end
    local event = raceMath.event(attr("Event"))
    local lane = char:GetAttribute("Lane")
    if not event or type(lane) ~= "number" then return end
    local key = tostring(attr("HeatId")) .. tostring(char)
    if raceKey ~= key then
        raceKey, unwrapped, nextPlan = key, raceMath.marksD(event), 0
        model.sample = nil
    end
    unwrapped = raceMath.unwrap(lane, raceMath.project(lane, root.Position), unwrapped)
    local remaining = math.max(0, unwrapped)
    local velocity = root.AssemblyLinearVelocity
    local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
    local energy = stamina()
    local longRace = event.name == "400m" or event.name == "800m" or attr("Event") == "400m" or attr("Event") == "800m"
    if energy then calibrate(now, energy, speed, longRace) end
    if now >= nextPlan then
        target = not options.holdRun and options.pacing and energy and chooseSpeed(remaining, energy, speed, longRace) or topSpeed
        nextPlan = now + 0.4
    end
    metrics.target, metrics.remaining = target, remaining
    if options.hurdles and event.hurdleX and not heldSpace then
        local distance = math.huge
        for _, d in ipairs(raceMath.hurdleDs(event)) do
            local delta = unwrapped - d
            if delta > 0 then distance = math.min(distance, delta) end
        end
        if distance <= raceMath.BOT_TAKEOFF + speed * tickDt and distance > 1 then jump(now) end
    end
    if runningRequested() and remaining > 0 and speed < target - boost * 0.25 then runTap(now) end
end

local function reduceVisualProperty(item, property, value)
    local current = item[property]
    if current == value then return end

    local original = effects[item]
    if not original then
        original = {}
        effects[item] = original
    end
    if original[property] == nil then
        original[property] = current
    end
    item[property] = value
end

local function disableVisualEffect(item)
    if item:IsA("Terrain") then
        reduceVisualProperty(item, "WaterWaveSize", 0)
        reduceVisualProperty(item, "WaterWaveSpeed", 0)
        reduceVisualProperty(item, "WaterReflectance", 0)
    elseif item:IsA("BasePart") then
        reduceVisualProperty(item, "CastShadow", false)
    elseif item:IsA("Light") then
        reduceVisualProperty(item, "Shadows", false)
    elseif item:IsA("ParticleEmitter") or item:IsA("Trail") or item:IsA("PostEffect")
        or item:IsA("Smoke") or item:IsA("Fire") or item:IsA("Sparkles") or item:IsA("Clouds") then
        reduceVisualProperty(item, "Enabled", false)
    end
end

local function setEffectReduction(on)
    if on then
        reduceVisualProperty(Lighting, "GlobalShadows", false)
        for _, item in ipairs(workspace:GetDescendants()) do
            disableVisualEffect(item)
        end
        for _, item in ipairs(Lighting:GetDescendants()) do
            disableVisualEffect(item)
        end
    else
        for item, original in pairs(effects) do
            for property, value in pairs(original) do
                if item.Parent then
                    local ok, err = pcall(function()
                        item[property] = value
                    end)
                    if not ok then
                        warn("Track & Field graphics restore: " .. tostring(err))
                    end
                end
            end
        end
        table.clear(effects)
    end
end
local function disconnectAll()
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)
end

local function destroyMenu()
    local previousLibrary = library
    library = nil
    window = nil
    if previousLibrary then
        previousLibrary:Destroy()
    end
end

local api = {}
function api.destroy()
    if not alive then return end
    alive = false
    releaseAll()
    disconnectAll()
    setEffectReduction(false)
    destroyMenu()
    if env.TrackFieldV1 == api then env.TrackFieldV1 = nil end
end
local function populateMenu(menuWindow)
    local track = menuWindow:Tab("Track", "zap")
    track:SetColumns(2)
    local running = track:Section("Running")
    local timing = track:Section("Timing")
    local field = menuWindow:Tab("Field", "target")
    field:SetColumns(2)
    local jumps = field:Section("Jumps")
    local throws = field:Section("Throws")
    local settings = menuWindow:Tab("Settings", "settings")
    settings:SetColumns(2)
    local visualsSection = settings:Section("Visuals")
    local controlsSection = settings:Section("Controls")
    local optionControls = {}
    local runControl
    local function addOptionToggle(section, text, key)
        local control = section:Toggle({Text = text, Value = options[key], Tooltip = key == "holdRun" and "Hold M1 to accelerate. Release to stop." or nil, Callback = function(value)
            options[key] = value
            if value and (key == "run" or key == "holdRun") then
                local other = key == "run" and "holdRun" or "run"
                options[other] = false
                if optionControls[other] then optionControls[other].Set(false) end
            end
            releaseAll()
            nextPlan = 0
            if key == "effects" then setEffectReduction(value) end
            if runControl then runControl:SetMobileButton(options.holdRun) end
            saveOptions()
        end})
        optionControls[key] = control
    end
    addOptionToggle(running, "Auto run", "run")
    addOptionToggle(running, "Hold to run", "holdRun")
    runControl = running:Keybind({Text = "Run", Value = "None", Mode = "Hold", MobileButton = options.holdRun, MobileLabel = "Run", Callback = function(held)
        mobileRunHeld = held and options.holdRun and not blocked()
        if not held then releaseAll() else updateManualHold() end
    end})
    addOptionToggle(running, "Stamina pacing", "pacing")
    addOptionToggle(timing, "Start boost", "start")
    addOptionToggle(timing, "Hurdles", "hurdles")
    addOptionToggle(jumps, "Long jump", "longJump")
    addOptionToggle(jumps, "High jump", "highJump")
    addOptionToggle(jumps, "Pole vault", "vault")
    addOptionToggle(throws, "Javelin", "javelin")
    addOptionToggle(visualsSection, "Low graphics", "effects")
    addOptionToggle(controlsSection, "Turn alerts", "turnAlerts")
    controlsSection:Button({Text = "Pause / resume (P)", Callback = function() paused = not paused; releaseAll() end})
    controlsSection:Keybind({Text = "Pause / resume", Value = "None", MobileButton = true, MobileLabel = "Pause", Callback = function() paused = not paused; releaseAll() end})
    controlsSection:Button({Text = "Unload", Callback = api.destroy})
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
        end)(menuWindow, "TrackAndField")
    end
end

function api.showMenu()
    if not alive or menuOpening then return end
    if window and window.Gui and window.Gui.Parent then
        window.Gui.Enabled = true
        window:SetVisible(true)
        return
    end

    menuOpening = true
    local pendingLibrary
    local pendingWindow

    local ok, err = pcall(function()
        destroyMenu()
        if not alive then return end

        local source = game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis))
        if not alive then return end

        pendingLibrary = assert(loadstring(source))()
        if not alive then return end

        pendingLibrary.NotificationsEnabled = false
        pendingWindow = pendingLibrary:CreateWindow({Title = "Track & Field", AutoScale = false, Size = Vector2.new(620, 480)})
        if not alive then return end

        pendingWindow.ToggleKey = "Right Shift"
        populateMenu(pendingWindow)
        if not alive then return end

        library, window = pendingLibrary, pendingWindow
        pendingLibrary = nil
    end)

    if pendingLibrary then
        local cleanupOK, cleanupError = pcall(function()
            pendingLibrary:Destroy()
        end)
        if not cleanupOK then
            warn("Track & Field menu cleanup: " .. tostring(cleanupError))
        end
    end

    menuOpening = false

    if not ok and alive then
        warn("Track & Field menu: " .. tostring(err))
        error(err, 0)
    end
end
api.metrics, api.options = metrics, options
api.frameMetrics = frameMetrics
api.test = {simulate = simulate, chooseSpeed = chooseSpeed, turnCandidate = turnCandidate, fieldQueueCandidate = fieldQueueCandidate}
api.diagnostics = function()
    return {manualHeld = manualHeld, physicalDown = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1),
        uiBlocked = manualBlockedByUI, focused = focused, paused = paused, blocked = blocked(),
        safePoint = mouseSafe(UIS:GetMouseLocation()), runTriggerHeld = heldRunTrigger}
end
env.TrackFieldV1 = api
connect(UIS.WindowFocused, function() focused = true end)
connect(UIS.WindowFocusReleased, function() focused = false; manualBlockedByUI = true; releaseAll() end)
connect(player.CharacterAdded, function()
    releaseAll()
    lastPosition, lastPositionAt, raceKey, attemptKey = nil, nil, nil, nil
end)
connect(UIS.InputBegan, function(input, processed)
    if input.UserInputType == Enum.UserInputType.MouseButton1 and options.holdRun then
        manualBlockedByUI = processed or UIS:GetFocusedTextBox() ~= nil or not mouseSafe(UIS:GetMouseLocation())
        manualHeld = not manualBlockedByUI and not blocked()
    end
    if input.KeyCode == Enum.KeyCode.ButtonR2 then metrics.runInputsObserved = (metrics.runInputsObserved or 0) + 1 end
    if processed or UIS:GetFocusedTextBox() then return end
    if input.KeyCode == Enum.KeyCode.P then paused = not paused; releaseAll()
    elseif input.KeyCode == Enum.KeyCode.RightShift then
        if window and window.Gui and window.Gui.Parent then
            window.Gui.Enabled = true
            window:Toggle()
        else task.spawn(api.showMenu) end
    end
end)
connect(UIS.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        manualHeld = false
        manualBlockedByUI = false
        if heldRunTrigger then
            heldRunTrigger = false
            VIM:SendKeyEvent(false, Enum.KeyCode.ButtonR2, false, game)
        end
    end
end)
connect(workspace.DescendantAdded, function(item) if options.effects then disableVisualEffect(item) end end)
connect(Lighting.DescendantAdded, function(item) if options.effects then disableVisualEffect(item) end end)
local lastError = 0
connect(RunService.Heartbeat, function(dt)
    if not alive then return end
    recordFrame(dt)
    tickDt = math.clamp(dt, 1/240, 0.08)
    local now = clock()
    local watchOK, watchError = pcall(turnWatcher, now)
    if not watchOK and now - lastError > 10 then
        lastError = now
        warn("Track & Field alerts: " .. tostring(watchError))
    end
    if heldMouse and now >= releaseAt then releaseMouse() end
    if heldRunTrigger and now >= triggerReleaseAt then
        heldRunTrigger = false
        VIM:SendKeyEvent(false, Enum.KeyCode.ButtonR2, false, game)
    end
    if heldSpace and not startHolding and now >= releaseAt then space(false) end
    updateManualHold()
    if blocked() then releaseAll(); return end
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 or char:GetAttribute("Ragdolled") then releaseAll(); return end
    local ok, err = pcall(function()
        if lastPosition and lastPositionAt then
            local elapsed = now - lastPositionAt
            local dx = root.Position.X - lastPosition.X
            forwardSpeed = elapsed > 0 and math.clamp(dx / elapsed, 0, topSpeed * 1.2) or 0
        end
        lastPosition, lastPositionAt = root.Position, now
        if startAssist(now, char) then return end
        local entry, attempt, runAt = fieldState(char)
        if entry then fieldStep(now, char, root, entry, attempt, runAt); return end
        if char:GetAttribute("Cinematic") then releaseAll(); return end
        if manualRunStep(now) then return end
        raceStep(now, char, root)
    end)
    if not ok then
        releaseAll()
        metrics.errors += 1
        if now - lastError > 10 then lastError = now; warn("Track & Field: " .. tostring(err)) end
    end
end)
if options.effects then setEffectReduction(true) end
if reloadState and reloadState.onCleanup then reloadState.onCleanup(api.destroy) end
api.showMenu()
return api
