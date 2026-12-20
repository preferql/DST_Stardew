local function Attach(inst,radius)
    inst._svd_ring_enabled=net_bool(inst.GUID,"svd_workring.enabled","svdworkringdirty")
    if TheNet:IsDedicated() then return end
    local marker
    local function clear()
        if marker and marker:IsValid() then marker:Remove() end
        marker=nil
    end
    local function refresh()
        if not inst._svd_ring_enabled:value() then clear() return end
        if marker and marker:IsValid() then return end
        marker=require("svdpower_grid").RangeMarker(radius)
        marker.entity:SetParent(inst.entity)
        marker.Transform:SetPosition(0,0,0)
    end
    inst:ListenForEvent("onremove",clear)
    inst:ListenForEvent("svdworkringdirty",refresh)
    inst:DoTaskInTime(0,refresh)
end
return {Attach=Attach}
