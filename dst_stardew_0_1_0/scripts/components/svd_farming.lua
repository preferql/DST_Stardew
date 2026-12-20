local F=require("svd_farming_rules")
local Farming=Class(function(self,inst)
    self.inst=inst
    self.xp=0
end)
function Farming:Snapshot()
    local level=F.Level(self.xp)
    return {level=level,xp=self.xp,goal=F.thresholds[level+1]}
end
local rewards={{2,"svd_sprinkler1"},{5,"svdf_keg"},{6,"svd_sprinkler2"}}
function Farming:Learn()
    local builder=self.inst.components.builder
    if not builder then return end
    local level=F.Level(self.xp)
    for _,row in ipairs(rewards) do
        if level>=row[1] and not table.contains(builder.recipes,row[2]) then
            builder:UnlockRecipe(row[2],true)
        end
    end
end
function Farming:Harvest(key)
    local amount=F.xp[key]
    if not amount then return end
    local previous=F.Level(self.xp)
    self.xp=math.min(F.thresholds[#F.thresholds],self.xp+amount)
    if F.Level(self.xp)>previous then self:Learn() end
end
function Farming:OnSave() return {xp=self.xp} end
function Farming:OnLoad(data)
    self.xp=math.clamp(math.floor(tonumber(data and data.xp) or 0),0,F.thresholds[#F.thresholds])
    self.inst:DoTaskInTime(0,function() self:Learn() end)
end
return Farming
