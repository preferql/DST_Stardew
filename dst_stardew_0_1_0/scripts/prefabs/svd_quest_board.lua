local T = require("svd_locale").Text
require "prefabutil"
local F=require("svd_farming_rules")
local Display = require("svd_quest_display")

local assets = { Asset("ANIM", "anim/svd_quest_board.zip") }

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddMiniMapEntity(); inst.entity:AddNetwork()
    MakeObstaclePhysics(inst, .65)
    inst.AnimState:SetBank("svd_quest_board"); inst.AnimState:SetBuild("svd_quest_board"); inst.AnimState:PlayAnimation("idle", true)
    inst.MiniMapEntity:SetIcon("svd_quest_board.tex")
    inst:AddTag("structure"); inst:AddTag("trader"); inst:AddTag("alltrader"); inst:AddTag("svd_quest_board")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function() return T("点击任务板查看任务。") end
    inst.SvdGetQuestPanel = function(_, viewer)
        local economy = TheWorld.components.svd_economy
        economy:ClaimFarmMilestones(viewer)
        local snapshot = Display.GetSnapshot(economy, viewer)
        snapshot.rod_sales=economy:RodSales()
        snapshot.rod_claimed=viewer and economy.rod_claims[viewer.userid] or false
        snapshot.iridium_claimed=viewer and economy.iridium_claims[viewer.userid] or false
        snapshot.id = inst.GUID
        local skill=viewer and viewer.components.svd_farming
        if skill then snapshot.farming=skill:Snapshot() end
        return snapshot
    end
    inst:AddComponent("trader")
    inst.components.trader.acceptnontradable = true
    inst.components.trader:SetAcceptStacks()
    inst.components.trader:SetAcceptTest(function(_, item, giver, count)
        local economy = TheWorld.components.svd_economy
        local amount = count or (item ~= nil and item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
        return item ~= nil and economy ~= nil and amount > 0 and economy:GetQuestForItem(F.Base(item.prefab), giver) ~= nil
            and (not economy.personal_coins_enabled or giver ~= nil and giver.userid ~= nil and giver.userid ~= "")
    end)
    -- Clamp before DST splits the stack. Keep the original remainder, age and slot.
    local trader = inst.components.trader
    local accept_gift = trader.AcceptGift
    trader.AcceptGift = function(self, giver, item, count)
        local economy = TheWorld.components.svd_economy
        if item == nil or economy == nil or (economy.bridge and not economy.bridge:available()) then return false end
        local _, _, remaining = economy:GetQuestForItem(F.Base(item.prefab), giver)
        if remaining == nil then return false end
        local stack = item.components.stackable
        local take = math.min(count or 1, remaining, stack and stack:StackSize() or 1)
        if take < 1 or take ~= math.floor(take) then return false end
        return accept_gift(self, giver, item, take)
    end
    trader:SetOnAccept(function(_, giver, item, count)
        local economy = TheWorld.components.svd_economy
        local ok, _, completed = economy:ContributeQuest(F.Base(item.prefab), count, inst, giver, item)
        if ok and completed and giver ~= nil and giver.components.talker ~= nil then
            require("svd_notice").Send(giver, "reward")
        end
    end)
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER); inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(i) i:Remove() end)
    return inst
end

return Prefab("svd_quest_board", fn, assets), MakePlacer("svd_quest_board_placer", "svd_quest_board", "svd_quest_board", "idle")
