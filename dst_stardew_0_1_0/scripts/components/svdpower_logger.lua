local T = require("svd_locale").Text
local Cargo = require("svdrail_cargo")
local Shelter = require("svd_shelter")

local RADIUS = 1.2 * TUNING.FIRE_DETECTOR_RANGE
local REACH = 1.7
local EXCLUDED = { "INLIMBO", "fire" }
local PICKUP_EXCLUDED = { "INLIMBO", "NOCLICK", "heavy", "catchable", "fire", "smolder", "spider" }
local TREES = {
    evergreen = "pinecone",
    evergreen_short = "pinecone",
    evergreen_normal = "pinecone",
    evergreen_tall = "pinecone",
    evergreen_sparse = false,
    evergreen_sparse_short = false,
    evergreen_sparse_normal = false,
    evergreen_sparse_tall = false,
    deciduoustree = "acorn",
    deciduoustree_short = "acorn",
    deciduoustree_normal = "acorn",
    deciduoustree_tall = "acorn",
}
local LOGGING_OPTIONS = { T("砍伐常青树"), T("砍伐桦树"), T("砍伐全部"), T("暂停"), T("立即砍伐全部"), T("自动补种") }
local EVERGREEN, BIRCH, ALL, PAUSE, IMMEDIATE, REPLANT = 1, 2, 3, 4, 5, 6

local function can_work(tree, action)
    local work = tree ~= nil and tree:IsValid() and tree.components.workable or nil
    return work ~= nil and work:GetWorkAction() == action and work:CanBeWorked() and not tree:HasTag("fire")
end

local function find_seed(container, prefab)
    for slot = 1, container:GetNumSlots() do
        local item = container:GetItemInSlot(slot)
        if item ~= nil and item.prefab == prefab and item.components.deployable ~= nil then return item, slot end
    end
end

local Logger = Class(function(self, inst)
    self.inst = inst
    self.powered = false
    self.mode = ALL
    self.auto_replant = true
    self.loot = {}
    self.task = inst:DoPeriodicTask(.5, function() self:Work() end)
    inst:ListenForEvent("onremove", function() self:RemoveWorker(true) end)
end)

Logger.RADIUS = RADIUS

function Logger:GetOptions()
    local options = {}
    for index, name in ipairs(LOGGING_OPTIONS) do
        local enabled = index == REPLANT and self.auto_replant or self.mode == index
        options[index] = { name = index == PAUSE and self.paused and T("继续") or name, enabled = enabled,
            toggle = index == REPLANT }
    end
    return options
end

function Logger:WantsPower()
    return not self.paused and (self.mode ~= IMMEDIATE or self.batch ~= nil or self.returning)
end

function Logger:IsImmediateComplete()
    return self.mode == IMMEDIATE and self.batch == nil
end

function Logger:GetStatus()
    if self.paused then return T("已暂停") end
    if self.returning then
        return self.inst.components.container:IsFull() and T("祭坛已满") or T("正在返回卸货")
    end
    if self:IsImmediateComplete() then return T("本轮已完成") end
    if not self.powered then return T("缺少电力") end
    if self.inst.components.container:IsFull() then return T("祭坛已满") end
    if self.worker == nil then return T("等待作业") end
    return self.waiting and T("蒂蒂待命") or T("蒂蒂在岗")
end

function Logger:Toggle(index)
    if LOGGING_OPTIONS[index] == nil then return false end
    if index == REPLANT then
        self.auto_replant = not self.auto_replant
        if not self.auto_replant then self.plant = nil end
        return true
    elseif index == PAUSE then
        self.paused = not self.paused
        if self.paused and self.worker ~= nil then self.worker.components.locomotor:Stop() end
        return true
    end
    self.paused = false
    self.mode = index
    self.batch = nil
    if index == IMMEDIATE then
        self.batch = {}
        local x, y, z = self.inst.Transform:GetWorldPosition()
        for _, tree in ipairs(TheSim:FindEntities(x, y, z, RADIUS, nil, EXCLUDED, { "CHOP_workable", "stump" })) do
            if self:CanChop(tree) or tree:HasTag("stump") and not tree:IsOnOcean() and can_work(tree, ACTIONS.DIG) then
                self.batch[tree] = true
            end
        end
    end
    if not self.chopped then self.tree = nil end
    self.next_search, self.next_loot_search, self.loose = nil, nil, nil
    if index == IMMEDIATE and self.powered and self.worker == nil and not self.inst.components.container:IsFull() then
        self:SpawnWorker()
    end
    return true
end

function Logger:OnRemoveFromEntity()
    self.task:Cancel()
    self:RemoveWorker(true)
end

local function rest_point(inst)
    local x, y, z = inst.Transform:GetWorldPosition()
    for i = 0, 7 do
        local angle = i * math.pi / 4
        local px, pz = x - 2.8*math.cos(angle), z + 2.8*math.sin(angle)
        if TheWorld.Map:IsPassableAtPoint(px, y, pz) and not TheWorld.Map:IsGroundTargetBlocked(Vector3(px, y, pz)) then
            return Vector3(px, y, pz)
        end
    end
    return inst:GetPosition()
end

function Logger:SpawnWorker()
    if self.worker ~= nil and self.worker:IsValid() then return self.worker end
    local worker = SpawnPrefab("svdrail_work_turkey")
    if worker == nil then return end
    self.worker = worker
    self.rest_point = rest_point(self.inst)
    worker.Transform:SetPosition(self.rest_point:Get())
    worker:ListenForEvent("death", function()
        Shelter.Reset(self)
        if self.worker == worker then self.worker = nil end
        self.returning = nil
        self.next_search = GetTime() + 3
        worker:DoTaskInTime(2, worker.Remove)
    end)
    return worker
end

function Logger:RemoveWorker(drop)
    local worker = self.worker
    self.worker, self.returning = nil, nil
    if worker ~= nil and worker:IsValid() then
        if drop then worker.components.container:DropEverything() end
        worker:Remove()
    end
end

function Logger:CanChop(tree)
    if not can_work(tree, ACTIONS.CHOP) or tree:HasTag("stump") or tree:IsOnOcean()
        or self.inst:GetDistanceSqToInst(tree) > RADIUS^2 then return false end
    local seed = TREES[tree.prefab]
    if self.mode == IMMEDIATE then return true end
    if self.mode == EVERGREEN and seed ~= "pinecone" and seed ~= false
        or self.mode == BIRCH and seed ~= "acorn" then return false end
    if seed == nil then return self.mode == ALL end
    if tree:HasTag("burnt") then return true end
    local growth = tree.components.growable
    return growth ~= nil and growth:GetStage() == 3
end

function Logger:FindTree()
    local x, y, z = self.inst.Transform:GetWorldPosition()
    local from = self.worker or self.inst
    local closest, distance, dig
    for _, tree in ipairs(TheSim:FindEntities(x, y, z, RADIUS, nil, EXCLUDED, { "CHOP_workable", "stump" })) do
        local allowed = self.mode ~= IMMEDIATE or self.batch ~= nil and self.batch[tree]
        local stump = self.mode == IMMEDIATE and tree:HasTag("stump") and not tree:IsOnOcean()
            and can_work(tree, ACTIONS.DIG)
        if allowed and (stump or self:CanChop(tree)) then
            local d = from:GetDistanceSqToInst(tree)
            if distance == nil or d < distance then closest, distance, dig = tree, d, stump end
        end
    end
    return closest, dig
end

local function can_pickup(item)
    local inventory = item:IsValid() and item.components.inventoryitem or nil
    return inventory ~= nil and inventory.owner == nil and inventory.canbepickedup and inventory.cangoincontainer
        and not inventory.canonlygoinpocket and not item:IsOnOcean() and not item:IsInLimbo()
        and not item:HasAnyTag(unpack(PICKUP_EXCLUDED))
end

function Logger:FindLoot(now, only_drops)
    local closest, distance
    for item in pairs(self.loot) do
        if not can_pickup(item) then
            self.loot[item] = nil
        else
            local d = (self.worker or self.inst):GetDistanceSqToInst(item)
            if distance == nil or d < distance then closest, distance = item, d end
        end
    end
    if closest ~= nil or only_drops or self.plant ~= nil or self.mode == EVERGREEN or self.mode == BIRCH then
        return closest
    end
    if self.loose ~= nil and can_pickup(self.loose) and self.inst:GetDistanceSqToInst(self.loose) <= RADIUS^2 then
        return self.loose
    end
    self.loose = nil
    if now < (self.next_loot_search or 0) then return end
    self.next_loot_search = now + 2
    local x, y, z = self.inst.Transform:GetWorldPosition()
    for _, item in ipairs(TheSim:FindEntities(x, y, z, RADIUS, { "_inventoryitem" }, PICKUP_EXCLUDED)) do
        if can_pickup(item) then
            local d = (self.worker or self.inst):GetDistanceSqToInst(item)
            if distance == nil or d < distance then closest, distance = item, d end
        end
    end
    self.loose = closest
    return closest
end

function Logger:ReturnHome(worker, storage)
    local loco, carried = worker.components.locomotor, worker.components.container
    if not carried:IsEmpty() then
        self.waiting = nil
        self.returning = true
        if self.sheltered then
            if storage:IsFull() and #Cargo.Plan(Cargo.Manifest(carried), storage, true)==0 then return end
            if Shelter.Wake(self,worker) then return end
        end
        if worker:GetDistanceSqToInst(self.inst) > REACH^2 then
            loco:GoToPoint(self.inst:GetPosition(), nil, false)
            return
        end
        loco:Stop()
        local plan = Cargo.Plan(Cargo.Manifest(carried), storage, true)
        if #plan > 0 and Cargo.Move(carried, storage, plan) then
            self.shelter_since=nil
            worker:FacePoint(self.inst:GetPosition())
            worker.sg:GoToState("gesture", "drop")
            return
        end
        -- A full altar must never discard the contents of Titi's pack.
        if not carried:IsEmpty() then
            Shelter.Rest(self,worker,storage:IsFull())
            return
        end
    end
    self.returning = nil
    if Shelter.Rest(self,worker,storage:IsFull() or Shelter.Wet()) then return end
    local home = self.rest_point
    local distance = worker:GetDistanceSqToInst(self.inst)
    if (distance > 3.6^2 or distance < 2.1^2) and worker:GetDistanceSqToPoint(home:Get()) > .8^2 then
        self.waiting = nil
        loco:GoToPoint(home, nil, false)
    else
        self.waiting = true
        if worker.sg:HasStateTag("moving") or loco:WantsToMoveForward() then loco:Stop() end
    end
end


function Logger:WorkTree(tree, worker, digging)
    local function on_loot(_, data)
        local item = data ~= nil and data.loot or nil
        if item ~= nil then self.loot[item] = true end
    end
    local position = digging and tree:GetPosition() or nil
    worker:ListenForEvent("loot_prefab_spawned", on_loot, tree)
    local work = tree.components.workable
    local ok, err = pcall(work.WorkedBy, work, worker, 1)
    worker:RemoveEventCallback("loot_prefab_spawned", on_loot, tree)
    if not ok then error(err) end
    if digging and not tree:IsValid() then
        self.plant = self.auto_replant and self.seed and { x = position.x, z = position.z, seed = self.seed } or nil
        self.tree, self.chopped = nil, nil
    elseif not digging and tree:IsValid() and tree:HasTag("stump") then
        self.chopped = true
    end
end

local function deploy_seed(seed, worker, planting)
    local point = Vector3(planting.x, 0, planting.z)
    local deployable = seed.components.deployable
    if deployable:Deploy(point, worker) then return true end
    for _, radius in ipairs({ .85, 1.7, 2.5 }) do
        for index = 0, 7 do
            local angle = index * math.pi / 4
            local nearby = Vector3(point.x+radius*math.cos(angle), 0, point.z+radius*math.sin(angle))
            if deployable:Deploy(nearby, worker) then return true end
        end
    end
    return false
end

function Logger:Plant(worker, storage)
    local planting = self.plant
    self.plant = nil
    if not self.auto_replant or not planting.seed then return end
    for _, box in ipairs({ worker.components.container, storage }) do
        local stack, slot = find_seed(box, planting.seed)
        local seed = stack ~= nil and box:RemoveItem(stack, false) or nil
        if seed ~= nil then
            -- The worker can stand on the stump when it collects the last log.
            -- Ignore that worker during the native spacing check.
            local already_ignored = worker:HasTag("NOBLOCK")
            if not already_ignored then worker:AddTag("NOBLOCK") end
            local ok, planted = pcall(deploy_seed, seed, worker, planting)
            if not already_ignored then worker:RemoveTag("NOBLOCK") end
            if not ok then print("[SVD] Logging altar replant failed: " .. tostring(planted)) end
            if (not ok or not planted) and seed:IsValid() then box:GiveItem(seed, slot, nil, true) end
            return
        end
    end
end

function Logger:GetTreeJob(now)
    if self.chopped and can_work(self.tree, ACTIONS.DIG) then return self.tree, true end
    if not self.chopped and self:CanChop(self.tree) then return self.tree, false end
    self.tree, self.chopped = nil, nil
    if now < (self.next_search or 0) then return end
    self.next_search = now + 2
    self.tree, self.chopped = self:FindTree()
    self.seed = self.tree ~= nil and not self.tree:HasTag("burnt") and TREES[self.tree.prefab] or nil
    return self.tree, self.chopped, true
end

function Logger:Work()
    local storage = self.inst.components.container
    local worker = self.worker
    if worker ~= nil and not worker:IsValid() then self.worker, worker = nil, nil end
    if self.paused then
        if worker and self.sheltered and not storage:IsFull() and not Shelter.Wet() then Shelter.Wake(self,worker) end
        self.shelter_since=nil
        return
    end
    if worker==nil and (storage:IsFull() or Shelter.Wet()) then worker=self:SpawnWorker() end

    if worker ~= nil and (worker.sg:HasStateTag("busy") or worker.components.container:IsOpen()) then
        if worker.components.container:IsOpen() then worker.components.locomotor:Stop() self.shelter_since=nil end
        return
    end
    if self:IsImmediateComplete() then
        if worker ~= nil then self:ReturnHome(worker, storage) end
        return
    end
    if not self.powered or storage:IsFull() or self.returning
        or worker ~= nil and worker.components.container:IsFull() then
        if worker ~= nil then self:ReturnHome(worker, storage) end
        return
    end
    local now = GetTime()
    local clearing = self.mode == IMMEDIATE and next(self.batch) ~= nil
    local loot = self:FindLoot(now, clearing)
    local tree, digging
    if self.plant == nil and loot == nil and (self.mode ~= IMMEDIATE or clearing) then
        local searched
        tree, digging, searched = self:GetTreeJob(now)
        if clearing and searched and tree == nil then
            self.batch, clearing, self.next_loot_search = {}, false, nil
            loot = self:FindLoot(now)
        end
    end
    if self.plant == nil and loot == nil and tree == nil then
        if self.mode == IMMEDIATE and not clearing then self.batch = nil end
        if worker ~= nil then self:ReturnHome(worker, storage) end
        return
    end
    self.waiting = nil
    worker = worker or self:SpawnWorker()
    if worker == nil then return end
    if Shelter.Wake(self,worker) then return end
    local position = loot ~= nil and loot:GetPosition() or self.plant ~= nil and Vector3(self.plant.x, 0, self.plant.z)
        or tree:GetPosition()
    local loco = worker.components.locomotor
    if worker:GetDistanceSqToPoint(position:Get()) > REACH^2 then
        loco:GoToPoint(position, nil, false)
        return
    end
    loco:Stop()
    if loot ~= nil then
        worker:FacePoint(position)
        if worker.components.container:GiveItem(loot, nil, nil, false) then
            worker.sg:GoToState("gesture", "take")
            worker.SoundEmitter:PlaySound("dontstarve/wilson/pickup_wood")
        end
        self.loot[loot] = nil
        if self.loose == loot then self.loose = nil end
        self.next_loot_search = nil
    elseif self.plant ~= nil then
        self:Plant(worker, storage)
    else
        worker:FacePoint(position)
        worker.sg:GoToState("svdrail_harvest", { digging = digging, action = function()
            if self.powered and not self.paused and not storage:IsFull() and not worker.components.container:IsFull()
                and not worker.components.container:IsOpen()
                and (digging and self.chopped and can_work(tree, ACTIONS.DIG)
                    or not digging and self:CanChop(tree)) then
                worker.SoundEmitter:PlaySound(digging and "dontstarve/wilson/dig" or "dontstarve/impacts/impact_wood_wall_dull")
                self:WorkTree(tree, worker, digging)
            end
        end })
    end
end

function Logger:OnSave()
    local data = { mode = self.mode, paused = self.paused, auto_replant = self.auto_replant,
        chopped = self.chopped, seed = self.seed, plant = self.plant, loot = {} }
    local refs = {}
    if self.tree ~= nil and self.tree:IsValid() then
        data.tree = self.tree.GUID
        refs[#refs + 1] = data.tree
    end
    for item in pairs(self.loot) do
        if item:IsValid() and not item:IsInLimbo() then
            data.loot[#data.loot + 1] = item.GUID
            refs[#refs + 1] = item.GUID
        end
    end
    if self.batch ~= nil then
        data.batch = {}
        for tree in pairs(self.batch) do
            if tree:IsValid() then
                data.batch[#data.batch + 1] = tree.GUID
                refs[#refs + 1] = tree.GUID
            end
        end
    end
    local worker = self.worker
    data.has_worker = worker ~= nil and worker:IsValid() or nil
    if data.has_worker and not worker.components.container:IsEmpty() then
        local held, item_refs = worker.components.container:OnSave()
        data.held = held
        for _, guid in ipairs(item_refs or {}) do refs[#refs + 1] = guid end
    end
    return data, refs
end

function Logger:LoadPostPass(newents, data)
    self.mode = data.mode == IMMEDIATE and IMMEDIATE or data.mode == EVERGREEN and EVERGREEN
        or data.mode == BIRCH and BIRCH or ALL
    self.paused = data.paused == true
    self.auto_replant = data.auto_replant ~= false
    if self.mode == IMMEDIATE and data.batch ~= nil then
        self.batch = {}
        for _, guid in ipairs(data.batch) do
            if newents[guid] ~= nil then self.batch[newents[guid].entity] = true end
        end
    end
    local tree = data.tree ~= nil and newents[data.tree] or nil
    self.tree = tree ~= nil and tree.entity or nil
    self.chopped, self.seed, self.plant = data.chopped, data.seed, data.plant
    if self.plant ~= nil then self.plant.seed = self.plant.seed or self.seed end
    for _, guid in ipairs(data.loot or {}) do
        if newents[guid] ~= nil then self.loot[newents[guid].entity] = true end
    end
    if data.has_worker or data.held ~= nil then
        local worker = self:SpawnWorker()
        if worker ~= nil and data.held ~= nil then
            worker.components.container:OnLoad(data.held, newents)
            self.returning = true
        end
    end
end

return Logger
