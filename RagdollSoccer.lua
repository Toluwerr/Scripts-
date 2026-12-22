local outerState = ... 
if game.GameId ~= 10770730129 then error("Open Ragdoll Soccer before running this script.") end
setthreadidentity(8)
local Reborn = assert(loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)), "@Reborn"))()
assert(type(Reborn) == "table" and type(Reborn.CreateWindow) == "function" and type(Reborn.Destroy) == "function", "Reborn could not load")
local env = getgenv()
local resetDefaults = env.__PoopSoccerResetDefaults == true
env.__PoopSoccerResetDefaults = nil
local previous = env.__PoopSoccer
local retainedSettings = not resetDefaults and type(previous) == "table" and type(previous.settings) == "table" and table.clone(previous.settings)
local retainedShots = not resetDefaults and type(previous) == "table" and type(previous.shots) == "table" and previous.shots
local retainedClosed = not resetDefaults and type(previous) == "table" and previous.window and previous.window.Closed
if env.__PoopSoccerLife then env.__PoopSoccerLife.cleanup() end
local life = {active = true, cleaners = {}, errors = {}}
function life.alive() return life.active end
function life.onCleanup(fn)
    if not life.active then fn(); return function() end end
    table.insert(life.cleaners, fn)
    return function()
        local index = table.find(life.cleaners, fn)
        if index then table.remove(life.cleaners, index) end
    end
end
function life.connect(signal, fn)
    local connection = signal:Connect(function(...)
        if life.active then fn(...) end
    end)
    life.onCleanup(function() connection:Disconnect() end)
    return connection
end
function life.override(object, key, value)
    local original = object[key]
    local frozen = table.isfrozen(object)
    if frozen then setreadonly(object, false) end
    object[key] = value
    if frozen then setreadonly(object, true) end
    local restored = false
    local unregister
    local function restore()
        if restored then return end
        restored = true
        if unregister then unregister() end
        if object[key] == value then
            local currentlyFrozen = table.isfrozen(object)
            if currentlyFrozen then setreadonly(object, false) end
            object[key] = original
            if currentlyFrozen then setreadonly(object, true) end
        end
    end
    unregister = life.onCleanup(restore)
    return restore
end
function life.cleanup()
    if not life.active then return end
    life.active = false
    local cleaners = life.cleaners
    life.cleaners = {}
    for i = #cleaners, 1, -1 do
        local ok, err = pcall(cleaners[i])
        if not ok then table.insert(life.errors, tostring(err)) end
    end
end
life.onCleanup(function() Reborn:Destroy() end)
env.__PoopSoccerLife = life
if outerState then outerState.onCleanup(life.cleanup) end

local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Tags = game:GetService("CollectionService")
local Http = game:GetService("HttpService")
local player = Players.LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local gameModules = shared:WaitForChild("Game")
local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Game")
local function module(parent, name) return require(parent:WaitForChild(name, 15)) end
local Dribble = module(client, "DribbleClient")
local Ball = module(client, "BallView")
local Mannequin = module(client, "MannequinClient")
local Flight = module(gameModules:WaitForChild("Kick"), "Flight")
local Families = module(gameModules.Kick, "Families")
local Strike = module(gameModules.Kick, "Strike")
local KickPlan = module(gameModules.Kick, "Plan")
local KickRules = module(gameModules.Kick, "Rules")
local Path = module(gameModules:WaitForChild("Dribble"), "BallPath")
local Contacts = module(gameModules.Dribble, "Contacts")
local Tuning = module(gameModules:WaitForChild("MannequinAnimation"), "Tuning")
local PokeLegs = module(gameModules.MannequinAnimation, "PokeLegs")
local Net = module(shared, "Net")
local kickPlanRemote = Net:RemoteEvent("KickPlan")
local kickCancelRemote = Net:RemoteEvent("KickCancel")

local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
local defaults = {
    mouseBall = false,
    collisionHook = false,
    hookSpeed = 100,
    shooting = true, style = "Finesse", corner = "Auto", curve = "Automatic",
    power = 100, spin = 50, assist = false, shotMove = "None",
    passing = true, autoPass = false, passType = "Auto", passVisual = true, 
    speedEnabled = false, speed = 1.5, sprint = false, fly = false, flySpeed = 60,
    trajectory = true, marker = true, notifications = true,
    aimDot = true,
    autoPoke = true, noPokeCooldown = false, noSlideCooldown = false,
    jumpEnabled = true, infiniteJump = true, jumpHeight = 18, playerHitboxes = false, playerHitboxSize = 12, hitboxVisuals = true, ballExpander = true, ballHitboxRadius = 4, ballHitboxVisual = true,
    freezeBall = false, goalGuard = false,
    ballGlue = true, ballOrbit = false, ballGrabRange = 24, orbitRadius = 4, orbitSpeed = 32,
    antiRagdoll = true, antiSlide = true,
    autoGK = false, gkPosition = false,
    antiAFK = true, rejoinGK = true, performance = true, reducePostEffects = true, keepShadows = false, fpsCap = 240,
}
local S: any = {version = "0.72", settings = table.clone(defaults), shots = retainedShots or {}, status = "Ready | F to shoot", pokeStatus = "Watching the opposing ball carrier", pokeHistory = {}, busy = false, controls = {}, }
S.defaults = table.freeze(table.clone(defaults))
local settingsPath = "Poop/soccer.settings.json"
pcall(function()
    if not resetDefaults and isfile(settingsPath) then
        local saved = Http:JSONDecode(readfile(settingsPath))
        if type(saved) == "table" then
            for k, v in pairs(defaults) do
                if type(saved[k]) == type(v) then S.settings[k] = saved[k] end
            end
        end
    end
end)
if retainedSettings then
    for k, v in pairs(defaults) do
        if type(retainedSettings[k]) == type(v) then S.settings[k] = retainedSettings[k] end
    end
end

for key, default in pairs(defaults) do
    if type(default) == "number" and not finite(S.settings[key]) then S.settings[key] = default end
end
S.settings.speed = math.clamp(S.settings.speed, 0.5, 4)
S.settings.flySpeed = math.clamp(S.settings.flySpeed, 5, 200)
S.settings.power = math.clamp(S.settings.power, 50, 108)
S.settings.spin = math.clamp(S.settings.spin, 0, 70)
local styles = {"Power", "Finesse", "Trivela", "Laced", "Knuckleball (low spin)", "Curve"}
local shotMoves = {"None", "Ronaldo chop", "Knock-on", "La Croqueta", "Cruyff turn", "Elastico", "Step over", "Roulette", "Rainbow flick", "Fake step over"}
if not table.find(shotMoves, S.settings.shotMove) then S.settings.shotMove = "None" end
local corners = {"Auto", "Top left", "Top right", "Low left", "Low right", "Centre"}
if not table.find({"Auto", "Ground", "Lofted"}, S.settings.passType) then S.settings.passType = "Auto" end
if not table.find(styles, S.settings.style) then S.settings.style = "Power" end
if not table.find(corners, S.settings.corner) then S.settings.corner = "Auto" end
if not table.find({"Automatic", "Left", "Right"}, S.settings.curve) then S.settings.curve = "Automatic" end
env.__PoopSoccer = S
local cfg = S.settings
cfg.curve = "Automatic"
local function save()
    local ok, err = pcall(function()
        if not isfolder("Poop") then makefolder("Poop") end
        writefile(settingsPath, Http:JSONEncode(cfg))
    end)
    S.saveError = if ok then nil else tostring(err)
    return ok, err
end
local notifySink
local function notify(title, message, force)
    if (not cfg.notifications and not force) or not notifySink or not life.alive() then return end
    local identity = getthreadidentity()
    setthreadidentity(8)
    local ok, err = pcall(notifySink, title, message)
    setthreadidentity(identity)
    if not ok then S.notificationError = tostring(err) end
end
local function root()
    local char = player.Character
    return char and char:FindFirstChild("Root")
end
local function now() return workspace:GetServerTimeNow() end
local function ownState() return Dribble.kickState() end

local nativeHoldFree = Dribble.holdFree
local externalHoldUntil = 0
local releaseGuard
local function guardHoldUntil()
    return if releaseGuard then math.min(now() + 0.2, releaseGuard.started + 1) else 0
end
life.override(Dribble, "holdFree", function(untilTime)
    externalHoldUntil = untilTime
    return nativeHoldFree(math.max(untilTime, guardHoldUntil()))
end)
local function clearReleaseGuard(reason)
    if not releaseGuard then return end
    releaseGuard.ended = reason
    releaseGuard.duration = now() - releaseGuard.started
    releaseGuard = nil
    nativeHoldFree(externalHoldUntil)
end
local function guardRelease(sample)
    releaseGuard = {ball = sample.ball, pid = sample.pid + 1, character = player.Character, started = now()}
    S.releaseGuard = releaseGuard
    nativeHoldFree(math.max(externalHoldUntil, guardHoldUntil()))
end
life.onCleanup(function() clearReleaseGuard("Hub unloaded") end)
life.connect(Run.PreSimulation, function()
    if not releaseGuard then return end
    local r = root()
    local b = Ball.getBall()
    if not r or player.Character ~= releaseGuard.character or b ~= releaseGuard.ball then
        clearReleaseGuard("Character or ball changed")
        return
    end
    local pid = b:GetAttribute("PossessionId")
    if pid and pid ~= releaseGuard.pid and pid ~= releaseGuard.pid - 1 then
        clearReleaseGuard("Another touch")
        return
    end
    local position = Ball.getPosition()
    if position and (position - r.Position).Magnitude > 9 then
        clearReleaseGuard("Ball cleared reach")
    elseif now() - releaseGuard.started >= 1 then
        clearReleaseGuard("Release ended")
    else
        nativeHoldFree(math.max(externalHoldUntil, guardHoldUntil()))
    end
end)
local function possessionId()
    local b = Ball.getBall()
    return b and b:GetAttribute("PossessionId")
end
local function mouth(ball)
    local lines = Contacts.goalLines()
    local char = player.Character
    if not lines or not char then return nil end
    local area = module(gameModules, "KeeperRules").area(char:GetAttribute("Team"))
    if not area or (area.side ~= -1 and area.side ~= 1) then return nil end
    local out = -area.side
    local line = lines[if out == 1 then 2 else 1]
    if not finite(line) then return nil end

    local radius = if ball then ball.Size.X * 0.5 else 0.84
    local ok, params = pcall(function()
        return module(gameModules.BallSim, "World").params()
    end)
    if ok and params and finite(params.radius) and params.radius > 0 then
        radius = params.radius
    end

    local boundsOk, bounds = pcall(function()
        return module(gameModules, "PitchBounds").get()
    end)
    if boundsOk and bounds and type(bounds.goals) == "table" then
        for _, goal in ipairs(bounds.goals) do
            if goal.side == out and typeof(goal.lo) == "Vector3" and typeof(goal.hi) == "Vector3"
                and finite(goal.lo.Y) and finite(goal.hi.Y) and finite(goal.lo.Z) and finite(goal.hi.Z)
                and goal.hi.Y > goal.lo.Y and goal.hi.Z > goal.lo.Z then
                return {
                    x = line, z = (goal.lo.Z + goal.hi.Z) * 0.5,
                    out = out, width = (goal.hi.Z - goal.lo.Z) * 0.5,
                    ground = goal.lo.Y, top = goal.hi.Y, radius = radius,
                }
            end
        end
    end

    for _, frame in ipairs(Tags:GetTagged("SoccerGoalFrame")) do
        if frame:IsA("BasePart") and frame:IsDescendantOf(workspace) and (frame.Position.X - area.centre.X) * out > 0 then
            local scale = frame.Size.Y / 9.142857142857142
            local ground = frame.Position.Y - frame.Size.Y / 2
            return {
                x = line, z = frame.Position.Z,
                out = out, width = 13.071428571428571 * scale,
                ground = ground, top = ground + 8.714285714285714 * scale, radius = radius,
            }
        end
    end
    return nil
end
local function ballSample()
    local b = Ball.getBall()
    local r = root()
    if not b or not r then return nil, "Spawn on the pitch first" end
    local at = now()
    local state = ownState()
    if state then
        if not finite(state.pid) then return nil, "Ball possession is syncing; try again" end
        return {ball = b, from = Path.sample(state.seg, at, state.P), time = at, state = state, pid = state.pid}
    end
    local source = Ball.getSource()
    local position = Ball.getPosition()
    if not position then return nil, "Ball is unavailable" end
    if (r.Position - position).Magnitude > 11 then return nil, "Get close to the ball or take possession" end
    if source ~= "free" and source ~= "released" then return nil, "Another player has possession" end
    local sample = Ball.freeSample(at)
    if not sample or sample == Vector3.zero then sample = position end
    local pid = possessionId()
    if not finite(pid) then return nil, "Ball possession is syncing; try again" end
    return {ball = b, from = sample, time = at, pid = pid}
end
local PlayerMotion = (function()
    local M = {}
    local observations = setmetatable({}, {__mode = "k"})
    local function flat(v) return Vector3.new(v.X, 0, v.Z) end
    local function unit(v) return if v.Magnitude > 0.0001 then v.Unit else Vector3.new(1, 0, 0) end
    local function bounded(v, limit) return if v.Magnitude > limit then v.Unit * limit else v end
    local function stateObject() return game.ReplicatedStorage:FindFirstChild("ProState") end
    function M.restart()
        local state = stateObject()
        if not state then return nil end
        local phase = state:GetAttribute("Phase")
        if phase ~= "Restart" and phase ~= "Dead" then return nil end
        return {kind = state:GetAttribute("Restart"), team = state:GetAttribute("RestartTeam"),
            taker = state:GetAttribute("Taker"), spot = state:GetAttribute("TakerSpot"),
            ball = state:GetAttribute("RestartAt"), walkAt = state:GetAttribute("WalkUpAt"),
            bannerAt = state:GetAttribute("BannerAt"), phase = phase}
    end
    local function actor(model, other, at)
        local r = model:FindFirstChild("Root")
        if not r or not r:IsA("BasePart") then return nil end
        local id = model:GetAttribute("DribbleId")
        if type(id) ~= "number" or id == 0 then return nil end
        local cm = model:FindFirstChildOfClass("ControllerManager")
        local ground = cm and cm:FindFirstChild("GroundController")
        local speed = math.max(cm and cm.BaseMoveSpeed or 26, 1)
        local velocity = bounded(flat(r.AssemblyLinearVelocity), math.max(speed * 1.25, 32))
        local old = observations[model]
        local acceleration = Vector3.zero
        local uncertainty = 0.3
        if old and at - old.at > 0.035 and at - old.at < 0.4 then
            acceleration = bounded((velocity - old.velocity) / (at - old.at), 45)
            uncertainty += math.min((velocity - old.velocity).Magnitude * 0.12, 1.8)
        end
        if not old or at - old.at >= 0.06 then observations[model] = {at = at, velocity = velocity} end
        local animated = model:GetAttribute("BodyState") == "Animated"
        return {id = id, player = other, model = model, pos = r.Position, vel = velocity,
            acceleration = acceleration, uncertainty = uncertainty, speed = speed,
            accel = speed / math.max(ground and ground.AccelerationTime or 0.18, 0.06),
            available = animated, team = model:GetAttribute("Team"), role = model:GetAttribute("Role")}
    end
    M.actor = actor
    local function reachTime(a, point, reach, reaction)
        local delta = flat(point - a.pos)
        local distance = math.max(delta.Magnitude - reach, 0)
        if distance <= 0 then return 0 end
        local direction = unit(delta)
        local closing = math.clamp(a.vel:Dot(direction), -a.speed, a.speed)
        local delay = reaction or 0.1
        distance = math.max(distance - math.max(closing, 0) * delay, 0)
        if distance == 0 then return delay end
        local acceleration = math.max(a.accel, 1)
        local accelerateFor = math.max(a.speed - closing, 0) / acceleration
        local accelerateDistance = closing * accelerateFor + 0.5 * acceleration * accelerateFor * accelerateFor
        if distance <= accelerateDistance then
            return delay + (-closing + math.sqrt(closing * closing + 2 * acceleration * distance)) / acceleration
        end
        return delay + accelerateFor + (distance - accelerateDistance) / a.speed
    end
    M.reachTime = reachTime
    life.onCleanup(function() table.clear(observations) end)
    return M
end)()

local function opponents(includeAllies)
    local char = player.Character
    local team = char and char:GetAttribute("Team")
    local result = {}
    for _, model in ipairs(workspace:GetChildren()) do
        if model:IsA("Model") and model ~= char then
            local otherRoot = model:FindFirstChild("Root")
            local otherTeam = model:GetAttribute("Team")
            if otherRoot and otherRoot:IsA("BasePart") and otherTeam and (includeAllies or otherTeam ~= team) then
                local actor = PlayerMotion.actor(model, Players:GetPlayerFromCharacter(model), now())
                table.insert(result, {root = otherRoot, model = model, actor = actor, enemy = otherTeam ~= team})
            end
        end
    end
    return result
end
local function targetFor(goal, from, configuration)
    local options = configuration or cfg
    local radius = goal.radius or 0.84
    local side = math.max(0, goal.width - radius - 1.25)
    local top = goal.top - radius - 1.1
    local low = goal.ground + radius + 1.15
    if low > top then
        low = (goal.ground + goal.top) * 0.5
        top = low
    end
    local function point(left, high)
        return Vector3.new(goal.x, if high then top else low, goal.z + (if left then -1 else 1) * goal.out * side)
    end
    if options.corner == "Top left" then return point(true, true) end
    if options.corner == "Top right" then return point(false, true) end
    if options.corner == "Low left" then return point(true, false) end
    if options.corner == "Low right" then return point(false, false) end
    if options.corner == "Centre" then return Vector3.new(goal.x, (top + low) / 2, goal.z) end
    local enemies = opponents()
    local ranked = {}
    for _, candidate in ipairs({point(true, true), point(false, true), point(true, false), point(false, false)}) do
        local score = if candidate.Y > (top + low) / 2 then 3 else 0
        local closest = 80
        for _, enemy in ipairs(enemies) do
            local predicted = enemy.root.Position + enemy.root.AssemblyLinearVelocity * 0.15
            local flatDistance = Vector2.new(predicted.X - candidate.X, predicted.Z - candidate.Z).Magnitude
            closest = math.min(closest, flatDistance)
        end
        score = score + closest - (candidate - from).Magnitude * 0.012
        table.insert(ranked, {point = candidate, score = score})
    end
    table.sort(ranked, function(a, b) return a.score > b.score end)
    local points = {}
    for _, item in ipairs(ranked) do table.insert(points, item.point) end
    return points[1], points
end
local function profile(style, from, target, configuration)
    local options = configuration or cfg
    local familyName = if style == "Curve" then "Finesse" elseif style == "Knuckleball (low spin)" then "Power" else style
    local family = Families[familyName] or Families.Power
    local side = 0
    local back = family.back or 0
    if style == "Finesse" or style == "Curve" or style == "Trivela" then
        local direction = if options.curve == "Left" then 1 elseif options.curve == "Right" then -1 else math.sign((target.Z - from.Z) * (target.X - from.X))
        if direction == 0 then direction = 1 end
        side = options.spin * direction
    end
    if style == "Knuckleball (low spin)" then back = 0 end
    local speed = family.speed[2] * 1.05 * math.clamp(options.power, 50, 108) / 100
    return familyName, speed, side, back
end

local function goalPassage(simulation, goal, radius)
    local lowerZ = goal.z - goal.width + radius + 0.4
    local upperZ = goal.z + goal.width - radius - 0.4
    local lowerY = goal.ground + radius - 0.12
    local upperY = goal.top - radius - 0.4
    if lowerZ > upperZ or lowerY > upperY or not simulation.pos[1] then
        return nil, "Invalid goal passage"
    end
    local firstDepth = (simulation.pos[1].X - goal.x) * goal.out
    if firstDepth >= radius then return nil, "Ball is already behind the goal line" end
    local entered = firstDepth >= -radius
    local centre = if firstDepth == 0 then simulation.pos[1] else nil
    local minZ, maxZ, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
    local function include(point)
        minZ, maxZ = math.min(minZ, point.Z), math.max(maxZ, point.Z)
        minY, maxY = math.min(minY, point.Y), math.max(maxY, point.Y)
    end
    local function correction(minimum, maximum, lower, upper)
        local lowError = math.max(0, lower - minimum)
        local highError = math.min(0, upper - maximum)
        if lowError > 0 and highError < 0 then
            return (lowError + highError) * 0.5
        end
        return lowError + highError
    end
    if entered then include(simulation.pos[1]) end
    for i = 2, simulation.n do
        local a, b = simulation.pos[i - 1], simulation.pos[i]
        local da, db = (a.X - goal.x) * goal.out, (b.X - goal.x) * goal.out
        if not entered and da < -radius and db >= -radius then
            entered = true
            include(a:Lerp(b, (-radius - da) / (db - da)))
        end
        if entered then
            if db < -radius then return nil, "Shot turns back before entering the goal" end
            if da < 0 and db >= 0 then centre = a:Lerp(b, -da / (db - da)) end
            if da < radius and db >= radius then
                local exit = a:Lerp(b, (radius - da) / (db - da))
                include(exit)
                local margin = math.min(minZ - lowerZ, upperZ - maxZ, minY - lowerY, upperY - maxY)
                return {
                    valid = margin >= 0,
                    shiftZ = correction(minZ, maxZ, lowerZ, upperZ),
                    shiftY = correction(minY, maxY, lowerY, upperY),
                    position = exit, centre = centre,
                    time = (i - 2 + (radius - da) / (db - da)) * Flight.STEP,
                    margin = margin,
                    minZ = minZ, maxZ = maxZ, minY = minY, maxY = maxY,
                }
            end
            include(b)
        end
    end
    return nil, "Shot does not fully cross the goal line"
end

local function choiceKey(options)
    return table.concat({options.style, options.corner, options.curve, tostring(options.power), tostring(options.spin)}, ":")
end

local function frameContact(frames, position, velocity, gravity, duration, radius)
    local firstTime, firstPoint
    local endpoint = position + velocity * duration - Vector3.yAxis * (gravity * 0.5 * duration * duration)
    local margin = Vector3.one * (radius + 0.05)
    local lo, hi = position:Min(endpoint) - margin, position:Max(endpoint) + margin
    for _, frame in ipairs(frames) do
        if frame.lo and frame.hi and (frame.hi.X < lo.X or frame.lo.X > hi.X or frame.hi.Y < lo.Y
            or frame.lo.Y > hi.Y or frame.hi.Z < lo.Z or frame.lo.Z > hi.Z) then continue end
        local time, point = frame:sweep(position, velocity, gravity, duration, radius)
        if finite(time) and point and time >= 0 and time <= duration
            and (not firstTime or time < firstTime) then
            firstTime, firstPoint = time, point
        end
    end
    return firstTime, firstPoint
end

local sharedFlightSolutions = {}
local sharedFlightCount = 0
local function makeMemoFlight(native, budget)
    local flight = table.clone(native)
    local stats = {solves = 0, warm = 0, exact = 0, cold = 0}
    local cache = sharedFlightSolutions
    function flight.solve(from, target, speed, side, back, params, ground, maximum, minimum)
        stats.solves += 1
        if budget then budget() end
        local key = table.concat({target.X, target.Y, target.Z, speed, side, back, params.gravity, params.airDrag,
            params.curve, params.friction, params.roll, params.rollDrag, params.bounce, ground, maximum or 0, minimum or 0}, ":")
        local previous = cache[key]
        local result
        if previous and os.clock() - previous.at < 8 and (from - previous.from).Magnitude < 12 then
            if (from - previous.from).Magnitude < 0.00001 then
                stats.exact += 1
                return previous.velocity, previous.spin, previous.time, previous.miss
            end
            stats.warm += 1
            local flat = (target - from) * Vector3.new(1, 0, 1)
            local range = flat.Magnitude
            local forward = if range > 0.001 then flat / range else Vector3.new(0, 0, -1)
            local pitch = math.atan2(previous.velocity.Y, (previous.velocity * Vector3.new(1, 0, 1)).Magnitude)
            local delta = math.atan2(forward.Z, forward.X) - math.atan2(previous.velocity.Z, previous.velocity.X)
            local yaw = math.atan2(math.sin(delta), math.cos(delta))
            local stop = {from = from, dir = forward, dist = range}
            local best, unchanged = nil, 0
            for _ = 1, 8 do
                if budget then budget() end
                pitch = math.clamp(pitch, minimum or math.rad(-10), maximum or math.rad(70))
                local direction = CFrame.Angles(0, yaw, 0) * forward
                local velocity = (direction * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)) * speed
                local spin = flight.spinFrom(direction, side, back)
                local simulation = flight.simulate(from, velocity, spin, 0, params, ground,
                    math.min(range / math.max(speed, 1) * 3 + 0.5, 12), stop)
                local t, ey, ez = native.missAt(simulation, from, target)
                if not t then break end
                local miss = math.sqrt(ey * ey + ez * ez)
                if not best or miss < best.miss then
                    unchanged = 0
                    best = {velocity = velocity, spin = spin, time = t, miss = miss}
                else unchanged += 1 end
                if miss < 0.05 or unchanged >= 2 then break end
                pitch += ey / math.max(range, 1) * 0.9
                yaw -= ez / math.max(range, 1) * 0.9
            end
            if best and best.miss <= 1.1 then result = best end
        end
        if not result then
            stats.cold += 1
            local flat = (target - from) * Vector3.new(1, 0, 1)
            local range = flat.Magnitude
            local forward = if range > 0.001 then flat / range else Vector3.new(0, 0, -1)
            local stop = {from = from, dir = forward, dist = range}
            local travel = range / math.max(speed, 1)
            local pitch = math.atan2(target.Y - from.Y + params.gravity * 0.5 * travel * travel, math.max(range, 1))
            local yaw = 0
            -- Preserve the native eight-step update; call this clone's simulator so its budget applies.
            for _ = 1, 8 do
                if budget then budget() end
                pitch = math.clamp(pitch, minimum or math.rad(-10), maximum or math.rad(70))
                local direction = CFrame.Angles(0, yaw, 0) * forward
                local velocity = (direction * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)) * speed
                local spin = flight.spinFrom(direction, side, back)
                local simulation = flight.simulate(from, velocity, spin, 0, params, ground,
                    math.min(travel * 3 + 0.5, 12), stop)
                local time, ey, ez = native.missAt(simulation, from, target)
                if time then
                    local miss = math.sqrt(ey * ey + ez * ez)
                    if not result or miss < result.miss then result = {velocity = velocity, spin = spin, time = time, miss = miss} end
                    if miss < 0.05 then break end
                    pitch += ey / math.max(range, 1) * 0.9
                    yaw -= ez / math.max(range, 1) * 0.9
                else
                    if not result or result.time ~= result.time then
                        result = {velocity = velocity, spin = spin, time = math.huge, miss = math.huge}
                    end
                    pitch = math.min(pitch + math.rad(8), maximum or math.rad(70))
                end
            end
            if budget then budget() end

        end
        if finite(result.time) and result.time > 0 and finite(result.miss) and result.miss <= 1.1 then
            if not cache[key] then sharedFlightCount += 1 end
            if sharedFlightCount > 96 then table.clear(cache); sharedFlightCount = 1 end
            result.from, result.at = from, os.clock()
            cache[key] = result
        end
        return result.velocity, result.spin, result.time, result.miss
    end
    flight.memoStats = stats
    return flight
end

local shotSlice = os.clock()
local function shotBudget()
    if not S.busy or not S.shotPlanning then return end
    if not life.alive() then error("Hub unloaded", 0) end
    local at = os.clock()
    if at - shotSlice >= 0.006 then
        S.shotWorkSliceMs = math.max(S.shotWorkSliceMs or 0, (at - shotSlice) * 1000)
        Run.Heartbeat:Wait()
        shotSlice = os.clock()
    end
end
local ShotFlight = makeMemoFlight(Flight, shotBudget)
S.shotPhysics = ShotFlight


local function makeShotPlanner(Flight, budget)
    local function validVector(value)
        return typeof(value) == "Vector3" and finite(value.X) and finite(value.Y) and finite(value.Z)
    end

    local function constrainInputs(familyName, from, target, speed, side, back)
        if not finite(speed) or speed <= 0 or not finite(side) or not finite(back) then return nil end
        local family = Families[familyName]
        if not family then return nil end

        local maximum = math.max(family.speed[2], family.shotSpeed and family.shotSpeed[2] or 0)
            * KickRules.Server.SpeedSlack * KickRules.KickButton.FullPower
        if finite(maximum) and maximum > 0 then
            speed = math.min(speed, maximum * 0.9999)
        end

        local flat = (target - from) * Vector3.new(1, 0, 1)
        if flat.Magnitude > 0.001 then
            local spin = Flight.spinFrom(flat.Unit, side, back)
            local maxSpin = KickRules.Server.MaxSpin
            if not validVector(spin) then return nil end
            if finite(maxSpin) and maxSpin > 0 and spin.Magnitude > maxSpin then
                local scale = maxSpin * 0.9999 / spin.Magnitude
                side, back = side * scale, back * scale
            end
        end

        return speed, side, back
    end

    local function physicsContext(sample)
        local world = module(gameModules.BallSim, "World")
        return {
            params = Flight.params(sample.ball), groundY = Ball.groundBallY(),
            frames = world.get().frames, frameParams = world.params(),
        }
    end

    local function clearsFrames(simulation, passage, context)
        local frames, params = context.frames, context.frameParams
        if not frames or #frames == 0 then return true end
        local step = Flight.STEP
        for i = 1, simulation.n - 1 do
            local at = (i - 1) * step
            local duration = math.min(step, passage.time - at)
            if duration <= 0 then break end
            if budget and i % 12 == 1 then budget() end
            local rolling = simulation.rollAt and at >= simulation.rollAt
            local time = frameContact(frames, simulation.pos[i], simulation.vel[i],
                if rolling then 0 else params.gravity, duration, params.radius)
            if time then return false end
        end
        return true
    end

    local function sameParams(previous, current)
        if type(previous) ~= "table" or type(current) ~= "table" then return false end
        for key, value in pairs(previous) do
            local kind = type(value)
            if (kind ~= "number" and kind ~= "boolean" and kind ~= "string") or current[key] ~= value then
                return false
            end
        end
        for key in pairs(current) do
            if previous[key] == nil then return false end
        end
        return true
    end

    local function fitShot(sample, target, goal, family, speed, side, back, attempts, context)
        if not validVector(sample.from) or not validVector(target) then return nil end
        speed, side, back = constrainInputs(family, sample.from, target, speed, side, back)
        if not speed then return nil end
        local radius = goal.radius or sample.ball.Size.X * 0.5
        context = context or physicsContext(sample)
        local params, groundY = context.params, context.groundY
        local startDepth = (sample.from.X - goal.x) * goal.out
        if startDepth >= radius then return nil end
        local closeRange = startDepth >= -radius
        local solveX = if closeRange then goal.x + goal.out * (radius + 0.25) else goal.x
        local aim = Vector3.new(solveX, target.Y, target.Z)
        local best, bestError, blockedBest, blockedError
        for _ = 1, attempts or 3 do
            local velocity, spin, flightTime, miss = Flight.solve(sample.from, aim, speed, side, back, params, groundY, math.rad(70))
            if not finite(flightTime) or flightTime <= 0 or not finite(miss)
                or not validVector(velocity) or not validVector(spin) then break end
            local acceptedVelocity, acceptedSpin = KickRules.checkStrike(family, velocity, spin)
            if not validVector(acceptedVelocity) or not validVector(acceptedSpin) then break end
            velocity, spin = acceptedVelocity, acceptedSpin
            local simulation = Flight.simulate(sample.from, velocity, spin, 0, params, groundY, math.min(flightTime + 1, 10))
            local passage = goalPassage(simulation, goal, radius)
            if not passage then break end

            local shiftY, shiftZ = passage.shiftY, passage.shiftZ
            if passage.valid then
                local crossing = if closeRange then passage.position else passage.centre or passage.position
                local placementError = Vector2.new(crossing.Y - target.Y, crossing.Z - target.Z).Magnitude
                if (miss <= 1.1 or placementError <= 1.1) and (not bestError or placementError < bestError)
                    then
                    local clear = clearsFrames(simulation, passage, context)
                    local candidate = {
                        target = target, aim = aim, family = family, velocity = velocity, spin = spin,
                        flightTime = passage.time, miss = placementError, solverMiss = miss, sample = sample, passage = passage,
                        simulation = simulation, side = side, back = back, speed = speed, goal = goal,
                        physicsParams = if type(params) == "table" then table.clone(params) else nil,
                        groundY = groundY,
                    }
                    if clear then bestError, best = placementError, candidate
                    elseif not blockedError or placementError < blockedError then
                        candidate.fallback, candidate.nativeAim, candidate.goalRouteClear = true, true, false
                        blockedError, blockedBest = placementError, candidate
                    end
                end
                if placementError <= 0.35 then break end
                shiftY, shiftZ = target.Y - crossing.Y, target.Z - crossing.Z
            end

            local nextAim = Vector3.new(solveX,
                math.clamp(aim.Y + shiftY * 1.12, goal.ground + radius + 0.2, goal.top - radius - 0.3),
                math.clamp(aim.Z + shiftZ * 1.12, goal.z - goal.width + radius + 0.3, goal.z + goal.width - radius - 0.3))
            if (nextAim - aim).Magnitude < 0.01 then break end
            aim = nextAim
        end
        return best, blockedBest
    end

    -- A failed goal search must not turn an otherwise valid kick into a possession error.
    -- The fallback uses the native family's launch range and simulates the resulting kick.
    local function fallbackShot(sample, target, goal, familyName, speed, side, back, context)
        speed, side, back = constrainInputs(familyName, sample.from, target, speed, side, back)
        local family = Families[familyName]
        if not speed or not family or not validVector(sample.from) or not validVector(target) then return nil end
        context = context or physicsContext(sample)
        local delta = target - sample.from
        local flat = delta * Vector3.new(1, 0, 1)
        if flat.Magnitude < 0.001 then return nil end
        local direction = flat.Unit
        local travel = flat.Magnitude / speed
        local launch = family.launch or {0, math.rad(12)}
        local loft = family.loftLaunch or launch
        local pitch = math.clamp(math.atan2(delta.Y + context.params.gravity * travel * travel * 0.5,
            flat.Magnitude), launch[1], loft[2])
        local velocity = (direction * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)) * speed
        local spin = Flight.spinFrom(direction, side, back)
        velocity, spin = KickRules.checkStrike(familyName, velocity, spin)
        if not validVector(velocity) or not validVector(spin) then return nil end
        local duration = math.clamp(travel * 2 + 1, 2, 10)
        local simulation = Flight.simulate(sample.from, velocity, spin, 0, context.params, context.groundY, duration)
        if not simulation or simulation.n < 2 then return nil end
        local arrival, ey, ez = Flight.missAt(simulation, sample.from, target)
        local passage = goalPassage(simulation, goal, goal.radius or sample.ball.Size.X * 0.5)
        local flightTime = if passage then passage.time elseif finite(arrival) and arrival > 0 then arrival
            else (simulation.n - 1) * Flight.STEP
        local miss = if finite(arrival) and finite(ey) and finite(ez) then math.sqrt(ey * ey + ez * ez)
            else (simulation.pos[simulation.n] - target).Magnitude
        return {
            target = target, aim = target, family = familyName, velocity = velocity, spin = spin,
            flightTime = flightTime, miss = miss, solverMiss = miss, sample = sample,
            passage = passage or {valid = false, time = flightTime, margin = -goal.width},
            simulation = simulation, side = side, back = back, speed = speed, goal = goal,
            physicsParams = table.clone(context.params), groundY = context.groundY,
            fallback = true, goalRouteClear = false,
        }
    end


    local function refitShot(sample, plan)
        local goal = mouth(sample.ball)
        if not goal or not sameParams(plan.goal, goal) then return nil end
        local context = physicsContext(sample)
        if not plan.fallback and sample.ball == plan.sample.ball and sample.pid == plan.sample.pid
            and sample.from == plan.sample.from and context.groundY == plan.groundY
            and sameParams(plan.physicsParams, context.params)
            and clearsFrames(plan.simulation, plan.passage, context) then
            local refreshed = table.clone(plan)
            refreshed.sample = sample
            return refreshed
        end
        local fitted, blocked = fitShot(sample, plan.target, plan.goal, plan.family, plan.speed, plan.side, plan.back, nil, context)
        local refreshed = fitted or blocked or fallbackShot(sample, plan.target, plan.goal, plan.family, plan.speed, plan.side, plan.back, context)
        if refreshed then refreshed.quick = plan.quick end
        return refreshed
    end

    local function clearanceScore(plan, bodies)
        local closest, interception = 35, 0.8
        local reachTime = PlayerMotion.reachTime
        local stride = math.max(1, math.floor(plan.simulation.n / 28))
        for i = 1, plan.simulation.n, stride do
            if budget then budget() end
            local time = (i - 1) * Flight.STEP
            if time > plan.flightTime then break end
            local point = plan.simulation.pos[i]
            for _, body in ipairs(bodies) do
                local predicted = body.root.Position + body.root.AssemblyLinearVelocity * math.min(time, 0.3)
                local keeper = body.model:GetAttribute("Role") == "Goalkeeper"
                local bodyY = math.clamp(point.Y, predicted.Y - 2.8, predicted.Y + 3.1)
                local radius = if keeper then 3.5 else 2.1
                closest = math.min(closest, (point - Vector3.new(predicted.X, bodyY, predicted.Z)).Magnitude - radius)
                if body.enemy and body.actor and reachTime then
                    local jump = if keeper and time > 0.35 then math.min((time - 0.35) * 12, 4) else 0
                    if point.Y <= body.actor.pos.Y + 3.1 + jump then
                        local arrival = reachTime(body.actor, point, radius + 0.84, if body.actor.available then 0.14 else 0.65)
                        interception = math.min(interception, arrival - time)
                    end
                end
            end
        end
        return interception * 20 + closest * 0.3 - plan.flightTime * 3 + math.min(plan.passage.margin, 2)
    end

    local previewChoice
    local function calculate(sample, preview, configuration, urgent)
        local options = configuration or cfg
        local goal = mouth(sample.ball)
        if not goal then return nil, "No opponent goal is loaded" end
        if goal.width <= goal.radius + 0.4 or goal.top - goal.ground <= 2 * goal.radius + 0.5 then
            return nil, "Goal opening is too small for the ball"
        end
        if (sample.from.X - goal.x) * goal.out >= goal.radius then
            return nil, "Ball is already behind the goal line"
        end
        local target, ranked = targetFor(goal, sample.from, options)
        local points = if urgent then {target} else ranked or {target}
        if not urgent and not preview and options.corner == "Auto" then
            table.insert(points, Vector3.new(goal.x, (goal.ground + goal.top) / 2, goal.z))
        end
        local key = choiceKey(options)
        local preferredSide
        if preview then
            local preferred = previewChoice and previewChoice.key == key and previewChoice.out == goal.out and previewChoice.target
            points = {preferred or target}
            if preferred then preferredSide = previewChoice.side end
        end
        local bodies = if preview then {} else opponents(true)
        local context = physicsContext(sample)
        local best, bestScore, blockedBest, blockedScore
        for _, point in ipairs(points) do
            local family, speed, side, back = profile(options.style, sample.from, point, options)
            if preferredSide ~= nil then side = preferredSide end
            local directions = {side}
            if not urgent and not preview and options.curve == "Automatic" and side ~= 0 then table.insert(directions, -side) end
            for _, chosenSide in ipairs(directions) do
                local plan, blocked = fitShot(sample, point, goal, family, speed, chosenSide, back, if preview then 1 else 3, context)
                if blocked then
                    local score = if urgent then 0 else clearanceScore(blocked, bodies)
                    if not blockedScore or score > blockedScore then blockedBest, blockedScore = blocked, score end
                end
                if plan then
                    local score = if urgent then 0 else clearanceScore(plan, bodies)
                    if not bestScore or score > bestScore then best, bestScore = plan, score end
                end
            end
        end

        if not urgent and not preview and not best and options.curve == "Automatic" and (options.style == "Power" or options.style == "Laced" or options.style == "Knuckleball (low spin)") then
            local amounts = if options.style == "Knuckleball (low spin)" then {8} else {12, 30}
            for _, amount in ipairs(amounts) do
                for _, point in ipairs(points) do
                    local family, speed, _, back = profile(options.style, sample.from, point, options)
                    for _, side in ipairs({amount, -amount}) do
                        local plan, blocked = fitShot(sample, point, goal, family, speed, side, back, nil, context)
                        if blocked then
                            local score = if urgent then 0 else clearanceScore(blocked, bodies)
                            if not blockedScore or score > blockedScore then blockedBest, blockedScore = blocked, score end
                        end
                        if plan then
                            local score = if urgent then 0 else clearanceScore(plan, bodies)
                            if not bestScore or score > bestScore then best, bestScore = plan, score end
                        end
                    end
                end
                if best then break end
            end
        end
        best = best or blockedBest
        if not best then
            local family, speed, side, back = profile(options.style, sample.from, target, options)
            best = fallbackShot(sample, target, goal, family, speed, side, back, context)
        end
        if best and not preview and not configuration then previewChoice = {target = best.target, key = key, out = goal.out, side = best.side} end
        return best, if best then nil else "No valid kick could be prepared"
    end

    local function quickCalculate(sample, configuration)
        local plan, reason = calculate(sample, false, configuration, true)
        if plan then plan.quick = true end
        return plan, reason
    end
    return calculate, refitShot, quickCalculate
end

local calculate, refitShot, quickCalculate = makeShotPlanner(ShotFlight, shotBudget)
S.calculate = calculate
S.quickCalculate = quickCalculate
S.goalPassage = goalPassage
function S.planAt(position, options)
    local ball = Ball.getBall()
    if not ball then return nil, "No ball is loaded" end
    local configuration = table.clone(cfg)
    for key, value in pairs(options or {}) do configuration[key] = value end
    return calculate({ball = ball, from = position, time = now(), pid = possessionId()}, false, configuration)
end
local goalRemote = game:GetService("ReplicatedStorage"):FindFirstChild("GoalPopup")
if goalRemote then
    life.connect(goalRemote.OnClientEvent, function(payload)
        if type(payload) == "table" and payload.scorer == player.UserId then
            S.lastGoalEvent = {at = now(), payload = payload}
            local b = Ball.getBall()
            local flight = b and b:GetAttribute("KickFlight")
            local fields = type(flight) == "string" and string.split(flight, "|")
            local pid = fields and tonumber(fields[2])
            if payload.ownGoal ~= 1 and payload.ownGoal ~= true and pid then
                for i = #S.shots, 1, -1 do
                    local shot = S.shots[i]
                    if shot.pid and pid == shot.pid + 1 and fields[14] == shot.family
                        and tonumber(fields[13]) == shot.characterId and now() - shot.at < 12 then
                        shot.goalConfirmed = true
                        shot.goalEvent = S.lastGoalEvent
                        break
                    end
                end
            end
        end
    end)
end
local function trackShot(plan, before, style, motion)
    local entry = {
        at = now(), family = plan.family, style = style, miss = plan.miss,
        from = tostring(plan.sample.from), target = tostring(plan.target), velocity = tostring(plan.velocity),
        accepted = false, goalConfirmed = false, result = "Awaiting server", pid = plan.sample.pid,
        trackingVersion = "0.3",
        expectedTime = plan.sample.time,
        passageMargin = plan.passage.margin, planningVersion = "0.4",
        solverMiss = plan.solverMiss, fallback = plan.fallback == true,
        plannedSpeed = plan.speed, releaseSpeed = plan.velocity.Magnitude,
        side = plan.side, spin = tostring(plan.spin), spinMagnitude = plan.spin.Magnitude,
        samples = {},
        sampleAge = now() - plan.sample.time,
        contactOffset = motion and motion.contactOffset,
        contactDrift = motion and motion.contactDrift,
        animationRelayConfirmed = motion and motion.relayed,
        animationRelayLatency = motion and motion.relayLatency,
        animationRecovery = motion and motion.recoveryDuration,
        characterId = player.Character and player.Character:GetAttribute("DribbleId"),
    }
    table.insert(S.shots, entry)
    if #S.shots > 30 then table.remove(S.shots, 1) end
    S.lastShot = entry
    S.lastShotBall = plan.sample.ball
    S.lastShotPlan = plan
    task.spawn(function()
        local finishAt = os.clock() + math.clamp(plan.flightTime + 3.5, 4, 12)
        local b = plan.sample.ball
        while life.alive() and b.Parent and Ball.getBall() == b and os.clock() < finishAt do
            local flight = b.Parent and b:GetAttribute("KickFlight")
            if flight and flight ~= before then
                local fields = string.split(flight, "|")
                local by = tonumber(fields[13])
                if not entry.accepted and entry.characterId and by == entry.characterId and fields[14] == plan.family
                    and type(entry.pid) == "number" and tonumber(fields[2]) == entry.pid + 1 then
                    entry.accepted = true
                    entry.serverFlight = flight
                    local decoded, event = pcall(Flight.decode, flight)
                    if decoded and event then
                        if typeof(event.pos) == "Vector3" then entry.serverPositionError = (event.pos - plan.sample.from).Magnitude end
                        if typeof(event.vel) == "Vector3" then entry.serverVelocityError = (event.vel - plan.velocity).Magnitude end
                        if typeof(event.spin) == "Vector3" then entry.serverSpinError = (event.spin - plan.spin).Magnitude end
                        if finite(event.t) then entry.serverTimeOffset = event.t - plan.sample.time end
                    end
                end
            end
            if entry.goalConfirmed then
                entry.result = "Goal confirmed"
                if S.lastShot == entry and not S.busy then S.status = "Goal confirmed | " .. entry.style end
                return
            end
            if #entry.samples < 50 then
                table.insert(entry.samples, {at = now(), pos = tostring(Ball.getPosition()), sim = b:GetAttribute("BallSim")})
            end
            task.wait(0.12)
        end
        if not life.alive() then return end
        entry.result = if entry.accepted then "Server accepted; no goal confirmed" else "Release not confirmed by server"
        if S.lastShot == entry and not S.busy then S.status = entry.result end
    end)
end
local lastAction = -10
S.lastKickMotion = nil
local kickMotion
local function cancelKickMotion(reason)
    local motion = kickMotion
    if not motion then return end
    kickMotion = nil
    if motion.animator.kick and motion.animator.kick.id == motion.id then motion.animator.kick = nil end
    if not motion.released then
        motion.cancelled = true
        pcall(function() kickCancelRemote:FireServer(motion.id) end)
        motion.status = reason or "Cancelled"
    end
end
life.onCleanup(function() cancelKickMotion("Hub unloaded") end)
life.connect(Net:RemoteEvent("KickPlanRelay").OnClientEvent, function(sender, packet)
    local motion = S.lastKickMotion
    if sender == player and motion and not motion.cancelled and not motion.relayed
        and type(packet) == "table" and packet.id == motion.id then
        motion.relayed = true
        motion.relayAt = now()
        motion.relayLatency = motion.relayAt - motion.requestedAt
        motion.relayContactOffset = if finite(packet.t) then packet.t - motion.contactAt else nil
        motion.status = "Server relayed kick motion"
    end
end)
local motionRenderName = "PoopSoccerKickMotion"
Run:BindToRenderStep(motionRenderName, Enum.RenderPriority.Camera.Value - 2, function()
    local motion = kickMotion
    if not motion then return end
    local character = player.Character
    if not life.alive() or character ~= motion.character or character:GetAttribute("BodyState") ~= "Animated" then
        cancelKickMotion("Kick interrupted")
        return
    end
    local remaining = motion.contactAt - now()
    if motion.released then
        -- Leave the native animator in control during recovery.
        if now() >= motion.recoveryUntil then cancelKickMotion() end
        return
    end
    if remaining < -0.25 then
        cancelKickMotion("Kick contact expired")
        return
    end
    local active = motion.animator.kick
    if active and active.id ~= motion.id then
        cancelKickMotion("Kick animation superseded")
        return
    end
    motion.spec.at = math.max(remaining, 0.001)
    motion.animator.kick = motion.spec
end)
life.onCleanup(function() Run:UnbindFromRenderStep(motionRenderName) end)
local nativeKickPlanner
local nativeKickRoot
local function kickId(characterRoot)
    if nativeKickRoot ~= characterRoot then
        nativeKickPlanner, nativeKickRoot = nil, characterRoot
        for _, fn in ipairs(filtergc("function", {Name = "planKick"}, false)) do
            if debug.info(fn, "s"):find("KickClient", 1, true) then
                local okRoot, capturedRoot = pcall(debug.getupvalue, fn, 2)
                local okCounter, counter = pcall(debug.getupvalue, fn, 14)
                if okRoot and capturedRoot == characterRoot and okCounter and finite(counter) then
                    nativeKickPlanner = fn
                    break
                end
            end
        end
    end
    if nativeKickPlanner then
        local counter = debug.getupvalue(nativeKickPlanner, 14)
        if finite(counter) and counter >= 0 and counter % 1 == 0 then
            debug.setupvalue(nativeKickPlanner, 14, counter + 1)
            return counter + 1
        end
    end
    env.__PoopSoccerKickSerial = (env.__PoopSoccerKickSerial or 0) + 1
    return env.__PoopSoccerKickSerial
end
local function beginKickMotion(sample, plan, adjust)
    local character, r = player.Character, root()
    local animator = character and Mannequin.getAnimator(character)
    local family = Families[plan.family]
    local manager = character and character:FindFirstChildOfClass("ControllerManager")
    local groundController = manager and manager:FindFirstChild("GroundController")
    if not animator or not r or not family or not manager or not groundController
        or not animator.legs or character:GetAttribute("BodyState") ~= "Animated" then
        return nil, nil, "Wait until standing to kick"
    end
    local direction = plan.velocity * Vector3.new(1, 0, 1)
    if direction.Magnitude < 0.01 then return nil, nil, "No kick direction" end
    direction = direction.Unit
    local velocity = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
    local facing = r.CFrame.LookVector * Vector3.new(1, 0, 1)
    if facing.Magnitude < 0.01 then facing = direction else facing = facing.Unit end
    local function ballAt(at)
        if sample.state then return Path.sample(sample.state.seg, at, sample.state.P) end
        return Ball.freeSample(at)
    end
    local feet = {}
    for index = 1, 2 do
        feet[index] = {planted = animator.legs[index].planted, ground = animator.legs[index].ground}
    end
    local footPlan = KickPlan.find({
        strongFoot = 2, prompt = true, now = now(), pos = r.Position * Vector3.new(1, 0, 1),
        vel = velocity, facing = facing,
        target = manager.MovingDirection * Vector3.new(1, 0, 1) * manager.BaseMoveSpeed,
        topSpeed = manager.BaseMoveSpeed, accelTime = groundController.AccelerationTime,
        decelTime = groundController.DecelerationTime,
        gait = {active = animator.gaitActive, phase = animator.phase, freq = animator.freq,
            beta = animator.beta, legs = animator.legs},
        feet = feet, ballAt = ballAt, aimDir = direction, family = family,
    })
    if not footPlan then return nil, nil, "Move the ball into kicking reach" end
    local contactAt, contact = footPlan.t, footPlan.ball
    if not finite(contactAt) or typeof(contact) ~= "Vector3" then return nil, nil, "Kick planner is not ready" end
    if (contact - plan.sample.from).Magnitude > 0.1 then
        local adjusted = (adjust or refitShot)({ball = sample.ball, from = contact, time = contactAt,
            state = sample.state, pid = sample.pid}, plan)
        if not adjusted then return nil, nil, "No valid shot from the contact position" end
        plan = adjusted
        local flat = plan.velocity * Vector3.new(1, 0, 1)
        if flat.Magnitude > 0.01 then direction = flat.Unit end
    end
    local remaining = contactAt - now()
    if remaining <= 0.035 then return nil, nil, "Kick timing changed; try again" end
    local current = ballSample()
    if player.Character ~= character or not current or current.ball ~= sample.ball or current.pid ~= sample.pid then
        return nil, nil, "Possession changed before the kick"
    end
    cancelKickMotion("Replaced")
    local id = kickId(r)
    local plantAt = footPlan.plantAt or family.plantAt
    local spec = {id = id, leg = footPlan.leg, at = remaining, ball = contact, dir = direction,
        family = family, power = 1, plant = footPlan.plant, plantYaw = footPlan.plantYaw, plantAt = plantAt}
    local motion = {id = id, character = character, animator = animator, spec = spec, contactAt = contactAt,
        requestedAt = now(), pid = sample.pid, family = plan.family, relayed = false, released = false,
        nativePlan = true, recoveryDuration = math.clamp((family.swing or 0.08) + 0.12, 0.16, 0.3),
        status = "Kick motion sent"}
    kickMotion, S.lastKickMotion = motion, motion
    local shift = 0
    if sample.state then Dribble.holdTouches(contactAt + 0.12)
    else
        if Ball.shiftWhen then shift = Ball.shiftWhen(contactAt) end
        Dribble.holdFree(contactAt + shift + 0.12)
    end
    animator.kick = spec
    kickPlanRemote:FireServer({id = id, leg = footPlan.leg, t = contactAt, shift = shift,
        ball = contact, dir = direction, family = plan.family, power = 1,
        plant = footPlan.plant, plantYaw = footPlan.plantYaw, plantAt = plantAt,
        vel = plan.velocity, spin = plan.spin or Vector3.zero})
    return motion, plan
end

local DribbleMotion = (function()
    local M: any = {enabled = true, planned = 0, accepted = 0}
    local plannerModule = module(gameModules.Dribble, "TouchPlanner")
    local plannerClass = plannerModule.Planner
    local nativeContact = plannerClass._contact
    local cachedState
    life.connect(Run.Heartbeat, function()
        cachedState = if M.enabled and not S.busy and not (S.mouseBall and S.mouseBall.active) then ownState() else nil
        local ball = Ball.getBall()
        local c = player.Character
        if not ball or not c or ball:GetAttribute("Possessor") ~= c:GetAttribute("DribbleId") then return end
        local encoded = ball:GetAttribute("DribblePath")
        if type(encoded) ~= "string" or encoded == M.lastEncoded then return end
        M.lastEncoded = encoded
        local ok, seg = pcall(Path.decode, encoded)
        if ok and seg and seg.part == "Inside" and M.lastPlan and now() - M.lastPlan.at < 1 then
            M.accepted += 1
            M.lastReceipt = {at = now(), leg = seg.leg, part = seg.part, encoded = encoded}
        end
    end)
    life.override(plannerClass, "_contact", function(self, ctx, motion, swing, direction)
        if not M.enabled or not cachedState or cachedState.planner ~= self or direction ~= nil
            or S.busy or cfg.ballGlue or cfg.ballOrbit or cfg.freezeBall
            or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            or self.reverse or self.cutSince or not ctx.gait or not ctx.gait.active
            or not ctx.vel or Vector3.new(ctx.vel.X, 0, ctx.vel.Z).Magnitude < 8 then
            return nativeContact(self, ctx, motion, swing, direction)
        end
        -- Author an alternating inside-foot pattern through real native ball contacts.
        -- Every third touch stays a laces push. Native gait, reach checks and the server
        -- path remain responsible for both local and remote foot animation.
        if (self.count or 0) % 3 == 2 then return nativeContact(self, ctx, motion, swing, direction) end
        local facing = ctx.facing
        local side = facing:Cross(Vector3.yAxis)
        local sign = if swing.leg == 1 then 1 else -1
        local inward = (facing * 0.82 + side * (0.57 * sign)).Unit
        local point, bodyFacing, part = nativeContact(self, ctx, motion, swing, inward)
        if part == "Inside" then
            M.planned += 1
            M.lastPlan = {at = now(), leg = swing.leg, point = point, part = part}
        end
        return point, bodyFacing, part
    end)
    return M
end)()
S.dribbleMotion = DribbleMotion


local Fly = (function()
    local M: any = {active = false}
    local attachment, velocity, orientation, character, manager, priorController
    local function clear()
        if velocity then velocity:Destroy() end
        if orientation then orientation:Destroy() end
        if attachment then attachment:Destroy() end
        if manager and manager.Parent and manager.ActiveController == nil and priorController and priorController.Parent == manager then
            manager.ActiveController = priorController
        end
        attachment, velocity, orientation, character, manager, priorController = nil, nil, nil, nil, nil, nil
        M.active = false
    end
    M.clear = clear
    function M.setEnabled(enabled)
        cfg.fly = enabled == true
        if not cfg.fly then clear() end
    end
    local nativeShape = Mannequin.shapeMove
    life.override(Mannequin, "shapeMove", function(input)
        if cfg.fly and M.active then return Vector3.zero end
        return nativeShape(input)
    end)
    local replay = module(client, "InstantReplay")
    life.connect(Run.PreSimulation, function()
        local c, r = player.Character, root()
        if not cfg.fly or not c or not r or r.Anchored or replay.playing() then clear(); return end
        if character ~= c then
            clear()
            character = c
            manager = c:FindFirstChildOfClass("ControllerManager")
            priorController = manager and manager.ActiveController
            attachment = Instance.new("Attachment")
            attachment.Name = "PoopSoccerFly"
            attachment.Parent = r
            velocity = Instance.new("LinearVelocity")
            velocity.Name = "PoopSoccerFlyVelocity"
            velocity.Attachment0 = attachment
            velocity.RelativeTo = Enum.ActuatorRelativeTo.World
            velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
            velocity.ForceLimitsEnabled = false
            velocity.VectorVelocity = Vector3.zero
            velocity.Parent = r
            orientation = Instance.new("AlignOrientation")
            orientation.Name = "PoopSoccerFlyFacing"
            orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
            orientation.Attachment0 = attachment
            orientation.MaxTorque = math.huge
            orientation.Responsiveness = 25
            orientation.RigidityEnabled = false
            orientation.Parent = r
            M.active = true
        end
        if manager then manager.ActiveController = nil end
        local camera = workspace.CurrentCamera
        local direction = Vector3.zero
        if camera then
            local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
            if look.Magnitude > 0.001 then orientation.CFrame = CFrame.lookAt(Vector3.zero, look.Unit) end
            if not Input:GetFocusedTextBox() and not GuiService.MenuIsOpen then
                local x = (if Input:IsKeyDown(Enum.KeyCode.D) or M.mobileInput and M.mobileInput.D then 1 else 0) - (if Input:IsKeyDown(Enum.KeyCode.A) or M.mobileInput and M.mobileInput.A then 1 else 0)
                local z = (if Input:IsKeyDown(Enum.KeyCode.W) or M.mobileInput and M.mobileInput.W then 1 else 0) - (if Input:IsKeyDown(Enum.KeyCode.S) or M.mobileInput and M.mobileInput.S then 1 else 0)
                local y = (if Input:IsKeyDown(Enum.KeyCode.Space) or M.mobileInput and M.mobileInput.Space then 1 else 0) - (if Input:IsKeyDown(Enum.KeyCode.LeftShift) or M.mobileInput and M.mobileInput.LeftShift then 1 else 0)
                direction = camera.CFrame.RightVector * x + camera.CFrame.LookVector * z + Vector3.yAxis * y
                if direction.Magnitude > 1 then direction = direction.Unit end
            end
        end
        velocity.VectorVelocity = direction * cfg.flySpeed
        M.velocity = velocity.VectorVelocity
    end)
    life.connect(player.CharacterRemoving, clear)
    life.onCleanup(clear)
    return M
end)()
S.fly = Fly
Fly.mobileInput = {}


local FirstPerson = (function()
    local M: any = {requested = previous and previous.firstPerson and previous.firstPerson.requested == true or false, active = false, frames = 0}
    local camera = module(client, "GameCamera")
    local replay = module(client, "InstantReplay")
    local nativeInput
    for _, fn in filtergc("function", {Constants = {"MouseMovement"}}, false) do
        if debug.info(fn, "s"):match("%.GameCamera$")
            and type(debug.getupvalue(fn, 3)) == "number"
            and type(debug.getupvalue(fn, 5)) == "number"
            and type(debug.getupvalue(fn, 6)) == "number"
            and typeof(debug.getupvalue(fn, 7)) == "Vector2" then
            nativeInput = fn
            break
        end
    end
    M.installed = nativeInput ~= nil
    local saved = {}
    local character, head, eye, previousLock
    local savedFov, lastFov
    local ballOutline = Instance.new("Highlight")
    ballOutline.Name = "PoopSoccerBallOutline"
    ballOutline.FillTransparency = 1
    ballOutline.OutlineColor = Color3.fromRGB(245, 247, 246)
    ballOutline.OutlineTransparency = 0.35
    ballOutline.DepthMode = Enum.HighlightDepthMode.Occluded
    ballOutline.Enabled = false
    ballOutline.Parent = workspace
    local restoreCamera
    local function restoreBody()
        for part, value in saved do
            if part.Parent then part.LocalTransparencyModifier = value end
        end
        table.clear(saved)
        character, head, eye = nil, nil, nil
        M.lean, M.bob = nil, nil
    end
    local function leave()
        if not M.active then return end
        M.active = false
        ballOutline.Enabled = false
        local currentCamera = workspace.CurrentCamera
        if savedFov and currentCamera and lastFov and math.abs(currentCamera.FieldOfView - lastFov) < 0.1 then
            currentCamera.FieldOfView = savedFov
        end
        savedFov, lastFov = nil, nil
        restoreBody()
        if previousLock ~= nil then camera.setLocked(previousLock) end
        previousLock = nil
    end
    function M.setEnabled(enabled)
        M.requested = enabled == true and M.installed
        if not M.requested then leave() end
    end
    local function menuOpen()
        if GuiService.MenuIsOpen or Input:GetFocusedTextBox() then return true end
        local window = S.window
        local gui = window and window.Gui
        if not gui or not gui.Enabled then return false end
        -- The collapsed launcher stays clickable; only the expanded menu releases the mouse.
        for _, child in gui:GetChildren() do
            if child:IsA("Frame") and child.Visible and child.AbsoluteSize.X > 350
                and child.AbsoluteSize.Y > 150 then return true end
        end
        return false
    end
    local function prepareBody(c)
        if character == c then return end
        restoreBody()
        character = c
        head = c:FindFirstChild("Head")
        for _, part in c:GetDescendants() do
            if part:IsA("BasePart") or part:IsA("Decal") then
                saved[part] = part.LocalTransparencyModifier
            end
        end
    end
    local function showBody(yaw, pitch, r)
        local look = r.CFrame.LookVector
        local bodyYaw = math.atan2(-look.X, -look.Z)
        local facing = math.abs((yaw - bodyYaw + math.pi) % (2 * math.pi) - math.pi)
        for part in saved do
            if part.Parent then
                local hidden = part == head or (head and part:IsDescendantOf(head))
                    or (part.Name == "SkinLook" and part.Parent and part.Parent.Name == "Chest")
                    or part:FindFirstAncestorOfClass("Accessory") ~= nil
                if pitch < -0.35 and facing < 0.65 and part.Parent
                    and (part.Parent.Name == "LeftUpperArm" or part.Parent.Name == "RightUpperArm") then hidden = true end
                local value = if hidden then 1 else 0
                if part.LocalTransparencyModifier ~= value then part.LocalTransparencyModifier = value end
            end
        end
    end
    local function view(native, dt)
        if not M.requested or not life.alive() then leave(); return native end
        local c = player.Character
        local r = c and c:FindFirstChild("Root")
        local an = c and Mannequin.getAnimator(c)
        if not r or not an or an.physical or c:GetAttribute("BodyState") ~= "Animated"
            or replay.playing() or camera.isVR() then leave(); return native end
        if not M.active then
            previousLock = camera.isLocked()
            savedFov = workspace.CurrentCamera.FieldOfView
            M.active = true
        end
        prepareBody(c)
        if not head or not head:IsA("BasePart") then leave(); return native end
        local unlocked = menuOpen()
        if camera.isLocked() == unlocked then camera.setLocked(not unlocked) end
        if unlocked then
            Input.MouseBehavior = Enum.MouseBehavior.Default
            Input.MouseIconEnabled = true
        else
            Input.MouseBehavior = Enum.MouseBehavior.LockCenter
            Input.MouseIconEnabled = false
        end
        local yaw = debug.getupvalue(nativeInput, 3)
        local pitch = debug.getupvalue(nativeInput, 5)
        local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
        local restHead = an.skeleton and an.skeleton.rest and an.skeleton.rest.Head
        local height = if typeof(restHead) == "CFrame" then restHead.Y else 2.72
        local renderedRoot = r.Position + (an.visualOffset or Vector3.zero)
        local bodyFrame = CFrame.new(renderedRoot) * r.CFrame.Rotation
        local base = renderedRoot
            + Vector3.new(0, height + head.Size.Y * 0.12, 0)
        -- Use the stable controller position, with only a small amount of native gait bob.
        -- Full animated head translation puts the camera through the collar while running.
        local bob = math.clamp(head.Position.Y + head.Size.Y * 0.12 - base.Y, -0.3, 0.3) * 0.18
        M.bob = (M.bob or bob) + (bob - (M.bob or bob)) * (1 - math.exp(-math.min(dt, 0.1) * 14))
        local relative = bodyFrame:PointToObjectSpace(head.Position)
        local lean = Vector3.new(relative.X, 0, relative.Z)
        M.lean = if not M.lean then lean else M.lean:Lerp(lean, 1 - math.exp(-math.min(dt, 0.1) * 28))
        -- Follow the rendered body's forward lean, without lagging behind world movement.
        eye = base + r.CFrame:VectorToWorldSpace(M.lean) + Vector3.new(0, M.bob, 0)
            + r.CFrame.LookVector * 0.5
        showBody(yaw, pitch, r)
        local currentCamera = workspace.CurrentCamera
        local targetFov = math.min(90, savedFov + 12)
        currentCamera.FieldOfView += (targetFov - currentCamera.FieldOfView) * (1 - math.exp(-math.min(dt, 0.1) * 12))
        lastFov = currentCamera.FieldOfView
        local renderedBall = workspace:FindFirstChild("BallView")
        ballOutline.Adornee = renderedBall
        ballOutline.Enabled = renderedBall ~= nil and renderedBall:IsA("BasePart")
            and renderedBall.LocalTransparencyModifier < 0.99 and (renderedBall.Position - eye).Magnitude < 30
        M.frames += 1
        M.eye, M.yaw, M.pitch = eye, yaw, pitch
        M.forwardOffset = (eye - head.Position):Dot(r.CFrame.LookVector)
        return CFrame.new(eye) * rotation
    end
    local renderName = "PoopSoccerFirstPerson"
    Run:BindToRenderStep(renderName, Enum.RenderPriority.Camera.Value - 1, function()
        if not M.installed then return end
        if not M.requested then leave() end
        -- Replays/cinematics can own the native override, and receive priority.
        if camera.override == nil then
            if restoreCamera then restoreCamera() end
            restoreCamera = life.override(camera, "override", view)
        elseif camera.override ~= view then leave() end
    end)
    life.connect(Input.InputChanged, function(input, processed)
        if processed or input.UserInputType ~= Enum.UserInputType.MouseWheel or menuOpen()
            or replay.playing() or camera.isVR() or not nativeInput then return end
        if input.Position.Z < 0 then M.setEnabled(false)
        elseif input.Position.Z > 0 then
            task.defer(function()
                if life.alive() and debug.getupvalue(nativeInput, 6) <= 8.01 then M.setEnabled(true) end
            end)
        end
    end)
    life.connect(player.CharacterRemoving, function() leave() end)
    life.onCleanup(function()
        leave()
        restoreBody()
        ballOutline:Destroy()
        Run:UnbindFromRenderStep(renderName)
    end)
    return M
end)()
S.firstPerson = FirstPerson


local manualKickSerial = 0
life.connect(Input.InputBegan, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then manualKickSerial += 1 end
end)

local ShotMove = (function()
    local M: any = {}
    local skills = module(gameModules, "SkillMoves")
    local playback = module(client:WaitForChild("SkillMoves"), "Playback")
    local replay = module(client, "InstantReplay")
    local endOwn
    for _, fn in filtergc("function", {Name = "endOwn"}, false) do
        if debug.info(fn, "s"):match("%.SkillMoves%.Playback$") then endOwn = fn; break end
    end
    local gestures = {
        ["Ronaldo chop"] = {kind = "Flick", dir = "Right"},
        ["Knock-on"] = {kind = "Flick", dir = "Up"},
        ["La Croqueta"] = {kind = "Hold", dir = "Right"},
        ["Cruyff turn"] = {kind = "Flick", dir = "Down"},
        ["Elastico"] = {kind = "Elastico", dir = "Right"},
        ["Step over"] = {kind = "Roll", half = "Top", dir = "Right"},
        ["Roulette"] = {kind = "Roll", half = "Bottom", dir = "Right"},
        ["Rainbow flick"] = {kind = "Rainbow"},
        ["Fake step over"] = {kind = "Flick", dir = "Right"},
    }
    local function pending() return debug.getupvalue(playback.busy, 1) end
    local function active() return debug.getupvalue(playback.busy, 2) end
    function M.finish(reason)
        local record = M.active
        if not record then return end
        record.reason = reason or record.reason
        if playback.busy() and endOwn then
            endOwn(Mannequin.getAnimator(record.character), true, true)
        end
        record.finishedAt = now()
        M.last = record
        M.active = nil
    end
    function M.run(selected, sample)
        if selected == "None" then return true end
        local gesture = gestures[selected]
        if not gesture then return false, "Choose a move or None" end
        if not endOwn then return false, "Skill playback is unavailable" end
        if not sample.state then return false, "Take possession before doing a move" end
        if playback.busy() then return false, "Finish your current move first" end
        if cfg.freezeBall then return false, "Turn off Freeze loose ball before a move" end
        local c, r = player.Character, root()
        local an = c and Mannequin.getAnimator(c)
        if not r or not an or an.physical or c:GetAttribute("BodyState") ~= "Animated" then return false, "Stand up before a move" end
        local velocity = r.AssemblyLinearVelocity
        local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
        local standing = selected == "Fake step over"
        if standing then
            if speed >= skills.STAND_SPEED then return false, "Slow down for a fake step over" end
        elseif speed < skills.MIN_SPEED or not an.gaitActive then
            return false, "Dribble forward before doing this move"
        end
        gesture = table.clone(gesture)
        if gesture.dir == "Right" then
            local localBall = r.CFrame:PointToObjectSpace(sample.from)
            gesture.dir = if localBall.X < 0 then "Left" else "Right"
        end
        local record: any = {selected = selected, character = c, ball = sample.ball, startedAt = now(), ownId = c:GetAttribute("DribbleId")}
        M.active = record
        local label = playback.request(gesture)
        local readyUntil = now() + 0.35
        while not label and life.alive() and now() < readyUntil do
            if player.Character ~= c or Ball.getBall() ~= record.ball or not ownState()
                or c:GetAttribute("BodyState") ~= "Animated" or replay.playing()
                or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then break end
            Run.Heartbeat:Wait()
            label = playback.request(gesture)
        end
        if not label then M.finish("Move unavailable"); return false, "The game cannot start that move yet; try again while dribbling" end
        record.label = label
        S.status = label
        local began, completed = false, false
        local previousAttribute = c:GetAttribute("SkillMove")
        while life.alive() and now() - record.startedAt < 4.5 do
            if player.Character ~= c or Ball.getBall() ~= sample.ball or c:GetAttribute("BodyState") ~= "Animated"
                or replay.playing() or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                M.finish("Interrupted"); return false, "Move interrupted"
            end
            local owner = sample.ball:GetAttribute("Possessor")
            if owner and owner ~= 0 and owner ~= record.ownId then
                M.finish("Possession lost"); return false, "Another player took the ball"
            end
            local p, a = pending(), active()
            if a and a.st then
                began = true
                local st = a.st
                record.name, record.playAt, record.duration = st.play.name, st.play.t0, st.tr.duration
                record.transitionAt = skills.chainAt(st.tr)
                if st.side.release then record.transitionAt = math.max(record.transitionAt, st.side.release.t) end
                for _, touch in st.side.touches do record.transitionAt = math.max(record.transitionAt, touch.t) end
                record.tau = st.tau
                record.acked = a.acked == true or record.acked
                if st.tau >= record.transitionAt then
                    completed = true
                    -- Use the game's authored combo boundary after all of this move's touches.
                    M.finish("Move completed")
                    break
                end
            end
            if c:GetAttribute("SkillMove") ~= previousAttribute then record.receipt = c:GetAttribute("SkillMove") end
            if began and not p and not a and not playback.busy() then
                completed = completed or (record.playAt and now() >= record.playAt + record.transitionAt - 0.04)
                break
            end
            Run.Heartbeat:Wait()
        end
        if not completed then M.finish("Move did not complete"); return false, "Move interrupted" end
        M.finish("Move completed")
        return true
    end
    function M.perform(silent)
        if not life.alive() or S.busy or cfg.shotMove == "None" then return false end
        local sample, why = ballSample()
        if not sample then
            if not silent then notify("Move unavailable", why) end
            return false
        end
        S.busy = true
        local ok, moved, reason = pcall(M.run, cfg.shotMove, sample)
        M.finish(if ok and moved then "Move completed" else "Move interrupted")
        S.busy = false
        S.status = if ok and moved then cfg.shotMove else (reason or "Move interrupted")
        if not ok then M.error = tostring(moved) end
        if (not ok or not moved) and not silent then notify("Move unavailable", S.status) end
        return ok and moved == true
    end
    life.onCleanup(function() M.finish("Hub unloaded") end)
    return M
end)()
S.shotMove = ShotMove


function S.shoot(silent)
    if not life.alive() then return false end
    if S.busy or os.clock() - lastAction < 0.5 then return false end
    if Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return false end
    if S.collisionHook then S.collisionHook.release("Shot") end
    if S.mouseBall then S.mouseBall.releaseForAction("Shot") end
    local actionAt = os.clock()
    local manualAtStart = manualKickSerial
    shotSlice = os.clock()
    S.shotWorkSliceMs = 0
    S.busy = true
    local style = cfg.style
    local ok, sent, reason = pcall(function()
        local sample, why = ballSample()
        if not sample then return false, why end
        local character = player.Character
        local function resample()
            if not life.alive() then return nil, "Hub unloaded" end
            if manualKickSerial ~= manualAtStart then return nil, "Manual kick took over" end
            if player.Character ~= character then return nil, "Character changed; try F again" end
            local current, message = ballSample()
            if not current or current.ball ~= sample.ball or current.pid ~= sample.pid then
                return nil, message or "Possession changed; try F again"
            end
            return current
        end

        S.shotPlanning = true
        local preparationAt = os.clock()
        local preview = S.previewVisual and S.previewVisual.preview
        local plan, whyPlan
        if preview and preview.key == choiceKey(cfg) and preview.character == character
            and preview.ball == sample.ball and preview.pid == sample.pid and now() - preview.at <= 0.8
            and (sample.from - preview.from).Magnitude <= 8 then
            local cached = table.clone(preview.plan)
            cached.quick = true
            plan = refitShot(sample, cached)
        end
        local reused = plan ~= nil
        if not plan then plan, whyPlan = quickCalculate(sample) end
        S.shotPreparation = {reusedPreview = reused, workMs = (os.clock() - preparationAt) * 1000}
        S.shotPlanning = false
        if not plan then return false, whyPlan end
        local windupSample, windupWhy = resample()
        if not windupSample then return false, windupWhy end
        local motionAt = os.clock()
        local motion, motionPlan, motionWhy = beginKickMotion(windupSample, plan)
        S.shotPreparation.motionPlanMs = (os.clock() - motionAt) * 1000
        local contactWaitAt = os.clock()
        if motionWhy then return false, motionWhy end
        if motion then
            plan = motionPlan
            S.status = "Planting foot | " .. style
            if S.previewVisual then
                local pathOk, pathError = pcall(S.previewVisual.setWindup, plan, motion)
                if not pathOk then S.guideError = tostring(pathError) end
            end
            while life.alive() and now() < motion.contactAt do
                if player.Character ~= motion.character or motion.character:GetAttribute("BodyState") ~= "Animated"
                    or kickMotion ~= motion or Ball.getBall() ~= sample.ball or manualKickSerial ~= manualAtStart then
                    return false, "Kick interrupted; try F again when standing"
                end
                Run.Heartbeat:Wait()
            end
            if kickMotion ~= motion or player.Character ~= motion.character or motion.character:GetAttribute("BodyState") ~= "Animated" then
                return false, "Kick interrupted; try F again when standing"
            end
        end

        S.shotPreparation.contactWaitMs = (os.clock() - contactWaitAt) * 1000
        -- Native KickClient releases using plan.t, not the later render-frame time.
        local function atContact(current)
            if not motion then return current end
            local position = if current.state then Path.sample(current.state.seg, motion.contactAt, current.state.P)
                else Ball.freeSample(motion.contactAt)
            if typeof(position) ~= "Vector3" then return nil end
            return {ball = current.ball, from = position, time = motion.contactAt, state = current.state, pid = current.pid}
        end
        local current, freshWhy = resample()
        if not current then return false, freshWhy end
        local fresh = atContact(current)
        if not fresh then return false, "Ball contact changed before release" end
        local releaseAt = os.clock()
        if (fresh.from - plan.sample.from).Magnitude > 0.1 then
            plan = refitShot(fresh, plan)
            if not plan then return false, "Ball contact changed before release" end
        else
            plan = table.clone(plan)
            plan.sample = fresh
        end
        S.shotPreparation.releaseRefitMs = (os.clock() - releaseAt) * 1000
        local latest, latestWhy = resample()
        if not latest then return false, latestWhy end
        latest = atContact(latest)
        if not latest or (latest.from - fresh.from).Magnitude > 0.1 then
            return false, "Ball path changed during the kick"
        end
        sample = fresh
        if motion then motion.contactDrift = (sample.from - motion.spec.ball).Magnitude end
        local before = sample.ball:GetAttribute("KickFlight")
        local released
        if sample.state then
            released = Dribble.strike(sample.from, plan.velocity, plan.spin, plan.family, sample.time)
        else
            released = Dribble.strikeFree(sample.from, plan.velocity, plan.spin, plan.family, sample.time)
        end
        if not released then return false, "Ball is no longer available" end
        if motion then
            motion.released = true
            motion.releasedAt = now()
            motion.recoveryUntil = motion.releasedAt + motion.recoveryDuration
            motion.contactOffset = motion.releasedAt - motion.contactAt
            motion.status = if motion.relayed then "Server relayed kick motion" else "Kick motion sent | relay not confirmed"
        end
        S.shotPreparation.inputToReleaseMs = (os.clock() - actionAt) * 1000
        guardRelease(sample)
        lastAction = os.clock()
        S.status = style .. " released | checking goal"
        trackShot(plan, before, style, motion)
        return true
    end)
    S.shotPlanning = false
    S.busy = false
    if not ok or not sent then cancelKickMotion("Shot cancelled") end
    if not ok then
        S.error = tostring(sent)
        S.status = "Shot error | " .. tostring(sent)
        if not silent then notify("Shot unavailable", "The ball state changed. Try F again.") end
        return false
    end
    if not sent then
        S.status = reason or "Shot unavailable"
        S.shotFailures = S.shotFailures or {}
        table.insert(S.shotFailures, {at = now(), reason = S.status, owned = ownState() ~= nil})
        if #S.shotFailures > 12 then table.remove(S.shotFailures, 1) end
        if not silent then notify("Shot unavailable", S.status) end
    end
    return sent
end

local function makePassingPlanner(deps)
    local V3 = deps.Vector3 or Vector3
    local flight, rules, families = deps.flight, deps.rules, deps.families
    local M = {}
    local function flat(v) return V3.new(v.X, 0, v.Z) end
    local function unit(v, fallback) return if v.Magnitude > 1e-5 then v.Unit else fallback end
    function M.predict(actor, t)
        local velocity = flat(actor.vel)
        local acceleration = flat(actor.acceleration or V3.zero)
        local observedFor = math.min(math.max(t, 0), actor.accelerationHorizon or 0.2)
        local nextVelocity = velocity + acceleration * observedFor
        if nextVelocity.Magnitude > actor.speed then nextVelocity = nextVelocity.Unit * actor.speed end
        return actor.pos + (velocity + nextVelocity) * (observedFor * 0.5) + nextVelocity * math.max(t - observedFor, 0)
    end
    function M.reachTime(actor, point, radius)
        local delta = flat(point - actor.pos)
        local distance = math.max(delta.Magnitude - radius, 0)
        if distance <= 0 then return 0 end
        local speed = math.max(actor.speed, 0.01)
        local direction = unit(delta, V3.zAxis)
        local closing = math.clamp(flat(actor.vel):Dot(direction), -speed, speed)
        local acceleration = math.max(actor.accel, 0.01)
        local acceleratingFor = math.max(speed - closing, 0) / acceleration
        local acceleratingDistance = closing * acceleratingFor + 0.5 * acceleration * acceleratingFor * acceleratingFor
        if distance <= acceleratingDistance then
            return (-closing + math.sqrt(closing * closing + 2 * acceleration * distance)) / acceleration
        end
        return acceleratingFor + (distance - acceleratingDistance) / speed
    end
    function M.routeSafety(simulation, arrival, opponents, delay, radius)
        local margin, threat = math.huge, nil
        local step = flight.STEP
        for i = 1, math.min(simulation.n, math.ceil(arrival / step) + 1) do
            local time = (i - 1) * step
            if time > arrival + step * 0.5 then break end
            local point = simulation.pos[i]
            for _, opponent in opponents do
                local high = opponent.pos.Y + (opponent.upperReach or 4)
                local low = opponent.groundY - radius
                if point.Y >= low and point.Y <= high then
                    local reach = radius + (opponent.reach or 2.1) + (opponent.uncertainty or 0)
                    local opportunity = M.reachTime(opponent, point, reach) - time - delay
                    if opportunity < margin then margin, threat = opportunity, opponent end
                end
            end
            if deps.budget and i % 24 == 0 then deps.budget() end
        end
        return margin, threat
    end
    local function inside(point, bounds, radius)
        if not bounds then return true end
        return point.X >= bounds.lo.X + radius and point.X <= bounds.hi.X - radius
            and point.Z >= bounds.lo.Z + radius and point.Z <= bounds.hi.Z - radius
    end
    function M.solveReceiver(sample, receiver, opponents, options, context, passType, speedFactor)
        local from = sample.from
        local distance = flat(receiver.pos - from).Magnitude
        local lofted = passType == "Lofted"
        local familyName = if lofted then "Lofted" elseif distance < 30 then "PushPass" else "SideFoot"
        local family = families[familyName]
        if not family then return nil end
        local maximum = math.max(family.speed[2], family.shotSpeed and family.shotSpeed[2] or 0)
            * rules.Server.SpeedSlack * (rules.KickButton.FullPower or 1)
        local nominalSpeed
        if lofted then
            nominalSpeed = math.sqrt(math.max(context.params.gravity, 0.1) * math.max(distance, 1) / math.sin(math.rad(60))) * 1.08
        else nominalSpeed = math.min(family.speed[2] * 1.05, maximum * 0.999) end
        local speed = math.max(6, math.min(maximum * 0.999, nominalSpeed * speedFactor))
        local estimate = distance / math.max(speed * (if lofted then 0.82 else 0.9), 1)
        local endpoint, velocity, spin, simulation, arrival, miss
        local receiverY = receiver.receiveY or context.groundY
        for _ = 1, 3 do
            endpoint = M.predict(receiver, estimate + context.delay)
            endpoint = V3.new(endpoint.X, receiverY, endpoint.Z)
            if not inside(endpoint, context.bounds, context.radius) then return nil end
            local direction = unit(flat(endpoint - from), V3.zAxis)
            if lofted then
                velocity, spin, arrival, miss = flight.solve(from, endpoint, speed, 0, family.back or 0,
                    context.params, context.groundY, math.rad(65), math.rad(15))
                if not arrival or arrival ~= arrival or arrival == math.huge then return nil end
            else
                velocity = direction * speed
                spin = flight.spinFrom(direction, 0, family.back or 0)
            end
            velocity, spin = rules.checkStrike(familyName, velocity, spin)
            if not velocity then return nil end
            local horizon = math.min(12, math.max(estimate * 2 + 1, 1.5))
            local stop = {from = from, dir = direction, dist = flat(endpoint - from).Magnitude + context.radius}
            simulation = flight.simulate(from, velocity, spin, 0, context.params, context.groundY, horizon, stop)
            local ey, ez
            arrival, ey, ez = flight.missAt(simulation, from, endpoint)
            if not arrival then return nil end
            miss = math.sqrt(ey * ey + ez * ez)
            if miss > (receiver.controlHeight or 2.5) then return nil end
            if math.abs(arrival - estimate) < 0.025 then break end
            estimate = arrival
            if deps.budget then deps.budget() end
        end
        if not arrival or not simulation then return nil end
        local index = math.clamp(math.floor(arrival / flight.STEP) + 1, 1, simulation.n)
        local point = simulation.pos[index]
        if deps.clears and not deps.clears(simulation, arrival, context) then return nil end
        local reach = context.radius + (receiver.controlReach or 2.1)
        local receiverMargin = arrival - M.reachTime(receiver, point, reach)
        local margin, threat = M.routeSafety(simulation, arrival, opponents, context.delay, context.radius)
        local nearest = math.huge
        for _, opponent in opponents do
            nearest = math.min(nearest, flat(M.predict(opponent, arrival) - point).Magnitude)
        end
        local progression = (point.X - from.X) * context.attack
        local uncertainty = (receiver.uncertainty or 0) + flat(receiver.acceleration or V3.zero).Magnitude * math.min(arrival, 0.4) ^ 2 * 0.5
        local safe = margin >= 0 and receiverMargin >= -0.02
        local score = math.clamp(margin, -2, 2) * 100 + math.min(nearest, 25) * 1.5
            + progression * 0.3 - arrival * 6 - uncertainty * 8 - (if lofted then 3 else 0)
        return {receiver = receiver, target = endpoint, family = familyName, type = passType, velocity = velocity,
            spin = spin, flightTime = arrival, sample = sample, simulation = simulation, miss = miss, safe = safe,
            margin = margin, receiverMargin = receiverMargin, threat = threat, score = score, speedFactor = speedFactor}
    end
    function M.better(a, b)
        if not b then return true end
        if a.safe ~= b.safe then return a.safe end
        if math.abs(a.score - b.score) > 0.001 then return a.score > b.score end
        return a.flightTime < b.flightTime
    end
    function M.choose(sample, teammates, opponents, options, context)
        local best
        local summaries = {}
        for _, receiver in teammates do
            if receiver.available then
                local candidate
                if options.passType ~= "Lofted" then
                    for _, power in {1, 0.8, 0.6} do
                        local plan = M.solveReceiver(sample, receiver, opponents, options, context, "Ground", power)
                        if plan and M.better(plan, candidate) then candidate = plan end
                    end
                end
                if options.passType == "Lofted" or (options.passType == "Auto" and (not candidate or not candidate.safe)) then
                    for _, power in {1, 0.85, 1.15} do
                        local plan = M.solveReceiver(sample, receiver, opponents, options, context, "Lofted", power)
                        if plan and M.better(plan, candidate) then candidate = plan end
                    end
                end
                if candidate then
                    table.insert(summaries, {id = receiver.id, safe = candidate.safe, margin = candidate.margin, score = candidate.score,
                        target = candidate.target, type = candidate.type, flightTime = candidate.flightTime})
                    if M.better(candidate, best) then best = candidate end
                end
            end
            if deps.budget then deps.budget() end
        end
        return best, summaries
    end
    return M
end


local function reticleReceiver(actors, origin, direction, tolerance)
    if direction.Magnitude < 1e-6 then return nil end
    direction = direction.Unit
    local closest, nearest, bestError = math.huge, nil, math.huge
    for _, actor in actors do
        local cf, size = actor.boundsCF, actor.boundsSize
        if not cf or not size then continue end
        local depth = (cf.Position - origin):Dot(direction)
        if depth <= 0 then continue end
        local localOrigin, localDirection = cf:PointToObjectSpace(origin), cf:VectorToObjectSpace(direction)
        local half = size * 0.5
        local point = localOrigin + localDirection * depth
        local offset = Vector3.new(math.max(math.abs(point.X) - half.X, 0),
            math.max(math.abs(point.Y) - half.Y, 0), math.max(math.abs(point.Z) - half.Z, 0))
        local aimError = offset.Magnitude / math.max(depth, 1)
        half += Vector3.one * depth * (tolerance or 0)
        local enter, leave = 0, math.huge
        for _, axis in {"X", "Y", "Z"} do
            local start, step, extent = localOrigin[axis], localDirection[axis], half[axis]
            if math.abs(step) < 1e-7 then
                if math.abs(start) > extent then leave = -1; break end
            else
                local a, b = (-extent - start) / step, (extent - start) / step
                if a > b then a, b = b, a end
                enter, leave = math.max(enter, a), math.min(leave, b)
                if enter > leave then break end
            end
        end
        if enter <= leave and leave >= 0 and aimError <= (tolerance or 0) + 1e-6
            and (aimError < bestError - 1e-6 or (math.abs(aimError - bestError) <= 1e-6 and enter < closest)) then
            closest, nearest, bestError = enter, actor, aimError
        end
    end
    return nearest, closest
end

local Passing = (function()
    local M: any = {planning = false, nextAt = 0, generation = 0, history = {}, status = "Ready"}
    local World = module(gameModules.BallSim, "World")
    local Bounds = module(gameModules, "PitchBounds")
    local replay = module(client, "InstantReplay")
    local observations = setmetatable({}, {__mode = "k"})
    local roster = {teammates = {}, opponents = {}, actors = {}}
    local outline = Instance.new("Highlight")
    outline.Name = "PoopSoccerPassTarget"
    outline.FillTransparency = 1
    outline.OutlineTransparency = 0.2
    outline.DepthMode = Enum.HighlightDepthMode.Occluded
    outline.Enabled = false
    outline.Parent = workspace
    local function actor(model, at)
        local r = model:FindFirstChild("Root")
        local id = model:GetAttribute("DribbleId")
        if not r or not r:IsA("BasePart") or type(id) ~= "number" or id <= 0 then return nil end
        local cm = model:FindFirstChildOfClass("ControllerManager")
        if not cm then return nil end
        local ground = cm:FindFirstChild("GroundController")
        local velocity = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
        local speed = math.max(cm.BaseMoveSpeed, velocity.Magnitude, 1)
        local old = observations[model]
        local acceleration = old and old.acceleration or Vector3.zero
        local uncertainty = old and old.uncertainty or 0
        local observedFor = old and old.window or 0
        if old and at - old.at >= 0.035 and at - old.at < 0.5 then
            observedFor = at - old.at
            local observed = (r.Position - old.pos) * Vector3.new(1, 0, 1) / observedFor
            uncertainty = (observed - velocity).Magnitude * observedFor
            acceleration = (velocity - old.vel) / observedFor
        end
        if not old or at - old.at >= 0.035 then
            observations[model] = {at = at, pos = r.Position, vel = velocity,
                acceleration = acceleration, uncertainty = uncertainty, window = observedFor}
        end
        local height = model:GetAttribute("Height") or 8.4
        local rootHeight = model:GetAttribute("RootHeight") or 4.697
        local groundY = Ball.groundBallY(r.Position)
        local radius = Flight.RADIUS or 0.879
        local aboveFloor = math.max(r.Position.Y - (groundY - radius + rootHeight), 0)
        local other = Players:GetPlayerFromCharacter(model)
        local boundsCF, boundsSize = model:GetBoundingBox()
        return {model = model, player = other, id = id, pos = r.Position, vel = velocity,
            boundsCF = boundsCF, boundsSize = boundsSize,
            acceleration = acceleration, accelerationHorizon = observedFor,
            uncertainty = uncertainty, speed = speed,
            accel = speed / math.max(ground and ground.AccelerationTime or 0.18, 0.01),
            groundY = groundY, receiveY = groundY + aboveFloor,
            upperReach = height - rootHeight + 0.3,
            reach = if model:GetAttribute("Role") == "Goalkeeper" then 3.5 else 2.1,
            controlReach = 2.1, controlHeight = 2.5,
            available = model:GetAttribute("BodyState") == "Animated" and not r.Anchored,
            team = model:GetAttribute("Team")}
    end
    local function updateRoster()
        local c, at = player.Character, now()
        local team = c and c:GetAttribute("Team")
        local allies, enemies = {}, {}
        for _, model in Tags:GetTagged("MannequinCharacter") do
            if model:IsA("Model") and model ~= c and model:IsDescendantOf(workspace) then
                local a = actor(model, at)
                if a and (a.team == "Blue" or a.team == "Red") then
                    table.insert(if a.team == team then allies else enemies, a)
                end
            end
        end
        local actors = table.clone(allies)
        for _, enemy in enemies do table.insert(actors, enemy) end
        roster = {teammates = allies, opponents = enemies, actors = actors, at = at}
    end
    local aimRaycast = RaycastParams.new()
    aimRaycast.FilterType = Enum.RaycastFilterType.Exclude
    aimRaycast.RespectCanCollide = true
    function M.aimTarget()
        local camera = workspace.CurrentCamera
        local character = player.Character
        if not camera or not character then return nil end
        local size = camera.ViewportSize
        local ray = camera:ViewportPointToRay(size.X * 0.5, size.Y * 0.5)
        local receiver = reticleReceiver(roster.actors, ray.Origin, ray.Direction, math.tan(math.rad(4)))
        if not receiver or not receiver.available or receiver.team ~= character:GetAttribute("Team") then return nil end
        local ignored = {character}
        local ball = Ball.getBall()
        if ball then table.insert(ignored, ball) end
        aimRaycast.FilterDescendantsInstances = ignored
        local obstruction = workspace:Raycast(ray.Origin, receiver.boundsCF.Position - ray.Origin, aimRaycast)
        if obstruction and not obstruction.Instance:IsDescendantOf(receiver.model) then return nil end
        return receiver
    end
    M.receiverMode = "Reticle"
    local function context(sample)
        local params = Flight.params(sample.ball)
        local bounds = Bounds.get()
        local goal = mouth(sample.ball)
        return {params = params, groundY = Ball.groundBallY(sample.from),
            radius = sample.ball.Size.X * 0.5, bounds = bounds and bounds.edge,
            frames = World.get().frames, frameParams = World.params(),
            delay = math.max(sample.time - now(), 0) + math.max(player:GetAttribute("Ping") or 0, 0) / 2000,
            attack = goal and goal.out or 1}
    end
    local function clears(simulation, arrival, ctx)
        for i = 1, math.min(simulation.n - 1, math.ceil(arrival / Flight.STEP)) do
            local t = (i - 1) * Flight.STEP
            local duration = math.min(Flight.STEP, arrival - t)
            if duration <= 0 then break end
            local rolling = simulation.rollAt and t >= simulation.rollAt
            if frameContact(ctx.frames, simulation.pos[i], simulation.vel[i],
                if rolling then 0 else ctx.frameParams.gravity, duration, ctx.radius) then return false end
        end
        return true
    end
    local function makePlanner(budget)
        return makePassingPlanner({Vector3 = Vector3, flight = Flight, rules = KickRules, families = Families,
            budget = budget, clears = clears})
    end
    local planner = makePlanner(nil)
    M.planner = planner
    local function refreshHighlight()
        local forecast = M.forecast
        local aimed = M.aimTarget()
        outline.Enabled = cfg.passing and cfg.passVisual and forecast ~= nil and aimed ~= nil
            and aimed.id == forecast.receiver.id and forecast.receiver.model.Parent ~= nil
        outline.Adornee = forecast and forecast.receiver.model
        if forecast then outline.OutlineColor = if forecast.safe then Color3.fromRGB(104, 211, 171) else Color3.fromRGB(255, 191, 92) end
    end
    function M.request()
        if not cfg.passing or S.busy or M.planning or os.clock() < M.nextAt or replay.playing() then return end
        local sample = ballSample()
        if not sample or not sample.state then M.forecast = nil; refreshHighlight(); return end
        local receiver = M.aimTarget()
        if not receiver then
            M.forecast = nil
            M.status = "Aim at a teammate"
            refreshHighlight()
            return
        end
        local options = table.clone(cfg)
        M.generation += 1
        local generation, character = M.generation, player.Character
        M.planning = generation
        local slice = os.clock()
        local function cancelled()
            local state = ownState()
            local aimed = M.aimTarget()
            return not aimed or aimed.id ~= receiver.id or not life.alive() or not cfg.passing or S.busy or M.generation ~= generation
                or Ball.getBall() ~= sample.ball or player.Character ~= character or not state or state.pid ~= sample.pid
        end
        local function budget()
            if cancelled() then error("Pass forecast superseded", 0) end
            if os.clock() - slice >= 0.002 then
                Run.Heartbeat:Wait()
                slice = os.clock()
                if cancelled() then error("Pass forecast superseded", 0) end
            end
        end
        local worker = makePlanner(budget)
        task.defer(function()
            local started = os.clock()
            local ok, plan, candidates = pcall(worker.choose, sample, {receiver}, roster.opponents, options, context(sample))
            local superseded = cancelled() or cfg.passType ~= options.passType
            if M.planning == generation then M.planning = false end
            if not superseded then
                M.forecast = if ok then plan else nil
                M.candidates = candidates
                M.forecastAt = now()
                M.forecastKey = options.passType
                M.status = if plan and ok then "Ready for " .. (plan.receiver.player and plan.receiver.player.DisplayName or plan.receiver.model.Name)
                    elseif ok then "No receiver is ready" else "Updating pass"
                if not ok and not tostring(plan):find("Pass forecast superseded", 1, true) then M.error = tostring(plan) end
                refreshHighlight()
            end
            M.lastWorkMs = (os.clock() - started) * 1000
            M.nextAt = os.clock() + 0.15
        end)
    end
    function M.refit(sample, previous)
        updateRoster()
        local receiver
        for _, candidate in roster.teammates do if candidate.id == previous.receiver.id then receiver = candidate; break end end
        if not receiver or not receiver.available then return nil end
        return planner.solveReceiver(sample, receiver, roster.opponents, cfg, context(sample), previous.type, previous.speedFactor)
    end
    local function watch(record)
        task.spawn(function()
            local deadline = now() + record.flightTime + 3
            while life.alive() and record.ball.Parent and now() < deadline do
                if Ball.getBall() ~= record.ball then record.outcome = "Ball changed"; return end
                local event = Flight.decode(record.ball:GetAttribute("KickFlight"))
                if event and event.pid == record.pid + 1 and event.by == record.by and event.family == record.family
                    and math.abs(event.t - record.releaseAt) < 0.25 then record.accepted, record.serverFlight = true, event end
                local owner = record.ball:GetAttribute("Possessor")
                local pid = record.ball:GetAttribute("PossessionId")
                if owner and owner ~= 0 and owner ~= record.by and pid and pid > record.pid then
                    record.receivedBy = owner
                    record.outcome = "Possession changed"
                    for _, model in Tags:GetTagged("MannequinCharacter") do
                        if model:GetAttribute("DribbleId") == owner then
                            record.receivedModel = model.Name
                            record.completed = model:GetAttribute("Team") == record.team
                            record.intendedReceiver = owner == record.receiverId
                            record.outcome = if record.completed then "Teammate received" else "Intercepted"
                            return
                        end
                    end
                    return
                end
                task.wait(0.05)
            end
            record.outcome = if record.accepted then "Server accepted; reception unconfirmed" else "Release unconfirmed"
        end)
    end
    function M.fire(silent, automatic)
        if not life.alive() or not cfg.passing or S.busy or replay.playing() or Input:GetFocusedTextBox() or GuiService.MenuIsOpen
            or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return false end
        local sample, why = ballSample()
        if not sample or not sample.state then
            if not silent then notify("Pass", why or "Take possession to pass") end
            return false
        end
        M.generation += 1
        updateRoster()
        local receiver = M.aimTarget()
        if not receiver then
            M.status = "Aim at a teammate"
            M.forecast = nil
            refreshHighlight()
            if not silent then notify("Pass", M.status) end
            return false
        end
        S.busy = true
        local character, serial = player.Character, manualKickSerial
        local ok, sent, reason = pcall(function()
            local plan = M.forecast
            if plan and plan.receiver.id == receiver.id and M.forecastKey == cfg.passType and plan.sample.ball == sample.ball and plan.sample.pid == sample.pid
                and now() - (M.forecastAt or 0) < 1 then
                plan = M.refit(sample, plan)
            else
                local slice = os.clock()
                local function prepareBudget()
                    local state = ownState()
                    if not life.alive() or player.Character ~= character or not state or state.pid ~= sample.pid
                        or manualKickSerial ~= serial then error("Pass preparation interrupted", 0) end
                    if os.clock() - slice >= 0.004 then Run.Heartbeat:Wait(); slice = os.clock() end
                end
                plan = makePlanner(prepareBudget).choose(sample, {receiver}, roster.opponents, cfg, context(sample))
            end
            if not plan then return false, "No receiver is ready" end
            if automatic and not plan.safe then return false, "Pass lane changed" end
            local windup = ballSample()
            if not windup or not windup.state or windup.ball ~= sample.ball or windup.pid ~= sample.pid
                or player.Character ~= character or manualKickSerial ~= serial then return false, "Possession changed" end
            plan = M.refit(windup, plan)
            if not plan then return false, "Receiver moved out of this pass" end
            if automatic and not plan.safe then return false, "Pass lane changed" end
            local motion, adjusted, motionWhy = beginKickMotion(windup, plan, M.refit)
            if motionWhy then return false, motionWhy end
            if motion then
                plan = adjusted
                while life.alive() and now() < motion.contactAt do
                    if player.Character ~= character or character:GetAttribute("BodyState") ~= "Animated"
                        or kickMotion ~= motion or manualKickSerial ~= serial then return false, "Pass interrupted" end
                    Run.Heartbeat:Wait()
                end
            end
            local fresh = ballSample()
            if not fresh or not fresh.state or fresh.ball ~= sample.ball or fresh.pid ~= sample.pid
                or player.Character ~= character or manualKickSerial ~= serial then return false, "Possession changed" end
            plan = M.refit(fresh, plan)
            if not plan then return false, "Receiver moved out of this pass" end
            if automatic and not plan.safe then return false, "Pass lane changed" end
            local record = {at = now(), releaseAt = fresh.time, pid = fresh.pid, by = character:GetAttribute("DribbleId"),
                team = character:GetAttribute("Team"), ball = fresh.ball, family = plan.family, receiverId = plan.receiver.id,
                aimedAtStart = receiver.id, target = plan.target, velocity = plan.velocity, spin = plan.spin, flightTime = plan.flightTime,
                margin = plan.margin, safe = plan.safe, accepted = false, outcome = "Checking release"}
            if not Dribble.strike(fresh.from, plan.velocity, plan.spin, plan.family, fresh.time) then return false, "Pass release was interrupted" end
            if motion then
                motion.released, motion.releasedAt, motion.pass = true, now(), true
                motion.recoveryUntil = motion.releasedAt + motion.recoveryDuration
            end
            guardRelease(fresh)
            lastAction = os.clock()
            M.last, S.lastPass = record, record
            table.insert(M.history, record)
            if #M.history > 20 then table.remove(M.history, 1) end
            M.forecast = nil
            watch(record)
            return true
        end)
        S.busy = false
        if not ok or not sent then cancelKickMotion("Pass cancelled") end
        if not ok then M.error = tostring(sent) end
        M.status = if ok and sent then "Pass released" else (reason or "Pass interrupted")
        if (not ok or not sent) and not silent then notify("Pass", M.status) end
        refreshHighlight()
        return ok and sent == true
    end
    local elapsed = 0
    life.connect(Run.Heartbeat, function(dt)
        if not cfg.passing then
            if M.forecast or M.planning then M.generation += 1; M.forecast = nil end
            outline.Enabled = false
            return
        end
        elapsed += dt
        if elapsed < 0.1 then return end
        elapsed = 0
        updateRoster()
        refreshHighlight()
        local aimed = M.aimTarget()
        if cfg.autoPass and M.forecast and M.forecast.safe and aimed and aimed.id == M.forecast.receiver.id and not S.busy
            and ownState() and ownState().pid == M.forecast.sample.pid then
            task.spawn(M.fire, true, true)
        else M.request() end
    end)
    life.onCleanup(function() M.generation += 1; outline:Destroy() end)
    return M
end)()
S.passing = Passing


local baseline = table.clone(Tuning.Speed)
local speedFields = {"Walk", "Jog", "Sprint", "SideStep", "BackStep", "SideStepSprint", "BackStepSprint", "Strafe", "StrafeBack", "SideSprint", "BackSprint"}
local lastApplied = {}
local function applySpeed()
    if not life.alive() then return end
    for _, key in ipairs(speedFields) do
        local value = baseline[key] * (if cfg.speedEnabled then cfg.speed else 1)
        Tuning.Speed[key] = value
        lastApplied[key] = value
    end
end
life.onCleanup(function()
    for _, key in ipairs(speedFields) do
        if Tuning.Speed[key] == lastApplied[key] then Tuning.Speed[key] = baseline[key] end
    end
end)
applySpeed()
S.applySpeed = applySpeed
local nativeSprint = Mannequin.keepSprint
life.override(Mannequin, "keepSprint", function()
    if cfg.sprint then return true end
    return nativeSprint and nativeSprint() or false
end)
local nativeSolve = Strike.solve
life.override(Strike, "solve", function(request)
    if cfg.assist then
        local replacement = table.clone(request)
        replacement.exact = true
        replacement.errorScale = 0
        return nativeSolve(replacement)
    end
    return nativeSolve(request)
end)

local Cooldowns = (function()
    local M: any = {pokeAttempts = 0, pokeStarted = 0}
    local cachedRoot, nativePoke
    local slideRestore
    local original = {}
    local function resolvePoke()
        local r = root()
        if r == cachedRoot and nativePoke then return nativePoke end
        cachedRoot, nativePoke = r, nil
        if not r then return nil end
        for _, fn in filtergc("function", {Name = "poke"}, false) do
            if debug.info(fn, "s"):match("%.PokeClient$") and debug.getupvalue(fn, 3) == player.Character
                and debug.getupvalue(fn, 9) == r and type(debug.getupvalue(fn, 6)) == "number" then
                nativePoke = fn
                break
            end
        end
        M.pokeResolved = nativePoke ~= nil
        return nativePoke
    end
    local function changeAttribute(name, value)
        if not original[name] then original[name] = {value = player:GetAttribute(name)} end
        if player:GetAttribute(name) ~= value then player:SetAttribute(name, value) end
    end
    local slideRoot, nativeSlide
    local function resolveSlide()
        local r = root()
        if r == slideRoot and nativeSlide then return nativeSlide end
        slideRoot, nativeSlide = r, nil
        if not r then return nil end
        for _, fn in ipairs(filtergc("function", {Constants = {"SlideReadyAt"}}, false)) do
            if not debug.info(fn, "s"):match("%.MannequinClient$") then continue end
            local ok, matches = pcall(function()
                local body = debug.getupvalue(fn, 1)
                local recoveryAt = debug.getupvalue(fn, 6)
                local remote = debug.getupvalue(fn, 11)
                return debug.getupvalue(fn, 2) == player.Character and debug.getupvalue(fn, 8) == r
                    and type(body) == "table" and type(body.slide) == "function"
                    and (recoveryAt == nil or type(recoveryAt) == "number")
                    and typeof(remote) == "Instance" and remote:IsA("RemoteEvent")
                    and remote.Name == "RE/MannequinSlide"
            end)
            if ok and matches then nativeSlide = fn; break end
        end
        M.slideResolved = nativeSlide ~= nil
        return nativeSlide
    end
    function M.slide()
        local fn = resolveSlide()
        if not fn then return false end
        local animator = Mannequin.getAnimator(player.Character)
        local body = animator and animator.body
        local active = body and body.active
        local recoveryAt = debug.getupvalue(fn, 6)
        if cfg.noSlideCooldown then
            changeAttribute("SlideReadyAt", 0)
            changeAttribute("SlideCooldown", 0)
            debug.setupvalue(fn, 6, nil)
        end
        M.slideAttempts = (M.slideAttempts or 0) + 1
        local ok, err = pcall(fn)
        -- The recovery timestamp is shared with dives and native recovery reporting.
        -- Clear it only during this non-yielding slide invocation, then restore it.
        if cfg.noSlideCooldown and debug.getupvalue(fn, 6) == nil then debug.setupvalue(fn, 6, recoveryAt) end
        if not ok then M.slideError = tostring(err); return false end
        local started = body and not active and body.active and body.mode == "Slide"
        if started then M.slideStarted = (M.slideStarted or 0) + 1; M.lastSlideAt = now() end
        return started == true
    end

    local function clearPoke()
        if not cfg.noPokeCooldown then return end
        local fn = resolvePoke()
        if fn then debug.setupvalue(fn, 6, -math.huge) end
        changeAttribute("PokeReadyAt", 0)
        changeAttribute("PokeCooldown", 0)
    end
    function M.poke()
        local fn = resolvePoke()
        if not fn then return false end
        if cfg.noPokeCooldown then clearPoke() end
        local c = player.Character
        local animator = c and Mannequin.getAnimator(c)
        local before = animator and animator.poke
        M.pokeAttempts += 1
        fn()
        local after = animator and animator.poke
        local started = after ~= nil and after ~= before
        if started then M.pokeStarted += 1; M.lastPokeAt = now() end
        return started
    end
    function M.apply()
        if cfg.noSlideCooldown then
            resolveSlide()
            if not slideRestore then slideRestore = life.override(Tuning.Slide, "Cooldown", 0) end
            changeAttribute("SlideReadyAt", 0)
            changeAttribute("SlideCooldown", 0)
        elseif slideRestore then
            slideRestore()
            slideRestore = nil
        end
        if cfg.noPokeCooldown then clearPoke() end
        for name, previous in original do
            local active = if name:find("Poke", 1, true) then cfg.noPokeCooldown else cfg.noSlideCooldown
            if not active then
                if player:GetAttribute(name) == 0 then player:SetAttribute(name, previous.value) end
                original[name] = nil
            end
        end
    end
    life.connect(player:GetAttributeChangedSignal("PokeReadyAt"), function()
        if cfg.noPokeCooldown and player:GetAttribute("PokeReadyAt") ~= 0 then clearPoke() end
    end)
    life.connect(player:GetAttributeChangedSignal("SlideReadyAt"), function()
        if cfg.noSlideCooldown and (player:GetAttribute("SlideReadyAt") or 0) > now() then changeAttribute("SlideReadyAt", 0) end
    end)
    local actions = game:GetService("ContextActionService")
    actions:BindActionAtPriority("PoopSoccerPokeCooldown", function(_, state)
        if not cfg.noPokeCooldown or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if state == Enum.UserInputState.Begin then M.poke() end
        return Enum.ContextActionResult.Sink
    end, false, 3000, Enum.KeyCode.Q)
    actions:BindActionAtPriority("PoopSoccerSlideCooldown", function(_, state)
        if not cfg.noSlideCooldown or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if state == Enum.UserInputState.Begin then M.slide() end
        return Enum.ContextActionResult.Sink
    end, false, 3000, Enum.KeyCode.X, Enum.KeyCode.ButtonX)
    life.connect(player.CharacterAdded, function(c)
        task.delay(0.5, function() if life.alive() and player.Character == c then M.apply() end end)
    end)
    life.onCleanup(function()
        actions:UnbindAction("PoopSoccerPokeCooldown")
        actions:UnbindAction("PoopSoccerSlideCooldown")
        if slideRestore then slideRestore(); slideRestore = nil end
        for name, previous in original do
            if player:GetAttribute(name) == 0 then player:SetAttribute(name, previous.value) end
        end
    end)
    M.apply()
    return M
end)()
S.cooldowns = Cooldowns


local pokeSight = RaycastParams.new()
pokeSight.FilterType = Enum.RaycastFilterType.Exclude
pokeSight.RespectCanCollide = true
local pokeAction, pokeCallback
local lastPokeAttempt = -10
function S.pokeOpportunity()
    if not life.alive() then return nil, "Hub unloaded" end
    local character, r = player.Character, root()
    local ball = Ball.getBall()
    if not character or not r or not ball then return nil, "Spawn on the pitch first" end
    if S.busy or ownState() or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return nil, "Waiting for controls" end
    if character:GetAttribute("BodyState") ~= "Animated" then return nil, "Waiting until standing" end
    local team = character:GetAttribute("Team")
    if team ~= "Blue" and team ~= "Red" then return nil, "Join a team first" end
    if workspace:GetAttribute("ProServer") == true then
        local phase = game:GetService("ReplicatedStorage"):FindFirstChild("ProState")
        if phase and phase:GetAttribute("Phase") ~= "Play" then return nil, "Waiting for play" end
    end
    local carrierId = ball:GetAttribute("Possessor")
    if type(carrierId) ~= "number" or carrierId <= 0 or carrierId == character:GetAttribute("DribbleId") then return nil, "No opposing ball carrier" end
    local carrier, carrierRoot, carrierPlayer
    for _, other in ipairs(Players:GetPlayers()) do
        local model = other.Character
        if other ~= player and model and model:GetAttribute("DribbleId") == carrierId then
            carrier, carrierRoot, carrierPlayer = model, model:FindFirstChild("Root"), other
            break
        end
    end
    if not carrier or not carrierRoot or carrier:GetAttribute("Team") == team then return nil, "No opposing ball carrier" end
    if carrier:GetAttribute("Team") ~= "Blue" and carrier:GetAttribute("Team") ~= "Red" then return nil, "Carrier is off the pitch" end
    local controller = character:FindFirstChild("ControllerManager")
    if not controller or controller.ActiveController ~= controller:FindFirstChild("GroundController") then return nil, "Waiting until grounded" end
    if not cfg.noPokeCooldown and now() < (player:GetAttribute("PokeReadyAt") or 0) then return nil, "Poke cooling down" end
    local animator = Mannequin.getAnimator(character)
    if not animator or animator.kick or (animator.kickS and not animator.kickS.done) or PokeLegs.reaching(animator) then return nil, "Waiting for current action" end
    local position, velocity = Ball.freeState()
    position = position or Ball.getPosition()
    if not position then return nil, "Ball unavailable" end
    velocity = velocity or carrierRoot.AssemblyLinearVelocity
    local predicted = position + velocity * Vector3.new(1, 0, 1) * PokeLegs.CONTACT
    local origin = r.Position + (animator.visualOffset or Vector3.zero)
    local delta = (predicted - origin) * Vector3.new(1, 0, 1)
    local distance = delta.Magnitude
    local carrierDistance = ((carrierRoot.Position - r.Position) * Vector3.new(1, 0, 1)).Magnitude
    if distance > PokeLegs.MAX_REACH - 0.25 or carrierDistance > PokeLegs.MAX_REACH + 3 then return nil, "Carrier outside poke reach" end
    local forward = r.CFrame.LookVector * Vector3.new(1, 0, 1)
    local turn = distance > 0.5 and forward.Magnitude > 0.001 and forward.Unit:Dot(delta.Unit) < math.cos(PokeLegs.MAX_TURN)
    local futureOrigin = origin + r.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * (PokeLegs.CONTACT * 0.8)
    if ((predicted - futureOrigin) * Vector3.new(1, 0, 1)).Magnitude > PokeLegs.MAX_REACH - 0.1 then return nil, "Ball moving out of reach" end
    if predicted.Y - (Ball.groundBallY(predicted) - 0.84) > PokeLegs.MAX_HEIGHT then return nil, "Ball above poke height" end
    local ignored = {character, ball}
    local ballView = workspace:FindFirstChild("BallView")
    if ballView then table.insert(ignored, ballView) end
    pokeSight.FilterDescendantsInstances = ignored
    local obstacle = workspace:Raycast(origin, predicted - origin, pokeSight)
    if obstacle and not obstacle.Instance:IsDescendantOf(carrier) then return nil, "Poke path blocked" end
    return {ball = ball, model = carrier, root = carrierRoot, player = carrierPlayer, id = carrierId,
        pid = ball:GetAttribute("PossessionId"), distance = distance, carrierDistance = carrierDistance, animator = animator,
        turn = turn, direction = if distance > 0.01 then delta.Unit else forward, characterRoot = r, controller = controller}
end
local function nativePokeCallback()
    if S.cooldowns then return S.cooldowns.poke end
    if pokeAction and pokeAction.Parent and pokeCallback then return pokeCallback end
    local context = player.PlayerScripts:FindFirstChild("Poke")
    local action = context and context:FindFirstChild("Poke")
    if not action then return nil end
    for _, connection in ipairs(getconnections(action.Pressed)) do
        local callback = connection.Function
        if callback and string.find(debug.info(callback, "s"), "PokeClient", 1, true) then
            pokeAction, pokeCallback = action, callback
            return callback
        end
    end
    return nil
end
function S.pokeCarrier(silent)
    if not life.alive() then return false end
    local opportunity, reason = S.pokeOpportunity()
    if not opportunity then
        S.pokeStatus = reason
        if not silent then notify("Poke", reason) end
        return false
    end
    if opportunity.turn then
        S.pokeStatus = "Face the ball carrier"
        return false
    end
    if S.lastPokeAlignment and S.lastPokeAlignment.pid == opportunity.pid and now() - S.lastPokeAlignment.at < 0.04 then return false end
    if os.clock() - lastPokeAttempt < 0.2 then return false end
    lastPokeAttempt = os.clock()
    local callback = nativePokeCallback()
    if not callback then S.pokeStatus = "Native poke control is loading"; return false end
    if opportunity.ball:GetAttribute("Possessor") ~= opportunity.id or opportunity.ball:GetAttribute("PossessionId") ~= opportunity.pid then return false end
    local before = opportunity.animator.poke
    local ok, err = pcall(callback)
    if not ok then S.pokeError = tostring(err); S.pokeStatus = "Poke unavailable"; return false end
    local active = opportunity.animator.poke
    if not active or active == before then S.pokeStatus = "Native poke is not ready"; return false end
    local record: any = {at = now(), target = opportunity.player.DisplayName, userId = opportunity.player.UserId,
        ball = opportunity.ball, ownId = player.Character:GetAttribute("DribbleId"), carrierId = opportunity.id, possessorAtAttempt = opportunity.ball:GetAttribute("Possessor"), pid = opportunity.pid,
        distance = opportunity.distance, carrierDistance = opportunity.carrierDistance, pokeId = active.id,
        won = false, status = "Poking the ball carrier"}
    S.lastPoke = record
    table.insert(S.pokeHistory, record)
    if #S.pokeHistory > 20 then table.remove(S.pokeHistory, 1) end
    S.pokeStatus = "Poking " .. record.target
    if not silent then notify("Poke", "Targeting ball carrier " .. record.target .. ".") end
    task.spawn(function()
        local finish = os.clock() + 1.7
        while life.alive() and opportunity.ball.Parent and os.clock() < finish do
            local character = player.Character
            local mine = character and character:GetAttribute("DribbleId")
            local holder = opportunity.ball:GetAttribute("Possessor")
            local pid = opportunity.ball:GetAttribute("PossessionId")
            if Ball.getBall() ~= opportunity.ball then break end
            local poke = opportunity.animator.pokeS
            if character and poke and poke.id == record.pokeId and not poke.done
                and now() - record.at < PokeLegs.REACH + PokeLegs.HOLD + 0.1 then
                local position = Ball.getPosition()
                if position then
                    for _, name in ipairs({"LeftFoot", "RightFoot"}) do
                        local foot = character:FindFirstChild(name)
                        if foot and foot:IsA("BasePart") then
                            local p, half = foot.CFrame:PointToObjectSpace(position), foot.Size * 0.5
                            local closest = Vector3.new(math.clamp(p.X, -half.X, half.X), math.clamp(p.Y, -half.Y, half.Y), math.clamp(p.Z, -half.Z, half.Z))
                            local gap = (p - closest).Magnitude
                            record.footGap = math.min(record.footGap or math.huge, gap)
                            if gap < opportunity.ball.Size.X * 0.5 + 0.12 then record.contactAt = now() end
                        end
                    end
                end
            end
            local flight = Flight.decode(opportunity.ball:GetAttribute("KickFlight"))
            local freshShot = flight and flight.by == record.ownId and flight.t >= record.at - 0.05
            local release = {pid = pid, owner = tonumber(holder) or 0, by = opportunity.ball:GetAttribute("ReleasedBy"),
                at = opportunity.ball:GetAttribute("ReleasedAt"), now = now(), freshShot = freshShot == true}
            if S.pokeRecovery.releaseMatches(record, release) then
                record.releaseConfirmed = true
                record.releaseAt, record.releasedBy = release.at, release.by
                if release.owner <= 0 then
                    record.recoveryPid = pid
                    if not record.recoveryUntil then record.recoveryUntil = math.min(record.at + 1.5, now() + 0.85) end
                end
            end
            if pid ~= record.pid and holder ~= record.carrierId then
                record.changed = true
                record.status = "Carrier lost possession"
            end
            if mine == record.ownId and holder == mine and pid ~= record.pid and record.releaseConfirmed then
                record.won = true
                record.receipt = {at = now(), pid = pid, owner = holder, releasedBy = opportunity.ball:GetAttribute("ReleasedBy"), releasedAt = opportunity.ball:GetAttribute("ReleasedAt")}
                record.status = "Ball won from " .. record.target
                break
            end
            task.wait(0.04)
        end
        if life.alive() and S.lastPoke == record then
            if not record.changed and not record.won then record.status = "Poke finished; carrier kept possession" end
            S.pokeStatus = record.status
            if record.won then notify("Pickpocket", record.status) end
        end
    end)
    return true
end
local guides = Instance.new("Folder")
guides.Name = "PoopSoccerGuides"
guides.Parent = workspace
life.onCleanup(function() guides:Destroy() end)
local function guidePart(name, size, colour)
    local part = Instance.new("Part")
    part.Name = name
    part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
    part.CastShadow = false
    part.Material = Enum.Material.Neon
    part.Color = colour
    part.Size = size
    part.Transparency = 1
    part.Parent = guides
    return part
end
local targetMarker = guidePart("Target", Vector3.one * 0.65, Color3.fromRGB(255, 191, 92))
targetMarker.Shape = Enum.PartType.Ball
local ballMarker = guidePart("Ball", Vector3.new(0.08, 2.2, 2.2), Color3.fromRGB(104, 211, 171))
ballMarker.Shape = Enum.PartType.Cylinder

local Grasp = (function()
    local M: any = {maxRange = 32, sent = 0, accepted = 0, refused = 0, nextAt = 0}
    local rules = module(gameModules:WaitForChild("Dribble"), "Rules")
    local sim = module(gameModules, "BallSim")
    local remote = Net:RemoteEvent("DribbleClaim")
    function M.range()
        return math.clamp(tonumber(cfg.ballGrabRange) or 24, 4, M.maxRange)
    end
    function M.availableRange()
        local ball, r = Ball.getBall(), root()
        local event = ball and sim.decode(ball:GetAttribute("BallSim"))
        if not event or not r then return math.min(8, M.range()) end
        local age = math.clamp(now() - event.t - 0.03, 0, 1.75)
        local speed = math.max(r.AssemblyLinearVelocity.Magnitude, rules.Server.MinSpeed)
        return math.min(M.range(), speed * (age + rules.Server.SeeLate) + 4.5, (rules.Touch.MaxLaunch + 1) * 0.9)
    end
    function M.request(allowAir)
        if os.clock() < M.nextAt or M.pending or S.busy or not life.alive() then return false end
        local character, r, ball = player.Character, root(), Ball.getBall()
        local pro = game.ReplicatedStorage:FindFirstChild("ProState")
        if not character or not r or not ball or ball:GetAttribute("Possessor") ~= 0
            or character:GetAttribute("BodyState") ~= "Animated" or r.Anchored
            or Input:GetFocusedTextBox() or GuiService.MenuIsOpen or (pro and pro:GetAttribute("Phase") ~= "Play") then return false end
        local ownId, pid = character:GetAttribute("DribbleId"), ball:GetAttribute("PossessionId")
        local event = sim.decode(ball:GetAttribute("BallSim"))
        local clock = now()
        local current = Ball.freeSample(clock)
        if type(ownId) ~= "number" or ownId <= 0 or type(pid) ~= "number" or not event or not current then return false end
        local distance = ((current - r.Position) * Vector3.new(1, 0, 1)).Magnitude
        if distance > M.range() or distance < 1 then return false end
        for _, lag in ipairs({0, 0.35, 0.75, 1.2, 1.75}) do
            local at = clock - lag
            if at >= event.t + 0.01 then
                local position = Ball.freeSample(at)
                if position and (allowAir or math.abs(position.Y - Ball.groundBallY(position)) < 1.2) then
                    local target = r.Position + r.CFrame.LookVector * 0.9
                    local offset = (target - position) * Vector3.new(1, 0, 1)
                    local meta = {pid = pid + 1, seq = 1, nleg = 0, leg = 1, part = "Sole", kind = "Glue",
                        stride = 0, root = r.Position * Vector3.new(1, 0, 1), nt = at}
                    local segment = Path.carry(meta, at, position, offset / 0.9, at + 0.9, target, Vector3.zero)
                    if rules.checkTouch(nil, segment, clock, r.Position, r.AssemblyLinearVelocity.Magnitude, Path.params(ball)) then
                        M.pending = {pid = pid, ownId = ownId, sentAt = os.clock(), distance = distance,
                            clock = at, segment = segment, ball = ball, character = character}
                        remote:FireServer(pid, Path.encode(segment))
                        M.sent += 1
                        M.nextAt = os.clock() + 0.35
                        return true
                    end
                end
            end
        end
        return false
    end
    life.connect(Net:RemoteEvent("DribbleReject").OnClientEvent, function(pid)
        if M.pending and (pid == M.pending.pid or pid == M.pending.pid + 1) then
            M.refused += 1
            M.pending = nil
        end
    end)
    life.connect(Run.Heartbeat, function()
        local record = M.pending
        if not record then return end
        local ball = record.ball
        if not ball.Parent or player.Character ~= record.character or os.clock() - record.sentAt > 1.1 then M.pending = nil; return end
        local path = Path.decode(ball:GetAttribute("DribblePath"))
        if ball:GetAttribute("Possessor") == record.ownId and ball:GetAttribute("PossessionId") == record.pid + 1
            and path and path.pid == record.pid + 1 then
            record.accepted = true
            record.receipt = path
            M.lastAccepted, M.pending = record, nil
            M.accepted += 1
        end
    end)
    life.onCleanup(function() M.pending = nil end)
    return M
end)()
S.grasp = Grasp


local RestartAccess = {reads = 0, installed = false}
function RestartAccess.allowed(phase, kind, taker)
    return (phase == "Dead" or phase == "Restart") and (kind == "FreeKick" or kind == "IndirectFreeKick" or kind == "ThrowIn" or kind == "Throw-in" or kind == "Throw" or kind == "Penalty" or kind == "GoalKick" or kind == "Corner" or kind == "KickOff")
        and taker ~= player.UserId
end
S.restartAccess = RestartAccess
do
    local pro = client:FindFirstChild("Pro")
    local setPiece = pro and pro:FindFirstChild("SetPiece")
    local state = game.ReplicatedStorage:FindFirstChild("ProState")
    if setPiece and state then
        local ok, err = pcall(function()
            local native = require(setPiece)
            local step
            for _, value in pairs(debug.getupvalues(native.start)) do
                if type(value) == "function" and debug.info(value, "n") == "step" then step = value; break end
            end
            if not step then error("Set-piece movement callback unavailable") end
            local index
            for i, value in pairs(debug.getupvalues(step)) do if value == state then index = i; break end end
            if not index then error("Set-piece state unavailable") end
            local proxy = {}
            function proxy:GetAttribute(key)
                if key == "KeepTeam" and RestartAccess.allowed(state:GetAttribute("Phase"), state:GetAttribute("Restart"), state:GetAttribute("Taker")) then
                    RestartAccess.reads += 1
                    RestartAccess.lastAllowed = {at = now(), phase = state:GetAttribute("Phase"), kind = state:GetAttribute("Restart"), taker = state:GetAttribute("Taker")}
                    return ""
                end
                return state:GetAttribute(key)
            end
            function proxy:GetAttributeChangedSignal(key) return state:GetAttributeChangedSignal(key) end
            debug.setupvalue(step, index, proxy)
            RestartAccess.installed = debug.getupvalue(step, index) == proxy
            life.onCleanup(function()
                if debug.getupvalue(step, index) == proxy then debug.setupvalue(step, index, state) end
            end)
        end)
        if not ok then RestartAccess.error = tostring(err) end
    end
end

do
    local pro = client:FindFirstChild("Pro")
    local penaltyLine = pro and pro:FindFirstChild("PenaltyLine")
    local state = game:GetService("ReplicatedStorage"):FindFirstChild("ProState")
    if penaltyLine and state then
        local ok, err = pcall(function()
            local seen = {}
            local function find(fn, depth)
                if seen[fn] or depth > 4 then return nil end
                seen[fn] = true
                if debug.info(fn, "n") == "holding" then return fn end
                for _, value in pairs(debug.getupvalues(fn)) do
                    if type(value) == "function" then
                        local result = find(value, depth + 1)
                        if result then return result end
                    end
                end
                return nil
            end
            local holding = find(require(penaltyLine).start, 0)
            if not holding then error("Penalty movement callback unavailable") end
            for index, value in pairs(debug.getupvalues(holding)) do
                if value == state then
                    local proxy = {}
                    function proxy:GetAttribute(key)
                        if key == "LineKeep" and state:GetAttribute("Restart") == "Penalty"
                            and RestartAccess.allowed(state:GetAttribute("Phase"), "Penalty", state:GetAttribute("Taker")) then
                            RestartAccess.penaltyReads = (RestartAccess.penaltyReads or 0) + 1
                            return 0
                        end
                        return state:GetAttribute(key)
                    end
                    function proxy:GetAttributeChangedSignal(key) return state:GetAttributeChangedSignal(key) end
                    debug.setupvalue(holding, index, proxy)
                    RestartAccess.penaltyInstalled = debug.getupvalue(holding, index) == proxy
                    life.onCleanup(function()
                        if debug.getupvalue(holding, index) == proxy then debug.setupvalue(holding, index, state) end
                    end)
                    return
                end
            end
            error("Penalty state unavailable")
        end)
        if not ok then RestartAccess.penaltyError = tostring(err) end
    end
end
do
    local kickoff = client:FindFirstChild("KickoffHold")
    if kickoff then
        local ok, err = pcall(function()
            local native = module(client, "KickoffHold")
            local keep = table.clone(native.FREEZE_KEEP)
            keep.Mannequin = true
            local restore = life.override(native, "FREEZE_KEEP", keep)
            local hold, held
            for _, value in pairs(debug.getupvalues(native.hold)) do
                if type(value) == "function" and debug.info(value, "n") == "hold" then hold = value; break end
            end
            if not hold then restore(); error("Kickoff movement callback unavailable") end
            for _, value in pairs(debug.getupvalues(hold)) do
                if type(value) == "table" and value ~= native then held = value; break end
            end
            if not held then restore(); error("Kickoff input state unavailable") end
            for action, record in pairs(held) do
                local context = action:FindFirstAncestorOfClass("InputContext")
                if context and context.Name == "Mannequin" then
                    record.watch:Disconnect()
                    held[action] = nil
                    action.Enabled = record.was
                end
            end
            RestartAccess.kickoffInstalled = true
            life.onCleanup(function()
                restore()
                if native.holding() then
                    for _, action in ipairs(player.PlayerScripts:GetDescendants()) do
                        if action:IsA("InputAction") then hold(action) end
                    end
                end
            end)
        end)
        if not ok then RestartAccess.kickoffError = tostring(err) end
    end
end
local Visual = (function()
    local Sim = module(gameModules, "BallSim")
    local World = module(gameModules.BallSim, "World")
    local Bounds = module(gameModules, "PitchBounds")
    local V: any = {generation = 0, planning = false, nextAt = 0, drawFrames = 0, forecastCount = 0}
    local parts, drawn, velocities, shown = {}, {}, {}, {}
    local green = Color3.fromRGB(104, 211, 171)
    for i = 1, 48 do parts[i] = guidePart("Flight", Vector3.new(0.055, 0.055, 1), green) end
    local hidden = true
    local drawnPhase
    local function validVector(value)
        return typeof(value) == "Vector3" and finite(value.X) and finite(value.Y) and finite(value.Z)
    end
    local function currentPid()
        local state = ownState()
        return if state then state.pid else possessionId()
    end
    local function hide(reason)
        V.visible, V.hideReason = false, reason or "Hidden"
        if not hidden then
            for _, part in ipairs(parts) do part.Transparency = 1 end
            targetMarker.Transparency = 1
        end
        hidden = true
        drawnPhase = nil
        table.clear(drawn); table.clear(velocities); table.clear(shown)
    end
    V.hide = hide
    function V.smooth(position, velocity, target, dt)
        local time, frequency = math.clamp(dt, 0, 0.1), 28
        local decay = math.exp(-frequency * time)
        local delta = position - target
        local term = velocity + delta * frequency
        return target + (delta + term * time) * decay, (velocity - term * (frequency * time)) * decay
    end
    function V.goalCrossing(previous, current, bounds, lines, radius)
        if not lines then return nil end
        local earliest, point
        for _, goal in ipairs(bounds and bounds.goals or {}) do
            local side = goal.side
            if side ~= -1 and side ~= 1 then continue end
            local line = lines[if side == -1 then 1 else 2]
            if not finite(line) then continue end
            local a, b = (previous.X - line) * side, (current.X - line) * side
            if a < radius and b >= radius then
                local fraction = (radius - a) / (b - a)
                local crossing = previous:Lerp(current, fraction)
                if crossing.Z >= goal.lo.Z + radius and crossing.Z <= goal.hi.Z - radius
                    and crossing.Y >= goal.lo.Y + radius - 0.12 and crossing.Y <= goal.hi.Y - radius
                    and (not earliest or fraction < earliest) then earliest, point = fraction, crossing end
            end
        end
        return earliest, point
    end
    function V.trace(from, velocity, spin, seconds, work)
        local world, params = World.get(), World.params()
        local ground = world.groundY
        local state = Sim.fromEvent(World.FLIGHT, {t = 0, kind = "kick", n = 0, pos = from, vel = velocity, spin = spin}, ground)
        local sandbox = {groundY = ground, frames = {}, bodies = {}}
        local rows = {{t = 0, p = state.pos, v = state.vel}}
        local bounds = Bounds.get()
        local lines = Contacts.goalLines()
        local pro = workspace:GetAttribute("ProServer") == true
        local stop
        for i = 1, math.ceil(math.clamp(seconds, 0.05, 6) / Sim.STEP) do
            local previous = state
            local hitTime, hitPosition = frameContact(world.frames, previous.pos, previous.vel,
                if previous.rolling then 0 else params.gravity, Sim.STEP, params.radius)
            state = Sim.step(World.FLIGHT, state, Sim.STEP, params, sandbox, false, 0, nil)
            if not validVector(state.pos) then return nil end
            local fraction, crossing = V.goalCrossing(previous.pos, state.pos, bounds, lines, params.radius)
            local crossingTime = fraction and (state.t - previous.t) * fraction
            if hitTime and (not crossingTime or hitTime <= crossingTime) then
                rows[#rows + 1] = {t = previous.t + hitTime, p = hitPosition, v = previous.vel}
                stop = "Contact"
                break
            end
            if fraction then
                rows[#rows + 1] = {t = previous.t + (state.t - previous.t) * fraction, p = crossing, v = previous.vel:Lerp(state.vel, fraction)}
                stop = "Goal"
                break
            end
            rows[#rows + 1] = {t = state.t, p = state.pos, v = state.vel}
            if bounds and (pro or bounds.lines) then
                local edge, radius = bounds.edge, params.radius
                local outsideZ = state.pos.Z < edge.lo.Z - radius or state.pos.Z > edge.hi.Z + radius
                local outsideX = state.pos.X < edge.lo.X - radius or state.pos.X > edge.hi.X + radius
                local opening = false
                for _, goal in ipairs(bounds.goals or {}) do
                    if state.pos.Z > goal.lo.Z + radius and state.pos.Z < goal.hi.Z - radius and state.pos.Y < goal.hi.Y - radius then opening = true; break end
                end
                if outsideZ or (outsideX and not opening) then stop = "Out"; break end
            end
            if Sim.resting(state, World.FLIGHT) then break end
            if work and i % 12 == 0 then work() end
        end
        if #rows < 2 or rows[#rows].t < 0.005 then return nil end
        return {rows = rows, horizon = rows[#rows].t, ground = ground, stop = stop, endpoint = rows[#rows].p}
    end
    function V.fromPlan(plan, work)
        local simulation = plan and plan.simulation
        if not simulation or simulation.n < 2 then return nil end
        local world, params = World.get(), World.params()
        local step, ground = Flight.STEP, simulation.groundY or world.groundY
        local horizon = math.min((simulation.n - 1) * step, 6)
        local goalRoute = plan.passage and plan.passage.valid and not plan.fallback
        if not goalRoute and simulation.landT then horizon = math.min(horizon, simulation.landT + 0.35) end
        local bounds, lines = Bounds.get(), Contacts.goalLines()
        local pro = workspace:GetAttribute("ProServer") == true
        local rows = {{t = 0, p = simulation.pos[1], v = simulation.vel[1]}}
        local stop
        for index = 2, simulation.n do
            local previous = rows[#rows]
            local time = math.min((index - 1) * step, horizon)
            if time <= previous.t then break end
            local alpha = (time - (index - 2) * step) / step
            local point = simulation.pos[index - 1]:Lerp(simulation.pos[index], alpha)
            local velocity = simulation.vel[index - 1]:Lerp(simulation.vel[index], alpha)
            local rolling = simulation.rollAt and previous.t >= simulation.rollAt
            local hitTime, hitPosition = frameContact(world.frames, previous.p, previous.v,
                if rolling then 0 else params.gravity, time - previous.t, params.radius)
            local fraction, crossing = V.goalCrossing(previous.p, point, bounds, lines, params.radius)
            local crossingTime = fraction and (time - previous.t) * fraction
            if hitTime and (not crossingTime or hitTime <= crossingTime) then
                rows[#rows + 1] = {t = previous.t + hitTime, p = hitPosition, v = previous.v}
                stop = "Contact"
                break
            end
            if fraction then
                rows[#rows + 1] = {t = previous.t + crossingTime, p = crossing, v = previous.v:Lerp(velocity, fraction)}
                stop = "Goal"
                break
            end
            rows[#rows + 1] = {t = time, p = point, v = velocity}
            if bounds and (pro or bounds.lines) then
                local edge, radius = bounds.edge, params.radius
                local outsideZ = point.Z < edge.lo.Z - radius or point.Z > edge.hi.Z + radius
                local outsideX = point.X < edge.lo.X - radius or point.X > edge.hi.X + radius
                local opening = false
                for _, goal in ipairs(bounds.goals or {}) do
                    if point.Z > goal.lo.Z + radius and point.Z < goal.hi.Z - radius and point.Y < goal.hi.Y - radius then opening = true; break end
                end
                if outsideZ or (outsideX and not opening) then stop = "Out"; break end
            end
            if time >= horizon or (simulation.restAt and time >= simulation.restAt) then break end
            if work and index % 24 == 0 then work() end
        end
        if #rows < 2 or rows[#rows].t < 0.005 then return nil end
        return {rows = rows, horizon = rows[#rows].t, ground = ground, stop = stop,
            endpoint = rows[#rows].p, goalReachable = stop == "Goal"}
    end
    function V.setWindup(plan, motion)
        if not cfg.trajectory then return end
        local trace = V.fromPlan(plan)
        if trace then V.windup = {trace = trace, from = plan.sample.from, velocity = plan.velocity,
            spin = plan.spin, id = motion.id, at = now()} end
    end

    function V.sample(trace, time)
        local rows = trace.rows
        if time <= 0 then return rows[1].p end
        if time >= rows[#rows].t then return rows[#rows].p end
        local lo, hi = 1, #rows
        while hi - lo > 1 do local mid = math.floor((lo + hi) * 0.5); if rows[mid].t <= time then lo = mid else hi = mid end end
        local a, b = rows[lo], rows[hi]
        local dt = b.t - a.t
        local u = math.clamp((time - a.t) / math.max(dt, 1e-7), 0, 1)
        local u2, u3 = u * u, u * u * u
        local point = a.p * (2 * u3 - 3 * u2 + 1) + a.v * (dt * (u3 - 2 * u2 + u))
            + b.p * (-2 * u3 + 3 * u2) + b.v * (dt * (u3 - u2))
        return Vector3.new(point.X, math.max(point.Y, trace.ground), point.Z)
    end
    local nativeMissAt
    for _, value in pairs(debug.getupvalues(Flight.solve)) do
        if type(value) == "function" and debug.info(value, "n") == "missAt" then nativeMissAt = value; break end
    end
    assert(nativeMissAt, "Preview physics unavailable")
    local warmSolutions, warmCount = {}, 0
    local function visualFlight(cancelled, synchronous, telemetry)
        local metrics = telemetry or V
        local NativeFlight = Flight
        local Flight = table.clone(NativeFlight)
        local rollStep, airStep, bounceOff = NativeFlight.rollStep, NativeFlight.airStep, NativeFlight.bounce
        local missAt = nativeMissAt
        local slice, work = os.clock(), 0
        local function budget()
            if cancelled and cancelled() then error("Preview superseded", 0) end
            if synchronous then return end
            local at = os.clock()
            local cost = at - slice
            if cost >= 0.003 then
                work += cost
                metrics.planWorkMs = work * 1000
                metrics.maxWorkSliceMs = math.max(metrics.maxWorkSliceMs or 0, cost * 1000)
                Run.Heartbeat:Wait()
                slice = os.clock()
                if cancelled and cancelled() then error("Preview superseded", 0) end
            end
        end
        function Flight.simulate(a1, a2, a3, a4, a5, a6, a7, a8)
            local v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13
            local v14 = math.min(a7 or 12, 12)
            local v15 = {a1}
            local v16 = {a2}
            local v17 = {a3}
            local v18 = a1
            local v19 = a2
            local v20 = a3
            local v21 = nil
            local v22 = nil
            local v23 = nil
            local v24 = 0
            local v25 = 0
            local v26 = false

            if v18.Y <= a6 + 0.05 then
                v26 = v19.Y <= 2
            end

            if v26 then
                v22 = 0
                v18 = Vector3.new(v18.X, a6, v18.Z)
                v1, v2 = Flight.toGround(v19, v20)
                v19 = v1
                v20 = v2
            end

            v1 = 1
            local v27, v28, v29, v30 = a5, a6, a8, a4

            while v25 < v14 - 1e-09 do
                if v1 % 8 == 1 then budget() end
                if not v26 then
                    v8 = Vector3.new(0, -v27.gravity, 0)
                    v10 = v19 + (v8 + Flight.airAccel(v19, v20, v27)) * 0.004166666666666667
                    v11 = v8 + Flight.airAccel(v10, v20 * 0.9993751952718163, v27)
                    v2 = v18 + v10 * 0.008333333333333333
                    v3 = v19 + v11 * 0.008333333333333333
                    v4 = v20 * 0.9987507809245809

                    if v2.Y < v28 and v3.Y < 0 then
                        v5 = math.clamp((v18.Y - v28) / math.max(v18.Y - v2.Y, 1e-06), 0, 1)
                        v6, v7, v8 = airStep(v18, v19, v20, v5 * 0.008333333333333333, v27)
                        v21 = v21 or v25 + v5 * 0.008333333333333333
                        v24 = v24 + 1
                        v9, v10 = bounceOff(v7, v8, v27)
                        v6 = Vector3.new(v6.X, v28, v6.Z)

                        if v9.Y < 2 or v24 > 40 then
                            v26 = true
                            v22 = v25 + v5 * 0.008333333333333333
                            v11, v12 = Flight.toGround(v9, v10)
                            v9 = v11
                            v10 = v12
                        end

                        v8 = (1 - v5) * 0.008333333333333333

                        if not v26 then
                            v11, v12, v13 = airStep(v6, v9, v10, v8, v27)
                        else
                            v11, v12, v13 = rollStep(v6, v9, v10, v8, v27)
                        end

                        v2 = v11
                        v3 = v12
                        v4 = v13
                    end

                    v18 = v2
                    v19 = v3
                    v20 = v4
                elseif not Flight.atRest(v19, v20) then
                    v2, v3, v4 = rollStep(v18, v19, v20, 0.008333333333333333, v27)
                    v18 = v2
                    v19 = v3
                    v20 = v4
                else
                    v23 = v23 or v25
                    v19 = Vector3.new(0, 0, 0)
                    v20 = Vector3.new(0, 0, 0)
                end

                v25 = v25 + 0.008333333333333333
                v1 = v1 + 1
                v15[v1] = v18
                v16[v1] = v19
                v17[v1] = v20

                if v23 then
                    break
                end

                if v29 then
                    v3 = v18 - v29.from

                    if v29.dist <= ((Vector3.new(v3.X, 0, v3.Z)):Dot(v29.dir)) then
                        break
                    end
                end
            end

            return {
                t0 = v30,
                n = v1,
                pos = v15,
                vel = v16,
                spin = v17,
                landT = v21,
                rollAt = v22,
                restAt = v23,
                groundY = v28,
            }
        end
        return makeMemoFlight(Flight, budget), budget
    end
    V.physics = visualFlight
    local function calculateVisual(sample, options, cancelled, synchronous)
        local Flight, budget = visualFlight(cancelled, synchronous)
        if not synchronous then V.planWorkMs = 0 end
        local _, refitShot, quickCalculate = makeShotPlanner(Flight, budget)
        local result, message = quickCalculate(sample, options)
        if result then
            result.refit = function(fresh)
                return refitShot(fresh, result)
            end
        end
        return result, message
    end
    V.calculate = calculateVisual
    local function workerBudget(cancelled)
        local slice = os.clock()
        return function()
            if cancelled() then error("Preview superseded", 0) end
            if os.clock() - slice > 0.0015 then task.wait(); slice = os.clock() end
        end
    end
    function V.request()
        if not life.alive() or not cfg.trajectory or S.busy or V.planning or os.clock() < V.nextAt then return end
        local sample = ballSample()
        if not sample then return end
        local generation, key = V.generation, choiceKey(cfg)
        local cached = V.preview
        if cached and cached.key == key and cached.pid == sample.pid and cached.ball == sample.ball
            and (sample.from - cached.from).Magnitude < 0.15 and now() - cached.at < 0.25 then return end
        local character = player.Character
        local options = table.clone(cfg)
        V.planning = true
        V.nextAt = os.clock() + 0.1
        local function cancelled()
            return not life.alive() or not cfg.trajectory or V.generation ~= generation or Ball.getBall() ~= sample.ball
                or player.Character ~= character or currentPid() ~= sample.pid or choiceKey(cfg) ~= key or S.busy
        end
        task.defer(function()
            local began = os.clock()
            local ok, result = pcall(function()
                local plan = calculateVisual(sample, options, cancelled, false)
                if not plan then return nil end
                local fresh = ballSample()
                if not fresh or fresh.ball ~= sample.ball or fresh.pid ~= sample.pid then return nil end
                if (fresh.from - sample.from).Magnitude > 0.1 then
                    if cancelled() then error("Preview superseded", 0) end
                    local adjusted = plan.refit(fresh)
                    if not adjusted then return nil end
                    plan, sample = adjusted, fresh
                end
                local trace = V.fromPlan(plan, workerBudget(cancelled))
                if not trace then return nil end
                return {trace = trace, plan = plan, from = sample.from, at = now(), key = key, pid = sample.pid, ball = sample.ball, character = character}
            end)
            V.planning = false
            if not life.alive() then return end
            if ok and result and not cancelled() then
                V.preview = result
                V.forecastCount += 1
                V.error = nil
            elseif not cancelled() then
                V.preview = nil
                if not ok and not tostring(result):find("Preview superseded", 1, true) then
                    V.error = tostring(result)
                    S.guideError = V.error
                end
            end
            S.previewCostMs = (os.clock() - began) * 1000
            V.nextAt = if cancelled() then 0 else os.clock() + math.clamp((V.planWorkMs or 0) * 0.001, 0.06, 0.18)
        end)
    end
    local function vectorText(text)
        if type(text) ~= "string" then return nil end
        local x, y, z = text:match("^%s*([^,]+),%s*([^,]+),%s*([^,]+)%s*$")
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if finite(x) and finite(y) and finite(z) then return Vector3.new(x, y, z) end
        return nil
    end
    local lastReleasedKey
    local function clearReleased()
        if V.released or lastReleasedKey then V.releaseGeneration = (V.releaseGeneration or 0) + 1 end
        V.released, lastReleasedKey = nil, nil
    end

    local function releaseForecast(ball, pid, state)
        local shot = S.lastShot
        if not shot or S.lastShotBall ~= ball or now() - shot.at > 12 or not finite(shot.pid) or not finite(shot.expectedTime)
            or (pid ~= shot.pid and pid ~= shot.pid + 1) then
            clearReleased()
            return false
        end
        if state or not Ball.freeSim() then
            clearReleased()
            return now() - shot.at < 0.35
        end
        local raw = ball:GetAttribute("KickFlight")
        local event
        if type(raw) == "string" then
            local ok, decoded = pcall(Flight.decode, raw)
            if ok and type(decoded) == "table" then event = decoded end
        end
        local server = event and event.pid == shot.pid + 1 and event.by == shot.characterId and event.family == shot.family
            and finite(event.t) and math.abs(event.t - shot.expectedTime) < 1
        local key = if server then raw else tostring(shot)
        if key == lastReleasedKey then return true end
        local from = if server then event.pos else vectorText(shot.from)
        local velocity = if server then event.vel else vectorText(shot.velocity)
        local spin = if server then event.spin else vectorText(shot.spin)
        if not validVector(from) or not validVector(velocity) or not validVector(spin) then return true end
        lastReleasedKey = key
        local plan = S.lastShotPlan
        if plan and plan.sample.ball == ball and plan.sample.pid == shot.pid then
            local trace = V.fromPlan(plan)
            if trace then
                V.released = {trace = trace, from = plan.sample.from, time = shot.expectedTime,
                    wall = shot.at, pid = shot.pid, server = false, key = key}
            end
        end
        V.releaseGeneration = (V.releaseGeneration or 0) + 1
        local generation = V.releaseGeneration
        task.defer(function()
            local function cancelled()
                return not life.alive() or not cfg.trajectory or generation ~= V.releaseGeneration
                    or Ball.getBall() ~= ball or S.lastShot ~= shot
            end
            local ok, trace = pcall(V.trace, from, velocity, spin, 6, workerBudget(cancelled))
            if ok and trace and not cancelled() then
                V.released = {trace = trace, from = from, time = if server then event.t else shot.expectedTime, wall = shot.at, pid = shot.pid,
                    server = server == true, key = key}
            end
        end)
        return true
    end
    life.connect(Net:RemoteEvent("KickPlanRelay").OnClientEvent, function(sender, packet)
        local motion = S.lastKickMotion
        if sender ~= player or type(packet) ~= "table" or not motion or packet.id ~= motion.id
            or not S.busy or kickMotion ~= motion or motion.released then return end
        if not cfg.trajectory or not validVector(packet.ball) or not validVector(packet.vel) or not validVector(packet.spin) then return end
        local current = V.windup
        if current and current.id == motion.id and current.velocity and current.spin
            and (current.from - packet.ball).Magnitude < 0.05 and (current.velocity - packet.vel).Magnitude < 0.05
            and (current.spin - packet.spin).Magnitude < 0.05 then return end
        local generation, ball = V.generation, Ball.getBall()
        local function cancelled()
            return not life.alive() or not cfg.trajectory or V.generation ~= generation or Ball.getBall() ~= ball
                or not S.busy or kickMotion ~= motion or motion.released
        end
        task.defer(function()
            local ok, trace = pcall(V.trace, packet.ball, packet.vel, packet.spin, 6, workerBudget(cancelled))
            if ok and trace and not cancelled() then
                V.windup = {trace = trace, from = packet.ball, id = motion.id, at = now()}
            end
        end)
    end)

    local activeBall, activeCharacter, activeKey
    local function resetForecasts()
        V.generation += 1
        V.preview, V.windup, V.nextAt = nil, nil, 0
        clearReleased()
        hide()
    end

    local renderName = "PoopSoccerVisualPath"
    Run:BindToRenderStep(renderName, Enum.RenderPriority.Camera.Value + 2, function(dt)
        if not life.alive() then return end
        local began = os.clock()
        local ball, position = Ball.getBall(), Ball.getPosition()
        ballMarker.Transparency = if cfg.marker and position and not (FirstPerson.active and (position - workspace.CurrentCamera.CFrame.Position).Magnitude < 8) then 0.2 else 1
        if position then ballMarker.CFrame = CFrame.new(position + Vector3.new(0, 2.7, 0)) * CFrame.Angles(0, 0, math.pi / 2) end
        if not cfg.trajectory or not ball or not validVector(position) then
            if activeBall then
                resetForecasts()
                activeBall, activeCharacter, activeKey = nil, nil, nil
            else
                hide()
            end
            return
        end
        local character, key = player.Character, choiceKey(cfg)
        if ball ~= activeBall or character ~= activeCharacter then
            resetForecasts()
            activeBall, activeCharacter, activeKey = ball, character, key
        elseif key ~= activeKey then
            V.generation += 1
            V.preview, V.nextAt = nil, 0
            activeKey = key
            hide()
        end

        local state = ownState()
        local pid = if state then state.pid else Ball.pendingPid() or possessionId()
        local forecast, elapsed, phase
        local motion = kickMotion
        if S.busy then
            if motion and not motion.released then clearReleased() end
            if motion and V.windup and V.windup.id == motion.id and now() - V.windup.at < 1 then
                forecast, elapsed, phase = V.windup, 0, "windup"
            else
                local preview = V.preview
                if preview and preview.ball == ball and preview.character == character and preview.key == key
                    and preview.pid == pid and now() - preview.at < 1 then
                    forecast, elapsed, phase = preview, 0, "aim"
                end
            end
        elseif releaseForecast(ball, pid, state) then
            V.preview, V.windup = nil, nil
            local flight = V.released
            if flight then
                local clock = Ball.drawnTime()
                if not finite(clock) or clock < flight.time - 0.05 then clock = now() end
                elapsed = math.max(clock - flight.time, 0)
                if elapsed < flight.trace.horizon then forecast, phase = flight, "released" else V.released = nil end
            end
        elseif not S.busy then
            V.windup = nil
            V.request()
            local preview = V.preview
            local lifetime = math.clamp(0.5 + (S.previewCostMs or 0) * 0.002, 1.1, 3)
            if preview and preview.ball == ball and preview.character == character and preview.key == key
                and preview.pid == currentPid() and now() - preview.at <= lifetime then
                forecast, elapsed, phase = preview, 0, "aim"
            end
        end
        if not forecast then hide("No current forecast"); return end
        if drawnPhase ~= phase then
            table.clear(drawn)
            table.clear(velocities)
            drawnPhase = phase
        end
        local released = phase == "released"
        local trace = forecast.trace
        local anchor = V.sample(trace, elapsed)
        local offset = position - anchor
        if offset.Magnitude > (if released then 8 else 20) then hide("Forecast origin changed"); return end
        local remaining = trace.horizon - elapsed
        if remaining < 0.02 then hide(); return end
        local previous = position
        hidden = false
        V.visible, V.hideReason, V.phase = true, nil, phase
        local camera = workspace.CurrentCamera
        local pixelScale = math.tan(math.rad(camera.FieldOfView * 0.5)) * 3 / math.max(camera.ViewportSize.Y, 1)
        for i, part in ipairs(parts) do
            local progress = i / #parts
            local point = V.sample(trace, elapsed + remaining * progress) + offset * ((1 - progress) ^ 2)
            if drawn[i] and not released then point, velocities[i] = V.smooth(drawn[i], velocities[i] or Vector3.zero, point, dt)
            else velocities[i] = Vector3.zero end
            point = Vector3.new(point.X, math.max(point.Y, trace.ground), point.Z)
            drawn[i] = point
            local length = (point - previous).Magnitude
            if length > 0.004 then
                if not shown[i] then part.Transparency = 0.35; shown[i] = true end
                local width = math.clamp(((previous + point) * 0.5 - camera.CFrame.Position).Magnitude * pixelScale, 0.06, 0.22)
                part.Size = Vector3.new(width, width, length)
                part.CFrame = CFrame.lookAt((previous + point) * 0.5, point)
            elseif shown[i] then part.Transparency = 1; shown[i] = false end
            previous = point
        end
        targetMarker.Position = previous
        targetMarker.Transparency = if trace.stop == "Goal" then 0.15 else 1
        V.drawFrames += 1
        V.drawMs = (os.clock() - began) * 1000
        V.maxDrawMs = math.max(V.maxDrawMs or 0, V.drawMs)
    end)
    life.onCleanup(function() V.generation += 1; Run:UnbindFromRenderStep(renderName); hide() end)
    return V
end)()
S.previewVisual = Visual
local function hideTrajectory() Visual.hide() end
local function updateGuides() Visual.request() end

local Performance = (function()
    local Lighting = game:GetService("Lighting")
    local P: any = {changed = 0, fps = 0, frameMs = 0, enabled = false}
    local snapshots = {}
    local originalCap = getfpscap()
    local appliedCap
    local generation = 0
    local function change(object, property, value)
        local ok, previousValue = pcall(function() return object[property] end)
        if not ok or previousValue == value then return end
        local entry = snapshots[object]
        if not entry then entry = {}; snapshots[object] = entry end
        if not entry[property] then entry[property] = {original = previousValue, applied = value} end
        local success, err = pcall(function() object[property] = value end)
        if success then entry[property].applied = value; P.changed = P.changed + 1 else P.error = tostring(err) end
    end
    local function restore()
        for object, properties in pairs(snapshots) do
            for property, values in pairs(properties) do
                pcall(function()
                    if object[property] == values.applied then object[property] = values.original end
                end)
            end
        end
        snapshots = {}
        P.changed = 0
        if appliedCap and getfpscap() == appliedCap and originalCap > 0 then setfpscap(originalCap) end
        appliedCap = nil
    end
    local function process(object)
        if not cfg.performance then return end
        local lobby = workspace:FindFirstChild("Lobby")
        if lobby and object:IsDescendantOf(lobby) then
            
            if object:IsA("Beam") or object:IsA("ParticleEmitter") or object:IsA("Trail") then
                change(object, "Enabled", false)
            end
        end
        if cfg.reducePostEffects and (object:IsA("BloomEffect") or object:IsA("SunRaysEffect")
            or object:IsA("DepthOfFieldEffect") or object:IsA("BlurEffect")) then
            change(object, "Enabled", false)
        end
    end
    function P.apply()
        generation = generation + 1
        local currentGeneration = generation
        restore()
        P.enabled = cfg.performance
        if not cfg.performance then return end
        if not cfg.keepShadows then change(Lighting, "GlobalShadows", false) end
        appliedCap = math.clamp(cfg.fpsCap, 60, 360)
        setfpscap(appliedCap)
        local work = Lighting:GetDescendants()
        local camera = workspace.CurrentCamera
        if camera then for _, object in ipairs(camera:GetDescendants()) do table.insert(work, object) end end
        local lobby = workspace:FindFirstChild("Lobby")
        if lobby then for _, object in ipairs(lobby:GetDescendants()) do table.insert(work, object) end end
        task.spawn(function()
            for index, object in ipairs(work) do
                if not life.alive() or generation ~= currentGeneration then return end
                process(object)
                if index % 150 == 0 then task.wait() end
            end
            P.ready = true
        end)
    end
    life.connect(workspace.DescendantAdded, function(object)
        if cfg.performance and (object:IsA("PostEffect") or object:IsA("Beam")
            or object:IsA("ParticleEmitter") or object:IsA("Trail")) then process(object) end
    end)
    life.connect(Lighting.DescendantAdded, process)
    local elapsed, frames, worst = 0, 0, 0
    life.connect(Run.Heartbeat, function(dt)
        elapsed = elapsed + dt
        frames = frames + 1
        worst = math.max(worst, dt)
        if elapsed >= 1 then
            P.fps, P.frameMs, P.worstMs = frames / elapsed, elapsed / frames * 1000, worst * 1000
            elapsed, frames, worst = 0, 0, 0
        end
    end)
    life.onCleanup(function()
        generation = generation + 1
        restore()
        P.enabled = false
    end)
    P.apply()
    return P
end)()
S.performance = Performance

local AntiAFK = (function()
    local Rules = module(gameModules, "Afk")
    local afkRemote = Net:RemoteEvent(Rules.REMOTE)
    local joinRemote = Net:RemoteEvent("LobbyChooseTeam")
    local A: any = {pulses = 0, warnings = 0, lobbyEvents = 0, rejoinAttempts = 0,
        lastPulse = -math.huge, lastJoin = -math.huge, status = "Starting keepalive"}
    local existing = previous and previous.antiAFK
    A.lastTeam = player.Character and player.Character:GetAttribute("Team") or existing and existing.lastTeam
    A.lastRole = player.Character and player.Character:GetAttribute("Role") or existing and existing.lastRole
    A.recoveryUntil = existing and existing.recoveryUntil
    function A.rejoinAllowed(options, lastRole, recoveryUntil, at)
        return options.antiAFK == true and options.autoGK == true and options.rejoinGK == true
            and lastRole == "Goalkeeper" and type(recoveryUntil) == "number" and at <= recoveryUntil
    end
    local function pulse()
        if not cfg.antiAFK or not life.alive() then return end
        local ok, err = pcall(function() afkRemote:FireServer("active") end)
        if ok then
            A.lastPulse = os.clock()
            A.pulses = A.pulses + 1
            A.status = "Keepalive active"
        else
            A.error = tostring(err)
        end
    end
    A.pulse = pulse
    life.connect(afkRemote.OnClientEvent, function(event)
        if event == "warn" then
            A.warnings = A.warnings + 1
            pulse()
        elseif event == "sent" then
            A.lobbyEvents = A.lobbyEvents + 1
            A.recoveryUntil = if cfg.antiAFK and cfg.autoGK and cfg.rejoinGK and A.lastRole == "Goalkeeper" then now() + 60 else nil
            A.status = "Returned to lobby"
        end
    end)
    life.connect(player.Idled, function()
        if not cfg.antiAFK then return end
        pulse()
        local ok, err = pcall(function()
            local virtualUser = game:GetService("VirtualUser")
            virtualUser:CaptureController()
            virtualUser:ClickButton2(Vector2.new(0, 0))
        end)
        if not ok then A.idleError = tostring(err) end
    end)
    life.connect(Run.Heartbeat, function()
        if not cfg.antiAFK then A.status = "Keepalive off"; return end
        if not cfg.autoGK then A.recoveryUntil = nil end
        if os.clock() - A.lastPulse >= math.max(8, Rules.ACTIVE_GAP) then pulse() end
        local character = player.Character
        local team = character and character:GetAttribute("Team")
        if team == "Red" or team == "Blue" then
            A.lastTeam = team
            A.lastRole = character:GetAttribute("Role")
            if character:GetAttribute("Role") == "Goalkeeper" then A.keeperVerifiedAt = now() end
            if A.requestedTeam and team == A.requestedTeam and A.lastRole == "Goalkeeper" then
                A.recoveryUntil, A.requestedTeam = nil, nil
            end
            return
        end
        if not A.rejoinAllowed(cfg, A.lastRole, A.recoveryUntil, now()) or not character or player:GetAttribute("InTutorial") == true
            or os.clock() - A.lastJoin < 5 then return end
        local available = {Blue = true, Red = true}
        for _, other in ipairs(Players:GetPlayers()) do
            local model = other.Character
            if other ~= player and model and model:GetAttribute("Role") == "Goalkeeper" then
                local occupiedTeam = model:GetAttribute("Team")
                if occupiedTeam then available[occupiedTeam] = false end
            end
        end
        local choice = if A.lastTeam and available[A.lastTeam] then A.lastTeam
            elseif available.Blue then "Blue" elseif available.Red then "Red" else nil
        if choice then
            joinRemote:FireServer(choice, "Keeper")
            A.lastJoin, A.requestedTeam = os.clock(), choice
            A.rejoinAttempts = A.rejoinAttempts + 1
            A.status = "Requesting " .. choice .. " goalkeeper slot"
        else
            A.status = "Waiting for an available goalkeeper slot"
        end
    end)
    pulse()
    return A
end)()
S.antiAFK = AntiAFK

local GK = (function()
    local KeeperRules = module(gameModules, "KeeperRules")
    local Hands = module(gameModules, "KeeperHands")
    local Dives = module(gameModules, "KeeperDives")
    local Sim = module(gameModules, "BallSim")
    local World = module(gameModules.BallSim, "World")
    local Motion = module(gameModules.Dribble, "Motion")
    local M: any = {status = "Waiting for goalkeeper role",
        saves = {}, decisions = {}, history = {}, samples = {}, enabledAt = now()}
    if previous and type(previous.gk) == "table" then
        for _, key in ipairs({"saves", "decisions", "history", "samples"}) do
            if type(previous.gk[key]) == "table" then M[key] = previous.gk[key] end
        end
    end
    local function flat(v) return v * Vector3.new(1, 0, 1) end
    local function unit(v, fallback) return if v.Magnitude > 0.001 then v.Unit else fallback end
    local function validVector(v)
        return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
    end
    local function push(list, value, limit)
        table.insert(list, value)
        if #list > limit then table.remove(list, 1) end
    end
    local function geometry(character)
        if not character then return nil end
        local area = KeeperRules.area(character:GetAttribute("Team"))
        if not area then return nil end
        local lines = Contacts.goalLines()
        for _, frame in ipairs(Tags:GetTagged("SoccerGoalFrame")) do
            if frame:IsA("BasePart") and frame:IsDescendantOf(workspace)
                and (frame.Position.X - area.centre.X) * area.side > 0 then
                local scale = frame.Size.Y / 9.142857142857142
                local floor = frame.Position.Y - frame.Size.Y / 2
                return {side = area.side, out = Vector3.new(-area.side, 0, 0),
                    x = if lines then lines[if area.side > 0 then 2 else 1] else area.centre.X + area.line * area.side,
                    z = frame.Position.Z, half = 13.071428571428571 * scale,
                    floor = floor, top = floor + 8.714285714285714 * scale, area = area}
            end
        end
        return nil
    end
    M.geometry = geometry

    local function forecast(state, startAt, duration, goal)
        if not state or not validVector(state.pos) or not validVector(state.vel)
            or not validVector(state.spin) or not finite(state.t) then return nil end
        local world = World.get()
        local params = World.params()
        local predictionWorld = {groundY = world.groundY, frames = world.frames, bodies = {}}
        local current = table.clone(state)
        local step = Sim.STEP
        local behind = startAt - state.t
        if behind < -0.15 or behind > 0.55 then return nil end
        for _ = 1, math.ceil(math.max(behind, 0) / step) do
            current = Sim.step(World.FLIGHT, current, math.min(step, startAt - current.t), params, predictionWorld, false, 0, nil)
        end
        local output = {{t = 0, p = current.pos, v = current.vel}}
        local previous = current.pos
        local threat
        for i = 1, math.ceil(duration / step) do
            current = Sim.step(World.FLIGHT, current, step, params, predictionWorld, false, 0, nil)
            local t = i * step
            if goal and not threat then
                local before = (previous.X - goal.x) * goal.side
                local after = (current.pos.X - goal.x) * goal.side
                if before < 0 and after >= 0 then
                    local fraction = -before / math.max(after - before, 1e-8)
                    local crossing = previous:Lerp(current.pos, fraction)
                    if math.abs(crossing.Z - goal.z) <= goal.half + params.radius
                        and crossing.Y >= goal.floor - params.radius and crossing.Y <= goal.top + params.radius then
                        threat = {t = t - step + step * fraction, p = crossing}
                    end
                end
            end
            if i % 2 == 0 then table.insert(output, {t = t, p = current.pos, v = current.vel}) end
            previous = current.pos
            if Sim.resting(current, World.FLIGHT) then break end
        end
        return {rows = output, threat = threat, at = startAt, radius = params.radius}
    end
    M.forecast = forecast
    local function samplePrediction(prediction, time)
        local rows = prediction.rows
        local index = math.clamp(math.floor(time * 60) + 1, 1, #rows)
        local a, b = rows[index], rows[math.min(index + 1, #rows)]
        local alpha = if b.t > a.t then math.clamp((time - a.t) / (b.t - a.t), 0, 1) else 0
        return a.p:Lerp(b.p, alpha), a.v:Lerp(b.v, alpha)
    end
    M.samplePrediction = samplePrediction

    local templateCharacter, templateSkeleton
    local templates = {}
    local partNames = {"LeftHand", "RightHand", "LeftForearm", "RightForearm", "Chest", "LeftFoot", "RightFoot"}
    local function buildTemplates(character)
        local animator = Mannequin.getAnimator(character)
        local sk = animator and animator.skeleton
        if not sk then return {} end
        if character == templateCharacter and sk == templateSkeleton then return templates end
        templates = {}
        for _, kind in ipairs({"Low", "Mid", "High", "Block", "Smother"}) do
            local track = Dives.track(kind)
            if track then
                for _, mirror in ipairs({false, true}) do
                    local side = if mirror then track.left else track.right
                    local initial = Dives.hips(side, 0)
                    local rows = {}
                    local maxTime = math.min(track.ragAt or track.touch + 0.18, 0.95)
                    for _, time in ipairs({0, 0.06, 0.1, 0.15, 0.2, 0.26, 0.33, 0.42, 0.53, 0.67, 0.82, 0.95}) do
                        if time <= maxTime then
                            local pose = Dives.pose(sk, side, time, CFrame.identity)
                            local solved = sk:solve(pose)
                            local parts = {}
                            for _, name in ipairs(partNames) do
                                local actual = character:FindFirstChild(name)
                                if actual and actual:IsA("BasePart") and solved[name] then
                                    table.insert(parts, {name = name, cf = solved[name] - flat(initial), half = actual.Size / 2})
                                end
                            end
                            table.insert(rows, {t = time, parts = parts})
                        end
                    end
                    table.insert(templates, {kind = kind, mirror = mirror, rows = rows, takeoff = math.max(track.takeoff, 0.15)})
                end
            end
        end
        templateCharacter, templateSkeleton = character, sk
        M.templates = templates
        return templates
    end
    M.buildTemplates = buildTemplates
    local function gapToBox(cf, half, point)
        local localPoint = cf:PointToObjectSpace(point)
        return Vector3.new(math.max(math.abs(localPoint.X) - half.X, 0),
            math.max(math.abs(localPoint.Y) - half.Y, 0), math.max(math.abs(localPoint.Z) - half.Z, 0)).Magnitude
    end
    M.gapToBox = gapToBox
    local function moveWish(position, velocity, target, speed, acceleration, deceleration)
        local delta = flat(target - position)
        if delta.Magnitude < 0.12 and velocity.Magnitude < 0.45 then return Vector3.zero end
        local direction = unit(delta, Vector3.zero)
        local closing = velocity:Dot(direction)
        local brakeSpeed = math.sqrt(math.max(0, 2 * deceleration * math.max(delta.Magnitude - 0.12, 0)))
        local desired = direction * math.min(speed, brakeSpeed)
        local lateral = velocity - direction * closing
        return unit(desired - lateral * math.min(1, acceleration / math.max(speed * 4, 1)), Vector3.zero)
            * math.min(desired.Magnitude / math.max(speed, 1), 1)
    end
    local function movementPath(r, cm, target)
        local ground = cm:FindFirstChild("GroundController")
        local speed = math.max(cm.BaseMoveSpeed, 1)
        local acceleration = speed / math.max(ground and ground.AccelerationTime or 0.15, 0.04)
        local deceleration = speed / math.max(ground and ground.DecelerationTime or 0.12, 0.04)
        local position, velocity = r.Position, flat(r.AssemblyLinearVelocity)
        local rows = {{p = position, v = velocity}}
        for _ = 1, 60 do
            local wish = moveWish(position, velocity, target, speed, acceleration, deceleration)
            velocity = Motion.stepVelocity(velocity, wish * speed, acceleration, deceleration, 1 / 60)
            position = position + velocity / 60
            table.insert(rows, {p = position, v = velocity})
        end
        return rows, moveWish(r.Position, flat(r.AssemblyLinearVelocity), target, speed, acceleration, deceleration)
    end
    local function currentMoveWish(r, cm, target)
        local ground = cm:FindFirstChild("GroundController")
        local speed = math.max(cm.BaseMoveSpeed, 1)
        return moveWish(r.Position, flat(r.AssemblyLinearVelocity), target, speed,
            speed / math.max(ground and ground.AccelerationTime or 0.15, 0.04),
            speed / math.max(ground and ground.DecelerationTime or 0.12, 0.04))
    end

    local function sweepGap(cfA, cfB, half, ballA, ballB, radius)
        local a, b = ballA - cfA.Position, ballB - cfB.Position
        local delta = b - a
        local squared = delta:Dot(delta)
        local centreAlpha = if squared > 1e-8 then math.clamp(-a:Dot(delta) / squared, 0, 1) else 0.5
        if (a + delta * centreAlpha).Magnitude > half.Magnitude + radius then return math.huge, nil end
        local function at(alpha)
            return gapToBox(cfA:Lerp(cfB, alpha), half, ballA:Lerp(ballB, alpha))
        end
        local low, high = 0, 1
        for _ = 1, 4 do
            local third = (high - low) / 3
            local left, right = low + third, high - third
            if at(left) < at(right) then high = right else low = left end
        end
        local alpha = (low + high) * 0.5
        local gap = at(alpha)
        local value = at(0)
        if value < gap then gap, alpha = value, 0 end
        value = at(1)
        if value < gap then gap, alpha = value, 1 end
        value = at(centreAlpha)
        if value < gap then gap, alpha = value, centreAlpha end
        if gap > 0 then
            for _ = 1, 8 do
                local third = (high - low) / 3
                local left, right = low + third, high - third
                local leftGap, rightGap = at(left), at(right)
                if leftGap < gap then gap, alpha = leftGap, left end
                if rightGap < gap then gap, alpha = rightGap, right end
                if leftGap < rightGap then high = right else low = left end
                if gap == 0 then break end
            end
        end
        return gap, alpha
    end
    M.sweepGap = sweepGap

    local function standbyTarget(position, goal, depth, y)
        local plane = goal.x - goal.side * depth
        local left = Vector3.new(goal.x, position.Y, goal.z - goal.half)
        local right = Vector3.new(goal.x, position.Y, goal.z + goal.half)
        local bisector = unit(flat(left - position), -goal.out) + unit(flat(right - position), -goal.out)
        local z = goal.z
        if math.abs(bisector.X) > 0.001 and (position.X - goal.x) * goal.side < -depth then
            z = position.Z + bisector.Z * (plane - position.X) / bisector.X
        end
        return Vector3.new(plane, y, math.clamp(z, goal.z - goal.half + 1, goal.z + goal.half - 1))
    end
    M.standbyTarget = standbyTarget
    local function lineIntercept(prediction, plane, side)
        for i = 2, #prediction.rows do
            local a, b = prediction.rows[i - 1], prediction.rows[i]
            local da, db = (a.p.X - plane) * side, (b.p.X - plane) * side
            if da < 0 and db >= 0 then
                local alpha = -da / math.max(db - da, 1e-8)
                return a.p:Lerp(b.p, alpha), a.t + (b.t - a.t) * alpha
            end
        end
        return nil
    end
    M.lineIntercept = lineIntercept
    local function orientedRows(template, goal, turn)
        template.oriented = template.oriented or {}
        local key = tostring(goal.side) .. ":" .. tostring(turn)
        local cached = template.oriented[key]
        if cached then return cached.rows, cached.orientation, cached.face end
        local face = CFrame.Angles(0, turn, 0) * goal.out
        local orientation = CFrame.lookAt(Vector3.zero, face)
        local rows = {}
        for _, row in ipairs(template.rows) do
            local parts = {}
            local reach = 0
            for _, part in ipairs(row.parts) do
                table.insert(parts, {name = part.name, half = part.half, cf = orientation * part.cf})
                reach = math.max(reach, part.cf.Position.Magnitude + part.half.Magnitude)
            end
            table.insert(rows, {t = row.t, parts = parts, reach = reach})
        end
        template.oriented[key] = {rows = rows, orientation = orientation, face = face}
        return rows, orientation, face
    end
    local function chooseSave(prediction, character, goal, moveTarget, dispatchLead)
        local r = character:FindFirstChild("Root")
        local cm = character:FindFirstChildOfClass("ControllerManager")
        local animator = Mannequin.getAnimator(character)
        if not r or not cm or not animator or not animator.body then return nil end
        local motion = movementPath(r, cm, moveTarget)
        local lead = dispatchLead or 0
        local deadline = (if prediction.threat then prediction.threat.t else math.min(prediction.rows[#prediction.rows].t, 0.8)) - lead
        local best, bestScore
        local pelvis = animator.skeleton.parts[animator.skeleton.pelvisName]
        local rootToPelvis = flat(pelvis.Position - r.Position)
        for _, template in ipairs(buildTemplates(character)) do
            for _, turn in ipairs({-0.4, 0, 0.4}) do
                local rows, orientation, face = orientedRows(template, goal, turn)
                for _, delay in ipairs({0, 0.05, 0.1, 0.17, 0.25, 0.35, 0.48, 0.62, 0.8, 1}) do
                    if delay >= deadline then break end
                    if bestScore and prediction.radius + Hands.MEET_SLACK - 0.4 - delay * 0.09 - 0.055 * 0.025 <= bestScore then break end
                    local moving = motion[math.clamp(math.floor((delay + lead) * 60) + 1, 1, #motion)]
                    local anchor = Vector3.new(moving.p.X, goal.floor, moving.p.Z) + rootToPelvis
                    local carry = moving.v
                    if carry.Magnitude > Dives.Tuning.CarryMax then carry = carry.Unit * Dives.Tuning.CarryMax end
                    local function shiftAt(t)
                        local carryAt = math.min(t, template.takeoff)
                        return anchor + carry * (carryAt - carryAt * carryAt / (2 * template.takeoff))
                    end
                    for i = 2, #rows do
                        local a, b = rows[i - 1], rows[i]
                        local endTime = math.min(b.t, deadline + 0.012 - delay)
                        if endTime <= a.t then break end
                        if bestScore and prediction.radius + Hands.MEET_SLACK - 0.4 - delay * 0.09 - math.max(a.t, 0.055) * 0.025 <= bestScore then break end
                        local duration = endTime - a.t
                        local fraction = duration / (b.t - a.t)
                        local ballA = samplePrediction(prediction, lead + delay + a.t)
                        local ballB = samplePrediction(prediction, lead + delay + endTime)
                        local shiftA, shiftB = shiftAt(a.t), shiftAt(endTime)
                        local relativeA, relativeB = ballA - shiftA, ballB - shiftB
                        local relativeDelta = relativeB - relativeA
                        local relativeSquared = relativeDelta:Dot(relativeDelta)
                        local closest = if relativeSquared > 1e-8 then math.clamp(-relativeA:Dot(relativeDelta) / relativeSquared, 0, 1) else 0
                        if (relativeA + relativeDelta * closest).Magnitude > math.max(a.reach, b.reach) + prediction.radius + Hands.MEET_SLACK then continue end
                        for index, partA in ipairs(a.parts) do
                            local partB = b.parts[index]
                            if partB and partB.name == partA.name then
                                local uncertainty = if partA.name == "Chest" then 0.4 elseif string.find(partA.name, "Hand", 1, true) then 0.9 else 0.65
                                local upperScore = prediction.radius + Hands.MEET_SLACK - uncertainty - delay * 0.09 - math.max(a.t, 0.055) * 0.025
                                if bestScore and upperScore <= bestScore then continue end
                                local maxGap = math.min(prediction.radius + Hands.MEET_SLACK, upperScore - (bestScore or -math.huge))
                                local cfA = partA.cf + shiftA
                                local cfB = partA.cf:Lerp(partB.cf, fraction) + shiftB
                                local gap, alpha = sweepGap(cfA, cfB, partA.half, ballA, ballB, maxGap)
                                if alpha ~= nil then
                                    local elapsed = a.t + duration * alpha
                                    local time = lead + delay + elapsed
                                    local margin = prediction.radius + Hands.MEET_SLACK - gap
                                    local score = margin - uncertainty - delay * 0.09 - elapsed * 0.025
                                    if elapsed >= 0.055 and (not bestScore or score > bestScore) then
                                        best, bestScore = {kind = template.kind, mirror = template.mirror, face = face,
                                            direction = orientation.RightVector * (if template.mirror then -1 else 1),
                                            delay = delay, contact = time, point = ballA:Lerp(ballB, alpha), margin = margin,
                                            confidenceMargin = margin - uncertainty, actionAt = prediction.at + lead + delay,
                                            contactAt = prediction.at + time, rootAtAction = moving.p, score = score,
                                            part = partA.name, deadline = deadline + lead}, score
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
    M.chooseSave = chooseSave

    local function scheduleSave(candidate, prediction, pid, position)
        local pending = M.pendingSave
        local clock = now()
        if pending and pending.pid == pid and pending.actionAt >= clock - 0.035 and pending.contactAt > clock
            and prediction.threat and pending.contactAt <= prediction.at + prediction.threat.t + 0.02 then
            local expected = samplePrediction(prediction, math.max(pending.contactAt - prediction.at, 0))
            local ballStillMatches = (expected - pending.point).Magnitude < 1.2
            local rootStillMatches = pending.actionAt - clock > 0.06 or flat(position - pending.rootAtAction).Magnitude < 1.75
            if ballStillMatches and rootStillMatches then
                local improves = candidate and ((candidate.actionAt < pending.actionAt - 0.025 and candidate.score >= pending.score - 0.1)
                    or (candidate.score > pending.score + 0.3 and candidate.actionAt <= pending.actionAt + 0.015))
                if not improves then return pending end
            end
        end
        if candidate then candidate.pid = pid end
        M.pendingSave = candidate
        return candidate
    end
    M.scheduleSave = scheduleSave

    local diveCharacter, diveBody, diveDispatcher
    local function resolveDive(character)
        local animator = Mannequin.getAnimator(character)
        local body = animator and animator.body
        if not body then return nil end
        if diveCharacter ~= character or diveBody ~= body or not diveDispatcher then
            diveCharacter, diveBody, diveDispatcher = character, body, nil
            local seen, queue = {}, {Mannequin.keeperDiveTo}
            for _ = 1, 32 do
                local fn = table.remove(queue, 1)
                if not fn then break end
                if type(fn) == "function" and not seen[fn] then
                    seen[fn] = true
                    local source = debug.info(fn, "s")
                    local upvalues = debug.getupvalues(fn)
                    local ownsBody = false
                    for _, value in pairs(upvalues) do if value == body then ownsBody = true; break end end
                    if type(source) == "string" and string.find(source, "MannequinClient", 1, true) and ownsBody then
                        diveDispatcher = fn
                        break
                    end
                    for _, upvalue in pairs(upvalues) do
                        if type(upvalue) == "function" and not seen[upvalue] then table.insert(queue, upvalue) end
                    end
                end
            end
        end
        return diveDispatcher
    end
    function M.dispatcherReady() return resolveDive(player.Character) ~= nil end
    local function nativeDive(character, plan)
        if not life.alive() or player.Character ~= character or not KeeperRules.inGoal(character)
            or not Mannequin.keeperReady() then return false, "Goalkeeper controls are not ready" end
        resolveDive(character)
        if not diveDispatcher then return false, "Native dive dispatcher unavailable" end
        return diveDispatcher(plan.kind, plan.direction, plan.face)
    end
    M.nativeDive = nativeDive

    local function restartDecision(restart, team, userId)
        if not restart then return nil end
        if restart.kind ~= "GoalKick" or restart.team ~= team then return "Yield" end
        if type(restart.taker) == "number" and restart.taker > 0 then
            return if restart.taker == userId then "Take" else "Retreat"
        end
        return "Available"
    end
    M.restartDecision = restartDecision
    local function restartPolicy(character, r, goal, position)
        local restart = PlayerMotion.restart()
        local action = restartDecision(restart, character:GetAttribute("Team"), player.UserId)
        if not action then return nil end
        if action == "Yield" then return "Yield" end
        if action == "Take" then return "Yield" end
        local home = standbyTarget(position, goal, 3.5, r.Position.Y)
        if action == "Retreat" or restart.phase ~= "Restart" then return "Retreat", home end
        local spot = if typeof(restart.spot) == "Vector3" then restart.spot else restart.ball
        if typeof(spot) ~= "Vector3" then return "Retreat", home end
        local distance = flat(spot - r.Position).Magnitude
        for _, other in ipairs(Players:GetPlayers()) do
            local model = other.Character
            local otherRoot = model and model:FindFirstChild("Root")
            if other ~= player and otherRoot and model:GetAttribute("Team") == character:GetAttribute("Team")
                and model:GetAttribute("BodyState") == "Animated" then
                local otherDistance = flat(otherRoot.Position - spot).Magnitude
                if otherDistance <= math.max(distance - 1, 5) then return "Retreat", home end
            end
        end
        return "Approach", Vector3.new(spot.X, r.Position.Y, spot.Z)
    end
    local function nearbyActors(character)
        local allies, enemies = {}, {}
        for _, other in ipairs(Players:GetPlayers()) do
            local model = other.Character
            if model and model ~= character then
                local a = PlayerMotion.actor(model, other, now())
                if a and (a.team == "Red" or a.team == "Blue") then
                    table.insert(if a.team == character:GetAttribute("Team") then allies else enemies, a)
                end
            end
        end
        return allies, enemies
    end
    local function gatherDecision(scene)
        if scene.possessor ~= 0 or not scene.free or not scene.grounded then return nil end
        if scene.speed > 28 or scene.distance > 8.5 then return nil end
        
        for _, row in ipairs(scene.prediction.rows) do
            if row.t > 0.42 then break end
            if flat(row.p - scene.position).Magnitude < Hands.GATHER_REACH - 0.3
                and row.p.Y <= scene.goal.floor + scene.prediction.radius + Hands.GATHER_HIGH then return nil end
        end
        for _, row in ipairs(scene.prediction.rows) do
            if row.t < 0.06 then continue end
            if row.t > 0.42 then break end
            local depth = (scene.goal.x - row.p.X) * scene.goal.side
            if depth < 0.8 or depth > 10 or math.abs(row.p.Z - scene.goal.z) > scene.goal.half - 1 then continue end
            if row.v.Magnitude > 28 or row.p.Y > scene.goal.floor + scene.prediction.radius + Hands.GATHER_HIGH - 0.4 then continue end
            if scene.prediction.threat and scene.prediction.threat.t <= row.t + 0.2 then continue end
            local eta = scene.arrival(row.p, row.t)
            if eta > row.t then continue end
            local safe = true
            for _, enemy in ipairs(scene.enemies) do
                if PlayerMotion.reachTime(enemy, row.p, 4, 0.06) <= row.t + 0.18 then safe = false; break end
            end
            if not safe then continue end
            for _, ally in ipairs(scene.allies) do
                if flat(ally.pos - row.p).Magnitude < math.min(scene.distance - 1, 5) then safe = false; break end
            end
            if safe then return {point = row.p, time = row.t} end
        end
        return nil
    end
    M.gatherDecision = gatherDecision
    local function safeGather(prediction, character, r, goal, ball)
        if not prediction or not cfg.gkPosition then return nil end
        local first = prediction.rows[1]
        if ball:GetAttribute("Possessor") ~= 0 or Ball.getSource() ~= "free"
            or first.v.Magnitude > 28 or flat(first.p - r.Position).Magnitude > 8.5 then return nil end
        local cm = character:FindFirstChildOfClass("ControllerManager")
        local sensor = cm and cm.GroundSensor
        if not cm then return nil end
        local allies, enemies = nearbyActors(character)
        local decision = gatherDecision({prediction = prediction, goal = goal,
            possessor = ball:GetAttribute("Possessor"), free = Ball.getSource() == "free",
            grounded = sensor and sensor.SensedPart ~= nil, speed = first.v.Magnitude,
            distance = flat(first.p - r.Position).Magnitude, position = r.Position, allies = allies, enemies = enemies,
            arrival = function(point, time)
                local path = movementPath(r, cm, point)
                local position = path[math.clamp(math.floor(time * 60) + 1, 1, #path)].p
                return if flat(position - point).Magnitude <= Hands.GATHER_REACH - 0.35 then time else math.huge
            end})
        if decision then
            M.lastGather = {at = now(), pid = ball:GetAttribute("PossessionId"), point = decision.point, time = decision.time}
            return Vector3.new(decision.point.X, r.Position.Y, decision.point.Z)
        end
        return nil
    end
    local lastJump = -10
    local function aerialDecision(scene)
        if scene.possessor ~= 0 or not scene.free or not scene.grounded then return nil end
        local best
        for _, row in ipairs(scene.prediction.rows) do
            if row.t < 0.28 then continue end
            if row.t > 1.1 then break end
            local depth = (scene.goal.x - row.p.X) * scene.goal.side
            local horizontal = flat(row.p - scene.position).Magnitude
            if depth < 0.7 or depth > 9 or math.abs(row.p.Z - scene.goal.z) > scene.goal.half then continue end
            if row.p.Y < scene.standingReach + 0.7 or row.p.Y > scene.standingReach + 3.8 then continue end
            if row.v.Y > 12 or horizontal > math.min(7, scene.speed * math.max(row.t - 0.18, 0) + 1.5) then continue end
            if scene.prediction.threat and scene.prediction.threat.t < row.t - 0.02 then continue end
            local score = horizontal + math.abs(row.t - 0.43) * 3
            if not best or score < best.score then
                best = {point = row.p, contactAt = scene.prediction.at + row.t,
                    jumpAt = scene.prediction.at + row.t - 0.43, score = score,
                    target = Vector3.new(row.p.X, scene.position.Y, row.p.Z)}
            end
        end
        return best
    end
    M.aerialDecision = aerialDecision
    local function standingReach(character, r)
        local head = character:FindFirstChild("Head")
        return (if head then head.Position.Y + head.Size.Y / 2 else r.Position.Y + 3) + 1.4
    end
    local function aerialOpportunity(prediction, character, r, goal, ball)
        if not prediction or not cfg.gkPosition or now() - lastJump < 1.1 then return nil end
        local cm = character:FindFirstChildOfClass("ControllerManager")
        local sensor = cm and cm.GroundSensor
        if not cm then return nil end
        local result = aerialDecision({prediction = prediction, goal = goal, possessor = ball:GetAttribute("Possessor"),
            free = Ball.getSource() == "free", grounded = sensor and sensor.SensedPart ~= nil,
            position = r.Position, standingReach = standingReach(character, r), speed = cm.BaseMoveSpeed})
        if result then result.pid = ball:GetAttribute("PossessionId") end
        return result
    end
    local function attemptJump(aerial, character, r, goal, ball)
        if now() - lastJump < 1.1 or aerial.pid ~= ball:GetAttribute("PossessionId")
            or S.busy or not Mannequin.keeperReady() or not KeeperRules.inGoal(character) then return false end
        local remaining = aerial.contactAt - now()
        if remaining < 0.26 or remaining > 0.49 or now() < aerial.jumpAt - 0.015 then return false end
        if flat(aerial.point - r.Position).Magnitude > 2.2 then return false end
        if aerial.point.Y > standingReach(character, r) + 3.8 then return false end
        local depth = (goal.x - aerial.point.X) * goal.side
        if depth < 0.7 or depth > 9 then return false end
        Mannequin.keeperJump()
        lastJump = now()
        M.lastDive = {at = now(), pid = aerial.pid, kind = "Jump", predictedContact = aerial.point,
            contactIn = remaining, characterId = character:GetAttribute("DribbleId")}
        push(M.samples, M.lastDive, 40)
        return true
    end

    local wished = Vector3.zero
    local faceWish
    local lastPlanning, lastDive = 0, -10
    local activeCharacter
    local nativeShape = Mannequin.shapeMove
    life.override(Mannequin, "shapeMove", function(input)
        local shaped = if nativeShape then nativeShape(input) else input
        local character = player.Character
        if not cfg.autoGK or not cfg.gkPosition or not character or character ~= activeCharacter
            or M.yieldMovement or character:GetAttribute("Role") ~= "Goalkeeper" or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return shaped end
        local team = character:GetAttribute("Team")
        if team ~= "Red" and team ~= "Blue" then return shaped end
        local camera = workspace.CurrentCamera
        if not camera then return shaped end
        local forward = unit(flat(camera.CFrame.LookVector), Vector3.new(0, 0, -1))
        local right = unit(flat(camera.CFrame.RightVector), Vector3.xAxis)
        local determinant = right.X * forward.Z - right.Z * forward.X
        if math.abs(determinant) < 0.001 then return shaped end
        local localMove = Vector2.new((wished.X * forward.Z - wished.Z * forward.X) / determinant,
            (right.X * wished.Z - right.Z * wished.X) / determinant)
        return if nativeShape then nativeShape(localMove) else localMove
    end)
    local function observeSave(ball, character)
        local attempt = M.lastDive
        if not attempt or now() - attempt.at > 1.3 then return end
        local position = Ball.getPosition()
        if not position then return end
        local closest = math.huge
        for _, name in ipairs(partNames) do
            local part = character:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                closest = math.min(closest, gapToBox(part.CFrame, part.Size / 2, position))
            end
        end
        attempt.closestGap = math.min(attempt.closestGap or math.huge, closest)
        if closest < ball.Size.X / 2 + Hands.MEET_SLACK then attempt.contactObserved = true end
        local _, _, event = Ball.freeSim()
        if event and event.pid == attempt.pid + 1 and event.by == attempt.characterId then
            attempt.parryConfirmed = true
        end
    end
    local function step()
        wished, faceWish = Vector3.zero, nil
        M.yieldMovement = false
        local character = player.Character
        local r = root()
        if not character or not r then M.status = "Waiting to spawn"; return end
        local team = character:GetAttribute("Team")
        local ball = Ball.getBall()
        if not ball or (team ~= "Red" and team ~= "Blue") then M.status = "Join a team to begin"; return end
        activeCharacter = character
        local goal = geometry(character)
        if not goal then return end
        observeSave(ball, character)
        local pid = ball:GetAttribute("PossessionId")
        local ownId = character:GetAttribute("DribbleId")
        local mine = ownId and ownId ~= 0 and ball:GetAttribute("Possessor") == ownId
        if mine then
            local save = M.lastThreat
            if save and not save.saveConfirmed and now() - save.at < 4 and pid == save.pid + 1
                and save.characterId == ownId then
                save.saveConfirmed = true
                save.savedAt = now()
                push(M.saves, save, 30)
            end
            M.status = "Ball secured"
            return
        end
        if not cfg.autoGK then
            M.plan, M.pendingSave, M.target, M.gatherTarget, M.aerial = nil, nil, nil, nil, nil
            M.status = "Automatic goalkeeper off"
            return
        end
        if character:GetAttribute("Role") ~= "Goalkeeper" then M.status = "Select goalkeeper to defend automatically"; return end
        local bodyState = character:GetAttribute("BodyState")
        local animator = Mannequin.getAnimator(character)
        if not animator or not animator.body or bodyState ~= "Animated" or animator.body.active then
            M.status = "Finishing save / recovering"
            return
        end
        local position = Ball.getPosition()
        if not position then return end
        local restartAction, restartTarget = restartPolicy(character, r, goal, position)
        if restartAction then
            M.pendingSave, M.plan = nil, nil
            if restartAction == "Yield" then M.yieldMovement = true
            elseif restartTarget then
                local cm = character:FindFirstChildOfClass("ControllerManager")
                if cm and cfg.gkPosition then wished = currentMoveWish(r, cm, restartTarget) end
            end
            return
        end
        local plane = goal.x - goal.side * 3.5
        local target = standbyTarget(position, goal, 3.5, r.Position.Y)
        local state, _, event = Ball.freeSim()
        if now() - lastPlanning >= math.max(1 / 30, (M.costMs or 0) / 1000 * 2) then
            local began = os.clock()
            lastPlanning = now()
            local prediction = state and forecast(state, now(), 2.2, goal)
            M.prediction = prediction
            M.plan = nil
            local gather = safeGather(prediction, character, r, goal, ball)
            local aerial = aerialOpportunity(prediction, character, r, goal, ball)
            M.gatherTarget, M.aerial = gather, aerial
            if gather then target = gather end
            if prediction and prediction.threat and not gather then
                local intercept = lineIntercept(prediction, plane, goal.side) or prediction.threat.p
                if not gather then target = Vector3.new(plane, r.Position.Y, math.clamp(intercept.Z, goal.z - goal.half + 0.8, goal.z + goal.half - 0.8)) end
                local candidate = chooseSave(prediction, character, goal, target, math.clamp((M.saveCostMs or 16) / 1000, 0.005, 0.09))
                M.plan = scheduleSave(candidate, prediction, event and event.pid or pid, r.Position)
                if event and (not M.lastThreat or M.lastThreat.pid ~= event.pid) then
                    M.lastThreat = {at = now(), pid = event.pid, by = event.by, characterId = ownId,
                        position = prediction.threat.p, crossingIn = prediction.threat.t}
                    push(M.history, M.lastThreat, 50)
                end
            end
            if not prediction or not prediction.threat then M.pendingSave = nil end
            if aerial and (not M.plan or M.plan.margin <= 0.08) then target = aerial.target end
            M.target = target
            M.costMs = (os.clock() - began) * 1000
            if prediction and prediction.threat then
                M.saveCostMs = (M.saveCostMs or M.costMs) * 0.6 + M.costMs * 0.4
            end
        else
            target = M.target or target
        end
        local cm = character:FindFirstChildOfClass("ControllerManager")
        if cm and cfg.gkPosition then
            wished = currentMoveWish(r, cm, target)
        end
        faceWish = unit(flat(position - r.Position), goal.out)
        local aerial = M.aerial
        if aerial and (not M.plan or M.plan.margin <= 0.08) then attemptJump(aerial, character, r, goal, ball) end
        local plan = M.plan
        M.status = if plan then string.format("%s save | %.2fs | margin %.2f", plan.kind, plan.contact, plan.margin) else "Positioning | watching the ball"
        if plan and plan.margin > 0.08 and plan.actionAt - now() <= 0.015 and now() - lastDive > 0.5
            and Mannequin.keeperReady() and not S.busy then
            local sent, reason = nativeDive(character, plan)
            if sent then
                lastDive = now()
                M.pendingSave = nil
                M.lastDive = {at = now(), pid = pid, kind = plan.kind, part = plan.part, margin = plan.margin,
                    predictedContact = plan.point, contactIn = plan.contact, characterId = ownId}
                push(M.samples, M.lastDive, 40)
            elseif reason then M.error = reason end
        end
    end
    local renderName = "PoopAutoGoalkeeper"
    Run:BindToRenderStep(renderName, Enum.RenderPriority.Input.Value, function()
        if not life.alive() then return end
        local ok, err = pcall(step)
        if not ok then M.error = tostring(err); wished, faceWish = Vector3.zero, nil end
    end)
    local faceRenderName = "PoopAutoGoalkeeperFace"
    Run:BindToRenderStep(faceRenderName, Enum.RenderPriority.Input.Value + 2, function()
        if not life.alive() or not faceWish or not cfg.autoGK or not cfg.gkPosition then return end
        local character = player.Character
        local cm = character and character:FindFirstChildOfClass("ControllerManager")
        if cm and character:GetAttribute("BodyState") == "Animated" then cm.FacingDirection = faceWish end
    end)
    life.onCleanup(function()
        wished, faceWish = Vector3.zero, nil
        Run:UnbindFromRenderStep(renderName)
        Run:UnbindFromRenderStep(faceRenderName)
    end)
    return M
end)()
S.gk = GK

local Protection = (function()
    local M: any = {blocked = {fall = 0, slide = 0, knock = 0, kick = 0, launch = 0}, recoveryRequests = 0, recoveryAcks = 0}
    local animation = module(gameModules, "MannequinAnimation")
    local bodyClass = module(gameModules.MannequinAnimation, "Body")
    local airKnock = module(gameModules.MannequinAnimation, "AirKnock")
    local replay = module(client, "InstantReplay")
    local recovered = Net:RemoteEvent("MannequinRecovered")
    local originalFall, originalKnock, originalKick = bodyClass.fall, bodyClass.knock, bodyClass.kickFall
    local originalStep, originalLaunched = airKnock.step, animation.launched
    local function ownBody(body)
        return life.alive() and body.model == player.Character and not replay.playing()
    end
    local function incoming(kind)
        M.blocked[kind] += 1
        M.lastBlock = {kind = kind, at = os.clock()}
    end
    life.override(bodyClass, "fall", function(body, impulse, point, part, swept)
        if ownBody(body) and (cfg.antiRagdoll or (cfg.antiSlide and swept == true)) then
            incoming(if swept == true then "slide" else "fall")
            M.recoverCharacter = player.Character
            M.recoverUntil = os.clock() + 0.8
            return
        end
        return originalFall(body, impulse, point, part, swept)
    end)
    life.override(bodyClass, "knock", function(body, ...)
        if ownBody(body) and cfg.antiRagdoll then incoming("knock"); return end
        return originalKnock(body, ...)
    end)
    life.override(bodyClass, "kickFall", function(body, ...)
        if ownBody(body) and cfg.antiRagdoll then incoming("kick"); return false end
        return originalKick(body, ...)
    end)
    life.override(airKnock, "step", function(detector)
        local contact = originalStep(detector)
        if contact and ownBody(detector) and cfg.antiRagdoll then incoming("knock"); return nil end
        return contact
    end)
    life.override(animation, "launched", function(velocity, scale)
        local r = root()
        if cfg.antiRagdoll and life.alive() and r and not replay.playing()
            and (velocity - r.AssemblyLinearVelocity).Magnitude < 0.001 then
            if originalLaunched(velocity, scale) then incoming("launch") end
            return false
        end
        return originalLaunched(velocity, scale)
    end)
    life.connect(recovered.OnClientEvent, function(reason)
        M.recoveryAcks += 1
        M.lastRecoveryAck = {at = os.clock(), reason = tostring(reason)}
    end)
    function M.recover()
        local c = player.Character
        local animator = c and Mannequin.getAnimator(c)
        local body = animator and animator.body
        if not c or not body or not (cfg.antiRagdoll or cfg.antiSlide) or replay.playing() then return end
        local mode = body.mode
        if mode == "Slide" or mode == "Dive" or mode == "KeyDive" or mode == "Block" then return end
        local state = c:GetAttribute("BodyState")
        if cfg.antiRagdoll and (state == "Ragdoll" or body.active) then
            M.recoverCharacter, M.recoverUntil = c, os.clock() + 0.8
        end
        if M.recoverCharacter ~= c or os.clock() > (M.recoverUntil or 0) then return end
        if os.clock() < (M.nextRecovery or 0) then return end
        if not body.active and state == "Ragdoll" then originalFall(body) end
        if body.active then body:standNow(); animator:standNow() end
        recovered:FireServer()
        M.recoveryRequests += 1
        M.nextRecovery = os.clock() + 0.15
        if state == "Animated" and not body.active then M.recoverUntil = os.clock() + 0.15 end
    end
    life.connect(Run.Heartbeat, function()
        local ok, err = pcall(M.recover)
        if not ok then M.error = tostring(err) end
    end)
    return M
end)()
S.protection = Protection


local Jump = (function()
    local M: any = {queued = false, airborne = false, boosting = false, nextAt = 0, maxHeight = 60}
    local replay = module(client, "InstantReplay")
    local state = game.ReplicatedStorage:FindFirstChild("ProState")
    function M.fire()
        if not life.alive() or S.busy or os.clock() < M.nextAt or M.queued or (M.airborne and not cfg.infiniteJump) or replay.playing()
            or (state and state:GetAttribute("Phase") ~= "Play") then return false end
        local character = player.Character
        local r = character and character:FindFirstChild("Root")
        local manager = character and character:FindFirstChildOfClass("ControllerManager")
        local sensor = manager and manager.GroundSensor
        if not r or not r:IsA("BasePart") or not manager or not sensor or (not sensor.SensedPart and not cfg.infiniteJump)
            or character:GetAttribute("BodyState") ~= "Animated" or not isnetworkowner(r) then return false end
        if character:GetAttribute("Role") == "Goalkeeper" and not cfg.infiniteJump and (tonumber(cfg.jumpHeight) or 18) <= 6 and Mannequin.keeperJump then
            Mannequin.keeperJump()
            M.nextAt = os.clock() + 0.5
            return true
        end
        M.queued, M.character = true, character
        M.nextAt = os.clock() + (if cfg.infiniteJump then 0.12 else 0.45)
        return true
    end
    life.connect(Run.PreSimulation, function()
        if M.airborne and player.Character == M.character then
            local r = M.character:FindFirstChild("Root")
            if r and r:IsA("BasePart") and M.character:GetAttribute("BodyState") == "Animated" then
                local current = r.AssemblyLinearVelocity
                if M.boosting then
                    local remaining = M.targetY - r.Position.Y
                    if remaining <= 0.15 or os.clock() > M.boostUntil then M.boosting = false
                    else current = Vector3.new(current.X, math.min(M.riseSpeed, math.sqrt(2 * workspace.Gravity * remaining)), current.Z) end
                end
                local flat = current * Vector3.new(1, 0, 1)
                local maximum = Tuning.Launch.Speed * math.sqrt(math.max(0.05, 0.9 - (math.max(current.Y, 0) / Tuning.Launch.Rise) ^ 2))
                if flat.Magnitude > maximum then flat = flat.Unit * maximum end
                if M.boosting or flat ~= current * Vector3.new(1, 0, 1) then r.AssemblyLinearVelocity = flat + Vector3.new(0, current.Y, 0) end
            else M.boosting = false end
        end
        if not M.queued then return end
        M.queued = false
        local character = player.Character
        local r = character and character:FindFirstChild("Root")
        local manager = character and character:FindFirstChildOfClass("ControllerManager")
        local air = manager and manager:FindFirstChild("AirController")
        local sensor = manager and manager.GroundSensor
        if character ~= M.character or not r or not r:IsA("BasePart") or not manager or not air
            or not sensor or (not sensor.SensedPart and not cfg.infiniteJump) or character:GetAttribute("BodyState") ~= "Animated" then return end
        local height = math.clamp(tonumber(cfg.jumpHeight) or 18, 1, M.maxHeight)
        M.riseSpeed = Tuning.Launch.Rise * 0.88
        local speed = math.min(math.sqrt(2 * workspace.Gravity * height), M.riseSpeed)
        local horizontal = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
        local maximum = Tuning.Launch.Speed * math.sqrt(math.max(0.05, 0.9 - (speed / Tuning.Launch.Rise) ^ 2))
        if horizontal.Magnitude > maximum then horizontal = horizontal.Unit * maximum end
        M.targetY = r.Position.Y + height
        M.boosting = height > speed * speed / (2 * workspace.Gravity) + 0.1
        M.boostUntil = os.clock() + height / M.riseSpeed + 1.5
        M.deadline = M.boostUntil + math.sqrt(2 * height / workspace.Gravity) + 1
        manager.ActiveController = air
        r.AssemblyLinearVelocity = horizontal + Vector3.new(0, speed, 0)
        M.airborne, M.takeoffAt = true, os.clock()
    end)
    life.connect(Run.Heartbeat, function()
        if not M.airborne then return end
        local character = player.Character
        local manager = character and character:FindFirstChildOfClass("ControllerManager")
        if character ~= M.character or os.clock() > M.deadline
            or (os.clock() - M.takeoffAt > 0.15 and manager and manager.GroundSensor and manager.GroundSensor.SensedPart
                and manager.ActiveController == manager:FindFirstChild("GroundController")) then M.airborne, M.boosting = false, false end
    end)
    life.onCleanup(function() M.queued, M.airborne, M.boosting = false, false, false end)
    return M
end)()
S.jump = Jump


local Hitboxes = (function()
    local M: any = {entries = {}, ballRequests = 0, ballAccepted = 0}
    local replay = module(client, "InstantReplay")
    local folder = Instance.new("Folder")
    folder.Name = "PoopHitboxVisuals"
    folder.Parent = workspace
    local function release(part, entry)
        if entry.bounds then entry.bounds:Destroy() end
        if entry.visual then entry.visual:Destroy() end
        M.entries[part] = nil
    end
    function M.clearPlayers()
        for part, entry in pairs(M.entries) do release(part, entry) end
    end
    function M.ballContact()
        if not cfg.ballExpander or cfg.freezeBall or cfg.ballOrbit or cfg.ballGlue or replay.playing() then return end
        if M.ballRecord and M.ballRecord.accepted and not M.ballRecord.counted then
            M.ballRecord.counted = true
            M.ballAccepted += 1
        end
        local ball, position = Ball.getBall(), Ball.getPosition()
        local character, r = player.Character, root()
        if not ball or not position or not character or not r then return end
        local ownId = character:GetAttribute("DribbleId")
        if ball:GetAttribute("Possessor") ~= 0 or ball:GetAttribute("ReleasedBy") == ownId then return end
        local radius = math.clamp(tonumber(cfg.ballHitboxRadius) or 4, 1, Grasp.maxRange)
        local gap = math.huge
        for _, name in ipairs({"LeftFoot", "RightFoot", "LeftShin", "RightShin"}) do
            local part = character:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                gap = math.min(gap, (Contacts.closestOnBox(part.CFrame, part.Size, position) - position).Magnitude)
            end
        end
        if gap > radius or math.abs(position.Y - Ball.groundBallY(position)) > 2.4 then return end
        if S.lastShot and now() - S.lastShot.at < 0.8 then return end
        if Grasp.request() then
            M.ballRequests += 1
            M.ballRecord = Grasp.pending
        end
    end
    function M.apply()
        if not life.alive() then return end
        local showingReplay = replay.playing()
        local seen = {}
        if cfg.playerHitboxes and not showingReplay then
            local width = math.clamp(tonumber(cfg.playerHitboxSize) or 12, 4, 50)
            local size = Vector3.one * width
            for _, other in ipairs(Players:GetPlayers()) do
                local character = other ~= player and other.Character
                local part = character and character:FindFirstChild("Root")
                if part and part:IsA("BasePart") then
                    seen[part] = true
                    local entry = M.entries[part]
                    if not entry then
                        local bounds = Instance.new("Part")
                        bounds.Name = "PlayerBounds"
                        bounds.Anchored = true
                        bounds.CanCollide, bounds.CanTouch, bounds.CanQuery = false, false, false
                        bounds.Transparency = 1
                        bounds.CFrame = part.CFrame
                        bounds.Parent = folder
                        local visual = Instance.new("SelectionBox")
                        visual.Name = "PlayerBox"
                        visual.Adornee = bounds
                        visual.Color3 = Color3.fromRGB(255, 112, 88)
                        visual.SurfaceColor3 = visual.Color3
                        visual.SurfaceTransparency = 0.94
                        visual.LineThickness = 0.04
                        visual.Parent = folder
                        entry = {bounds = bounds, visual = visual}
                        M.entries[part] = entry
                    end
                    if entry.bounds.Size ~= size then entry.bounds.Size = size end
                    entry.bounds.CFrame = part.CFrame
                    entry.visual.Visible = cfg.hitboxVisuals
                end
            end
        end
        for part, entry in pairs(M.entries) do if not seen[part] then release(part, entry) end end
    end
    life.connect(Run.PreRender, function()
        for part, entry in pairs(M.entries) do
            if part.Parent and entry.bounds.Parent then entry.bounds.CFrame = part.CFrame end
        end
    end)
    local geometryAt, contactAt = 0, 0
    life.connect(Run.Heartbeat, function(dt)
        geometryAt += dt
        contactAt += dt
        if geometryAt >= 0.1 then
            geometryAt = 0
            local ok, err = pcall(M.apply)
            if not ok then M.error = tostring(err); M.clearPlayers() end
        end
        if contactAt >= 0.05 then
            contactAt = 0
            local ok, err = pcall(M.ballContact)
            if not ok then M.ballError = tostring(err) end
        end
    end)
    life.onCleanup(function() M.clearPlayers(); folder:Destroy(); M.ballVisual = nil end)
    M.apply()
    return M
end)()
S.hitboxes = Hitboxes


local Orbit = (function()
    local M: any = {sent = 0, accepted = 0, refused = 0, nextAt = 0, maxGrab = 32, interval = 0.075, inflight = {}, pipelined = 0}
    local sim = module(gameModules, "BallSim")
    local replay = module(client, "InstantReplay")
    local remote = Net:RemoteEvent("DribbleKnock")
    local releaseRemote = Net:RemoteEvent("DribbleRelease")
    local pro = game:GetService("ReplicatedStorage"):FindFirstChild("ProState")
    function M.grabRange()
        return Grasp.range()
    end
    function M.radius()
        local speed = tonumber(cfg.orbitSpeed) or 32
        local maximum = math.clamp(M.grabRange() - 0.4, 2.5, 7)
        local minimum = math.min(maximum, 6, math.max(2.5, speed / 15))
        return math.clamp(tonumber(cfg.orbitRadius) or 4, minimum, maximum)
    end
    function M.velocity(position, center, centerVelocity, radius)
        local delta = (position - center) * Vector3.new(1, 0, 1)
        local distance = delta.Magnitude
        local radial = if distance > 0.01 then delta / distance else Vector3.xAxis
        local tangent = Vector3.new(-radial.Z, 0, radial.X)
        local speed = math.clamp(tonumber(cfg.orbitSpeed) or 32, 4, 90)
        local relative
        if math.abs(radius - distance) > 1.5 then
            local radialSpeed = math.clamp((radius - distance) * 5, -24, 24)
            relative = radial * radialSpeed + tangent * 5
            if relative.Magnitude > 24 then relative = relative.Unit * 24 end
        else
            local horizon = math.clamp(M.cadence or 0.09, 0.05, 0.18)
            local phase = speed / radius * horizon
            local target = radial * (radius * math.cos(phase)) + tangent * (radius * math.sin(phase))
            relative = (target - delta) / horizon
        end
        local follow = math.clamp(1 - math.abs(radius - distance) / 3, 0, 1)
        local wanted = centerVelocity * Vector3.new(1, 0, 1) * follow + relative
        if wanted.Magnitude > 90 then wanted = wanted.Unit * 90 end
        return wanted
    end
    function M.resetPrediction()
        table.clear(M.inflight)
        M.prediction, M.predictedPid, M.pipelineActive = nil, nil, false
    end
    local function matches(record, event)
        return record and event and event.pid > record.pid and event.by == record.ownId
            and math.abs(event.t - record.clock) < 0.12 and (event.pos - record.position).Magnitude < 0.2
            and (event.vel - record.velocity).Magnitude < 0.2
    end
    local function forecast(record, clock, ball)
        local elapsed = math.clamp(clock - record.clock, 0, 0.3)
        local flat = record.velocity * Vector3.new(1, 0, 1)
        local speed = flat.Magnitude
        local resistance = math.max(0, ball:GetAttribute("RollingResistance") or 4.7)
        local direction = if speed > 0.01 then flat.Unit else Vector3.zero
        local distance = math.max(0, speed * elapsed - 0.5 * resistance * elapsed * elapsed)
        local position = record.position + direction * distance
        local floor = Ball.groundBallY(position)
        local y = math.max(floor, record.position.Y - 0.5 * (ball:GetAttribute("Gravity") or 46) * elapsed * elapsed)
        return Vector3.new(position.X, y, position.Z), direction * math.max(0, speed - resistance * elapsed)
    end
    function M.setEnabled(enabled)
        M.pending, M.tracked = nil, nil
        M.resetPrediction()
        M.nextAt = 0
        if enabled then
            if S.controls.freezeBall then S.controls.freezeBall:Set(false, true) end
            if S.controls.ballGlue then S.controls.ballGlue:Set(false, true) end
        end
    end
    life.connect(Net:RemoteEvent("DribbleKnockRefused").OnClientEvent, function(pid)
        local rejected = M.inflight[pid] or (M.pending and M.pending.pid == pid and M.pending)
        if rejected then
            M.refused += 1
            M.lastRefused = {pid = pid, at = os.clock(), distance = rejected.distance}
            for key in pairs(M.inflight) do if key >= pid then M.inflight[key] = nil end end
            if M.pending and M.pending.pid >= pid then M.pending = nil end
            M.prediction, M.predictedPid = nil, nil
            M.nextAt = os.clock() + (if (cfg.orbitSpeed or 0) > 40 then 0.055 else 0.12)
        end
    end)
    function M.step()
        if not cfg.ballOrbit and not M.pending then return end
        local at = os.clock()
        local ball = Ball.getBall()
        local event = ball and sim.decode(ball:GetAttribute("BallSim"))
        local pending = M.pending
        if not matches(pending, event) then
            pending = nil
            for _, record in pairs(M.inflight) do if matches(record, event) then pending = record; break end end
        end
        if pending and event then
            M.accepted += 1
            M.lastAccepted = {pid = event.pid, at = at, position = event.pos, velocity = event.vel,
                distance = pending.distance, center = pending.center, centerSpeed = pending.centerSpeed,
                positionError = (event.pos - pending.position).Magnitude,
                velocityError = (event.vel - pending.velocity).Magnitude}
            for key in pairs(M.inflight) do if key < event.pid then M.inflight[key] = nil end end
            if M.pending and M.pending.pid < event.pid then M.pending = nil end
        end
        for key, record in pairs(M.inflight) do if at - record.sentAt > 0.5 then M.inflight[key] = nil end end
        if not cfg.ballOrbit or not life.alive() or at < M.nextAt or at < (M.suspendUntil or 0) or replay.playing() or S.busy
            or Input:GetFocusedTextBox() or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            or GuiService.MenuIsOpen or (pro and pro:GetAttribute("Phase") ~= "Play") then return end
        local character, r = player.Character, root()
        local clock = now()
        local position, velocity = Ball.freeSample(clock)
        if not position or position == Vector3.zero then position, velocity = Ball.freeState(); clock = Ball.drawnTime() end
        if not ball or not character or not r or not position or not velocity or r.Anchored
            or character:GetAttribute("BodyState") ~= "Animated" then
            M.tracked = nil
            M.resetPrediction()
            return
        end
        local ownId = character:GetAttribute("DribbleId")
        if type(ownId) ~= "number" or ownId <= 0 then return end
        if S.lastShot and now() - S.lastShot.at < 0.9 then return end
        local pid = ball:GetAttribute("PossessionId")
        if type(pid) ~= "number" or pid <= 0 then return end
        local possessor = ball:GetAttribute("Possessor")
        if possessor ~= 0 then
            if possessor == ownId then
                local segment = Path.decode(ball:GetAttribute("DribblePath"))
                if segment and segment.pid == pid then
                    local held = Path.sample(segment, clock, Path.params(ball))
                    local distance = ((held - r.Position) * Vector3.new(1, 0, 1)).Magnitude
                    if distance < 7.5 then
                        local offset = (held - r.Position) * Vector3.new(1, 0, 1)
                        local direction = if offset.Magnitude > 0.01 then offset.Unit else Vector3.xAxis
                        local wanted = Vector3.new(-direction.Z, 0, direction.X) * 12
                        M.pending = {pid = pid, ownId = ownId, clock = clock, position = held, velocity = wanted,
                            sentAt = at, distance = distance, center = r.Position, centerSpeed = r.AssemblyLinearVelocity.Magnitude}
                        Dribble.holdFree(clock + 0.4)
                        releaseRemote:FireServer(pid, "down", held, wanted, clock)
                        M.tracked, M.nextAt = ball, at + 0.2
                        M.sent += 1
                    end
                end
            end
            M.resetPrediction()
            return
        end
        local flight = Flight.decode(ball:GetAttribute("KickFlight"))
        if flight and flight.by == ownId and flight.pid == pid then return end
        if Grasp.pending then return end
        if ((position - r.Position) * Vector3.new(1, 0, 1)).Magnitude > 7.8
            and (M.tracked ~= ball or not M.lastAccepted or at - M.lastAccepted.at > 0.6) then
            Grasp.request()
            return
        end
        if event and event.by ~= ownId and M.lastAccepted and event.pid > M.lastAccepted.pid then M.resetPrediction() end
        local pipeline = M.tracked == ball and M.lastAccepted ~= nil
            and at - M.lastAccepted.at < 0.6
        if pipeline and M.prediction and M.predictedPid and M.predictedPid >= pid and M.predictedPid - pid <= 3
            and clock - M.prediction.clock < 0.25 then
            position, velocity = forecast(M.prediction, clock, ball)
            pid = M.predictedPid
        end
        local distance = ((position - r.Position) * Vector3.new(1, 0, 1)).Magnitude
        if distance > M.grabRange() or math.abs(position.Y - Ball.groundBallY(position)) > 2.4 then
            M.tracked = nil
            return
        end
        pipeline = pipeline and distance < M.radius() + 2
        if pipeline then
            local count = 0
            for _ in pairs(M.inflight) do count += 1 end
            if count >= 3 then return end
            if not M.pipelineActive then M.cadence = 0.06 end
        elseif M.pending and M.pending.pid == pid and at - M.pending.sentAt < 0.2 then return end
        M.pipelineActive = pipeline
        local offset = (position - r.Position) * Vector3.new(1, 0, 1)
        local wantedRadius = M.radius()
        local correction = 0
        if M.tracked == ball and M.lastAccepted and at - M.lastAccepted.at < 0.5 and offset.Magnitude > 0.1
            and math.abs(offset.Magnitude - wantedRadius) < 1.25 then
            local projected = r.Position + offset.Unit * wantedRadius
            projected = Vector3.new(projected.X, position.Y, projected.Z)
            correction = (projected - position).Magnitude
            position = projected
        end
        local wanted = M.velocity(position, r.Position, r.AssemblyLinearVelocity, wantedRadius)
        Dribble.holdFree(now() + 0.25)
        local record = {pid = pid, ownId = ownId, clock = clock, position = position,
            velocity = wanted, sentAt = at, distance = distance, center = r.Position, centerSpeed = r.AssemblyLinearVelocity.Magnitude, correction = correction}
        M.pending, M.tracked = record, ball
        if pipeline then
            M.inflight[pid] = record
            M.prediction, M.predictedPid = record, pid + 1
            M.pipelined += 1
        end
        if M.lastSentAt and at - M.lastSentAt < 0.3 then
            M.cadence = (M.cadence or M.interval) * 0.7 + (at - M.lastSentAt) * 0.3
        end
        M.lastSentAt = at
        remote:FireServer(pid, position, wanted, record.clock)
        M.sent += 1
        M.nextAt = at + (if pipeline then 0.055 else M.interval)
    end
    life.connect(Run.Heartbeat, function()
        local ok, err = pcall(M.step)
        if not ok then M.error = tostring(err); M.pending, M.tracked = nil, nil end
    end)
    life.onCleanup(function() M.pending, M.tracked = nil, nil; M.resetPrediction() end)
    return M
end)()
S.orbit = Orbit


do
    local model = Instance.new("Model")
    model.Name = "BallControlRange"
    model.WorldPivot = CFrame.identity
    model.Parent = guides
    local reach, path, units = {}, {}, {}
    local count = 40
    for i = 1, count do
        local a, b = (i - 1) * math.pi * 2 / count, i * math.pi * 2 / count
        units[i] = {Vector3.new(math.cos(a), 0, math.sin(a)), Vector3.new(math.cos(b), 0, math.sin(b))}
        reach[i] = guidePart("GrabReach", Vector3.one * 0.05, Color3.fromRGB(81, 211, 255))
        path[i] = guidePart("OrbitPath", Vector3.one * 0.05, Color3.fromRGB(255, 197, 97))
        reach[i].Parent, path[i].Parent = model, model
    end
    local lastGrab, lastRadius, shown, pathShown
    local floorAt, ground = 0, 0
    local function visibility(visible, orbitVisible)
        if shown ~= visible then
            shown = visible
            for _, part in ipairs(reach) do part.Transparency = if visible then 0.18 else 1 end
        end
        if pathShown ~= orbitVisible then
            pathShown = orbitVisible
            for _, part in ipairs(path) do part.Transparency = if orbitVisible then 0.3 else 1 end
        end
    end
    function Orbit.applyVisual()
        local pivot = model:GetPivot()
        local grab, radius = math.min(Orbit.displayRange or 8, Grasp.range()), Orbit.radius()
        if grab == lastGrab and radius == lastRadius then return end
        for i, pair in ipairs(units) do
            for _, row in ipairs({{reach[i], grab, 0.07}, {path[i], radius, 0.055}}) do
                local a, b = pair[1] * row[2], pair[2] * row[2]
                row[1].Size = Vector3.new(row[3], 0.045, (b - a).Magnitude + 0.015)
                row[1].CFrame = pivot * CFrame.lookAt((a + b) * 0.5, b)
            end
        end
        lastGrab, lastRadius = grab, radius
        Orbit.visualRadius, Orbit.visualGrabRange = radius, grab
    end
    life.connect(Run.PreRender, function()
        local character, r = player.Character, root()
        local visible = cfg.ballHitboxVisual and character ~= nil and r ~= nil and r.Position.Y < 20
            and (character:GetAttribute("Team") == "Blue" or character:GetAttribute("Team") == "Red")
        local orbitVisible = visible and cfg.ballOrbit
        visibility(visible, orbitVisible)
        if not visible then return end
        local at = os.clock()
        if at >= floorAt then
            ground = Ball.groundBallY(r.Position) - 0.84 + 0.065
            Orbit.displayRange = math.floor(Grasp.availableRange() * 2) / 2
            floorAt = at + 0.1
        end
        Orbit.applyVisual()
        model:PivotTo(CFrame.new(r.Position.X, ground, r.Position.Z))
        Orbit.visualCenter = Vector3.new(r.Position.X, ground, r.Position.Z)
        Orbit.visualFrames = (Orbit.visualFrames or 0) + 1
    end)
    life.onCleanup(function() model:Destroy() end)
    Orbit.visualModel = model
    Orbit.applyVisual()
end


local Glue = (function()
    local M: any = {enabled = false, sent = 0, accepted = 0, refused = 0, nextAt = 0, inflight = {}}
    local rules = module(gameModules:WaitForChild("Dribble"), "Rules")
    local replay = module(client, "InstantReplay")
    local remote = Net:RemoteEvent("DribbleTouch")
    local pro = game.ReplicatedStorage:FindFirstChild("ProState")
    local function reset()
        M.planned, M.pid, M.ball = nil, nil, nil
        table.clear(M.inflight)
    end
    local function syncPlanner(segment)
        local state = Dribble.kickState()
        local ball, character = Ball.getBall(), player.Character
        if state and state.pid == segment.pid and ball and character
            and ball:GetAttribute("PossessionId") == segment.pid and ball:GetAttribute("Possessor") == character:GetAttribute("DribbleId") then
            state.planner.seg = segment
            local r = root()
            local canonical = Path.decode(ball:GetAttribute("DribblePath"))
            local position = canonical and Path.sample(canonical, now(), Path.params(ball))
            if M.enabled and r and position and M.lastAccepted and M.lastAccepted.pid == segment.pid and os.clock() - M.lastAccepted.at < 0.35
                and ((position - r.Position) * Vector3.new(1, 0, 1)).Magnitude < 3 then
                local display = table.clone(segment)
                local height = math.max(Ball.groundBallY(r.Position), r.Position.Y - (character:GetAttribute("RootHeight") or 4.697) + rules.BALL_RADIUS)
                local from = r.Position + r.CFrame.LookVector * 1.3
                from = Vector3.new(from.X, height, from.Z)
                local velocity = r.AssemblyLinearVelocity
                display.t0, display.t1 = now(), now() + 0.08
                display.p0, display.p1 = from, from + velocity * 0.08
                display.v0, display.v1 = velocity, Vector3.zero
                Ball.setLocal(display)
            else Ball.setLocal(segment) end
        end
    end
    function M.setEnabled(enabled)
        local lastSequence = M.planned and M.planned.seq or 0
        M.enabled = enabled == true
        reset()
        if M.enabled then
            for _, key in ipairs({"ballOrbit", "freezeBall"}) do
                if S.controls[key] then S.controls[key]:Set(false, true) end
            end
        else
            Dribble.holdTouches(now())
            local ball, character, r = Ball.getBall(), player.Character, root()
            local segment = ball and Path.decode(ball:GetAttribute("DribblePath"))
            if not S.busy and ball and character and r and segment and ball:GetAttribute("Possessor") == character:GetAttribute("DribbleId") then
                local clock = now()
                local from = Path.sample(segment, clock, Path.params(ball))
                from = Vector3.new(from.X, Ball.groundBallY(r.Position), from.Z)
                local meta = table.clone(segment)
                meta.seq = math.max(segment.seq, lastSequence) + 1
                local normal = Path.carry(meta, clock, from, Vector3.zero, clock + 0.1, r.Position, Vector3.zero)
                remote:FireServer(Path.encode(normal))
                syncPlanner(normal)
            end
        end
    end
    life.connect(Net:RemoteEvent("DribbleReject").OnClientEvent, function(pid)
        if not M.enabled or not M.pid or (pid ~= M.pid and pid ~= M.pid - 1) then return end
        M.refused += 1
        local ball = M.ball
        reset()
        local segment = ball and Path.decode(ball:GetAttribute("DribblePath"))
        if segment then syncPlanner(segment) end
        M.nextAt = os.clock() + 0.12
    end)
    function M.step()
        if not M.enabled or not cfg.ballGlue or (S.mouseBall and S.mouseBall.active) then return end
        local at, clock = os.clock(), now()
        local character, r, ball = player.Character, root(), Ball.getBall()
        if not character or not r or not ball then reset(); return end
        local ownId, pid = character:GetAttribute("DribbleId"), ball:GetAttribute("PossessionId")
        if type(ownId) ~= "number" or ownId <= 0 or type(pid) ~= "number" then return end
        local possessor = ball:GetAttribute("Possessor")
        local canonical = Path.decode(ball:GetAttribute("DribblePath"))
        if M.pid and (M.pid ~= pid or M.ball ~= ball or possessor ~= ownId) then reset() end
        if canonical and canonical.pid == pid then
            local record = M.inflight[canonical.seq]
            if record and (canonical.p0 - record.segment.p0).Magnitude < 0.02 and (canonical.p1 - record.segment.p1).Magnitude < 0.02 then
                M.accepted += 1
                M.lastAccepted = {at = at, pid = pid, seq = canonical.seq, position = canonical.p0,
                    target = canonical.p1, rootPosition = record.rootPosition, height = record.height,
                    error = (canonical.p0 - record.segment.p0).Magnitude}
                for seq in pairs(M.inflight) do if seq <= canonical.seq then M.inflight[seq] = nil end end
            end
        end
        if at < M.nextAt or at < (M.suspendUntil or 0) or S.busy or replay.playing()
            or Input:GetFocusedTextBox() or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            or GuiService.MenuIsOpen or (pro and pro:GetAttribute("Phase") ~= "Play")
            or character:GetAttribute("BodyState") ~= "Animated" or r.Anchored then return end
        if S.lastShot and clock - S.lastShot.at < 0.9 then return end
        if possessor ~= ownId then
            if possessor == 0 then
                local flight = Flight.decode(ball:GetAttribute("KickFlight"))
                if flight and flight.pid == pid and flight.by == ownId then return end
                if ball:GetAttribute("ReleasedBy") == ownId and clock - (ball:GetAttribute("ReleasedAt") or 0) < 0.9 then return end
                Grasp.request(true)
            elseif cfg.autoPoke and M.lastOwnedAt and at - M.lastOwnedAt < 2 and at >= (M.nextPoke or 0) then
                S.pokeCarrier(true)
                M.nextPoke = at + 0.25
            end
            return
        end
        if not canonical or canonical.pid ~= pid then return end
        M.lastOwnedAt = at
        local manager = character:FindFirstChildOfClass("ControllerManager")
        local sensor = manager and manager.GroundSensor
        if manager and sensor and sensor.SensedPart and manager.ActiveController == manager:FindFirstChild("GroundController") then
            if not M.nativeGround and M.planned then
                Dribble.holdTouches(clock)
                local native = Dribble.kickState()
                if native and native.pid == pid then native.planner.seg = canonical end
                Ball.setLocal(canonical)
            end
            M.nativeGround = true
            M.planned = nil
            table.clear(M.inflight)
            return
        end
        M.nativeGround = false
        local base = canonical
        if M.planned and M.planned.pid == pid and clock - M.planned.t0 < 0.35 and M.planned.seq >= canonical.seq then base = M.planned end
        local outstanding = 0
        for seq, record in pairs(M.inflight) do
            if at - record.sentAt > 0.45 then M.inflight[seq] = nil else outstanding += 1 end
        end
        if outstanding >= 4 then return end
        local from = Path.sample(base, clock, Path.params(ball))
        local height = r.Position.Y - (tonumber(character:GetAttribute("RootHeight")) or 4.697) + rules.BALL_RADIUS
        height = math.max(Ball.groundBallY(r.Position), height)
        from = Vector3.new(from.X, height, from.Z)
        local velocity = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
        if velocity.Magnitude > 40 then velocity = velocity.Unit * 40 end
        local target = r.Position + r.CFrame.LookVector * 1.3 + velocity * 0.08
        local meta = {pid = pid, seq = math.max(base.seq, canonical.seq) + 1, nleg = 0, leg = 1, part = "Sole", kind = "Glue",
            stride = 0, root = r.Position * Vector3.new(1, 0, 1), nt = clock}
        local segment = Path.carry(meta, clock, from, velocity, clock + 0.1, target, velocity)
        if not rules.checkTouch(base, segment, clock, r.Position, r.AssemblyLinearVelocity.Magnitude, Path.params(ball)) then
            reset(); M.nextAt = at + 0.05; return
        end
        M.pid, M.ball, M.planned = pid, ball, segment
        M.inflight[segment.seq] = {segment = segment, sentAt = at, rootPosition = r.Position, height = height}
        Dribble.holdTouches(clock + 0.22)
        remote:FireServer(Path.encode(segment))
        syncPlanner(segment)
        M.sent += 1
        M.nextAt = at + 1 / 30
    end
    life.connect(Run.Heartbeat, function()
        local ok, err = pcall(M.step)
        if not ok then M.error = tostring(err); reset() end
    end)
    life.onCleanup(function() M.setEnabled(false) end)
    return M
end)()
S.ballGlue = Glue


local Freeze = (function()
    local M: any = {enabled = false, sent = 0, accepted = 0, refused = 0, nextAt = 0}
    local replay = module(client, "InstantReplay")
    local sim = module(gameModules, "BallSim")
    local remote = Net:RemoteEvent("DribbleKnock")
    local state = game:GetService("ReplicatedStorage"):FindFirstChild("ProState")
    local interval = 0.075
    function M.setEnabled(enabled)
        M.enabled = enabled == true
        M.anchor, M.pending, M.ball = nil, nil, nil
        M.nextAt = 0
    end
    life.connect(Net:RemoteEvent("DribbleKnockRefused").OnClientEvent, function(pid)
        if M.pending and pid == M.pending.pid then
            M.refused += 1
            M.pending = nil
            M.anchor = nil
            M.nextAt = os.clock() + 0.25
        end
    end)
    function M.step()
        if not M.enabled or not life.alive() or cfg.ballOrbit or cfg.ballGlue then return end
        if replay.playing() or (state and state:GetAttribute("Phase") ~= "Play") then
            M.anchor, M.pending = nil, nil
            return
        end
        local ball = Ball.getBall()
        local character = player.Character
        local position, velocity = Ball.freeState()
        local at = os.clock()
        local event = ball and sim.decode(ball:GetAttribute("BallSim"))
        local pending = M.pending
        if pending and event and event.pid > pending.pid and event.by == pending.ownId
            and math.abs(event.t - pending.clock) < 0.12 and (event.pos - pending.position).Magnitude < 0.2
            and (event.vel - pending.velocity).Magnitude < 0.2 then
            M.accepted += 1
            M.lastAccepted = {pid = event.pid, position = event.pos, velocity = event.vel, at = at}
            M.pending = nil
        end
        if not ball or not character or not position or not velocity or ball:GetAttribute("Possessor") ~= 0 then
            M.anchor, M.pending = nil, nil
            return
        end
        local ownId = character:GetAttribute("DribbleId")
        if type(ownId) ~= "number" or ownId <= 0 then return end
        if at < M.nextAt then return end
        if M.pending and ball:GetAttribute("PossessionId") == M.pending.pid and at - M.pending.sentAt < 0.2 then return end
        if M.ball ~= ball then M.ball, M.anchor = ball, nil end
        if not M.anchor or (position - M.anchor).Magnitude > 2.5 then M.anchor = position end
        local floor = Ball.groundBallY(M.anchor)
        local lift = if M.anchor.Y > floor + 0.15 then math.max(0, ball:GetAttribute("Gravity") or 46) * interval * 0.5 else 0
        local wanted = Vector3.new(0, lift, 0)
        local record = {pid = ball:GetAttribute("PossessionId"), clock = Ball.drawnTime(), position = M.anchor,
            velocity = wanted, ownId = ownId, sentAt = at}
        if type(record.pid) ~= "number" or record.pid <= 0 then return end
        M.pending = record
        remote:FireServer(record.pid, record.position, record.velocity, record.clock)
        M.sent += 1
        M.nextAt = at + interval
    end
    life.connect(Run.Heartbeat, function()
        local ok, err = pcall(M.step)
        if not ok then M.error = tostring(err); M.setEnabled(false) end
    end)
    life.onCleanup(function() M.setEnabled(false) end)
    M.setEnabled(cfg.freezeBall)
    return M
end)()
S.freezeBall = Freeze

local function makeGoalGuard(deps)
    local M: any = {enabled = false, sent = 0, accepted = 0, refused = 0, timedOut = 0,
        forecasts = 0, nextAt = 0, status = "Off"}
    local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
    local function vector(v)
        return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
    end
    function M.setEnabled(enabled)
        M.generation = (M.generation or 0) + 1
        M.enabled = enabled == true
        M.ball, M.pending, M.attempt, M.lastThreat = nil, nil, nil, nil
        M.nextAt = 0
        M.status = if M.enabled then "Watching both goals" else "Off"
    end
    function M.matches(record, event)
        return event ~= nil and finite(event.pid) and event.pid > record.pid and event.by == record.ownId
            and finite(event.t) and math.abs(event.t - record.clock) < 0.12
            and vector(event.pos) and (event.pos - record.position).Magnitude < 0.2
            and vector(event.vel) and (event.vel - record.velocity).Magnitude < 0.2
    end
    function M.forecast(ball, position, velocity, spin)
        if not vector(position) or not vector(velocity) or not vector(spin) or velocity.Magnitude < 0.1 then return nil end
        local lines = deps.lines()
        if not lines then return nil end
        local reach = velocity.Magnitude * 1.7 + 6
        local near = false
        for _, line in ipairs(lines) do
            if finite(line) and math.abs(line - position.X) <= reach then near = true; break end
        end
        if not near then return nil end
        local started = os.clock()
        local trace = deps.trace(ball, position, velocity, spin, 1.65)
        M.workMs = (os.clock() - started) * 1000
        M.maxWorkMs = math.max(M.maxWorkMs or 0, M.workMs)
        M.forecasts += 1
        if trace and trace.stop == "Goal" and trace.horizon > 0 and trace.horizon <= 1.4 then return trace end
        return nil
    end
    function M.refuse(pid)
        local pending = M.pending
        if not pending or pending.pid ~= pid then return end
        M.lastRefused = {pid = pid, distance = pending.distance, crossingIn = pending.crossingIn, at = deps.clock()}
        M.pending = nil
        M.refused += 1
        M.nextAt = deps.clock() + 0.35
        M.status = "Stop refused; watching"
    end
    function M.step()
        if not M.enabled then return end
        local generation = M.generation
        local at = deps.clock()
        local ball, ownId, playable = deps.context()
        if ball ~= M.ball then
            M.ball, M.pending, M.attempt = ball, nil, nil
            M.nextAt = 0
        end
        if not ball or not playable or not finite(ownId) or ownId <= 0 then
            M.pending, M.lastThreat = nil, nil
            M.status = "Waiting for play"
            return
        end
        local pending = M.pending
        if pending then
            local event = deps.event(ball)
            if M.matches(pending, event) then
                M.accepted += 1
                M.lastAccepted = {pid = event.pid, position = event.pos, velocity = event.vel, at = at,
                    crossingIn = pending.crossingIn, distance = pending.distance,
                    requestDistance = pending.requestDistance, rewind = pending.rewind}
                M.pending = nil
                M.status = "Ball stopped"
            elseif ball:GetAttribute("PossessionId") ~= pending.pid or ball:GetAttribute("Possessor") ~= 0 then
                M.pending = nil
            elseif at - pending.sentAt < 0.3 then
                return
            else
                M.pending = nil
                M.timedOut += 1
                M.nextAt = math.max(M.nextAt, at + 0.15)
            end
        end
        if at < M.nextAt then return end
        M.nextAt = at + 0.1
        if ball:GetAttribute("Possessor") ~= 0 then
            M.lastThreat = nil
            M.status = "Watching both goals"
            return
        end
        local pid = ball:GetAttribute("PossessionId")
        if not finite(pid) or pid <= 0 then return end
        local attempt = M.attempt
        if not attempt or attempt.pid ~= pid then
            attempt = {pid = pid, count = 0}
            M.attempt = attempt
        end
        if attempt.count >= 3 then return end
        local position, velocity, spin = deps.sample(deps.now())
        local trace = M.forecast(ball, position, velocity, spin)
        if not M.enabled or M.generation ~= generation then return end
        M.lastThreat = trace and {pid = pid, crossingIn = trace.horizon, endpoint = trace.endpoint, at = at}
        if not trace then return end
        local clock = deps.drawnTime()
        if not finite(clock) then return end
        local anchor = deps.sample(clock)
        if not vector(anchor) then return end
        local selected = deps.pickAnchor and deps.pickAnchor(ball, clock, anchor)
        if selected then clock, anchor = selected.clock, selected.position end
        -- Recheck the canonical ball after prediction; never act on a superseded flight.
        local latestBall, latestId, latestPlayable = deps.context()
        if deps.currentBall() ~= ball or latestBall ~= ball or latestId ~= ownId or not latestPlayable
            or ball:GetAttribute("PossessionId") ~= pid
            or ball:GetAttribute("Possessor") ~= 0 then return end
        local record = {pid = pid, clock = clock, position = anchor, velocity = Vector3.zero,
            ownId = ownId, sentAt = deps.clock(), crossingIn = trace.horizon, distance = deps.distance(position),
            requestDistance = selected and selected.requestDistance, rewind = selected and selected.rewind}
        M.pending = record
        attempt.count += 1
        M.sent += 1
        M.status = "Stopping goal-bound ball"
        deps.send(record)
    end
    return M
end

local function pickGoalStopAnchor(snapshot, sample)
    local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
    local function vector(v)return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)end
    if not snapshot or not vector(snapshot.root)or not finite(snapshot.now)or not finite(snapshot.speed)
        or not finite(snapshot.minSpeed)or not finite(snapshot.lateMax)or not finite(snapshot.seeLate)
        or not finite(snapshot.eventAt)then return nil end
    local first=math.max(snapshot.now-snapshot.lateMax+0.2,snapshot.eventAt+0.01)
    local speed=math.max(snapshot.minSpeed,snapshot.speed)
    local function candidate(clock,position)
        if not finite(clock)or clock<first or clock>snapshot.now+0.05 or not vector(position)then return nil end
        local distance=((position-snapshot.root)*Vector3.new(1,0,1)).Magnitude
        if distance>speed*(snapshot.now-clock+snapshot.seeLate)+5 then return nil end
        return {clock=clock,position=position,requestDistance=distance,rewind=math.max(snapshot.now-clock,0)}
    end
    local current=candidate(snapshot.drawnClock,snapshot.drawnPosition)
    if current then return current end
    local best
    for _,lag in {0.25,0.5,0.8,1.1,1.4,1.7,1.95}do
        local clock=snapshot.now-lag
        if clock<first then continue end
        local choice=candidate(clock,sample(clock))
        if choice and(not best or choice.requestDistance<best.requestDistance)then best=choice end
    end
    return best
end

local GoalGuard = (function()
    local replay = module(client, "InstantReplay")
    local sim = module(gameModules, "BallSim")
    local rules = module(gameModules.Dribble, "Rules")
    local remote = Net:RemoteEvent("DribbleKnock")
    local state = game:GetService("ReplicatedStorage"):FindFirstChild("ProState")
    local M
    M = makeGoalGuard({
        clock = os.clock, now = now, lines = Contacts.goalLines,
        sample = Ball.freeSample, drawnTime = Ball.drawnTime, currentBall = Ball.getBall,
        context = function()
            local character = player.Character
            return Ball.getBall(), character and character:GetAttribute("DribbleId"),
                character ~= nil and root() ~= nil and not replay.playing()
                and (not state or state:GetAttribute("Phase") == "Play")
        end,
        event = function(ball) return sim.decode(ball:GetAttribute("BallSim")) end,
        pickAnchor = function(ball, clock, position)
            local current = root()
            local event = sim.decode(ball:GetAttribute("BallSim"))
            if not current or not event then return nil end
            return pickGoalStopAnchor({root = current.Position, speed = current.AssemblyLinearVelocity.Magnitude,
                now = now(), eventAt = event.t, minSpeed = rules.Server.MinSpeed,
                lateMax = rules.Server.LateMax, seeLate = rules.Server.SeeLate,
                drawnClock = clock, drawnPosition = position}, Ball.freeSample)
        end,
        distance = function(position)
            local current = root()
            return current and (position - current.Position).Magnitude
        end,
        trace = function(ball, position, velocity, spin, horizon)
            local generation = M.generation
            local physics, budget = Visual.physics(function()
                return not life.alive() or not M.enabled or M.generation ~= generation or Ball.getBall() ~= ball
            end, false, M)
            local prediction = physics.simulate(position, velocity, spin, 0, Flight.params(ball), Ball.groundBallY(position), horizon)
            return Visual.fromPlan({simulation = prediction, passage = {valid = true}}, budget)
        end,
        send = function(record) remote:FireServer(record.pid, record.position, record.velocity, record.clock) end,
    })
    life.connect(Net:RemoteEvent("DribbleKnockRefused").OnClientEvent, M.refuse)
    life.connect(Run.Heartbeat, function()
        if M.working or not M.enabled then return end
        local generation = M.generation
        M.working = true
        local ok, err = pcall(M.step)
        M.working = false
        if not ok and life.alive() and M.enabled and generation == M.generation then
            M.error = tostring(err); M.setEnabled(false)
        end
    end)
    life.onCleanup(function() M.setEnabled(false) end)
    M.setEnabled(cfg.goalGuard)
    return M
end)()
S.goalGuard = GoalGuard

do
local function makeCursorRayPlanner(deps)
    local path,rules=deps.path,deps.rules
    local M={}
    local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
    local function vector(v)return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)end
    local flat=Vector3.new(1,0,1)
    local function depthInReach(origin,direction,centre,radius,wanted)
        local offset=(origin-centre)*flat
        local axis=direction*flat
        local a,b,c=axis:Dot(axis),2*offset:Dot(axis),offset:Dot(offset)-radius*radius
        if a<1e-8 then return if c<=0 then math.max(wanted,0.8)else nil end
        local discriminant=b*b-4*a*c
        if discriminant<0 then return nil end
        local first,last=(-b-math.sqrt(discriminant))/(2*a),(-b+math.sqrt(discriminant))/(2*a)
        first=math.max(first,0.8)
        if last<first then return nil end
        return math.clamp(wanted,first,last)
    end
    function M.prepare(base,snapshot,origin,direction)
        if not base or not snapshot or not vector(snapshot.root)or not vector(snapshot.velocity)
            or not finite(snapshot.time)or not vector(origin)or not vector(direction)or direction.Magnitude<0.001 then return nil,"Invalid cursor sample"end
        direction=direction.Unit
        local duration=0.9
        local maximum=(rules.Touch.MaxLaunch+1)*duration+0.95
        local wanted=math.max((snapshot.root-origin):Dot(direction)+6,0.8)
        local rejected
        for _,lag in {0.95,0.8,0.65,0.5,0.35}do
            local start=math.max(base.t0+0.01,snapshot.time-lag)
            local from=path.sample(base,start,snapshot.params)
            local ending=if snapshot.feedForward then snapshot.velocity*flat else Vector3.zero
            local speed=ending.Magnitude
            local u=math.clamp((snapshot.time-start)/duration,0,1)
            if u<0.01 then rejected="Carry begins in the future";continue end
            local h01,h10,h11=3*u*u-2*u*u*u,u-2*u*u+u*u*u,u*u*u-u*u
            local offset=Vector3.zero
            local scale=1
            if snapshot.time>=start+duration then
                local distance=if speed>0.0001 then path.roll(speed,snapshot.time-start-duration,snapshot.params)else 0
                offset=if speed>0.0001 then ending*(distance/speed)else Vector3.zero
            else
                offset=(snapshot.velocity*flat)*(h10*duration)+ending*(h11*duration)
                scale=h01
            end
            local depth=depthInReach(origin,direction,from+offset,maximum*scale,wanted)
            if not depth then rejected="Cursor ray misses carry region";continue end
            local target=origin+direction*depth
            from=Vector3.new(from.X,target.Y,from.Z)
            local meta=table.clone(base)
            meta.seq,meta.nleg,meta.leg=base.seq+1,0,1
            meta.part,meta.kind,meta.stride="Sole","Glue",0
            meta.root,meta.nt=snapshot.root*flat,snapshot.time
            local endpoint=if snapshot.time>=start+duration then target-offset
                else from+(target-from-offset)/scale
            local segment=path.carry(meta,start,from,snapshot.velocity*flat,start+duration,endpoint,ending)
            local encoded=path.encode(segment)
            local decoded=path.decode(encoded)
            if not decoded then rejected="Encoding failed";continue end
            -- Use the server's minimum reach allowance; a velocity change during the round trip
            -- must not make an otherwise valid touch depend on the old moving-speed allowance.
            local accepted,reason=rules.checkTouch(base,decoded,snapshot.time,snapshot.root,0,snapshot.params)
            if accepted then
                return {segment=decoded,encoded=encoded,target=target,lag=snapshot.time-start,depth=depth}
            end
            rejected=reason
        end
        return nil,rejected
    end
    function M.matches(prepared,receipt)
        if not prepared or not receipt then return false end
        local expected=prepared.segment
        return receipt.pid==expected.pid and receipt.seq==expected.seq and receipt.kind==expected.kind
            and math.abs(receipt.t0-expected.t0)<0.0002 and math.abs(receipt.t1-expected.t1)<0.0002
            and(receipt.p0-expected.p0).Magnitude<0.002 and(receipt.p1-expected.p1).Magnitude<0.002
            and(receipt.v0-expected.v0).Magnitude<0.002 and(receipt.v1-expected.v1).Magnitude<0.002
    end
    return M
end

local function makeMouseBallPaths(deps)
    local path, rules = deps.path, deps.rules
    local flat = Vector3.new(1, 0, 1)
    local M = {}
    local function raw(context, start, from, destination, duration, velocity, sequence)
        local base, snapshot = context.base, context.snapshot
        local meta = table.clone(base)
        meta.seq, meta.nleg, meta.leg = sequence or base.seq + 1, 0, 1
        meta.part, meta.kind, meta.stride = "Sole", "Glue", 0
        meta.root, meta.nt = snapshot.root * flat, snapshot.time
        local segment = path.carry(meta, start, from, velocity, start + duration, destination, velocity)
        local encoded = path.encode(segment)
        local decoded = path.decode(encoded)
        if not decoded then return nil, "Invalid carry encoding" end
        local valid, why = rules.checkTouch(base, decoded, snapshot.time, snapshot.root, 0, snapshot.params)
        if not valid then return nil, why end
        return {segment = decoded, encoded = encoded}
    end
    function M.seed(context)
        local base, snapshot = context.base, context.snapshot
        local from = path.sample(base, snapshot.time, snapshot.params)
        local anchor = Vector3.new(snapshot.root.X, from.Y, snapshot.root.Z)
        local velocity = snapshot.velocity * flat
        return raw(context, snapshot.time, from, anchor + velocity * 0.9, 0.9, velocity)
    end
    function M.home(context, pending)
        local base, snapshot = context.base, context.snapshot
        local latest = if pending and pending.pid == base.pid and pending.seq > base.seq then pending else base
        local height = context.footY
        local destination = Vector3.new(snapshot.root.X, height, snapshot.root.Z)
        local reason
        for _, lag in {1.3, 0.95, 0.8, 0.5, 0.25} do
            local start = math.max(base.t0 + 0.01, latest.t0 + 0.01, snapshot.time - lag)
            local point = path.sample(base, start, snapshot.params)
            local from = Vector3.new(point.X, height, point.Z)
            local duration = math.clamp(snapshot.time - start - 0.03, 0.1, 0.95)
            local prepared, why = raw(context, start, from, destination, duration, Vector3.zero, math.max(base.seq, latest.seq) + 1)
            if prepared then
                local valid = rules.checkTouch(latest, prepared.segment, snapshot.time, snapshot.root, 0, snapshot.params)
                local current = path.sample(prepared.segment, snapshot.time, snapshot.params)
                if valid and (current - destination).Magnitude < 0.15 then return prepared end
            end
            reason = why or "Cannot join both pending paths"
        end
        return nil, reason
    end
    return M
end

local function makeMouseBall(deps)
    local M: any = {enabled = false, active = false, phase = "Off", sent = 0,
        accepted = 0, refused = 0, timedOut = 0, nextAt = 0, pauseUntil = 0}
    local function clear(reason, rollback, authoritative)
        if rollback and M.context then deps.restore(M.context, authoritative) end
        M.pending, M.context, M.warmUntil = nil, nil, nil
        M.active, M.phase = false, reason
        deps.hold(0)
    end
    local function send(context, prepared, kind)
        local pending = {context = context, prepared = prepared, kind = kind, at = deps.clock()}
        M.pending, M.context = pending, context
        deps.predict(context, prepared.segment)
        local ok, err = pcall(deps.send, prepared.encoded)
        if not ok then
            M.error = tostring(err)
            clear("Retrying", true)
            M.nextAt = deps.clock() + 0.3
            return false
        end
        M.sent += 1
        return true
    end
    function M.releaseForAction(reason)
        if not M.active and not M.pending then return false end
        local context = deps.snapshot(true)
        local previous = M.pending and M.pending.prepared.segment
        M.active = false
        M.pauseUntil = math.max(M.pauseUntil, deps.clock() + 1.2)
        M.lastAction = reason
        if context then
            local prepared, why = deps.home(context, previous)
            if prepared then
                M.homeError = nil
                M.phase = "Returning"
                -- This lease expires without shortening a native kick's separate hold.
                deps.hold(deps.serverTime() + 0.25)
                return send(context, prepared, "home")
            end
            M.homeError = why
        end
        clear("Paused", true)
        return false
    end
    function M.setEnabled(enabled)
        enabled = enabled == true
        if M.enabled == enabled then return end
        if not enabled then M.releaseForAction("Disabled") end
        M.enabled = enabled
        if enabled then M.nextAt, M.pauseUntil = 0, 0; M.phase = "Waiting for ball"
        elseif not M.pending then clear("Off", false) end
    end
    function M.reject(pid, reason, lostAt)
        local pending = M.pending
        if not pending or pid ~= pending.prepared.segment.pid then return end
        M.refused += 1
        M.lastRefused = {at = deps.clock(), reason = reason, kind = pending.kind}
        clear(if M.enabled then "Retrying" else "Off", lostAt == nil, reason)
        M.nextAt = deps.clock() + 0.3
    end
    function M.step()
        if not M.enabled and not M.pending then return end
        local at = deps.clock()
        local pending = M.pending
        if pending then
            if pending.kind ~= "home" then deps.hold(deps.serverTime() + 0.3) end
            local context = deps.snapshot(true)
            if not context or context.ball ~= pending.context.ball or context.character ~= pending.context.character
                or context.base.pid ~= pending.prepared.segment.pid then
                clear(if M.enabled then "Waiting for ball" else "Off", false)
                return
            end
            if deps.matches(pending.prepared, context.base) then
                M.accepted += 1
                M.lastAccepted = {at = at, kind = pending.kind, seq = context.base.seq}
                M.pending, M.context = nil, context
                deps.predict(context, context.base)
                if pending.kind == "seed" then M.warmUntil = pending.at + 1; M.phase = "Preparing"
                elseif pending.kind == "home" then
                    clear(if M.enabled then "Paused" else "Off", false)
                else M.phase = "Following cursor" end
            elseif at - pending.at > 0.7 then
                M.timedOut += 1
                clear(if M.enabled then "Retrying" else "Off", true)
                M.nextAt = at + 0.3
            end
            -- No artificial render-frame wait: the next packet can follow this ACK.
            if M.pending then return end
        end
        if not M.enabled or at < M.nextAt or at < M.pauseUntil then return end
        if deps.blocked() then
            if M.active then M.releaseForAction("Manual action") end
            return
        end
        local context = deps.snapshot(false)
        if not context then
            if M.active then clear("Waiting for ball", true) end
            if deps.acquire and at >= (M.acquireAt or 0) then
                M.acquireAt = at + 0.25
                deps.acquire()
            end
            return
        end
        if not M.active then
            local prepared, why = deps.seed(context)
            if not prepared then M.reason, M.nextAt = why, at + 0.15; return end
            M.active, M.phase = true, "Preparing"
            deps.hold(deps.serverTime() + 0.3)
            send(context, prepared, "seed")
            return
        end
        deps.hold(deps.serverTime() + 0.3)
        if M.warmUntil and at < M.warmUntil then return end
        M.warmUntil = nil
        local prepared, why = deps.prepare(context)
        if not prepared then
            M.reason = why
            M.releaseForAction("Resync")
            return
        end
        send(context, prepared, "cursor")
    end
    function M.stop()
        M.enabled = false
        clear("Off", true)
    end
    return M
end

local MouseBall = (function()
    local rules = module(gameModules:WaitForChild("Dribble"), "Rules")
    local replay = module(client, "InstantReplay")
    local touchRemote = Net:RemoteEvent("DribbleTouch")
    local pro = game.ReplicatedStorage:FindFirstChild("ProState")
    local rayPlanner = makeCursorRayPlanner({path = Path, rules = rules})
    local paths = makeMouseBallPaths({path = Path, rules = rules})
    local nativeHold = Dribble.holdTouches
    local externalHold, cursorHold = 0, 0
    life.override(Dribble, "holdTouches", function(untilTime)
        externalHold = untilTime
        return nativeHold(math.max(externalHold, cursorHold))
    end)
    local function hold(untilTime)
        cursorHold = untilTime
        nativeHold(math.max(externalHold, cursorHold))
    end
    local function context(allowAction)
        if not life.alive() or replay.playing() or (pro and pro:GetAttribute("Phase") ~= "Play") then return nil end
        if not allowAction and S.busy then return nil end
        local character, r, ball = player.Character, root(), Ball.getBall()
        if not character or not r or r.Anchored or not ball or character:GetAttribute("BodyState") ~= "Animated" then return nil end
        local id = character:GetAttribute("DribbleId")
        local state = ownState()
        if type(id) ~= "number" or id <= 0 or not state or ball:GetAttribute("Possessor") ~= id
            or ball:GetAttribute("PossessionId") ~= state.pid then return nil end
        local base = Path.decode(ball:GetAttribute("DribblePath"))
        if not base or base.pid ~= state.pid then return nil end
        return {character = character, root = r, ball = ball, state = state, base = base,
            snapshot = {time = now(), root = r.Position, velocity = r.AssemblyLinearVelocity,
                params = Path.params(ball), feedForward = true}}
    end
    local function predict(ctx, segment)
        local state = ownState()
        if player.Character == ctx.character and Ball.getBall() == ctx.ball and state and state.pid == segment.pid
            and ctx.ball:GetAttribute("Possessor") == ctx.character:GetAttribute("DribbleId") then
            state.planner.seg = segment
            Ball.setLocal(segment)
        end
    end
    local function restore(ctx, authoritative)
        if not ctx or player.Character ~= ctx.character or Ball.getBall() ~= ctx.ball then return end
        local canonical = if type(authoritative) == "string" then Path.decode(authoritative) else nil
        canonical = canonical or Path.decode(ctx.ball:GetAttribute("DribblePath"))
        if canonical then predict(ctx, canonical) end
    end
    local focused = true
    local M = makeMouseBall({clock = os.clock, serverTime = now, snapshot = context,
        hold = hold, send = function(encoded) touchRemote:FireServer(encoded) end,
        predict = predict, restore = restore, matches = rayPlanner.matches,
        blocked = function()
            if not focused or S.busy or (S.collisionHook and S.collisionHook.active) or cfg.ballOrbit or cfg.freezeBall or Input:GetFocusedTextBox() or GuiService.MenuIsOpen
                or Input:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return true end
            for _, key in {Enum.KeyCode.F, Enum.KeyCode.B, Enum.KeyCode.X, Enum.KeyCode.Q, Enum.KeyCode.C, Enum.KeyCode.Backquote} do
                if Input:IsKeyDown(key) then return true end
            end
            return false
        end,
        seed = paths.seed,
        home = function(ctx, pending)
            ctx.footY = math.max(Ball.groundBallY(ctx.snapshot.root),
                ctx.snapshot.root.Y - (ctx.character:GetAttribute("RootHeight") or 4.697) + rules.BALL_RADIUS)
            return paths.home(ctx, pending)
        end,
        prepare = function(ctx)
            local camera = workspace.CurrentCamera
            if not camera then return nil, "Camera unavailable" end
            local mouse
            if Input.MouseBehavior == Enum.MouseBehavior.LockCenter then mouse = camera.ViewportSize * 0.5
            else local inset = GuiService:GetGuiInset(); mouse = Input:GetMouseLocation() - inset end
            local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
            return rayPlanner.prepare(ctx.base, ctx.snapshot, ray.Origin, ray.Direction)
        end,
        acquire = function()
            local ball, character = Ball.getBall(), player.Character
            if not ball or not character or ball:GetAttribute("Possessor") ~= 0 then return end
            local released = ball:GetAttribute("ReleasedAt")
            if ball:GetAttribute("ReleasedBy") == character:GetAttribute("DribbleId")
                and type(released) == "number" and now() - released < 3 then return end
            if S.lastShot and type(S.lastShot.at) == "number" and now() - S.lastShot.at < 2 then return end
            if S.lastPass and type(S.lastPass.at) == "number" and now() - S.lastPass.at < 2 then return end
            Grasp.request(true)
        end})
    life.connect(Run.Heartbeat, function()
        local ok, err = pcall(M.step)
        if not ok then M.error = tostring(err); M.stop() end
    end)
    life.connect(Net:RemoteEvent("DribbleReject").OnClientEvent, M.reject)
    life.connect(Input.InputBegan, function(key, processed)
        if processed then return end
        if key.UserInputType == Enum.UserInputType.MouseButton1 then M.releaseForAction("Manual kick") end
    end)
    life.connect(Input.WindowFocusReleased, function() focused = false; M.releaseForAction("Focus lost") end)
    life.connect(Input.WindowFocused, function() focused = true end)
    life.onCleanup(M.stop)
    return M
end)()
S.mouseBall = MouseBall

end




do
local function pickClickedPlayer(candidates, origin, direction, occluded)
    local winner, closest = nil, math.huge
    for _, candidate in candidates do
        local offset = origin - candidate.position
        local half = candidate.halfSize or Vector3.new(1.8, 4, 1.8)
        local first, last = 0, math.huge
        for _, axis in {"X", "Y", "Z"} do
            local coordinate, travel, radius = offset[axis], direction[axis], half[axis]
            if math.abs(travel) < 1e-7 then
                if math.abs(coordinate) > radius then last = -1; break end
            else
                local a, b = (-radius - coordinate) / travel, (radius - coordinate) / travel
                if a > b then a, b = b, a end
                first, last = math.max(first, a), math.min(last, b)
                if first > last then break end
            end
        end
        if last >= first and last > 0 and first < closest
            and not occluded(origin, origin + direction * math.max(first, 0.1), candidate) then
            winner, closest = candidate, first
        end
    end
    return winner
end

local function makeCollisionHook(deps)
    local M: any = {enabled = false, active = false, status = "Off", samples = 0}
    local function detach(reason)
        local context = M.context
        M.active, M.context = false, nil
        if context then deps.release(context) end
        M.status = reason or "Waiting for player"
    end
    function M.pause(reason) detach(reason or "Paused") end
    function M.release(reason)
        detach(reason or (if M.enabled then "Click a player" else "Off"))
        M.target, M.anchor = nil, nil
    end
    function M.setEnabled(enabled)
        M.enabled = enabled == true
        if not M.enabled then M.release("Off")
        elseif not M.target then M.status = "Click a player" end
        deps.arm(M.enabled)
    end
    function M.select(target)
        if not M.enabled or not target then return false end
        if M.target == target then M.release(); return false end
        M.release()
        M.target, M.status = target, "Connecting"
        return true
    end
    function M.step(_dt)
        if not M.enabled or not M.target then return end
        if deps.exists and not deps.exists(M.target) then M.release("Click a player"); return end
        local snapshot = deps.snapshot(M.target)
        if not snapshot then detach("Waiting for player"); return end
        if M.active and (snapshot.character ~= M.context.character or snapshot.model ~= M.context.targetModel) then detach("Reconnecting") end
        if not M.active then
            local context = deps.begin(snapshot)
            if not context then return end
            M.context, M.lastDirection = context, snapshot.forward
            M.active, M.status = true, "Holding contact"
        end
        local wish = deps.movement() * Vector3.new(1, 0, 1)
        if wish.Magnitude > 1 then wish = wish.Unit end
        local moving = wish.Magnitude > 0.01
        local direction = if moving then wish.Unit else M.lastDirection
        M.lastDirection = direction
        M.anchor = snapshot.position + wish * snapshot.speed * 0.15
        local point = snapshot.position - direction * 0.65
        point = Vector3.new(point.X, snapshot.height, point.Z)
        deps.drive(M.context, point, wish * snapshot.speed)
        M.samples += 1
        M.lastObserved = {position = snapshot.observed, desired = M.anchor,
            error = ((M.anchor - snapshot.observed) * Vector3.new(1, 0, 1)).Magnitude,
            at = deps.clock(), pushing = moving, source = snapshot.source}
    end
    function M.stop() M.setEnabled(false) end
    return M
end
local CollisionHook = (function()
    local codec = module(gameModules, "BodyRelay")
    local remote = Net:UnreliableRemoteEvent(codec.REMOTE)
    local actionsClass = module(client.Parent, "InputActions")
    local actions = actionsClass.new("PoopCollisionHook", {Priority = 3000, Sink = true, Enabled = false})
    local records, incoming = {}, nil
    local replay = module(client, "InstantReplay")
    local pro = game.ReplicatedStorage:FindFirstChild("ProState")
    local focused = true
    local function receive(data)
        if typeof(data) ~= "buffer" or buffer.len(data) < 1 then return end
        local count = buffer.readu8(data, 0)
        if buffer.len(data) ~= 1 + count * codec.RECORD then return end
        local clock = now()
        for index = 0, count - 1 do
            local offset = 1 + index * codec.RECORD
            local id = buffer.readu16(data, offset)
            local stamp, position, _, velocity = codec.read(data, offset + 2)
            local stampTime = codec.unstamp(stamp, clock)
            if codec.finite(position) and codec.finite(velocity) and (not records[id] or stampTime >= records[id].time) then
                records[id] = {position = position, velocity = velocity,
                    time = stampTime, at = os.clock()}
            end
        end
    end
    local function arm(enabled)
        actions:SetEnabled(enabled)
        if enabled and incoming then return end
        if incoming then incoming:Disconnect(); incoming = nil end
        table.clear(records)
        if enabled then incoming = remote.OnClientEvent:Connect(receive) end
    end
    local function movement()
        if Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return Vector3.zero end
        local camera = workspace.CurrentCamera
        if not camera then return Vector3.zero end
        local forward = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
        if forward.Magnitude < 0.01 then forward = Vector3.new(0, 0, -1) end
        forward = forward.Unit
        local right = forward:Cross(Vector3.yAxis)
        local z = (if Input:IsKeyDown(Enum.KeyCode.W) or Fly.mobileInput.W then 1 else 0) - (if Input:IsKeyDown(Enum.KeyCode.S) or Fly.mobileInput.S then 1 else 0)
        local x = (if Input:IsKeyDown(Enum.KeyCode.D) or Fly.mobileInput.D then 1 else 0) - (if Input:IsKeyDown(Enum.KeyCode.A) or Fly.mobileInput.A then 1 else 0)
        local wish = forward * z + right * x
        return if wish.Magnitude > 1 then wish.Unit else wish
    end
    local function snapshot(target)
        if not focused or not life.alive() or S.busy or cfg.fly or replay.playing() or Input:GetFocusedTextBox()
            or GuiService.MenuIsOpen or (pro and pro:GetAttribute("Phase") ~= "Play") then return nil end
        local character, r = player.Character, root()
        local model = target and target.Character
        local tr = model and model:FindFirstChild("Root")
        local id = target and target:GetAttribute(codec.ID_ATTR)
        local record = id and records[id]
        local manager = character and character:FindFirstChildOfClass("ControllerManager")
        local animator = character and Mannequin.getAnimator(character)
        if not r or r.Anchored or not isnetworkowner(r) or not tr or not manager
            or not animator or not animator.body or animator.body.active then return nil end
        local fresh = record and os.clock() - record.at <= 0.75
        local observed = if fresh then record.position else tr.Position
        local position = if fresh then record.position + record.velocity * math.clamp(now() - record.time, 0, 0.12) else tr.Position
        if model:GetAttribute("BodyState") ~= "Animated" then
            local pelvis = model:FindFirstChild("Pelvis")
            if pelvis and pelvis:IsA("BasePart") and (pelvis.Position - tr.Position).Magnitude < 15 then position = pelvis.Position end
        end
        if not codec.finite(position) then return nil end
        local forward = r.CFrame.LookVector * Vector3.new(1, 0, 1)
        if forward.Magnitude < 0.01 then forward = Vector3.xAxis end
        return {character = character, root = r, manager = manager, target = target, model = model,
            position = position, observed = observed, height = position.Y,
            speed = math.clamp(tonumber(cfg.hookSpeed) or 100, 20, 200), forward = forward.Unit,
            source = if fresh then "server" else "replica"}
    end
    local M = makeCollisionHook({clock = os.clock, arm = arm, snapshot = snapshot, movement = movement,
        exists = function(target) return target.Parent == Players end,
        begin = function(sample)
            local context = {character = sample.character, root = sample.root, manager = sample.manager,
                targetModel = sample.model, controller = sample.manager.ActiveController or sample.manager:FindFirstChild("GroundController"), mouseWasEnabled = S.mouseBall.enabled}
            if context.mouseWasEnabled then S.mouseBall.setEnabled(false)
            else S.mouseBall.releaseForAction("Player hook") end
            return context
        end,
        drive = function(context, point, velocity)
            if player.Character ~= context.character or not context.root.Parent then return end
            context.manager.ActiveController = nil
            context.root.CFrame = CFrame.new(point) * context.root.CFrame.Rotation
            context.root.AssemblyLinearVelocity = velocity
            context.root.AssemblyAngularVelocity = Vector3.zero
            context.point, context.velocity = point, velocity
        end,
        release = function(context)
            local manager = context.manager
            local controller = context.controller or (manager and manager:FindFirstChild("GroundController"))
            if manager and manager.Parent and manager.ActiveController == nil and controller
                and controller.Parent == manager and not (S.fly and S.fly.active) then manager.ActiveController = controller end
            if player.Character == context.character and context.root.Parent and isnetworkowner(context.root) then
                context.root.AssemblyLinearVelocity = Vector3.new(0, context.root.AssemblyLinearVelocity.Y, 0)
            end
            if context.mouseWasEnabled and cfg.mouseBall and life.alive() then S.mouseBall.setEnabled(true) end
        end})
    local function pointerBlocked(mouse)
        local ui = S.window and S.window.Gui
        if ui and ui.Enabled then
            local uiMouse = if ui.IgnoreGuiInset then mouse + GuiService:GetGuiInset() else mouse
            for _, item in ui:GetChildren() do
                if item:IsA("GuiObject") and item.Visible and item.BackgroundTransparency < 1 then
                    local at, size = item.AbsolutePosition, item.AbsoluteSize
                    if uiMouse.X >= at.X and uiMouse.X <= at.X + size.X and uiMouse.Y >= at.Y and uiMouse.Y <= at.Y + size.Y then return true end
                end
            end
        end
        local playerGui = player:FindFirstChildOfClass("PlayerGui")
        if playerGui then
            for _, item in playerGui:GetGuiObjectsAtPosition(mouse.X, mouse.Y) do
                if item:IsA("GuiButton") and item.Visible then return true end
            end
        end
        return false
    end
    function M.click(fromButton)
        if not M.enabled or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
        local camera = workspace.CurrentCamera
        if not camera then return end
        local inset = GuiService:GetGuiInset()
        local mouse = fromButton == true and camera.ViewportSize / 2 or Input:GetMouseLocation() - inset
        if fromButton ~= true and pointerBlocked(mouse) then return end
        local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
        local candidates, models = {}, {}
        for _, other in Players:GetPlayers() do
            local model = other.Character
            local r = model and model:FindFirstChild("Root")
            if model then models[#models + 1] = model end
            if other ~= player and r and model:GetAttribute("Team") ~= nil then
                local animator = Mannequin.getAnimator(model)
                local position = if animator and typeof(animator.visPos) == "Vector3" then animator.visPos
                    else r.Position + (if animator then animator.visualOffset or Vector3.zero else Vector3.zero)
                candidates[#candidates + 1] = {player = other, position = position}
            end
        end
        local params = RaycastParams.new()
        params.FilterType, params.FilterDescendantsInstances, params.RespectCanCollide = Enum.RaycastFilterType.Exclude, models, true
        local picked = pickClickedPlayer(candidates, ray.Origin, ray.Direction, function(origin, point)
            local hit = workspace:Raycast(origin, point - origin, params)
            return hit ~= nil and (hit.Position - point).Magnitude > 0.2
        end)
        M.select(picked and picked.player)
    end
    actions:Bind("Grab", {Bindings = {Enum.KeyCode.MouseLeftButton}, Pressed = M.click})
    actions:Bind("Release", {Bindings = {Enum.KeyCode.V}, Pressed = function() M.release() end})
    life.connect(Run.PreSimulation, function(dt)
        local ok, err = pcall(M.step, dt)
        if not ok then M.error = tostring(err); M.release("Click a player") end
    end)
    life.connect(Run.PostSimulation, function()
        local context = M.active and M.context
        if context and context.point and player.Character == context.character and context.root.Parent then
            context.root.CFrame = CFrame.new(context.point) * context.root.CFrame.Rotation
            context.root.AssemblyLinearVelocity = context.velocity
            context.root.AssemblyAngularVelocity = Vector3.zero
        end
    end)
    life.connect(Input.WindowFocusReleased, function() focused = false; M.pause("Paused") end)
    life.connect(Input.WindowFocused, function() focused = true end)
    life.onCleanup(function() M.stop(); actions:Destroy() end)
    return M
end)()
S.collisionHook = CollisionHook

end

local PokeRecovery: any = {steps = 0, calls = 0, lateWindow = module(gameModules.Dribble, "Rules").Server.LateMax}
function PokeRecovery.releaseMatches(record, release)
    return record.contactAt ~= nil and finite(record.ownId) and record.ownId > 0 and finite(release.pid)
        and release.pid > record.pid and release.by == record.ownId and not release.freshShot
        and finite(release.at) and release.at >= record.at - PokeRecovery.lateWindow and release.at <= release.now + 0.1
        and release.now <= record.at + 1.5
end
function PokeRecovery.applyCushion(record)
    if PokeRecovery.restoreCushion then PokeRecovery.restoreCushion() end
    local rules = module(gameModules.Dribble, "Rules").Poke
    local restoreBoost = life.override(rules, "TackleBoost", {0.55, 0.55})
    local restoreSpread = life.override(rules, "TackleSpread", 0)
    local restored = false
    local restore
    restore = function()
        if restored then return end
        restored = true
        restoreSpread()
        restoreBoost()
        if PokeRecovery.restoreCushion == restore then PokeRecovery.restoreCushion = nil end
    end
    PokeRecovery.restoreCushion = restore
    record.cushionBoost, record.cushionUntil = 0.55, record.at + 0.35
    return restore
end
function PokeRecovery.cushion(record)
    local restore = PokeRecovery.applyCushion(record)
    task.spawn(function()
        while life.alive() and cfg.autoPoke and not S.busy and not ownState()
            and player.Character and player.Character:GetAttribute("DribbleId") == record.ownId
            and player.Character:GetAttribute("BodyState") == "Animated"
            and Ball.getBall() == record.ball and now() < record.cushionUntil do task.wait() end
        restore()
    end)
end
function PokeRecovery.allowed(record, context)
    return record and record.releaseConfirmed and record.recoveryUntil and context.at < record.recoveryUntil
        and context.enabled and not context.busy and not context.owned and not context.keeper
        and context.animated and context.sameBall and context.pid == record.recoveryPid and context.owner <= 0
        and context.releasedBy == record.ownId and context.ownId == record.ownId and not context.freshShot
        and (context.source == "free" or context.source == "released") and context.playing
        and context.distance <= 14 and context.height <= 12
end

S.pokeRecovery = PokeRecovery

local ReplayAccess = (function()
    local M: any = {skipped = 0}
    local replay = module(client, "InstantReplay")
    local finish
    do
        local ok, candidate = pcall(debug.getupvalue, replay.stopLocal, 2)
        if ok and type(candidate) == "function" and debug.info(candidate, "n") == "finish"
            and debug.info(candidate, "s"):find("InstantReplay", 1, true) then finish = candidate end
    end
    function M.skip()
        if not life.alive() or not replay.playing() then return false end
        local ok, current = pcall(debug.getupvalue, replay.stopLocal, 1)
        if not ok or type(current) ~= "table" or current.ended or not finish then return false end
        -- Native cleanup restores the camera, hidden live models and original input actions.
        finish(current)
        M.skipped += 1
        M.lastId = current.plan and current.plan.id
        return true
    end
    if finish then
        for _, fn in ipairs(filtergc("function", {Name = "skip"}, false)) do
            if debug.info(fn, "s"):find("Client.Game.InstantReplay", 1, true) then
                local original
                local replacement = function(...)
                    if life.alive() and replay.playing() and M.skip() then return end
                    return original(...)
                end
                original = hookfunction(fn, replacement)
                life.onCleanup(function() hookfunction(fn, original) end)
                M.installed = true
                break
            end
        end
    end
    return M
end)()
S.replayAccess = ReplayAccess


Reborn.NotificationsEnabled = cfg.notifications
local okWindow, window = pcall(Reborn.CreateWindow, Reborn, {Title = "Ragdoll Soccer - " .. S.version, AutoScale = false, Size = Vector2.new(780, 570), Parent = player:WaitForChild("PlayerGui")})
if not okWindow then life.cleanup(); error(window) end
window.ToggleKey = "Right Shift"
S.window = window
S.ui = {library = "Reborn", revision = "main", tabs = {}}
life.connect(window.Gui.Destroying, function() life.cleanup() end)
local aimGui = Instance.new("ScreenGui")
aimGui.Name = "PoopAimDot"
aimGui.IgnoreGuiInset = true
aimGui.ResetOnSpawn = false
aimGui.DisplayOrder = 150
local aimDot = Instance.new("Frame")
aimDot.Name = "Dot"
aimDot.AnchorPoint = Vector2.new(0.5, 0.5)
aimDot.Position = UDim2.fromScale(0.5, 0.5)
aimDot.Size = UDim2.fromOffset(6, 6)
aimDot.BorderSizePixel = 0
aimDot.BackgroundColor3 = Color3.fromRGB(245, 247, 246)
aimDot.Active = false
aimDot.Visible = cfg.aimDot
aimDot.Parent = aimGui
local roundDot = Instance.new("UICorner")
roundDot.CornerRadius = UDim.new(1, 0)
roundDot.Parent = aimDot
local dotOutline = Instance.new("UIStroke")
dotOutline.Color = Color3.fromRGB(12, 18, 16)
dotOutline.Thickness = 1.5
dotOutline.Parent = aimDot
aimGui.Parent = player.PlayerGui
life.onCleanup(function() aimGui:Destroy() end)
notifySink = function(title, message) Reborn:Notify({Title = title, Description = message, Duration = 3}) end
do
    -- Reborn's compact icon map omits Lucide "send"; extend that map before creating the tab.
    local function mapFrom(fn)
        for index = 1, 24 do
            local ok, value = pcall(debug.getupvalue, fn, index)
            if ok and type(value) == "table" and type(rawget(value, "crosshair")) == "table" then return value end
            if ok and type(value) == "function" and debug.info(value, "n") == "icon" then
                for slot = 1, 8 do
                    local found, candidate = pcall(debug.getupvalue, value, slot)
                    if found and type(candidate) == "table" and type(rawget(candidate, "crosshair")) == "table" then return candidate end
                end
            end
        end
        return nil
    end
    local ok, addTab = pcall(debug.getupvalue, window.Tab, 1)
    local icons = ok and type(addTab) == "function" and mapFrom(addTab)
    if icons and not icons.send then life.override(icons, "send", {16898613699, 967, 857}) end
end

local function tab(name, icon)
    local result = window:Tab(name, icon)
    result:SetColumns(2)
    S.ui.tabs[#S.ui.tabs + 1] = result
    return result
end
local shootingTab = tab("Shooting", "crosshair")
local passingTab = tab("Passing", "send")
local keeperTab = tab("Keeper", "shield-check")
local playerTab = tab("Player", "user")
local visualsTab = tab("Visuals", "eye")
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
    end)(window, "RagdollSoccer")
end
local function changed(key, value)
    cfg[key] = value
    if key == "notifications" then Reborn.NotificationsEnabled = value end
    save()
end
local function toggle(section, title, key, onChange)
    local control = section:Toggle({Text = title, Flag = key, Value = cfg[key], Callback = function(value)
        changed(key, value)
        if onChange then onChange(value) end
    end})
    S.controls[key] = control
    return control
end
local function dropdown(section, title, key, options)
    local control = section:Dropdown({Text = title, Flag = key, Options = options, Value = cfg[key], Callback = function(value) changed(key, value) end})
    S.controls[key] = control
    return control
end
local function slider(section, title, key, minimum, maximum, step, onChange)
    local control = section:Slider({Text = title, Flag = key, Min = minimum, Max = maximum, Step = step, Value = cfg[key], Callback = function(value)
        changed(key, value)
        if onChange then onChange(value) end
    end})
    S.controls[key] = control
    return control
end
local shooting = shootingTab:Section("Shot")
toggle(shooting, "Shooting (F)", "shooting")
dropdown(shooting, "Shot type", "style", styles)
slider(shooting, "Power (%)", "power", 50, 108, 1)
local aiming = shootingTab:Section("Aim")
dropdown(aiming, "Aim", "corner", corners)
slider(aiming, "Spin", "spin", 0, 70, 1)
toggle(aiming, "Reduce shot spread", "assist")

local passingSection = passingTab:Section("Passing")
toggle(passingSection, "Passing (B)", "passing")
toggle(passingSection, "Auto pass", "autoPass")
dropdown(passingSection, "Pass type", "passType", {"Auto", "Ground", "Lofted"})
local passAim = passingTab:Section("Target")
toggle(passAim, "Show receiver", "passVisual")
passAim:Button({Text = "Pass now", Callback = function() Passing.fire(false) end})

local keeper = keeperTab:Section("Keeper")
toggle(keeper, "Auto GK (H)", "autoGK")
toggle(keeper, "Positioning", "gkPosition")
local keeperSession = keeperTab:Section("Session")
toggle(keeperSession, "Anti-AFK", "antiAFK")
toggle(keeperSession, "Rejoin as GK", "rejoinGK")

local movement = playerTab:Section("Movement")
toggle(movement, "Speed boost", "speedEnabled", applySpeed)
slider(movement, "Speed multiplier", "speed", 0.5, 4, 0.1, applySpeed)
toggle(movement, "Fly", "fly", function(enabled) S.collisionHook.release("Fly"); Fly.setEnabled(enabled) end)
slider(movement, "Fly speed", "flySpeed", 5, 200, 1)
toggle(movement, "Always sprint", "sprint")
toggle(movement, "No slide cooldown", "noSlideCooldown", Cooldowns.apply)
toggle(movement, "No poke cooldown", "noPokeCooldown", Cooldowns.apply)
movement:Button({Text = "Reset movement", Callback = function()
    changed("speedEnabled", false)
    changed("sprint", false)
    applySpeed()
    S.controls.speedEnabled:Set(false, false)
    S.controls.sprint:Set(false, false)
end})
local ball = playerTab:Section("Ball")
toggle(ball, "Auto poke", "autoPoke")
ball:Button({Text = "Poke", Callback = function() S.pokeCarrier(false) end})
toggle(ball, "Freeze loose ball", "freezeBall", function(enabled) if enabled then if S.controls.ballOrbit then S.controls.ballOrbit:Set(false, true) end; if S.controls.ballGlue then S.controls.ballGlue:Set(false, true) end end; Freeze.setEnabled(enabled) end)
toggle(ball, "Goal guard (both goals)", "goalGuard", GoalGuard.setEnabled)
local orbitSection = playerTab:Section("Ball control")
toggle(orbitSection, "Ball glue", "ballGlue", Glue.setEnabled)
toggle(orbitSection, "Ball orbit", "ballOrbit", Orbit.setEnabled)
slider(orbitSection, "Grab range", "ballGrabRange", 4, 32, 0.5, Orbit.applyVisual)
slider(orbitSection, "Orbit radius", "orbitRadius", 2.5, 7, 0.5, Orbit.applyVisual)
slider(orbitSection, "Orbit speed", "orbitSpeed", 4, 90, 1)
toggle(orbitSection, "Show reach", "ballHitboxVisual", Orbit.applyVisual)
local tricksSection = playerTab:Section("Tricks")
toggle(tricksSection, "Collision hook (click)", "collisionHook", S.collisionHook.setEnabled)
slider(tricksSection, "Hook speed", "hookSpeed", 20, 200, 5)
tricksSection:Button({Text = "Let go (V)", Callback = function() S.collisionHook.release() end})
toggle(tricksSection, "Mouse ball", "mouseBall", function(enabled)
    if enabled then
        S.collisionHook.release("Mouse ball")
        for _, key in {"ballOrbit", "freezeBall"} do
            if S.controls[key] then S.controls[key]:Set(false, true) end
        end
    end
    S.mouseBall.setEnabled(enabled)
end)
dropdown(tricksSection, "Move (`)", "shotMove", shotMoves)
local protectionSection = playerTab:Section("Protection")
toggle(protectionSection, "Anti ragdoll", "antiRagdoll")
toggle(protectionSection, "Anti slide", "antiSlide")
local jumping = playerTab:Section("Jump")
toggle(jumping, "Jump (Space)", "jumpEnabled")
toggle(jumping, "Infinite jump", "infiniteJump")
slider(jumping, "Jump height", "jumpHeight", 1, 60, 1)
local hitboxesSection = playerTab:Section("Player boxes")
toggle(hitboxesSection, "Player boxes", "playerHitboxes", function(value) cfg.hitboxVisuals = value; Hitboxes.apply() end)
slider(hitboxesSection, "Box size", "playerHitboxSize", 4, 50, 1, Hitboxes.apply)
toggle(ball, "Loose-ball assist", "ballExpander", Hitboxes.apply)
slider(ball, "Collection radius", "ballHitboxRadius", 1, 32, 0.5, Hitboxes.apply)
local menu = playerTab:Section("Menu")
toggle(menu, "Notifications", "notifications")
menu:Button({Text = "Save settings", Callback = function()
    local ok = save()
    notify(if ok then "Saved" else "Could not save", if ok then "Settings saved." else "Your current settings are still active.")
end})
menu:Button({Text = "Unload", Callback = function() life.cleanup() end})

local guidesSection = visualsTab:Section("Guides")
toggle(guidesSection, "Shot path", "trajectory")
toggle(guidesSection, "Ball marker", "marker")
toggle(guidesSection, "Centre dot", "aimDot", function(enabled) aimDot.Visible = enabled end)
local performance = visualsTab:Section("Performance")
toggle(performance, "FPS mode", "performance", Performance.apply)
toggle(performance, "Reduce effects", "reducePostEffects", Performance.apply)
toggle(performance, "Shadows", "keepShadows", Performance.apply)
slider(performance, "Frame limit", "fpsCap", 60, 360, 10, Performance.apply)
if retainedClosed then window:SetVisible(false) end

local function onKeyInput(key, processed)
    if processed or Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
    if key.KeyCode == Enum.KeyCode.RightShift then window:Toggle(); return end
    if key.KeyCode == Enum.KeyCode.F or key.KeyCode == Enum.KeyCode.B or key.KeyCode == Enum.KeyCode.Space
        or key.KeyCode == Enum.KeyCode.X or key.KeyCode == Enum.KeyCode.Q or key.KeyCode == Enum.KeyCode.C then
        S.collisionHook.release("Player action")
    end
    if key.KeyCode == Enum.KeyCode.Space and ReplayAccess.skip() then return end
    if key.KeyCode == Enum.KeyCode.Space and cfg.fly then return end
    if key.KeyCode == Enum.KeyCode.Space and cfg.jumpEnabled then Jump.fire(); return end
    if key.KeyCode == Enum.KeyCode.F then Orbit.suspendUntil = os.clock() + 0.9; Glue.suspendUntil = os.clock() + 0.9 end
    if key.KeyCode == Enum.KeyCode.H then
        changed("autoGK", not cfg.autoGK)
        S.controls.autoGK:Set(cfg.autoGK, false)
        return
    end
    if key.KeyCode == Enum.KeyCode.B and cfg.passing then
        S.mouseBall.releaseForAction("Pass")
        Passing.fire(false); return
    end
    if key.KeyCode == Enum.KeyCode.X or key.KeyCode == Enum.KeyCode.Q or key.KeyCode == Enum.KeyCode.C then
        S.mouseBall.releaseForAction("Player action")
    end
    if key.KeyCode == Enum.KeyCode.F and cfg.shooting then S.shoot(false) end
end
S.handleInput = onKeyInput
life.connect(Input.InputBegan, onKeyInput)
do
    local controls = playerTab:Section("Actions")
    local records = {}
    local function action(text, callback, mode, enabled)
        local visible = not enabled or enabled()
        local control = controls:Keybind({Text = text, Value = "None", Mode = mode or "Press", MobileButton = visible, MobileLabel = text, Callback = callback})
        records[#records + 1] = {control = control, enabled = enabled, previous = visible}
        return control
    end
    action("Shoot", function() onKeyInput({KeyCode = Enum.KeyCode.F}, false) end, nil, function() return cfg.shooting end)
    action("Pass", function() onKeyInput({KeyCode = Enum.KeyCode.B}, false) end, nil, function() return cfg.passing end)
    action("Trick", function()
        if ShotMove.handleKey then ShotMove.handleKey(nil, Enum.UserInputState.Begin) end
    end)
    action("Jump", function() onKeyInput({KeyCode = Enum.KeyCode.Space}, false) end)
    action("Poke", function()
        if Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
        S.collisionHook.release("Player action")
        S.mouseBall.releaseForAction("Player action")
        Cooldowns.poke()
    end, nil, function() return cfg.noPokeCooldown end)
    action("Slide", function()
        if Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return end
        S.collisionHook.release("Player action")
        S.mouseBall.releaseForAction("Player action")
        Cooldowns.slide()
    end, nil, function() return cfg.noSlideCooldown end)
    action("Grab", function() S.collisionHook.click(true) end, nil, function() return cfg.collisionHook end)
    action("Release", function() S.collisionHook.release() end, nil, function() return cfg.collisionHook end)
    for _, spec in ipairs({{"Forward","W"},{"Back","S"},{"Left","A"},{"Right","D"},{"Up","Space"},{"Down","LeftShift"}}) do
        action(spec[1], function(held) Fly.mobileInput[spec[2]] = held and (cfg.fly or cfg.collisionHook) or false end, "Hold", function()
            return cfg.fly or (cfg.collisionHook and spec[2] ~= "Space" and spec[2] ~= "LeftShift")
        end)
    end
    local elapsed = 0
    life.connect(Run.Heartbeat, function(dt)
        elapsed += dt
        if elapsed < 0.2 then return end
        elapsed = 0
        for _, record in ipairs(records) do
            local enabled = not record.enabled or record.enabled()
            if enabled ~= record.previous then record.previous = enabled;record.control:SetMobileButton(enabled) end
        end
        if not cfg.fly and not cfg.collisionHook then table.clear(Fly.mobileInput) end
    end)
    local function resetMobile() table.clear(Fly.mobileInput) end
    life.connect(Input.WindowFocusReleased, resetMobile)
    life.connect(player.CharacterRemoving, resetMobile)
end
do
    local actions = game:GetService("ContextActionService")
    local actionName = "PoopSoccerTrick"
    local function handleTrick(_, state)
        if Input:GetFocusedTextBox() or GuiService.MenuIsOpen then return Enum.ContextActionResult.Pass end
        if state == Enum.UserInputState.Begin then
            S.collisionHook.release("Trick")
            S.mouseBall.releaseForAction("Trick")
            task.spawn(ShotMove.perform, false)
        end
        return Enum.ContextActionResult.Sink
    end
    ShotMove.handleKey = handleTrick
    actions:BindActionAtPriority(actionName, handleTrick, false, 3000, Enum.KeyCode.Backquote)
    life.onCleanup(function() actions:UnbindAction(actionName) end)
end

local pokeElapsed = 0
life.connect(Run.Heartbeat, function(dt)
    pokeElapsed += dt
    if pokeElapsed < 0.05 then return end
    pokeElapsed = 0
    if cfg.autoPoke and not S.collisionHook.active then
        local ok, err = pcall(S.pokeCarrier, true)
        if not ok then S.pokeError = tostring(err) end
    end
end)
Glue.setEnabled(cfg.ballGlue)
S.mouseBall.setEnabled(cfg.mouseBall)
S.collisionHook.setEnabled(cfg.collisionHook)
save()
return S
