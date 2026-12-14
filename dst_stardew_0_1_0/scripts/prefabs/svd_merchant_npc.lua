local T = require("svd_locale").Text
local assets = { Asset("ANIM", "anim/pig_king.zip") }
local RATE = 2

local function GetStall(inst)
    local stall = inst._svd_merchant_stall
    return stall ~= nil and stall:IsValid() and stall or nil
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()
    MakeObstaclePhysics(inst, .55, .5)
    inst.DynamicShadow:SetSize(3.5, 2)
    inst.AnimState:SetBank("Pig_King")
    inst.AnimState:SetBuild("Pig_King")
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetScale(.42, .42, .42)
    inst:AddTag("trader")
    inst:AddTag("svd_merchant")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst.persists = false
    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function(_, viewer)
        local stall = GetStall(inst)
        if stall == nil then return T("商人正在整理摊位。") end
        local economy = TheWorld.components.svd_economy
        return string.format(T("全天营业。给予 1 金块换 %d 金币。空手右键花 3 金币兑换 1 块，Ctrl 加右键花 30 金币兑换 10 块。\n当前金币%d"),
            RATE, economy ~= nil and economy:GetCoins(viewer) or 0)
    end
    inst:AddComponent("trader")
    inst.components.trader:SetAcceptStacks()
    inst.components.trader:SetAcceptTest(function(_, item, giver, count)
        local amount = count or (item ~= nil and item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
        local economy = TheWorld.components.svd_economy
        return economy ~= nil and item ~= nil and item.prefab == "goldnugget" and amount >= 1
            and (not economy.personal_coins_enabled or giver ~= nil and giver.userid ~= nil and giver.userid ~= "")
    end)
    inst.components.trader:SetOnAccept(function(_, giver, item, count)
        local amount = count or (item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
        local economy = TheWorld.components.svd_economy
        local exchanged = math.min(20, amount)
        if economy == nil or not economy:AddCoins(exchanged * RATE, giver) then exchanged = 0 end
        if amount > exchanged and giver ~= nil then
            local remainder = SpawnPrefab("goldnugget")
            remainder.components.stackable:SetStackSize(amount - exchanged)
            if giver.components.inventory == nil or not giver.components.inventory:GiveItem(remainder) then
                remainder.Transform:SetPosition(giver.Transform:GetWorldPosition())
            end
        end
        if exchanged <= 0 then return end
        economy:RecordQuestEvent(giver, "merchant_trade", inst)
        if giver ~= nil and giver.components.talker ~= nil then
            giver.components.talker:Say(string.format(T("已兑换 %d %s"), exchanged * RATE, economy:GetCoinLabel()))
        end
        economy.inst:PushEvent("svd_economy_dirty")
    end)
    return inst
end

return Prefab("svd_merchant_npc", fn, assets)
