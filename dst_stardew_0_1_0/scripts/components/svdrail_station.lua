local T = require("svd_locale").Text
local Track = require("svdrail_track")
local Cargo = require("svdrail_cargo")
local Logistics = require("svd_logistics")
local Passengers = require("svdrail_passengers")
local stations = {}
local BOX_FULL = T("终点站箱子已满")
local WHEN_FULL = -1
local FREQUENCIES = { [WHEN_FULL] = true, [0] = true, [1] = true, [2] = true, [4] = true, [8] = true, [16] = true }
local TRAVEL_SPEED = 5
local PLAYER_CLEARANCE = 1.3
local BLOCK_WIDTH = .58
local NONBLOCKERS = { "playerghost", "INLIMBO", "NOCLICK", "invisible" }

local function ready_at_source(frequency, box, items)
    return box ~= nil and #items > 0 and (frequency ~= WHEN_FULL or #items == box:GetNumSlots())
end

local function world_time()
    return TheWorld.state.cycles + (TheWorld.state.time or 0)
end

local station = Class(function(self, inst)
    self.inst = inst
    self.source = inst
    self.endpoints = {}
    self.enabled = false
    self.phase = "parked"
    self.fault = nil
    self.route = nil
    self.route_index = 1
    self.frequency = 1
    self.next_departure = nil
    stations[inst] = self
    self.pending_load_name = true
    self:SetName(T("货运站"), true)
    inst:DoTaskInTime(0, function() self.pending_load_name = nil end)
    inst:DoPeriodicTask(1, function() self:CheckDeparture() end)
    self.inst:ListenForEvent("onremove", function()
        stations[inst] = nil
        if self.cart ~= nil and self.cart:IsValid() then
            local box = self.cart.components.container
            for slot = 1, box:GetNumSlots() do
                local cargo = box:RemoveItemBySlot(slot, true)
                if cargo ~= nil then cargo:Remove() end
            end
            self.cart:Remove()
        end
    end)
end)

function station:DropCargo()
    local cart = self.cart
    if cart ~= nil and cart:IsValid() then
        local box = cart.components.container
        box:Close()
        box:DropEverything(cart:GetPosition(), true)
    end
end

function station:ScheduleDeparture()
    local frequency = self.frequency
    self.next_departure = frequency > 0 and (math.floor(world_time()*frequency) + 1)/frequency or nil
end

function station:SetFrequency(frequency)
    if not FREQUENCIES[frequency] or frequency == self.frequency then return false end
    self.frequency = frequency
    self:ScheduleDeparture()
    return true
end

function station:CheckDeparture()
    if not self.enabled or (self.phase ~= "parked" and self.fault ~= BOX_FULL) then return end
    if self.frequency <= 0 then
        local source = self:GetEndpoint("source")
        local box = self.phase == "delivery" and self:GetCart().components.container
            or (source ~= nil and Cargo.FindBox(source) or nil)
        if box == nil then return end
        local items = Cargo.Manifest(box)
        if self.phase ~= "delivery" and not ready_at_source(self.frequency, box, items) then return end
        if self.fault == BOX_FULL and #items > 0 then
            local destination = self:GetEndpoint("destination")
            local receiving = destination ~= nil and Cargo.FindBox(destination) or nil
            if receiving == nil or #Cargo.Plan(items, receiving, true) == 0 then return end
        end
    elseif self.next_departure == nil or world_time() < self.next_departure then
        return
    end
    self:ScheduleDeparture()
    if self.phase == "parked" then self:Dispatch() else self:Start() end
end

local function exists(inst)
    return inst ~= nil and inst:IsValid() and inst.components.svdrail_station ~= nil
end

local function position(inst)
    local x, _, z = inst.Transform:GetWorldPosition()
    return { x = x, z = z }
end

local function track_at(p)
    return p ~= nil and Track.FindAt(p.x, p.z, .8) or nil
end

function station:GetTrack()
    if self.anchor ~= nil then return track_at(self.anchor) end
    local p = position(self.inst)
    local track = Track.FindAt(p.x, p.z, 3.6)
    if track ~= nil then self.anchor = position(track) end
    return track
end

function station:SetName(name, allow_suffix, restoring)
    local used = {}
    for inst, component in pairs(stations) do
        if inst ~= self.inst and inst:IsValid() and component.name ~= nil
            and (not restoring or not component.pending_load_name) then
            used[component.name] = true
        end
    end
    if used[name] and not allow_suffix then return false end
    if used[name] then
        local base, suffix = name, 2
        repeat
            name = base .. " " .. suffix
            suffix = suffix + 1
        until not used[name]
    end
    self.name = name
    self.inst.components.named:SetName(name)
    for _, component in pairs(stations) do
        for kind, record in pairs(component.endpoints) do
            if component[kind] == self.inst then record.name = name end
        end
    end
    return true
end

function station:ResolveEndpoint(inst)
    if not exists(inst) or Cargo.FindBox(inst) == nil then return nil end
    return inst.components.svdrail_station:GetTrack()
end

function station:SetEndpoint(kind, endpoint)
    if not self:CanConfigure(kind) or endpoint == nil then return false end
    local target = self:ResolveEndpoint(endpoint)
    if target == nil or Track.Path(self:GetTrack(), target) == nil then return false end
    local other = kind == "source" and "destination" or "source"
    if endpoint == self:GetEndpoint(other) then return false end
    self[kind] = endpoint
    self.endpoints[kind] = { name = stations[endpoint].name, position = position(endpoint) }
    self.route = nil
    if self.phase == "parked" then self.fault = nil end
    return true
end

function station:ClearEndpoint(kind)
    if not self:CanConfigure(kind) then return false end
    self[kind], self.endpoints[kind], self.route = nil, nil, nil
    if self.phase == "parked" then self.fault = nil end
    return true
end

function station:GetEndpoint(kind)
    local endpoint, record = self[kind], self.endpoints[kind]
    if not exists(endpoint) and record ~= nil then
        for inst, component in pairs(stations) do
            local p = record.position
            if inst:IsValid() and component.name == record.name and inst:GetDistanceSqToPoint(p.x, 0, p.z) <= .35^2 then
                self[kind], endpoint = inst, inst
                break
            end
        end
    end
    if exists(endpoint) then
        if record ~= nil then record.name = endpoint.components.svdrail_station.name end
        return endpoint
    end
end

function station:IsConfigured(kind)
    return exists(self[kind]) or self.endpoints[kind] ~= nil
end

function station:GetEndpointLabel(kind)
    local endpoint = self:GetEndpoint(kind)
    local record = self.endpoints[kind]
    if endpoint == nil then return record ~= nil and (record.name .. T("（离线）")) or "" end
    local component = endpoint.components.svdrail_station
    local connected = endpoint == self.inst or Track.Path(self:GetTrack(), component:GetTrack()) ~= nil
    return component.name .. (connected and "" or T("（离线）"))
end

function station:CanConfigure(kind)
    return not self.enabled and (self.phase == "parked" or self.phase == "pickup"
        or self.phase == "return" or (kind == "destination" and self.phase == "delivery"))
end

function station:GetCart()
    if self.cart == nil or not self.cart:IsValid() then
        self.cart = SpawnPrefab("svdrail_freight_cart")
    end
    return self.cart
end

function station:SetMotion(cart, moving, blocked)
    self.blocked = blocked == true
    if cart == nil or not cart:IsValid() then return end
    if cart.SvdSetFreightMotion ~= nil then
        cart:SvdSetFreightMotion(moving, self.blocked or self.fault == T("手动暂停"))
    end
    Passengers.SetRollingSound(cart, moving)
end

function station:Park()
    self.phase, self.route, self.fault = "parked", nil, nil
    self.inst:StopUpdatingComponent(self)
    self:SetMotion(self.cart, false, false)
    local home = self:GetTrack()
    if home ~= nil then
        local cart = self:GetCart()
        local p = position(home)
        self.last_track = p
        -- A parked freight cart sits next to the sign and leaves the rail visible.
        local x, _, z = self.inst.Transform:GetWorldPosition()
        cart.Transform:SetPosition(x - 1.25, 0, z)
    end
    self:ScheduleDeparture()
end

function station:Fail(reason)
    self.fault = reason
    self.inst:StopUpdatingComponent(self)
    self:SetMotion(self.cart, false, false)
    if self.phase == "parked" or reason == BOX_FULL then self:ScheduleDeparture() end
    return false
end

function station:Pause()
    self.enabled = false
    return self:Fail(T("手动暂停"))
end

function station:PhaseTarget(phase)
    if phase == "pickup" then return self:ResolveEndpoint(self:GetEndpoint("source")) end
    if phase == "delivery" then return self:ResolveEndpoint(self:GetEndpoint("destination")) end
    return self:GetTrack()
end

function station:Follow(phase, from, keep_position)
    self.phase = phase
    local path = Track.Path(from, self:PhaseTarget(phase))
    if path == nil then return self:Fail(T("轨道断开或站台缺箱")) end
    self.route, self.route_index = path, 1
    self.fault = nil
    local cart = self:GetCart()
    self:SetMotion(cart, false, false)
    if not keep_position then cart.Transform:SetPosition(from.Transform:GetWorldPosition()) end
    self.last_track = position(from)
    self.inst:StartUpdatingComponent(self)
    return true
end

function station:Dispatch()
    local source, destination = self:GetEndpoint("source"), self:GetEndpoint("destination")
    local home, start, finish = self:GetTrack(), self:ResolveEndpoint(source), self:ResolveEndpoint(destination)
    if home == nil or start == nil or finish == nil or source == destination
        or Track.Path(home, start) == nil or Track.Path(start, finish) == nil then
        return self:Fail(T("请设置两个已连轨且有箱的站点"))
    end
    local source_box = Cargo.FindBox(source)
    if source_box == nil then return self:Fail(T("起点缺箱")) end
    local items = Cargo.Manifest(source_box)
    if not ready_at_source(self.frequency, source_box, items) then
        self.fault = nil
        self:ScheduleDeparture()
        return true
    end
    if #Cargo.Plan(items, Cargo.FindBox(destination), true) == 0 then return self:Fail(BOX_FULL) end
    return self:Follow("pickup", home, false)
end

function station:Start()
    if not self:IsConfigured("source") or not self:IsConfigured("destination") then
        return self:Fail(T("请先设置起点和终点"))
    end
    self.enabled = true
    if self.phase == "parked" then return self:Dispatch() end
    if self.fault == T("手动暂停") and self.route ~= nil then
        self.fault = nil
        self:SetMotion(self.cart, false, false)
        self.inst:StartUpdatingComponent(self)
        return true
    end
    return self:Follow(self.phase, track_at(self.last_track), true)
end

function station:Arrive(track)
    if self.phase == "return" then
        self:Park()
        return
    end
    local target = self:GetEndpoint("destination")
    local destination = target ~= nil and Cargo.FindBox(target) or nil
    if destination == nil then self:Fail(T("终点缺箱或已离线")); return end
    local cart = self:GetCart().components.container
    local economy = TheWorld.components.svd_economy
    if self.phase == "pickup" then
        local source = self:GetEndpoint("source")
        local box = source ~= nil and Cargo.FindBox(source) or nil
        if box == nil then self:Fail(T("起点缺箱")); return end
        local items = Cargo.Manifest(box)
        if not ready_at_source(self.frequency, box, items) then self:Follow("return", track, false); return end
        local deliverable = Cargo.Plan(items, destination, true)
        if #deliverable == 0 then self:Fail(BOX_FULL); return end
        local plan = Cargo.Plan(Cargo.RestrictManifest(items, deliverable), cart, true)
        if #plan == 0 or not Cargo.Move(box, cart, plan, nil, nil, true) then
            self:Fail(T("装货受阻"))
            return
        end
        self.delivered_logs = 0
        self:Follow("delivery", track, false)
        return
    end
    local plan = Cargo.Plan(Cargo.Manifest(cart), destination, true)
    local moved = Cargo.Move(cart, destination, plan, function(prefab, count)
        if prefab == "log" then self.delivered_logs = (self.delivered_logs or 0) + count end
        if economy ~= nil then economy:RecordQuestEvent(self.owner, "rail_delivery", self.inst) end
    end, Logistics.RAIL)
    if not moved then self:Fail(T("卸货受阻")); return end
    if #Cargo.Manifest(cart) > 0 then self:Fail(BOX_FULL); return end
    if economy ~= nil and (self.delivered_logs or 0) >= 180 then
        economy:RecordQuestEvent(self.owner, "freight_logs", self.inst)
    end
    self.delivered_logs = nil
    self:Follow("return", track, false)
end

function station:GetStatus()
    if not self:IsConfigured("source") or not self:IsConfigured("destination") then return T("空闲") end
    if not self.enabled then return T("暂停") end
    if self.blocked then return T("玩家挡路") end
    local source, destination = self:GetEndpoint("source"), self:GetEndpoint("destination")
    local home, start, finish = self:GetTrack(), self:ResolveEndpoint(source), self:ResolveEndpoint(destination)
    if Track.Path(home, start) == nil or Track.Path(start, finish) == nil then return T("暂停") end
    local box = Cargo.FindBox(destination)
    local cargo = Cargo.FindBox(source)
    if self.phase == "delivery" then
        if self.cart == nil or not self.cart:IsValid() then return T("暂停") end
        cargo = self.cart.components.container
    end
    local items = Cargo.Manifest(cargo)
    if #items > 0 and #Cargo.Plan(items, box, true) == 0 then return T("终站箱满") end
    if #items == 0 and Cargo.BoxStatus(box) == T("满箱") then return T("终站箱满") end
    if self.fault ~= nil and self.fault ~= BOX_FULL then return T("暂停") end
    return T("运行中")
end

local function clear_travel(p, ux, uz, step)
    local reach = step + PLAYER_CLEARANCE
    local half = reach / 2
    local allowed, blocked = step, false
    for _, player in ipairs(TheSim:FindEntities(p.x + ux*half, 0, p.z + uz*half, half + BLOCK_WIDTH,
        { "player" }, NONBLOCKERS)) do
        local x, _, z = player.Transform:GetWorldPosition()
        local dx, dz = x - p.x, z - p.z
        local ahead = dx*ux + dz*uz
        if ahead >= -.20 and ahead <= reach and math.abs(dx*uz - dz*ux) <= BLOCK_WIDTH then
            local stop = math.max(0, ahead - PLAYER_CLEARANCE)
            if stop <= allowed then allowed, blocked = stop, true end
        end
    end
    return allowed, blocked
end

function station:OnUpdate(dt)
    if not self.enabled or self.fault ~= nil or self.route == nil then return end
    local from = self.route[self.route_index]
    local next_track = self.route[self.route_index + 1]
    if not Track.Valid(from) or (next_track ~= nil and not Track.AreLinked(from, next_track)) then
        self:Fail(T("前方铁轨断开"))
        return
    end
    local cart = self:GetCart()
    local p = position(cart)
    local goal = position(next_track or from)
    local dx, dz = goal.x - p.x, goal.z - p.z
    local distance = math.sqrt(dx*dx + dz*dz)
    local step = math.min(distance, TRAVEL_SPEED * dt)
    local blocked = false
    if distance > .001 then
        local ux, uz = dx / distance, dz / distance
        step, blocked = clear_travel(p, ux, uz, step)
        if cart.FacePoint ~= nil then cart:FacePoint(Vector3(goal.x, 0, goal.z)) end
    end
    self:SetMotion(cart, step > .001 and not blocked, blocked)
    if blocked then
        if step > 0 then cart.Transform:SetPosition(p.x + dx*step/distance, 0, p.z + dz*step/distance) end
        return
    end
    if distance <= step then
        cart.Transform:SetPosition(goal.x, 0, goal.z)
        self.last_track = goal
        if next_track ~= nil then self.route_index = self.route_index + 1 end
        if self.route[self.route_index + 1] == nil then self:Arrive(next_track or from) end
    else
        cart.Transform:SetPosition(p.x + dx*step/distance, 0, p.z + dz*step/distance)
    end
end

function station:OnSave()
    self:GetEndpoint("source")
    self:GetEndpoint("destination")
    local data = {
        name = self.name, enabled = self.enabled, phase = self.phase, fault = self.fault,
        source = exists(self.source) and self.source.GUID or nil,
        destination = exists(self.destination) and self.destination.GUID or nil,
        endpoints = self.endpoints,
        anchor = self.anchor, last_track = self.last_track,
        frequency = self.frequency, next_departure = self.next_departure,
        owner = self.owner, delivered_logs = self.delivered_logs,
    }
    local refs = {}
    if data.source ~= nil then refs[#refs + 1] = data.source end
    if data.destination ~= nil then refs[#refs + 1] = data.destination end
    if self.cart ~= nil and self.cart:IsValid() then
        data.cart_position = position(self.cart)
        local cargo, cargo_refs = self.cart.components.container:OnSave()
        data.cargo = cargo
        for _, id in ipairs(cargo_refs or {}) do refs[#refs + 1] = id end
    end
    return data, refs
end

function station:LoadPostPass(newents, data)
    if data == nil then return end
    self.pending_load_name = nil
    self:SetName(data.name or T("货运站"), true, true)
    self.enabled, self.phase, self.fault = data.enabled == true, data.phase or "parked", data.fault
    self.source = newents[data.source] ~= nil and newents[data.source].entity or nil
    self.destination = newents[data.destination] ~= nil and newents[data.destination].entity or nil
    self.endpoints = data.endpoints or {}
    if data.endpoints == nil and self.source == nil then self.source = self.inst end
    for _, kind in ipairs({ "source", "destination" }) do
        local endpoint = self[kind]
        if self.endpoints[kind] == nil and exists(endpoint) and endpoint ~= self.inst then
            self.endpoints[kind] = { name = endpoint.components.svdrail_station.name, position = position(endpoint) }
        end
    end
    self.anchor, self.last_track = data.anchor, data.last_track
    self.frequency = FREQUENCIES[data.frequency] and data.frequency or 1
    self.owner, self.delivered_logs = data.owner, data.delivered_logs
    self.next_departure = data.next_departure or data.next_day
    if self.enabled and self.next_departure == nil then self:ScheduleDeparture() end
    if data.cart_position ~= nil then
        local cart = self:GetCart()
        cart.Transform:SetPosition(data.cart_position.x, 0, data.cart_position.z)
        if data.cargo ~= nil then cart.components.container:OnLoad(data.cargo, newents) end
        if cart.SvdSyncFreightArt ~= nil then cart:SvdSyncFreightArt() end
        if self.fault == T("手动暂停") then self:SetMotion(cart, false, false) end
    end
    self.inst:DoTaskInTime(0, function()
        if self.phase ~= "parked" and self.enabled and self.fault == nil then self:Start() end
    end)
end

return station
