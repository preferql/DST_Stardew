local Catalog = require("svd_wanderer_products")
local assets = {
    Asset("ANIM", "anim/pig_king.zip"),
    Asset("ANIM", "anim/svd_merchants.zip"),
    Asset("ANIM", "anim/svd_minimax.zip"),
    Asset("ANIM", "anim/swap_bedroll_straw.zip"),
    Asset("ANIM", "anim/swap_bedroll_furry.zip"),
}
local POSES = { "day", "dusk", "night", "walk", "doze", "startled", "wake", "bedtime", "rubeyes" }
local DAY, DUSK, NIGHT, WALK, DOZE, STARTLED, WAKE, BEDTIME, RUB_EYES = 1, 2, 3, 4, 5, 6, 7, 8, 9
local INTERACTION_RADIUS = 5
local BASIN_SYMBOL = "food_rain_basin"

local function is_kimi(inst)
    local skin = Catalog.types[inst._svd_merchant_skin:value()]
    return skin ~= nil and skin.key == "special"
end

local function nearby_trader(inst)
    local player = inst._svd_trade_visitor
    if player ~= nil and player:IsValid() and not player:HasTag("playerghost")
        and player:IsNear(inst, INTERACTION_RADIUS) then
        return player
    end
    inst._svd_trade_visitor = nil
end

local function get_stall(inst)
    local stall = inst._svd_wanderer_stall
    return stall ~= nil and stall:IsValid() and stall or nil
end

local function get_home(inst)
    local stall = get_stall(inst)
    if stall == nil then return inst:GetPosition() end
    local origin = stall:GetPosition()
    local home = origin + Vector3(2, 0, 0)
    if TheWorld.Map:IsPassableAtPoint(home:Get()) then return home end
    local alternative = FindWalkableOffset(origin, 0, 2, 8, true)
    return alternative ~= nil and origin + alternative or origin
end

local function update_rain_basin(inst)
    local skin = Catalog.types[inst._svd_merchant_skin:value()]
    if skin ~= nil and skin.key == "food" and TheWorld.state.israining then
        inst.AnimState:Show(BASIN_SYMBOL)
    else
        inst.AnimState:Hide(BASIN_SYMBOL)
    end
end

local function update_appearance(inst)
    local skin = Catalog.types[inst._svd_merchant_skin:value()]
    if skin == nil or skin.id == Catalog.beginner_id then
        update_rain_basin(inst)
        return
    end
    if inst._svd_icon_skin ~= skin.key then
        local bank=skin.key=="minimax" and "svd_minimax" or "svd_merchants"
        inst.AnimState:SetBank(bank)
        inst.AnimState:SetBuild(bank)
        local roll = inst._svd_furry_bedding:value() and "furry" or "straw"
        inst.AnimState:OverrideSymbol("swap_bedroll", "swap_bedroll_" .. roll, "bedroll_" .. roll)
        inst._svd_icon_skin = skin.key
        inst.MiniMapEntity:SetIcon("svd_merchant_" .. skin.key .. ".tex")
    end
    if skin.key == "special" then inst.Transform:SetFourFaced() end
    local pose_id = inst._svd_merchant_pose:value()
    local pose = POSES[pose_id] or "day"
    local animation = skin.key .. "_" .. pose
    if inst._svd_appearance ~= animation then
        inst._svd_appearance = animation
        inst.AnimState:PlayAnimation(animation, pose_id < STARTLED and (pose_id ~= DOZE or skin.key == "special"))
    end
    update_rain_basin(inst)
end

local function update_bedding(inst)
    local material = inst._svd_furry_bedding:value() and "furry" or "straw"
    inst.AnimState:OverrideSymbol("swap_bedroll", "swap_bedroll_" .. material, "bedroll_" .. material)
end

local function sync_bedding(inst)
    local stall = get_stall(inst)
    local shop = stall ~= nil and stall.components.svd_wanderershop or nil
    inst._svd_furry_bedding:set(shop ~= nil and not shop:CanUnlockNext())
    update_bedding(inst)
end

local function set_pose(inst, pose)
    if inst._svd_merchant_pose:value() == pose then return end
    inst._svd_merchant_pose:set(pose)
    update_appearance(inst)
end

local function stop(inst)
    inst.components.locomotor:Stop()
    inst.Physics:Stop()
    inst._svd_walk_deadline = nil
end

local function walk_to(inst, point, now)
    local motor = inst.components.locomotor
    inst:FacePoint(point)
    motor:GoToPoint(point)
    motor:WalkForward()
    inst._svd_walk_deadline = now + 5
    set_pose(inst, WALK)
end

local function update_behavior(inst, phase, now)
    local stall = get_stall(inst)
    if stall == nil then return end
    phase, now = phase or TheWorld.state.phase, now or GetTime()
    local special = is_kimi(inst)
    if inst._svd_phase ~= phase then
        inst._svd_phase = phase
        inst._svd_rest_until = nil
        inst._svd_awake = nil
        inst._svd_awake_until = nil
        inst._svd_doze_until = nil
        inst._svd_waking = nil
        inst._svd_trade_ready = nil
        inst._svd_next_idle = now + 3
        stop(inst)
        if special and phase == "dusk" and math.random() <= .20 then
            inst._svd_doze_until = now + 2.1
            set_pose(inst, DOZE)
        end
    end
    local pose = inst._svd_merchant_pose:value()
    local shopper = special and nearby_trader(inst) or nil
    if shopper ~= nil and pose ~= BEDTIME and pose ~= NIGHT and pose ~= WAKE then
        inst:FacePoint(shopper:GetPosition())
    end
    if inst._svd_rest_until ~= nil then
        if now < inst._svd_rest_until then return end
        inst._svd_rest_until = nil
        if pose == WAKE then
            if special then
                inst._svd_awake = shopper ~= nil
                if shopper ~= nil then inst:FacePoint(shopper:GetPosition()) end
                set_pose(inst, shopper ~= nil and DOZE or DUSK)
                return
            end
            inst._svd_waking = true
            inst._svd_rest_until = now + 1.3
            set_pose(inst, RUB_EYES)
            return
        elseif pose == RUB_EYES and inst._svd_waking then
            inst._svd_waking = nil
            inst._svd_awake = true
            inst._svd_awake_until = now + 2
        elseif pose == STARTLED and special then
            local open_shop = inst._svd_trade_ready
            inst._svd_trade_ready = nil
            inst._svd_doze_until = nil
            if shopper ~= nil then
                inst._svd_awake = true
                set_pose(inst, DAY)
                if open_shop ~= nil then open_shop() end
                return
            end
        end
    end
    local visitor = FindClosestPlayerToInst(inst, INTERACTION_RADIUS, true)
    local home = get_home(inst)
    local motor = inst.components.locomotor
    if inst._svd_walk_deadline ~= nil and (not motor:HasDestination() or now >= inst._svd_walk_deadline) then
        stop(inst)
        set_pose(inst, phase == "day" and DAY or DUSK)
        inst._svd_next_idle = now + math.random(4, 8)
    end
    if phase ~= "day" and inst:GetDistanceSqToPoint(home) > 0.6 * 0.6 and not inst._svd_awake then
        if inst._svd_walk_deadline == nil and now >= inst._svd_next_idle then walk_to(inst, home, now) end
        return
    end
    if visitor ~= nil then
        if inst._svd_walk_deadline ~= nil then stop(inst) end
        inst._svd_next_idle = now + 3
        if special and phase ~= "night" then inst:FacePoint((shopper or visitor):GetPosition()) end
    end
    if inst._svd_walk_deadline ~= nil then return end

    if phase == "night" then
        if special then
            if shopper == nil then inst._svd_awake = nil end
        elseif visitor == nil and now >= (inst._svd_awake_until or 0) then
            inst._svd_awake = nil
        end
        if inst._svd_awake then
            set_pose(inst, special and (pose == DOZE and DOZE or DAY) or DUSK)
        elseif pose == BEDTIME or pose == NIGHT then
            set_pose(inst, NIGHT)
        else
            inst._svd_rest_until = now + 2.4
            if special then inst.Transform:SetRotation(0) end
            set_pose(inst, BEDTIME)
            stall:PushEvent("svd_wanderer_closed")
            inst.SoundEmitter:PlaySound("dontstarve/wilson/use_bedroll")
        end
    elseif phase == "dusk" then
        if pose == DOZE and now < (inst._svd_doze_until or 0) then return end
        if special and inst._svd_awake and shopper ~= nil then
            set_pose(inst, DAY)
            return
        end
        if not special and visitor == nil and now >= inst._svd_next_idle then
            inst._svd_next_idle = now + math.random(7, 12)
            if math.random() < .1 then
                inst._svd_doze_until = now + 2.1
                set_pose(inst, DOZE)
                return
            end
        end
        set_pose(inst, DUSK)
    elseif visitor == nil and now >= inst._svd_next_idle then
        local offset = FindWalkableOffset(home, math.random() * 2 * PI, 2, 8, true)
        if offset ~= nil then
            walk_to(inst, home + offset, now)
        else
            inst._svd_next_idle = now + 3
        end
    else
        set_pose(inst, DAY)
    end
end

local function request_trade(inst, player, open_shop)
    local special = is_kimi(inst)
    if special and player ~= nil then inst._svd_trade_visitor = player end
    update_behavior(inst)
    local pose = inst._svd_merchant_pose:value()
    if inst._svd_walk_deadline ~= nil then stop(inst) end
    if pose == WAKE or inst._svd_waking then return false end
    if special and player ~= nil and pose ~= NIGHT and pose ~= BEDTIME then inst:FacePoint(player:GetPosition()) end
    if pose == STARTLED then
        if special and open_shop ~= nil then inst._svd_trade_ready = open_shop end
        return false
    end
    if TheWorld.state.isnight and not inst._svd_awake and pose ~= RUB_EYES then
        inst._svd_rest_until = GetTime() + 1.5
        set_pose(inst, WAKE)
        local economy = TheWorld.components.svd_economy
        if player ~= nil and economy ~= nil then economy:RecordQuestEvent(player, "wake_merchant", inst) end
        return false
    end
    if pose == DOZE or pose == RUB_EYES then
        inst._svd_doze_until = nil
        inst._svd_rest_until = GetTime() + .6
        if special then
            inst._svd_trade_ready = open_shop
        elseif pose == RUB_EYES then
            inst._svd_waking = nil
            inst._svd_awake = true
            inst._svd_awake_until = GetTime() + 2
        end
        set_pose(inst, STARTLED)
        return false
    end
    return true
end

local function can_trade(inst)
    local pose = inst._svd_merchant_pose:value()
    return pose ~= DOZE and pose ~= STARTLED and pose ~= WAKE and pose ~= RUB_EYES
        and (not TheWorld.state.isnight or inst._svd_awake == true)
end

local function make_npc(beginner)
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    if not beginner then inst.entity:AddMiniMapEntity() end
    inst.entity:AddNetwork()
    if beginner then
        MakeObstaclePhysics(inst, .55, .5)
    else
        MakeCharacterPhysics(inst, 30, .35)
    end
    inst.DynamicShadow:SetSize(beginner and 3.5 or 1.6, beginner and 2 or .7)
    -- Vanilla only offers the GIVE component action for ordinary items when
    -- the target carries alltrader. Add it before pristine so clients see it.
    if beginner then
        inst.AnimState:SetBank("Pig_King"); inst.AnimState:SetBuild("Pig_King"); inst.AnimState:PlayAnimation("idle", true)
        inst.AnimState:SetScale(.42, .42, .42)
        inst:AddTag("svd_beginner_npc"); inst:AddTag("svd_wanderer_stall")
        inst._svd_shop_type = net_tinybyte(inst.GUID, "svd_beginner.type")
    else
        inst.AnimState:SetBank("svd_merchants")
        inst.AnimState:SetBuild("svd_merchants")
        inst:AddTag("trader"); inst:AddTag("alltrader"); inst:AddTag("svd_wanderer")
        inst._svd_merchant_skin = net_byte(inst.GUID, "svd_wanderer_npc.skin", "svd_merchant_skin_dirty")
        inst._svd_merchant_pose = net_byte(inst.GUID, "svd_wanderer_npc.pose", "svd_merchant_skin_dirty")
        inst._svd_furry_bedding = net_bool(inst.GUID, "svd_wanderer_npc.bedding", "svd_merchant_bedding_dirty")
        inst:ListenForEvent("svd_merchant_skin_dirty", update_appearance)
        inst:ListenForEvent("svd_merchant_bedding_dirty", update_bedding)
        inst.AnimState:Hide(BASIN_SYMBOL)
        inst:WatchWorldState("israining", update_rain_basin)
        update_bedding(inst)
    end
    inst.entity:SetPristine()
    inst.persists = false
    if not TheWorld.ismastersim then return inst end

    if beginner then
        inst._svd_wanderer_stall = inst
        inst:AddComponent("svd_wanderershop")
        return inst
    end

    inst:AddComponent("locomotor")
    inst.components.locomotor.walkspeed = 1.5
    inst.RequestTrade = request_trade
    inst.CanTrade = can_trade
    inst.GetMerchantHome = get_home
    inst.SyncMerchantBedding = sync_bedding
    inst.UpdateMerchantBehavior = update_behavior
    inst:DoPeriodicTask(.25, function(npc) update_behavior(npc) end)
    inst.SetMerchantAppearance = function(npc, type_id)
        npc._svd_merchant_skin:set(type_id)
        sync_bedding(npc)
        update_appearance(npc)
    end
    inst:AddComponent("trader")
    inst.components.trader.acceptnontradable = true
    inst.components.trader:SetAcceptTest(function(_, item, _, count)
        local stall = get_stall(inst)
        local shop = stall ~= nil and stall.components.svd_wanderershop or nil
        return item ~= nil and item.prefab == "svd_wanderer_unlock_stone"
            and (count == nil or count == 1) and shop ~= nil and shop:IsOpen() and shop:CanUnlockNext()
    end)
    inst.components.trader:SetOnAccept(function(_, giver)
        local stall = get_stall(inst)
        local shop = stall ~= nil and stall.components.svd_wanderershop or nil
        if shop ~= nil then shop:AcceptUnlockStone(giver) end
    end)
    -- No inspectable component means the NPC has no generic LOOKAT action.
    -- Its replicated inherent scene action opens the stall trade menu.
    return inst
end

return Prefab("svd_wanderer_npc", function() return make_npc(false) end, assets),
    Prefab("svd_beginner_npc", function() return make_npc(true) end, assets)
