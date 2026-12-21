local Catalog = (function()
local Catalog = {}
Catalog.__index = Catalog

function Catalog.new(onYield)
    local self = setmetatable({entries = {}, foodEntries = {}, byName = {}, templates = {}, geometry = {}, properties = {}, count = 0, scanning = false, foodStops = {}, connections = {}, yield = onYield or task.wait},Catalog)
    local folder = game:GetService("ReplicatedStorage"):WaitForChild("ServerSettings"):WaitForChild("ItemModels")
    for _, groupName in ipairs({"Default","Dynamic"}) do
        local group = folder:FindFirstChild(groupName)
        if group then
            for _, model in ipairs(group:GetChildren()) do
                if model:IsA("Model") then self.templates[model.Name] = model end
            end
        end
    end
    local itemModule = game:GetService("ReplicatedStorage"):WaitForChild("Modules"):WaitForChild("Item")
    local ok, item = pcall(require,itemModule)
    assert(ok and type(item) == "table","Item data is unavailable")
    self.itemModule = item
    local objects=workspace:FindFirstChild("GameObjects")
    local physical=objects and objects:FindFirstChild("Physical")
    local map=physical and physical:FindFirstChild("Map")
    local floor=map and map:FindFirstChild("Floor")
    if floor then
        for _,plot in ipairs(floor:GetChildren()) do
            local key=plot.Name:lower()
            if key:find("caf") or key:find("food") or key:find("snack") or key:find("restaurant") or key:find("kitchen") or key:find("lemonade") then table.insert(self.foodStops,plot) end
        end
    end
    return self
end

function Catalog:position(model)
    if not model or not model.Parent then return nil end
    if model.PrimaryPart then return model:GetPivot().Position end
    local value = model:GetAttribute("LastPosition")
    if typeof(value) == "Vector3" then return value.Magnitude>.01 and value or nil end
    if typeof(value) == "CFrame" then return value.Position.Magnitude>.01 and value.Position or nil end
    return nil
end

function Catalog:food(name)
    local cached = self.properties[name]
    if cached ~= nil then return cached end
    local data = self.itemModule.get(name)
    local properties = data and data.Properties
    local isFood = properties and properties.Inventory == true and properties.Consumable == true or false
    self.properties[name] = isFood
    return isFood
end

function Catalog:shape(name)
    if self.geometry[name] then return self.geometry[name] end
    local template = self.templates[name]
    if not template then return nil end
    local box,size = template:GetBoundingBox()
    local geometry = {size = size, offset = template:GetPivot():ToObjectSpace(box), template = template}
    self.geometry[name] = geometry
    return geometry
end

function Catalog:add(model)
    if self.entries[model] or not model:IsA("Model") then return end
    local physical = workspace:FindFirstChild("GameObjects")
    physical = physical and physical:FindFirstChild("Physical")
    if not physical or not model:IsDescendantOf(physical) then return end
    local position = self:position(model)
    if not position then return end
    local entry = {model = model, name = model.Name, id = model:GetAttribute("GlobalId") or model:GetAttribute("LocalId"), food = self:food(model.Name)}
    self.entries[model] = entry
    if entry.food then self.foodEntries[model]=entry end
    if not self.byName[entry.name] then self.byName[entry.name] = {} end
    table.insert(self.byName[entry.name],entry)
    self.count += 1
end

function Catalog:remove(model)
    local entry = self.entries[model]
    if not entry then return end
    self.entries[model] = nil
    self.foodEntries[model] = nil
    local list=self.byName[entry.name]
    local index=list and table.find(list,entry)
    if index then table.remove(list,index) end
    entry.removed = true
    self.count -= 1
end

function Catalog:scan(alive)
    if self.scanning then return false end
    self.scanning = true
    local collection = game:GetService("CollectionService")
    local all = collection:GetTagged("Item")
    for index,model in ipairs(all) do
        if alive and not alive() then self.scanning = false; return false end
        self:add(model)
        if index % 192 == 0 then self.yield() end
    end
    if #self.connections == 0 then
        table.insert(self.connections,collection:GetInstanceAddedSignal("Item"):Connect(function(model) self:add(model) end))
        table.insert(self.connections,collection:GetInstanceRemovedSignal("Item"):Connect(function(model) self:remove(model) end))
    end
    self.scanning = false
    return true
end

function Catalog:refreshFood()
    local objects=workspace:FindFirstChild("GameObjects")
    local physical=objects and objects:FindFirstChild("Physical")
    local items=physical and physical:FindFirstChild("Items")
    if items then for _,model in ipairs(items:GetChildren()) do self:add(model) end end
end

function Catalog:available(entry,excluded)
    local model = entry.model
    return not entry.removed and model.Parent ~= nil and model:GetAttribute("Busy") ~= true and not (excluded and excluded[model])
end

function Catalog:countName(name,excluded)
    local count = 0
    for _,entry in ipairs(self.byName[name] or {}) do if self:available(entry,excluded) then count += 1 end end
    return count
end

function Catalog:nearest(name,origin,excluded,foodOnly)
    local best, distance = nil,math.huge
    local function consider(entry)
        if foodOnly and not entry.food or not self:available(entry,excluded) then return end
        local position = self:position(entry.model)
        if position then
            local d = (position-origin).Magnitude
            if d < distance then best,distance = entry,d end
        end
    end
    if name then
        for _,entry in ipairs(self.byName[name] or {}) do consider(entry) end
    else
        for _,entry in pairs(foodOnly and self.foodEntries or self.entries) do consider(entry) end
    end
    return best,distance
end

function Catalog:reserve(manifest,origin,excluded)
    local reserved,missing,used = {},{},{}
    if excluded then for model in pairs(excluded) do used[model] = true end end
    for _, slot in ipairs(manifest.slots) do
        local entry = self:nearest(slot.name,origin,used,false)
        if entry then reserved[slot.id] = entry.model; used[entry.model] = true else missing[slot.name] = (missing[slot.name] or 0)+1 end
    end
    return reserved,missing
end

function Catalog:destroy()
    for _,connection in ipairs(self.connections) do connection:Disconnect() end
    table.clear(self.connections)
    table.clear(self.entries)
    table.clear(self.foodEntries)
    table.clear(self.byName)
end

return Catalog

end)()
local Planner = (function()
local Planner = {}
Planner.Types = {"House","Sky base","Fort","Watchtower","Platform"}
Planner.Complexities = {"Simple","Standard","Complex"}

function Planner.create(catalog,kind,complexity,height)
    local rank = table.find(Planner.Complexities,complexity) or 2
    assert(table.find(Planner.Types,kind),"Unknown base type")
    local plan = {kind=kind,complexity=complexity,slots={},materials={},width=0,depth=0,height=0,rank=rank}
    local pallet = assert(catalog:shape("Pallet"),"Pallet template unavailable")
    local ladder = assert(catalog:shape("Ladder"),"Ladder template unavailable")
    local px,py,pz = pallet.size.X,pallet.size.Y,pallet.size.Z
    local sx,sz=px-.04,pz-.04
    local nx,nz = 3,rank==1 and 2 or 3
    if rank==3 then nx,nz=5,4 end
    if kind=="Platform" then nx,nz=rank+1,rank+1 end
    if kind=="Watchtower" then nx,nz=2,2 end
    if kind=="Sky base" then nx,nz=rank==3 and 3 or 2,rank==3 and 3 or 2 end
    plan.width,plan.depth=(nx-1)*sx+px,(nz-1)*sz+pz
    local function add(name,center,rotation,stage,structural)
        local shape=assert(catalog:shape(name),"Missing template: "..name)
        local id=#plan.slots+1
        local box=CFrame.new(center)*(rotation or CFrame.identity)
        local slot={id=id,name=name,box=box,pivot=box*shape.offset:Inverse(),size=shape.size,stage=stage or "Build",structural=structural==true}
        table.insert(plan.slots,slot)
        plan.materials[name]=(plan.materials[name] or 0)+1
        local extent=math.abs(box.RightVector.Y)*shape.size.X/2+math.abs(box.UpVector.Y)*shape.size.Y/2+math.abs(box.LookVector.Y)*shape.size.Z/2
        plan.height=math.max(plan.height,center.Y+extent)
        return slot
    end
    local function flatFloor(bottom,stage)
        for row=1,nz do
            for column=1,nx do
                add("Pallet",Vector3.new((column-(nx+1)/2)*sx,bottom+py/2,(row-(nz+1)/2)*sz),nil,stage,true)
            end
        end
    end
    local elevation=.025
    local elevated=kind=="Sky base" or kind=="Watchtower"
    if elevated then
        local wanted=height or (rank==1 and 20 or rank==2 and 32 or 52)
        if kind=="Watchtower" then wanted=rank==1 and 12 or rank==2 and 24 or 36 end
        local step=ladder.size.Y-.08
        local levels=math.max(1,math.ceil((wanted-py)/step))
        local corners={}
        for _,x in ipairs({-1,1}) do
            for _,z in ipairs({-1,1}) do table.insert(corners,Vector3.new(x*(nx-1)*sx/2,0,z*(nz-1)*sz/2)) end
        end
        for _,point in ipairs(corners) do add("Pallet",point+Vector3.new(0,py/2+.025,0),nil,"Footings",true) end
        for level=1,levels do
            local bottom=py-.075+(level-1)*step
            for index,point in ipairs(corners) do
                add("Ladder",point+Vector3.new(0,bottom+ladder.size.Y/2,0),CFrame.Angles(0,index%2==0 and math.pi/2 or 0,0),"Scaffold",true)
            end
        end
        elevation=py-.075+levels*step-.04
        plan.scaffoldLevels=levels
        local access=Vector3.new(0,0,-plan.depth/2-1.8)
        add("Pallet",access+Vector3.new(0,py/2+.025,0),nil,"Access footing",true)
        local accessLevels=math.ceil((elevation+py+2-py)/step)
        for level=1,accessLevels do
            add("Ladder",access+Vector3.new(0,py-.075+(level-1)*step+ladder.size.Y/2,0),nil,"Access",true)
        end
    end
    flatFloor(elevation,"Floor")
    local floorTop=elevation+py
    plan.floorTop=floorTop
    plan.storage=Vector3.new(-plan.width/2+3,floorTop+.35,plan.depth/2-3)
    local function perimeter(opening)
        local front=-plan.depth/2+py/2
        local back=plan.depth/2-py/2
        local middle=(nx+1)/2
        for column=1,nx do
            local x=(column-middle)*sx
            add("Pallet",Vector3.new(x,floorTop+pz/2-.035,back),CFrame.Angles(math.pi/2,0,0),"Walls",true)
            if not opening or column~=middle then
                add("Pallet",Vector3.new(x,floorTop+pz/2-.035,front),CFrame.Angles(math.pi/2,0,0),"Walls",true)
            end
        end
        for row=1,nz do
            local z=(row-(nz+1)/2)*sz
            for _,side in ipairs({-1,1}) do
                add("Pallet",Vector3.new(side*(plan.width-py)/2,floorTop+px/2-.035,z),CFrame.Angles(0,0,math.pi/2),"Walls",true)
            end
        end
        if opening then
            local door=assert(catalog:shape("Door"))
            local shelf=assert(catalog:shape("Modern Shelf"))
            add("Door",Vector3.new(0,floorTop+door.size.Y/2-.035,front),nil,"Entrance",false)
            for _,side in ipairs({-1,1}) do
                add("Modern Shelf",Vector3.new(side*(door.size.X/2+shelf.size.X/2-.1),floorTop+shelf.size.Y/2-.035,-plan.depth/2+shelf.size.Z/2),nil,"Entrance",false)
            end
        end
    end
    local function roof()
        local bottom=floorTop+px-.08
        flatFloor(bottom,"Roof")
        return bottom+py
    end
    local function furnishings(minimal)
        local bed=catalog:shape("Blue Bed")
        local lamp=catalog:shape("Table Lamp")
        local tableShape=catalog:shape("Kitchen Table")
        if bed then add("Blue Bed",Vector3.new(plan.width/2-bed.size.X/2-1.5,floorTop+bed.size.Y/2-.025,plan.depth/2-bed.size.Z/2-1),nil,"Furniture",false) end
        if not minimal and tableShape then
            add("Kitchen Table",Vector3.new(-plan.width/2+tableShape.size.X/2+2,floorTop+tableShape.size.Y/2-.025,0),nil,"Furniture",false)
            if lamp then add("Table Lamp",Vector3.new(-plan.width/2+tableShape.size.X/2+2,floorTop+tableShape.size.Y+lamp.size.Y/2-.055,0),nil,"Lights",false) end
            if rank>=2 then
                local chair=catalog:shape("Chair")
                if chair then for _,side in ipairs({-1,1}) do add("Chair",Vector3.new(-plan.width/2+tableShape.size.X/2+2,floorTop+chair.size.Y/2-.025,side*(tableShape.size.Z/2+1.5)),CFrame.Angles(0,side==1 and math.pi or 0,0),"Furniture",false) end end
            end
        elseif lamp then add("Table Lamp",Vector3.new(-plan.width/2+2,floorTop+lamp.size.Y/2-.025,-plan.depth/2+2),nil,"Lights",false) end
        if rank>=2 then
            local shelf=catalog:shape("Modern Shelf")
            if shelf then add("Modern Shelf",Vector3.new(-plan.width/2+shelf.size.X/2+1,floorTop+shelf.size.Y/2-.025,plan.depth/2-shelf.size.Z/2-.8),CFrame.Angles(0,math.pi,0),"Storage",false) end
        end
    end
    local function rails()
        local rail=catalog:shape("Wall Shelf")
        if not rail then return end
        local width,depth=plan.width-2,plan.depth-2
        local railsX=math.max(1,math.ceil(width/rail.size.X))
        local railsZ=math.max(1,math.ceil(depth/rail.size.X))
        local postName="Ladder"
        local post=assert(catalog:shape(postName),"Rail supports unavailable")
        for _,x in ipairs({-1,1}) do
            for _,z in ipairs({-1,1}) do
                add(postName,Vector3.new(x*(plan.width/2-.8),floorTop+post.size.Y/2-.035,z*(plan.depth/2-.8)),nil,"Rail supports",true)
            end
        end
        local y=floorTop+math.min(3.4,post.size.Y-.1)
        for _,side in ipairs({-1,1}) do
            for index=1,railsX do
                local x=(index-(railsX+1)/2)*((width-rail.size.X)/math.max(1,railsX-1))
                if not (side==-1 and math.abs(x)<3) then add("Wall Shelf",Vector3.new(x,y,side*(plan.depth/2-.8)),nil,"Rails",false) end
            end
            for index=1,railsZ do
                local z=(index-(railsZ+1)/2)*((depth-rail.size.X)/math.max(1,railsZ-1))
                add("Wall Shelf",Vector3.new(side*(plan.width/2-.8),y,z),CFrame.Angles(0,math.pi/2,0),"Rails",false)
            end
        end
    end
    if kind=="House" then
        perimeter(true)
        roof()
        furnishings(false)
        if rank==3 then
            local loftBottom=floorTop+5.8
            for column=1,nx do add("Pallet",Vector3.new((column-(nx+1)/2)*sx,loftBottom+py/2,plan.depth/2-pz/2-.2),nil,"Loft",true) end
            local ladderSize=ladder.size
            add("Ladder",Vector3.new(plan.width/2-2,floorTop+ladderSize.Y/2-.035,plan.depth/2-pz-1),nil,"Access",false)
        end
    elseif kind=="Fort" then
        perimeter(true)
        furnishings(rank==1)
        if rank>=2 then
            for _,side in ipairs({-1,1}) do
                local x=side*(plan.width-px)/2
                add("Pallet",Vector3.new(x,floorTop+px+py/2-.075,(plan.depth-pz)/2),nil,"Lookouts",true)
                add("Ladder",Vector3.new(x,floorTop+ladder.size.Y/2-.035,(plan.depth-pz)/2-2),nil,"Access",false)
            end
        end
        if rank==3 then
            for column=1,nx do add("Pallet",Vector3.new((column-(nx+1)/2)*sx,floorTop+px+py/2-.075,(plan.depth-pz)/2),nil,"Rear cover",true) end
        end
    elseif kind=="Sky base" then
        if rank==3 then perimeter(true);roof() else rails();flatFloor(floorTop+ladder.size.Y-.08,"Canopy") end
        furnishings(rank==1)
    elseif kind=="Watchtower" then
        rails()
        local lamp=catalog:shape("Table Lamp")
        if lamp then add("Table Lamp",Vector3.new(0,floorTop+lamp.size.Y/2-.025,0),nil,"Lights",false) end
        flatFloor(floorTop+ladder.size.Y-.08,"Canopy")
    else
        if rank>=2 then rails();flatFloor(floorTop+ladder.size.Y-.08,"Canopy") end
        if rank==3 then furnishings(true) end
    end
    local minimum,maximum=Vector3.new(math.huge,math.huge,math.huge),Vector3.new(-math.huge,-math.huge,-math.huge)
    for _,slot in ipairs(plan.slots) do
        local cf,size=slot.box,slot.size
        local half=Vector3.new(math.abs(cf.RightVector.X)*size.X+math.abs(cf.UpVector.X)*size.Y+math.abs(cf.LookVector.X)*size.Z,math.abs(cf.RightVector.Y)*size.X+math.abs(cf.UpVector.Y)*size.Y+math.abs(cf.LookVector.Y)*size.Z,math.abs(cf.RightVector.Z)*size.X+math.abs(cf.UpVector.Z)*size.Y+math.abs(cf.LookVector.Z)*size.Z)/2
        minimum=minimum:Min(cf.Position-half)
        maximum=maximum:Max(cf.Position+half)
    end
    plan.boundsCenter=(minimum+maximum)/2
    plan.boundsSize=maximum-minimum
    plan.count=#plan.slots
    return plan
end

function Planner.world(slot,origin)
    return origin*slot.pivot
end

return Planner

end)()
local Movement = (function()
local Movement = {}
Movement.__index = Movement

function Movement.new(config)
    local self = setmetatable({config=config,fallConnections={},originals=setmetatable({},{__mode="k"}),collisions=setmetatable({},{__mode="k"}),travelCount=0,connections={},alive=true},Movement)
    local player = game:GetService("Players").LocalPlayer
    self.player = player
    local client = player:WaitForChild("PlayerScripts"):WaitForChild("source"):WaitForChild("client")
    local ok,input = pcall(require,client:WaitForChild("InputFunctions"))
    if ok then self.input = input; self.speeds = table.clone(input.Properties) end
    local module = player.PlayerScripts:FindFirstChild("PlayerModule")
    if module then local loaded,value=pcall(require,module); if loaded then self.controls=value:GetControls() end end
    table.insert(self.connections,game:GetService("RunService").Stepped:Connect(function()
        if self.alive then self:syncCollisions() end
    end))
    table.insert(self.connections,game:GetService("UserInputService").JumpRequest:Connect(function()
        if not self.alive or not self.config.InfiniteJump or self.travelCount>0 then return end
        if game:GetService("UserInputService"):GetFocusedTextBox() then return end
        local character=player.Character
        local humanoid=character and character:FindFirstChildOfClass("Humanoid")
        local root=character and character:FindFirstChild("HumanoidRootPart")
        if humanoid and root and humanoid.Health>0 then
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            local power=self.config.JumpEnabled and self.config.JumpPower or humanoid.JumpPower
            root.AssemblyLinearVelocity=Vector3.new(root.AssemblyLinearVelocity.X,power,root.AssemblyLinearVelocity.Z)
        end
    end))
    table.insert(self.connections,player.Idled:Connect(function()
        if self.alive and self.config.AntiAFK then
            local virtual=game:GetService("VirtualUser")
            virtual:CaptureController()
            virtual:Button2Down(Vector2.zero,workspace.CurrentCamera.CFrame)
            task.delay(.1,function() virtual:Button2Up(Vector2.zero,workspace.CurrentCamera.CFrame) end)
        end
    end))
    return self
end

function Movement:character()
    local character=self.player.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if humanoid and root and humanoid.Health>0 then return character,humanoid,root end
    return nil
end

function Movement:noFall()
    local _,humanoid=self:character()
    local enabled=self.config.NoFallDamage or self.travelCount>0
    if enabled and humanoid then
        for _,connection in ipairs(getconnections(humanoid.StateChanged)) do
            if connection.Enabled and connection.Function then
                local source=debug.info(connection.Function,"s")
                if source and source:match("%.FallDamage$") then
                    connection:Disable()
                    self.fallConnections[connection]=true
                end
            end
        end
    elseif not enabled then
        for connection in pairs(self.fallConnections) do pcall(function() connection:Enable() end) end
        table.clear(self.fallConnections)
    end
end

function Movement:remember(humanoid)
    if not self.originals[humanoid] then
        self.originals[humanoid]={WalkSpeed=humanoid.WalkSpeed,JumpPower=humanoid.JumpPower,JumpHeight=humanoid.JumpHeight}
    end
    return self.originals[humanoid]
end

function Movement:syncCollisions()
    local character=self:character()
    local enabled=self.config.Noclip or self.travelCount>0
    for part,value in pairs(self.collisions) do
        if not enabled or not character or not part:IsDescendantOf(character) then
            if part.Parent then part.CanCollide=value end
            self.collisions[part]=nil
        end
    end
    if not enabled or not character then return end
    for _,part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            if self.collisions[part]==nil then self.collisions[part]=part.CanCollide end
            part.CanCollide=false
        end
    end
end

function Movement:update()
    if not self.alive then return end
    local character,humanoid,root=self:character()
    if not character then return end
    local original=self:remember(humanoid)
    if self.config.SpeedEnabled then
        local speed=self.config.Speed
        if self.input then
            self.input.Properties.WalkingSpeed=speed
            self.input.Properties.RunningSpeed=speed
            self.input.Properties.CrouchingSpeed=math.max(8,speed*.65)
        end
        humanoid.WalkSpeed=self.input and self.input.States.Crouching and math.max(8,speed*.65) or speed
        self.speedApplied=true
    elseif self.speedApplied then
        if self.input and self.speeds then
            for _,key in ipairs({"WalkingSpeed","RunningSpeed","CrouchingSpeed"}) do self.input.Properties[key]=self.speeds[key] end
            humanoid.WalkSpeed=self.input.States.Running and self.speeds.RunningSpeed or self.input.States.Crouching and self.speeds.CrouchingSpeed or self.speeds.WalkingSpeed
        else humanoid.WalkSpeed=original.WalkSpeed end
        self.speedApplied=false
    end
    if self.config.JumpEnabled then
        if humanoid.UseJumpPower then humanoid.JumpPower=self.config.JumpPower
        else humanoid.JumpHeight=self.config.JumpPower^2/(2*workspace.Gravity) end
        self.jumpApplied=true
    elseif self.jumpApplied then
        humanoid.JumpPower,humanoid.JumpHeight=original.JumpPower,original.JumpHeight
        self.jumpApplied=false
    end
    self:noFall()
    if self.travelCount>0 then
        humanoid:Move(Vector3.zero)
        if not self.hold or self.hold.Parent~=root then
            if self.hold then self.hold:Destroy() end
            self.hold=Instance.new("BodyVelocity")
            self.hold.Name="BuildTravel"
            self.hold.MaxForce=Vector3.new(1e7,1e7,1e7)
            self.hold.P=1e5
            self.hold.Velocity=Vector3.zero
            self.hold.Parent=root
        end
        self.hold.Velocity=Vector3.zero
        root.AssemblyLinearVelocity=Vector3.zero
        root.AssemblyAngularVelocity=Vector3.zero
    end
end

function Movement:beginTravel()
    self.travelCount+=1
    if self.travelCount==1 and self.controls then
        self.controlsWereEnabled=self.controls.controlsEnabled~=false
        if self.controlsWereEnabled then self.controls:Disable() end
    end
    self:update()
    self:syncCollisions()
end

function Movement:teleport(cframe)
    local _,_,root=self:character()
    assert(root,"Character unavailable")
    root.CFrame=cframe
    root.AssemblyLinearVelocity=Vector3.zero
    root.AssemblyAngularVelocity=Vector3.zero
end

function Movement:endTravel()
    self.travelCount=math.max(0,self.travelCount-1)
    if self.travelCount>0 then return end
    if self.hold then self.hold:Destroy();self.hold=nil end
    self:syncCollisions()
    if self.controls and self.controlsWereEnabled then self.controls:Enable() end
    self.controlsWereEnabled=nil
    self:noFall()
end

function Movement:destroy()
    self.config.SpeedEnabled,self.config.JumpEnabled=false,false
    self.config.NoFallDamage=false
    self.config.Noclip=false
    self.travelCount=0
    self:endTravel()
    self:update()
    self.alive=false
    for _,connection in ipairs(self.connections) do connection:Disconnect() end
    table.clear(self.connections)
end

return Movement

end)()
local Native = (function()
local Native = {}
Native.__index = Native

function Native.new(catalog,movement)
    return setmetatable({catalog=catalog,movement=movement,held=nil,lastRequest=0,requests=0},Native)
end

function Native:action()
    local character=self.movement.player.Character
    local system=character and character:FindFirstChild("System")
    local action=system and system:FindFirstChild("Action")
    assert(action and action:IsA("RemoteFunction"),"Character is not ready")
    return action
end

function Native:invoke(name,payload)
    self.requests+=1
    return self:action():InvokeServer(name,payload)
end

function Native:reach(model,alive,hint,height)
    height=height or 3
    assert(model and model.Parent,"Item is no longer available")
    local position=hint and hint.Position or self.catalog:position(model)
    assert(position,"Item position unavailable")
    local _,_,root=self.movement:character()
    assert(root,"Character unavailable")
    if (root.Position-position).Magnitude>height+.25 then
        self.movement:teleport(CFrame.new(position+Vector3.new(0,height,0)))
        task.wait(.25)
    end
    assert(not alive or alive(),"Cancelled")
    if not model.PrimaryPart then
        pcall(function() self.movement.player:RequestStreamAroundAsync(position,1) end)
        local started=os.clock()
        while not model.PrimaryPart and model.Parent and os.clock()-started<2 do
            assert(not alive or alive(),"Cancelled")
            task.wait(.05)
        end
    end
    assert(model.Parent,"Item streamed out")
    if model.PrimaryPart then
        local current=model:GetPivot().Position
        if (root.Position-current).Magnitude>height+.25 then self.movement:teleport(CFrame.new(current+Vector3.new(0,height,0)));task.wait(.25) end
    end
    assert(not alive or alive(),"Cancelled")
    return true
end

function Native:pickup(model,alive,hint)
    assert(not self.held,"An item is already held")
    assert(self.movement.player:GetAttribute("IsHolding")~=true,"Put down the held item")
    assert(model:GetAttribute("Busy")~=true,"Item is busy")
    self:reach(model,alive,hint,2)
    local original=model.PrimaryPart and model:GetPivot()
    if not original then
        local last=model:GetAttribute("LastPosition")
        original=typeof(last)=="CFrame" and last or CFrame.new(assert(self.catalog:position(model)))
    end
    local accepted,data
    for attempt=1,3 do
        assert(not alive or alive(),"Cancelled")
        accepted,data=self:invoke("Pickup",{Model=model})
        if accepted then break end
        local _,_,root=self.movement:character()
        local position=self.catalog:position(model)
        self.lastReject={name=model.Name,path=model:GetFullName(),attempt=attempt,position=position,root=root and root.Position,distance=root and position and (root.Position-position).Magnitude,loaded=model.PrimaryPart~=nil,busy=model:GetAttribute("Busy")}
        task.wait(.2*attempt)
    end
    if not accepted or type(data)~="table" then return false,"Pickup was rejected" end
    self.held={model=data.Model or model,original=original,character=self.movement.player.Character}
    return true,data
end

function Native:drop(cframe)
    assert(self.held,"No item is held")
    for _,component in ipairs({cframe:GetComponents()}) do assert(component==component and math.abs(component)<1e8,"Invalid placement") end
    local _,_,root=self.movement:character()
    assert(root,"Character unavailable")
    if (root.Position-cframe.Position).Magnitude>20 then
        self.movement:teleport(CFrame.new(cframe.Position+Vector3.new(0,4,10)))
        task.wait(.3)
    end
    local accepted,data
    for attempt=1,3 do
        accepted,data=self:invoke("Drop",{EndCFrame=cframe,Throw=false,CameraCFrame=Vector3.new(0,0,-1),ThrowPower=0})
        if accepted then break end
        self.lastDropReject={attempt=attempt,distance=(root.Position-cframe.Position).Magnitude,target=cframe.Position,root=root.Position}
        task.wait(.2*attempt)
    end
    if not accepted then return false,"Placement was rejected" end
    local held=self.held
    self.held=nil
    return true,{model=type(data)=="table" and data.Model or held.model,original=held.original,sent=type(data)=="table" and data.SentCFrame or cframe,anchored=type(data)=="table" and data.Anchor==true,native=data}
end

function Native:release()
    if not self.held then return true end
    if self.held.character~=self.movement.player.Character then self.held=nil;return true end
    return self:drop(self.held.original)
end

function Native:place(model,cframe,alive)
    local accepted,message=self:pickup(model,alive)
    if not accepted then return false,message end
    if alive and not alive() then self:release();return false,"Cancelled" end
    local dropped,record=self:drop(cframe)
    if not dropped then self:release();return false,record end
    record.target=cframe
    return true,record
end

function Native:store(model,alive)
    self:reach(model,alive,nil,2)
    local accepted,message=self:invoke("Store",{Model=model})
    return accepted==true,message
end

function Native:dropInventory(name)
    return self:invoke("Inventory_Drop",{Tool=name})
end

return Native

end)()
local Worker = (function()
local Worker = {}
Worker.__index = Worker

function Worker.new(catalog,native,movement,onChange)
    return setmetatable({catalog=catalog,native=native,movement=movement,onChange=onChange or function() end,token=0,job=nil,status="Ready",done=0,total=0,placed={},completed={},history={},blocked={},autoFood=false,alive=true},Worker)
end

function Worker:setStatus(text)
    self.status=text
    self.onChange(self)
end

function Worker:cancel()
    self.autoFood=false
    self.token+=1
    if self.job then self:setStatus("Cancelling") end
end

function Worker:run(kind,fn,returnPoint)
    if self.job then return false,"Another task is running" end
    if self.movement.player:GetAttribute("IsHolding")==true then return false,"Put down the held item" end
    local character,_,root=self.movement:character()
    if not character then return false,"Character unavailable" end
    self.token+=1
    local token=self.token
    local job={kind=kind,token=token,character=character,home=root.CFrame}
    self.job=job
    self.blocked={}
    self.done,self.total=0,0
    self:setStatus(kind)
    task.spawn(function()
        local function active()
            return self.alive and self.token==token and self.movement.player.Character==character and select(1,self.movement:character())~=nil
        end
        local ok,message=pcall(function()
            self.movement:beginTravel()
            fn(active,job)
        end)
        local released,releaseError=pcall(function() self.native:release() end)
        local destination=ok and active() and returnPoint or job.home
        if self.movement.player.Character==character then pcall(function() self.movement:teleport(destination) end) end
        self.movement:endTravel()
        if self.job==job then self.job=nil end
        if not released then self:setStatus("Release failed: "..tostring(releaseError))
        elseif not self.alive then return
        elseif not active() then self:setStatus("Cancelled")
        elseif not ok then self:setStatus(tostring(message):gsub("^.-:%d+: ",""))
        else self:setStatus("Complete") end
        if self.autoFood and kind=="Collecting" and active() then
            task.delay(ok and 2 or 5,function() if self.alive and self.autoFood and not self.job then self:collect(self.foodHome,self.foodStand,self.foodBatch,true) end end)
        end
    end)
    return true
end

function Worker:buildKey(plan,origin)
    local values={plan.kind,plan.complexity,tostring(plan.count)}
    for _,number in ipairs({origin:GetComponents()}) do table.insert(values,string.format("%.2f",number)) end
    return table.concat(values,":")
end

function Worker:placeSlot(model,target,slot,active)
    local ok,record=self.native:place(model,target,active)
    if not ok then return false,record end
    local original=record.original
    local grounded=slot.box.Position.Y<2 or slot.stage=="Footings" or slot.stage=="Access footing"
    for attempt=1,2 do
        if record.anchored or grounded then break end
        assert(active(),"Cancelled")
        local picked=self.native:pickup(record.model,active,record.sent)
        if not picked then break end
        self.native.held.original=original
        local repaired,info=self.native:drop(target+Vector3.new(0,-attempt*.06,0))
        if not repaired then self.native:release();return false,info end
        record=info
        record.original=original
    end
    if not record.anchored and not grounded then
        local picked=self.native:pickup(record.model,active,record.sent)
        if picked then self.native.held.original=original;self.native:release() end
        return false,"Support unavailable: "..slot.name
    end
    if (record.sent.Position-target.Position).Magnitude>.3 then return false,"Placement changed: "..slot.name end
    record.target=target
    record.slot=slot.id
    self.placed[record.model]=true
    return true,record
end

function Worker:build(plan,origin)
    local key=self:buildKey(plan,origin)
    local saved=self.completed[key]
    if not saved then saved={};self.completed[key]=saved end
    local returnPoint=origin*CFrame.new(0,plan.floorTop+3,-plan.depth/4)
    return self:run("Building",function(active)
        local manifest={slots={}}
        for _,slot in ipairs(plan.slots) do
            local record=saved[slot.id]
            if record and not record.model.Parent then saved[slot.id]=nil;record=nil end
            if not record then table.insert(manifest.slots,slot) end
        end
        local reserved,missing=self.catalog:reserve(manifest,origin.Position,self.placed)
        for name,count in pairs(missing) do assert(count==0,"Missing "..name.." ("..count..")") end
        local group={kind=plan.kind,records={}}
        table.insert(self.history,group)
        self.total=#plan.slots
        for _,slot in ipairs(plan.slots) do
            assert(active(),"Cancelled")
            if saved[slot.id] then self.done+=1;continue end
            self:setStatus(slot.stage.." | "..tostring(self.done).."/"..tostring(self.total))
            local source=reserved[slot.id]
            local target=origin*slot.pivot
            local success,record=false,nil
            for attempt=1,3 do
                assert(active(),"Cancelled")
                if not source or not source.Parent or source:GetAttribute("Busy")==true or self.placed[source] or self.blocked[source] then
                    local excluded=table.clone(self.placed)
                    for model in pairs(self.blocked) do excluded[model]=true end
                    local entry=self.catalog:nearest(slot.name,origin.Position,excluded,false)
                    source=entry and entry.model
                end
                if not source then break end
                success,record=self:placeSlot(source,target,slot,active)
                if success then break end
                self.blocked[source]=true
                source=nil
                task.wait(.2*attempt)
            end
            assert(success,record or "No available "..slot.name)
            saved[slot.id]=record
            table.insert(group.records,record)
            self.done+=1
            self.onChange(self)
            task.wait(.08)
        end
    end,returnPoint)
end

function Worker:undo()
    local group=self.history[#self.history]
    if not group then return false,"No build to undo" end
    local _,_,root=self.movement:character()
    if not root then return false,"Character unavailable" end
    local destination=root.CFrame
    return self:run("Restoring",function(active)
        self.total=#group.records
        for index=#group.records,1,-1 do
            assert(active(),"Cancelled")
            local record=group.records[index]
            local model=record.model
            if model.Parent and model:GetAttribute("Busy")~=true then
                local position=self.catalog:position(model)
                if position and (position-record.target.Position).Magnitude<2 then
                    local ok=self.native:place(model,record.original,active)
                    assert(ok,"Could not restore "..model.Name)
                    self.placed[model]=nil
                    for _,slots in pairs(self.completed) do if slots[record.slot]==record then slots[record.slot]=nil end end
                end
            end
            self.done+=1
            self:setStatus("Restoring | "..self.done.."/"..self.total)
        end
        table.remove(self.history)
    end,destination)
end

function Worker:inventory()
    local result,total={},0
    local player=self.movement.player
    for _,parent in ipairs({player:FindFirstChildOfClass("Backpack"),player.Character}) do
        if parent then
            for _,tool in ipairs(parent:GetChildren()) do
                if tool:IsA("Tool") then result[tool.Name]=(result[tool.Name] or 0)+1;total+=1 end
            end
        end
    end
    return result,total
end

function Worker:foodSources(home,origin)
    self.catalog:refreshFood()
    local sources={}
    local count=0
    for _,entry in pairs(self.catalog.foodEntries) do
        if self.catalog:available(entry,self.placed) and not self.blocked[entry.model] and entry.model:HasTag("Storable") then
            local position=self.catalog:position(entry.model)
            if position and (position-home.Position).Magnitude>22 then table.insert(sources,{entry=entry,distance=(position-origin).Magnitude}) end
        end
        count+=1
        if count%256==0 then task.wait() end
    end
    table.sort(sources,function(a,b)return a.distance<b.distance end)
    return sources
end

function Worker:collect(home,stand,batch,looped)
    if not home then return false,"Set a food spot" end
    self.autoFood=looped==true
    self.foodHome,self.foodStand,self.foodBatch=home,stand,batch
    return self:run("Collecting",function(active,job)
        local baseline,total=self:inventory()
        local capacity=self.movement.player:GetAttribute("MaxInventorySpace") or 16
        local limit=math.min(batch,math.max(0,capacity-total))
        assert(limit>0,"Inventory full")
        local _,_,root=self.movement:character()
        local sources=self:foodSources(home,root.Position)
        if #sources==0 then
            local stops=table.clone(self.catalog.foodStops)
            table.sort(stops,function(a,b)return(a:GetPivot().Position-root.Position).Magnitude<(b:GetPivot().Position-root.Position).Magnitude end)
            for index,plot in ipairs(stops) do
                assert(active(),"Cancelled")
                if index>16 then break end
                local position=plot:GetPivot().Position+Vector3.new(25,3,25)
                self.movement:teleport(CFrame.new(position))
                pcall(function() self.movement.player:RequestStreamAroundAsync(position,1) end)
                task.wait(.25)
                sources=self:foodSources(home,position)
                if #sources>0 then break end
            end
        end
        local collected={}
        self.total=limit
        for _,source in ipairs(sources) do
            assert(active(),"Cancelled")
            if self.done>=limit then break end
            local model=source.entry.model
            if model.Parent and model:GetAttribute("Busy")~=true then
                local accepted=false
                for attempt=1,3 do
                    assert(active(),"Cancelled")
                    accepted=self.native:store(model,active)
                    if accepted then break end
                    task.wait(.15*attempt)
                end
                if accepted then collected[source.entry.name]=(collected[source.entry.name] or 0)+1;self.done+=1
                else self.blocked[model]=true end
                self:setStatus("Collecting | "..self.done.."/"..self.total)
                task.wait(.12)
            end
        end
        assert(self.done>0,"No food available")
        self.movement:teleport(stand or home*CFrame.new(0,3,0))
        pcall(function() self.movement.player:RequestStreamAroundAsync(home.Position,1) end)
        task.wait(.3)
        local delivered=0
        for name,count in pairs(collected) do
            for _=1,count do
                assert(active(),"Cancelled")
                local current=self:inventory()
                if (current[name] or 0)<=(baseline[name] or 0) then break end
                local before={}
                for model in pairs(self.catalog.foodEntries) do before[model]=true end
                local accepted=self.native:dropInventory(name)
                assert(accepted,"Could not deliver "..name)
                local started=os.clock()
                local model
                repeat
                    task.wait(.04)
                    for candidate in pairs(self.catalog.foodEntries) do
                        if not before[candidate] and candidate.Name==name then model=candidate;break end
                    end
                until model or os.clock()-started>1.5 or not active()
                if model then
                    local shape=self.catalog:shape(name)
                    local size=shape and shape.size or Vector3.new(1,1,1)
                    local column=delivered%6
                    local row=math.floor(delivered/6)
                    local box=home*CFrame.new(column*1.25,size.Y/2,row*1.25)
                    local target=shape and box*shape.offset:Inverse() or box
                    local success,record=self.native:place(model,target,active)
                    if success then self.placed[record.model]=true end
                end
                delivered+=1
                self:setStatus("Delivering | "..delivered.."/"..self.done)
                task.wait(.12)
            end
        end
        job.delivered=delivered
        self.delivered=(self.delivered or 0)+delivered
    end,stand or home*CFrame.new(0,3,0))
end

function Worker:destroy()
    self:cancel()
    self.alive=false
end

return Worker

end)()
local Scene = (function()
local Scene = {}
Scene.__index = Scene

function Scene.new(catalog)
    return setmetatable({catalog=catalog,world=nil,view=nil,generation=0,visible=true,angle=math.rad(-45)},Scene)
end

local function cleanClone(template,ghost)
    local model=template:Clone()
    for _,instance in ipairs(model:GetDescendants()) do
        if instance:IsA("BaseScript") or instance:IsA("ModuleScript") or instance:IsA("Constraint") or instance:IsA("JointInstance") then
            instance:Destroy()
        elseif instance:IsA("BasePart") then
            instance.Anchored=true
            instance.CanCollide,instance.CanTouch,instance.CanQuery=false,false,false
            instance.CastShadow=false
            if ghost and instance.Transparency<.99 then
                instance.Transparency=math.max(.55,instance.Transparency)
                instance.Color=Color3.fromRGB(95,192,226)
                instance.Material=Enum.Material.ForceField
            end
        elseif instance:IsA("Light") or instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Trail") then
            instance.Enabled=false
        elseif ghost and instance:IsA("Decal") then instance.Transparency=math.max(.55,instance.Transparency)
        end
    end
    for _,tag in ipairs(game:GetService("CollectionService"):GetTags(model)) do game:GetService("CollectionService"):RemoveTag(model,tag) end
    return model
end

function Scene:attach(section)
    local viewport=Instance.new("ViewportFrame")
    viewport.Name="BasePreview"
    viewport.Size=UDim2.new(1,0,0,170)
    viewport.BackgroundColor3=Color3.fromRGB(18,22,28)
    viewport.BorderSizePixel=0
    viewport.Ambient=Color3.fromRGB(175,175,175)
    viewport.LightColor=Color3.fromRGB(255,242,220)
    viewport.LightDirection=Vector3.new(-1,-1,-.4)
    viewport.Parent=section.Rows
    local corner=Instance.new("UICorner")
    corner.CornerRadius=UDim.new(0,5)
    corner.Parent=viewport
    local camera=Instance.new("Camera")
    camera.FieldOfView=42
    camera.Parent=viewport
    viewport.CurrentCamera=camera
    local world=Instance.new("WorldModel")
    world.Parent=viewport
    self.viewport,self.viewWorld,self.camera=viewport,world,camera
    return viewport
end

function Scene:frame(plan)
    if not self.camera or not plan then return end
    local center=plan.boundsCenter
    local radius=math.max(10,plan.boundsSize.Magnitude/2)
    local offset=Vector3.new(math.cos(self.angle),.72,math.sin(self.angle)).Unit*radius/math.sin(math.rad(20))
    self.camera.CFrame=CFrame.lookAt(center+offset,center)
end

function Scene:rotate(delta)
    self.angle+=math.rad(delta)
    self:frame(self.plan)
end

function Scene:build(plan,origin,active)
    self.generation+=1
    local generation=self.generation
    local world=Instance.new("Model")
    world.Name="StoreBuilderPreview"
    world.WorldPivot=CFrame.identity
    local view=Instance.new("Model")
    view.Name="Blueprint"
    view.WorldPivot=CFrame.identity
    local function valid() return self.generation==generation and (not active or active()) end
    for index,slot in ipairs(plan.slots) do
        if not valid() then world:Destroy();view:Destroy();return false end
        local shape=self.catalog:shape(slot.name)
        if shape then
            local clone=cleanClone(shape.template,true)
            clone:PivotTo(slot.pivot)
            clone.Parent=world
            if self.viewWorld then
                local copy=cleanClone(shape.template,false)
                copy:PivotTo(slot.pivot)
                copy.Parent=view
            end
        end
        if index%4==0 then task.wait() end
    end
    if not valid() then world:Destroy();view:Destroy();return false end
    if self.world then self.world:Destroy() end
    if self.view then self.view:Destroy() end
    self.world,self.view,self.plan,self.origin=world,view,plan,origin
    world:PivotTo(origin)
    world.Parent=self.visible and workspace.CurrentCamera or nil
    if self.viewWorld then view.Parent=self.viewWorld end
    self:frame(plan)
    return true
end

function Scene:move(origin)
    self.origin=origin
    if self.world then self.world:PivotTo(origin) end
end

function Scene:show(enabled)
    self.visible=enabled==true
    if self.world then self.world.Parent=self.visible and workspace.CurrentCamera or nil end
end

function Scene:ray(origin,direction)
    local player=game.Players.LocalPlayer
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local excluded={workspace.CurrentCamera}
    if player.Character then table.insert(excluded,player.Character) end
    local physical=workspace:FindFirstChild("GameObjects")
    physical=physical and physical:FindFirstChild("Physical")
    if physical then
        local players,employees=physical:FindFirstChild("Players"),physical:FindFirstChild("Employees")
        if players then table.insert(excluded,players) end
        if employees then table.insert(excluded,employees) end
    end
    params.FilterDescendantsInstances=excluded
    return workspace:Raycast(origin,direction,params)
end

function Scene:ground(position)
    local hit=self:ray(position+Vector3.new(0,50,0),Vector3.new(0,-300,0))
    return hit and hit.Normal.Y>.9 and hit.Position or nil
end

function Scene:under(position)
    local hit=self:ray(position+Vector3.new(0,1,0),Vector3.new(0,-300,0))
    return hit and hit.Normal.Y>.9 and hit.Position or nil
end

function Scene:fromCursor(yaw,position)
    local mouse=position or game:GetService("UserInputService"):GetMouseLocation()
    local ray=workspace.CurrentCamera:ScreenPointToRay(mouse.X,mouse.Y)
    local hit=self:ray(ray.Origin,ray.Direction*1500)
    if not hit or hit.Normal.Y<.8 then return nil end
    return CFrame.new(hit.Position)*CFrame.Angles(0,math.rad(yaw),0)
end

function Scene:clearSite(plan,origin)
    local center=origin*plan.boundsCenter
    local params=OverlapParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    local excluded={workspace.CurrentCamera}
    if game.Players.LocalPlayer.Character then table.insert(excluded,game.Players.LocalPlayer.Character) end
    params.FilterDescendantsInstances=excluded
    params.MaxParts=160
    local box=CFrame.new(center)*origin.Rotation
    local parts=workspace:GetPartBoundsInBox(box,plan.boundsSize+Vector3.new(.2,.2,.2),params)
    for _,part in ipairs(parts) do
        local bottom=origin.Position.Y
        local half=math.abs(part.CFrame.RightVector.Y)*part.Size.X/2+math.abs(part.CFrame.UpVector.Y)*part.Size.Y/2+math.abs(part.CFrame.LookVector.Y)*part.Size.Z/2
        if part.Position.Y+half>bottom+.15 and (part.CanCollide or part.Transparency<.99) then return false end
    end
    return true
end

function Scene:findSite(plan,yaw,active)
    local character=game.Players.LocalPlayer.Character
    local root=character and character:FindFirstChild("HumanoidRootPart")
    assert(root,"Character unavailable")
    local candidates={root.Position}
    for _,radius in ipairs({30,60,90,120,160,200}) do
        for angle=0,7 do table.insert(candidates,root.Position+Vector3.new(math.cos(angle*math.pi/4)*radius,0,math.sin(angle*math.pi/4)*radius)) end
    end
    for index,point in ipairs(candidates) do
        assert(not active or active(),"Cancelled")
        local ground=self:ground(point)
        if ground then
            local origin=CFrame.new(ground)*CFrame.Angles(0,math.rad(yaw),0)
            local flat=true
            for _,x in ipairs({-.46,.46}) do
                for _,z in ipairs({-.46,.46}) do
                    local localPoint=plan.boundsCenter+Vector3.new(x*plan.boundsSize.X,-plan.boundsCenter.Y,z*plan.boundsSize.Z)
                    local sample=self:ground(origin*localPoint)
                    if not sample or math.abs(sample.Y-ground.Y)>.2 then flat=false;break end
                end
                if not flat then break end
            end
            if flat and self:clearSite(plan,origin) then return origin end
        end
        if index%4==0 then task.wait() end
    end
    return nil
end

function Scene:destroy()
    self.generation+=1
    if self.world then self.world:Destroy() end
    if self.view then self.view:Destroy() end
    if self.viewport then self.viewport:Destroy() end
    self.world,self.view=nil,nil
end

return Scene

end)()
local Visuals = (function()
local Visuals = {}
Visuals.__index = Visuals

function Visuals.new(config)
    return setmetatable({config=config,entries={},bright=setmetatable({},{__mode="k"}),fog=setmetatable({},{__mode="k"}),count=0},Visuals)
end

local function alter(store,instance,key,value)
    local current=instance[key]
    local group=store[instance]
    if not group then group={};store[instance]=group end
    local entry=group[key]
    if not entry then entry={original=current};group[key]=entry
    elseif current~=entry.applied then entry.original=current end
    entry.applied=value
    if current~=value then instance[key]=value end
end

local function restore(store)
    for instance,properties in pairs(store) do
        for key,entry in pairs(properties) do pcall(function() if instance[key]==entry.applied then instance[key]=entry.original end end) end
    end
    table.clear(store)
end

function Visuals:environment()
    local lighting=game:GetService("Lighting")
    if self.config.Fullbright then
        alter(self.bright,lighting,"Brightness",2)
        alter(self.bright,lighting,"ClockTime",14)
        alter(self.bright,lighting,"Ambient",Color3.fromRGB(180,180,180))
        alter(self.bright,lighting,"OutdoorAmbient",Color3.fromRGB(180,180,180))
        alter(self.bright,lighting,"GlobalShadows",false)
    elseif next(self.bright) then restore(self.bright) end
    if self.config.NoFog then
        alter(self.fog,lighting,"FogStart",0)
        alter(self.fog,lighting,"FogEnd",100000)
        for _,instance in ipairs(lighting:GetChildren()) do if instance:IsA("Atmosphere") then alter(self.fog,instance,"Density",0);alter(self.fog,instance,"Haze",0) end end
    elseif next(self.fog) then restore(self.fog) end
end

function Visuals:remove(model)
    local entry=self.entries[model]
    if not entry then return end
    if entry.highlight then entry.highlight:Destroy() end
    if entry.gui then entry.gui:Destroy() end
    self.entries[model]=nil
end

function Visuals:entry(model)
    local entry=self.entries[model]
    if entry then return entry end
    local highlight=Instance.new("Highlight")
    highlight.Name="SurvivalHighlight"
    highlight.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillTransparency=.72
    highlight.OutlineTransparency=.05
    highlight.Adornee=model
    highlight.Parent=workspace.CurrentCamera
    local gui=Instance.new("BillboardGui")
    gui.Name="SurvivalLabel"
    gui.Size=UDim2.fromOffset(230,40)
    gui.StudsOffsetWorldSpace=Vector3.new(0,3,0)
    gui.AlwaysOnTop=true
    gui.ResetOnSpawn=false
    gui.MaxDistance=self.config.Range
    gui.Parent=game.Players.LocalPlayer:WaitForChild("PlayerGui")
    local label=Instance.new("TextLabel")
    label.Size=UDim2.new(1,0,0,27)
    label.BackgroundTransparency=1
    label.Font=Enum.Font.GothamMedium
    label.TextSize=13
    label.TextStrokeTransparency=.25
    label.Parent=gui
    local back=Instance.new("Frame")
    back.Position=UDim2.new(.25,0,0,29)
    back.Size=UDim2.new(.5,0,0,3)
    back.BorderSizePixel=0
    back.BackgroundColor3=Color3.fromRGB(45,45,45)
    back.Parent=gui
    local health=Instance.new("Frame")
    health.Size=UDim2.fromScale(1,1)
    health.BorderSizePixel=0
    health.BackgroundColor3=Color3.fromRGB(87,218,133)
    health.Parent=back
    entry={highlight=highlight,gui=gui,label=label,health=health,back=back}
    self.entries[model]=entry
    return entry
end

function Visuals:update(home)
    self:environment()
    local player=game.Players.LocalPlayer
    local character=player.Character
    local origin=character and character:FindFirstChild("HumanoidRootPart")
    if not origin then return end
    local seen={}
    local count=0
    local function mark(model,name,color)
        if not model or not model.Parent then return end
        local root=model:FindFirstChild("HumanoidRootPart",true) or model.PrimaryPart or model:FindFirstChild("Head",true)
        local humanoid=model:FindFirstChildOfClass("Humanoid")
        if not root or not root:IsA("BasePart") or humanoid and humanoid.Health<=0 then return end
        local distance=(root.Position-origin.Position).Magnitude
        if distance>self.config.Range then return end
        local entry=self:entry(model)
        seen[model]=true
        count+=1
        entry.highlight.Enabled=self.config.Highlights
        entry.highlight.FillColor,entry.highlight.OutlineColor=color,color
        entry.gui.Enabled=self.config.Names or self.config.Distance or self.config.Health
        entry.gui.Adornee=model:FindFirstChild("Head",true) or root
        entry.gui.MaxDistance=self.config.Range
        local text=self.config.Names and name or ""
        if self.config.Distance then text..=(text~="" and " | " or "")..math.floor(distance).." studs" end
        entry.label.Text,entry.label.TextColor3=text,color
        entry.back.Visible=self.config.Health and humanoid~=nil
        if humanoid then entry.health.Size=UDim2.fromScale(math.clamp(humanoid.Health/math.max(1,humanoid.MaxHealth),0,1),1) end
    end
    if self.config.Players then
        for _,other in ipairs(game.Players:GetPlayers()) do if other~=player then mark(other.Character,other.DisplayName,Color3.fromRGB(100,192,255)) end end
    end
    if self.config.Entities then
        local physical=workspace:FindFirstChild("GameObjects")
        physical=physical and physical:FindFirstChild("Physical")
        local employees=physical and physical:FindFirstChild("Employees")
        if employees then for _,model in ipairs(employees:GetChildren()) do if model:IsA("Model") then mark(model,model.Name,Color3.fromRGB(255,105,87)) end end end
    end
    for model in pairs(self.entries) do if not seen[model] then self:remove(model) end end
    self.count=count
    if home and self.config.Home then
        if not self.homePart then
            local part=Instance.new("Part")
            part.Name="BaseMarker"
            part.Anchored=true
            part.CanCollide,part.CanTouch,part.CanQuery=false,false,false
            part.Transparency=1
            part.Size=Vector3.one
            part.Parent=workspace.CurrentCamera
            local gui=Instance.new("BillboardGui")
            gui.AlwaysOnTop=true
            gui.Size=UDim2.fromOffset(180,28)
            gui.Adornee=part
            gui.Parent=part
            local text=Instance.new("TextLabel")
            text.Size=UDim2.fromScale(1,1)
            text.BackgroundTransparency=1
            text.Font=Enum.Font.GothamMedium
            text.TextSize=13
            text.TextColor3=Color3.fromRGB(117,234,181)
            text.TextStrokeTransparency=.2
            text.Parent=gui
            self.homePart,self.homeLabel=part,text
        end
        self.homePart.Position=home.Position+Vector3.new(0,2,0)
        self.homeLabel.Text="Base | "..math.floor((home.Position-origin.Position).Magnitude).." studs"
    elseif self.homePart then self.homePart:Destroy();self.homePart,self.homeLabel=nil,nil end
end

function Visuals:destroy()
    for model in pairs(self.entries) do self:remove(model) end
    if self.homePart then self.homePart:Destroy() end
    restore(self.bright)
    restore(self.fog)
end

return Visuals

end)()
local Mouse = (function()
local Mouse = {}
Mouse.__index = Mouse

function Mouse.new(gui,row)
    local root=gui:FindFirstChild("DisplayRoot")
    assert(root and row,"Window layout unavailable")
    local frame=row
    while frame.Parent and frame.Parent~=root do frame=frame.Parent end
    assert(frame.Parent==root,"Window frame unavailable")
    local modal=Instance.new("TextButton")
    modal.Name="BuilderCursor"
    modal.Size=UDim2.fromOffset(0,0)
    modal.BackgroundTransparency=1
    modal.Text=""
    modal.AutoButtonColor=false
    modal.Modal=true
    modal.Visible=false
    modal.Parent=frame
    local self=setmetatable({gui=gui,frame=frame,modal=modal,alive=true,captured=false,name="StoreBuilderCursor_"..gui.Name},Mouse)
    self.connection=gui.Destroying:Connect(function()self:destroy()end)
    game:GetService("RunService"):BindToRenderStep(self.name,Enum.RenderPriority.Last.Value+10,function()
        setthreadidentity(8)
        self:update()
    end)
    self:update()
    return self
end

function Mouse:opened()
    return self.alive and self.gui.Parent~=nil and self.gui.Enabled and self.frame.Parent~=nil and self.frame.Visible and self.frame.Interactable and self.frame.AbsoluteSize.Y>100
end

function Mouse:restore()
    if not self.captured then return end
    local input=game:GetService("UserInputService")
    if input.MouseBehavior==Enum.MouseBehavior.Default then input.MouseBehavior=self.behavior end
    if input.MouseIconEnabled then input.MouseIconEnabled=self.icon end
    self.captured=false
end

function Mouse:update()
    if not self.alive then return end
    local opened=self:opened()
    self.modal.Visible=opened
    local input=game:GetService("UserInputService")
    if opened then
        if not self.captured then self.behavior,self.icon=input.MouseBehavior,input.MouseIconEnabled;self.captured=true end
        input.MouseBehavior=Enum.MouseBehavior.Default
        input.MouseIconEnabled=true
    else self:restore() end
end

function Mouse:destroy()
    if not self.alive then return end
    self:restore()
    self.alive=false
    game:GetService("RunService"):UnbindFromRenderStep(self.name)
    if self.connection then self.connection:Disconnect() end
    if self.modal then self.modal:Destroy() end
end

return Mouse

end)()
local runtime=...
assert(game.GameId==1000233041,"This script supports 3008")
local previous=_G.StoreBuilder
if previous and type(previous.Unload)=="function" then
    previous:Unload()
    assert(not previous.worker or not previous.worker.job,"The previous task is still stopping")
end
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Http=game:GetService("HttpService")
local player=Players.LocalPlayer
local config={
    Build={Type="House",Complexity="Simple",Height=32,Rotation=0,Preview=true},
    Supplies={Batch=12},
    Movement={NoFallDamage=true,InfiniteJump=false,Noclip=false,SpeedEnabled=false,Speed=24,JumpEnabled=false,JumpPower=60,AntiAFK=false},
    Visuals={Players=true,Entities=true,Highlights=true,Names=true,Distance=true,Health=false,Range=1500,Home=true,Fullbright=false,NoFog=false},
}
makefolder("StoreBuilder")
local saved=_G.StoreBuilderPreferences
if type(saved)~="table" and isfile("StoreBuilder/Settings.json") then
    local ok,value=pcall(function() return Http:JSONDecode(readfile("StoreBuilder/Settings.json")) end)
    if ok then saved=value end
end
if type(saved)=="table" then
    for name,group in pairs(config) do
        if type(saved[name])=="table" then
            for key,default in pairs(group) do
                local value=saved[name][key]
                if type(default)==type(value) and (type(value)~="number" or value==value and math.abs(value)<math.huge) then group[key]=value end
            end
        end
    end
end
if not table.find(Planner.Types,config.Build.Type) then config.Build.Type="House" end
if not table.find(Planner.Complexities,config.Build.Complexity) then config.Build.Complexity="Simple" end
config.Build.Height=math.clamp(config.Build.Height,12,120)
config.Build.Rotation=math.clamp(config.Build.Rotation,0,345)
config.Supplies.Batch=math.round(math.clamp(config.Supplies.Batch,1,16))
config.Movement.Speed=math.clamp(config.Movement.Speed,12,120)
config.Movement.JumpPower=math.clamp(config.Movement.JumpPower,30,250)
config.Visuals.Range=math.clamp(config.Visuals.Range,100,5000)
local app={alive=true,config=config,connections={},controls={},ready=false,preparing=false,picking=false,plan=nil,origin=nil,home=nil,homeStand=nil,customHome=false,planGeneration=0,saveGeneration=0,status="Indexing",catalog=nil,movement=nil,native=nil,worker=nil,scene=nil,visuals=nil,window=nil,errors=0,lastError=nil}
_G.StoreBuilder=app
local function copyConfig()
    local result={}
    for name,group in pairs(config) do result[name]=table.clone(group) end
    return result
end
function app:Save()
    local snapshot=copyConfig()
    _G.StoreBuilderPreferences=snapshot
    pcall(function() writefile("StoreBuilder/Settings.json",Http:JSONEncode(snapshot)) end)
    _G.StoreBuilderSession={jobId=game.JobId,origin=self.origin,home=self.home,homeStand=self.homeStand,customHome=self.customHome,placed=self.worker and self.worker.placed,completed=self.worker and self.worker.completed,history=self.worker and self.worker.history}
end
function app:ScheduleSave()
    self.saveGeneration+=1
    local generation=self.saveGeneration
    task.delay(.3,function() if self.alive and generation==self.saveGeneration then self:Save() end end)
end
function app:Connect(signal,callback)
    local connection=signal:Connect(function(...)
        setthreadidentity(8)
        if not self.alive then return end
        local ok,message=pcall(callback,...)
        if not ok then self.errors+=1;self.lastError=tostring(message);self.status=tostring(message):gsub("^.-:%d+: ","") end
    end)
    table.insert(self.connections,connection)
    return connection
end
function app:message(value)
    self.status=tostring(value or "Ready")
end
local catalog=Catalog.new()
local movement=Movement.new(config.Movement)
local native=Native.new(catalog,movement)
local worker=Worker.new(catalog,native,movement,function() end)
local scene=Scene.new(catalog)
local visuals=Visuals.new(config.Visuals)
app.catalog,app.movement,app.native,app.worker,app.scene,app.visuals=catalog,movement,native,worker,scene,visuals
local session=_G.StoreBuilderSession
if type(session)=="table" and session.jobId==game.JobId then
    if typeof(session.origin)=="CFrame" then app.origin=session.origin end
    if typeof(session.home)=="CFrame" then app.home=session.home end
    if typeof(session.homeStand)=="CFrame" then app.homeStand=session.homeStand end
    app.customHome=session.customHome==true
    if type(session.placed)=="table" then worker.placed=session.placed end
    if type(session.completed)=="table" then worker.completed=session.completed end
    if type(session.history)=="table" then worker.history=session.history end
end
local function finishCleanup()
    for _,connection in ipairs(app.connections) do connection:Disconnect() end
    table.clear(app.connections)
    worker:destroy()
    movement:destroy()
    catalog:destroy()
    if _G.StoreBuilder==app then _G.StoreBuilder=nil end
end
function app:Unload()
    if not self.alive then return end
    self:Save()
    self.alive=false
    self.planGeneration+=1
    worker:cancel()
    scene:destroy()
    if self.cursor then self.cursor:destroy()end
    visuals:destroy()
    if self.window then self.window:Destroy() end
    local started=os.clock()
    while worker.job and os.clock()-started<4 do movement:update();task.wait(.05) end
    if worker.job then
        task.spawn(function() repeat movement:update();task.wait(.05) until not worker.job;finishCleanup() end)
    else finishCleanup() end
end
if runtime and type(runtime.onCleanup)=="function" then runtime.onCleanup(function() app:Unload() end) end
local ok,Reborn=pcall(function() return assert(loadstring(game:HttpGet("https://raw.githubusercontent.com/Toluwer/Reborn/main/src/Reborn.luau?t=" .. tostring(DateTime.now().UnixTimestampMillis)),"@Reborn"))() end)
if not ok then app:Unload();error(Reborn,0) end
local window=Reborn:CreateWindow({Title="3008",Size=Vector2.new(620,480),AutoScale=true,ToggleKey="K",Parent=player:WaitForChild("PlayerGui")})
app.window=window
local build=window:Tab("Build","home")
local supplies=window:Tab("Supplies","package")
local esp=window:Tab("Visuals","eye")
local character=window:Tab("Player","person-standing")
local settings=window:Tab("Settings","settings")
for _,tab in ipairs({build,supplies,esp,character,settings}) do tab:SetColumns(2) end
local blueprint=build:Section("Blueprint")
local preview=build:Section("Preview")
local placement=build:Section("Placement")
local materials=build:Section("Materials")
local c=app.controls
scene:attach(preview)
local function short(value) return tostring(value):gsub("^.-:%d+: ",""):match("[^\n]+") or "Unavailable" end
function app:UpdateHome()
    if not self.origin or not self.plan or self.customHome then return end
    self.home=self.origin*CFrame.new(self.plan.storage)
    self.homeStand=self.origin*CFrame.new(0,self.plan.floorTop+3,-self.plan.depth/4)
end
function app:Manifest()
    if not self.plan then return end
    local lines={}
    local names={}
    for name in pairs(self.plan.materials) do table.insert(names,name) end
    table.sort(names)
    for _,name in ipairs(names) do table.insert(lines,name.." ×"..self.plan.materials[name].." | "..catalog:countName(name,worker.placed).." free") end
    c.materials:Set(table.concat(lines,"\n"))
    c.info:Set(string.format("%d pieces\n%.1f × %.1f × %.1f studs",self.plan.count,self.plan.boundsSize.X,self.plan.boundsSize.Y,self.plan.boundsSize.Z))
end
function app:Rebuild()
    if not self.ready then return end
    if worker.job then self:message("Task running");return end
    self.planGeneration+=1
    local generation=self.planGeneration
    self.preparing=true
    self:message("Preview")
    task.spawn(function()
        local success,message=pcall(function()
            local plan=Planner.create(catalog,config.Build.Type,config.Build.Complexity,config.Build.Type=="Sky base" and config.Build.Height or nil)
            local _,_,root=movement:character()
            assert(root,"Character unavailable")
            if not self.origin then
                local point=scene:under(root.Position) or root.Position-Vector3.new(0,3,0)
                self.origin=CFrame.new(point)*CFrame.Angles(0,math.rad(config.Build.Rotation),0)
            end
            local active=function() return self.alive and self.planGeneration==generation end
            if not scene:build(plan,self.origin,active) then return end
            if not active() then return end
            self.plan=plan
            scene:show(config.Build.Preview)
            self:UpdateHome()
            self:Manifest()
        end)
        if self.alive and generation==self.planGeneration then
            self.preparing=false
            self:message(success and "Ready" or short(message))
            self:ScheduleSave()
        end
    end)
end
function app:SchedulePlan()
    self.pendingPlan=(self.pendingPlan or 0)+1
    local generation=self.pendingPlan
    task.delay(.12,function() if self.alive and self.pendingPlan==generation then self:Rebuild() end end)
end
function app:SetOrigin(origin)
    if worker.job then self:message("Task running");return end
    self.origin=origin
    scene:move(origin)
    self:UpdateHome()
    self:message("Ready")
    self:ScheduleSave()
end
function app:Here()
    local _,_,root=movement:character()
    if not root then self:message("Character unavailable");return end
    local point=scene:under(root.Position)
    if not point then self:message("No surface");return end
    self:SetOrigin(CFrame.new(point)*CFrame.Angles(0,math.rad(config.Build.Rotation),0))
end
function app:AutoPlace()
    if not self.plan or worker.job or self.preparing then return end
    self.preparing=true
    self:message("Finding site")
    task.spawn(function()
        local success,origin=pcall(function() return scene:findSite(self.plan,config.Build.Rotation,function() return self.alive end) end)
        if not self.alive then return end
        self.preparing=false
        if success and origin then self:SetOrigin(origin) else self:message(success and "No clear site" or short(origin)) end
    end)
end
function app:Build()
    if not self.ready or not self.plan or not self.origin or self.preparing then return end
    scene:show(false)
    local started,message=worker:build(self.plan,self.origin)
    self:message(started and "Building" or message)
end
function app:Cancel()
    worker:cancel()
    self.picking=false
    self:message(worker.job and "Cancelling" or "Ready")
    if c.autoFood then c.autoFood:Set(false) end
end
function app:Collect(looped)
    if not self.ready or self.preparing then return end
    local started,message=worker:collect(self.home,self.homeStand,config.Supplies.Batch,looped)
    self:message(started and "Collecting" or message)
    if not started and c.autoFood then c.autoFood:Set(false) end
end
function app:ReturnHome()
    if worker.job then self:message("Task running");return end
    local destination=self.homeStand or self.home and self.home*CFrame.new(0,3,0)
    if not destination then self:message("Set a home point");return end
    movement:beginTravel()
    local success,message=pcall(function() movement:teleport(destination);task.wait(.15) end)
    movement:endTravel()
    if not success then self:message(short(message)) end
end
c.kind=blueprint:Dropdown({Text="Base",Options=Planner.Types,Value=config.Build.Type,Callback=function(value)config.Build.Type=value;app:SchedulePlan()end})
app.cursor=Mouse.new(window.Gui,c.kind._row)
c.complexity=blueprint:Dropdown({Text="Complexity",Options=Planner.Complexities,Value=config.Build.Complexity,Callback=function(value)config.Build.Complexity=value;app:SchedulePlan()end})
c.height=blueprint:Slider({Text="Sky height",Min=12,Max=120,Step=2,Value=config.Build.Height,Suffix=" studs",Callback=function(value)config.Build.Height=value;app:SchedulePlan()end})
local actions=blueprint:Row()
c.build=actions:Button({Text="Build",Callback=function()app:Build()end})
c.cancel=actions:Button({Text="Cancel",Callback=function()app:Cancel()end})
c.progress=blueprint:ProgressBar({Text="0 / 0",Min=0,Max=1,Value=0,ShowValue=false,Duration=.1})
c.status=blueprint:Paragraph({Text="Indexing"})
c.info=preview:Paragraph({Text="—"})
local viewButtons=preview:Row()
viewButtons:Button({Text="Rotate",Callback=function()scene:rotate(45)end})
preview:Toggle({Text="World preview",Value=config.Build.Preview,Callback=function(value)config.Build.Preview=value;scene:show(value and not worker.job);app:ScheduleSave()end})
local placeButtons=placement:Row()
c.here=placeButtons:Button({Text="Here",Callback=function()app:Here()end})
c.pick=placeButtons:Button({Text="Pick spot",Callback=function()if not worker.job then app.picking=true;app:message("Pick a surface")end end})
c.autoPlace=placement:Button({Text="Auto place",Callback=function()app:AutoPlace()end})
c.rotation=placement:Slider({Text="Rotation",Min=0,Max=345,Step=15,Value=config.Build.Rotation,Suffix="°",Callback=function(value)
    config.Build.Rotation=value
    if app.origin then app:SetOrigin(CFrame.new(app.origin.Position)*CFrame.Angles(0,math.rad(value),0)) end
end})
c.position=placement:Paragraph({Text="—"})
local secondary=placement:Row()
secondary:Button({Text="Undo build",Callback=function()local started,message=worker:undo();if not started then app:message(message)end end})
secondary:Button({Text="Return",Callback=function()app:ReturnHome()end})
c.materials=materials:Paragraph({Text="Indexing"})
local collection=supplies:Section("Collection")
local delivery=supplies:Section("Delivery")
c.autoFood=collection:Toggle({Text="Auto collect",Value=false,Callback=function(value)if value then app:Collect(true)else worker.autoFood=false;if worker.job and worker.job.kind=="Collecting" then worker:cancel()end end end})
collection:Button({Text="Collect now",Callback=function()app:Collect(false)end})
collection:Slider({Text="Batch",Min=1,Max=16,Step=1,Value=config.Supplies.Batch,Callback=function(value)config.Supplies.Batch=value;app:ScheduleSave()end})
c.foodStatus=collection:Paragraph({Text="Ready"})
local homeButtons=delivery:Row()
homeButtons:Button({Text="Use base",Callback=function()app.customHome=false;app:UpdateHome();app:ScheduleSave()end})
homeButtons:Button({Text="Set here",Callback=function()
    local _,_,root=movement:character()
    local point=root and scene:under(root.Position)
    if point then app.customHome=true;app.home=CFrame.new(point);app.homeStand=root.CFrame;app:ScheduleSave() end
end})
delivery:Button({Text="Return home",Callback=function()app:ReturnHome()end})
c.homeInfo=delivery:Paragraph({Text="—"})
local labels=esp:Section("ESP")
local display=esp:Section("Display")
local function toggle(section,text,group,key)
    return section:Toggle({Text=text,Value=group[key],Callback=function(value)group[key]=value;app:ScheduleSave()end})
end
toggle(labels,"Players",config.Visuals,"Players")
toggle(labels,"Entities",config.Visuals,"Entities")
toggle(labels,"Base marker",config.Visuals,"Home")
labels:Slider({Text="Range",Min=100,Max=5000,Step=100,Value=config.Visuals.Range,Suffix=" studs",Callback=function(value)config.Visuals.Range=value;app:ScheduleSave()end})
toggle(display,"Highlights",config.Visuals,"Highlights")
toggle(display,"Names",config.Visuals,"Names")
toggle(display,"Distance",config.Visuals,"Distance")
toggle(display,"Health",config.Visuals,"Health")
local speed=character:Section("Movement")
local protection=character:Section("Protection")
toggle(speed,"Speed",config.Movement,"SpeedEnabled")
speed:Slider({Text="Speed",Min=12,Max=120,Step=1,Value=config.Movement.Speed,Callback=function(value)config.Movement.Speed=value;app:ScheduleSave()end})
toggle(speed,"Jump power",config.Movement,"JumpEnabled")
speed:Slider({Text="Jump power",Min=30,Max=250,Step=5,Value=config.Movement.JumpPower,Callback=function(value)config.Movement.JumpPower=value;app:ScheduleSave()end})
toggle(speed,"Infinite jump",config.Movement,"InfiniteJump")
toggle(speed,"Noclip",config.Movement,"Noclip")
toggle(protection,"No fall damage",config.Movement,"NoFallDamage")
toggle(protection,"Anti AFK",config.Movement,"AntiAFK")
protection:Button({Text="Return home",Callback=function()app:ReturnHome()end})
local environment=settings:Section("Environment")
local scriptSection=settings:Section("Script")
toggle(environment,"Fullbright",config.Visuals,"Fullbright")
toggle(environment,"No fog",config.Visuals,"NoFog")
c.time=environment:Paragraph({Text="—"})
scriptSection:Keybind({Text="Cancel task",Value="F8",Mode="Press",MobileButton=true,MobileLabel="Cancel",Callback=function()if not Input:GetFocusedTextBox()then app:Cancel()end end})
scriptSection:Keybind({Text="Return home",Value="H",Mode="Press",MobileButton=true,MobileLabel="Home",Callback=function()if not Input:GetFocusedTextBox()then app:ReturnHome()end end})
scriptSection:Button({Text="Refresh items",Callback=function()task.spawn(function()catalog:scan(function()return app.alive end);if app.alive then app:Manifest()end end)end})
scriptSection:Button({Text="Unload",Callback=function()app:Unload()end})
app:Connect(Input.InputBegan,function(input,processed)
    if input.KeyCode==Enum.KeyCode.K and not Input:GetFocusedTextBox() then window:Toggle();return end
    if input.KeyCode==Enum.KeyCode.Escape and app.picking then app.picking=false;app:message("Ready");return end
    if processed or not app.picking or (input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch) then return end
    local origin=scene:fromCursor(config.Build.Rotation,Vector2.new(input.Position.X,input.Position.Y))
    if origin then app.picking=false;app:SetOrigin(origin)end
end)
app:Connect(player.CharacterAdded,function()worker:cancel();app.picking=false;c.autoFood:Set(false)end)
local moveClock,visualClock,uiClock=0,0,0
local lastJob=nil
app:Connect(Run.Heartbeat,function(dt)
    moveClock+=dt
    visualClock+=dt
    uiClock+=dt
    if moveClock>=.05 then movement:update();moveClock=0 end
    if visualClock>=.2 then visuals:update(app.home);visualClock=0 end
    if uiClock<.1 then return end
    uiClock=0
    local busy=worker.job~=nil
    local enabled=app.ready and not app.preparing and not busy
    for _,control in ipairs({c.kind,c.complexity,c.rotation,c.here,c.pick,c.autoPlace,c.build}) do control:SetEnabled(enabled)end
    c.height:SetVisible(config.Build.Type=="Sky base")
    c.height:SetEnabled(enabled and config.Build.Type=="Sky base")
    c.cancel:SetEnabled(busy or app.picking)
    if busy then app.status=worker.status
    elseif lastJob then app.status=worker.status;scene:show(config.Build.Preview);app:Manifest();app:Save() end
    lastJob=worker.job
    c.progress:Set(worker.total>0 and worker.done/worker.total or 0)
    c.progress:SetText(worker.done.." / "..worker.total)
    c.status:Set(app.ready and app.status or "Indexing | "..catalog.count)
    c.foodStatus:Set(worker.job and worker.job.kind=="Collecting" and worker.status or "Delivered | "..tostring(worker.delivered or 0))
    if app.origin then c.position:Set(string.format("%.0f, %.0f, %.0f",app.origin.X,app.origin.Y,app.origin.Z))end
    if app.home then c.homeInfo:Set(string.format("%.0f, %.0f, %.0f",app.home.X,app.home.Y,app.home.Z))end
    local serverSettings=game.ReplicatedStorage:FindFirstChild("ServerSettings")
    local time=serverSettings and serverSettings:FindFirstChild("TimeSettings")
    if time then c.time:Set("Day "..tostring(time:GetAttribute("CurrentDay") or "—").." | "..tostring(time:GetAttribute("TimeState") or "—"))end
end)
function app:Diagnostics()
    return {version="1.0",ready=self.ready,preparing=self.preparing,status=worker.job and worker.status or self.status,catalog=catalog.count,kind=self.plan and self.plan.kind,complexity=self.plan and self.plan.complexity,pieces=self.plan and self.plan.count,done=worker.done,total=worker.total,busy=worker.job~=nil,requests=native.requests,delivered=worker.delivered or 0,esp=visuals.count,errors=self.errors,lastError=self.lastError,holding=player:GetAttribute("IsHolding")}
end
task.spawn(function()
    local success,message=pcall(function()catalog:scan(function()return app.alive end)end)
    if not app.alive then return end
    if not success then app:message(short(message));return end
    app.ready=true
    app:Rebuild()
    task.delay(.4,function()if app.alive then for _,tab in ipairs({build,supplies,esp,character,settings})do tab._scroller.CanvasPosition=Vector2.zero end end end)
end)
return app
