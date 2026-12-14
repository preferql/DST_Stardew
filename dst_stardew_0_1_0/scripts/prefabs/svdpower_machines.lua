local T = require("svd_locale").Text
local Bays = require("svdpower_bays")
local Marks = require("svd_device_marks")
local Facing = require("svd_structure_facing")
local Grid = require("svdpower_grid")
local cooking = require("cooking")
require("prefabutil")

local function powered_master(inst, kind)
    inst:AddComponent("svdpower_machine")
    local machine = inst.components.svdpower_machine
    inst.SvdWantsPower = function() return machine:WantsPower() end
    inst.SvdIsPaused = function() return machine.paused end
    inst.SvdSetPowered = function(_, powered)
        machine.powered = powered
        if not powered and kind == "assembler" then machine:SetAssemblerWorking(false) end
    end
    local grid = TheWorld.components.svdpower_world
    grid:Register(inst, kind, nil, 2)
    inst:ListenForEvent("onremove", function() grid:Unregister(inst) end)
    return machine
end

local function appliance(inst)
    Bays.Front(inst)
    inst:SetInherentSceneAltAction(ACTIONS.SVDPOWER_TOGGLE)
end

local function cookpot()
    local inst = Prefabs.cookpot.fn()
    appliance(inst)
    local bolt = Marks.Attach(inst, "svdpower_bolt", "pot", 0, 0, .24)
    Marks.Power(inst, 0, function(i) return not i:HasTag("burnt") end, bolt)
    if bolt ~= nil then
        inst:DoPeriodicTask(.2, function()
            if inst:HasTag("burnt") then bolt:Hide() else bolt:Show() end
        end)
    end
    inst.MiniMapEntity:SetIcon("svdpower_cookpot.tex")
    if not TheWorld.ismastersim then return inst end
    cooking.recipes.svdpower_cookpot = cooking.recipes.cookpot
    local machine = powered_master(inst, "cookpot")
    machine:InitCooker()
    Facing.Preserve(inst)
    return inst
end

local function assembler()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.Transform:SetEightFaced()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon("svdpower_assembler.tex")
    inst.entity:AddNetwork()
    Grid.InstallActivity(inst, 1.9)
    Marks.Power(inst, .97, Marks.Front, nil, .18)
    inst.AnimState:SetBank("svdpower_assembler")
    inst.AnimState:SetBuild("svdpower_assembler")
    inst.AnimState:PlayAnimation("idle")
    MakeObstaclePhysics(inst, .6)
    inst:AddTag("structure")
    inst:AddTag("trader")
    inst:AddTag("alltrader")
    appliance(inst)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("treasurechest")
    inst.components.container.canbeopened = false
    local machine = powered_master(inst, "assembler")
    machine.kind = "assembler"
    machine.paused = true
    inst.components.inspectable.descriptionfn = function()
        local state = machine.paused and T("已暂停") or T("运行中")
        local result = machine.recipe ~= nil and machine.recipe.result or nil
        local name = result ~= nil and (STRINGS.NAMES[string.upper(result)] or result) or T("尚未学习配方")
        return state .. T("。当前配方：") .. name .. T("。暂停时给予一个成品，重新学习配方。")
    end
    inst:AddComponent("trader")
    inst.components.trader.acceptnontradable = true
    inst.components.trader:SetAcceptTest(function(_, item) return machine:CanLearn(item) end)
    inst.components.trader:SetOnAccept(function(_, giver, item) machine:Learn(item, giver) end)
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(i)
        machine:Destroy()
        local fx = SpawnPrefab("collapse_small")
        if fx ~= nil then fx.Transform:SetPosition(i.Transform:GetWorldPosition()) end
        i:Remove()
    end)
    Facing.Preserve(inst)
    return inst
end

local function machine_preview(placer)
    Bays.Front(placer)
    Grid.PreviewPoles(placer)
end

local assets = { Asset("ANIM", "anim/svdpower_assembler.zip") }
return Prefab("svdpower_cookpot", cookpot, nil, { "cookpot" }),
    Prefab("svdpower_assembler", assembler, assets),
    MakePlacer("svdpower_cookpot_placer", "cook_pot", "cook_pot", "idle_empty", nil, nil, nil, nil, Facing.FRONT_OFFSET, nil, machine_preview),
    MakePlacer("svdpower_assembler_placer", "svdpower_assembler", "svdpower_assembler", "idle", nil, nil, nil, nil, Facing.FRONT_OFFSET, "eight", machine_preview)
