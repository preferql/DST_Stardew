local T = require("svd_locale").Text
local Cargo = require("svdrail_cargo")
local Shelter = require("svd_shelter")
local Logistics = require("svd_logistics")
local CropSeeds = require("svd_crop_seeds")

local GROUPS = {
    { name = T("农田作物"), enabled = true },
    { name = T("草"), enabled = true, prefabs = { grass = true, grassgekko = true } },
    { name = T("浆果"), enabled = true, prefabs = { berrybush = true, berrybush2 = true, berrybush_juicy = true } },
    { name = T("树枝"), enabled = false, prefabs = { sapling = true, sapling_moon = true, twiggytree = true } },
    { name = T("芦苇"), enabled = false, prefabs = { reeds = true, monkeytail = true } },
    { name = T("石果"), enabled = false, prefabs = { rock_avocado_bush = true } },
}
local IGNORED = { "INLIMBO", "burnt", "withered", "NOCLICK" }
local RADIUS = 15
local COLLECT_ALL = #GROUPS + 1
local AUTO_REPLANT = COLLECT_ALL + 1
local AUTO_FERTILIZE = AUTO_REPLANT + 1
local FERTILIZERS = { spoiled_food = true, poop = true, guano = true }
local STORAGE_IGNORED = { "INLIMBO", "burnt", "placer" }

local harvester = Class(function(self, inst)
    self.inst = inst
    self.enabled = {}
    self.failed = setmetatable({}, { __mode = "k" })
    for i, group in ipairs(GROUPS) do self.enabled[i] = group.enabled end
    self.dead = false
    self.auto_replant = true
    self.inst:DoTaskInTime(0, function()
        if not self.dead then self:SpawnWorker() end
    end)
    self.inst:ListenForEvent("onremove", function()
        if self.worker ~= nil and self.worker:IsValid() then
            self.worker.components.container:DropEverything()
            self.worker:Remove()
        end
    end)
end)

function harvester:GetOptions()
    local options = {}
    for index, group in ipairs(GROUPS) do
        options[index] = { name = group.name, enabled = self.enabled[index] }
    end
    options[COLLECT_ALL] = { name = T("收集全部"), enabled = self.collect_all == true }
    options[AUTO_REPLANT] = { name = T("自动补种"), enabled = self.auto_replant }
    options[AUTO_FERTILIZE] = { name = T("自动施肥"), enabled = self.auto_fertilize == true }
    return options
end

function harvester:Toggle(index)
    if index == COLLECT_ALL then
        self.collect_all = not self.collect_all
    elseif index == AUTO_REPLANT then
        self.auto_replant = not self.auto_replant
    elseif index == AUTO_FERTILIZE then
        self.auto_fertilize = not self.auto_fertilize
    elseif GROUPS[index] ~= nil then
        self.enabled[index] = not self.enabled[index]
    else
        return false
    end
    self.target = nil
    self.fertilizing = nil
    self.next_search = nil
    return true
end

function harvester:SpawnWorker()
    if self.worker ~= nil and self.worker:IsValid() then return end
    local worker = SpawnPrefab("svd_mint_worker")
    self.worker = worker
    self.idle_since = nil
    local x, y, z = self.inst.Transform:GetWorldPosition()
    for _, offset in ipairs({ { 2.8, 0 }, { 0, 2.8 }, { -2.8, 0 }, { 0, -2.8 } }) do
        local rx, rz = x + offset[1], z + offset[2]
        if TheWorld.Map:IsPassableAtPoint(rx, y, rz) then
            self.rest_point = Vector3(rx, y, rz)
            break
        end
    end
    self.rest_point = self.rest_point or Vector3(x - 1, y, z)
    worker.Transform:SetPosition(self.rest_point:Get())
    worker:DoPeriodicTask(.5, function() self:Work() end)
    worker:ListenForEvent("death", function()
        self.dead = true
        Shelter.Reset(self)
        self.target = nil
        self.worker = nil
        worker:DoTaskInTime(2, worker.Remove)
    end)
end

function harvester:Revive()
    if not self.dead then return end
    self.dead = false
    Shelter.Reset(self)
    self:SpawnWorker()
end

function harvester:CanReachTarget(inst)
    return inst ~= nil and inst:IsValid() and not self.failed[inst] and not inst:IsInLimbo()
        and not inst:IsOnOcean() and self.inst:GetDistanceSqToInst(inst) <= RADIUS^2
end

function harvester:IsHarvestable(inst)
    if not self:CanReachTarget(inst) then return false end
    if inst.prefab=="beebox" then
        local h=inst.components.harvestable
        return self.collect_all and h~=nil and h.product=="honey" and h:CanBeHarvested()
    end
    if (inst.prefab=="svdf_keg" or inst.prefab=="svdpower_rod") and not self.collect_all then return false end
    local crop, pickable = inst.components.crop, inst.components.pickable
    if (self.collect_all or self.enabled[1]) and crop ~= nil and crop:IsReadyForHarvest() then return true end
    if pickable == nil or not pickable:CanBePicked() then return false end
    if self.collect_all then return true end
    if self.enabled[1] and inst:HasTag("farm_plant") then return true end
    for index = 2, #GROUPS do
        if self.enabled[index] and GROUPS[index].prefabs[inst.prefab] then return true end
    end
    return false
end

function harvester:IsLooseItem(inst)
    if not self.collect_all or not self:CanReachTarget(inst) then return false end
    local item = inst.components.inventoryitem
    local replica = inst.replica ~= nil and inst.replica.inventoryitem or nil
    return item ~= nil and item.owner == nil and item.cangoincontainer and not item.canonlygoinpocket
        and not inst:HasAnyTag("heavy", "catchable", "fire", "smolder", "spider")
        and (replica ~= nil and replica:CanBePickedUp(self.worker) or replica == nil and item.canbepickedup)
end

function harvester:CanCollect(inst)
    return self:IsHarvestable(inst) or self:IsLooseItem(inst)
end

function harvester:NeedsFertilizer(inst)
    if not self.auto_fertilize or not self:CanReachTarget(inst) or inst:HasAnyTag("burnt", "farm_plant")
        or inst.components.crop ~= nil or inst.components.farming_manager ~= nil then return false end
    if inst:HasTag("svd_farmplot") then
        local grower = inst.components.grower
        return grower ~= nil and grower:IsEmpty() and not grower:IsFertile()
    end
    local plant = inst.components.pickable
    local withering = inst.components.witherable
    return plant ~= nil and plant.max_cycles ~= nil and plant.max_cycles > 0
        and not (withering ~= nil and withering:IsWithered())
        and plant:IsBarren() and plant:CanBeFertilized()
end

local function fertilizer_in(box, needs_soil_cycles)
    if box == nil or box:IsOpen() then return end
    for slot = 1, box:GetNumSlots() do
        local item = box:GetItemInSlot(slot)
        if item ~= nil and FERTILIZERS[item.prefab] and item.components.fertilizer ~= nil
            and (not needs_soil_cycles or (item.components.fertilizer.soil_cycles or 0) > 0) then
            return item
        end
    end
end

function harvester:FindFertilizer(needs_soil_cycles)
    local item = fertilizer_in(self.worker.components.container, needs_soil_cycles)
        or fertilizer_in(self.inst.components.container, needs_soil_cycles)
    if item ~= nil then return item end
    local x, y, z = self.inst.Transform:GetWorldPosition()
    local closest, distance
    for _, source in ipairs(TheSim:FindEntities(x, y, z, RADIUS, nil, STORAGE_IGNORED, { "chest", "structure" })) do
        local portable = source.components.inventoryitem
        if source ~= self.inst and (portable == nil or portable.owner == nil) then
            local candidate = fertilizer_in(source.components.container, needs_soil_cycles)
            if candidate ~= nil then
                local d = self.worker:GetDistanceSqToInst(source)
                if distance == nil or d < distance then closest, distance = candidate, d end
            end
        end
    end
    return closest
end

function harvester:Fertilize(target)
    if not self:NeedsFertilizer(target) then return false end
    local fertilizer = self:FindFertilizer(target:HasTag("svd_farmplot"))
    if fertilizer == nil then return false end
    return ACTIONS.FERTILIZE.fn({ doer = self.worker, target = target, invobject = fertilizer })
end

function harvester:FindTarget(fertilize_only)
    local x, y, z = self.inst.Transform:GetWorldPosition()
    local best, distance, best_fertilize
    local supplies = {}
    local ignored = self.auto_fertilize and STORAGE_IGNORED or IGNORED
    for _, candidate in ipairs(TheSim:FindEntities(x, y, z, RADIUS, nil, ignored)) do
        local collect = not fertilize_only and not candidate:HasAnyTag("withered", "NOCLICK") and self:CanCollect(candidate)
        local fertilize = not collect and self:NeedsFertilizer(candidate)
        if fertilize then
            local soil = candidate:HasTag("svd_farmplot")
            if supplies[soil] == nil then
                local item = fertilize_only and fertilizer_in(self.worker.components.container, soil) or nil
                if not fertilize_only then item = self:FindFertilizer(soil) end
                supplies[soil] = item ~= nil
            end
            fertilize = supplies[soil]
        end
        if collect or fertilize then
            local d = self.worker:GetDistanceSqToInst(candidate)
            if distance == nil or d < distance then best, distance, best_fertilize = candidate, d, fertilize end
        end
    end
    return best, best_fertilize
end

function harvester:Unload()
    local carried = self.worker.components.container
    local storage = self.inst.components.container
    local plan = Cargo.Plan(Cargo.Manifest(carried), storage, true)
    local economy = TheWorld.components.svd_economy
    Cargo.Move(carried, storage, plan, function(_, _, harvested)
        if harvested > 0 and economy ~= nil then
            economy:RecordQuestEvent(self.owner, "auto_harvest", self.inst)
        end
    end)
    return carried:NumItems() == 0
end

function harvester:HarvestIntoContainer(worker, target)
    if not self:IsHarvestable(target) then return false,"not ready" end
    local carried = worker.components.container
    local crop = target.components.crop
    local component = crop ~= nil and crop:IsReadyForHarvest() and crop or target.components.pickable
    local hive=target.prefab=="beebox"
    if hive then component=target.components.harvestable end
    local action = (hive or component == crop) and component.Harvest or component.Pick
    local original=worker.components.inventory
    -- Native harvesting calls inventory:GiveItem. Route that call to the same
    -- nine slots that players open, without a second saved inventory.
    worker.components.inventory = {
        GiveItem = function(_, item, slot, position)
            Logistics.MarkHarvest(item)
            return carried:GiveItem(item, slot, position, true)
        end,
    }
    -- Preserve hive growth, art and loot. Suppress only the retaliation during this call.
    local bees=hive and target.components.childspawner
    local release=bees and bees.ReleaseAllChildren
    if release then bees.ReleaseAllChildren=function() end end
    local ok, err = pcall(action, component, worker)
    if release then bees.ReleaseAllChildren=release end
    worker.components.inventory = original
    return ok, err
end

local function replant(farm, crop_prefab, worker, storage)
    if farm == nil or crop_prefab == nil or not farm:IsValid() or not farm:HasTag("svd_farmplot")
        or farm:HasTag("burnt") then return end
    local grower = farm.components.grower
    if grower == nil or not grower:IsEmpty() or not grower:IsFertile() then return end
    for _, box in ipairs({ worker.components.container, storage }) do
        for _, entry in ipairs(Cargo.Manifest(box)) do
            local item = entry.item
            if CropSeeds.Matches(item, crop_prefab) then
                local seed = box:RemoveItem(item, false)
                if seed ~= nil then
                    if not grower:PlantItem(seed, worker) then box:GiveItem(seed, entry.slot, nil, true) end
                    return
                end
            end
        end
    end
end

local function wake_for_work(worker)
    if not worker.sg:HasStateTag("mint_resting") then return false end
    worker.sg:GoToState("mint_wake")
    return true
end

local function walk_to(worker, point)
    worker:FacePoint(point)
    local motor = worker.components.locomotor
    motor:GoToPoint(point, nil, false)
    motor:WalkForward()
end

function harvester:Work()
    local worker = self.worker
    if worker == nil or not worker:IsValid() or worker.components.health:IsDead() or worker.sg:HasStateTag("busy") then return end
    local loco = worker.components.locomotor
    if worker.components.container:IsOpen() then
        self.shelter_since=nil
        loco:Stop()
        return
    end
    local carrying = worker.components.container:NumItems() > 0
    if carrying and not self.fertilizing and self.auto_fertilize and fertilizer_in(worker.components.container) ~= nil
        and (self.next_fertilizer_search == nil or GetTime() >= self.next_fertilizer_search) then
        self.target, self.fertilizing = self:FindTarget(true)
        self.next_fertilizer_search = GetTime() + 2
    end
    if carrying and not self.fertilizing then
        self.idle_since = nil
        local storage=self.inst.components.container
        if Shelter.Wet() and storage:IsFull() and worker:GetDistanceSqToInst(self.inst)<=1.7^2
            and #Cargo.Plan(Cargo.Manifest(worker.components.container),storage,true)==0 then
            if Shelter.Rest(self,worker,true) then return end
        elseif Shelter.Wake(self,worker) then return end
        if wake_for_work(worker) then return end
        if worker:GetDistanceSqToInst(self.inst) > 1.7^2 then
            walk_to(worker, self.inst:GetPosition())
        else
            loco:Stop()
            self:Unload()
        end
        return
    end

    local valid = self.fertilizing and self:NeedsFertilizer(self.target) or not self.fertilizing and self:CanCollect(self.target)
    if not valid then
        if self.next_search ~= nil and GetTime() < self.next_search then return end
        self.target, self.fertilizing = self:FindTarget(carrying)
        self.next_search = GetTime() + 2
    end
    local target = self.target
    if target == nil then
        if Shelter.Rest(self,worker,Shelter.Wet()) then return end
        local rest_point = self.rest_point
        if rest_point ~= nil and worker:GetDistanceSqToPoint(rest_point:Get()) > .7^2 then
            self.idle_since = nil
            if not wake_for_work(worker) then walk_to(worker, rest_point) end
        else
            loco:Stop()
            if worker.sg:HasStateTag("idle") then
                self.idle_since = self.idle_since or GetTime()
                if GetTime() - self.idle_since >= 6 then worker.sg:GoToState("mint_rest") end
            end
        end
        return
    end
    self.idle_since = nil
    if Shelter.Wake(self,worker) then return end
    if wake_for_work(worker) then return end
    if worker:GetDistanceSqToInst(target) > 1.3^2 then
        walk_to(worker, target:GetPosition())
        return
    end
    loco:Stop()
    worker:FacePoint(target:GetPosition())
    local fertilizing = self.fertilizing
    worker.sg:GoToState("svdrail_harvest", function()
        local cargo = worker.components.container
        if cargo:IsOpen() then return end
        if fertilizing then
            self:Fertilize(target)
        elseif self:IsHarvestable(target) then
            local crop = target.components.crop
            local farm = crop ~= nil and crop.grower or nil
            local crop_prefab = crop ~= nil and crop.product_prefab or nil
            local ok, result = self:HarvestIntoContainer(worker, target)
            if not ok then
                self.failed[target] = true
                print("[SVD] Harvest action failed for " .. tostring(target.prefab) .. ": " .. tostring(result))
            elseif result and self.auto_replant then
                replant(farm, crop_prefab, worker, self.inst.components.container)
            end
        elseif self:IsLooseItem(target) then
            local previous = Logistics.Get(target)
            Logistics.MarkHarvest(target)
            if not cargo:GiveItem(target, nil, nil, false) then
                if target:IsValid() then Logistics.Set(target, previous) end
                self.failed[target] = true
            end
        end
    end)
    self.target = nil
    self.fertilizing = nil
end

function harvester:OnSave()
    local health = self.worker ~= nil and self.worker.components.health:GetPercent() or nil
    local inventory = self.worker ~= nil and self.worker.components.container or nil
    local data, refs
    if inventory ~= nil then data, refs = inventory:OnSave() end
    return {
        enabled = self.enabled, collect_all = self.collect_all, auto_replant = self.auto_replant,
        auto_fertilize = self.auto_fertilize,
        dead = self.dead, health = health, held = data, owner = self.owner,
    }, refs
end

function harvester:OnLoad(data, newents)
    if data == nil then return end
    self.dead = data.dead == true
    self.collect_all = data.collect_all == true
    self.auto_replant = data.auto_replant ~= false
    self.auto_fertilize = data.auto_fertilize == true
    self.owner = data.owner
    for index in ipairs(GROUPS) do
        if data.enabled ~= nil and data.enabled[index] ~= nil then self.enabled[index] = data.enabled[index] end
    end
    if not self.dead then
        self.inst:DoTaskInTime(0, function()
            self:SpawnWorker()
            if data.health ~= nil then self.worker.components.health:SetPercent(data.health) end
            if data.held ~= nil then self.worker.components.container:OnLoad(data.held, newents) end
        end)
    end
end

return harvester
