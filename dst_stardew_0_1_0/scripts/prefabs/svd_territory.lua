local T = require("svd_locale").Text
require "prefabutil"

local core_assets = { Asset("ANIM", "anim/svd_territory_core.zip") }
local stone_assets = { Asset("ANIM", "anim/svd_territory_torch.zip") }
local flame_assets = { Asset("ANIM", "anim/coldfire_fire.zip") }
local marker_assets = { Asset("ANIM", "anim/fireflies.zip") }
local TERRITORY_RADIUS = TUNING.FIRE_DETECTOR_RANGE
local MARKER_COUNT = 24

local function markerfn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
    inst.AnimState:SetBank("fireflies"); inst.AnimState:SetBuild("fireflies")
    inst.AnimState:PlayAnimation("swarm_loop", true)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
    inst.Transform:SetScale(.35, .35, .35)
    inst:AddTag("FX"); inst:AddTag("NOCLICK"); inst:AddTag("NOBLOCK")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.persists = false
    return inst
end

local function corefn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("svd_territory_core")
    inst.AnimState:SetBuild("svd_territory_core")
    inst.AnimState:PlayAnimation("idle")
    inst:AddTag("mole bait")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = "images/svd_reward_items.xml"
    inst.components.inventoryitem.imagename = "svd_territory_core"
    return inst
end

local function spawn_beginner_merchant(stone)
    if stone._svd_beginner_npc ~= nil and stone._svd_beginner_npc:IsValid() then return end
    local merchant = SpawnPrefab("svd_beginner_npc")
    if merchant == nil then return end
    local x, y, z = stone.Transform:GetWorldPosition()
    merchant.Transform:SetPosition(x + 1.8, y, z + .6)
    stone._svd_beginner_npc = merchant
    if stone._svd_beginner_stock ~= nil then
        merchant.components.svd_wanderershop:OnLoad(stone._svd_beginner_stock)
        stone._svd_beginner_stock = nil
    end
end

local function spawn_exchange_merchant(stone)
    if stone._svd_merchant_npc ~= nil and stone._svd_merchant_npc:IsValid() then return end
    local merchant = SpawnPrefab("svd_merchant_npc")
    if merchant == nil then return end
    local x, y, z = stone.Transform:GetWorldPosition()
    merchant.Transform:SetPosition(x - 1.8, y, z + .6)
    stone._svd_merchant_npc = merchant
    merchant._svd_merchant_stall = stone
    merchant:ListenForEvent("onremove", function()
        if stone:IsValid() and not stone._svd_removing then
            stone._svd_merchant_npc = nil
            stone:DoTaskInTime(0, spawn_exchange_merchant)
        end
    end)
end

local function set_light(inst, enabled)
    inst.Light:Enable(enabled)
    local flame = inst._svd_flame
    if enabled and flame == nil then
        flame = SpawnPrefab("svd_territory_flame")
        if flame ~= nil then
            flame.entity:SetParent(inst.entity)
            flame.Follower:FollowSymbol(inst.GUID, "fire_marker", 0, 0, 0)
            inst._svd_flame = flame
        end
    elseif not enabled and flame ~= nil then
        flame:Remove()
        inst._svd_flame = nil
    end
end

local function flamefn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddFollower(); inst.entity:AddNetwork()
    inst.AnimState:SetBank("coldfire_fire"); inst.AnimState:SetBuild("coldfire_fire")
    inst.AnimState:PlayAnimation("level3_redux", true)
    inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
    inst.AnimState:SetFinalOffset(3)
    inst:AddTag("FX"); inst:AddTag("NOCLICK")
    inst.entity:SetPristine()
    if TheWorld.ismastersim then inst.persists = false end
    return inst
end

local function stonefn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddMiniMapEntity(); inst.entity:AddLight(); inst.entity:AddNetwork()
    MakeObstaclePhysics(inst, .35)
    inst.AnimState:SetBank("maxwell_torch"); inst.AnimState:SetBuild("maxwell_torch"); inst.AnimState:PlayAnimation("idle", true)
    inst.Light:SetRadius(4)
    inst.Light:SetIntensity(.8)
    inst.Light:SetFalloff(.4)
    inst.Light:SetColour(.81, .92, .96)
    inst.Light:Enable(false)
    inst.MiniMapEntity:SetIcon("svd_territory_stone.tex")
    inst:AddTag("structure"); inst:AddTag("svd_territory_stone")
    inst:SetInherentSceneAltAction(ACTIONS.SVD_TERRITORY_RANGE)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function(stone)
        return stone._svd_deerclops_calm and T("巨鹿以外的Boss不受影响") or T("Boss不受影响")
    end
    inst:AddComponent("playerprox")
    inst.components.playerprox:SetDist(TERRITORY_RADIUS, TERRITORY_RADIUS)
    inst.components.playerprox:SetOnPlayerNear(function(stone) set_light(stone, true) end)
    inst.components.playerprox:SetOnPlayerFar(function(stone) set_light(stone, false) end)
    local markers = {}
    local function spawn_merchants(stone)
        spawn_beginner_merchant(stone)
        spawn_exchange_merchant(stone)
    end
    inst:ListenForEvent("onbuilt", spawn_merchants)
    inst.OnLoad = function(stone, data)
        stone._svd_hidden = data and data.hidden
        stone._svd_beginner_stock = data ~= nil and data.beginner_stock or nil
    end
    inst.OnSave = function(stone, data)
        local merchant = stone._svd_beginner_npc
        data.hidden = stone._svd_hidden
        data.beginner_stock = merchant ~= nil and merchant:IsValid() and merchant.components.svd_wanderershop:OnSave()
            or stone._svd_beginner_stock
    end
    local function render(stone)
        for _,marker in ipairs(markers) do
            if marker:IsValid() then marker:Remove() end
        end
        markers={}
        if stone._svd_hidden then return end
        local x, y, z = stone.Transform:GetWorldPosition()
        for i = 0, MARKER_COUNT - 1 do
            local angle = i * 2 * math.pi / MARKER_COUNT
            local marker = SpawnPrefab("svd_territory_marker")
            if marker ~= nil then
                marker.Transform:SetPosition(x + math.cos(angle) * TERRITORY_RADIUS, y, z + math.sin(angle) * TERRITORY_RADIUS)
                markers[#markers + 1] = marker
            end
        end
    end
    inst.SvdToggleBorder=function(stone)
        stone._svd_hidden=not stone._svd_hidden
        render(stone)
    end
    inst:DoTaskInTime(0,function(stone)
        if not stone:IsValid() then return end
        spawn_merchants(stone)
        render(stone)
    end)
    inst:ListenForEvent("onremove", function(stone)
        stone._svd_removing = true
        set_light(stone, false)
        local merchant = stone._svd_beginner_npc
        if merchant ~= nil and merchant:IsValid() then merchant:Remove() end
        merchant = stone._svd_merchant_npc
        if merchant ~= nil and merchant:IsValid() then merchant:Remove() end
        for _, marker in ipairs(markers) do
            if marker:IsValid() then marker:Remove() end
        end
    end)
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER); inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(i) i.components.lootdropper:DropLoot(); i:Remove() end)
    return inst
end

return Prefab("svd_territory_marker", markerfn, marker_assets),
    Prefab("svd_territory_core", corefn, core_assets),
    Prefab("svd_territory_flame", flamefn, flame_assets),
    Prefab("svd_territory_stone", stonefn, stone_assets, { "svd_territory_flame", "svd_beginner_npc", "svd_merchant_npc" }),
    MakePlacer("svd_territory_stone_placer", "maxwell_torch", "maxwell_torch", "idle")
