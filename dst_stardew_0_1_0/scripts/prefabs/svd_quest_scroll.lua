local assets = { Asset("ANIM", "anim/svd_quest_scroll.zip") }

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("svd_quest_scroll")
    inst.AnimState:SetBuild("svd_quest_scroll")
    inst.AnimState:PlayAnimation("idle")
    MakeInventoryFloatable(inst, "small")
    inst.pickupsound = "paper"
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = "images/svd_quest_scroll_icon.xml"
    inst.components.inventoryitem.imagename = "svd_quest_scroll"
    return inst
end

return Prefab("svd_quest_scroll", fn, assets)
