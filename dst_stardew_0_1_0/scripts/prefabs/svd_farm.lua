require "prefabutil"

local assets = {}

local function setfertility(inst, fert_percent)
    if not inst:HasTag("burnt") then
        inst.AnimState:PlayAnimation(
            (fert_percent <= 0 and "empty") or
            (fert_percent <= .33 and "med2") or
            (fert_percent <= .66 and "med1") or
            "full"
        )
    end
end

local function onhammered(inst, worker)
    inst.components.grower:Reset()
    inst.components.lootdropper:DropLoot()
    SpawnPrefab("collapse_small").Transform:SetPosition(inst.Transform:GetWorldPosition())
    inst:Remove()
end

local function farmfn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()
    inst.AnimState:SetBank("farmplot")
    inst.AnimState:SetBuild("farmplot")
    inst.AnimState:PlayAnimation("full", true)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    inst.MiniMapEntity:SetIcon("svd_farm.tex")
    inst._svd_plantable = net_bool(inst.GUID, "svd_farm.plantable", "svd_farm_plantabledirty")
    inst._svd_plantable:set(true)
    inst:AddTag("structure")
    inst:AddTag("plant")
    inst:AddTag("svd_farmplot")
    inst:AddTag("svd_farm_advanced")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("svd_farmprofile")
    inst.components.svd_farmprofile:SetGrowthTime(120)
    inst:AddComponent("grower")
    inst.components.grower.croppoints = { Vector3(0, 0, 0) }
    inst.components.svd_farmprofile:ApplyGrowRate()
    inst.components.grower.setfertility = setfertility
    inst.components.grower.max_cycles_left = 30
    inst.components.grower.cycles_left = 30
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(onhammered)
    return inst
end

return Prefab("svd_farm", farmfn, assets), MakePlacer("svd_farm_placer", "farmplot", "farmplot", "full", true, nil, nil, nil, 90)
