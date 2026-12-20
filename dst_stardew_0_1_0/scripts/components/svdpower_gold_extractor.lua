local T = require("svd_locale").Text
local COST, BATCH = 30, 10

local Extractor = Class(function(self, inst)
    self.inst = inst
    self.started = true
    inst._svd_extractor_started:set(true)
    self.elapsed = 0
    self.pending = 0
end)

local function slot_space(item)
    if item == nil then return TUNING.STACK_SIZE_SMALLITEM end
    if item.prefab ~= "goldnugget" or item.components.stackable == nil then return 0 end
    local stack = item.components.stackable
    return math.max(0, (stack.originalmaxsize or stack.maxsize) - stack:StackSize())
end

function Extractor:HasRoom(count)
    local box = self.inst.components.container
    for i = 1, box:GetNumSlots() do
        count = count - slot_space(box:GetItemInSlot(i))
        if count <= 0 then return true end
    end
    return false
end

function Extractor:Toggle(player)
    local userid = player.userid
    if type(userid) ~= "string" or userid == "" or
        (self.inst._svd_owner_id ~= nil and self.inst._svd_owner_id ~= userid) then
        if player.components.talker ~= nil then player.components.talker:Say(T("只有建造者可以控制提取箱。")) end
        return false
    end
    self.inst._svd_owner_id = userid
    self.inst._svd_owner_name = self.inst._svd_owner_name or player.name
    self.started = not self.started
    self.powered = false
    self.inst._svd_extractor_started:set(self.started)
    return true
end

function Extractor:GetWaitingReason()
    if not self.started then return T("打开箱子，点击启动。") end
    local economy = TheWorld.components.svd_economy
    local owner = self.inst._svd_owner_id
    if self.pending == 0 and (economy == nil or owner == nil or economy:GetCoins(owner) < COST) then
        return T("建造者金币不足，需要30金币。")
    end
    if not self:HasRoom(self.pending > 0 and self.pending or BATCH) then
        return T("箱内需要容纳10个金块的空间。")
    end
end

function Extractor:WantsPower()
    return self:GetWaitingReason() == nil
end

function Extractor:Deliver()
    local box = self.inst.components.container
    for slot = 1, box:GetNumSlots() do
        local count = math.min(self.pending, slot_space(box:GetItemInSlot(slot)))
        if count > 0 then
            local gold = SpawnPrefab("goldnugget")
            if gold == nil then return end
            gold.components.stackable:SetStackSize(count)
            if box:GiveItem(gold, slot, nil, false) then
                self.pending = self.pending - count
            else
                if gold:IsValid() then gold:Remove() end
                return
            end
        end
        if self.pending == 0 then return end
    end
end

function Extractor:Update(powered, elapsed)
    local active = powered and self:WantsPower()
    self.powered = active
    if not active then return end
    if self.pending > 0 then self:Deliver(); return end
    self.elapsed = math.min(TUNING.TOTAL_DAY_TIME, self.elapsed + (elapsed or 0))
    if self.elapsed < TUNING.TOTAL_DAY_TIME then return end
    local economy = TheWorld.components.svd_economy
    if economy.bridge then
        if self.awaiting then return end
        local owner=self.inst._svd_owner_id
        self.awaiting=true
        local accepted=economy.bridge:pay(owner,COST,function(paid)
            self.awaiting=nil
            if not paid or not self.inst:IsValid() or not self.started or self.inst._svd_owner_id~=owner then return false end
            self.elapsed=0
            self.pending=BATCH
            self:Deliver()
            return true
        end)
        if not accepted then self.awaiting=nil end
    elseif economy:SpendCoins(COST, self.inst._svd_owner_id) then
        self.elapsed = 0
        self.pending = BATCH
        self:Deliver()
    end
end

function Extractor:GetStatus()
    return self:GetWaitingReason() or (not self.powered and T("等待1点电力。"))
        or string.format(T("正在提取金块，进度 %d%%。"), math.floor(100*self.elapsed/TUNING.TOTAL_DAY_TIME))
end

function Extractor:OnSave()
    return { started = self.started, elapsed = self.elapsed, pending = self.pending }
end

function Extractor:OnLoad(data)
    if data == nil then return end
    self.started, self.elapsed, self.pending = data.started == true, data.elapsed or 0, data.pending or 0
    self.inst._svd_extractor_started:set(self.started)
end

return Extractor
