local Ring=Class(function(self,inst) self.inst=inst end)
function Ring:Enabled() return self.inst._svd_ring_enabled:value() end
function Ring:Set(show)
    self.inst._svd_ring_enabled:set(show==true)
    if not TheNet:IsDedicated() then self.inst:PushEvent("svdworkringdirty") end
end
function Ring:OnSave() return {enabled=self:Enabled()} end
function Ring:OnLoad(data) self:Set(data and data.enabled) end
return Ring
