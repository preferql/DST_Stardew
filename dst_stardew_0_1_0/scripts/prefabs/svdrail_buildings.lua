local Cargo = require("svdrail_cargo")
local Shelter = require("svd_shelter")
local Track = require("svdrail_track")
local Facing = require("svd_structure_facing")
require("prefabutil")

local function use_art(inst, bank)
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation("idle")
end

local function new_entity(bank, tag)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    if bank ~= "svdrail_freight_cart" then
        inst.entity:AddMiniMapEntity()
        local directional = bank == "svdrail_platform" or bank == "svdrail_control"
        inst.MiniMapEntity:SetIcon(bank == "svdrail_platform" and "svdrail_platform_map.tex"
            or bank .. (directional and "_v2.tex" or ".tex"))
    end
    inst.entity:AddNetwork()
    if bank == "svdrail_platform" or bank == "svdrail_control" then
        inst.Transform:SetEightFaced()
    elseif bank == "svdrail_freight_cart" then
        inst.Transform:SetFourFaced()
    end
    use_art(inst, bank)
    inst:AddTag(tag)
    return inst
end

local function hammer(inst)
    if inst.components.svdrail_station ~= nil then inst.components.svdrail_station:DropCargo() end
    if inst.components.container ~= nil then inst.components.container:DropEverything() end
    inst.components.lootdropper:DropLoot()
    inst:Remove()
end

local function standard_structure(inst)
    inst:AddComponent("inspectable")
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(hammer)
end

local function add_bay_overlay(inst)
    if TheNet:IsDedicated() then return end
    local floor = CreateEntity()
    floor.entity:AddTransform()
    floor.entity:AddAnimState()
    floor.entity:SetCanSleep(false)
    floor.persists = false
    floor:AddTag("CLASSIFIED")
    floor:AddTag("NOCLICK")
    use_art(floor, "svdrail_bay")
    floor.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    floor.AnimState:SetLayer(LAYER_BACKGROUND)
    floor.AnimState:SetSortOrder(2)
    floor.entity:SetParent(inst.entity)
    floor.Transform:SetPosition(Cargo.BayPointAt(0, 0, 0, 0))
    inst:ListenForEvent("onremove", function() if floor:IsValid() then floor:Remove() end end)
end

local function platform()
    local inst = new_entity("svdrail_platform", "svdrail_platform")
    inst:AddTag("structure")
    inst:AddTag("svdrail_panel")
    inst:SetInherentSceneAction(ACTIONS.SVDRAIL_PANEL)
    add_bay_overlay(inst)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.entity:SetCanSleep(false)
    standard_structure(inst)
    inst:AddComponent("named")
    inst:AddComponent("svdrail_station")
    inst:ListenForEvent("onbuilt", function(_, data)
        local builder = data ~= nil and data.builder or nil
        if builder ~= nil then inst.components.svdrail_station.owner = builder.userid end
        inst.components.svdrail_station:Park()
    end)
    Facing.Preserve(inst)
    return inst
end

local function bind_control(inst)
    if inst._svdrail_binding_done then return end
    inst._svdrail_binding_done = true
    local x, _, z = inst.Transform:GetWorldPosition()
    local track = Track.FindAt(x, z, 3.6)
    if track ~= nil then
        local tx, _, tz = track.Transform:GetWorldPosition()
        inst._svdrail_anchor = { x = tx, z = tz }
    end
end

local function control_track(inst)
    local anchor = inst._svdrail_anchor
    return anchor ~= nil and Track.FindAt(anchor.x, anchor.z, .15) or nil
end

local function control()
    local inst = new_entity("svdrail_control", "svdrail_control")
    inst:AddTag("structure")
    inst:AddTag("svdrail_panel")
    inst:SetInherentSceneAction(ACTIONS.SVDRAIL_PANEL)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    standard_structure(inst)
    inst.GetControlledTrack = control_track
    inst:ListenForEvent("onbuilt", bind_control)
    -- Old controllers bind once, after saved rails have been spawned.
    inst:DoTaskInTime(0, bind_control)
    inst.OnSave = function(i, data)
        data.binding_done, data.anchor = i._svdrail_binding_done, i._svdrail_anchor
    end
    inst.OnLoad = function(i, data)
        if data ~= nil then
            i._svdrail_binding_done, i._svdrail_anchor = data.binding_done, data.anchor
        end
    end
    Facing.Preserve(inst)
    return inst
end

local function cart()
    local inst = new_entity("svdrail_freight_cart", "NOCLICK")
    inst.entity:AddSoundEmitter()
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst.persists = false
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.entity:SetCanSleep(false)
    inst:AddComponent("container")
    local box = inst.components.container
    box:WidgetSetup("svdrail_freight_cart")
    box.canbeopened = false
    inst.SvdSyncFreightArt = function(i)
        local animation = box:IsEmpty() and "empty" or "loaded"
        if i._svd_wheels_moving then animation = animation .. "_roll" end
        if i._svd_freight_animation == animation then return end
        i._svd_freight_animation = animation
        i.AnimState:PlayAnimation(animation, i._svd_wheels_moving == true)
    end
    inst.SvdSetFreightMotion = function(i, moving, accessible)
        if box.canbeopened ~= accessible then
            box.canbeopened = accessible
            if accessible then
                i:RemoveTag("NOCLICK")
            else
                box:Close()
                i:AddTag("NOCLICK")
            end
        end
        i._svd_wheels_moving = moving
        i:SvdSyncFreightArt()
    end
    inst:ListenForEvent("itemget", inst.SvdSyncFreightArt)
    inst:ListenForEvent("itemlose", inst.SvdSyncFreightArt)
    inst:SvdSyncFreightArt()
    return inst
end

local function altar()
    local inst = new_entity("svdrail_harvest_altar", "structure")
    inst:AddTag("chest")
    inst:AddTag("svdrail_panel")
    inst:AddTag("svdrail_altar")
    require("svd_workring").Attach(inst,15) -- svdrail_harvester RADIUS
    inst:SetInherentSceneAltAction(ACTIONS.SVDRAIL_PANEL)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    standard_structure(inst)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdrail_harvest_altar")
    inst:AddComponent("svd_workring")
    inst:AddComponent("svdrail_harvester")
    Shelter.Attach(inst)
    inst:ListenForEvent("onbuilt", function(_, data)
        local builder = data ~= nil and data.builder or nil
        if builder ~= nil then inst.components.svdrail_harvester.owner = builder.userid end
    end)
    inst:AddComponent("trader")
    inst.components.trader:SetAcceptTest(function(_, item)
        return inst.components.svdrail_harvester.dead and item.prefab == "redgem"
    end)
    inst.components.trader.onaccept = function()
        inst.components.svdrail_harvester:Revive()
    end
    return inst
end

local function work_companion(bank, stategraph)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()
    MakeCharacterPhysics(inst, 50, .4)
    inst.DynamicShadow:SetSize(1.5, .75)
    if bank == "svd_mint" then
        inst.Transform:SetEightFaced()
    else
        inst.Transform:SetFourFaced()
        -- Match Mint's 446.6-unit idle height. Keep the existing physics and speed.
        if bank == "svd_titi" then
            local scale = 446.6 / 378
            inst.AnimState:SetScale(scale, scale, scale)
        end
    end
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation("idle_loop", true)
    inst:AddTag("character")
    inst:AddTag("companion")
    inst:AddTag("notraptrigger")
    inst:AddTag("svdrail_work_turkey")
    Shelter.Protect(inst)
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst.persists = false
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.entity:SetCanSleep(false)
    inst:AddComponent("inspectable")
    inst:AddComponent("locomotor")
    inst.components.locomotor.walkspeed = 4
    -- No combat replica: direct target assignment and area attacks skip workers.
    inst:AddComponent("health")
    inst.components.health:SetMaxHealth(100)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup(bank == "svd_titi" and "svdrail_work_turkey" or "svd_mint_worker")
    inst:AddComponent("lootdropper")
    inst:SetStateGraph(stategraph)
    if bank == "svd_mint" then
        inst:ListenForEvent("onopen", function(i, data)
            local player = data ~= nil and data.doer or nil
            if player ~= nil and not i.components.health:IsDead() then
                i.components.locomotor:Stop()
                i.Physics:Stop()
                i:FacePoint(player:GetPosition())
                i.sg:GoToState(i.sg:HasStateTag("mint_resting") and "mint_wake" or "idle")
            end
        end)
    end
    inst:ListenForEvent("death", function()
        local container = inst.components.container
        container.canbeopened = false
        container:Close()
        container:DropEverything()
    end)
    return inst
end

local function assets(name)
    return { Asset("ANIM", "anim/" .. name .. ".zip") }
end

return Prefab("svdrail_platform", platform, assets("svdrail_platform"), { "svdrail_freight_cart" }),
    Prefab("svdrail_control", control, assets("svdrail_control")),
    Prefab("svdrail_freight_cart", cart, assets("svdrail_freight_cart")),
    Prefab("svdrail_harvest_altar", altar, assets("svdrail_harvest_altar"), { "svd_mint_worker" }),
    Prefab("svd_mint_worker", function() return work_companion("svd_mint", "SGsvd_mint") end, assets("svd_mint")),
    Prefab("svdrail_work_turkey", function() return work_companion("svd_titi", "SGsvd_titi") end, assets("svd_titi")),
    MakePlacer("svdrail_platform_placer", "svdrail_platform", "svdrail_platform", "idle", nil, nil, nil, nil, Facing.FRONT_OFFSET, "eight", add_bay_overlay),
    MakePlacer("svdrail_control_placer", "svdrail_control", "svdrail_control", "idle", nil, nil, nil, nil, Facing.FRONT_RIGHT_OFFSET, "eight"),
    MakePlacer("svdrail_harvest_altar_placer", "svdrail_harvest_altar", "svdrail_harvest_altar", "idle")
