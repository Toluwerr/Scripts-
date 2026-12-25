local Scheduler = (function()
local Scheduler = {}
Scheduler.__index = Scheduler

function Scheduler.new(clock)
    return setmetatable({Clock = clock, Epoch = 1, Serial = 0, Active = nil, Enabled = true, Backoff = {}, Seen = {}, Stats = {Started = 0, Completed = 0, Failed = 0, Cancelled = 0}}, Scheduler)
end

function Scheduler:Acquire(candidates)
    if not self.Enabled or self.Active then return nil end
    local now = self.Clock()
    local best, bestScore
    local present = {}
    for _, action in ipairs(candidates) do
        local key = action.Key
        if type(key) == "string" then
            present[key] = true
            self.Seen[key] = self.Seen[key] or now
            local blocked = self.Backoff[key]
            if action.Ready ~= false and now >= (action.DueAt or 0) and (not blocked or now >= blocked.Until) then
                local score = (action.Priority or 0) + math.min(20, math.max(0, now - self.Seen[key]) * .1)
                if not bestScore or score > bestScore then best, bestScore = action, score end
            end
        end
    end
    for key in pairs(self.Seen) do if not present[key] then self.Seen[key] = nil end end
    for key, entry in pairs(self.Backoff) do if not present[key] and now > entry.Until + 60 then self.Backoff[key] = nil end end
    if not best then return nil end
    self.Serial += 1
    local scheduler = self
    local token = {Id = self.Serial, Epoch = self.Epoch, Key = best.Key, Started = now}
    function token:Valid()
        return scheduler.Enabled and scheduler.Epoch == self.Epoch and scheduler.Active and scheduler.Active.Token == self
    end
    self.Active = {Action = best, Token = token}
    self.Stats.Started += 1
    return best, token
end

function Scheduler:Finish(token, success, reason)
    if not self.Active or self.Active.Token ~= token or token.Epoch ~= self.Epoch then return false end
    self.Active = nil
    self.Seen[token.Key] = nil
    if success then
        self.Backoff[token.Key] = nil
        self.Stats.Completed += 1
    else
        local old = self.Backoff[token.Key]
        local count = math.min(8, (old and old.Count or 0) + 1)
        self.Backoff[token.Key] = {Count = count, Until = self.Clock() + math.min(30, .5 * 2 ^ (count - 1)), Reason = tostring(reason or "No acknowledgement")}
        self.Stats.Failed += 1
    end
    return true
end

function Scheduler:Cancel()
    self.Epoch += 1
    if self.Active then self.Stats.Cancelled += 1 end
    self.Active = nil
    table.clear(self.Seen)
end

function Scheduler:SetEnabled(enabled)
    self.Enabled = enabled == true
    if not self.Enabled then self:Cancel() end
end

return Scheduler

end)()

local Policy = (function()
local Policy = {}

function Policy.protected(item, options)
    if item.Locked then return true, "Locked" end
    if item.Limited or item.Titan or item.Special then return true, "Special" end
    if (item.Giant or 0) >= (options.KeepGiant or 100) then return true, "Giant" end
    for part in tostring(item.Mutation or "Normal"):gmatch("[^|,+;]+") do
        local mutation = part:match("^%s*(.-)%s*$")
        if mutation ~= "Normal" and mutation ~= "" and options.KeepAllMutations then return true, mutation end
        if mutation ~= "Normal" and options.KeepMutations and options.KeepMutations[mutation] then return true, mutation end
    end
    return false
end

function Policy.sellablePets(pets, capacity, options)
    local ranked = {}
    for _, pet in ipairs(pets) do ranked[#ranked + 1] = pet end
    table.sort(ranked, function(a, b)
        if (a.Income or 0) == (b.Income or 0) then return tostring(a.Id) < tostring(b.Id) end
        return (a.Income or 0) > (b.Income or 0)
    end)
    local limit = math.max(1, capacity)
    local result = {}
    if #ranked <= limit then return result end
    local floor = ranked[limit].Income or 0
    local spares = math.max(0, options.SparePets or 0)
    for index = limit + 1, #ranked do
        local pet = ranked[index]
        local keep = Policy.protected(pet, options)
        if not pet.Placed and not keep and (pet.Income or 0) < floor then
            if spares > 0 then spares -= 1 else result[#result + 1] = pet end
        end
    end
    return result
end

function Policy.bestEquipment(items, currentBonus, balance, reserve)
    local best, bestScore
    for _, item in ipairs(items) do
        local affordable = item.Owned or item.Available and item.Price and item.Price <= math.max(0, balance - (reserve or 0))
        if affordable and (item.Bonus or 0) > currentBonus and not item.RobuxOnly then
            local score = item.Bonus + (item.Owned and .000001 or 0)
            if not bestScore or score > bestScore then best, bestScore = item, score end
        end
    end
    return best
end

function Policy.bestTree(trees, context)
    local best, bestScore
    local damage = math.max(1, context.Damage)
    for _, tree in ipairs(trees) do
        if tree.State == "Standing" and not tree.Hidden and tree.Unlocked and tree.Health > 0 then
            local hits = math.ceil(tree.Health / damage)
            if hits <= context.MaxHits then
                local travel = (tree.Distance + tree.HomeDistance) / math.max(1, context.WalkSpeed)
                local seconds = math.max(.1, hits * context.Cooldown + travel + context.InteractionSeconds)
                local score = math.max(0, tree.XP or 0) / seconds
                if context.PreferredZone and tree.Zone == context.PreferredZone then score *= 1.05 end
                if not bestScore or score > bestScore then best, bestScore = tree, score end
            end
        end
    end
    return best, bestScore
end

function Policy.bestIncubator(stations, context)
    local best, bestScore
    for _, station in ipairs(stations) do
        if not station.Locked and station.Inside and (not context.Protected or not context.Protected(station)) then
            local room = math.max(0, (station.NextXP or math.huge) - (station.XP or 0))
            local distance = station.Distance or 0
            local score = room > 0 and 1000000 / (1 + distance) or 0
            if station.TierIndex < context.TargetTier then score += 100000000 - station.TierIndex end
            if not bestScore or score > bestScore then best, bestScore = station, score end
        end
    end
    return best
end

return Policy

end)()

local Adapter = (function()
local Adapter = {}
Adapter.__index = Adapter

function Adapter.new(context)
    local self = setmetatable({Context = context, Links = {}, TreeSet = {}, LastTrain = 0, LastFeed = 0, LastEquip = 0, LastHatch = 0, RemoteSerial = math.floor(os.clock() * 1000) + 100000, PendingInventory = {}, Reservations = {}, PopClaims = {}, PopGains = 0, Stats = {Requests = 0, Acknowledged = 0, Steps = 0, Multipliers = 0}}, Adapter)
    local collection = context.Collection
    for _, tree in ipairs(collection:GetTagged("FruitTree")) do self.TreeSet[tree] = true end
    self.Links[#self.Links + 1] = collection:GetInstanceAddedSignal("FruitTree"):Connect(function(tree) self.TreeSet[tree] = true end)
    self.Links[#self.Links + 1] = collection:GetInstanceRemovedSignal("FruitTree"):Connect(function(tree) self.TreeSet[tree] = nil end)
    self.Links[#self.Links + 1] = context.Remotes.Inventory.OnClientEvent:Connect(function(kind, requestId, ...)
        local pending = self.PendingInventory[requestId]
        if pending then pending.Done = true; pending.Kind = kind; pending.Values = {...} end
    end)
    local trainPop = context.Remotes:FindFirstChild("TrainPop")
    if trainPop then self.Links[#self.Links + 1] = trainPop.OnClientEvent:Connect(function(kind, gain, paid)
        if kind ~= "Show" and type(gain) == "number" and gain > 0 and not paid then self.PopGains += 1 end
    end) end
    local eggFed = context.Remotes:FindFirstChild("EggFed")
    self.FeedReceipts = setmetatable({}, {__mode = "k"})
    if eggFed then self.Links[#self.Links + 1] = eggFed.OnClientEvent:Connect(function(meal)
        if type(meal) == "table" and meal.feeder == context.Player and meal.incubator and (tonumber(meal.xp) or 0) > 0 then
            self.FeedSerial = (self.FeedSerial or 0) + 1
            self.FeedReceipts[meal.incubator] = self.FeedSerial
        end
    end) end
    self.NavigationName = "ChopGrowRoute" .. tostring(math.random(100000, 999999))
    local runService = context.RunService or game:GetService("RunService")
    runService:BindToRenderStep(self.NavigationName, Enum.RenderPriority.Input.Value + 2, function()
        local drive = self.Drive
        if not drive then return end
        if not drive.Token:Valid() or drive.Humanoid.Health <= 0 or context.Player.Character ~= drive.Character then self.Drive = nil; return end
        local delta = (drive.Point - drive.Root.Position) * Vector3.new(1, 0, 1)
        drive.Humanoid:Move(delta.Magnitude > 1 and delta.Unit or Vector3.zero, false)
    end)
    return self
end

function Adapter:IsBusy()
    if self.Context.Player:GetAttribute("TreeFilm") then return true end
    for _, module in ipairs(self.Context.BusyModules or {}) do
        for _, name in ipairs({"busy", "filming"}) do
            local fn = module[name]
            if type(fn) == "function" then local ok, value = pcall(fn); if ok and value then return true end
            elseif fn == true then return true end
        end
    end
    return false
end

function Adapter:FreeMultiplier()
    if self.Context.Player:GetAttribute("Training") ~= true or type(getconnections) ~= "function" or type(debug.getupvalues) ~= "function" then return nil end
    local gui = self.Context.Player:FindFirstChildOfClass("PlayerGui")
    local pops = gui and gui:FindFirstChild("TrainPops")
    if not pops then return nil end
    for _, button in ipairs(pops:GetDescendants()) do
        if button:IsA("GuiButton") and button.Visible and button.Interactable then
            for _, connection in ipairs(getconnections(button.Activated)) do
                if type(connection.Function) == "function" then
                    local ok, upvalues = pcall(debug.getupvalues, connection.Function)
                    if ok then for _, record in pairs(upvalues) do
                        if type(record) == "table" and record.Button == button and type(record.Id) == "number" and record.Paid == nil and record.Holder and record.Holder.Parent and not self.PopClaims[record.Id] then
                            return {Id = record.Id, Button = button, Record = record, Invoke = connection.Function}
                        end
                    end end
                end
            end
        end
    end
    return nil
end

function Adapter:HitMultiplier(token, pop)
    if not token:Valid() or not pop or pop.Record.Paid ~= nil or not pop.Button.Parent or not pop.Button.Interactable then return false, "Multiplier unavailable" end
    self.PopClaims[pop.Id] = os.clock()
    local before = self.PopGains
    local ok, why = pcall(pop.Invoke)
    if not ok then self.PopClaims[pop.Id] = nil; return false, tostring(why) end
    local accepted, reason = self:Wait(token, 1.8, function() return self.PopGains > before end)
    if accepted then self.Stats.Multipliers += 1 end
    for id, stamp in pairs(self.PopClaims) do if os.clock() - stamp > 60 then self.PopClaims[id] = nil end end
    return accepted, reason
end

function Adapter:Character()
    local character = self.Context.Player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    return character, humanoid, root
end

function Adapter:Decode(value)
    if type(value) == "table" then return value end
    if type(value) ~= "string" or value == "" then return {} end
    local ok, result = pcall(self.Context.Http.JSONDecode, self.Context.Http, value)
    return ok and type(result) == "table" and result or {}
end

function Adapter:Cash()
    local wallet = self.Context.Player:FindFirstChild("Wallet")
    local value = wallet and wallet:FindFirstChild("Cash")
    return value and value.Value or 0
end

function Adapter:Position(instance)
    if not instance then return nil end
    if instance:IsA("Attachment") then return instance.WorldPosition end
    if instance:IsA("BasePart") then return instance.Position end
    if instance:IsA("Model") then return instance:GetPivot().Position end
    return instance.Parent and self:Position(instance.Parent) or nil
end

function Adapter:Wait(token, seconds, predicate)
    local deadline = os.clock() + seconds
    repeat
        if not token:Valid() then return false, "Cancelled" end
        local character, humanoid = self:Character()
        if not character or not humanoid or humanoid.Health <= 0 then return false, "Respawning" end
        if predicate and predicate() then self.Stats.Acknowledged += 1; return true end
        task.wait(.08)
    until os.clock() >= deadline
    if not predicate then return token:Valid() end
    return false, "No server acknowledgement"
end

function Adapter:Equip(token, tool)
    local character, humanoid = self:Character()
    if not character or not humanoid or not tool or not tool.Parent or not token:Valid() then return false end
    if tool.Parent == character then return true end
    humanoid:EquipTool(tool)
    return self:Wait(token, 1.2, function() return tool.Parent == character end)
end

function Adapter:Fire(token, name, ...)
    if not token:Valid() then return false, "Cancelled" end
    local remote = self.Context.Remotes:FindFirstChild(name)
    if not remote or not remote:IsA("RemoteEvent") then return false, "Action unavailable" end
    self.Stats.Requests += 1
    remote:FireServer(...)
    return true
end

function Adapter:Invoke(token, name, ...)
    if not token:Valid() then return false, "Cancelled" end
    local remote = self.Context.Remotes:FindFirstChild(name)
    if not remote or not remote:IsA("RemoteFunction") then return false, "Action unavailable" end
    if self.Invoking then return false, "Waiting for server response" end
    self.Stats.Requests += 1
    local arguments = table.pack(...)
    local pending = {}
    self.Invoking = pending
    task.spawn(function()
        pending.Ok, pending.Result, pending.Reason = pcall(remote.InvokeServer, remote, table.unpack(arguments, 1, arguments.n))
        pending.Done = true
        if self.Invoking == pending then self.Invoking = nil end
    end)
    local waited, why = self:Wait(token, 12, function() return pending.Done end)
    if not waited then return false, why end
    local ok, result, reason = pending.Ok, pending.Result, pending.Reason
    if not token:Valid() then return false, "Cancelled" end
    if not ok then return false, tostring(result) end
    if name == "Garden" and arguments[1] == "HoldBegin" and result == nil then return true, nil, result end
    return result == true or result == "Done" or type(result) == "table", reason, result
end

function Adapter:Prompt(token, prompt, accepted)
    if not prompt or not prompt.Parent or not prompt:IsA("ProximityPrompt") then return false, "Prompt disappeared" end
    local point = self:Position(prompt.Parent)
    if not point then return false, "Missing interaction position" end
    local reach = prompt.Name == "EggPrompt" and math.max(2, math.min(6, prompt.MaxActivationDistance - 2)) or math.max(2, prompt.MaxActivationDistance - 1.5)
    local moved, why = self:Move(token, point, reach, accepted)
    if not moved then return false, why end
    if accepted and accepted() then return true end
    if not token:Valid() or not prompt.Parent or not prompt.Enabled then return false, "Interaction unavailable" end
    if prompt.HoldDuration < .01 and type(fireproximityprompt) == "function" then fireproximityprompt(prompt); return true end
    self.HoldingPrompt = prompt
    prompt:InputHoldBegin()
    local held = self:Wait(token, prompt.HoldDuration + .12)
    if prompt.Parent then prompt:InputHoldEnd() end
    self.HoldingPrompt = nil
    if not held then return false, "Cancelled" end
    if accepted then
        self:Wait(token, .25, accepted)
        if accepted() then return true end
    end
    if token:Valid() and type(fireproximityprompt) == "function" then fireproximityprompt(prompt) end
    return true
end

function Adapter:Move(token, point, reach, accepted)
    reach = reach or 3
    local character, humanoid, root = self:Character()
    if not root or not token:Valid() then return false, "Character unavailable" end
    local function distance() return ((root.Position - point) * Vector3.new(1, 0, 1)).Magnitude end
    local function stop(ok, why) self.Drive = nil; humanoid:Move(Vector3.zero, false); humanoid:MoveTo(root.Position); return ok, why end
    local function arrived() return accepted and accepted() or distance() <= reach end
    if arrived() then return true end
    if self.Context.FastTravel and self.Context.FastTravel() and os.clock() >= (self.TeleportBackoff or 0) then
        self.Drive = nil
        humanoid:Move(Vector3.zero, false)
        local height = math.max(2.5, humanoid.HipHeight + root.Size.Y * .5)
        local goal = point + Vector3.new(0, height, 0)
        character:PivotTo(CFrame.new(goal) * root.CFrame.Rotation)
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        if not self:Wait(token, .45) then return stop(false, "Cancelled") end
        if arrived() then return stop(true) end
        self.TeleportBackoff = os.clock() + 8
    end
    local remaining = math.clamp(distance() / math.max(8, humanoid.WalkSpeed) * 2 + 5, 5, 45)
    local deadline = os.clock() + remaining
    local attempts = 0
    while token:Valid() and os.clock() < deadline and attempts < 3 do
        attempts += 1
        local route = self.Context.Pathfinding:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 5})
        local ok = pcall(route.ComputeAsync, route, root.Position, point)
        if not token:Valid() then return stop(false, "Cancelled") end
        local waypoints = ok and route.Status == Enum.PathStatus.Success and route:GetWaypoints() or {{Position = point}}
        local blocked = false
        for _, waypoint in ipairs(waypoints) do
            if arrived() then return stop(true) end
            if not token:Valid() or humanoid.Health <= 0 or self.Context.Player.Character ~= character then return stop(false, "Character changed") end
            if waypoint.Action == Enum.PathWaypointAction.Jump then humanoid.Jump = true end
            humanoid:MoveTo(waypoint.Position)
            self.Drive = {Token = token, Character = character, Humanoid = humanoid, Root = root, Point = waypoint.Position}
            local last = root.Position
            local changedAt, started = os.clock(), os.clock()
            while token:Valid() and os.clock() < deadline do
                if arrived() then return stop(true) end
                if ((root.Position - waypoint.Position) * Vector3.new(1, 0, 1)).Magnitude < 3 then break end
                if (root.Position - last).Magnitude > .5 then last, changedAt = root.Position, os.clock() end
                if os.clock() - changedAt > 1.4 or os.clock() - started > 7 then blocked = true; break end
                task.wait(.1)
            end
            self.Stats.Steps += 1
            if blocked then break end
        end
        if not blocked and arrived() then return stop(true) end
        task.wait(.1)
    end
    return stop(false, token:Valid() and "Route blocked" or "Cancelled")
end

function Adapter:ToolItem(tool, placed)
    local cfg, registry = self.Context.Config, self.Context.Registry
    local attributes = tool:GetAttributes()
    local pet = attributes.PetId ~= nil
    local id = pet and attributes.PetId or attributes.EggId
    if not id then return nil end
    local species = attributes.PetSpecies or attributes.Species
    local mutation = attributes.PetMutation or attributes.EggMutation or attributes.Mutation or "Normal"
    local giant = attributes.PetGiant or attributes.EggGiant or attributes.Giant or 0
    local tier = attributes.PetTier or attributes.EggTier or attributes.Tier
    local special = species and ((registry.isTitan and registry.isTitan(species)) or (registry.isGen2 and registry.isGen2(species)) or (cfg.isGiantEggPet and cfg.isGiantEggPet(species)))
    return {Id = tostring(id), Tool = tool, Kind = pet and "Pet" or "Egg", Species = species, Mutation = mutation, Giant = giant,
        Tier = tier, Income = attributes.PetIncome or attributes.Income or 0, Locked = attributes.Locked == true,
        Placed = placed == true, Special = special == true, Limited = species and self.Context.Limited and self.Context.Limited.find(species) ~= nil or false}
end

function Adapter:Snapshot()
    local player, cfg = self.Context.Player, self.Context.Config
    local character, humanoid, root = self:Character()
    local plot = self.Context.Zones.plotOf(player)
    if not character or not humanoid or humanoid.Health <= 0 or not root or not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then return nil end
    local frame = self.Context.Zones.frameOf(plot)
    local home = frame and frame.cframe.Position or root.Position
    local state = {Character = character, Humanoid = humanoid, Root = root, Plot = plot, Frame = frame, Home = home, Here = root.Position, HomeDistance = (root.Position - home).Magnitude, Cash = self:Cash(), Points = player:GetAttribute("TimePoints") or 0,
        Force = player:GetAttribute("Force") or 1, AxeBonus = player:GetAttribute("AxeBonus") or 1, AxeLevel = player:GetAttribute("AxeLevel") or 0,
        MountBonus = player:GetAttribute("MountBonus") or 1, TrainingLevel = player:GetAttribute("TrainingLevel") or 1,
        Pets = {}, Eggs = {}, Fruits = {}, Tools = {}, Stations = {}, Trees = {}, Ground = {}, ReadyEggs = {}, PenEggs = self:Decode(player:GetAttribute("PenEggs")),
        Capacity = player:GetAttribute("PenLimit") or cfg.PenPetLimit, ServerNow = workspace:GetServerTimeNow(), PetMap = {}, EggMap = {}, Upgrades = {}, Gear = {Axes = {}, Mounts = {}, Trails = {}}}
    local backpack = player:FindFirstChildOfClass("Backpack")
    for _, container in ipairs({backpack, character}) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    state.Tools[#state.Tools + 1] = tool
                    local item = self:ToolItem(tool, false)
                    if item and item.Kind == "Pet" then state.Pets[#state.Pets + 1] = item; state.PetMap[item.Id] = item
                    elseif item then state.Eggs[#state.Eggs + 1] = item; state.EggMap[item.Id] = item end
                    local fruit = tool:GetAttribute("Fruit")
                    if type(fruit) == "string" then
                        local record = {Tool = tool, Name = fruit, Mutation = tool:GetAttribute("Mutation") or "Normal", Giant = tool:GetAttribute("Giant") or 0, Locked = tool:GetAttribute("Locked") == true}
                        state.Fruits[#state.Fruits + 1] = record
                        if container == character then state.HeldFruit = record end
                    end
                    if self.Context.Collection:HasTag(tool, "EggGameAxe") then state.Axe = tool end
                    if container == character then state.Held = item end
                end
            end
        end
    end
    state.Carrying = not not player:GetAttribute("CarriedFruit")
    state.CarryingGift = not not player:GetAttribute("CarriedGift")
    local pets = plot:FindFirstChild("Pets")
    if pets then
        for _, model in ipairs(pets:GetChildren()) do
            local attributes = model:GetAttributes()
            if attributes.PetId and not state.PetMap[tostring(attributes.PetId)] then
                local copy = {Id = tostring(attributes.PetId), Model = model, Placed = true, Kind = "Pet", Species = attributes.Species, Tier = attributes.Tier,
                    Income = attributes.Income or 0, Mutation = attributes.Mutation or "Normal", Giant = attributes.Giant or 0, Locked = attributes.Locked == true}
                state.Pets[#state.Pets + 1] = copy
                state.PetMap[copy.Id] = copy
            end
        end
    end
    local penEggs = plot:FindFirstChild("Eggs")
    if penEggs then
        for _, model in ipairs(penEggs:GetChildren()) do
            local id = model:GetAttribute("EggId")
            if id and model:GetAttribute("Ready") == true then
                state.ReadyEggs[#state.ReadyEggs + 1] = {Id = tostring(id), Model = model, Kind = "Egg", Mutation = model:GetAttribute("Mutation") or "Normal", Giant = model:GetAttribute("Giant") or 0, Locked = model:GetAttribute("Locked") == true}
            end
        end
    end
    local incubators = plot:FindFirstChild("Incubators")
    if incubators then
        for _, model in ipairs(incubators:GetChildren()) do
            local slot = model:GetAttribute("Slot")
            if model.Name:match("^Incubator%d+$") and type(slot) == "number" then
                local tier = model:GetAttribute("EggTier") or "Orchard"
                state.Stations[#state.Stations + 1] = {Model = model, Slot = slot, Locked = model:GetAttribute("Locked") == true, Inside = model:GetAttribute("EggInside") == true,
                    Tier = tier, TierIndex = cfg.eggIndex(tier), XP = model:GetAttribute("EggXP") or 0, Mutation = model:GetAttribute("EggMutation") or "Normal", Giant = model:GetAttribute("EggGiant") or 0,
                    Prompt = model:FindFirstChild("EggPrompt", true), Position = self:Position(model), Distance = (self:Position(model) - root.Position).Magnitude}
            end
        end
    end
    local ground = workspace:FindFirstChild("GroundFruits")
    if ground then
        for _, model in ipairs(ground:GetChildren()) do
            local owner = model:GetAttribute("OwnerUserId") or model:GetAttribute("FelledBy")
            if not owner or owner == player.UserId then
                local position = self:Position(model)
                local name = model:GetAttribute("Fruit")
                local definition = type(name) == "string" and cfg.fruit(name)
                if position then state.Ground[#state.Ground + 1] = {Id = model:GetAttribute("FruitUid") or tostring(model), Model = model, Name = name, Position = position, Prompt = model:FindFirstChildWhichIsA("ProximityPrompt", true), Price = model:GetAttribute("Price") or 0, XP = model:GetAttribute("XP") or definition and definition.XP or 0, Distance = (position - root.Position).Magnitude, Zone = definition and definition.Zone} end
            end
        end
    end
    local treeConfig = self.Context.Trees
    for model in pairs(self.TreeSet) do
        if model.Parent then
            local attributes = model:GetAttributes()
            local position = self:Position(model)
            local zone = tonumber(attributes.Zone) or 1
            local definition = treeConfig.Zones[zone]
            if position and definition then
                local fruit = cfg.fruit(attributes.Fruit or definition.Fruit)
                state.Trees[#state.Trees + 1] = {Model = model, Id = attributes.TreeId or tostring(model), State = attributes.State,
                    Zone = zone, Hidden = attributes.RescueHidden, Health = tonumber(attributes.Health) or definition.Health,
                    Position = position, Radius = attributes.TrunkRadius or 2, Mutation = attributes.Mutation or "Normal", Giant = attributes.Giant or 0,
                    XP = fruit and fruit.XP or 0, Distance = (position - root.Position).Magnitude, HomeDistance = (position - home).Magnitude,
                    Unlocked = state.Force >= treeConfig.recommendedForce(zone)}
            end
        end
    end
    local base = plot:FindFirstChild("Base")
    local training = base and base:FindFirstChild("Training")
    state.TrainingSpot = training and training:FindFirstChild("TrainingSpot")
    if self.Context.Guide and frame then state.PenSpot = self.Context.Guide.penSpot(frame) end
    local function sign(model, kind)
        if not model then return end
        local price = model:GetAttribute("Price")
        if type(price) == "number" and price >= 0 then
            local item = {Model = model, Kind = kind, Price = price, Level = model:GetAttribute("Level") or 0, Slot = model:GetAttribute("Slot"), Unlock = model:GetAttribute("Unlock") == true, Locked = model:GetAttribute("Locked") == true, Position = self:Position(model), Name = model:GetAttribute("Kind")}
            state.Upgrades[#state.Upgrades + 1] = item
        end
    end
    sign(training and training:FindFirstChild("TrainingSign"), "Training")
    if incubators then
        sign(incubators:FindFirstChild("PenSign"), "Pen")
        for _, station in ipairs(state.Stations) do sign(incubators:FindFirstChild("UpgradeSign" .. station.Slot) or station.Model:FindFirstChild("UpgradeSign" .. station.Slot), "Incubator") end
    end
    local garden = base and base:FindFirstChild("Garden")
    if garden then
        sign(garden:FindFirstChild("SignSpeed"), "Garden")
        sign(garden:FindFirstChild("SignLuck"), "Garden")
        state.GardenPrompt = garden:FindFirstChild("GardenPrompt", true)
    end
    local axes = cfg.Axes
    if axes then
        for index, definition in ipairs(axes.List) do state.Gear.Axes[#state.Gear.Axes + 1] = {Id = index, Bonus = definition.Bonus, Price = definition.Price, Owned = index <= state.AxeLevel, Available = index == state.AxeLevel + 1} end
        local owned = "," .. tostring(player:GetAttribute("AxeSpecials") or "") .. ","
        for key, definition in pairs(axes.Special or {}) do
            if owned:find("," .. key .. ",", 1, true) then state.Gear.Axes[#state.Gear.Axes + 1] = {Id = key, Bonus = definition.Bonus, Owned = true, Special = true} end
        end
    end
    local mounts = self.Context.Mounts
    if mounts then
        local owned = "," .. tostring(player:GetAttribute("MountsOwned") or "") .. ","
        local sale = "," .. tostring(self.Context.Remotes.MountShop:GetAttribute("OnSale") or "") .. ","
        for _, definition in ipairs(mounts.List) do
            state.Gear.Mounts[#state.Gear.Mounts + 1] = {Id = definition.Key, Bonus = definition.Bonus, Price = mounts.shopPrice(definition.Key), Owned = owned:find("," .. definition.Key .. ",", 1, true) ~= nil, Available = definition.Source == "Shop" and sale:find("," .. definition.Key .. ",", 1, true) ~= nil, RobuxOnly = definition.Source ~= "Shop" and not owned:find("," .. definition.Key .. ",", 1, true)}
        end
    end
    if self.Context.Shared then
        local owned = self:Decode(player:GetAttribute("Trails"))
        local look = player:GetAttribute("TrailLook")
        state.TrailBonus = 1
        for _, definition in ipairs(self.Context.Shared.Trails or {}) do
            local has = owned[definition.Key] == true or table.find(owned, definition.Key) ~= nil
            if definition.Key == look then state.TrailBonus = 1 + (definition.Boost or 0) end
            state.Gear.Trails[#state.Gear.Trails + 1] = {Id = definition.Key, Bonus = 1 + (definition.Boost or 0), Price = definition.Price, Owned = has, Available = type(definition.Price) == "number" and definition.Price > 0}
        end
    end
    state.Quests = self:Decode(player:GetAttribute("Quests"))
    state.IndexFound = self:Decode(player:GetAttribute("IndexFound"))
    state.IndexClaimed = self:Decode(player:GetAttribute("IndexClaimed"))
    state.IndexGroups = {}
    local found, claimed, skins = {}, {}, {}
    local function toSet(source, target)
        for key, value in pairs(source) do if type(value) == "string" then target[value] = true elseif value == true then target[key] = true end end
    end
    toSet(state.IndexFound, found)
    toSet(state.IndexClaimed, claimed)
    toSet(self:Decode(player:GetAttribute("BaseSkinsUnlocked")), skins)
    local function group(key, members)
        if #members == 0 then return end
        for _, species in ipairs(members) do if not found[species] then return end end
        local skin = cfg.BaseSkins and cfg.BaseSkins.HatchBonus and cfg.BaseSkins.HatchBonus[key]
        if not claimed[key] or skin and not skins[key] then state.IndexGroups[#state.IndexGroups + 1] = key end
    end
    for key, members in pairs(cfg.PetPools or {}) do group(key, members) end
    if self.Context.Registry.zones and self.Context.Registry.zonePets and self.Context.Registry.indexKey then
        for _, zone in ipairs(self.Context.Registry.zones()) do group(self.Context.Registry.indexKey(zone), self.Context.Registry.zonePets(zone)) end
    end
    state.DailyNext = player:GetAttribute("DailyNext")
    state.PlayTime = player:GetAttribute("PlayTime") or 0
    return state
end

function Adapter:Cleanup()
    self.Drive = nil
    if self.AFKHeld then pcall(function() game:GetService("VirtualUser"):Button2Up(Vector2.zero, self.AFKHeld) end); self.AFKHeld = nil end
    if self.AFKKeyHeld and type(keyrelease) == "function" then pcall(keyrelease, 0x7E); self.AFKKeyHeld = nil end
    if self.HoldingPrompt and self.HoldingPrompt.Parent then pcall(self.HoldingPrompt.InputHoldEnd, self.HoldingPrompt) end
    self.HoldingPrompt = nil
    local _, humanoid = self:Character()
    if humanoid then humanoid:Move(Vector3.zero, false); local root = humanoid.RootPart; if root then humanoid:MoveTo(root.Position) end end
end

function Adapter:Destroy()
    self:Cleanup()
    for _, link in ipairs(self.Links) do link:Disconnect() end
    (self.Context.RunService or game:GetService("RunService")):UnbindFromRenderStep(self.NavigationName)
    table.clear(self.PendingInventory)
end

return Adapter

end)()

local Planner = (function()
local Planner = {}
Planner.__index = Planner

function Planner.new(policy, clock)
    return setmetatable({Policy = policy, Clock = clock, Next = {}, LastTree = nil}, Planner)
end

function Planner:Enabled(config, feature)
    return config.Master or config[feature]
end

function Planner:BlockedKey(key)
    local blocked = self.Backoff and self.Backoff[key]
    return blocked and blocked.Until > self.Clock()
end

function Planner:Build(state, config, context)
    local actions, policy, now = {}, self.Policy, self.Clock()
    if not state then return actions end
    local function add(kind, key, priority, fields)
        local item = fields or {}
        item.Kind, item.Key, item.Priority, item.DueAt = kind, key, priority, self.Next[key] or 0
        actions[#actions + 1] = item
    end
    local harvest, eggs = self:Enabled(config, "Harvest"), self:Enabled(config, "EggCare")
    local roster, gear = self:Enabled(config, "Pets"), self:Enabled(config, "Equipment")
    local train, rewards = self:Enabled(config, "Training"), self:Enabled(config, "Rewards")
    local protect = config.Protection
    local spend = math.max(0, state.Cash - config.CashReserve)
    local mutations = function(item) return policy.protected(item, protect) end
    if eggs or roster then
        local keepers = {}
        for _, list in ipairs({state.Pets, state.Eggs}) do for _, item in ipairs(list) do if item.Tool and not item.Locked and mutations(item) then keepers[#keepers + 1] = item end end end
        if #keepers > 0 then add("Lock", "protect-inventory", 1200, {Items = keepers}) end
    end
    if state.Carrying or state.CarryingGift then
        if harvest or eggs then add("Return", "return-fruit", 1100) end
        return actions
    end
    if eggs and #state.Fruits > 0 then
        local station = policy.bestIncubator(state.Stations, {TargetTier = 28})
        local fruit
        for _, item in ipairs(state.Fruits) do if not item.Locked and not item.Tool:GetAttribute("GiantEggId") then fruit = item; break end end
        if station and fruit then add("Feed", "feed-" .. station.Slot, 1050, {Station = station, Fruit = fruit}) end
    end
    if eggs then
        for _, egg in ipairs(state.ReadyEggs) do if not egg.Locked then add("Hatch", "hatch-" .. egg.Id, 1000, {Egg = egg}) end end
        local count = 0
        for _ in pairs(state.PenEggs) do count += 1 end
        if count < (context.Config.PenEggsMax or 4) then
            for _, egg in ipairs(state.Eggs) do if not mutations(egg) then add("Place", "place-" .. egg.Id, 990, {Item = egg}) end end
            if #state.Eggs == 0 then
                local target = tonumber(config.EggTarget)
                if not target then
                    target = 1
                    for _, tree in ipairs(state.Trees) do
                        local damage = math.max(1, state.Force)
                        if tree.Unlocked and not tree.Hidden and tree.Health / damage <= config.MaxTreeHits then target = math.max(target, tree.Zone) end
                    end
                end
                for _, station in ipairs(state.Stations) do
                    if station.Inside and not station.Locked and not mutations(station) and station.TierIndex >= target then add("Take", "take-" .. station.Slot, 950, {Station = station}) end
                end
            end
        end
    end
    if roster then
        local ranked, placed, needs = {}, {}, false
        for _, pet in ipairs(state.Pets) do ranked[#ranked + 1] = pet; if pet.Placed then placed[pet.Id] = true end end
        table.sort(ranked, function(a,b) return a.Income > b.Income end)
        for index = 1, math.min(state.Capacity, #ranked) do if not placed[ranked[index].Id] and not ranked[index].Locked then needs = true end end
        if needs then add("EquipPets", "equip-pets", 930) end
        if config.SellSurplus and not needs then
            local sell = policy.sellablePets(state.Pets, state.Capacity, protect)
            if #sell > 0 then add("Sell", "sell-surplus", 900, {Items = sell}) end
        end
    end
    if gear then
        local axe = policy.bestEquipment(state.Gear.Axes, state.AxeBonus, state.Points, config.PointReserve)
        local mount = policy.bestEquipment(state.Gear.Mounts, state.MountBonus, state.Cash, config.CashReserve)
        local trail = policy.bestEquipment(state.Gear.Trails, state.TrailBonus or 1, state.Cash, config.CashReserve)
        if axe then add("Axe", "axe-" .. tostring(axe.Id), 840, {Item = axe}) end
        if mount then add("Mount", "mount-" .. mount.Id, 835, {Item = mount}) end
        if trail then add("Trail", "trail-" .. trail.Id, 830, {Item = trail}) end
    end
    if self:Enabled(config, "Upgrades") then
        for _, item in ipairs(state.Upgrades) do
            local useful = item.Kind ~= "Pen" or #state.Pets >= state.Capacity
            local available = item.Kind ~= "Garden" and item.Price <= spend or item.Kind == "Garden" and not item.Locked and item.Price <= math.max(0, state.Points - config.PointReserve)
            if available and useful then add("Upgrade", "upgrade-" .. item.Kind .. "-" .. tostring(item.Slot or item.Name or ""), item.Kind == "Training" and 880 or item.Kind == "Incubator" and 870 or 810, {Upgrade = item}) end
        end
    end
    if rewards then
        for _, quest in ipairs(state.Quests) do if quest.done == true then add("Quest", "quest-" .. tostring(quest.id), 925, {Id = quest.id}) end end
        for _, group in ipairs(state.IndexGroups or {}) do add("Index", "index-" .. tostring(group), 920, {Id = group}) end
        if type(state.DailyNext) == "number" and state.DailyNext <= state.ServerNow and state.PlayTime >= 600 then add("Daily", "daily", 915) end
        if state.GardenPrompt and state.GardenPrompt:GetAttribute("Usable") == true and state.GardenPrompt.Enabled then add("Garden", "garden-collect", 910, {Prompt = state.GardenPrompt}) end
    end
    if train and (not harvest or (state.HomeDistance or math.huge) < 100 or #state.Trees == 0) then add("Train", "train", 600) end
    if harvest and #state.Fruits == 0 and #state.Eggs == 0 then
        local ground, score
        for _, fruit in ipairs(state.Ground) do
            if fruit.Prompt and fruit.Prompt.Enabled and fruit.Price <= spend and fruit.Name ~= context.GiantFruit and not self:BlockedKey("fruit-" .. tostring(fruit.Id or fruit.Model)) then
                local value = fruit.XP / math.max(1, (fruit.Distance + (fruit.Position - state.Home).Magnitude) / math.max(1, state.Humanoid.WalkSpeed) + 2)
                if not score or value > score then ground, score = fruit, value end
            end
        end
        local available = {}
        for _, tree in ipairs(state.Trees) do if not self:BlockedKey("chop-" .. tostring(tree.Id)) then available[#available + 1] = tree end end
        local tree, treeScore = policy.bestTree(available, {Damage = math.max(1,state.Force), MaxHits = config.MaxTreeHits, WalkSpeed = state.Humanoid.WalkSpeed, Cooldown = context.Trees.HitCooldown, InteractionSeconds = 2, PreferredZone = self.LastTree and self.LastTree.Zone})
        if ground and (not treeScore or score > treeScore * .8) then add("Collect", "fruit-" .. tostring(ground.Id or ground.Model), 580, {Fruit = ground})
        elseif tree then add("Chop", "chop-" .. tostring(tree.Id), 570, {Tree = tree}) end
    end
    return actions
end

function Planner:Complete(action, success)
    if success then
        local delay = action.Kind == "Train" and 20 or action.Kind == "Chop" and .1 or action.Kind == "EquipPets" and 2 or action.Kind == "Daily" and 60 or action.Kind == "Index" and 5 or .5
        self.Next[action.Key] = self.Clock() + delay
        if action.Kind == "Chop" then self.LastTree = action.Tree end
    end
    local now = self.Clock()
    for key, stamp in pairs(self.Next) do if stamp < now - 120 then self.Next[key] = nil end end
end

return Planner

end)()

local Actions = (function()
local Actions = {}
Actions.__index = Actions

function Actions.new(adapter, policy, getConfig)
    return setmetatable({Adapter = adapter, Policy = policy, GetConfig = getConfig}, Actions)
end

function Actions:Run(action, token)
    local a, policy, config = self.Adapter, self.Policy, self.GetConfig()
    local state = a:Snapshot()
    if not state or not token:Valid() then return false, "Character unavailable" end
    local player, cfg = a.Context.Player, a.Context.Config
    local function acknowledged(seconds, predicate) return a:Wait(token, seconds, predicate) end
    local function own(model) return model and model.Parent and model:IsDescendantOf(state.Plot) and state.Plot:GetAttribute("OwnerUserId") == player.UserId end
    local function canSpend(price, points) return type(price) == "number" and price >= 0 and price <= (points and (player:GetAttribute("TimePoints") or 0) - config.PointReserve or a:Cash() - config.CashReserve) end
    if action.Kind == "KeepAwake" then
        if not a.VirtualAwakeUnavailable then
            local virtualUser = game:GetService("VirtualUser")
            local camera = workspace.CurrentCamera
            local frame = camera and camera.CFrame or CFrame.identity
            local ok = pcall(function()
                virtualUser:CaptureController()
                a.AFKHeld = frame
                virtualUser:Button2Down(Vector2.zero, frame)
                a:Wait(token, .12)
                virtualUser:Button2Up(Vector2.zero, frame)
                a.AFKHeld = nil
            end)
            if ok and token:Valid() then a.LastAwake = os.clock(); return true end
            a.VirtualAwakeUnavailable = true
            a:Cleanup()
        end
        if type(keypress) ~= "function" or type(keyrelease) ~= "function" then return false, "Idle input unavailable" end
        if type(isrbxactive) == "function" and not isrbxactive() then return false, "Roblox is not focused" end
        local received = false
        local link = game:GetService("UserInputService").InputBegan:Connect(function(input) if input.KeyCode == Enum.KeyCode.F15 then received = true end end)
        a.AFKKeyHeld = true
        keypress(0x7E)
        a:Wait(token, .12)
        keyrelease(0x7E)
        a.AFKKeyHeld = nil
        local ok, why = acknowledged(1, function() return received end)
        link:Disconnect()
        if ok then a.LastAwake = os.clock() end
        return ok, why
    end
    if action.Kind == "Multiplier" then return a:HitMultiplier(token, action.Pop) end
    if action.Kind == "Lock" then
        local payload = {pets = {}, eggs = {}, fruits = {}}
        local items = {}
        for _, item in ipairs(action.Items) do
            if #items >= 50 then break end
            if item.Tool and item.Tool.Parent and not item.Tool:GetAttribute("Locked") and policy.protected(item, config.Protection) then
                local key = item.Kind == "Pet" and "pets" or "eggs"
                payload[key][#payload[key] + 1] = item.Id
                items[#items + 1] = item
            end
        end
        if #items == 0 then return true end
        a.RemoteSerial += 1
        local id = a.RemoteSerial
        local pending = {}
        a.PendingInventory[id] = pending
        a:Fire(token, "Inventory", "lock", id, payload, true)
        local ok, why = acknowledged(12, function() return pending.Done end)
        a.PendingInventory[id] = nil
        if not ok then return false, why end
        return pending.Kind == "lockSet", pending.Kind
    elseif action.Kind == "Return" then
        local moved, why = a:Move(token, state.Home, 8)
        if not moved then return false, why end
        return acknowledged(4, function() return not player:GetAttribute("CarriedFruit") and not player:GetAttribute("CarriedGift") end)
    elseif action.Kind == "Feed" then
        local station, fruit = action.Station, action.Fruit
        if not own(station.Model) or station.Model:GetAttribute("Locked") or not fruit.Tool.Parent or fruit.Tool:GetAttribute("Locked") then return false, "Feed target changed" end
        if not a:Equip(token, fruit.Tool) then return false, "Fruit unavailable" end
        if not a:Wait(token, .25) then return false, "Cancelled" end
        local ready, readyReason = acknowledged(1, function() return station.Prompt and station.Prompt.Parent and station.Prompt.Enabled and station.Prompt.ActionText:sub(1, 5) == "Feed " and station.Prompt.HoldDuration < .1 end)
        if not ready then return false, readyReason end
        local fed = a.FeedReceipts[station.Model] or 0
        local done, why = a:Prompt(token, station.Prompt)
        if not done then return false, why end
        local accepted, reason = acknowledged(12, function() return not fruit.Tool:IsDescendantOf(player.Backpack) and not fruit.Tool:IsDescendantOf(player.Character) or (a.FeedReceipts[station.Model] or 0) > fed end)
        if not accepted then return false, reason end
        a.LastFeed = os.clock()
        a:Wait(token, 18, function() return not a:IsBusy() end)
        return true
    elseif action.Kind == "Take" then
        local station = action.Station
        if not own(station.Model) or station.Model:GetAttribute("Locked") or policy.protected({Mutation = station.Model:GetAttribute("EggMutation"), Giant = station.Model:GetAttribute("EggGiant")}, config.Protection) then return false, "Egg protected" end
        if #state.Eggs >= cfg.inventoryMax(player, "Eggs") then return false, "Egg inventory full" end
        state.Humanoid:UnequipTools()
        if not a:Wait(token, math.max(0, cfg.TakeEggAfterFeed - (os.clock() - a.LastFeed)) + .15) then return false, "Cancelled" end
        local ids = state.EggMap
        local function acquired()
            for _, container in ipairs({player.Backpack, player.Character}) do
                for _, tool in ipairs(container:GetChildren()) do local id = tool:IsA("Tool") and tool:GetAttribute("EggId"); if id and not ids[tostring(id)] then return true end end
            end
            return false
        end
        local done, why = a:Prompt(token, station.Prompt, acquired)
        if not done then return false, why end
        return acknowledged(4, acquired)
    elseif action.Kind == "Place" then
        local item = action.Item
        local currentItem = item.Tool and item.Tool.Parent and a:ToolItem(item.Tool, false)
        if not currentItem or policy.protected(currentItem, config.Protection) then return false, "Item protected or missing" end
        if not state.PenSpot then return false, "Pen unavailable" end
        local moved, why = a:Move(token, state.PenSpot, 4)
        if not moved then return false, why end
        if not a.Context.Zones.isInPen(state.Plot, select(3, a:Character()).Position) then return false, "Outside own pen" end
        if not a:Equip(token, item.Tool) then return false, "Item unavailable" end
        item.Tool:Activate()
        return acknowledged(4, function()
            if item.Tool.Parent then return false end
            local current = a:Decode(player:GetAttribute(item.Kind == "Pet" and "PenPets" or "PenEggs"))
            for _, entry in pairs(current) do if tostring(entry.Id or entry.id) == item.Id then return true end end
            return false
        end)
    elseif action.Kind == "Hatch" then
        local egg = action.Egg
        if not own(egg.Model) or egg.Model:GetAttribute("Ready") ~= true or egg.Model:GetAttribute("Locked") == true then return false, "Egg not ready" end
        local before = player:GetAttribute("PenEggs")
        if cfg.inventoryRoom(player, "Pets") <= 0 then return false, "Pet inventory full" end
        a:Fire(token, "HatchEgg", egg.Id)
        local ok, why = acknowledged(5, function()
            if player:GetAttribute("PenEggs") == before then return false end
            for _, item in pairs(a:Decode(player:GetAttribute("PenEggs"))) do if tostring(item.Id) == egg.Id then return false end end
            return true
        end)
        if not ok then return false, why end
        a.LastHatch = os.clock()
        a:Wait(token, 18, function() return not a:IsBusy() and os.clock() - a.LastHatch >= .5 end)
        return true
    elseif action.Kind == "EquipPets" then
        local before = player:GetAttribute("PenPets")
        a:Fire(token, "EquipBestPets")
        return acknowledged(4, function() return player:GetAttribute("PenPets") ~= before end)
    elseif action.Kind == "Sell" then
        local approved = policy.sellablePets(state.Pets, state.Capacity, config.Protection)
        local ids, map = {}, {}
        for _, item in ipairs(approved) do map[item.Id] = true end
        for _, item in ipairs(action.Items) do if map[item.Id] and #ids < 50 then ids[#ids + 1] = item.Id end end
        if #ids == 0 then return false, "Roster changed" end
        a:Fire(token, "SellPets", ids)
        return acknowledged(5, function()
            local current = a:Snapshot()
            if not current then return false end
            for _, id in ipairs(ids) do if current.PetMap[id] then return false end end
            return true
        end)
    elseif action.Kind == "Axe" then
        local item = action.Item
        if not item.Owned and not canSpend(item.Price, true) then return false, "Points reserved" end
        local ok, why = a:Invoke(token, "AxeShop", item.Special and "EquipSpecial" or item.Owned and "Equip" or "Buy", item.Id)
        if not ok then return false, why end
        return acknowledged(3, function() return (player:GetAttribute("AxeBonus") or 1) >= item.Bonus end)
    elseif action.Kind == "Mount" then
        local item = action.Item
        if item.RobuxOnly or not item.Owned and not canSpend(item.Price) then return false, "Mount unavailable" end
        local ok, why = a:Invoke(token, "MountShop", item.Owned and "Equip" or "Buy", item.Id)
        if not ok then return false, why end
        if not item.Owned then a:Invoke(token, "MountShop", "Equip", item.Id) end
        return acknowledged(3, function() return (player:GetAttribute("MountBonus") or 1) >= item.Bonus end)
    elseif action.Kind == "Trail" then
        local item = action.Item
        if not item.Owned then
            if not canSpend(item.Price) then return false, "Cash reserved" end
            a:Fire(token, "Trail", "buy", item.Id)
            local ok, why = acknowledged(3, function() local owned = a:Decode(player:GetAttribute("Trails")); return owned[item.Id] == true or table.find(owned, item.Id) ~= nil end)
            if not ok then return false, why end
        end
        a:Fire(token, "Trail", "wear", item.Id)
        return acknowledged(3, function() return player:GetAttribute("TrailLook") == item.Id end)
    elseif action.Kind == "Upgrade" then
        local item = action.Upgrade
        if not own(item.Model) or not canSpend(item.Model:GetAttribute("Price"), item.Kind == "Garden") then return false, "Upgrade changed" end
        local moved, why = a:Move(token, item.Position, item.Kind == "Garden" and 18 or 8)
        if not moved then return false, why end
        local before, locked = item.Model:GetAttribute("Level"), item.Model:GetAttribute("Locked")
        if item.Kind == "Garden" then
            local nextLevel = item.Level + 1
            local ok, reason = a:Invoke(token, "Garden", "HoldBegin", item.Unlock and "Unlock" or item.Name, nextLevel)
            if not ok then return false, reason end
            if not a:Wait(token, 1.1) then return false, "Cancelled" end
            a:Invoke(token, "Garden", item.Unlock and "Unlock" or "Upgrade", item.Name, nextLevel)
        elseif item.Kind == "Training" then a:Fire(token, "TrainUpgrade")
        elseif item.Kind == "Pen" then a:Fire(token, "UpgradePen")
        else a:Fire(token, "UpgradeIncubator", item.Slot) end
        return acknowledged(4, function() return not item.Model.Parent or item.Model:GetAttribute("Level") ~= before or item.Model:GetAttribute("Locked") ~= locked or item.Kind == "Garden" and item.Unlock and player:GetAttribute("GardenUnlocked") == true end)
    elseif action.Kind == "Train" then
        if not state.TrainingSpot then return false, "Training spot unavailable" end
        if state.Axe then a:Equip(token, state.Axe) end
        local moved, why = a:Move(token, state.TrainingSpot.Position, 3.8)
        if not moved and player:GetAttribute("Training") ~= true then return false, why end
        local started = os.clock()
        local force = player:GetAttribute("Force") or 0
        while token:Valid() and os.clock() - started < config.TrainSeconds do
            if a:IsBusy() then break end
            local pop = a:FreeMultiplier()
            if pop then a:HitMultiplier(token, pop) end
            if state.Axe and state.Axe.Parent == state.Character then state.Axe:Activate() end
            if not a:Wait(token, a.Context.Trees.HitCooldown) then return false, "Cancelled" end
        end
        local gained = (player:GetAttribute("Force") or 0) > force
        if gained then return true end
        return false, "Training not acknowledged"
    elseif action.Kind == "Collect" or action.Kind == "Garden" then
        local fruit = action.Fruit
        local prompt = fruit and fruit.Prompt or action.Prompt
        if fruit and not canSpend(fruit.Price) then return false, "Cash reserved" end
        local before = player:GetAttribute("CarriedFruit")
        local fruits = #state.Fruits
        local function picked()
            if player:GetAttribute("CarriedFruit") ~= before then return true end
            return cfg.inventoryCount(player, "Fruits") > fruits
        end
        local ok, why = a:Prompt(token, prompt, picked)
        if not ok and not picked() then return false, why end
        return acknowledged(4, picked)
    elseif action.Kind == "Chop" then
        local tree = action.Tree
        if not tree.Model.Parent or tree.Model:GetAttribute("State") ~= "Standing" or not state.Axe then return false, "Tree unavailable" end
        local offset = (state.Here - tree.Position) * Vector3.new(1, 0, 1)
        if offset.Magnitude < .1 then offset = Vector3.new(1,0,0) end
        local point = tree.Position + offset.Unit * math.max(3, tree.Radius + 2)
        local moved, why = a:Move(token, point, 3)
        if not moved then return false, why end
        if not a:Equip(token, state.Axe) then return false, "Axe unavailable" end
        local health = tree.Model:GetAttribute("Health") or 0
        local started = os.clock()
        repeat
            local _, _, root = a:Character()
            if not root or (root.Position - tree.Position).Magnitude > a.Context.Trees.Reach + tree.Radius then return false, "Tree out of reach" end
            a:Fire(token, "TreeChop", tree.Model)
            if not a:Wait(token, a.Context.Trees.HitCooldown + .025) then return false, "Cancelled" end
        until not token:Valid() or not tree.Model.Parent or tree.Model:GetAttribute("State") ~= "Standing" or os.clock() - started > 7
        local damaged = not tree.Model.Parent or tree.Model:GetAttribute("State") ~= "Standing" or (tree.Model:GetAttribute("Health") or health) < health
        if damaged then return true end
        return false, "Tree damage not acknowledged"
    elseif action.Kind == "Quest" then
        local before = player:GetAttribute("Quests")
        a:Fire(token, "ClaimQuest", action.Id)
        return acknowledged(3, function() return player:GetAttribute("Quests") ~= before end)
    elseif action.Kind == "Index" then
        local before = player:GetAttribute("IndexClaimed")
        a:Fire(token, "ClaimIndex", action.Id)
        return acknowledged(3, function() return player:GetAttribute("IndexClaimed") ~= before end)
    elseif action.Kind == "Daily" then
        return a:Invoke(token, "Daily", "claim")
    end
    return false, "Unknown action"
end

return Actions

end)()
local backgroundTab = (function()
return function(owner, profile)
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

end)()
assert(game.PlaceId == 86473586185495, "Open Chop a Tree and Grow an Egg")
local env = getgenv()
local previous = env.ChopGrow
local saved = previous and previous.Config
if previous and previous.Unload then previous.Unload() end
if env.ChopGrowAdapterTest then env.ChopGrowAdapterTest:Destroy(); env.ChopGrowAdapterTest = nil end
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local gameFolder = Storage:WaitForChild("EggGame", 15)
assert(gameFolder, "Game is still loading")
local function module(folder, name)
    local object = folder:WaitForChild(name, 10)
    assert(object and object:IsA("ModuleScript"), name .. " unavailable")
    return require(object)
end
local cfg = module(gameFolder, "Config")
local client = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client", 15)
assert(client, "Client is still loading")
local controllers = client:WaitForChild("Controllers")
local Config = {Master = false, AntiAFK = true, Teleport = true, Harvest = false, EggCare = false, Pets = false, Equipment = false, Training = false, Rewards = false, Upgrades = false, SellSurplus = true, KeepMutations = true, KeepGiant = 100, SparePets = 0, CashReserve = 0, PointReserve = 0, EggTarget = "Automatic", MaxTreeHits = 80, TrainSeconds = 8}
local settingsPath = "chop-grow-" .. tostring(LocalPlayer.UserId) .. ".json"
if not saved and type(readfile) == "function" and type(isfile) == "function" then
    local ok, value = pcall(function() return isfile(settingsPath) and Http:JSONDecode(readfile(settingsPath)) end)
    if ok and type(value) == "table" then saved = value end
end
if type(saved) == "table" then for key, value in pairs(Config) do if type(saved[key]) == type(value) then Config[key] = saved[key] end end end
local function number(value, fallback, low, high)
    value = tonumber(value)
    if not value or value ~= value or math.abs(value) == math.huge then return fallback end
    return math.clamp(value, low, high)
end
Config.CashReserve = number(Config.CashReserve, 0, 0, 1e100)
Config.PointReserve = number(Config.PointReserve, 0, 0, 1e12)
Config.KeepGiant = number(Config.KeepGiant, 100, 1, 10000)
Config.SparePets = number(Config.SparePets, 0, 0, 10)
Config.MaxTreeHits = number(Config.MaxTreeHits, 80, 1, 200)
Config.TrainSeconds = number(Config.TrainSeconds, 8, 3, 30)
local function protection()
    local keep = {}
    if Config.KeepMutations then for _, mutation in pairs(cfg.Mutations) do if mutation.Name and mutation.Name ~= "Normal" then keep[mutation.Name] = true end end end
    Config.Protection = {KeepMutations = keep, KeepAllMutations = Config.KeepMutations, KeepGiant = Config.KeepGiant, SparePets = Config.SparePets}
end
protection()
local function save()
    if type(writefile) ~= "function" then return end
    local values = {}
    for key, value in pairs(Config) do if type(value) ~= "table" then values[key] = value end end
    pcall(function() writefile(settingsPath, Http:JSONEncode(values)) end)
end
local context = {Player = LocalPlayer, Config = cfg, Trees = module(gameFolder, "Trees"), Zones = module(gameFolder, "Zones"), Mounts = module(gameFolder, "Mounts"), Registry = module(gameFolder, "PetRegistry"), Shared = module(Storage.Shared, "Config"), Limited = module(Storage.Shared, "Limited"), Guide = module(controllers, "Guide"), Http = Http, Pathfinding = game:GetService("PathfindingService"), Collection = game:GetService("CollectionService"), RunService = game:GetService("RunService"), Remotes = gameFolder:WaitForChild("Remotes"), BusyModules = {}}
context.GiantFruit = context.Shared.GiantEgg.Fruit.Name
context.FastTravel = function() return Config.Teleport end
for _, name in ipairs({"EggFeed", "HatchReveal", "GiantEggShow"}) do
    local object = controllers:FindFirstChild(name)
    if object then local ok, value = pcall(require, object); if ok then context.BusyModules[#context.BusyModules + 1] = value end end
end
local adapter = Adapter.new(context)
local scheduler = Scheduler.new(os.clock)
local planner = Planner.new(Policy, os.clock)
planner.Backoff = scheduler.Backoff
local actions = Actions.new(adapter, Policy, function() return Config end)
local Running = true
local Window
local controls, links = {}, {}
local runtime = {Build = "1.0", Config = Config, Adapter = adapter, Scheduler = scheduler, Planner = planner, Actions = actions, Controls = controls, Status = "Paused", History = {}, Errors = 0}
env.ChopGrow = runtime
local function identity() if type(setthreadidentity) == "function" then setthreadidentity(8) end end
local function setText(name, value) identity(); if Running and controls[name] then controls[name]:Set(tostring(value)) end end
local function status(value) runtime.Status = value; setText("Activity", value) end
local function changed()
    scheduler:Cancel()
    adapter:Cleanup()
    protection()
    save()
end
local function unload(reason)
    if not Running then return end
    if runtime.TemporaryTargetPrevious then Config.EggTarget = runtime.TemporaryTargetPrevious; runtime.TemporaryTargetPrevious = nil end
    Running = false
    scheduler:SetEnabled(false)
    adapter:Destroy()
    for _, link in ipairs(links) do link:Disconnect() end
    if Window then pcall(Window.Destroy, Window) end
    if env.ChopGrow == runtime then env.ChopGrow = nil end
    env.ChopGrowLastStop = {Reason = type(reason) == "string" and reason or "Unloaded", At = os.clock()}
end
runtime.Unload = unload
runtime.Refresh = changed
if type(STATE) == "table" and type(STATE.onCleanup) == "function" then STATE.onCleanup(function() unload("Reloaded") end) end
links[#links + 1] = LocalPlayer.CharacterRemoving:Connect(function() scheduler:Cancel(); adapter:Cleanup() end)
links[#links + 1] = LocalPlayer.Idled:Connect(function() runtime.KeepAwake = true end)
local Reborn = loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)))()
identity()
Window = Reborn:CreateWindow({Title = "Chop & Grow", Size = Vector2.new(530, 395), AutoScale = true, ToggleKey = "Right Shift"})
runtime.Window = Window
local function toggle(section, text, key)
    local control = section:Toggle({Text = text, Value = Config[key], Callback = function(value) Config[key] = value; changed() end})
    controls[key] = control
    return control
end
local farm = Window:Tab("Farm", "trees")
farm:SetColumns(2)
local run = farm:Section("Run")
toggle(run, "Auto farm", "Master")
toggle(run, "Anti-AFK", "AntiAFK")
run:Button({Text = "Stop all", Callback = function()
    for _, key in ipairs({"Master", "Harvest", "EggCare", "Pets", "Equipment", "Training", "Rewards", "Upgrades"}) do Config[key] = false; if controls[key] then controls[key]:Set(false) end end
    changed()
end})
controls.Activity = run:Paragraph("Paused")
controls.Result = run:Paragraph("")
local harvest = farm:Section("Harvest")
toggle(harvest, "Gather fruit", "Harvest")
toggle(harvest, "Teleport travel", "Teleport")
harvest:Slider({Text = "Hits per tree", Min = 5, Max = 200, Step = 5, Value = Config.MaxTreeHits, Callback = function(value) Config.MaxTreeHits = value; changed() end})
controls.Force = harvest:Paragraph("")
controls.Income = harvest:Paragraph("")
local eggs = Window:Tab("Eggs & pets", "egg")
eggs:SetColumns(2)
local eggSection = eggs:Section("Eggs")
toggle(eggSection, "Raise & hatch", "EggCare")
local eggNames, targets = {"Automatic"}, {Automatic = "Automatic"}
local currentName = "Automatic"
for index, definition in ipairs(cfg.Eggs) do
    eggNames[#eggNames + 1] = definition.Name
    targets[definition.Name] = tostring(index)
    if Config.EggTarget == tostring(index) then currentName = definition.Name end
end
eggSection:Dropdown({Text = "Take at", Options = eggNames, Value = currentName, Callback = function(value) Config.EggTarget = targets[value] or "Automatic"; changed() end})
toggle(eggSection, "Keep mutations", "KeepMutations")
local pets = eggs:Section("Pets")
toggle(pets, "Manage roster", "Pets")
toggle(pets, "Sell weaker surplus", "SellSurplus")
pets:Slider({Text = "Keep giant size", Min = 25, Max = 500, Step = 25, Value = Config.KeepGiant, Callback = function(value) Config.KeepGiant = value; changed() end})
pets:Slider({Text = "Spare pets", Min = 0, Max = 10, Step = 1, Value = Config.SparePets, Callback = function(value) Config.SparePets = value; changed() end})
local progress = Window:Tab("Progress", "trending-up")
progress:SetColumns(2)
local improve = progress:Section("Improve")
toggle(improve, "Buy & equip gear", "Equipment")
toggle(improve, "Upgrade base", "Upgrades")
toggle(improve, "Train force", "Training")
improve:Slider({Text = "Training visit", Min = 3, Max = 30, Step = 1, Value = Config.TrainSeconds, Suffix = " s", Callback = function(value) Config.TrainSeconds = value; changed() end})
local budget = progress:Section("Rewards & budget")
toggle(budget, "Collect rewards", "Rewards")
budget:Input({Text = "Cash reserve", Value = tostring(Config.CashReserve), Callback = function(value) Config.CashReserve = number(value, Config.CashReserve, 0, 1e100); changed() end})
budget:Input({Text = "Point reserve", Value = tostring(Config.PointReserve), Callback = function(value) Config.PointReserve = number(value, Config.PointReserve, 0, 1e12); changed() end})
budget:Button({Text = "Unload", Callback = unload})
backgroundTab(Window, "ChopGrow")
local labels = {KeepAwake = "Staying connected", Multiplier = "Training", Lock = "Protecting inventory", Return = "Bringing fruit home", Feed = "Feeding egg", Take = "Taking egg", Place = "Placing egg", Hatch = "Hatching egg", EquipPets = "Equipping pets", Sell = "Selling surplus", Axe = "Upgrading axe", Mount = "Equipping mount", Trail = "Equipping trail", Upgrade = "Upgrading base", Train = "Training", Collect = "Collecting fruit", Chop = "Chopping tree", Quest = "Collecting quest reward", Index = "Collecting index reward", Daily = "Collecting daily gift", Garden = "Collecting garden fruit"}
local function anyEnabled()
    for _, key in ipairs({"Master", "AntiAFK", "Harvest", "EggCare", "Pets", "Equipment", "Training", "Rewards", "Upgrades"}) do if Config[key] then return true end end
    return false
end
task.spawn(function()
    while Running do
        local enabled = anyEnabled()
        if not enabled then status("Paused")
        elseif adapter.Invoking then status("Waiting for server")
        elseif adapter:IsBusy() then status("Waiting for reveal")
        else
            local ok, result = pcall(function()
                local snapshotStart = os.clock()
                local state = adapter:Snapshot()
                runtime.SnapshotSeconds = os.clock() - snapshotStart
                if not state then status("Waiting for character"); return end
                runtime.SnapshotAt = os.clock()
                setText("Force", "Force | " .. cfg.formatNumber(state.Force))
                setText("Income", "Pets | " .. tostring(#state.Pets) .. " / " .. tostring(state.Capacity))
                local candidates = planner:Build(state, Config, context)
                if Config.AntiAFK and (runtime.KeepAwake or os.clock() - (adapter.LastAwake or 0) >= 60) then candidates[#candidates + 1] = {Kind = "KeepAwake", Key = "keep-awake", Priority = 1400} end
                if planner:Enabled(Config, "Training") then
                    local pop = adapter:FreeMultiplier()
                    if pop then candidates[#candidates + 1] = {Kind = "Multiplier", Key = "multiplier-" .. tostring(pop.Id), Priority = 1300, Pop = pop} end
                end
                local action, token = scheduler:Acquire(candidates)
                if not action then status("Waiting for next task"); return end
                status(labels[action.Kind] or "Working")
                local worked, success, reason = pcall(actions.Run, actions, action, token)
                if not worked then runtime.Errors += 1; reason = tostring(success); success = false end
                if scheduler:Finish(token, success, reason) then
                    planner:Complete(action, success)
                    if success and action.Kind == "KeepAwake" then runtime.KeepAwake = false end
                    runtime.History[#runtime.History + 1] = {Kind = action.Kind, Key = action.Key, Success = success == true, Reason = reason, At = os.clock()}
                    if #runtime.History > 80 then table.remove(runtime.History, 1) end
                    setText("Result", success and "" or tostring(reason or "Action unavailable"))
                end
                adapter:Cleanup()
            end)
            if not ok then
                runtime.Errors += 1
                runtime.LastError = tostring(result)
                scheduler:Cancel()
                adapter:Cleanup()
                status("Retrying")
                setText("Result", tostring(result))
            end
        end
        task.wait(enabled and .25 or .8)
    end
end)

