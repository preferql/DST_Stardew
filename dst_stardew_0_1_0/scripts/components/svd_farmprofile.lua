local FarmProfile = Class(function(self, inst)
    self.inst = inst
    self.growth_time = TUNING.SEEDS_GROW_TIME
end)

function FarmProfile:SetGrowthTime(seconds)
    if type(seconds) ~= "number" or seconds <= 0 or seconds > TUNING.SEEDS_GROW_TIME * 10 then
        return false
    end
    self.growth_time = seconds
    return true
end

function FarmProfile:GetGrowthTime()
    return self.growth_time
end

function FarmProfile:GetFertilizerUses(prefab)
    if prefab == "poop" or prefab == "guano" then
        return 4
    elseif prefab == "spoiled_food" then
        return 8
    end
end

function FarmProfile:ApplyGrowRate()
    if self.inst.components.grower ~= nil then
        self.inst.components.grower.growrate = self.growth_time / TUNING.SEEDS_GROW_TIME
    end
end

function FarmProfile:OnSave()
    return { version = 1, growth_time = self.growth_time }
end

function FarmProfile:OnLoad(data)
    if data ~= nil and data.version == 1 then
        self:SetGrowthTime(data.growth_time)
    end
    self:ApplyGrowRate()
end

return FarmProfile
