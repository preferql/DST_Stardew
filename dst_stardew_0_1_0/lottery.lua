local T = require("svd_locale").Text
local NAME = "svd_lottery_machine"
local ATLAS = "images/svd_lottery_machine.xml"
local PRICE = 50

table.insert(PrefabFiles, NAME)
table.insert(Assets, Asset("ATLAS", ATLAS))
table.insert(Assets, Asset("IMAGE", "images/svd_lottery_machine.tex"))
AddMinimapAtlas(ATLAS)
STRINGS.NAMES.SVD_LOTTERY_MACHINE = T("抽奖机")
STRINGS.RECIPE_DESC.SVD_LOTTERY_MACHINE = T("每天首抽免费，之后50金币抽取1件任意商人的商品。")
AddRecipe2(NAME, { Ingredient("goldnugget", 20) }, TECH.SCIENCE_TWO, {
    atlas = ATLAS, image = NAME .. ".tex", placer = NAME .. "_placer", min_spacing = 1.25,
}, { "STRUCTURES" })

local draw = AddAction("SVD_LOTTERY_DRAW", T("抽奖"), function(act)
    local player, machine = act.doer, act.target
    if player == nil or machine == nil or machine.prefab ~= NAME or not player:IsNear(machine, 4)
        or player:HasTag("playerghost") then return false end
    local ledger = TheWorld.components.svd_economy
    local inventory = player.components.inventory
    if ledger == nil or inventory == nil then return false end
    local day = TheWorld.state.cycles
    local cost = player._svd_lottery_day == day and PRICE or 0
    local talker = player.components.talker
    if ledger:GetCoins(player) < cost then
        if talker ~= nil then talker:Say(T("金币不足，需要50金币。")) end
        return false
    end
    local reward = require("svd_wanderer_products").RollLottery()
    local item = reward ~= nil and SpawnPrefab(reward.prefab) or nil
    if item == nil then return false end
    if item.components.stackable ~= nil then item.components.stackable:SetStackSize(1) end
    if cost > 0 and not ledger:SpendCoins(cost, player) then item:Remove(); return false end
    player._svd_lottery_day = day
    local name = item:GetDisplayName()
    inventory:GiveItem(item, nil, player:GetPosition())
    if talker ~= nil then talker:Say(T("抽到了") .. name .. " ×1") end
    return true
end)
draw.priority = 4
draw.rmb = false
draw.distance = 2.5
AddStategraphActionHandler("wilson", ActionHandler(draw, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(draw, "doshortaction"))

AddPlayerPostInit(function(player)
    if not TheWorld.ismastersim then return end
    local save, load = player.OnSave, player.OnLoad
    player.OnSave = function(inst, data, ...)
        data.svd_lottery_day = inst._svd_lottery_day
        if save ~= nil then return save(inst, data, ...) end
    end
    player.OnLoad = function(inst, data, ...)
        if data ~= nil then inst._svd_lottery_day = data.svd_lottery_day end
        if load ~= nil then return load(inst, data, ...) end
    end
end)
