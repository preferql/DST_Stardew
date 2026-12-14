local T = require("svd_locale").Text
require("prefabutil")
local NAME = "svd_lottery_machine"

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()
    MakeObstaclePhysics(inst, .45)
    inst.AnimState:SetBank(NAME)
    inst.AnimState:SetBuild(NAME)
    inst.AnimState:PlayAnimation("idle")
    inst.MiniMapEntity:SetIcon(NAME .. ".tex")
    inst:AddTag("structure")
    inst:SetInherentSceneAction(ACTIONS.SVD_LOTTERY_DRAW)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function(_, viewer)
        return viewer ~= nil and viewer._svd_lottery_day == TheWorld.state.cycles
            and T("今日免费抽取已使用。再抽一次需50金币。")
            or T("今日首次抽取免费。之后每次50金币。")
    end
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(machine)
        machine.components.lootdropper:DropLoot()
        local fx = SpawnPrefab("collapse_small")
        if fx ~= nil then fx.Transform:SetPosition(machine.Transform:GetWorldPosition()) end
        machine:Remove()
    end)
    return inst
end

return Prefab(NAME, fn, { Asset("ANIM", "anim/" .. NAME .. ".zip") }),
    MakePlacer(NAME .. "_placer", NAME, NAME, "idle")
