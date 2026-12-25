local previous = _G.RoChessAdvisor
local saved = previous and previous.Config
if previous and previous.Unload then pcall(previous.Unload) end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Storage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local Input = game:GetService("UserInputService")
local appModule: any = Storage:WaitForChild("ChessClient"):WaitForChild("App")
local engineModule: any = Storage:WaitForChild("Chess"):WaitForChild("Engine")
local appLoaded, App = pcall(require, appModule)
local engineLoaded, ChessEngine = pcall(require, engineModule)
assert(appLoaded, App)
assert(engineLoaded, ChessEngine)
local GameBot = require(Storage.Chess:WaitForChild("VortexBot"))
local GameConfig = require(Storage.Chess:WaitForChild("Config"))
local gameMax = 100
for _, bot in ipairs(GameConfig.BOTS) do gameMax = math.max(gameMax, bot.rating or 0) end
local Reborn = loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)))()
local Config = {Enabled = true, AutoPlay = false, Provider = Input.TouchEnabled and not Input.KeyboardEnabled and "Game engine" or "Stockfish", Full = true, Elo = 3190, GameElo = gameMax, GameFull = true, ThinkingMode = "Fixed", ThinkTime = 700, Arrows = true, YourTurn = true, Variation = true}
local settingsPath = "rochess-advisor.json"
local setupCommand = "& ([scriptblock]::Create((irm 'https://raw.githubusercontent.com/Toluwerr/Scripts-/main/rochess-helper/Install.ps1'))) -AutoStart"
local restartCommand = [=[& "$env:LOCALAPPDATA\RoChessAdvisor\Watch.ps1"]=]
if not saved and type(readfile) == "function" and type(isfile) == "function" then
    local ok, value = pcall(function() if isfile(settingsPath) then return Http:JSONDecode(readfile(settingsPath)) end; return nil end)
    if ok then saved = value end
end
if type(saved) == "table" then
    for key, value in pairs(Config) do if type(saved[key]) == type(value) then Config[key] = saved[key] end end
end
Config.Elo = math.clamp(Config.Elo, 100, 10000)
Config.ThinkTime = math.clamp(Config.ThinkTime, 100, 3000)
if Config.ThinkingMode ~= "Adaptive" then Config.ThinkingMode = "Fixed" end
if Config.Provider ~= "Stockfish" and Config.Provider ~= "Game engine" then Config.Provider = "Game engine" end
Config.GameElo = math.clamp(Config.GameElo, 100, gameMax)
local function save()
    if type(writefile) == "function" then pcall(function() writefile(settingsPath, Http:JSONEncode(Config)) end) end
end
local Running = true
local State: {[string]: any} = {Generation = 0, Connected = false, EloMin = 1320, EloMax = 3190, Status = "Connecting", Requests = 0, Discarded = 0, Errors = 0}
local controls = {}
local connections = {}
local arrowKey = "stockfish-advisor"
local draw
local Window
local updateStrength
local function text(control, value)
    if not Running then return end
    if type(setthreadidentity) == "function" then setthreadidentity(8) end
    if controls[control] then controls[control]:Set(value) end
end
local function status(value)
    if State.Status ~= value then State.Status = value; text("Status", value) end
end
local function hide()
    local board = State.ArrowBoard
    if board and board.arrows and board.arrows[arrowKey] then pcall(board.setArrow, board, arrowKey, nil) end
    State.ArrowBoard, State.Arrow = nil, nil
end
local function invalidate()
    State.Generation += 1
    State.Result = nil
    State.Pending = nil
    State.Key = nil
    hide()
end
local function changed() State.AutoAttempt = nil; invalidate(); save() end
local function call(endpoint, payload)
    local send = request or http_request
    if type(send) ~= "function" then error("Executor HTTP requests are unavailable") end
    local options = {Url = "http://127.0.0.1:24819" .. endpoint, Method = payload and "POST" or "GET", Headers = {}}
    if payload then
        options.Headers["Content-Type"] = "application/json"
        options.Headers.Authorization = "Bearer " .. tostring(State.Token)
        options.Body = Http:JSONEncode(payload)
    end
    local response = send(options)
    if type(response) ~= "table" or type(response.Body) ~= "string" then error("Helper did not respond") end
    local parsed, decoded = pcall(Http.JSONDecode, Http, response.Body)
    if not parsed then error("Stockfish helper unavailable. Open Instructions for setup or repair.", 0) end
    if tonumber(response.StatusCode) ~= 200 then error(type(decoded) == "table" and decoded.error or "Helper request failed") end
    return decoded
end
local function connectHelper()
    local data = call("/health")
    if not Running then return end
    assert(type(data.name) == "string" and data.name:match("^Stockfish ") and type(data.token) == "string", "Unexpected helper response")
    assert(data.ready ~= false, "Stockfish is restarting. The watcher will restore it.")
    State.Token, State.Engine, State.Connected = data.token, data.name, true
    State.LastError = nil
    if type(data.elo) == "table" and type(data.elo.min) == "number" and type(data.elo.max) == "number" then
        State.EloMin, State.EloMax = data.elo.min, data.elo.max
        Config.Elo = math.clamp(Config.Elo, State.EloMin, State.EloMax)
        if controls.Elo and Config.Provider == "Stockfish" then
            controls.Elo:SetRange(State.EloMin, State.EloMax + 10)
            controls.Elo:Set(Config.Full and State.EloMax + 10 or Config.Elo)
        end
    end
    if Config.Provider == "Stockfish" then text("Engine", data.name) end
    State.UpdateWarning = data.warning
end
local function snapshot()
    local session = App.session
    local board = App.board
    if not session or not board or not board.frame or not board.frame.Parent then return nil, "Open a board" end
    if session.kind ~= "bot" and session.kind ~= "online" then return nil, "Start a match" end
    if session.over then return nil, "Match finished" end
    if session.variant and session.variant ~= "standard" and session.variant ~= "chess960" then return nil, "Variant unsupported by selected engine" end
    if session.summonPly or session.summons and next(session.summons) then return nil, "Modified position unsupported" end
    local ply = tonumber(session.viewPly) or #(session.ucis or {})
    local engine = session:engineAt(ply)
    local fen = engine:getFen()
    local turn = fen:match(" ([wb]) ")
    local reviewing = ply < #(session.ucis or {})
    if (Config.YourTurn or Config.AutoPlay) and not reviewing then
        local own = session.myColor
        if own and (turn == "w" and own ~= 1 or turn == "b" and own ~= -1) then return nil, "Waiting for your turn" end
    end
    local moves = {}
    local startFen = session.startFen or engine.startFen
    if type(startFen) == "string" and not session.summonPly then
        for index = 1, math.min(ply, #(session.ucis or {})) do moves[index] = session.ucis[index] end
    end
    return {Session = session, Board = board, Engine = engine, Fen = fen, StartFen = type(startFen) == "string" and startFen or fen, Moves = moves, Ply = ply, Chess960 = session.variant == "chess960"}
end
local function formatMove(move)
    if type(move) ~= "string" then return "No legal move" end
    return move:sub(1, 2) .. " → " .. move:sub(3, 4) .. (#move == 5 and " = " .. move:sub(5, 5):upper() or "")
end
local function thinkingTime(item, mode)
    if (mode or Config.ThinkingMode) ~= "Adaptive" then return Config.ThinkTime end
    local engine = item.Engine
    local moves = engine:legalMoves()
    local count = #moves
    if count <= 1 then return 100 end
    local tactical, promotions = 0, 0
    for _, move in ipairs(moves) do
        local _, to = ChessEngine.moveSquares64(move)
        local promotion = ChessEngine.movePromo(move)
        local capture = engine:pieceAt(to) ~= 0 or ChessEngine.moveFlag(move) == ChessEngine.F_EP
        if capture or promotion ~= 0 then tactical += 1 end
        if promotion ~= 0 then promotions += 1 end
    end
    local board = item.Fen:match("^([^ ]+)") or ""
    local _, pieces = board:gsub("[prnbqkPRNBQK]", "")
    local budget = 250 + math.min(count, 50) * 22 + pieces * 12 + tactical / count * 1000
    if engine:inCheck() then budget += 600 end
    if promotions > 0 then budget += 300 end
    if pieces <= 8 then budget *= 1.25 end
    local session = item.Session
    local side = item.Fen:match(" ([wb]) ") == "w" and 1 or -1
    local remaining = session and session.clocks and tonumber(session.clocks[side])
    if remaining and remaining == remaining and remaining < math.huge and item.Ply == #(session.ucis or {}) then
        if session.kind == "online" and type(session.turnStart) == "number" and type(App.serverNow) == "function" then
            local ok, now = pcall(App.serverNow)
            if ok and type(now) == "number" then remaining -= math.max(0, now - session.turnStart) * 1000 end
        end
        local reserve = 250 + math.clamp(State.TransportMs or 0, 0, 2000)
        local available = math.max(0, remaining - reserve)
        local increment = math.max(0, tonumber(session.tc and session.tc.inc) or 0) * 1000
        local movesLeft = math.clamp(32 - math.floor((item.Ply or 0) / 3), 12, 32)
        local allowance = math.min(available / movesLeft + increment * .65, available * .45)
        budget = math.min(budget, math.max(100, allowance))
    end
    return math.clamp(math.floor(budget / 50) * 50, 100, 3000)
end
local function analyzeGame(item, generation)
    local rating = Config.GameFull and gameMax or Config.GameElo
    local closest, delta
    for _, bot in ipairs(GameConfig.BOTS) do
        local difference = math.abs((bot.rating or 0) - rating)
        if not delta or difference < delta then closest, delta = bot, difference end
    end
    local persona = table.clone(closest or {})
    persona.rating, persona.time = rating, (item.ThinkTime or Config.ThinkTime) / 1000
    if Config.GameFull then persona.noise, persona.blunder, persona.depth = 0, 0, 20 end
    local uci, info = GameBot.think(item.StartFen, item.Moves, persona, {slice = .004, cancelled = function()
        return not Running or State.Generation ~= generation or Config.Provider ~= "Game engine"
    end})
    info = type(info) == "table" and info or {}
    return {fen = item.Fen, move = uci, pv = uci and {uci} or {}, depth = info.depth, score = type(info.score) == "number" and {type = "cp", value = info.score} or nil}
end
local function accept(result, item, generation)
    if not Running or State.Generation ~= generation or State.Snapshot ~= item or result.fen ~= item.Fen then State.Discarded += 1; return end
    local current = snapshot()
    if not current or current.Session ~= item.Session or current.Fen ~= item.Fen or current.Ply ~= item.Ply then State.Discarded += 1; return end
    if result.move and not item.Engine:moveFromUci(result.move) then
        State.LastError = "Engine recommendation was not legal in the displayed position"
        State.Errors += 1
        status("Position changed; refreshing")
        invalidate()
        return
    end
    State.Result = result
    State.ResultSnapshot = item
    text("Move", formatMove(result.move))
    local evaluation = "—"
    if result.score then
        local side = item.Fen:match(" ([wb]) ") == "w" and 1 or -1
        local value = result.score.value * side
        evaluation = result.score.type == "mate" and "Mate " .. tostring(value) or string.format("%+.2f", value / 100)
    end
    text("Evaluation", evaluation .. (result.depth and " | Depth " .. result.depth or ""))
    text("Line", Config.Variation and table.concat(result.pv or {}, "  ") or "")
    status(result.move and "Ready" or "No legal moves")
    if draw then draw() end
end
local function visible(frame)
    local item = frame
    while item do
        if item:IsA("GuiObject") and not item.Visible then return false end
        if item:IsA("ScreenGui") and not item.Enabled then return false end
        item = item.Parent
    end
    return true
end
draw = function()
    local result, item = State.Result, State.ResultSnapshot
    if not Config.Enabled or not Config.Arrows or not result or not result.move or not item or App.board ~= item.Board or not visible(item.Board.frame) then hide(); return end
    local board = item.Board
    local from = ChessEngine.algToIndex64(result.move:sub(1, 2))
    local to = ChessEngine.algToIndex64(result.move:sub(3, 4))
    local entry = board.arrows and board.arrows[arrowKey]
    if State.ArrowBoard == board and entry and entry.from == from and entry.to == to then return end
    hide()
    board:setArrow(arrowKey, from, to, Color3.fromRGB(150, 190, 70), .15)
    State.ArrowBoard = board
    State.Arrow = {From = from, To = to, Move = result.move, Native = true}
end
local function autoPlay()
    if not Running or not Config.Enabled or not Config.AutoPlay or State.AutoBusy then return false end
    local result, item = State.Result, State.ResultSnapshot
    local session = App.session
    if not result or not result.move or not item or session ~= item.Session or App.board ~= item.Board then return false end
    if session.over or session.kind ~= "bot" and session.kind ~= "online" then return false end
    local ply = #(session.ucis or {})
    if session.viewPly ~= ply or item.Ply ~= ply or session.myColor ~= 1 and session.myColor ~= -1 then return false end
    if not session:isMyTurn() or not visible(item.Board.frame) then return false end
    local engine = session:engineAt(ply)
    local fen = engine:getFen()
    if fen ~= item.Fen or result.fen ~= fen then return false end
    local side = fen:match(" ([wb]) ") == "w" and 1 or -1
    if side ~= session.myColor then return false end
    local encoded = engine:moveFromUci(result.move)
    if not encoded then return false end
    local previous = State.AutoAttempt
    local same = previous and previous.Session == session and previous.Ply == ply and previous.Fen == fen
    if same and (previous.Count >= 2 or os.clock() - previous.At < 3) then return false end
    local from, to = ChessEngine.moveSquares64(encoded)
    local promotion = ChessEngine.movePromo(encoded)
    local attempt = {Session = session, Ply = ply, Fen = fen, Count = same and previous.Count + 1 or 1, At = os.clock()}
    State.AutoAttempt, State.AutoBusy = attempt, true
    local ok, accepted = pcall(App.onBoardMove, from, to, promotion, false)
    State.AutoBusy = false
    if not Running then return false end
    if not ok then State.LastError = tostring(accepted); State.Errors += 1; status("Move unavailable"); return false end
    if accepted == true then
        State.AutoMoves = (State.AutoMoves or 0) + 1
        status("Move played")
        return true
    end
    status("Move not accepted")
    return false
end
Window = Reborn:CreateWindow({Title = "RoChess", Size = Vector2.new(510, 365), AutoScale = true, ToggleKey = "Right Shift"})
local advisor = Window:Tab("Advisor", "lightbulb")
advisor:SetColumns(2)
local main = advisor:Section("Main")
local strength, move = advisor:Section("Engine"), advisor:Section("Move")
controls.Enabled = main:Toggle({Text = "Advisor", Value = Config.Enabled, Callback = function(value)
    Config.Enabled = value
    if not value then Config.AutoPlay = false; if controls.AutoPlay then controls.AutoPlay:Set(false) end end
    changed()
end})
controls.AutoPlay = main:Toggle({Text = "Auto play", Value = Config.AutoPlay, Callback = function(value)
    Config.AutoPlay = value
    if value then Config.Enabled = true; controls.Enabled:Set(true) end
    changed()
end})
controls.Provider = strength:Dropdown({Text = "Engine", Options = {"Stockfish", "Game engine"}, Value = Config.Provider, Callback = function(value)
    Config.Provider = value
    State.RetryAt = 0
    changed()
    if updateStrength then updateStrength() end
end})
controls.Elo = strength:Slider({Text = "Elo", Min = State.EloMin, Max = State.EloMax + 10, Step = 10, Value = Config.Full and State.EloMax + 10 or Config.Elo,
    Format = function(value) return value > (Config.Provider == "Game engine" and gameMax or State.EloMax) and "Max" or tostring(value) end,
    Callback = function(value)
        if Config.Provider == "Game engine" then Config.GameFull = value > gameMax; if not Config.GameFull then Config.GameElo = value end
        else Config.Full = value > State.EloMax; if not Config.Full then Config.Elo = value end end
        changed()
    end})
strength:Paragraph("Max uses full engine strength.")
controls.Thinking = strength:Dropdown({Text = "Thinking", Options = {"Fixed", "Adaptive"}, Value = Config.ThinkingMode, Callback = function(value)
    Config.ThinkingMode = value
    if controls.FixedTime then controls.FixedTime:SetVisible(value == "Fixed") end
    if controls.Budget then controls.Budget:SetVisible(value == "Adaptive") end
    changed()
end})
controls.FixedTime = strength:Slider({Text = "Think time", Min = 100, Max = 3000, Step = 100, Value = Config.ThinkTime, Suffix = " ms", Callback = function(value) Config.ThinkTime = value; changed() end})
controls.FixedTime:SetVisible(Config.ThinkingMode == "Fixed")
controls.Budget = strength:Paragraph("Think time | Automatic")
controls.Budget:SetVisible(Config.ThinkingMode == "Adaptive")
controls.Engine = strength:Paragraph("Stockfish helper")
controls.Status = strength:Paragraph("Connecting")
controls.Reconnect = strength:Button({Text = "Reconnect", Callback = function() State.Connected = false; State.LastError = nil; State.RetryAt = 0; invalidate(); status("Reconnecting to Stockfish") end})
controls.Reconnect:SetTooltip("Retry the helper connection now. Open Instructions for installation or restart steps.")
controls.Setup = strength:Button({Text = "Copy setup command", Callback = function()
    if type(setclipboard) == "function" then setclipboard(setupCommand); status("Setup command copied") end
end})
local instructions = Window:Tab("Instructions", "book-open")
instructions:SetColumns(2)
local installHelp = instructions:Section("Set up Stockfish")
installHelp:Paragraph("1. On your Windows PC, open PowerShell, copy the setup command below and paste it there. Administrator access is not needed. Run this once to install or update the helper.")
installHelp:Button({Text = "Copy setup command", Callback = function() if type(setclipboard) == "function" then setclipboard(setupCommand); status("Setup command copied") end end})
installHelp:Paragraph("2. Allow a few minutes for the first download. Setup installs the engine and a background watcher that starts at Windows login and restarts the helper if it stops. Later script runs connect without opening PowerShell.")
installHelp:Paragraph("3. In Advisor, select Stockfish and press Reconnect. Start a match; arrows appear on your turn. Keep the helper installed on the same PC running Roblox.")
local repairHelp = instructions:Section("If Stockfish disconnects")
repairHelp:Paragraph("The watcher normally reconnects automatically within a few seconds. Reconnect retries the connection immediately after the helper starts; it does not launch a Windows program.")
repairHelp:Button({Text = "Copy restart command", Callback = function() if type(setclipboard) == "function" then setclipboard(restartCommand); status("Restart command copied") end end})
repairHelp:Paragraph("Paste the restart command in PowerShell if the watcher was closed. If you installed an older helper, run the setup command once again to install the watcher. Existing engine downloads are reused.")
repairHelp:Paragraph("Waiting for your turn or Start a match means no recommendation is due for the displayed position yet.")
updateStrength = function()
    local builtin = Config.Provider == "Game engine"
    controls.Elo:SetRange(builtin and 100 or State.EloMin, (builtin and gameMax or State.EloMax) + 10)
    controls.Elo:Set(builtin and (Config.GameFull and gameMax + 10 or Config.GameElo) or (Config.Full and State.EloMax + 10 or Config.Elo))
    controls.Reconnect:SetVisible(not builtin)
    controls.Setup:SetVisible(not builtin)
    text("Engine", builtin and "Vortex | Game engine" or State.Engine or "Stockfish helper")
    status(builtin and "Waiting for a position" or "Connecting")
end
updateStrength()
controls.Move = move:Paragraph("Waiting for a position")
controls.Evaluation = move:Paragraph("—")
move:Toggle({Text = "Move arrow", Value = Config.Arrows, Callback = function(value) Config.Arrows = value; save(); draw() end})
move:Toggle({Text = "Your turn only", Value = Config.YourTurn, Callback = function(value) Config.YourTurn = value; changed() end})
move:Toggle({Text = "Show line", Value = Config.Variation, Callback = function(value) Config.Variation = value; save(); text("Line", value and State.Result and table.concat(State.Result.pv or {}, "  ") or "") end})
controls.Line = move:Paragraph("")
local function unload()
    if not Running then return end
    Running = false
    invalidate()
    save()
    for _, connection in ipairs(connections) do connection:Disconnect() end
    Reborn:Unload()
    if _G.RoChessAdvisor and _G.RoChessAdvisor.Config == Config then _G.RoChessAdvisor = nil end
end
local function background(owner, profile)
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
end
background(Window, "Rochess")
move:Button({Text = "Unload", Callback = unload})
local nextSnapshot = 0
connections[#connections + 1] = RunService.Heartbeat:Connect(function()
    if not Running or os.clock() < nextSnapshot then return end
    if type(setthreadidentity) == "function" then setthreadidentity(8) end
    nextSnapshot = os.clock() + .1
    if not Config.Enabled then
        if State.Key then invalidate() end
        status("Off")
        return
    end
    local ok, item, reason = pcall(snapshot)
    if not ok then State.LastError = tostring(item); if State.Key then invalidate() end; status("Waiting for board"); return end
    if not item then if State.Key then invalidate() end; status(reason); return end
    local key = item.Fen .. "|" .. tostring(item.Session) .. "|" .. item.Ply .. "|" .. Config.Provider .. "|" .. tostring(Config.Full) .. "|" .. Config.Elo .. "|" .. tostring(Config.GameFull) .. "|" .. Config.GameElo .. "|" .. Config.ThinkingMode .. "|" .. Config.ThinkTime
    if key ~= State.Key then
        invalidate()
        State.Key, State.Snapshot = key, item
        State.Pending = {Item = item, Generation = State.Generation}
        text("Move", "Calculating…")
        text("Evaluation", "—")
        text("Line", "")
    end
    local drawn, drawError = pcall(draw)
    if not drawn then hide(); State.LastError = tostring(drawError); State.Errors += 1 end
    local played, playError = pcall(autoPlay)
    if not played then State.AutoBusy = false; State.LastError = tostring(playError); State.Errors += 1 end
end)
task.spawn(function()
    while Running do
        if Config.Provider == "Stockfish" and not State.Connected and os.clock() >= (State.RetryAt or 0) then
            local ok, err = pcall(connectHelper)
            if not ok then State.RetryAt = os.clock() + 5; State.LastError = tostring(err); status("Stockfish offline | Instructions") end
        end
        if Running and Config.Enabled and (Config.Provider == "Game engine" or State.Connected) and State.Pending then
            local pending = State.Pending
            State.Pending = nil
            local item = pending.Item
            status("Calculating")
            State.Requests += 1
            local timed, budget = pcall(thinkingTime, item)
            item.ThinkTime = timed and budget or Config.ThinkTime
            if not timed then State.LastError = tostring(budget); State.Errors += 1 end
            State.ThinkTimeUsed = item.ThinkTime
            text("Budget", "Think time | " .. tostring(item.ThinkTime) .. " ms")
            local builtin = Config.Provider == "Game engine"
            local ok, result
            local started = os.clock()
            if builtin then ok, result = pcall(analyzeGame, item, pending.Generation)
            else ok, result = pcall(call, "/analyze", {fen = item.Fen, startFen = item.StartFen, moves = item.Moves, full = Config.Full, elo = Config.Elo, milliseconds = item.ThinkTime, chess960 = item.Chess960}) end
            if ok then State.TransportMs = math.clamp((State.TransportMs or 0) * .8 + math.max(0, (os.clock() - started) * 1000 - item.ThinkTime) * .2, 0, 2000) end
            if ok then
                local applied, err = pcall(accept, result, item, pending.Generation)
                if not applied then State.Errors += 1; State.LastError = tostring(err); status("Position unavailable") end
            elseif Running and State.Generation == pending.Generation then
                State.LastError = tostring(result)
                State.Connected, State.RetryAt = false, os.clock() + 3
                invalidate()
                status(builtin and "Game engine unavailable" or "Helper disconnected")
            end
        end
        task.wait(.1)
    end
end)
_G.RoChessAdvisor = {Build = "1.4", Config = Config, State = State, Unload = unload, Refresh = changed, Helpers = {Snapshot = snapshot, FormatMove = formatMove, AnalyzeGame = analyzeGame, AutoPlay = autoPlay, ThinkingTime = thinkingTime}, Controls = controls}

