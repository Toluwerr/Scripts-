local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local global = _G

local previous = global.__SYMPHONY_AP
if previous then
    if type(previous.cleanup) == "function" then
        pcall(previous.cleanup)
    else
        pcall(function() previous.conn:Disconnect() end)
        pcall(function() previous.win:Destroy() end)
    end
    previous.alive = false
    pcall(function() if previous.win then previous.win:Destroy() end end)
    global.__SYMPHONY_AP = nil
end

local state: {[string]: any} = {
    alive = true,
    enabled = false,
    humanize = false,
    antiAFK = true,
    amount = 35,
    lastNote = {},
    offsets = setmetatable({}, {__mode = "k"}),
    played = setmetatable({}, {__mode = "k"}),
    attempts = 0,
    hits = 0,
    errors = 0,
    lastResolve = 0
}

local function upvalues(fn)
    local ok, values = pcall(getupvalues, fn)
    if ok and type(values) == "table" then return values end
    return nil
end

local function isKeymap(value)
    if type(value) ~= "table" then return false end
    for key in pairs(value) do
        return typeof(key) == "EnumItem"
    end
    return false
end

local function validateLaneDown(fn)
    if type(fn) ~= "function" then return end
    local values = upvalues(fn)
    if not values then return end
    local config = values[8]
    if type(config) ~= "table"
        or type(rawget(config, "PerfectWindow")) ~= "number"
        or type(rawget(config, "DefaultLaneKeys")) ~= "table"
        or (values[4] ~= nil and type(values[4]) ~= "number")
        or (values[7] ~= nil and type(values[7]) ~= "number")
        or type(values[2]) ~= "table" then
        return
    end
    for _, layout in ipairs({
        {notes = 11, good = 12, hit = 13, stats = 10},
        {notes = 10, good = 11, hit = 12, stats = 13}
    }) do
        local stats = values[layout.stats]
        if type(values[layout.notes]) == "table"
            and type(values[layout.good]) == "number"
            and type(values[layout.hit]) == "function"
            and type(stats) == "table"
            and type(rawget(stats, "Perfect")) == "number"
            and type(rawget(stats, "Good")) == "number"
            and type(rawget(stats, "Miss")) == "number" then
            return {
                laneDown = fn,
                Config = config,
                held = values[2],
                notesIndex = layout.notes,
                goodIndex = layout.good
            }
        end
    end
    return nil
end
local function resolveEngine()
    for _, connection in ipairs(getconnections(player:GetAttributeChangedSignal("OrchestraPadKeys"))) do
        local outer = upvalues(connection.Function)
        if not outer or type(outer[1]) ~= "function"
            or (outer[2] ~= nil and type(outer[2]) ~= "boolean")
            or type(outer[3]) ~= "function" then
            continue
        end
        local bindings = upvalues(outer[3])
        if not bindings then continue end
        for _, action in pairs(bindings) do
            if type(action) ~= "function" then continue end
            local values = upvalues(action)
            if not values then continue end
            local keymap
            for _, value in pairs(values) do
                if isKeymap(value) then keymap = value end
            end
            if not keymap then continue end
            for _, value in pairs(values) do
                local engine = validateLaneDown(value)
                if engine then
                    engine.onLaneAction = action
                    engine.keymap = keymap
                    return engine
                end
            end
        end
    end
    error("RhythmClient lane engine not found")
end

local resolved, result = pcall(resolveEngine)
local engine = resolved and result or nil
local resolveError = not resolved and tostring(result) or nil
state.engine = engine

local function keyForLane(lane)
    local key = engine.Config.LaneKeys and engine.Config.LaneKeys[lane]
    if key and engine.keymap[key] == lane then return key end
    for candidate, mapped in pairs(engine.keymap) do
        if mapped == lane then return candidate end
    end
    return nil
end

local function pressLane(lane)
    local key = keyForLane(lane)
    if not key then return false end
    state.attempts = state.attempts + 1
    local ok = pcall(engine.onLaneAction, nil, Enum.UserInputState.Begin, {KeyCode = key})
    return ok
end

local function releaseLane(lane)
    if engine and state.lastNote[lane] then
        local key = keyForLane(lane)
        if key then
            pcall(engine.onLaneAction, nil, Enum.UserInputState.End, {KeyCode = key})
        end
    end
    state.lastNote[lane] = nil
end

local function resetNotes()
    for lane in pairs(state.lastNote) do releaseLane(lane) end
    table.clear(state.offsets)
    table.clear(state.played)
end

local function updateStatus(message)
    if not state.status then return end
    message = message or (state.enabled and (engine and "Playing" or "Waiting for engine")
        or (engine and "Ready" or "Waiting for engine"))
    if state.statusText ~= message then
        state.statusText = message
        state.status:Set(message)
    end
end

local function refreshEngine(force)
    local now = os.clock()
    local interval = engine and 2 or 0.75
    if not force and now - state.lastResolve < interval then return end
    state.lastResolve = now
    local ok, found = pcall(resolveEngine)
    if ok then
        if not engine or engine.laneDown ~= found.laneDown then
            resetNotes()
            state.songStart = nil
        end
        engine, resolveError = found, nil
        state.engine = engine
    else
        resolveError = tostring(found)
        if not engine then state.engine = nil end
    end
    updateStatus()
end

local function setEnabled(value)
    state.enabled = state.alive and value == true
    if state.enabled then refreshEngine(true) else resetNotes() end
    updateStatus()
end
state.setEnabled = setEnabled

local function finite(value, fallback)
    if type(value) == "number" and value == value and math.abs(value) < math.huge then
        return value
    end
    return fallback
end

local random = Random.new()

local function noteDelay(note, perfect, frameTime)
    if not state.humanize then return 0 end
    local offset = state.offsets[note]
    if offset == nil then
        offset = random:NextNumber()
        state.offsets[note] = offset
    end
    local allowance = math.max(0, math.min(perfect * 0.5, perfect - frameTime * 1.5))
    return offset * allowance * state.amount / 100
end

local function update(dt)
    if not state.alive then return end
    refreshEngine(false)
    if not state.enabled or not engine then return end
    local values = upvalues(engine.laneDown)
    if not values then return end
    local clockOffset, songStart, notes = values[4], values[7], values[engine.notesIndex]
    if type(clockOffset) ~= "number" or type(songStart) ~= "number" or type(notes) ~= "table" then
        updateStatus("Waiting for song")
        return
    end
    if type(values[1]) ~= "string" or values[1] == "" then
        updateStatus("Waiting for instrument")
        return
    end
    updateStatus("Playing")

    if state.songStart ~= songStart then
        resetNotes()
        state.songStart = songStart
    end

    local config = engine.Config
    local audioOffset = finite(config.AudioOffset, 0)
        + finite(player:GetAttribute("OrchestraAudioOffset"), 0) / 1000
    local now = os.clock() + clockOffset
    local position = math.max(now, finite(values[6], now)) - songStart - audioOffset
    local good = finite(values[engine.goodIndex], finite(config.GoodWindow, 0.12))
    local horizon = good + finite(config.LateGrace, 0.05) - 0.02
    local perfect = math.max(0, finite(config.PerfectWindow, 0))
    local frameTime = math.max(0, finite(dt, 1 / 60))

    for lane, held in pairs(state.lastNote) do
        if position > held.time + held.length + 0.06 then
            releaseLane(lane)
        end
    end

    for _, note in ipairs(notes) do
        if type(note) ~= "table" or note.Judged or state.played[note] then continue end
        local time, lane = note.Time, note.Lane
        if type(time) ~= "number" or type(lane) ~= "number"
            or lane < 1 or lane > 4 or lane % 1 ~= 0 then
            continue
        end

        local delta = position - time
        if delta < noteDelay(note, perfect, frameTime) or delta > horizon then continue end

        if pressLane(lane) and note.Judged then
            state.hits = state.hits + 1
            state.played[note] = true
            state.lastNote[lane] = {
                time = time,
                length = math.max(0, finite(tonumber(note.Length), 0))
            }
        end
    end
end

local function cleanup()
    if not state.alive then return end
    state.alive = false
    state.enabled = false
    resetNotes()
    if state.conn then
        pcall(function() state.conn:Disconnect() end)
        state.conn = nil
    end
    if state.idleConnection then
        state.idleConnection:Disconnect()
        state.idleConnection = nil
    end
    if global.__SYMPHONY_AP == state then
        global.__SYMPHONY_AP = nil
    end
end

state.cleanup = cleanup

local ok, library = pcall(function()
    return loadstring(game:HttpGet(
        "https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t="
            .. tostring(DateTime.now().UnixTimestampMillis)
    ))()
end)

if not ok or type(library) ~= "table" or type(library.CreateWidget) ~= "function" then
    cleanup()
    warn("Symphony: Reborn widget unavailable")
    return
end

local built, widget = pcall(function()
    local ui = library:CreateWidget({
        Title = "Symphony",
        Width = 185,
        MinWidth = 140,
        OnClose = cleanup
    })
    state.win = ui
    local status = ui:Paragraph({Text = engine and "Ready" or "Waiting for engine"})
    state.status = status
    local autoplay
    autoplay = ui:Toggle({
        Text = "Autoplay",
        Value = false,
        Callback = function(value)
            setEnabled(value)
            updateStatus()
        end
    })
    state.autoplayControl = autoplay
    ui:Toggle({
        Text = "Humanize",
        Value = false,
        Callback = function(value)
            state.humanize = value == true
        end
    })
    ui:Slider({
        Text = "Variation (%)",
        Min = 0,
        Max = 100,
        Value = state.amount,
        Callback = function(value)
            state.amount = math.clamp(finite(tonumber(value), 35), 0, 100)
        end
    })
    ui:Toggle({
        Text = "Anti-AFK",
        Value = state.antiAFK,
        Callback = function(value)
            state.antiAFK = value == true
        end
    })
    updateStatus()
    return ui
end)

if not built then
    cleanup()
    if state.win then pcall(function() state.win:Destroy() end) end
    warn("Symphony: " .. tostring(widget))
    return
end

global.__SYMPHONY_AP = state

state.idleConnection = player.Idled:Connect(function()
    if not state.alive or not state.antiAFK then return end
    pcall(function()
        local virtualUser = game:GetService("VirtualUser")
        virtualUser:CaptureController()
        virtualUser:ClickButton2(Vector2.zero)
    end)
end)

state.conn = RunService.Heartbeat:Connect(function(dt)
    local success, err = pcall(update, dt)
    if not success then
        state.errors = state.errors + 1
        state.lastError = tostring(err)
        updateStatus("Reconnecting")
        if os.clock() - (state.lastWarning or 0) >= 3 then
            state.lastWarning = os.clock()
            warn("Symphony: " .. tostring(err))
        end
        state.lastResolve = 0
    end
end)
