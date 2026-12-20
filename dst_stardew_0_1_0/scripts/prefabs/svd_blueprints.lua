local T = require("svd_locale").Text
require "prefabutil"

local assets = {
    Asset("ANIM", "anim/blueprint.zip"),
    Asset("INV_IMAGE", "blueprint"),
}

local function onteach(inst, learner)
    learner:PushEvent("learnrecipe", { teacher = inst, recipe = inst.components.teacher.recipe })
end

local function make_sketch(recipe, display_name)
    return function()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank("blueprint")
        inst.AnimState:SetBuild("blueprint")
        inst.AnimState:PlayAnimation("idle")
        MakeInventoryFloatable(inst, "med", nil, 0.75)
        inst.scrapbook_proxy = "blueprint"
        inst.pickupsound = "paper"
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end

        inst:AddComponent("inspectable")
        inst.components.inspectable.getstatus = function() return "COMMON" end
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem:ChangeImageName("blueprint")
        inst:AddComponent("named")
        inst.components.named:SetName(display_name)
        if recipe ~= nil then
            inst:AddComponent("erasablepaper")
            inst:AddComponent("teacher")
            inst.components.teacher:SetRecipe(recipe)
            inst.components.teacher.onteach = onteach
        else
            inst.components.inspectable:SetDescription(T("这张图纸是预留商品，尚无可学习的配方。"))
        end
        inst:AddComponent("fuel")
        inst.components.fuel.fuelvalue = TUNING.SMALL_FUEL
        MakeSmallBurnable(inst, TUNING.SMALL_BURNTIME)
        MakeSmallPropagator(inst)
        MakeHauntableLaunch(inst)
        return inst
    end
end

return Prefab("svd_keg_sketch", make_sketch("svdf_keg", STRINGS.NAMES.SVD_KEG_SKETCH), assets),
    Prefab("svd_solar_sketch", make_sketch("svdpower_solar", STRINGS.NAMES.SVD_SOLAR_SKETCH), assets),
    Prefab("svd_storage_sketch", make_sketch("svdpower_storage", STRINGS.NAMES.SVD_STORAGE_SKETCH), assets),
    Prefab("svd_rod_sketch", make_sketch("svdpower_rod", STRINGS.NAMES.SVD_ROD_SKETCH), assets),
    Prefab("svd_sprinkler1_sketch", make_sketch("svd_sprinkler1", STRINGS.NAMES.SVD_SPRINKLER1_SKETCH), assets),
    Prefab("svd_sprinkler2_sketch", make_sketch("svd_sprinkler2", STRINGS.NAMES.SVD_SPRINKLER2_SKETCH), assets),
    Prefab("svd_sprinkler3_sketch", make_sketch("svd_sprinkler3", STRINGS.NAMES.SVD_SPRINKLER3_SKETCH), assets),
    Prefab("svd_farm_basic_sketch", make_sketch("svd_farm_basic", STRINGS.NAMES.SVD_FARM_BASIC_SKETCH), assets),
    Prefab("svd_farm_advanced_sketch", make_sketch("svd_farm", STRINGS.NAMES.SVD_FARM_ADVANCED_SKETCH), assets),
    Prefab("svd_meatrack_sketch", make_sketch("svd_meatrack_build", STRINGS.NAMES.SVD_MEATRACK_SKETCH), assets),
    Prefab("svd_wanderer_stall_sketch", make_sketch("svd_wanderer_stall", STRINGS.NAMES.SVD_WANDERER_STALL_SKETCH), assets),
    Prefab("svd_reserved_one_sketch", make_sketch("svd_sprinkler2", STRINGS.NAMES.SVD_SPRINKLER2_SKETCH), assets),
    Prefab("svd_reserved_two_sketch", make_sketch("svdpower_rod", STRINGS.NAMES.SVD_ROD_SKETCH), assets),
    Prefab("svd_shipping_bin_advanced_sketch", make_sketch("svd_shipping_bin_advanced", STRINGS.NAMES.SVD_SHIPPING_BIN_ADVANCED_SKETCH), assets),
    Prefab("svdpower_gold_extractor_sketch", make_sketch("svdpower_gold_extractor", STRINGS.NAMES.SVDPOWER_GOLD_EXTRACTOR_SKETCH), assets)
