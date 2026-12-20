require "prefabutil"
local Catalog = require("svd_wanderer_products")

local assets = { Asset("ANIM", "anim/sign_mini.zip") }

local function bind_npc(stall, npc)
    if npc == nil or not npc:IsValid() then return nil end
    stall._svd_wanderer_npc = npc
    npc._svd_wanderer_stall = stall
    npc:SetMerchantAppearance(stall.components.svd_wanderershop.shop_type)
    npc:ListenForEvent("svd_wanderer_unlock_changed", function()
        npc:SyncMerchantBedding()
    end, stall)
    npc.Transform:SetPosition(npc:GetMerchantHome():Get())
    npc:ListenForEvent("onremove", function()
        if stall:IsValid() and not stall._svd_removing then
            stall:PushEvent("svd_wanderer_closed")
            stall._svd_wanderer_npc = nil
            stall:DoTaskInTime(0, function(i)
                if i:IsValid() and not i._svd_removing and i._svd_wanderer_npc == nil then
                    bind_npc(i, SpawnPrefab("svd_wanderer_npc"))
                end
            end)
        end
    end)
    return npc
end

local function spawn_npc(stall)
    if stall._svd_wanderer_npc ~= nil and stall._svd_wanderer_npc:IsValid() then
        local npc = stall._svd_wanderer_npc
        npc.Transform:SetPosition(npc:GetMerchantHome():Get())
        return stall._svd_wanderer_npc
    end
    return bind_npc(stall, SpawnPrefab("svd_wanderer_npc"))
end

local function update_sign_emblem(stall)
    local def = Catalog.types[stall._svd_shop_type:value()]
    if def == nil or def.sign == nil or stall._svd_sign_emblem == def.sign then return end
    stall._svd_sign_emblem = def.sign
    local image = def.sign .. ".tex"
    stall.AnimState:OverrideSymbol("SWAP_SIGN", GetInventoryItemAtlas(image), image)
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
    inst._svd_shop_type = net_byte(inst.GUID, "svd_wanderer.type", "svd_wanderer_shop_dirty")
    inst._svd_shop_unlocks = net_smallbyte(inst.GUID, "svd_wanderer.unlocks", "svd_wanderer_shop_dirty")
    inst._svd_shop_random = net_string(inst.GUID, "svd_wanderer.random", "svd_wanderer_shop_dirty")
    MakeObstaclePhysics(inst, .3)
    inst.AnimState:SetBank("sign_mini"); inst.AnimState:SetBuild("sign_mini"); inst.AnimState:PlayAnimation("idle", true)
    inst:AddTag("structure"); inst:AddTag("svd_wanderer_stall")
    if not TheNet:IsDedicated() then
        inst:ListenForEvent("svd_wanderer_shop_dirty", update_sign_emblem)
        inst:DoTaskInTime(0, update_sign_emblem)
    end
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function() return inst.components.svd_wanderershop:GetDescription() end
    inst:AddComponent("svd_wanderershop")
    inst:ListenForEvent("onbuilt", function(stall, data)
        local builder = data ~= nil and data.builder or nil
        local economy = TheWorld.components.svd_economy
        if builder ~= nil and builder:HasTag("player") and economy ~= nil and economy:ClaimFirstMerchant(builder) then
            stall.components.svd_wanderershop:UseBuilderType()
        end
        spawn_npc(stall)
    end)
    inst:DoTaskInTime(0, function(stall) if stall:IsValid() then spawn_npc(stall) end end)

    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER); inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(stall)
        stall._svd_removing = true
        local npc = stall._svd_wanderer_npc
        if npc ~= nil and npc:IsValid() then npc:Remove() end
        local x, y, z = stall.Transform:GetWorldPosition()
        local collapse = SpawnPrefab("collapse_small")
        if collapse ~= nil then collapse.Transform:SetPosition(x, y, z) end
        stall:Remove()
    end)
    inst:ListenForEvent("onremove", function(stall)
        stall._svd_removing = true
        local npc = stall._svd_wanderer_npc
        if npc ~= nil and npc:IsValid() then npc:Remove() end
    end)
    return inst
end

return Prefab("svd_wanderer_stall", fn, assets),
    MakePlacer("svd_wanderer_stall_placer", "sign_mini", "sign_mini", "idle")
