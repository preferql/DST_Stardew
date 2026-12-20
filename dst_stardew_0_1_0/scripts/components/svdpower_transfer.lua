local T = require("svd_locale").Text
local Cargo = require("svdrail_cargo")
local Logistics = require("svd_logistics")
local REACH = 1.75
local CARGO_SLOTS = 9
local SPECIAL_SLOT = CARGO_SLOTS + 1
local FUEL_CAP = 20
local FUEL_LOW = 5
local EXTRACTOR_MINIMUM = 5
local EXTRACTOR_RADIUS = 15

local function amount(item)
    return item.components.stackable ~= nil and item.components.stackable:StackSize() or 1
end

local function box_of(inst)
    if inst ~= nil and inst:IsValid() and inst.components.container ~= nil
        and not inst:HasTag("burnt") then return inst.components.container end
end

local Transfer = Class(function(self, inst)
    self.inst = inst
    self.deployed = false
    self.powered = false
    self.paused = false
    self.binding_output = false
    self.task = inst:DoPeriodicTask(.35, function() self:Update() end)
end)

Transfer.FUEL_SLOT = SPECIAL_SLOT
Transfer.SAMPLE_SLOT = SPECIAL_SLOT
Transfer.SAMPLE_HINT = { CLEAR = 0, OLD_CARGO = 1, NO_MATCH = 2, REJECTED = 3 }

local function restrict_cargo_slots(box, protect_sample)
    local give_item = box.GiveItem
    box.GiveItem = function(container, item, slot, src_pos, drop_on_fail)
        if slot == SPECIAL_SLOT then
            if protect_sample and not container._svd_loading_sample then
                local player = container.currentuser
                if player == nil or not player:HasTag("player") or not container:IsOpenedBy(player) then return false end
            end
            return give_item(container, item, slot, src_pos, drop_on_fail)
        end

        if container:CanTakeItemInSlot(item, slot) then
            if slot ~= nil and container:GetItemInSlot(slot) == nil then
                return give_item(container, item, slot, src_pos, drop_on_fail)
            end

            -- The native implicit loop also scans the special slot.
            if container.acceptsstacks and item.components.stackable ~= nil then
                for index = 1, CARGO_SLOTS do
                    local cargo_slot = slot ~= nil and (slot + index - 2) % CARGO_SLOTS + 1 or index
                    local existing = container:GetItemInSlot(cargo_slot)
                    local stack = existing ~= nil and existing.components.stackable or nil
                    if stack ~= nil and stack:CanStackWith(item) and not stack:IsFull()
                        and container:CanTakeItemInSlot(item, cargo_slot) then
                        item = stack:Put(item, src_pos)
                        if item == nil then return true end
                    end
                end
            end
            for cargo_slot = 1, CARGO_SLOTS do
                if container:GetItemInSlot(cargo_slot) == nil and container:CanTakeItemInSlot(item, cargo_slot) then
                    return give_item(container, item, cargo_slot, src_pos, drop_on_fail)
                end
            end
        end

        -- An invalid slot reaches the native failure and preserves drop_on_fail.
        return give_item(container, item, 0, src_pos, drop_on_fail)
    end
end

function Transfer:UseGoldFuel()
    self.uses_gold = true
    self.fuel = 0
    self.fuel_clock = GetTime()
    restrict_cargo_slots(self.inst.components.container)
end

function Transfer:UseFilterSlot()
    self.uses_filter = true
    local box = self.inst.components.container
    restrict_cargo_slots(box, true)
    local on_load = box.OnLoad
    box.OnLoad = function(container, ...)
        container._svd_loading_sample = true
        local ok, result = pcall(on_load, container, ...)
        container._svd_loading_sample = nil
        if not ok then error(result) end
        return result
    end
end

function Transfer:SamplePrefab()
    local sample = self.uses_filter and self.inst.components.container:GetItemInSlot(SPECIAL_SLOT) or nil
    return sample ~= nil and sample.prefab or nil
end

function Transfer:HasUnmatchedCargo()
    local sample = self:SamplePrefab()
    if sample == nil then return false end
    local box = self.inst.components.container
    for slot = 1, CARGO_SLOTS do
        local item = box:GetItemInSlot(slot)
        if item ~= nil and item.prefab ~= sample then return true end
    end
    return false
end

function Transfer:SetPaused(paused)
    if paused and self.retreat then self.retreat = true end
    self.paused = paused
    if self.inst._svd_turkey_paused ~= nil then self.inst._svd_turkey_paused:set(paused) end
    if paused then self.inst.components.locomotor:Stop() end
end

local function cargo_of(container, sample, last_slot)
    local items = Cargo.Manifest(container, nil, last_slot)
    if sample == nil then return items end
    local matching = {}
    for _, entry in ipairs(items) do
        if entry.item.prefab == sample then matching[#matching + 1] = entry end
    end
    return matching
end

function Transfer:GetSampleHint()
    local hint = Transfer.SAMPLE_HINT
    local sample = self:SamplePrefab()
    if sample == nil then return hint.CLEAR end
    if self:HasUnmatchedCargo() then return hint.OLD_CARGO end
    local source, destination = box_of(self.source), box_of(self.destination)
    if source == nil or destination == nil then return hint.CLEAR end

    local cargo = cargo_of(self.inst.components.container, sample, CARGO_SLOTS)
    if #cargo == 0 then
        cargo = cargo_of(source, sample)
        if #cargo == 0 then return source:IsEmpty() and hint.CLEAR or hint.NO_MATCH end
    end
    for _, entry in ipairs(cargo) do
        for slot = 1, destination:GetNumSlots() do
            if destination:CanTakeItemInSlot(entry.item, slot) then return hint.CLEAR end
        end
    end
    return hint.REJECTED
end

function Transfer:IsHeldBy(player)
    local inventory = player.components.inventory
    return inventory ~= nil and (inventory:GetActiveItem() == self.inst
        or self.inst.components.inventoryitem:GetGrandOwner() == player)
end

function Transfer:Bind(player, box)
    if self.deployed or box == self.inst or not self:IsHeldBy(player) or box_of(box) == nil then return false end
    if self.binding_output then
        if box == self.source then return false end
        self.destination = box
        self.binding_output = false
    else
        self.source = box
        self.destination = nil
        self.binding_output = true
    end
    self:SyncBindings()
    local say = self.binding_output and T("已绑定取物容器。再右键点击存物容器。") or T("已绑定存物容器。右键地面放置。")
    if player.components.talker ~= nil then player.components.talker:Say(say) end
    return true
end

function Transfer:SyncBindings()
    if self.inst._svd_turkey_bound ~= nil then
        self.inst._svd_turkey_bound:set(not self.binding_output and box_of(self.source) ~= nil and box_of(self.destination) ~= nil)
    end
end

function Transfer:ClearBindings()
    self.retreat = nil
    self.source, self.destination, self.binding_output, self.owner = nil, nil, false, nil
    self:SyncBindings()
end

function Transfer:SetDeployed(deployed)
    self.retreat = nil
    self.deployed = deployed
    local inst = self.inst
    if self.uses_gold then self.fuel_clock = GetTime() end
    if not deployed then
        self.powered = false
        self:SetPaused(false)
        inst.components.locomotor:Stop()
        inst.components.container:Close()
    end
    inst.components.container.canbeopened = deployed
    inst.components.inventoryitem.canbepickedup = not deployed
    if deployed then
        inst:AddTag("svdpower_deployed")
        inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    else
        inst:RemoveTag("svdpower_deployed")
        inst:SetInherentSceneAction(nil)
    end
    if inst.SvdSetTurkeyAppearance ~= nil then inst:SvdSetTurkeyAppearance(deployed) end
end

function Transfer:Deploy(player, point)
    if self.deployed or not self:IsHeldBy(player) or point == nil
        or not TheWorld.Map:IsPassableAtPoint(point:Get())
        or player:GetDistanceSqToPoint(point:Get()) > 4^2 then return false end
    if self.binding_output or box_of(self.source) == nil or box_of(self.destination) == nil then
        if player.components.talker ~= nil then player.components.talker:Say(T("请先绑定取物容器和存物容器。")) end
        return false
    end
    local invitem = self.inst.components.inventoryitem
    if invitem:RemoveFromOwner(true) ~= self.inst then return false end
    self.inst.Transform:SetPosition(point:Get())
    self.owner = player.userid
    self:SetDeployed(true)
    return true
end

function Transfer:Retrieve(player)
    if not self.deployed or player.components.inventory == nil then return false end
    local inst = self.inst
    local box, point = inst.components.container, inst:GetPosition()
    self:SetDeployed(false)
    self:ClearBindings()
    box:DropItemBySlot(SPECIAL_SLOT, point, true)
    box:DropEverything(point, true)
    player.components.inventory:GiveItem(inst, nil, point)
    return true
end

function Transfer:PowerPlan()
    if not self.deployed or self.paused or self.inst.components.container:IsOpen()
        or self:HasUnmatchedCargo() then return end
    local source, destination = box_of(self.source), box_of(self.destination)
    if source == nil or destination == nil or source == destination then return end
    local held = self.inst.components.container
    local last_slot = (self.uses_gold or self.uses_filter) and CARGO_SLOTS or nil
    local sample = self:SamplePrefab()
    local carried = cargo_of(held, sample, last_slot)
    if #carried > 0 then
        local into = Cargo.Plan(carried, destination, true)
        if #into > 0 then return held, destination, into end
    else
        local manifest = cargo_of(source, sample)
        local deliverable = Cargo.Plan(manifest, destination, true)
        if #deliverable > 0 then
            local reserve = Cargo.Plan(Cargo.RestrictManifest(manifest, deliverable), held, true, last_slot)
            if #reserve > 0 then return source, held, reserve end
        end
    end
end

function Transfer:WantsPower()
    return self:PowerPlan() ~= nil
end

function Transfer:RefillFuel(source, last_slot)
    local fuel_box = self.inst.components.container
    for _, entry in ipairs(Cargo.Manifest(source, nil, last_slot)) do
        local current = fuel_box:GetItemInSlot(SPECIAL_SLOT)
        local space = FUEL_CAP - (current ~= nil and amount(current) or 0)
        if space <= 0 then return end
        if entry.item.prefab == "goldnugget" then
            local count = math.min(space, amount(entry.item))
            Cargo.Move(source, fuel_box, { { from = entry.slot, to = SPECIAL_SLOT, count = count } })
        end
    end
end

function Transfer:FindFuelSource(box, minimum)
    if box == nil then return end
    local needed = minimum or 1
    for _, entry in ipairs(Cargo.Manifest(box)) do
        if entry.item.prefab == "goldnugget" then
            needed = needed - amount(entry.item)
            if needed <= 0 then return box.inst end
        end
    end
end

function Transfer:FindNearbyExtractor(minimum)
    local inst = self.inst
    local gold = inst.components.container:GetItemInSlot(SPECIAL_SLOT)
    if gold ~= nil and amount(gold) > FUEL_LOW then return end
    local x, y, z = inst.Transform:GetWorldPosition()
    local nearest, distance
    for _, target in ipairs(TheSim:FindEntities(x, y, z, EXTRACTOR_RADIUS, { "svdpower_gold_extractor" },
        { "INLIMBO", "burnt" })) do
        if self:FindFuelSource(box_of(target), minimum or EXTRACTOR_MINIMUM) ~= nil then
            local d = inst:GetDistanceSqToInst(target)
            if distance == nil or d < distance then nearest, distance = target, d end
        end
    end
    return nearest, distance
end

function Transfer:GoldPlan()
    local now = GetTime()
    self.fuel = self.deployed and math.max(0, self.fuel - (now - self.fuel_clock)) or self.fuel
    self.fuel_clock = now
    local inst = self.inst
    local box = inst.components.container
    if not self.deployed or self.paused or box:IsOpen() then return end
    self:RefillFuel(box, CARGO_SLOTS)
    local source = box_of(self.source)
    if source ~= nil and inst:GetDistanceSqToInst(source.inst) <= REACH^2 then self:RefillFuel(source) end

    local reserve = box:GetItemInSlot(SPECIAL_SLOT)
    local low = reserve == nil or amount(reserve) <= FUEL_LOW
    local emergency = reserve == nil and self.fuel <= TUNING.TOTAL_DAY_TIME / 2
    local stranded = reserve == nil and self.fuel <= 0
    -- Finish a loaded trip unless the cat has already run out of fuel.
    if low and (stranded or #Cargo.Manifest(box, 1, CARGO_SLOTS) == 0) then
        local refill_at = self:FindFuelSource(source)
        if refill_at ~= nil and inst:GetDistanceSqToInst(refill_at) > REACH^2 then
            inst.components.locomotor:GoToPoint(refill_at:GetPosition(), nil, false)
            return nil, nil, nil, true
        end
        local extractor, distance = self:FindNearbyExtractor(emergency and 1 or EXTRACTOR_MINIMUM)
        if extractor ~= nil then
            if distance > REACH^2 then
                inst.components.locomotor:GoToPoint(extractor:GetPosition(), nil, false)
                return nil, nil, nil, true
            end
            self:RefillFuel(extractor.components.container)
        end
    end
    local from, to, plan = self:PowerPlan()
    if self.fuel <= 0 then
        local gold = box:GetItemInSlot(SPECIAL_SLOT)
        if from ~= nil and gold ~= nil and gold.prefab == "goldnugget" then
            gold = box:RemoveItem(gold, false)
            if gold ~= nil then
                gold:Remove()
                self.fuel = TUNING.TOTAL_DAY_TIME * 3
            end
        end
    end
    if self.fuel > 0 then return from, to, plan end
end

-- Finish the last delivery even if the grid has already stopped granting power.
-- On short routes, step to one side of the line so both lids remain accessible.
function Transfer:StepAside()
    local source, dest = box_of(self.source), box_of(self.destination)
    if source == nil or dest == nil or source == dest then return false end
    local goal = self.retreat
    if goal == true then
        local a, b = self.source:GetPosition(), self.destination:GetPosition()
        local dx, dz = a.x - b.x, a.z - b.z
        local len = math.sqrt(dx*dx + dz*dz)
        if len < .01 then return false end
        dx, dz = dx / len, dz / len
        local forward = math.min(3.4, len * .5)
        local side = math.sqrt(math.max(0, 3.4^2 - forward^2))
        for _, offset in ipairs({ side, -side, 2.6, -2.6 }) do
            local x = b.x + forward*dx - offset*dz
            local z = b.z + forward*dz + offset*dx
            if TheWorld.Map:IsPassableAtPoint(x, 0, z) then
                goal = Vector3(x, 0, z)
                break
            end
        end
        if goal == true then return false end
        self.retreat = goal
        self.retreat_end = GetTime() + 3
    end
    if GetTime() > self.retreat_end or self.inst:GetDistanceSqToPoint(goal:Get()) <= .65^2 then
        return false
    end
    self.inst.components.locomotor:GoToPoint(goal, nil, false)
    return true
end


function Transfer:Update()
    local inst = self.inst
    if inst._svd_sample_hint ~= nil and inst.components.container:IsOpen() then
        inst._svd_sample_hint:set(self:GetSampleHint())
    end
    local from, to, plan, refuelling
    if self.uses_gold then
        from, to, plan, refuelling = self:GoldPlan()
        inst:SvdSetGoldMark(self.fuel > 0 or inst.components.container:GetItemInSlot(SPECIAL_SLOT) ~= nil)
    elseif self.powered then
        from, to, plan = self:PowerPlan()
    end
    local loco = inst.components.locomotor
    if self.retreat then
        if self.paused or inst.components.container:IsOpen() then
            self.retreat = true
            loco:Stop()
            return
        end
        if from == nil and not refuelling and self:StepAside() then return end
        self.retreat = nil
    end
    if from == nil then
        if self.deployed and not refuelling then loco:Stop() end
        return
    end
    local target = from.inst == inst and to.inst or from.inst
    if inst:GetDistanceSqToInst(target) <= REACH^2 then
        loco:Stop()
        if from.inst == inst then
            local economy = TheWorld.components.svd_economy
            local step = self.source ~= nil and self.source.prefab == "svdrail_harvest_altar"
                and to.inst:HasTag("svd_shipping_bin") and Logistics.DIRECT_TURKEY or Logistics.TURKEY
            local delivered = false
            Cargo.Move(from, to, plan, function()
                delivered = true
                if self.uses_gold and economy ~= nil then economy:RecordQuestEvent(self.owner, "gold_turkey_delivery", inst) end
            end, step)
            if delivered then
                self.retreat = true
                inst:FacePoint(target:GetPosition())
                inst.sg:GoToState("gesture", "drop")
            end
        elseif Cargo.Move(from, to, plan, nil, nil, true) then
            inst:FacePoint(target:GetPosition())
            inst.sg:GoToState("gesture", "take")
            inst.SoundEmitter:PlaySound("dontstarve/wilson/pickup_wood")
        end
    else
        loco:GoToPoint(target:GetPosition(), nil, false)
    end
end

function Transfer:OnSave()
    local data = {
        deployed = self.deployed,
        retreat = self.retreat ~= nil or nil,
        binding_output = self.binding_output,
        fuel = self.fuel,
        paused = self.paused,
        owner = self.owner,
    }
    local refs = {}
    if box_of(self.source) ~= nil then data.source = self.source.GUID; refs[#refs + 1] = data.source end
    if box_of(self.destination) ~= nil then data.destination = self.destination.GUID; refs[#refs + 1] = data.destination end
    return data, refs
end

function Transfer:LoadPostPass(newents, data)
    if data == nil then return end
    self.source = newents[data.source] ~= nil and newents[data.source].entity or nil
    self.destination = newents[data.destination] ~= nil and newents[data.destination].entity or nil
    self.binding_output = data.binding_output == true
    self.owner = data.owner
    if self.uses_gold then self.fuel = data.fuel or 0 end
    self:SetDeployed(data.deployed == true)
    self:SetPaused(self.deployed and data.paused == true)
    self.retreat = self.deployed and data.retreat == true or nil
    self:SyncBindings()
end

return Transfer
