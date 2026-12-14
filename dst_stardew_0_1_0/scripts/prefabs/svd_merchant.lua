local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddNetwork()
    inst:AddTag("NOCLICK")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    -- Old worlds can still load this name. Return the retired stall's
    -- materials once; exchange NPCs now belong to the territory lamp.
    inst.persists = false
    inst:DoTaskInTime(0, function()
        local x, y, z = inst.Transform:GetWorldPosition()
        for _, refund in ipairs({ { "log", 16 }, { "cutgrass", 6 } }) do
            local item = SpawnPrefab(refund[1])
            if item ~= nil then
                item.components.stackable:SetStackSize(refund[2])
                item.Transform:SetPosition(x, y, z)
            end
        end
        inst:Remove()
    end)
    return inst
end

return Prefab("svd_merchant", fn)
