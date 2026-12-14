local assets = { Asset("ANIM", "anim/pig_king.zip") }

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()

    MakeObstaclePhysics(inst, 2, .5)
    inst.DynamicShadow:SetSize(10, 5)
    inst.MiniMapEntity:SetIcon("pigking.png")
    inst.AnimState:SetBank("Pig_King")
    inst.AnimState:SetBuild("Pig_King")
    inst.AnimState:PlayAnimation("idle", true)
    inst:AddTag("trader")
    inst._svd_tradecount = net_tinybyte(inst.GUID, "svd_template_trader.tradecount", "svd_template_trader.tradedirty")

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")
    inst:AddComponent("trader")
    inst.components.trader:SetAcceptTest(function(_, item)
        return item ~= nil and item.prefab == "cutgrass"
    end)
    inst.components.trader:SetOnAccept(function(trader)
        trader.components.svd_tradeledger:RecordTrade()
    end)
    inst:AddComponent("svd_tradeledger")
    inst:AddComponent("lootdropper")
    return inst
end

return Prefab("svd_template_trader", fn, assets)
