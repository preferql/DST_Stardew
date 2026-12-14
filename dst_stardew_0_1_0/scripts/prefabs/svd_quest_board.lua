local T = require("svd_locale").Text
require "prefabutil"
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
        local snapshot = Display.GetSnapshot(economy, viewer)
        snapshot.id = inst.GUID
        return snapshot
    end
    inst:AddComponent("trader")
    inst.components.trader.acceptnontradable = true
    inst.components.trader:SetAcceptStacks()
    inst.components.trader:SetAcceptTest(function(_, item, giver, count)
        local economy = TheWorld.components.svd_economy
        local amount = count or (item ~= nil and item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
        return item ~= nil and economy ~= nil and amount > 0 and economy:GetQuestForItem(item.prefab, giver) ~= nil
            and (not economy.personal_coins_enabled or giver ~= nil and giver.userid ~= nil and giver.userid ~= "")
    end)
    inst.components.trader:SetOnAccept(function(_, giver, item, count)
        local economy = TheWorld.components.svd_economy
        local submitted = count or (item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
        local _, _, remaining = economy:GetQuestForItem(item.prefab, giver)
        local consumed = math.min(submitted, remaining or submitted)
        local ok, slot, completed = economy:ContributeQuest(item.prefab, consumed, inst, giver)
        local excess = submitted - consumed
        if ok and excess > 0 then
            local remainder = SpawnPrefab(item.prefab)
            if remainder ~= nil then
                if remainder.components.stackable ~= nil then remainder.components.stackable:SetStackSize(excess) end
                if giver == nil or giver.components.inventory == nil or not giver.components.inventory:GiveItem(remainder) then
                    if giver ~= nil then remainder.Transform:SetPosition(giver.Transform:GetWorldPosition()) end
                end
            end
        end
        if ok and completed and giver ~= nil and giver.components.talker ~= nil then
            giver.components.talker:Say(T("任务完成，奖励已发放"))
        end
    end)
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER); inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(i) i:Remove() end)
    return inst
end

return Prefab("svd_quest_board", fn, assets), MakePlacer("svd_quest_board_placer", "svd_quest_board", "svd_quest_board", "idle")
