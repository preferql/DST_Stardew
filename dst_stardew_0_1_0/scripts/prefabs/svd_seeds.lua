local T = require("svd_locale").Text
require "prefabutil"
local CropSeeds = require("svd_crop_seeds")

local defs = { "carrot", "corn", "pumpkin", "eggplant", "durian", "pomegranate", "dragonfruit", "watermelon" }
local prefabs = {}
local assets = { Asset("INV_IMAGE", "seeds") }
for _, crop in ipairs(defs) do
    local prefab = "svd_" .. crop .. "_seeds"
    local function make_seed(product)
        return function()
            local inst = CreateEntity()
            inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
            MakeInventoryPhysics(inst)
            inst.AnimState:SetBank("seeds"); inst.AnimState:SetBuild("seeds"); inst.AnimState:PlayAnimation("idle")
            inst.AnimState:SetRayTestOnBB(true)
            inst.entity:SetPristine()
            if not TheWorld.ismastersim then return inst end
            inst:AddComponent("inventoryitem")
            inst.components.inventoryitem:ChangeImageName("seeds")
            inst:AddComponent("stackable"); inst.components.stackable.maxsize = TUNING.STACK_SIZE_SMALLITEM
            inst:AddComponent("plantable"); inst.components.plantable.growtime = TUNING.SEEDS_GROW_TIME
            inst.components.plantable.product = product
            inst:AddComponent("inspectable")
            MakeSmallBurnable(inst, TUNING.SMALL_BURNTIME); MakeSmallPropagator(inst)
            MakeHauntableLaunchAndPerish(inst)
            return inst
        end
    end
    table.insert(prefabs, Prefab(prefab, make_seed(crop), assets))
end

local function adaptive_seed()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("seeds")
    inst.AnimState:SetBuild("seeds")
    inst.AnimState:PlayAnimation("idle")
    inst.AnimState:SetRayTestOnBB(true)
    MakeInventoryFloatable(inst)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem:ChangeImageName("seeds")
    inst:AddComponent("named")
    inst:AddComponent("inspectable")
    inst:AddComponent("plantable")
    inst.components.plantable.growtime = TUNING.SEEDS_GROW_TIME
    inst:AddComponent("edible")
    inst.components.edible.foodtype = FOODTYPE.SEEDS
    inst.components.edible.hungervalue = TUNING.CALORIES_TINY / 2
    inst.components.edible.healthvalue = 0
    inst.components.edible.sanityvalue = 0
    inst:AddComponent("perishable")
    inst.components.perishable:SetPerishTime(TUNING.PERISH_SUPERSLOW)
    inst.components.perishable.onperishreplacement = "spoiled_food"
    inst.components.perishable:StartPerishing()
    inst:AddComponent("cookable")
    inst.components.cookable.product = "seeds_cooked"
    MakeSmallBurnable(inst, TUNING.SMALL_BURNTIME)
    MakeSmallPropagator(inst)
    MakeHauntableLaunchAndPerish(inst)

    -- One prefab carries several crops. Keeping these items unstackable keeps
    -- their crop IDs separate when containers merge items.
    inst.SetSvdSeedCrop = function(seed, crop)
        seed.components.plantable.product = crop
        local crop_name = STRINGS.NAMES[string.upper(crop)] or crop
        seed.components.named:SetName(crop_name .. T("种子"))
    end
    inst.OnSave = function(seed, data) data.svd_seed_crop = seed.components.plantable.product end
    inst.OnLoad = function(seed, data)
        if data ~= nil and type(data.svd_seed_crop) == "string" then seed:SetSvdSeedCrop(data.svd_seed_crop) end
    end
    return inst
end

table.insert(prefabs, Prefab(CropSeeds.ADAPTIVE_PREFAB, adaptive_seed, {
    Asset("ANIM", "anim/seeds.zip"), Asset("INV_IMAGE", "seeds"),
}, { "seeds_cooked", "spoiled_food" }))
return unpack(prefabs)
