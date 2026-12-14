local T = require("svd_locale").Text
require "prefabutil"

local atlas = "images/svd_reward_items.xml"

local function make_item(prefab, display_name, description)
    return function()
        local inst = CreateEntity()
        inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank(prefab)
        inst.AnimState:SetBuild(prefab)
        inst.AnimState:PlayAnimation("idle")
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end

        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = atlas
        inst.components.inventoryitem.imagename = prefab
        inst:AddComponent("stackable")
        inst.components.stackable.maxsize = TUNING.STACK_SIZE_SMALLITEM
        inst:AddComponent("named")
        inst.components.named:SetName(display_name)
        inst:AddComponent("fuel")
        inst.components.fuel.fuelvalue = TUNING.SMALL_FUEL
        inst.components.inspectable:SetDescription(description)
        MakeSmallBurnable(inst, TUNING.SMALL_BURNTIME)
        MakeSmallPropagator(inst)
        MakeHauntableLaunch(inst)
        return inst
    end
end

return Prefab("svd_wanderer_stall_permit", make_item(
    "svd_wanderer_stall_permit", STRINGS.NAMES.SVD_WANDERER_STALL_PERMIT,
    T("任务板每日任务的稀有奖励，用于建造流浪商人摊位。")), { Asset("ANIM", "anim/svd_wanderer_stall_permit.zip") }),
    Prefab("svd_wanderer_unlock_stone", make_item(
    "svd_wanderer_unlock_stone", STRINGS.NAMES.SVD_WANDERER_UNLOCK_STONE,
    T("给予流浪商人，可按顺序解锁一项新商品。每次只消耗一个。")), { Asset("ANIM", "anim/svd_wanderer_unlock_stone.zip") })
