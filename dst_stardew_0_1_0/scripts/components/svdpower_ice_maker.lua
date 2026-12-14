local T = require("svd_locale").Text
local Bays = require("svdpower_bays")
local Cargo = require("svdrail_cargo")
local ICE_PER_BATCH = 10

local IceMaker = Class(function(self, inst)
    self.inst = inst
    self.started = true
    inst._svd_extractor_started:set(true)
    self.elapsed = 0
end)

local function find_gold(input)
    for slot = 1, input:GetNumSlots() do
        local item = input:GetItemInSlot(slot)
        if item ~= nil and item.prefab == "goldnugget" then return item end
    end
end

local function room_in_buffer(buffer)
    local item = buffer:GetItemInSlot(1)
    if item == nil then return true end
    local stack = item.components.stackable
    return item.prefab == "ice" and stack ~= nil
        and (stack.originalmaxsize or stack.maxsize) - stack:StackSize() >= ICE_PER_BATCH
end

function IceMaker:Toggle()
    self.started = not self.started
    self.inst._svd_extractor_started:set(self.started)
    if not self.started then
        self.powered = false
        self.inst:SvdSetActivity(false)
    end
end

function IceMaker:FindContainers()
    local output = Bays.Get(self.inst, 1)
    local input = Bays.Get(self.inst, -1)
    return input ~= output and input or nil, output
end

function IceMaker:WantsPower()
    if not self.started then return false end
    local buffer = self.inst.components.container
    local input, output = self:FindContainers()
    return (input ~= nil and find_gold(input) ~= nil and room_in_buffer(buffer))
        or (output ~= nil and #Cargo.Plan(Cargo.Manifest(buffer), output, true) > 0)
end

function IceMaker:Update(powered, elapsed)
    local input, output = self:FindContainers()
    self.inst:SvdSetGoldMark(input ~= nil and find_gold(input) ~= nil)
    self.powered = powered and self.started
    if not self.powered then self.inst:SvdSetActivity(false); return end

    local buffer = self.inst.components.container
    if output ~= nil then
        Cargo.Move(buffer, output, Cargo.Plan(Cargo.Manifest(buffer), output, true))
    end
    local gold = input ~= nil and find_gold(input) or nil
    local running = gold ~= nil and room_in_buffer(buffer)
    self.inst:SvdSetActivity(running)
    if not running then return end
    self.elapsed = math.min(TUNING.TOTAL_DAY_TIME, self.elapsed + (elapsed or 0))
    if self.elapsed < TUNING.TOTAL_DAY_TIME then return end
    local ice = SpawnPrefab("ice")
    if ice == nil then return end
    ice.components.stackable:SetStackSize(ICE_PER_BATCH)
    local fuel = input:RemoveItem(gold, false)
    if fuel == nil then ice:Remove(); return end
    if not buffer:GiveItem(ice, 1, nil, false) then
        input:GiveItem(fuel, nil, nil, true)
        if ice:IsValid() then ice:Remove() end
        return
    end
    fuel:Remove()
    self.inst:SvdSetGoldMark(find_gold(input) ~= nil)
    self.elapsed = 0
    if output ~= nil then
        Cargo.Move(buffer, output, Cargo.Plan(Cargo.Manifest(buffer), output, true))
    end
    self.inst:SvdSetActivity(find_gold(input) ~= nil and room_in_buffer(buffer))
end

function IceMaker:GetStatus()
    if not self.started then return T("已暂停。打开制冰机，点击启动。") end
    local input = self:FindContainers()
    if input == nil or find_gold(input) == nil then return T("在「入」箱放入金块。") end
    if not room_in_buffer(self.inst.components.container) then return T("需要能容纳10块冰的空间。") end
    if not self.powered then return T("等待2点电力。") end
    return string.format(T("正在制冰，进度 %d%%。"), math.floor(100 * self.elapsed / TUNING.TOTAL_DAY_TIME))
end

function IceMaker:OnSave()
    return { started = self.started, elapsed = self.elapsed }
end

function IceMaker:OnLoad(data)
    if data ~= nil then
        self.started, self.elapsed = data.started == true, data.elapsed or 0
        self.inst._svd_extractor_started:set(self.started)
    end
end

return IceMaker
