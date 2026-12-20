GLOBAL.setmetatable(env, { __index = function(_, key) return GLOBAL.rawget(GLOBAL, key) end })
local T = require("svd_locale").Text
require("svd_notice").Install(env)
require("svd_cluster").Install(env)

PrefabFiles = { "svd_farm", "svd_farm_basic", "svd_meatrack", "svd_seeds", "svd_blueprints", "svd_template_trader", "svd_merchant", "svd_merchant_npc", "svd_wanderer", "svd_wanderer_npc", "svd_wanderer_items", "svd_shipping_bin", "svd_quest_board", "svd_territory" }
Assets = {
    Asset("ANIM", "anim/svd_farmplot.zip"),
    Asset("ATLAS", "images/svd_shipping_bin_icon.xml"),
    Asset("IMAGE", "images/svd_shipping_bin_icon.tex"),
    Asset("ATLAS", "images/svd_shipping_advanced_icons.xml"),
    Asset("IMAGE", "images/svd_shipping_advanced_icons.tex"),
    Asset("ATLAS", "images/svd_map_icons.xml"),
    Asset("IMAGE", "images/svd_map_icons.tex"),
    Asset("ATLAS", "images/svd_farmplots.xml"),
    Asset("IMAGE", "images/svd_farmplots.tex"),
    Asset("ATLAS", "images/svd_meatrack_icon.xml"),
    Asset("IMAGE", "images/svd_meatrack_icon.tex"),
    Asset("ATLAS", "images/svd_feedback_icons.xml"),
    Asset("IMAGE", "images/svd_feedback_icons.tex"),
    Asset("ATLAS", "images/svd_territory_icon.xml"),
    Asset("IMAGE", "images/svd_territory_icon.tex"),
    Asset("ATLAS", "images/svd_reward_items.xml"),
    Asset("IMAGE", "images/svd_reward_items.tex"),
    Asset("ATLAS", "images/svd_hud_coin.xml"),
    Asset("IMAGE", "images/svd_hud_coin.tex"),
    Asset("FONT", "fonts/svd_quest_board_noto_bold.zip"),
}

AddMinimapAtlas("images/svd_map_icons.xml")
AddMinimapAtlas("images/svd_shipping_advanced_icons.xml")
RegisterInventoryItemAtlas("images/svd_shipping_bin_icon.xml", "svd_shipping_bin.tex")
for _, prefab in ipairs({ "svd_wanderer_stall_permit", "svd_wanderer_unlock_stone", "svd_territory_core" }) do
    RegisterInventoryItemAtlas("images/svd_reward_items.xml", prefab .. ".tex")
end

-- Register the shipping-bin layout on both shards. Setting up a vanilla
-- container by name on the server alone left the client's replica without a
-- widget on some DST builds, which made opening the bin raise containerwidget.lua.
local shipping_bin_slotpos = {}
for y = 2, 0, -1 do
    for x = 0, 2 do
        shipping_bin_slotpos[#shipping_bin_slotpos + 1] = GLOBAL.Vector3(80 * x - 80, 80 * y - 80, 0)
    end
end
GLOBAL.require("containers").params.svd_shipping_bin = {
    widget = {
        slotpos = shipping_bin_slotpos,
        animbank = "ui_chest_3x3",
        animbuild = "ui_chest_3x3",
        animbank_upgraded = "ui_chest_upgraded_3x3",
        animbuild_upgraded = "ui_chest_upgraded_3x3",
        pos = GLOBAL.Vector3(0, 200, 0),
        side_align_tip = 160,
    },
    type = "chest",
}
GLOBAL.require("containers").params.svd_shipping_bin_advanced = GLOBAL.require("containers").params.svd_shipping_bin

AddPrefabPostInit("world", function(inst)
    if inst.ismastersim and inst.components.svd_economy == nil then
        inst:AddComponent("svd_economy")
        inst.components.svd_economy.personal_coins_enabled = GetModConfigData("coin_mode") ~= "team"
        require("svd_cluster").Bind(inst.components.svd_economy)
    end
end)

local TERRITORY_RADIUS = TUNING.FIRE_DETECTOR_RANGE
local CALM_DEERCLOPS = GetModConfigData("territory_calm_deerclops") == true
local territory_stones = {}
AddPrefabPostInit("svd_territory_stone", function(inst)
    inst._svd_deerclops_calm = CALM_DEERCLOPS
    territory_stones[inst] = true
    inst:ListenForEvent("onremove", function() territory_stones[inst] = nil end)
end)

local function isPositionInsideTerritory(x, z)
    for stone in pairs(territory_stones) do
        if stone:IsValid() and stone:HasTag("svd_territory_stone") then
            local sx, _, sz = stone.Transform:GetWorldPosition()
            local dx, dz = x - sx, z - sz
            if dx * dx + dz * dz <= TERRITORY_RADIUS * TERRITORY_RADIUS then return true end
        end
    end
    return false
end

local function isInsideTerritory(entity)
    if entity == nil or not entity:IsValid() then return false end
    local x, _, z = entity.Transform:GetWorldPosition()
    return isPositionInsideTerritory(x, z)
end

if GetModConfigData("territory_block_hound_waves") == true then
    -- ReleaseSpawn assigns its target synchronously inside the wave update.
    -- Track new hounds from that update until they receive that assignment.
    local wave_spawns
    AddComponentPostInit("hounded", function(component)
        local update = component.OnUpdate
        component.OnUpdate = function(self, dt)
            local previous = wave_spawns
            wave_spawns = {}
            local ok, err = GLOBAL.pcall(update, self, dt)
            wave_spawns = previous
            if not ok then error(err) end
        end
    end)
    for _, prefab in ipairs({ "hound", "firehound", "icehound", "mutatedhound", "warg", "mutatedwarg" }) do
        AddPrefabPostInit(prefab, function(inst)
            if wave_spawns ~= nil then wave_spawns[inst] = true end
        end)
    end
    AddComponentPostInit("combat", function(component)
        local suggest = component.SuggestTarget
        component.SuggestTarget = function(self, target, ...)
            if wave_spawns ~= nil and wave_spawns[self.inst] and target ~= nil and target:HasTag("player") then
                wave_spawns[self.inst] = nil
                if isInsideTerritory(target) then self.inst:Remove(); return end
            end
            return suggest(self, target, ...)
        end
    end)
end

local function clear_pursuit(creature, player)
    local combat = creature.components.combat
    if combat ~= nil and combat.target == player then
        combat:DropTarget()
        combat._svd_retaliation_target = nil
        combat._svd_retaliation_until = 0
    end
end

local function clear_territory_aggressors(player)
    local x, y, z = player.Transform:GetWorldPosition()
    local nearby = GLOBAL.TheSim:FindEntities(x, y, z, TERRITORY_RADIUS + 35, nil, { "INLIMBO", "NOCLICK" }, { "hostile", "monster" })
    for _, creature in ipairs(nearby) do
        if creature ~= player and creature:IsValid() and not creature:HasAnyTag("epic", "boss") then
            clear_pursuit(creature, player)
        end
    end
    if CALM_DEERCLOPS then
        for _, deerclops in ipairs(GLOBAL.TheSim:FindEntities(x, y, z, TERRITORY_RADIUS + 35, { "deerclops" }, { "INLIMBO" })) do
            if deerclops.prefab == "deerclops" and deerclops:IsValid() then
                clear_pursuit(deerclops, player)
            end
        end
    end
end

local function update_territory_aggro(player, now)
    if not isInsideTerritory(player) then
        player._svd_territory_aggro_since = nil
        player._svd_territory_aggro_cleared = false
        return false
    end
    if player._svd_territory_aggro_cleared then return true end
    now = now or GLOBAL.GetTime()
    if player._svd_territory_aggro_since == nil then
        player._svd_territory_aggro_since = now
    elseif now - player._svd_territory_aggro_since >= 3 then
        clear_territory_aggressors(player)
        player._svd_territory_aggro_cleared = true
    end
    return player._svd_territory_aggro_cleared == true
end

-- Protect players from ordinary creature aggression inside team territory.
-- Epic bosses retain normal targeting behavior.
AddComponentPostInit("combat", function(self)
    local can_target = self.CanTarget
    local get_attacked = self.GetAttacked
    if can_target ~= nil then self.CanTarget = function(combat, target, ...)
        local attacker = combat.inst
        if attacker ~= nil and attacker:IsValid() and attacker:HasAnyTag("hostile", "monster")
            and (not attacker:HasAnyTag("epic", "boss") or CALM_DEERCLOPS and attacker.prefab == "deerclops") then
            local target_in_territory = target ~= nil and (target:HasTag("player") or target.components.combat ~= nil) and isInsideTerritory(target)
            if isInsideTerritory(attacker) or target_in_territory then
                local retaliating = target ~= nil and combat._svd_retaliation_target == target and GLOBAL.GetTime() <= (combat._svd_retaliation_until or 0)
                -- Native keep-target checks can run before the territory timer.
                local pursuing = target_in_territory and target:HasTag("player") and combat.target == target
                    and not target._svd_territory_aggro_cleared
                if not retaliating and not pursuing then return false end
            end
        end
        return can_target(combat, target, ...)
    end end
    if get_attacked ~= nil then self.GetAttacked = function(combat, target, ...)
        combat._svd_getattacked_hook_count = (combat._svd_getattacked_hook_count or 0) + 1
        local victim = combat.inst
        if victim ~= nil and victim:IsValid()
            and (not victim:HasTag("epic") or CALM_DEERCLOPS and victim.prefab == "deerclops")
            and target ~= nil and target:HasTag("player")
            and (isInsideTerritory(victim) or isInsideTerritory(target)) then
            combat._svd_retaliation_target = target
            combat._svd_retaliation_until = GLOBAL.GetTime() + 8
        end
        return get_attacked(combat, target, ...)
    end end
end)

if GetModConfigData("territory_protect_structures") ~= false then
    local function protects_structure(inst)
        return inst:HasTag("structure") and inst.components.health == nil and isInsideTerritory(inst)
    end

    AddComponentPostInit("workable", function(self)
        local work = self.WorkedBy_Internal
        self.WorkedBy_Internal = function(workable, worker, ...)
            if protects_structure(workable.inst) then
                local action = worker ~= nil and worker:HasTag("player") and worker:GetBufferedAction() or nil
                if action == nil or action.action ~= ACTIONS.HAMMER or action.target ~= workable.inst then return end
            end
            return work(workable, worker, ...)
        end
    end)

    AddComponentPostInit("burnable", function(self)
        local ignite = self.Ignite
        local start_wildfire = self.StartWildfire
        self.StartWildfire = function(burnable, ...)
            local inst = burnable.inst
            if inst:HasTag("structure") and isInsideTerritory(inst) then return end
            return start_wildfire(burnable, ...)
        end
        self.Ignite = function(burnable, ...)
            local inst = burnable.inst
            -- Campfires need their own native burnable component to produce heat and light.
            if not inst:HasTag("campfire") and protects_structure(inst) then return end
            return ignite(burnable, ...)
        end
    end)
end

AddComponentPostInit("inventory", function(self)
    local drop_everything = self.DropEverything
    self.DropEverything = function(inventory, ...)
        local owner = inventory.inst
        if owner ~= nil and owner:HasTag("player") and owner.sg ~= nil and owner.sg:HasStateTag("dead") and isInsideTerritory(owner) then
            return
        end
        return drop_everything(inventory, ...)
    end
end)

AddComponentPostInit("socketholder", function(self)
    local unsocket_everything = self.UnsocketEverything
    if unsocket_everything == nil then return end
    self.UnsocketEverything = function(holder, ...)
        local owner = holder.inst
        if owner ~= nil and owner:HasTag("player") and owner.sg ~= nil and owner.sg:HasStateTag("dead") and isInsideTerritory(owner) then
            return {}
        end
        return unsocket_everything(holder, ...)
    end
end)

local function update_territory_ghost_timer(player)
    if not player:HasTag("playerghost") or not isInsideTerritory(player) then
        player._svd_territory_ghost_time = 0
        return false
    end
    player._svd_territory_ghost_time = math.min(60, (player._svd_territory_ghost_time or 0) + 1)
    local remaining = 60 - player._svd_territory_ghost_time
    if remaining > 0 and remaining % 10 == 0 and player.components.talker ~= nil then
        player.components.talker:Say(T("领地复活倒计时：") .. tostring(remaining) .. T(" 秒"))
    elseif remaining == 0 then
        player._svd_territory_ghost_time = 0
        if player.components.health ~= nil then player.components.health:DeltaPenalty(TUNING.REVIVE_HEALTH_PENALTY) end
        player:PushEvent("respawnfromghost")
        return true
    end
    return false
end

AddPlayerPostInit(function(inst)
    if not inst.ismastersim then return end
    inst._svd_territory_ghost_time = 0
    inst:DoPeriodicTask(1, update_territory_ghost_timer)
    inst._svd_territory_aggro_since = nil
    inst._svd_territory_aggro_cleared = false
    inst:DoPeriodicTask(.25, function(player) update_territory_aggro(player) end)
end)

-- Project-owned container UI template, exercised by the advanced meat rack prefab.
local container_params = require("containers").params
container_params.svd_meatrack = {
    widget = {
        slotpos = { Vector3(-75, 0, 0), Vector3(0, 0, 0), Vector3(75, 0, 0) },
        slotbg = {
            { image = "inv_slot_morsel.tex" },
            { image = "inv_slot_morsel.tex" },
            { image = "inv_slot_morsel.tex" },
        },
        animbank = "ui_meatrack_multi_3x1",
        animbuild = "ui_meatrack_multi_3x1",
        pos = Vector3(0, 200, 0),
        side_align_tip = 160,
    },
    acceptsstacks = false,
    type = "chest",
    itemtestfn = function(container, item)
        return item ~= nil and (item:HasTag("dryable") or item.prefab:match("_dried$") ~= nil)
    end,
}

STRINGS.NAMES.SVD_FARM = T("高级农场")
STRINGS.RECIPE_DESC.SVD_FARM = T("每株多收1个，不返种。成熟后可跨季采收。","+1 per plant. No seeds. Ripe crops keep.")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_FARM = T("一次种下一颗种子。")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.FARMPLOT = T("一次种下一颗种子。")
STRINGS.NAMES.SVD_FARM_BASIC_SKETCH = T("基础农场草图")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_FARM_BASIC_SKETCH = T("把基础农场的建造方法画在了纸上。")
STRINGS.NAMES.SVD_FARM_ADVANCED_SKETCH = T("高级农场草图")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_FARM_ADVANCED_SKETCH = T("把高级农场的建造方法画在了纸上。")
STRINGS.NAMES.SVD_MEATRACK_SKETCH = T("高级晒肉架图纸")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_MEATRACK_SKETCH = T("记录了三格高级晒肉架的建造方法。")
STRINGS.NAMES.SVD_WANDERER_STALL_SKETCH = T("商人蓝图")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_WANDERER_STALL_SKETCH = T("在物品栏右键点击「商人蓝图」学习，解锁随机商人的建造配方。")
for crop, display in pairs({ carrot = T("胡萝卜"), corn = T("玉米"), pumpkin = T("南瓜"), eggplant = T("茄子"), durian = T("榴莲"), pomegranate = T("石榴"), dragonfruit = T("火龙果"), watermelon = T("西瓜") }) do
    STRINGS.NAMES[string.upper("svd_" .. crop .. "_seeds")] = display .. T("种子")
end

AddRecipe2("svd_farm", { Ingredient("boards", 4), Ingredient("cutgrass", 6), Ingredient("rope", 2), Ingredient("poop", 4) }, TECH.LOST, {
    -- Keep the original DST farm entity and its complete ground-layer/decor setup.
    placer = "fast_farmplot_placer",
    product = "fast_farmplot",
    description = "svd_farm",
    min_spacing = 1,
    atlas = "images/svd_farmplots.xml",
    image = "fast_farmplot.tex",
    force_hint = true,
}, { "STRUCTURES", "GARDENING" })

STRINGS.NAMES.SVD_FARM_BASIC = T("基础农场")
STRINGS.RECIPE_DESC.SVD_FARM_BASIC = T("加快初熟。普通一次性作物返种。","Faster growth. Common one-time crops return seeds.")
STRINGS.NAMES.SVD_MEATRACK = T("高级晒肉架")
STRINGS.NAMES.SVD_MEATRACK_BUILD = STRINGS.NAMES.SVD_MEATRACK
STRINGS.NAMES.SVD_RESERVED_ONE_SKETCH = T("待定图纸（一）")
STRINGS.NAMES.SVD_RESERVED_TWO_SKETCH = T("待定图纸（二）")
STRINGS.RECIPE_DESC.SVD_MEATRACK_BUILD = T("晾晒的食物不会腐烂，晾晒加速，可以添加燃料加速晾晒")
AddRecipe2("svd_farm_basic", { Ingredient("boards", 2), Ingredient("cutgrass", 4), Ingredient("poop", 2) }, TECH.LOST, { placer = "slow_farmplot_placer", product = "slow_farmplot", description = "svd_farm_basic", atlas = "images/svd_farmplots.xml", image = "slow_farmplot.tex", force_hint = true }, { "STRUCTURES", "GARDENING" })
-- Use a new recipe key so crafting the old free recipe never counts as learning.
AddRecipe2("svd_meatrack_build", { Ingredient("twigs", 3), Ingredient("rope", 1), Ingredient("charcoal", 2) }, TECH.LOST, {
    product = "svd_meatrack",
    description = "svd_meatrack_build",
    placer = "svd_meatrack_placer",
    atlas = "images/svd_meatrack_icon.xml",
    image = "svd_meatrack.tex",
    force_hint = true,
}, { "STRUCTURES", "COOKING" })

local PRICE_CATALOG = require("svd_economy_prices")
if not GLOBAL.TheNet:IsDedicated() then
    AddClassPostConstruct("widgets/itemtile", function(tile)
        local describe = tile.GetDescriptionString
        tile.GetDescriptionString = function(self, ...)
            local description = describe(self, ...)
            local item = self.item
            if item == nil or not item:IsValid() or description == nil or description == "" then return description end
            local price = PRICE_CATALOG.GetPrice(item.prefab, item)
            if price == nil then return description end
            local label = T("，收购单价 ") .. PRICE_CATALOG.FormatUnitPrice(price) .. T(" 金币")
            local newline = description:find("\n", 1, true)
            return newline ~= nil and (description:sub(1, newline - 1) .. label .. description:sub(newline))
                or (description .. label)
        end
    end)
end

STRINGS.NAMES.SVD_SHIPPING_BIN = T("收购箱")
STRINGS.RECIPE_DESC.SVD_SHIPPING_BIN = T("同类满1金，次晨出售，零头累计。","1+ coin per type. Dawn sale, credit kept.")
AddRecipe2("svd_shipping_bin", { Ingredient("log", 3) }, TECH.NONE, {
    no_deconstruction = true,
    placer = "svd_shipping_bin_placer", atlas = "images/svd_shipping_bin_icon.xml", image = "svd_shipping_bin.tex",
}, { "STRUCTURES", "GARDENING" })

STRINGS.NAMES.SVD_SHIPPING_BIN_ADVANCED = T("高级收购箱")
STRINGS.NAMES.SVD_SHIPPING_BIN_ADVANCED_SKETCH = T("高级收购箱图纸")
STRINGS.RECIPE_DESC.SVD_SHIPPING_BIN_ADVANCED = T("同类满1金，即时出售，零头累计。","1+ coin per type. Instant sale, credit kept.")
AddRecipe2("svd_shipping_bin_advanced", {
    Ingredient("boards", 6), Ingredient("cutstone", 2), Ingredient("gears", 2),
}, TECH.LOST, {
    no_deconstruction = true, placer = "svd_shipping_bin_advanced_placer",
    atlas = "images/svd_shipping_advanced_icons.xml", image = "svd_shipping_bin_advanced.tex",
}, { "STRUCTURES", "GARDENING" })

STRINGS.NAMES.SVD_QUEST_BOARD = T("收集任务板")
STRINGS.RECIPE_DESC.SVD_QUEST_BOARD = T("主线、日常、季节与种植支线。","Main, daily, seasonal and farming quests.")
STRINGS.NAMES.SVD_TERRITORY_STONE = T("领地石")
STRINGS.RECIPE_DESC.SVD_TERRITORY_STONE = T("夜间照明，领地内可读条复活，附带新手商人，能逐渐消除敌意")
STRINGS.NAMES.SVD_TERRITORY_CORE = T("领地核心")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_TERRITORY_CORE = T("任务板发放的团队建设材料。")
STRINGS.NAMES.SVD_MERCHANT = T("兑换商人摊位")
STRINGS.NAMES.SVD_MERCHANT_NPC = T("兑换商人")
STRINGS.RECIPE_DESC.SVD_MERCHANT = T("以固定汇率兑换金币与金块。")
AddRecipe2("svd_quest_board", { Ingredient("twigs", 1) }, TECH.NONE, {
    no_deconstruction = true,
    placer = "svd_quest_board_placer", atlas = "images/svd_feedback_icons.xml", image = "svd_quest_board.tex", min_spacing = 1.5,
}, { "STRUCTURES", "GARDENING" })
AddRecipe2("svd_territory_stone", {
    Ingredient("svd_territory_core", 1),
    Ingredient("log", 2),
    Ingredient("rocks", 2),
}, TECH.NONE, {
    placer = "svd_territory_stone_placer", atlas = "images/svd_territory_icon.xml", image = "svd_territory_torch.tex",
}, { "STRUCTURES", "GARDENING" })
STRINGS.NAMES.SVD_WANDERER_STALL = T("随机商人")
STRINGS.NAMES.SVD_WANDERER_NPC = T("商人")
STRINGS.NAMES.SVD_BEGINNER_NPC = T("新手商人")
STRINGS.NAMES.SVD_WANDERER_STALL_PERMIT = T("摊位证明")
STRINGS.NAMES.SVD_WANDERER_UNLOCK_STONE = T("解锁石")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_WANDERER_STALL_PERMIT = T("每日任务的稀有奖励。用于建造流浪商人摊位。")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_WANDERER_UNLOCK_STONE = T("每日任务的稀有奖励。给予流浪商人可按序解锁新商品。")
STRINGS.RECIPE_DESC.SVD_WANDERER_STALL = T("需要摊位证明；摊位限建于领地石范围内。首摊固定建筑商人，重建不退解锁石。","Permit required. Build in territory. No stone refunds.")
AddRecipe2("svd_wanderer_stall", { Ingredient("boards", 4), Ingredient("cutstone", 2), Ingredient("rope", 2), Ingredient("svd_wanderer_stall_permit", 1) }, TECH.LOST, {
    placer = "svd_wanderer_stall_placer", atlas = "images/svd_feedback_icons.xml", image = "svd_wanderer_stall.tex",
    testfn = function(point)
        if point == nil then return false end
        local x, _, z = point:Get()
        return isPositionInsideTerritory(x, z)
    end,
}, { "STRUCTURES", "GARDENING" })

-- Merchant purchases are real craft-menu recipes, backed by server-side coin checks.
STRINGS.NAMES.SVDPOWER_BATTERY=T("蓄电池","Battery")
modimport("equipment416.lua")
modimport("farm_expansion.lua")
local WANDERER_CATALOG = require("svd_wanderer_products")
-- Each seller type gets its own filter. Otherwise every stall's products appear
-- together in one recipe list, even when the nearby stall sells only one catalog.
for index, type_def in ipairs(WANDERER_CATALOG.types) do
    local filter = "SVD_WANDERER_" .. string.upper(type_def.key)
    STRINGS.UI.CRAFTING_FILTERS[filter] = type_def.name
    AddRecipeFilter({ name = filter, atlas = "images/inventoryimages.xml", image = "homesign.tex" }, 5 + index)
end
local WANDERER_BUY_RECIPES = {}
local WANDERER_RPC_NAMESPACE = "svd_wanderer_shop"
local function wanderer_random_builder_tag(type_def, prefab)
    return "svd_wanderer_random_" .. type_def.key .. "_" .. prefab
end
local function wanderer_unlock_builder_tag(type_def, unlock_level)
    return "svd_wanderer_shop_" .. type_def.key .. "_unlock_" .. tostring(unlock_level)
end
local function clear_wanderer_shop_tags(player)
    local type_def = WANDERER_CATALOG.types[player._svd_open_wanderer_type]
    if type_def ~= nil then
        player:RemoveTag("svd_wanderer_shop_" .. type_def.key)
        local max_unlock = 0
        for _, entry in ipairs(type_def.catalog) do
            if entry.unlock ~= nil then max_unlock = math.max(max_unlock, entry.unlock) end
        end
        for unlock_level = 0, max_unlock do
            player:RemoveTag(wanderer_unlock_builder_tag(type_def, unlock_level))
        end
        local offer = player._svd_open_wanderer_offer
        if offer ~= nil then player:RemoveTag(wanderer_random_builder_tag(type_def, offer)) end
    end
    player._svd_open_wanderer_unlock_count = 0
    player._svd_open_wanderer_stall_guid = nil
    for k in pairs(player._svdf_stock or {}) do player:RemoveTag("svdf_offer_"..k) end
    player._svdf_stock=nil
    player._svdf_stock_count=nil
    player._svd_open_wanderer_offer = nil
end
local function set_wanderer_shop_tags(player, shop_type, random_prefab, unlock_count, stall_guid)
    clear_wanderer_shop_tags(player)
    player._svd_open_wanderer_type = shop_type
    local type_def = WANDERER_CATALOG.types[shop_type]
    if type_def == nil then return end
    local max_unlock = 0
    for _, entry in ipairs(type_def.catalog) do
        if entry.unlock ~= nil then max_unlock = math.max(max_unlock, entry.unlock) end
    end
    unlock_count = math.max(0, math.min(max_unlock, math.floor(tonumber(unlock_count) or 0)))
    player._svd_open_wanderer_unlock_count = unlock_count
    player._svd_open_wanderer_stall_guid = stall_guid
    player:AddTag("svd_wanderer_shop_" .. type_def.key)
    for unlock_level = 0, unlock_count do
        player:AddTag(wanderer_unlock_builder_tag(type_def, unlock_level))
    end
    if shop_type==9 and random_prefab then
        player._svdf_stock={}
        player._svdf_stock_count=0
        for k in string.gmatch(random_prefab,"|([^|]+)") do
            player._svdf_stock_count=player._svdf_stock_count+1
            player._svdf_stock[k]=player._svdf_stock_count
            player:AddTag("svdf_offer_"..k)
        end
        random_prefab=string.match(random_prefab,"^[^|]*")
    end
    if random_prefab ~= nil and random_prefab ~= "" then
        player._svd_open_wanderer_offer = random_prefab
        player:AddTag(wanderer_random_builder_tag(type_def, random_prefab))
    end
end

local function close_wanderer_shop(player)
    player._svd_open_wanderer_stall = nil
    player._svd_purchase_counts = nil
    set_wanderer_shop_tags(player, nil)
end

local function open_wanderer_shop(player, npc)
    if not player:IsValid() or not npc:IsValid() or player:HasTag("playerghost") or not player:IsNear(npc, 4) then
        return false
    end
    local stall = npc ~= nil and npc._svd_wanderer_stall or nil
    local shop = stall ~= nil and stall:IsValid() and stall.components.svd_wanderershop or nil
    if shop == nil or not shop:IsOpen() then return false end
    local random_prefab = shop:DisplayOffer()
    player._svd_open_wanderer_stall = stall
    set_wanderer_shop_tags(player, shop.shop_type, random_prefab, shop.unlock_count, stall.GUID)
    SendModRPCToClient(CLIENT_MOD_RPC[WANDERER_RPC_NAMESPACE].OPEN_SHOP, player.userid, shop.shop_type, random_prefab, shop.unlock_count, stall.GUID, shop:StockSummary())
    return true
end

local territory_range=AddAction("SVD_TERRITORY_RANGE",T("切换领地范围显示","Toggle border"),function(act)
    local stone=act.target
    if not (stone and stone.SvdToggleBorder) then return false end
    stone:SvdToggleBorder()
    return true
end)
territory_range.rmb=true
AddStategraphActionHandler("wilson",GLOBAL.ActionHandler(territory_range,"doshortaction"))
AddStategraphActionHandler("wilson_client",GLOBAL.ActionHandler(territory_range,"doshortaction"))
local OPEN_WANDERER_SHOP = AddAction("SVD_OPEN_WANDERER_SHOP", T("交易"), function(act)
    local player, npc = act.doer, act.target
    if player == nil or npc == nil or not player:IsNear(npc, 4) then return false end
    if npc.RequestTrade ~= nil and not npc:RequestTrade(player, function() open_wanderer_shop(player, npc) end) then
        return true
    end
    return open_wanderer_shop(player, npc)
end)
OPEN_WANDERER_SHOP.priority = 10
OPEN_WANDERER_SHOP.distance = 2.5
OPEN_WANDERER_SHOP.rmb = false
AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(OPEN_WANDERER_SHOP, "doshortaction"))
AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(OPEN_WANDERER_SHOP, "doshortaction"))

local REFRESH_WANDERER_STOCK = AddAction("SVD_REFRESH_WANDERER_STOCK", T("刷新随机商品（50金币）"), function(act)
    local stall, player = act.target, act.doer
    local shop = stall ~= nil and stall:IsValid() and stall.components.svd_wanderershop or nil
    if shop == nil or player == nil or not player:IsNear(stall, 6) then return false end
    local ok, _, key, value = shop:RefreshRandomProduct(player)
    if key~="pending" then require("svd_notice").Send(player, key or "no_stock", value) end
    return ok
end)
REFRESH_WANDERER_STOCK.rmb = true
REFRESH_WANDERER_STOCK.silent_generic_fail = true
AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(REFRESH_WANDERER_STOCK, "doshortaction"))
AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(REFRESH_WANDERER_STOCK, "doshortaction"))
local inspectable_scene_action_callbacks = {}
local function add_inspectable_scene_action(fn)
    inspectable_scene_action_callbacks[#inspectable_scene_action_callbacks + 1] = fn
end
AddComponentAction("SCENE", "inspectable", function(inst, doer, actions, right)
    for _, fn in ipairs(inspectable_scene_action_callbacks) do
        fn(inst, doer, actions, right)
    end
end)
local container_scene_action_callbacks = {}
local function add_container_scene_action(fn)
    container_scene_action_callbacks[#container_scene_action_callbacks + 1] = fn
end
AddComponentAction("SCENE", "container", function(inst, doer, actions, right)
    for _, fn in ipairs(container_scene_action_callbacks) do
        fn(inst, doer, actions, right)
    end
end)
-- Use the native inherent scene-action hook as a client-safe fallback. The
-- inspectable component is only added on the master sim, so scene callbacks
-- registered for inspectable alone can leave clients with LOOKAT/WALKTO.
local function add_shop_scene_action(inst)
    -- Use the entity API so the action id is copied to actionreplica and is
    -- available to remote clients' action picker, not only the master sim.
    inst:SetInherentSceneAction(OPEN_WANDERER_SHOP)
end
AddPrefabPostInit("svd_wanderer_npc", add_shop_scene_action)
AddPrefabPostInit("svd_beginner_npc", add_shop_scene_action)
AddModRPCHandler(WANDERER_RPC_NAMESPACE, "CLOSE_SHOP", function(player)
    if player ~= nil then close_wanderer_shop(player) end
end)
local function close_stall_client(stall_guid)
    local player = GLOBAL.ThePlayer
    if player == nil or player._svd_open_wanderer_stall_guid ~= stall_guid then return end
    local def = WANDERER_CATALOG.types[player._svd_open_wanderer_type]
    local hud = player.HUD
    local controls = hud ~= nil and hud.controls or nil
    local menu = controls ~= nil and controls.craftingmenu or nil
    local recipes = menu ~= nil and menu.craftingmenu or nil
    local active_shop = def ~= nil and recipes ~= nil
        and recipes.current_filter_name == "SVD_WANDERER_" .. string.upper(def.key)
    close_wanderer_shop(player)
    if active_shop then hud:CloseCrafting() end
    player:PushEvent("refreshcrafting")
end
AddClientModRPCHandler(WANDERER_RPC_NAMESPACE, "CLOSE_STALL", close_stall_client)
AddClientModRPCHandler(WANDERER_RPC_NAMESPACE, "OPEN_SHOP", function(shop_type, random_prefab, unlock_count, stall_guid, stock)
    local player = GLOBAL.ThePlayer
    if player == nil or type(shop_type) ~= "number" then return end
    set_wanderer_shop_tags(player, shop_type, random_prefab, unlock_count, stall_guid)
    player._svd_purchase_counts = stock and require("json").decode(stock) or {}
    player:PushEvent("svd_offer_counts")
    if player.HUD ~= nil then
        player.HUD:OpenCrafting()
        local menu = player.HUD.controls ~= nil and player.HUD.controls.craftingmenu or nil
        local type_def = WANDERER_CATALOG.types[shop_type]
        local recipe_menu = menu ~= nil and menu.craftingmenu or nil
        if recipe_menu ~= nil and type_def ~= nil and recipe_menu.SelectFilter ~= nil then
            menu:RebuildRecipes()
            recipe_menu:SelectFilter("SVD_WANDERER_" .. string.upper(type_def.key), true)
            recipe_menu:Refresh()
        end
    end
    player:PushEvent("refreshcrafting")
end)
AddClientModRPCHandler(WANDERER_RPC_NAMESPACE, "STOCK_CHANGED", function(shop_type, random_prefab, unlock_count, stall_guid, stock)
    local player = GLOBAL.ThePlayer
    if player == nil or player._svd_open_wanderer_type ~= shop_type or player._svd_open_wanderer_stall_guid ~= stall_guid then return end
    set_wanderer_shop_tags(player, shop_type, random_prefab, unlock_count, stall_guid)
    player._svd_purchase_counts = stock and require("json").decode(stock) or {}
    player:PushEvent("svd_offer_counts")
    player:PushEvent("refreshcrafting")
end)
AddPrefabPostInit("player_classified", function(inst)
    inst._svd_coin_balance = GLOBAL.net_uint(inst.GUID, "svd.coin_balance")
end)
AddPlayerPostInit(function(player)
    if not GLOBAL.TheWorld.ismastersim then return end
    local function sync(inst, retries)
        local economy = GLOBAL.TheWorld.components.svd_economy
        if economy ~= nil and economy:SyncCoins(inst) then return end
        if retries < 12 then
            inst:DoTaskInTime(.25, sync, retries + 1)
        end
    end
    player:DoTaskInTime(0, sync, 0)
    player:ListenForEvent("playeractivated", function(inst) sync(inst, 0) end)
end)
if not GLOBAL.TheNet:IsDedicated() then
    AddClassPostConstruct("widgets/statusdisplays", function(status, owner)
        local Coins = GLOBAL.require("widgets/svd_coin_display")
        status:AddChild(Coins(owner, status))
    end)
end

AddClassPostConstruct("screens/playerhud", function(self)
    local close = self.CloseCrafting
    if close ~= nil then self.CloseCrafting = function(hud, ...)
        local player = GLOBAL.ThePlayer
        if player ~= nil and player._svd_open_wanderer_type ~= nil then
            set_wanderer_shop_tags(player, nil)
            SendModRPCToServer(MOD_RPC[WANDERER_RPC_NAMESPACE].CLOSE_SHOP)
            player:PushEvent("refreshcrafting")
        end
        return close(hud, ...)
    end end
end)

-- Keep the shipping bin on DST's native RUMMAGE path so clicks get its normal
-- opencontainer event, visibility checks, and replicated container widget.
local function add_shipping_bin_rummage_action(inst, doer, actions, right)
    if right or (inst.prefab ~= "svd_shipping_bin" and not inst:HasTag("svd_shipping_bin")) then return end
    local has_rummage = false
    for _, action in ipairs(actions) do
        if action == ACTIONS.RUMMAGE then has_rummage = true end
    end
    for index = #actions, 1, -1 do
        if actions[index] == ACTIONS.LOOKAT then table.remove(actions, index) end
    end
    if not has_rummage then actions[#actions + 1] = ACTIONS.RUMMAGE end
end
add_container_scene_action(add_shipping_bin_rummage_action)
add_inspectable_scene_action(add_shipping_bin_rummage_action)
local function is_shipping_bin_rummage_action_valid(inst, action, right)
    return action == ACTIONS.RUMMAGE and not right
        and (inst.prefab == "svd_shipping_bin" or inst:HasTag("svd_shipping_bin"))
end
AddComponentAction("ISVALID", "container", is_shipping_bin_rummage_action_valid)
AddComponentAction("ISVALID", "inspectable", is_shipping_bin_rummage_action_valid)

-- Scene component callbacks run through replicated action-component lists.
-- Explicitly prioritize these two left-click interactions in the picker too,
-- so clients always show the intended action instead of LOOKAT/WALKTO.
AddComponentPostInit("playeractionpicker", function(self)
    local get_left_click_actions = self.GetLeftClickActions
    self.GetLeftClickActions = function(picker, position, target)
        local actions = get_left_click_actions(picker, position, target)
        if target == nil or not target:IsValid() then return actions end
        local doer = picker.inst
        local inventory = doer ~= nil and doer.replica ~= nil and doer.replica.inventory or nil
        local held = inventory ~= nil and inventory:GetActiveItem() or nil

        local is_wanderer = target.prefab == "svd_wanderer_npc" or target:HasTag("svd_wanderer")
        if target:HasTag("svd_beginner_npc") or is_wanderer and (held == nil or held.prefab ~= "svd_wanderer_unlock_stone") then
            for index = #actions, 1, -1 do
                if actions[index] == ACTIONS.LOOKAT or actions[index] == OPEN_WANDERER_SHOP then
                    table.remove(actions, index)
                end
            end
            actions = picker:SortActionList({ OPEN_WANDERER_SHOP }, target, nil)
        elseif target:HasTag("svdpower_control") and held == nil then
            return picker:SortActionList({ ACTIONS.SVDPOWER_REPORT }, target, nil)
        elseif target.prefab == "svd_lottery_machine" and held == nil then
            return picker:SortActionList({ ACTIONS.SVD_LOTTERY_DRAW }, target, nil)
        elseif (target.prefab == "svd_shipping_bin" or target:HasTag("svd_shipping_bin")) and held == nil then
            for index = #actions, 1, -1 do
                if actions[index] == ACTIONS.LOOKAT or actions[index] == ACTIONS.RUMMAGE then
                    table.remove(actions, index)
                end
            end
            actions = picker:SortActionList({ ACTIONS.RUMMAGE }, target, nil)
        end
        return actions
    end
    local get_right_click_actions = self.GetRightClickActions
    self.GetRightClickActions = function(picker, position, target, spellbook)
        if target ~= nil and target:IsValid() and target:HasTag("svdpower_portable") and target:HasTag("svdpower_deployed")
            and picker.inst.replica.inventory:GetActiveItem() == nil then
            return picker:SortActionList({ ACTIONS.SVDPOWER_RETRIEVE }, target, nil)
        end
        if target ~= nil and target:IsValid() and target.prefab == "svd_wanderer_stall" then
            local shop = target.components.svd_wanderershop
            local def = WANDERER_CATALOG.types[shop ~= nil and shop.shop_type or target._svd_shop_type:value()]
            local unlocks = shop ~= nil and shop.unlock_count or target._svd_shop_unlocks:value()
            local inventory = picker.inst.replica.inventory
            local active = inventory ~= nil and inventory:GetActiveItem() or nil
            local equipped = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
            if active == nil and (equipped == nil or not equipped:HasTag("hammer"))
                and def ~= nil and def.random_unlock ~= nil and unlocks >= def.random_unlock then
                return picker:SortActionList({ REFRESH_WANDERER_STOCK }, target, nil)
            end
        end
        if target ~= nil and target:IsValid()
            and (target.prefab == "svd_shipping_bin" or target:HasTag("svd_shipping_bin")
                or target:HasTag("svdpower_gold_extractor")) then
            local inventory = picker.inst ~= nil and picker.inst.replica ~= nil and picker.inst.replica.inventory or nil
            local active = inventory ~= nil and inventory:GetActiveItem() or nil
            local equipped = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
            -- Match DST's input precedence: a cursor item takes priority over equipment.
            local tool = active or equipped
            if tool ~= nil and tool:HasTag("hammer") then
                return picker:SortActionList({ ACTIONS.HAMMER }, target, tool)
            end
            if active == nil then return picker:SortActionList({ ACTIONS.LOOKAT }, target, nil) end
            return get_right_click_actions(picker, position, target, spellbook)
        end
        return get_right_click_actions(picker, position, target, spellbook)
    end
end)

local function add_wanderer_purchase_recipe(type_def, product, unlock, random_slot, order)
    if type_def.id==9 and not random_slot then unlock=0 end
    local suffix = random_slot and ("random_" .. product.key) or product.key
    local recipe = "svd_wanderer_buy_" .. type_def.key .. "_" .. suffix
    local item_name = STRINGS.NAMES[string.upper(product.prefab)] or product.prefab
    STRINGS.NAMES[string.upper(recipe)] = item_name .. (product.pack > 1 and (" ×" .. product.pack) or "")
    STRINGS.RECIPE_DESC[string.upper(recipe)] = require("svd_offer_text").Describe(product,random_slot,0)
    AddRecipe2(recipe, {}, TECH.NONE, {
        product = product.prefab,
        description = recipe,
        nounlock = true,
        builder_tag = type_def.id==9 and not random_slot and ("svdf_offer_"..product.key) or random_slot and wanderer_random_builder_tag(type_def, product.key)
            or wanderer_unlock_builder_tag(type_def, unlock or 0),
        atlas = product.atlas,
        image = product.image,
    }, { "SVD_WANDERER_" .. string.upper(type_def.key) })
    WANDERER_BUY_RECIPES[recipe] = { typeid = type_def.id, key = product.key, product = product,
        unlock = unlock or 0, random = random_slot == true, order = order }
end
for _, type_def in ipairs(WANDERER_CATALOG.types) do
    for order, entry in ipairs(type_def.catalog) do
        if entry.random then
            local order = type_def.random_position
            local placeholder = "svd_wanderer_buy_" .. type_def.key .. "_random_locked"
            STRINGS.NAMES[string.upper(placeholder)] = T("随机商品（未解锁）")
            STRINGS.RECIPE_DESC[string.upper(placeholder)] = T("给予解锁石后开放，每天轮换一种商品。")
            AddRecipe2(placeholder, {}, TECH.NONE, {
                product = "blueprint", description = placeholder,
                nounlock = true, builder_tag = "svd_wanderer_locked_placeholder",
                atlas = "images/inventoryimages.xml", image = "blueprint.tex",
            }, { "SVD_WANDERER_" .. string.upper(type_def.key) })
            WANDERER_BUY_RECIPES[placeholder] = { typeid = type_def.id, unlock = entry.unlock,
                random = true, placeholder = true, order = order }
            for _, product in ipairs(type_def.random_goods) do
                add_wanderer_purchase_recipe(type_def, product, entry.unlock, true, order)
            end
        else
            add_wanderer_purchase_recipe(type_def, entry, entry.unlock, false, order)
        end
    end
end

-- MiniMax shows fewer seeds in winter. Reserve the seven seasonal cells
-- even when their seeds are unavailable, so the random slot stays at nine.
for i=2,8 do
    local id="svd_wanderer_buy_minimax_empty_"..i
    STRINGS.NAMES[string.upper(id)]=T("当季种子栏","Seasonal Seeds")
    STRINGS.RECIPE_DESC[string.upper(id)]=T("随季节补货，冬季无应季种子。","Seasonal stock. Empty in winter.")
    AddRecipe2(id,{},TECH.NONE,{product="seeds",description=id,nounlock=true,
        builder_tag="svd_wanderer_locked_placeholder",atlas="images/inventoryimages.xml",image="seeds.tex"},
        {"SVD_WANDERER_MINIMAX"})
    WANDERER_BUY_RECIPES[id]={typeid=9,placeholder=true,seasonal=true,order=i,unlock=math.max(0,i-4)}
end
local function slot_notice(player,offer)
    return offer and offer.seasonal and (player._svd_open_wanderer_unlock_count or 0)>=offer.unlock and "seasonal" or "locked"
end
local function can_buy_from_stall(stall, recipe_def)
    if recipe_def.placeholder then return false end
    if stall == nil or not stall:IsValid() or not stall:HasTag("svd_wanderer_stall") then return false end
    local shop = stall.components ~= nil and stall.components.svd_wanderershop or nil
    local shop_type = shop ~= nil and shop.shop_type or stall._svd_shop_type:value()
    if shop_type ~= recipe_def.typeid then return false end
    if shop_type==9 and shop and not recipe_def.random then return shop:SeedSlot(recipe_def.key)<=shop.unlock_count end
    local unlock_count = shop ~= nil and shop.unlock_count
        or stall._svd_shop_unlocks ~= nil and stall._svd_shop_unlocks:value() or 0
    if unlock_count < (recipe_def.unlock or 0) then return false end
    if recipe_def.random then
        local random_prefab = shop ~= nil and shop:GetVisibleRandomOffer()
            or stall._svd_shop_random ~= nil and stall._svd_shop_random:value() or ""
        if random_prefab ~= recipe_def.key then return false end
    end
    return true
end

local wanderer_stalls = {}
local function refresh_open_wanderer_shop(stall)
    if not GLOBAL.TheWorld.ismastersim then return end
    local shop = stall ~= nil and stall:IsValid() and stall.components ~= nil and stall.components.svd_wanderershop or nil
    if shop == nil then return end
    local random_prefab = shop:DisplayOffer()
    for _, player in ipairs(GLOBAL.AllPlayers or {}) do
        if player._svd_open_wanderer_stall == stall then
            set_wanderer_shop_tags(player, shop.shop_type, random_prefab, shop.unlock_count, stall.GUID)
            SendModRPCToClient(CLIENT_MOD_RPC[WANDERER_RPC_NAMESPACE].STOCK_CHANGED, player.userid, shop.shop_type, random_prefab, shop.unlock_count, stall.GUID, shop:StockSummary())
        end
    end
end
local function register_wanderer_stall(stall)
    wanderer_stalls[stall] = true
    stall:ListenForEvent("svd_wanderer_random_stock_changed", refresh_open_wanderer_shop)
    stall:ListenForEvent("svd_wanderer_count_changed", refresh_open_wanderer_shop)
    stall:ListenForEvent("svd_wanderer_unlock_changed", refresh_open_wanderer_shop)
    local function close_for_visitors()
        if GLOBAL.TheWorld == nil or not GLOBAL.TheWorld.ismastersim then return end
        for _, player in ipairs(GLOBAL.AllPlayers or {}) do
            if player._svd_open_wanderer_stall == stall then
                if player == GLOBAL.ThePlayer and player.HUD ~= nil then
                    close_stall_client(stall.GUID)
                else
                    close_wanderer_shop(player)
                    if player.userid ~= nil then
                        SendModRPCToClient(CLIENT_MOD_RPC[WANDERER_RPC_NAMESPACE].CLOSE_STALL, player.userid, stall.GUID)
                    end
                end
            end
        end
    end
    stall:ListenForEvent("svd_wanderer_closed", close_for_visitors)
    stall:ListenForEvent("onremove", function()
        close_for_visitors()
        wanderer_stalls[stall] = nil
    end)
end
AddPrefabPostInit("svd_wanderer_stall", register_wanderer_stall)
AddPrefabPostInit("svd_wanderer_stall", function(stall) stall:SetInherentSceneAction(ACTIONS.LOOKAT) end)
AddPrefabPostInit("svd_beginner_npc", register_wanderer_stall)

local function nearby_wanderer_stall(player, recipe_def)
    if player == nil or not player:IsValid() or player._svd_open_wanderer_type ~= recipe_def.typeid then return nil end
    local opened_stall_guid = player._svd_open_wanderer_stall_guid
    local x, y, z = player.Transform:GetWorldPosition()
    local closest, closest_distance
    for stall in pairs(wanderer_stalls) do
        if (opened_stall_guid == nil or stall.GUID == opened_stall_guid) and can_buy_from_stall(stall, recipe_def) then
            local npc = stall._svd_wanderer_npc
            local anchor = npc ~= nil and npc:IsValid() and npc or stall
            local sx, _, sz = anchor.Transform:GetWorldPosition()
            local dx, dz = x - sx, z - sz
            local distance = dx * dx + dz * dz
            if distance <= 6 * 6 and (closest_distance == nil or distance < closest_distance) then
                closest, closest_distance = stall, distance
            end
        end
    end
    return closest
end
local function wanderer_recipe_name(recipe)
    return type(recipe) == "table" and recipe.name or recipe
end

local function purchase_wanderer_offer(player, stall_guid, recipe, sequence, quantity)
    if player == nil or not player:IsValid() or player:HasTag("playerghost") then return false end
    if type(sequence) ~= "number" or sequence < 1 or sequence > 2147483647 or sequence % 1 ~= 0
        or sequence <= (player._svd_last_wanderer_purchase or 0) or (quantity ~= 1 and quantity ~= 10) then
        return false
    end
    local def = type(recipe) == "string" and WANDERER_BUY_RECIPES[recipe] or nil
    local stall = player._svd_open_wanderer_stall
    local shop = stall ~= nil and stall:IsValid() and stall.components.svd_wanderershop or nil
    if def == nil or shop == nil or shop.shop_type ~= def.typeid or stall.GUID ~= stall_guid then return false end
    local npc = stall._svd_wanderer_npc or stall
    if not npc:IsValid() or not player:IsNear(npc, 6) then return false end
    player._svd_last_wanderer_purchase = sequence
    if def.placeholder then
        require("svd_notice").Send(player,slot_notice(player,def))
        return false
    end
    return shop:Purchase(player, def.key, def.random, quantity)
end
AddModRPCHandler(WANDERER_RPC_NAMESPACE, "PURCHASE", purchase_wanderer_offer)

local function click_wanderer_offer(player, recipe, batch)
    local stall_guid = player._svd_open_wanderer_stall_guid
    local now = GLOBAL.GetStaticTime()
    if stall_guid == nil or player._svd_last_shop_click_at == now then return end
    player._svd_last_shop_click_at = now
    local sequence = (player._svd_next_wanderer_purchase or 0) + 1
    player._svd_next_wanderer_purchase = sequence
    local quantity = batch and 10 or 1
    if GLOBAL.TheWorld.ismastersim then
        purchase_wanderer_offer(player, stall_guid, recipe, sequence, quantity)
    else
        SendModRPCToServer(MOD_RPC[WANDERER_RPC_NAMESPACE].PURCHASE, stall_guid, recipe, sequence, quantity)
    end
end

local function trade_ctrl_down()
    local input = GLOBAL.TheInput
    return input ~= nil and (input:IsKeyDown(GLOBAL.KEY_CTRL)
        or input:IsKeyDown(GLOBAL.KEY_LCTRL) or input:IsKeyDown(GLOBAL.KEY_RCTRL))
end

local function wrap_wanderer_button(button, get_recipe, click)
    if button._svd_shop_wrapped then return end
    button._svd_shop_wrapped = true
    local on_down, on_click, while_down, on_control = button.ondown, button.onclick, button.whiledown, button.OnControl
    local press
    local ctrl
    button.OnControl = function(widget, control, down, ...)
        ctrl = down and (control == GLOBAL.CONTROL_PRIMARY or GLOBAL.TheFrontEnd.isprimary == true
            or GLOBAL.TheInput:IsMouseDown(GLOBAL.MOUSEBUTTON_LEFT)) and trade_ctrl_down()
        local handled = on_control(widget, control, down, ...)
        if not down then press = nil end
        ctrl = nil
        return handled
    end
    button:SetOnDown(function(...)
        local recipe = get_recipe()
        if recipe == nil then
            press = nil
            if on_down ~= nil then on_down(...) end
        else
            press = { recipe = recipe, batch = ctrl }
            button.recipe_held, button.last_recipe_click = false, nil
        end
    end)
    button:SetWhileDown(function(...)
        if press == nil and get_recipe() == nil and while_down ~= nil then while_down(...) end
    end)
    button:SetOnClick(function(...)
        local recipe = get_recipe()
        local gesture = press
        press = nil
        if recipe ~= nil then
            if gesture ~= nil and gesture.recipe == recipe then
                click(recipe, gesture.batch == true)
            end
        elseif gesture == nil and on_click ~= nil then
            on_click(...)
        end
    end)
end

AddComponentPostInit("builder", function(self)
    local old_load = self.OnLoad
    self.OnLoad = function(builder, data, ...)
        local result = old_load(builder, data, ...)
        if data.buffered_builds ~= nil and data.buffered_builds.svd_meatrack then
            -- Carry over paid materials. Vanilla still checks recipe knowledge when placing.
            builder:SetBuildBuffered("svd_meatrack_build", true)
        end
        return result
    end
    local old_has = self.HasIngredients
    self.HasIngredients = function(builder, recipe, ...)
        local def = WANDERER_BUY_RECIPES[wanderer_recipe_name(recipe)]
        if def ~= nil then return nearby_wanderer_stall(builder.inst, def) ~= nil end
        return old_has(builder, recipe, ...)
    end
    local old_build = self.DoBuild
    self.DoBuild = function(builder, recipe_name, ...)
        if recipe_name == "svd_meatrack_build" and not builder:KnowsRecipe(recipe_name, true) then return false end
        local def = WANDERER_BUY_RECIPES[wanderer_recipe_name(recipe_name)]
        if def ~= nil then return false end
        return old_build(builder, recipe_name, ...)
    end
    local old_make_recipe_from_menu = self.MakeRecipeFromMenu
    self.MakeRecipeFromMenu = function(builder, recipe, ...)
        local def = WANDERER_BUY_RECIPES[wanderer_recipe_name(recipe)]
        if def ~= nil then return false end
        return old_make_recipe_from_menu(builder, recipe, ...)
    end
end)

AddClassPostConstruct("components/builder_replica", function(self)
    local old_has = self.HasIngredients
    self.HasIngredients = function(builder, recipe, ...)
        local def = WANDERER_BUY_RECIPES[wanderer_recipe_name(recipe)]
        if def ~= nil then
            if def.placeholder then return false end
            -- The recipe panel runs on the client, where the server-only shop
            -- component and its tracked stall table may not exist. Use the
            -- synchronized open-shop and unlock tags to enable the button;
            -- Builder:DoBuild still performs the authoritative proximity,
            -- stock, and coin checks on the master simulation.
            local player = builder.inst
            local type_def = WANDERER_CATALOG.types[def.typeid]
            if type_def == nil or player._svd_open_wanderer_type ~= def.typeid then return false end
            if def.typeid==9 and not def.random then return player:HasTag("svdf_offer_"..def.key) end
            local required_tag = def.random
                and wanderer_random_builder_tag(type_def, def.key)
                or wanderer_unlock_builder_tag(type_def, def.unlock or 0)
            return player:HasTag(required_tag)
        end
        return old_has(builder, recipe, ...)
    end
    local old_make_recipe_from_menu = self.MakeRecipeFromMenu
    self.MakeRecipeFromMenu = function(builder, recipe, skin, ...)
        local def = WANDERER_BUY_RECIPES[wanderer_recipe_name(recipe)]
        if def ~= nil then return end
        return old_make_recipe_from_menu(builder, recipe, skin, ...)
    end
end)

AddClassPostConstruct("widgets/redux/craftingmenu_hud", function(self)
    local rebuild = self.RebuildRecipes
    self.RebuildRecipes = function(hud, ...)
        rebuild(hud, ...)
        local owner = hud.owner
        local builder = owner ~= nil and owner.replica.builder or nil
        if builder == nil then return end

        -- The Everything tab also lists recipes with the vanilla "hide" state.
        for recipe, offer in pairs(WANDERER_BUY_RECIPES) do
            if (offer.seasonal and offer.order <= (owner._svdf_stock_count or 1))
                or (offer.typeid==9 and not offer.random and not offer.seasonal and not (owner._svdf_stock and owner._svdf_stock[offer.key])) or owner._svd_open_wanderer_type ~= offer.typeid
                or (offer.random and offer.placeholder and owner._svd_open_wanderer_offer ~= nil)
                or (offer.random and not offer.placeholder and not builder:CanLearn(recipe)) then
                hud.valid_recipes[recipe] = nil
            elseif not builder:CanLearn(recipe) and hud.valid_recipes[recipe] ~= nil then
                local meta = hud.valid_recipes[recipe].meta
                meta.can_build = false
                meta.build_state = "hint"
            end
        end
        local rack = hud.valid_recipes.svd_meatrack_build
        if rack ~= nil and rack.meta.build_state == "buffered" and not builder:KnowsRecipe(rack.recipe, true) then
            rack.meta.build_state = "hint"
            rack.meta.can_build = false
        end
    end
end)

AddClassPostConstruct("widgets/redux/craftingmenu_details", function(details)
    local function get_offer_name()
        local recipe = details.data ~= nil and details.data.recipe.name or nil
        return WANDERER_BUY_RECIPES[recipe] ~= nil and recipe or nil
    end
    -- DST caches the description when the selected recipe stays the same.
    local populate=details.PopulateRecipeDetailPanel
    details.PopulateRecipeDetailPanel=function(widget,data,...)
        local name=data and data.recipe and data.recipe.name
        local offer=name and WANDERER_BUY_RECIPES[name]
        if offer and offer.product then
            local fmt=require("svd_offer_text")
            local counts=widget.owner._svd_purchase_counts or {}
            STRINGS.RECIPE_DESC[string.upper(name)]=fmt.Describe(offer.product,offer.random,
                counts[fmt.Key(offer.product,offer.random)] or 0)
        end
        return populate(widget,data,...)
    end
    details.inst:ListenForEvent("svd_offer_counts",function()
        if get_offer_name() and details:IsVisible() then
            local data=details.data
            details.data=nil
            details:PopulateRecipeDetailPanel(data)
        end
    end,details.owner)
    local function wrap_build_button(root)
        wrap_wanderer_button(root.button, get_offer_name, function(recipe, batch)
            click_wanderer_offer(details.owner, recipe, batch)
        end)
    end
    if details.build_button_root ~= nil and details.build_button_root.button ~= nil then
        wrap_build_button(details.build_button_root)
    end
    local make_button = details._MakeBuildButton
    details._MakeBuildButton = function(widget, ...)
        local root = make_button(widget, ...)
        wrap_build_button(root)
        return root
    end
    local update = details.UpdateBuildButton
    details.UpdateBuildButton = function(widget, ...)
        update(widget, ...)
        local root = widget.build_button_root
        if root == nil or get_offer_name() == nil then return end
        if widget.data.meta.build_state == "hint" then
            root.teaser:SetString((require("svd_notice").Format(slot_notice(widget.owner,WANDERER_BUY_RECIPES[get_offer_name()]))))
        elseif root.button:IsVisible() then
            root.button:SetText(T("购买"))
        end
    end
end)

AddClassPostConstruct("widgets/redux/craftingmenu_widget", function(menu)
    local update_grid = menu.UpdateRecipeGrid
    menu.UpdateRecipeGrid = function(widget, ...)
        local type_def = WANDERER_CATALOG.types[widget.owner._svd_open_wanderer_type]
        if type_def ~= nil and widget.current_filter_name == "SVD_WANDERER_" .. string.upper(type_def.key) then
            -- Keep physical slots stable when more goods are unlocked after the random slot.
            local function position(entry)
                if entry.typeid==9 and not entry.random and not entry.seasonal then
                    return (widget.owner._svdf_stock or {})[entry.key] or 99
                end
                return entry.order
            end
            table.sort(widget.filtered_recipes, function(first, second)
                local a, b = WANDERER_BUY_RECIPES[first.recipe.name], WANDERER_BUY_RECIPES[second.recipe.name]
                if (a == nil) ~= (b == nil) then return a ~= nil end
                if a ~= nil and position(a) ~= position(b) then return position(a) < position(b) end
                return first.recipe.name < second.recipe.name
            end)
            local current = widget.details_root.data
            local selected = widget.filtered_recipes[1]
            if current ~= nil then
                for _, data in ipairs(widget.filtered_recipes) do
                    if data.recipe.name == current.recipe.name then selected = data; break end
                end
            end
            if current ~= selected then widget:PopulateRecipeDetailPanel(selected) end
        end
        return update_grid(widget, ...)
    end
    for _, cell in ipairs(menu.recipe_grid.widgets_to_update) do
        local button = cell.cell_root
        local on_click = button.onclick
        wrap_wanderer_button(button, function()
            local recipe = cell.data ~= nil and cell.data.recipe.name or nil
            return WANDERER_BUY_RECIPES[recipe] ~= nil and recipe or nil
        end, function(recipe, batch)
            if batch or cell.data == menu.details_root.data then
                click_wanderer_offer(menu.owner, recipe, batch)
            else
                on_click()
                button.last_recipe_click = nil
            end
        end)
    end
end)

AddClassPostConstruct("widgets/redux/craftingmenu_pinslot", function(slot)
    local set_recipe = slot.SetRecipe
    slot.SetRecipe = function(widget, recipe, ...)
        if WANDERER_BUY_RECIPES[recipe] == nil then return set_recipe(widget, recipe, ...) end
    end
end)

-- Keep the two shop tabs out of the normal crafting menu. They become visible
-- only while an opened shop has synchronized its unlocked recipes to the
-- player. This also falls back to Everything if closing a shop invalidates the
-- currently selected shop tab.
AddClassPostConstruct("widgets/redux/craftingmenu_widget", function(self)
    local old_update_filter_buttons = self.UpdateFilterButtons
    self.UpdateFilterButtons = function(menu, ...)
        local rebuild_details_list = old_update_filter_buttons(menu, ...)
        for name, button in pairs(menu.filter_buttons or {}) do
            if type(name) == "string" and name:match("^SVD_WANDERER_") then
                local visible = false
                local open_type = menu.owner ~= nil and menu.owner._svd_open_wanderer_type or nil
                for _, type_def in ipairs(WANDERER_CATALOG.types) do
                    if name == "SVD_WANDERER_" .. string.upper(type_def.key) then
                        visible = open_type == type_def.id
                        break
                    end
                end
                if not visible and menu.current_filter_name == name then
                    menu:SelectFilter("EVERYTHING", true)
                end
                if visible then button:Show() else button:Hide() end
            end
        end
        return rebuild_details_list
    end
end)

local FIXED_GOLD_RATE = 3
local function get_merchant_stall(merchant)
    local stall = merchant ~= nil and merchant._svd_merchant_stall or nil
    return stall ~= nil and stall:IsValid() and stall:HasTag("svd_territory_stone") and stall or nil
end
local function exchange_gold(act, amount, approved)
    local player, merchant = act.doer, act.target
    local economy = GLOBAL.TheWorld.components.svd_economy
    if player == nil or merchant == nil or not merchant:HasTag("svd_merchant") or get_merchant_stall(merchant) == nil or economy == nil then return false end
    if economy.bridge and not approved then
        return economy.bridge:pay(player,amount*FIXED_GOLD_RATE,function(paid)
            if not paid or not player:IsValid() or player:HasTag("playerghost") or not merchant:IsValid()
                or not player:IsNear(merchant,6) then return false end
            return exchange_gold(act,amount,true)
        end)
    end
    if not approved and economy:GetCoins(player) < amount * FIXED_GOLD_RATE then
        if player.components.talker ~= nil then player.components.talker:Say(string.format(T("%s不足", "Not enough coins."), economy:GetCoinLabel())) end
        return false
    end
    local gold = GLOBAL.SpawnPrefab("goldnugget")
    if gold == nil then return false end
    if not approved and not economy:SpendCoins(amount * FIXED_GOLD_RATE, player) then gold:Remove(); return false end
    if gold.components.stackable ~= nil and amount > 1 then gold.components.stackable:SetStackSize(amount) end
    local given = player.components.inventory ~= nil and player.components.inventory:GiveItem(gold) or false
    if not given then
        local x, y, z = player.Transform:GetWorldPosition()
        gold.Transform:SetPosition(x, y, z)
    end
    economy:RecordQuestEvent(player, "exchange_gold", merchant)
    economy:RecordQuestEvent(player, "buy_merchant", merchant)
    economy:RecordQuestEvent(player, "merchant_trade", merchant)
    economy.inst:PushEvent("svd_economy_dirty")
    if player.components.talker ~= nil then
        player.components.talker:Say(string.format(T("花费 %d %s，获得 %d 金块"), amount * FIXED_GOLD_RATE, economy:GetCoinLabel(), amount))
    end
    return true
end
local function gold_action(name, label, amount)
    local action = AddAction(name, label, function(act)
        if act._svd_redeemed then return false end
        act._svd_redeemed = true
        return exchange_gold(act, amount)
    end)
    action.rmb = true
    action.priority = 4
    AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(action, "doshortaction"))
    AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(action, "doshortaction"))
    return action
end
local BUY_GOLD = gold_action("SVD_BUY_GOLD", T("兑换1个金块"), 1)
local BUY_GOLD_BATCH = gold_action("SVD_BUY_GOLD_BATCH", T("兑换10个金块"), 10)
add_inspectable_scene_action(function(inst, doer, actions, right)
    if right and inst:HasTag("svd_merchant") then
        local requested = GLOBAL.CLIENT_REQUESTED_ACTION
        local controller = doer ~= nil and doer.components.playercontroller or nil
        local batch = (requested == nil and doer ~= nil and doer == GLOBAL.ThePlayer and trade_ctrl_down())
            or (requested == BUY_GOLD_BATCH and controller ~= nil and controller:IsControlPressed(CONTROL_FORCE_STACK))
        actions[#actions + 1] = batch and BUY_GOLD_BATCH or BUY_GOLD
    end
end)

local function add_quest_reroll_action(name, label, kind)
    local action = AddAction(name, label, function(act)
        local board = act.target
        local economy = GLOBAL.TheWorld.components.svd_economy
        if board == nil or not board:HasTag("svd_quest_board") or economy == nil then return false end
        local ok,free = economy:RerollQuest(kind, act.doer)
        if economy.bridge and ok then return true end
        if free=="offline" then require("svd_notice").Send(act.doer,"offline") return false end
        local key = ok and (free and "free" or "paid") or (free == "coins" and "need50" or "unavailable")
        require("svd_notice").Send(act.doer, key)
        return ok
    end)
    action.rmb = true
    AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(action, "doshortaction"))
    AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(action, "doshortaction"))
    return action
end

local REROLL_DAILY = add_quest_reroll_action("SVD_REROLL_DAILY", T("刷新日常（每日首免，之后50金）","Reroll daily (first free, then 50)"), "daily")

REROLL_DAILY.silent_generic_fail = true
local quest_json = GLOBAL.require("json")
local function send_quest_panel(player, id, opening, claim_iridium)
    local board = type(id) == "number" and GLOBAL.Ents[id] or nil
    if player == nil or not player:IsValid() or player:HasTag("playerghost")
        or board == nil or not board:IsValid() or board.SvdGetQuestPanel == nil
        or not player:IsNear(board, 6) then return false end
    if claim_iridium and board:HasTag("svd_quest_board") then
        GLOBAL.TheWorld.components.svd_economy:ClaimIridium(player)
    end
    local data = board:SvdGetQuestPanel(player)
    if player == GLOBAL.ThePlayer and GLOBAL.TheFrontEnd ~= nil then
        GLOBAL.require("screens/svd_quest_screen").Show(data, opening)
    elseif player.userid ~= nil then
        SendModRPCToClient(CLIENT_MOD_RPC.svdquest.panel, player.userid, quest_json.encode(data), opening)
    end
    return true
end
AddClientModRPCHandler("svdquest", "panel", function(payload, opening)
    GLOBAL.require("screens/svd_quest_screen").Show(quest_json.decode(payload), opening)
end)
AddModRPCHandler("svdquest", "iridium", function(player,id) send_quest_panel(player,id,false,true) end)
AddModRPCHandler("svdquest", "read", function(player, id) send_quest_panel(player, id, false) end)
local open_quest_panel = AddAction("SVD_OPEN_QUEST_PANEL", T("查看任务"), function(act)
    return act.target ~= nil and send_quest_panel(act.doer, act.target.GUID, true)
end)
open_quest_panel.priority = 3
AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(open_quest_panel, "doshortaction"))
AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(open_quest_panel, "doshortaction"))
add_inspectable_scene_action(function(inst, doer, actions, right)
    if not right and inst:HasTag("svd_quest_board") then actions[#actions + 1] = open_quest_panel end
end)

local QUEST_HOUNDS = { hound = true, firehound = true, icehound = true, mutatedhound = true }
local QUEST_BUILDINGS = {
    svd_territory_stone = true, svd_shipping_bin = true, researchlab = true,
    svd_wanderer_stall = true, researchlab2 = true, treasurechest = true, meatrack = true, cookpot = true,
    svdpower_steam = true, svdpower_pole = true,
}
local function wait_for_raid_end(actor, economy)
    if actor._svd_raid_check ~= nil then return end
    actor._svd_raid_check = actor:DoPeriodicTask(1, function(player)
        local hounded = GLOBAL.TheWorld.components.hounded
        if hounded ~= nil and hounded:GetAttacking() then return end
        local x, y, z = player.Transform:GetWorldPosition()
        local hounds = GLOBAL.TheSim:FindEntities(x, y, z, 30, { "svd_raid_hound" }, { "INLIMBO" })
        for _, hound in ipairs(hounds) do
            if hound.components.health ~= nil and not hound.components.health:IsDead() then return end
        end
        player._svd_raid_check:Cancel()
        player._svd_raid_check = nil
        if not player:HasTag("playerghost") then economy:RecordQuestEvent(player, "hound_wave") end
    end)
end
AddPlayerPostInit(function(player)
    if not GLOBAL.TheWorld.ismastersim then return end
    player:DoTaskInTime(0, function(inst)
        local economy = GLOBAL.TheWorld.components.svd_economy
        if economy ~= nil then economy:DeliverQuestItems(inst) end
        inst:DoTaskInTime(5,function(p)
            local s=economy and economy:GetQuestState(p)
            if s and s.quest_index==1 and not s.guide_hint and p.components.talker then
                s.guide_hint=true
                require("svd_notice").Send(p, "hint")
            end
        end)
    end)
    local save, load = player.OnSave, player.OnLoad
    player.OnSave = function(inst, data, ...)
        data.svd_built_first_merchant = inst._svd_built_first_merchant
        if save ~= nil then return save(inst, data, ...) end
    end
    player.OnLoad = function(inst, data, ...)
        if data ~= nil then inst._svd_built_first_merchant = data.svd_built_first_merchant == true end
        if load ~= nil then return load(inst, data, ...) end
    end
    player:ListenForEvent("buildstructure", function(actor, data)
        local target = data ~= nil and data.item or nil
        local economy = GLOBAL.TheWorld.components.svd_economy
        if economy ~= nil and target ~= nil and QUEST_BUILDINGS[target.prefab] then
            economy:RecordQuestEvent(actor, "build:" .. target.prefab, target)
        end
    end)
    player:ListenForEvent("killed", function(actor, data)
        local victim = data ~= nil and data.victim or nil
        local economy = GLOBAL.TheWorld.components.svd_economy
        if economy == nil or victim == nil then return end
        if victim.components.health ~= nil and not victim:HasTag("structure") then
            economy:RecordDisruptiveAction(actor)
            if not victim:HasTag("player") then economy:RecordQuestEvent(actor, "kill_creature", victim) end
        end
        if victim:HasTag("spider") and not victim:HasTag("player") then
            economy:RecordQuestEvent(actor, "kill_spider", victim)
        elseif QUEST_HOUNDS[victim.prefab] then
            economy:RecordQuestEvent(actor, "kill_hound", victim)
            if victim:HasTag("svd_raid_hound") then wait_for_raid_end(actor, economy) end
        else
            economy:RecordQuestEvent(actor, "kill:" .. (victim:HasTag("werepig") and "werepig" or victim.prefab), victim)
        end
    end)
end)
for _, prefab in ipairs({ "hound", "firehound", "icehound", "mutatedhound" }) do
    AddPrefabPostInit(prefab, function(hound)
        if not GLOBAL.TheWorld.ismastersim then return end
        local hounded = GLOBAL.TheWorld.components.hounded
        if hounded ~= nil and hounded:GetAttacking() then hound:AddTag("svd_raid_hound") end
        local save, load = hound.OnSave, hound.OnLoad
        hound.OnSave = function(inst, data)
            data.svd_raid_hound = inst:HasTag("svd_raid_hound")
            if save ~= nil then return save(inst, data) end
        end
        hound.OnLoad = function(inst, data)
            if data ~= nil and data.svd_raid_hound then inst:AddTag("svd_raid_hound") end
            if load ~= nil then return load(inst, data) end
        end
    end)
end
-- A second SCENE/trader registration in this mod would replace this callback.
AddComponentAction("SCENE", "trader", function(inst, doer, actions, right)
    if right then
        if inst:HasTag("svd_quest_board") then actions[#actions + 1] = REROLL_DAILY end
        return
    end
    if inst.prefab ~= "svd_wanderer_npc" and not inst:HasTag("svd_wanderer") then return end
    local inventory = doer ~= nil and doer.replica ~= nil and doer.replica.inventory or nil
    local held = inventory ~= nil and inventory:GetActiveItem() or nil
    if held ~= nil and held.prefab == "svd_wanderer_unlock_stone" then return end
    for index = #actions, 1, -1 do
        if actions[index] == ACTIONS.LOOKAT then table.remove(actions, index) end
    end
    actions[#actions + 1] = OPEN_WANDERER_SHOP
end)

STRINGS.ACTIONS.SVD_HARVEST_MEATRACK = T("收取肉干")
local HARVEST_MEATRACK = AddAction("SVD_HARVEST_MEATRACK", T("收取肉干"), function(act)
    local rack = act.target
    local doer = act.doer
    local container = rack ~= nil and rack.components.container or nil
    if rack == nil or not rack:HasTag("svd_meatrack") or container == nil or doer == nil or doer.components.inventory == nil then return false end
    local harvested = false
    for slot = 1, container:GetNumSlots() do
        local item = container:GetItemInSlot(slot)
        if item ~= nil and item.components.dryable == nil then
            item = container:RemoveItem(item)
            if item ~= nil then
                item.prevcontainer = nil
                item.prevslot = nil
                doer.components.inventory:GiveItem(item, nil, rack:GetPosition())
                harvested = true
            end
        end
    end
    return harvested
end)
HARVEST_MEATRACK.priority = 4
AddStategraphActionHandler("wilson", GLOBAL.ActionHandler(HARVEST_MEATRACK, "doshortaction"))
AddStategraphActionHandler("wilson_client", GLOBAL.ActionHandler(HARVEST_MEATRACK, "doshortaction"))
add_container_scene_action(function(inst, doer, actions)
    if inst:HasTag("svd_meatrack") and inst._svd_harvestable ~= nil and inst._svd_harvestable:value() then
        actions[#actions + 1] = HARVEST_MEATRACK
    end
end)

local legacy_crops = { "carrot", "corn", "pumpkin", "eggplant", "durian", "pomegranate", "dragonfruit", "watermelon" }
for _, crop in ipairs(legacy_crops) do
    local seed = "svd_" .. crop .. "_seeds"
    STRINGS.NAMES[string.upper(seed)] = crop .. T("种子")
end
STRINGS.NAMES.SVD_ADAPTIVE_CROP_SEEDS = T("作物种子")
AddPrefabPostInit("seeds", function(inst)
    if not GLOBAL.TheWorld.ismastersim then return end
    if inst.components.plantable ~= nil then
        inst.components.plantable.product = function() return legacy_crops[GLOBAL.math.random(#legacy_crops)] end
    end
end)
AddComponentPostInit("grower", function(self)
    local CropSeeds = require("svd_crop_seeds")
    local plant_item = self.PlantItem
    self.PlantItem = function(grower, item, doer)
        -- Check again on the server: a queued planting can arrive after a
        -- player has already filled the plot. The native action returns the seed.
        local farm = grower.inst
        if not farm:HasTag("svd_farmplot") then return plant_item(grower, item, doer) end
        if not grower:IsEmpty() or not grower:IsFertile() or farm:HasTag("burnt") then return false end
        if item.prefab == CropSeeds.ADAPTIVE_PREFAB
            and GLOBAL.Prefabs[item.components.plantable.product] == nil then return false end
        local from_mod_seed = not CropSeeds.IsStockSeed(item.prefab)
        local planted = plant_item(grower, item, doer)
        if planted and from_mod_seed then
            for plant in pairs(grower.crops) do
                if plant.components.crop ~= nil then plant.components.crop._svd_from_mod_seed = true end
            end
        end
        return planted
    end
end)
local function configure_farm(inst)
    if not GLOBAL.TheWorld.ismastersim or inst.components.grower == nil or inst.components.svd_farmprofile == nil then return end
    inst.components.svd_farmprofile:ApplyGrowRate()
    inst.components.grower.max_cycles_left = 999999
    inst.components.grower.cycles_left = 999999
    local grower = inst.components.grower
    local function sync_plantable()
        inst._svd_plantable:set(grower:IsEmpty() and grower:IsFertile())
    end
    for _, method in ipairs({ "PlantItem", "RemoveCrop", "Fertilize", "OnLoad" }) do
        local original = grower[method]
        grower[method] = function(self, ...)
            local result = original(self, ...)
            sync_plantable()
            return result
        end
    end
    inst:DoTaskInTime(0, sync_plantable)
end
AddPrefabPostInit("svd_farm", configure_farm)
AddPrefabPostInit("svd_farm_basic", configure_farm)
AddComponentAction("USEITEM", "plantable", function(item, doer, target, actions)
    if target:HasTag("svd_farmplot") or target.prefab == "fast_farmplot" or target.prefab == "slow_farmplot" then
        actions[#actions + 1] = ACTIONS.PLANT
    end
end)
local function configure_classic_farm(inst, growth_time, advanced)
    -- Keep the vanilla DST farm render intact. The imported single-player
    -- build currently hides the soil when applied to DST's network prefab;
    -- retaining its native bank/build preserves the visible planting surface.
    if not GLOBAL.TheWorld.ismastersim or inst.components.grower == nil then return end
    inst:AddTag("svd_farmplot")
    if advanced then inst:AddTag("svd_farm_advanced") end
    inst:AddComponent("svd_farmprofile")
    inst.components.svd_farmprofile:SetGrowthTime(growth_time)
    inst.components.svd_farmprofile:ApplyGrowRate()
    inst.components.grower.max_cycles_left = 999999
    inst.components.grower.cycles_left = 999999
end
AddPrefabPostInit("slow_farmplot", function(inst) configure_classic_farm(inst, 240, false) end)
AddPrefabPostInit("slow_farmplot", function(inst)
    if inst.MiniMapEntity ~= nil then inst.MiniMapEntity:SetIcon("svd_farm_basic.tex") end
end)
AddPrefabPostInit("fast_farmplot", function(inst) configure_classic_farm(inst, 120, true) end)
AddPrefabPostInit("fast_farmplot", function(inst)
    if inst.MiniMapEntity ~= nil then inst.MiniMapEntity:SetIcon("svd_farm.tex") end
end)

local save_reload_mode = GetModConfigData("save_reload_mode")
if save_reload_mode == "create" then
    AddSimPostInit(function()
        GLOBAL.TheWorld:DoTaskInTime(8, function()
            local ok, err = GLOBAL.pcall(function()
                local economy = GLOBAL.TheWorld.components.svd_economy
                GLOBAL.assert(economy ~= nil, "world economy component missing")
                economy.personal_coins_enabled = false
                GLOBAL.assert(economy:AddCoins(27), "could not seed shared coins")
                economy.personal_coins_enabled = true
                GLOBAL.assert(economy:AddCoins(29, "SVD_PERSIST_OWNER"), "could not seed the personal wallet")
                economy.personal_coins_enabled = false
                GLOBAL.assert(economy:CreditTerritoryCores(1), "could not seed territory core")
                local merchant = GLOBAL.SpawnPrefab("svd_territory_stone")
                merchant.Transform:SetPosition(42, 0, 0)
                merchant:PushEvent("onbuilt")
                local mainline = require("svd_mainline")
                economy.quest_index = 2
                economy.quests[1] = mainline.Open(2, GLOBAL.TheWorld.state.season)
                GLOBAL.assert(economy:RecordQuestEvent(nil, "build:svd_territory_stone", merchant),
                    "could not seed persisted partial shared quest")
                economy.personal_coins_enabled = true
                local owner = economy:GetQuestState("SVD_PERSIST_OWNER")
                owner.quest_index = 2
                owner.quests[1] = mainline.Open(2, GLOBAL.TheWorld.state.season)
                GLOBAL.assert(economy:RecordQuestEvent("SVD_PERSIST_OWNER", "build:svd_territory_stone", merchant),
                    "could not seed persisted partial personal quest")
                economy.personal_coins_enabled = false
                economy.quests[3] = { kind = "seasonal", prefab = "corn", required = 8, progress = 3, reward = "blueprint", amount = 1, claimed = false, season = GLOBAL.TheWorld.state.season, recipe = "svd_farm" }
                local saleid, quote = economy:SubmitSale("cutgrass", 40)
                GLOBAL.assert(saleid ~= false and quote == 2, "could not queue persisted shipping sale")
                local shipping_bin = GLOBAL.SpawnPrefab("svd_shipping_bin")
                shipping_bin.Transform:SetPosition(60, 0, 0)
                shipping_bin:PushEvent("onbuilt", { builder = { userid = "SVD_PERSIST_OWNER" } })
                local stored_logs = GLOBAL.SpawnPrefab("log")
                stored_logs.components.stackable:SetStackSize(40)
                GLOBAL.assert(shipping_bin.components.container:GiveItem(stored_logs), "could not store a shipping-bin item for the save/load regression")
                GLOBAL.assert(shipping_bin.components.container:GetItemInSlot(1) == stored_logs and #economy.pending_sales == 1,
                    "shipping goods must remain in the bin without becoming an immediate sale")
                local planter = GLOBAL.CreateEntity()
                planter.entity:AddTransform(); planter.entity:AddNetwork(); planter.entity:SetPristine()
                planter:AddComponent("inventory")

                local farm = GLOBAL.SpawnPrefab("slow_farmplot")
                farm.Transform:SetPosition(24, 0, 0)
                local seed = GLOBAL.SpawnPrefab("svd_carrot_seeds")
                planter.components.inventory:GiveItem(seed)
                GLOBAL.assert(GLOBAL.ACTIONS.PLANT.fn({ doer = planter, target = farm, invobject = seed }) == true, "save reload test could not plant seed")

                local legacy_advanced = GLOBAL.SpawnPrefab("svd_farm")
                legacy_advanced.Transform:SetPosition(66, 0, 0)
                local legacy_seed = GLOBAL.SpawnPrefab("svd_corn_seeds")
                planter.components.inventory:GiveItem(legacy_seed)
                GLOBAL.assert(GLOBAL.ACTIONS.PLANT.fn({ doer = planter, target = legacy_advanced, invobject = legacy_seed }) == true,
                    "save reload test could not plant the legacy advanced farm")

                local rack = GLOBAL.SpawnPrefab("svd_meatrack")
                rack.Transform:SetPosition(30, 0, 0)
                for slot = 1, 3 do GLOBAL.assert(rack.components.container:GiveItem(GLOBAL.SpawnPrefab("meat"), slot), "save reload test could not fill rack batch") end
                for slot = 2, 3 do rack.components.container:RemoveItemBySlot(slot):Remove() end
                local waiting = GLOBAL.SpawnPrefab("smallmeat")
                GLOBAL.assert(rack.components.container:GiveItem(waiting, 2)
                    and rack.components.dryingrack.dryinginfo[waiting] ~= nil,
                    "each refill must begin drying without requiring other slots")

                local trader = GLOBAL.SpawnPrefab("svd_template_trader")
                trader.Transform:SetPosition(36, 0, 0)
                local grass = GLOBAL.SpawnPrefab("cutgrass")
                planter.components.inventory:GiveItem(grass)
                GLOBAL.assert(GLOBAL.ACTIONS.GIVE.fn({ doer = planter, target = trader, invobject = grass }) == true, "save reload test could not trade with NPC template")

                local territory_stone = GLOBAL.SpawnPrefab("svd_territory_stone")
                territory_stone.Transform:SetPosition(48, 0, 0)
                territory_stone:PushEvent("onbuilt")
                local beginner_shop = territory_stone._svd_beginner_npc.components.svd_wanderershop
                beginner_shop:ResetDailyPurchases()
                beginner_shop.purchased_today.meatballs = 1

                local wanderer_stall = GLOBAL.SpawnPrefab("svd_wanderer_stall")
                wanderer_stall.Transform:SetPosition(54, 0, 0)
                local wanderer_shop = wanderer_stall.components.svd_wanderershop
                wanderer_shop.unlock_count = 2
                wanderer_shop:Sync()

                planter:Remove()
                GLOBAL.TheWorld:DoTaskInTime(.2, function()
                    local hearth = rack._svd_hearth
                    if hearth == nil or not hearth:IsValid() then
                        GLOBAL.print("SVD_PERSIST_CREATE_FAIL advanced rack hearth missing")
                        return
                    end
                    hearth.components.fueled:SetPercent(.8)
                    if not hearth.components.burnable:IsBurning() then
                        GLOBAL.print("SVD_PERSIST_CREATE_FAIL native hearth did not light")
                        return
                    end
                    GLOBAL.print("SVD_PERSIST_CREATE_PASS")
                    GLOBAL.c_shutdown()
                end)
            end)
            if not ok then GLOBAL.print("SVD_PERSIST_CREATE_FAIL " .. tostring(err)) end
        end)
    end)
elseif save_reload_mode == "verify" then
    AddSimPostInit(function()
        GLOBAL.TheWorld:DoTaskInTime(15, function()
            local ok, err = GLOBAL.pcall(function()
                local economy = GLOBAL.TheWorld.components.svd_economy
                GLOBAL.assert(economy ~= nil and economy.team_coins == 27, "shared team coins did not survive world reload")
                GLOBAL.assert(economy.personal_coins.SVD_PERSIST_OWNER == 29, "personal wallet did not survive world reload")
                economy.personal_coins_enabled = true
                local owner = economy:GetQuestState("SVD_PERSIST_OWNER")
                GLOBAL.assert(owner.quest_index == 2 and owner.quests[1].requirements[1].progress == 1
                    and owner.quests[1].requirements[2].progress == 0, "partial personal quest did not survive world reload")
                economy.personal_coins_enabled = false
                GLOBAL.assert(economy.territory_cores == 1, "territory core inventory did not survive world reload")
                GLOBAL.assert(economy.quests[3].reward == "blueprint" and economy.quests[3].recipe == "svd_farm" and economy.quests[3].progress == 3,
                    "personal blueprint quest recipe or progress did not survive world reload")
                local saved_merchant
                for _, entity in pairs(GLOBAL.Ents) do
                    if entity:IsValid() and entity.prefab == "svd_territory_stone" then
                        local x, _, z = entity.Transform:GetWorldPosition()
                        if GLOBAL.math.abs(x - 42) < 0.1 and GLOBAL.math.abs(z) < 0.1 then saved_merchant = entity; break end
                    end
                end
                GLOBAL.assert(saved_merchant ~= nil and saved_merchant._svd_merchant_npc ~= nil and saved_merchant._svd_merchant_npc:IsValid(),
                    "territory lamp or exchange seller did not survive world reload")
                local saved_wanderer
                for _, entity in pairs(GLOBAL.Ents) do
                    if entity:IsValid() and entity.prefab == "svd_wanderer_stall" then
                        local x, _, z = entity.Transform:GetWorldPosition()
                        if GLOBAL.math.abs(x - 54) < 0.1 and GLOBAL.math.abs(z) < 0.1 then saved_wanderer = entity; break end
                    end
                end
                GLOBAL.assert(saved_wanderer ~= nil and saved_wanderer.components.svd_wanderershop ~= nil, "wanderer stall did not survive world reload")
                GLOBAL.assert(saved_wanderer.components.svd_wanderershop.unlock_count == 2
                    and saved_wanderer.components.svd_wanderershop:GetTypeDef() ~= nil,
                    "wanderer vendor type or sequential unlock state did not survive world reload")
                local saved_stone
                for _, entity in pairs(GLOBAL.Ents) do
                    if entity:IsValid() and entity.prefab == "svd_territory_stone" then
                        local x, _, z = entity.Transform:GetWorldPosition()
                        if GLOBAL.math.abs(x - 48) < 0.1 and GLOBAL.math.abs(z) < 0.1 then saved_stone = entity; break end
                    end
                end
                GLOBAL.assert(saved_stone ~= nil, "territory stone did not survive world reload")
                GLOBAL.assert(saved_stone._svd_beginner_npc ~= nil and saved_stone._svd_beginner_npc.components.svd_wanderershop.purchased_today.meatballs == 1,
                    "beginner merchant did not restore its current-day stock with the stone")
                local marker_count = 0
                local sx, _, sz = saved_stone.Transform:GetWorldPosition()
                for _, entity in pairs(GLOBAL.Ents) do
                    if entity:IsValid() and entity.prefab == "svd_territory_marker" then
                        local x, _, z = entity.Transform:GetWorldPosition()
                        if GLOBAL.math.abs(GLOBAL.math.sqrt((x - sx) * (x - sx) + (z - sz) * (z - sz)) - TERRITORY_RADIUS) < .1 then marker_count = marker_count + 1 end
                    end
                end
                GLOBAL.assert(marker_count == 24, "territory boundary did not rebuild after world reload; markers=" .. tostring(marker_count))
                GLOBAL.assert(economy.quest_index == 2 and economy.quests[1].requirements[1].progress == 1
                    and economy.quests[1].requirements[2].progress == 0, "partial shared quest progress did not survive world reload")
                GLOBAL.assert(#economy.pending_sales == 1 and economy.pending_sales[1].coins == 2 and not economy.pending_sales[1].settled, "pending locked shipping sale did not survive world reload")
                local function find(prefab, x)
                    for _, inst in pairs(GLOBAL.Ents) do
                        if inst:IsValid() and inst.prefab == prefab then
                            local ix, _, iz = inst.Transform:GetWorldPosition()
                            if GLOBAL.math.abs(ix - x) < 0.1 and GLOBAL.math.abs(iz) < 0.1 then return inst end
                        end
                    end
                end
                local saved_bin = find("svd_shipping_bin", 60)
                GLOBAL.assert(saved_bin ~= nil and saved_bin._svd_owner_id == "SVD_PERSIST_OWNER" and saved_bin.components.container:GetItemInSlot(1) ~= nil
                    and saved_bin.components.container:GetItemInSlot(1).prefab == "log" and saved_bin.components.container:GetItemInSlot(1).components.stackable:StackSize() == 40,
                    "unsettled shipping goods did not remain in the bin across save/load")
                local before_settlement = economy.team_coins
                GLOBAL.assert(economy:SettleSales() == 6 and economy.team_coins == before_settlement + 6
                    and saved_bin.components.container:GetItemInSlot(1) == nil,
                    "saved shipping goods were not removed and paid at the next settlement")
                GLOBAL.assert(economy:SettleSales() == 0 and economy.team_coins == before_settlement + 6,
                    "saved shipping goods were paid more than once")
                economy.personal_coins_enabled = true
                GLOBAL.assert(saved_bin.components.container:GiveItem(GLOBAL.SpawnPrefab("goldnugget"), 1)
                    and economy:SettleSales() == 2 and economy:GetCoins("SVD_PERSIST_OWNER") == 31
                    and economy.team_coins == before_settlement + 6, "restored personal owner did not receive the sale")
                economy.personal_coins_enabled = false
                -- The basic-farm recipe intentionally produces the vanilla
                -- slow_farmplot prefab; persistence must search for that
                -- runtime entity rather than the retired custom prefab name.
                local farm = find("slow_farmplot", 24)
                GLOBAL.assert(farm ~= nil and farm.components.grower ~= nil, "farm prefab did not survive world reload")
                GLOBAL.assert(farm.components.svd_farmprofile:GetGrowthTime() == 240, "farm profile did not survive world reload")
                local crop = next(farm.components.grower.crops)
                GLOBAL.assert(crop ~= nil and crop.components.crop.product_prefab == "carrot", "planted crop did not survive world reload")

                local legacy_advanced = find("svd_farm", 66)
                GLOBAL.assert(legacy_advanced ~= nil and legacy_advanced:HasTag("svd_farm_advanced"),
                    "legacy advanced farm lost its farm type after world reload")
                local legacy_entity = next(legacy_advanced.components.grower.crops)
                local legacy_crop = legacy_entity ~= nil and legacy_entity.components.crop
                GLOBAL.assert(legacy_crop and legacy_crop.product_prefab == "corn" and not legacy_crop.matured,
                    "legacy advanced farm lost its growing crop after world reload")
                legacy_entity.components.witherable:ForceWither()
                GLOBAL.assert(not legacy_entity:HasTag("withered") and legacy_crop.product_prefab == "corn",
                    "reloaded farm crop lost its protection from withering")
                local harvester = GLOBAL.CreateEntity()
                harvester.entity:AddTransform(); harvester.entity:AddNetwork(); harvester.entity:SetPristine()
                harvester:AddComponent("inventory")
                local manure = GLOBAL.SpawnPrefab("poop")
                harvester.components.inventory:GiveItem(manure)
                local state = GLOBAL.TheWorld.state
                local saved_winter, saved_temp = state.iswinter, state.temperature
                state.iswinter, state.temperature = true, -10
                local before = legacy_crop.growthpercent
                local fertilized = GLOBAL.ACTIONS.FERTILIZE.fn({ doer = harvester, target = legacy_entity, invobject = manure })
                local after_fertilizer = legacy_crop.growthpercent
                legacy_crop:DoGrow(120)
                state.iswinter, state.temperature = saved_winter, saved_temp
                GLOBAL.assert(fertilized and math.abs(after_fertilizer - math.min(1, before + .25)) < .001
                    and not manure:IsValid() and legacy_crop.matured,
                    "legacy advanced crop did not fertilize and grow during winter after reload")
                GLOBAL.assert(GLOBAL.ACTIONS.HARVEST.fn({ doer = harvester, target = legacy_entity }) == true
                    and harvester.components.inventory:Has("corn", 2) and not harvester.components.inventory:Has("corn", 3)
                    and not harvester.components.inventory:Has("svd_corn_seeds", 1)
                    and not harvester.components.inventory:Has("corn_seeds", 1),
                    "restored legacy advanced farm must yield two crops and no seed")
                harvester:Remove()
                legacy_advanced:Remove()
                GLOBAL.print("SVD_PERSIST_LEGACY_FARM_PASS")

                local rack = find("svd_meatrack", 30)
                GLOBAL.assert(rack ~= nil and rack.components.dryingrack ~= nil, "meat rack did not survive world reload")
                local hearth = rack._svd_hearth
                GLOBAL.assert(hearth ~= nil and hearth.components.burnable:IsBurning()
                    and hearth.components.fueled:GetPercent() > .4, "rack did not restore its native fire and remaining fuel")
                local raw = rack.components.container:GetItemInSlot(1)
                GLOBAL.assert(raw ~= nil and raw.prefab == "meat", "raw meat did not survive world reload on rack")
                local drying = rack.components.dryingrack.dryinginfo[raw]
                GLOBAL.assert(drying ~= nil and (drying.task ~= nil or drying.drytime ~= nil), "drying progress did not resume after world reload")
                local waiting = rack.components.container:GetItemInSlot(2)
                GLOBAL.assert(waiting ~= nil and waiting.prefab == "smallmeat" and rack.components.dryingrack.dryinginfo[waiting] ~= nil,
                    "independent refill drying did not survive reload")
                local third = GLOBAL.SpawnPrefab("smallmeat")
                GLOBAL.assert(rack.components.container:GiveItem(third, 3)
                    and rack.components.dryingrack.dryinginfo[waiting] ~= nil
                    and rack.components.dryingrack.dryinginfo[third] ~= nil
                    and rack.components.dryingrack.dryinginfo[raw] == drying,
                    "refilling after load must preserve the other two drying timers")
                GLOBAL.print("SVD_PERSIST_RACK_REFILL_PASS")
                hearth.components.fueled:SetPercent(0)
                GLOBAL.assert(not hearth.components.burnable:IsBurning()
                    and (drying.task ~= nil or drying.drytime ~= nil),
                    "extinguishing the hearth cancelled the rack's drying progress")

                local trader = find("svd_template_trader", 36)
                GLOBAL.assert(trader ~= nil and trader.components.svd_tradeledger.accepted_trades == 1, "NPC ledger did not survive world reload")
                GLOBAL.assert(trader._svd_tradecount:value() == 1, "NPC netvar was not restored from saved state")
                farm.components.grower:Reset(); farm:Remove()
                rack.components.container:DropEverything(); rack:Remove()
                GLOBAL.assert(not hearth:IsValid(), "removed advanced rack left an orphaned hearth")
                trader:Remove()
                GLOBAL.print("SVD_PERSIST_VERIFY_PASS")
                GLOBAL.c_shutdown()
            end)
            if not ok then GLOBAL.print("SVD_PERSIST_VERIFY_FAIL " .. tostring(err)) end
        end)
    end)
end

AddComponentPostInit("witherable", function(self)
    local can_wither = self.CanWither
    self.CanWither = function(witherable)
        -- Heat is handled separately from the classic crop's darkness check.
        local crop = witherable.inst.components.crop
        local farm = crop ~= nil and crop.grower or nil
        if farm ~= nil and farm:IsValid() and farm:HasTag("svd_farmplot") then return false end
        return can_wither(witherable)
    end
end)

AddComponentPostInit("crop", function(self)
    local CropSeeds = require("svd_crop_seeds")
    local do_grow = self.DoGrow
    local do_fertilize = self.Fertilize
    local harvest = self.Harvest
    local get_growth_multiplier = self.GetWorldGrowthRateMultiplier
    local save, load = self.OnSave, self.OnLoad
    self.OnSave = function(crop, ...)
        local data, refs = save(crop, ...)
        if crop._svd_from_mod_seed then
            data = data or {}
            data.svd_from_mod_seed = true
        end
        return data, refs
    end
    self.OnLoad = function(crop, data, ...)
        crop._svd_from_mod_seed = data ~= nil and data.svd_from_mod_seed == true
        return load(crop, data, ...)
    end
    self.Harvest = function(crop, harvester, ...)
        local farm = crop.grower
        local product_prefab = crop.product_prefab
        if not crop.matured or product_prefab == nil or farm == nil or not farm:IsValid() or not farm:HasTag("svd_farmplot") then
            return harvest(crop, harvester, ...)
        end

        local advanced = farm:HasTag("svd_farm_advanced")
        local position = crop.inst:GetPosition()
        local harvested, product = harvest(crop, harvester, ...)
        if harvested and product ~= nil then
            local skill=harvester and harvester.components.svd_farming
            if skill then skill:Harvest("plot") end
            local function give_bonus(prefab, seed_crop)
                local bonus = GLOBAL.SpawnPrefab(prefab)
                if bonus == nil then return end
                if seed_crop ~= nil then bonus:SetSvdSeedCrop(seed_crop) end
                local inventory = harvester ~= nil and harvester.components.inventory or nil
                if inventory ~= nil then
                    inventory:GiveItem(bonus, nil, position)
                else
                    bonus.Transform:SetPosition(position:Get())
                end
            end
            if advanced then give_bonus(product.prefab) end
            if crop._svd_from_mod_seed or not CropSeeds.IsStockCrop(product_prefab) then
                give_bonus(CropSeeds.ADAPTIVE_PREFAB, product_prefab)
            elseif not advanced then
                local specific_seed = product_prefab .. "_seeds"
                give_bonus(GLOBAL.Prefabs[specific_seed] ~= nil and specific_seed or "seeds")
            end
        end
        return harvested, product
    end
    self.GetWorldGrowthRateMultiplier = function(crop)
        local farm = crop.grower
        if farm ~= nil and farm:IsValid() and farm:HasTag("svd_farmplot") then
            -- Grower already provides the permanent rate. Keep the cold gate,
            -- except for advanced winter plots, and drop rain/spring bonuses.
            if farm:HasTag("svd_farm_advanced") and GLOBAL.TheWorld.state.iswinter then return 1 end
            return GLOBAL.math.min(1, get_growth_multiplier(crop))
        end
        return get_growth_multiplier(crop)
    end
    self.DoGrow = function(crop, dt, nowither)
        local farm = crop.grower
        return do_grow(crop, dt, nowither or (farm ~= nil and farm:HasTag("svd_farmplot")))
    end
    self.Fertilize = function(crop, item, doer)
        local farm = crop.grower
        if farm == nil or not farm:IsValid() or not farm:HasTag("svd_farmplot") then
            return do_fertilize(crop, item, doer)
        end
        local prefab = item ~= nil and item.prefab or ""
        local profile = farm.components.svd_farmprofile
        local required = profile ~= nil and profile:GetFertilizerUses(prefab) or nil
        local fertilizer = item ~= nil and item.components.fertilizer or nil
        if required == nil or fertilizer == nil or fertilizer.fertilizervalue == nil or fertilizer.fertilizervalue <= 0 then return false end
        -- One FERTILIZE action consumes one item through the vanilla OnApplied path.
        -- Four manure/guano applications or eight spoiled-food applications mature a fresh crop.
        local oldrate = crop.rate
        crop.rate = (1 / required) / fertilizer.fertilizervalue
        if farm:HasTag("svd_farm_advanced") and GLOBAL.TheWorld.state.iswinter and GLOBAL.TheWorld.state.temperature <= 0 then
            if crop.inst.components.burnable ~= nil then crop.inst.components.burnable:StopSmoldering() end
            if doer ~= nil and doer.SoundEmitter ~= nil and fertilizer.fertilize_sound ~= nil then
                doer.SoundEmitter:PlaySound(fertilizer.fertilize_sound)
            end
            crop.growthpercent = GLOBAL.math.clamp(crop.growthpercent + fertilizer.fertilizervalue * crop.rate, 0, 1)
            if crop.growthpercent < 1 then
                crop.inst.AnimState:SetPercent("grow", crop.growthpercent)
            else
                crop.inst.AnimState:PlayAnimation("grow_pst")
                crop:Mature()
                if crop.task ~= nil then crop.task:Cancel(); crop.task = nil end
            end
            crop.rate = oldrate
            return true
        end
        local applied = do_fertilize(crop, item, doer)
        crop.rate = oldrate
        return applied
    end
end)

if GetModConfigData("run_startup_tests") == true then
    AddSimPostInit(function()
        local territory_test_stone
        local ok, err = GLOBAL.pcall(function()
            GLOBAL.assert(GLOBAL.AllRecipes.svd_farm ~= nil and GLOBAL.AllRecipes.svd_farm.product == "fast_farmplot", "advanced farm recipe must retain the original fast-farm behavior")
            GLOBAL.assert(GLOBAL.AllRecipes.svd_farm_basic ~= nil and GLOBAL.AllRecipes.svd_farm_basic.product == "slow_farmplot", "basic farm recipe must retain the original slow-farm behavior")
            GLOBAL.assert(GLOBAL.AllRecipes.svd_meatrack == nil and GLOBAL.AllRecipes.svd_meatrack_build.product == "svd_meatrack",
                "the legacy free recipe must not unlock the same rack")
            GLOBAL.assert(PRICE_CATALOG.FormatUnitPrice(PRICE_CATALOG.prices.cutgrass) == "0.05"
                and PRICE_CATALOG.FormatUnitPrice(PRICE_CATALOG.prices.killerbee) == "0.125"
                and PRICE_CATALOG.FormatUnitPrice({ coins = 15, quantity = 8 }) == "1.875"
                and PRICE_CATALOG.FormatUnitPrice(PRICE_CATALOG.prices.goldnugget) == "2",
                "inventory price precision changed")
            for _, prefab in ipairs({ "svd_farm", "svd_farm_basic", "slow_farmplot", "fast_farmplot", "svd_farm_basic_sketch", "svd_farm_advanced_sketch", "svd_wanderer_stall_sketch", "svd_meatrack", "svd_meatrack_sketch", "svd_carrot_seeds", "svd_watermelon_seeds", "svd_wanderer_stall_permit", "svd_wanderer_unlock_stone", "svd_template_trader", "svd_merchant_npc", "svd_wanderer_stall", "svd_wanderer_npc", "svd_shipping_bin", "svd_quest_board", "svd_territory_marker", "svd_territory_core", "svd_territory_stone" }) do
                local inst = GLOBAL.SpawnPrefab(prefab)
                GLOBAL.assert(inst ~= nil and inst:IsValid(), "failed to spawn " .. prefab)
                if prefab == "svd_farm" or prefab == "svd_farm_basic" then
                    GLOBAL.assert(inst.components.grower ~= nil, prefab .. " missing grower")
                    GLOBAL.assert(inst.components.grower.growrate > 0, prefab .. " invalid growrate")
                    local profile = inst.components.svd_farmprofile
                    GLOBAL.assert(profile ~= nil, prefab .. " missing custom farm profile component")
                    local profiledata = profile:OnSave()
                    GLOBAL.assert(profiledata.version == 1 and profiledata.growth_time == profile:GetGrowthTime(), prefab .. " custom component save data invalid")
                    GLOBAL.assert(profile:GetFertilizerUses("poop") == 4 and profile:GetFertilizerUses("guano") == 4 and profile:GetFertilizerUses("spoiled_food") == 8, prefab .. " fertilizer profile incorrect")
                    local expectedtime = profile:GetGrowthTime()
                    profile:OnLoad({ version = 1, growth_time = expectedtime })
                    GLOBAL.assert(profile:GetGrowthTime() == expectedtime, prefab .. " custom component load failed")
                elseif prefab == "slow_farmplot" or prefab == "fast_farmplot" then
                    local expectedtime = prefab == "slow_farmplot" and 240 or 120
                    GLOBAL.assert(inst:HasTag("svd_farmplot") and inst.components.svd_farmprofile ~= nil, prefab .. " classic art farm is missing its crop profile")
                    GLOBAL.assert(inst.components.svd_farmprofile:GetGrowthTime() == expectedtime, prefab .. " classic art farm has the wrong growth time")
                elseif prefab == "svd_meatrack" then
                    GLOBAL.assert(inst.components.container ~= nil, "meat rack missing interactive container")
                    GLOBAL.assert(inst.components.dryingrack ~= nil, "meat rack missing interactive drying component")
                    GLOBAL.assert(inst.components.preserver ~= nil, "meat rack missing on-rack preservation")
                    GLOBAL.assert(inst.components.container.widget ~= nil and inst.components.container.numslots == 3, "custom meat rack widget layout is not active")
                elseif prefab == "svd_farm_basic_sketch" then
                    GLOBAL.assert(inst.components.teacher ~= nil and inst.components.teacher.recipe == "svd_farm_basic", "basic farm sketch does not teach its recipe")
                elseif prefab == "svd_farm_advanced_sketch" then
                    GLOBAL.assert(inst.components.teacher ~= nil and inst.components.teacher.recipe == "svd_farm", "advanced farm sketch does not teach its recipe")
                elseif prefab == "svd_meatrack_sketch" then
                    GLOBAL.assert(inst.components.teacher ~= nil and inst.components.teacher.recipe == "svd_meatrack_build", "advanced rack sketch does not teach its recipe")
                elseif prefab == "svd_wanderer_stall_sketch" then
                    GLOBAL.assert(inst.components.teacher ~= nil and inst.components.teacher.recipe == "svd_wanderer_stall", "wanderer stall sketch does not teach its recipe")
                elseif prefab:find("_seeds$") then
                    GLOBAL.assert(inst.components.plantable ~= nil, prefab .. " missing plantable")
                elseif prefab == "svd_template_trader" then
                    GLOBAL.assert(inst.components.trader ~= nil and inst.components.svd_tradeledger ~= nil, "NPC trader template missing gameplay components")
                elseif prefab == "svd_wanderer_stall" then
                    GLOBAL.assert(inst.components.svd_wanderershop ~= nil and inst.components.workable ~= nil, "wanderer stall is missing shop stock or demolition behavior")
                elseif prefab == "svd_wanderer_npc" then
                    GLOBAL.assert(inst:HasTag("svd_wanderer") and inst.components.trader ~= nil, "wanderer NPC is missing its coin-shop interaction target")
                elseif prefab == "svd_wanderer_stall_permit" or prefab == "svd_wanderer_unlock_stone" then
                    GLOBAL.assert(inst.components.inventoryitem ~= nil and inst.components.stackable ~= nil, prefab .. " must be a stackable inventory item")
                elseif prefab == "svd_shipping_bin" then
                    GLOBAL.assert(inst.components.container ~= nil and inst.components.container.widget ~= nil and inst.components.container.numslots == 9, "shipping bin must expose a nine-slot player container")
                    local registered = GLOBAL.SpawnPrefab("cutgrass")
                    local unregistered = GLOBAL.SpawnPrefab("rocks")
                    registered.components.stackable:SetStackSize(40)
                    local economy = GLOBAL.TheWorld.components.svd_economy
                    local beforecoins, beforepending = economy.team_coins, #economy.pending_sales
                    GLOBAL.assert(inst.components.container:GiveItem(registered), "shipping bin failed to receive a registered stack")
                    GLOBAL.assert(inst.components.container:GetItemInSlot(1) == registered and #economy.pending_sales == beforepending and economy.team_coins == beforecoins,
                        "registered goods must remain visible and unpaid in the shipping bin until dawn")
                    GLOBAL.assert(inst.components.container:GiveItem(unregistered), "shipping bin must allow unregistered items to remain untouched")
                    GLOBAL.assert(inst.components.container:GetItemInSlot(2) == unregistered and unregistered.prefab == "rocks", "unregistered item did not stay in the shipping bin")
                    local settled = economy:SettleSales()
                    GLOBAL.assert(settled == 2 and inst.components.container:GetItemInSlot(1) == nil and economy.team_coins == beforecoins + 2,
                        "registered goods must be removed and paid once during dawn settlement")
                    GLOBAL.assert(inst.components.container:GetItemInSlot(2) == unregistered and #economy.pending_sales == 0,
                        "dawn settlement must preserve unregistered goods and clear paid quotes")
                    inst.components.container:DropEverything()
                    economy.team_coins = beforecoins
                elseif prefab == "svd_merchant_npc" then
                    local lamp = GLOBAL.SpawnPrefab("svd_territory_stone")
                    lamp:PushEvent("onbuilt")
                    local merchant_npc = lamp._svd_merchant_npc
                    GLOBAL.assert(merchant_npc ~= nil and merchant_npc.components.trader ~= nil
                        and merchant_npc:HasTag("svd_merchant"), "merchant stall did not create its exchange NPC")
                    local economy = GLOBAL.TheWorld.components.svd_economy
                    local oldcoins = economy.team_coins
                    economy.team_coins = 0
                    local trader = GLOBAL.CreateEntity()
                    trader.entity:AddTransform(); trader.entity:AddNetwork(); trader.entity:SetPristine()
                    trader:AddComponent("inventory")
                    local goldstack = GLOBAL.SpawnPrefab("goldnugget")
                    goldstack.components.stackable:SetStackSize(4)
                    trader.components.inventory:GiveItem(goldstack)
                    GLOBAL.assert(GLOBAL.ACTIONS.GIVE.fn({ doer = trader, target = merchant_npc, invobject = goldstack }) == true, "merchant did not accept gold nuggets")
                    GLOBAL.assert(economy.team_coins == 8, "merchant did not credit the fixed gold exchange rate")
                    GLOBAL.assert(GLOBAL.ACTIONS.SVD_BUY_GOLD.fn({ doer = trader, target = merchant_npc }) == true, "merchant could not exchange shared coins for gold nuggets")
                    GLOBAL.assert(economy.team_coins == 5 and trader.components.inventory:FindItem(function(item) return item.prefab == "goldnugget" end) ~= nil, "reverse exchange did not charge coins and return gold")
                    GLOBAL.assert(not GLOBAL.ACTIONS.SVD_BUY_GOLD_BATCH.fn({ doer = trader, target = merchant_npc })
                        and economy.team_coins == 5, "unaffordable batch exchange changed the balance")
                    economy:AddCoins(100)
                    GLOBAL.assert(GLOBAL.ACTIONS.SVD_BUY_GOLD_BATCH.fn({ doer = trader, target = merchant_npc }), "merchant batch exchange failed")
                    local purchasedcount = 0
                    for _, item in pairs(trader.components.inventory.itemslots) do
                        if item ~= nil and item.prefab == "goldnugget" then purchasedcount = purchasedcount + (item.components.stackable ~= nil and item.components.stackable:StackSize() or 1) end
                    end
                    GLOBAL.assert(purchasedcount == 11 and economy.team_coins == 75, "merchant exchange cap mismatch")
                    local wasday = GLOBAL.TheWorld.state.isday
                    local night_balance = economy.team_coins
                    GLOBAL.TheWorld.state.isday = false
                    local night_exchange = GLOBAL.ACTIONS.SVD_BUY_GOLD.fn({ doer = trader, target = merchant_npc })
                    GLOBAL.TheWorld.state.isday = wasday
                    GLOBAL.assert(night_exchange and economy.team_coins == night_balance - 3,
                        "exchange seller must serve at night at the same rate")
                    economy.team_coins = oldcoins
                    local othermerchant = GLOBAL.SpawnPrefab("svd_territory_stone")
                    othermerchant.Transform:SetPosition(130, 0, 130)
                    othermerchant:PushEvent("onbuilt")
                    local old_npc = othermerchant._svd_merchant_npc
                    old_npc:Remove()
                    GLOBAL.TheWorld:DoTaskInTime(.2, function()
                        local respawn_ok, respawn_err = GLOBAL.pcall(function()
                            GLOBAL.assert(othermerchant:IsValid() and othermerchant._svd_merchant_npc ~= nil
                                and othermerchant._svd_merchant_npc:IsValid() and othermerchant._svd_merchant_npc ~= old_npc,
                                "removed merchant NPC was not replaced by its owning stall")
                            local linked = 0
                            for _, entity in pairs(GLOBAL.Ents) do
                                if entity:IsValid() and entity.prefab == "svd_merchant_npc" and entity._svd_merchant_stall == othermerchant then linked = linked + 1 end
                            end
                            GLOBAL.assert(linked == 1, "stall respawn created duplicate merchants: " .. tostring(linked))
                        end)
                        othermerchant:Remove()
                        if not respawn_ok then GLOBAL.print("SVD_TEST_FAIL merchant respawn: " .. tostring(respawn_err)) end
                    end)
                    local owned_npc = lamp._svd_merchant_npc
                    lamp.components.workable:Destroy(trader)
                    GLOBAL.assert(owned_npc ~= nil and not owned_npc:IsValid(), "merchant NPC remained after its stall was destroyed")
                    trader:Remove()
                elseif prefab == "svd_quest_board" then
                    GLOBAL.assert(inst.components.trader ~= nil and inst.components.inspectable.descriptionfn ~= nil, "quest board must expose shared tasks and accepting interaction")
                    local economy = GLOBAL.TheWorld.components.svd_economy
                    GLOBAL.assert(economy ~= nil and economy.quests[1].kind == "main" and economy.quests[1].requirements[1].required == 1, "first shared mainline task is not available")
                    local beforecores = economy.territory_cores
                    local beforecoins = economy.team_coins
                    local olddaily, oldseasonal = economy.quests[2], economy.quests[3]
                    local questgiver = GLOBAL.CreateEntity()
                    questgiver.entity:AddTransform(); questgiver.entity:AddNetwork(); questgiver.entity:SetPristine()
                    questgiver:AddComponent("inventory")
                    local function submit_from_cursor(item_prefab, count)
                        local stack = GLOBAL.SpawnPrefab(item_prefab)
                        stack.components.stackable:SetStackSize(count)
                        questgiver.components.inventory:GiveItem(stack)
                        local actions = {}
                        stack:CollectActions("USEITEM", questgiver, inst, actions, false)
                        GLOBAL.assert(GLOBAL.table.contains(actions, GLOBAL.ACTIONS.GIVE),
                            "held quest item does not offer GIVE on a left click: " .. item_prefab)
                        return GLOBAL.ACTIONS.GIVE.fn({ doer = questgiver, target = inst, invobject = stack }), stack
                    end
                    local _, unrelated = submit_from_cursor("rocks", 1)
                    GLOBAL.assert(unrelated:IsValid() and unrelated.components.inventoryitem.owner == questgiver,
                        "quest board consumed an unrelated held item")
                    GLOBAL.assert(submit_from_cursor("cutgrass", 6) == true, "normal GIVE action failed for shared quest board")
                    GLOBAL.assert(economy.quest_index == 2 and economy.quests[1].id == "main_2", "first shared quest did not complete and advance")
                    local returned = questgiver.components.inventory:FindItem(function(item) return item.prefab == "cutgrass" end)
                    GLOBAL.assert(returned ~= nil and returned.components.stackable:StackSize() == 5, "quest board did not return items above the remaining requirement")
                    GLOBAL.assert(economy.team_coins == beforecoins + 10 and questgiver.components.inventory:FindItem(function(item) return item.prefab == "svd_territory_core" end) ~= nil, "first mainline reward must grant a territory core and ten coins")
                    local coins_before_blueprint = economy.team_coins
                    economy.quests[2] = { kind = "daily", prefab = "cutgrass", required = 999, progress = 0, reward = "coins", amount = 1 }
                    economy.quests[3] = { kind = "seasonal", prefab = "carrot", required = 8, progress = 0, reward = "blueprint", amount = 1, claimed = false, season = GLOBAL.TheWorld.state.season, recipe = "svd_farm" }
                    GLOBAL.assert(submit_from_cursor("carrot", 8) == true, "seasonal blueprint quest did not complete")
                    local blueprint = questgiver.components.inventory:FindItem(function(item) return item.prefab == "svd_farm_advanced_sketch" end)
                    GLOBAL.assert(blueprint ~= nil and blueprint.components.teacher.recipe == "svd_farm", "personal advanced farm sketch reward was not assigned to the quest submitter")
                    GLOBAL.assert(economy.team_coins == coins_before_blueprint, "personal blueprint reward incorrectly changed shared team currency")
                    questgiver:AddComponent("builder")
                    local builder = questgiver.components.builder
                    GLOBAL.assert(not builder:KnowsRecipe("svd_farm", true), "advanced farm recipe was known before its blueprint was taught")
                    GLOBAL.assert(GLOBAL.ACTIONS.TEACH.fn({ doer = questgiver, invobject = blueprint }) == true, "normal TEACH action did not learn the advanced farm recipe")
                    GLOBAL.assert(builder:KnowsRecipe("svd_farm", true), "blueprint did not unlock the recipe in the real Builder component")
                    GLOBAL.assert(not blueprint:IsValid(), "successfully taught blueprint was not consumed")
                    local duplicate_blueprint = GLOBAL.SpawnPrefab("svd_farm_advanced_sketch")
                    questgiver.components.inventory:GiveItem(duplicate_blueprint)
                    local duplicate_taught, duplicate_reason = GLOBAL.ACTIONS.TEACH.fn({ doer = questgiver, invobject = duplicate_blueprint })
                    GLOBAL.assert(duplicate_taught == false and duplicate_reason == "KNOWN" and duplicate_blueprint:IsValid(), "already learned blueprint was not preserved as a duplicate")
                    economy.quests[3] = { kind = "seasonal", prefab = "pumpkin", required = 8, progress = 0, reward = "blueprint", amount = 1, claimed = false, season = GLOBAL.TheWorld.state.season, recipe = "svd_farm_basic" }
                    GLOBAL.assert(submit_from_cursor("pumpkin", 8) == true, "basic farm blueprint quest did not complete")
                    local basic_blueprint = questgiver.components.inventory:FindItem(function(item) return item.prefab == "svd_farm_basic_sketch" end)
                    GLOBAL.assert(basic_blueprint ~= nil and basic_blueprint.components.teacher.recipe == "svd_farm_basic", "task did not award the basic farm sketch")
                    GLOBAL.assert(not builder:KnowsRecipe("svd_farm_basic", true), "basic farm recipe was known before its blueprint was taught")
                    GLOBAL.assert(GLOBAL.ACTIONS.TEACH.fn({ doer = questgiver, invobject = basic_blueprint }) == true, "normal TEACH action did not learn the basic farm recipe")
                    GLOBAL.assert(builder:KnowsRecipe("svd_farm_basic", true), "basic farm sketch did not unlock the recipe in the real Builder component")
                    GLOBAL.assert(not basic_blueprint:IsValid(), "successfully taught basic farm sketch was not consumed")
                    economy.quests[3] = { kind = "seasonal", prefab = "corn", required = 1, progress = 0, reward = "blueprint", amount = 1, claimed = false, season = GLOBAL.TheWorld.state.season, recipe = "svd_wanderer_stall" }
                    GLOBAL.assert(submit_from_cursor("corn", 1) == true, "wanderer stall blueprint quest did not complete")
                    local wanderer_sketch = questgiver.components.inventory:FindItem(function(item) return item.prefab == "svd_wanderer_stall_sketch" end)
                    GLOBAL.assert(wanderer_sketch ~= nil and wanderer_sketch.components.teacher.recipe == "svd_wanderer_stall", "task did not award the wanderer stall recipe sketch")
                    GLOBAL.assert(GLOBAL.ACTIONS.TEACH.fn({ doer = questgiver, invobject = wanderer_sketch }) == true and builder:KnowsRecipe("svd_wanderer_stall", true), "wanderer stall sketch did not unlock the craftable stall")
                    economy.quests[2], economy.quests[3] = olddaily, oldseasonal
                    GLOBAL.assert(not economy:RefreshDaily(economy.market_day), "daily refresh should be idempotent within a day")
                    local qsave = economy:OnSave()
                    GLOBAL.assert(qsave.quests[1].id == "main_2" and qsave.quest_index == 2,
                        "quest state is missing from the save payload")
                    economy:AddCoins(70)
                    local expected_after_daily_refresh = economy.team_coins
                    GLOBAL.assert(GLOBAL.ACTIONS.SVD_REROLL_DAILY.fn({ doer = questgiver, target = inst }), "daily quest reroll action failed")
                    GLOBAL.assert(not economy:RerollQuest("seasonal") and not economy:RerollQuest("main"), "invalid quest action")
                    GLOBAL.assert(economy.team_coins == expected_after_daily_refresh and economy.quests[1].id == "main_2",
                        "daily reroll changed the mainline or charged the wrong cost")
                    local territory = GLOBAL.SpawnPrefab("svd_territory_stone")
                    territory.Transform:SetPosition(60, 0, 50)
                    economy:RecordQuestEvent(questgiver, "build:svd_territory_stone", territory)
                    territory:PushEvent("onbuilt", { builder = questgiver })
                    local beginner = territory._svd_beginner_npc.components.svd_wanderershop
                    GLOBAL.assert(beginner:Purchase(questgiver, "axe", false, 1) and economy.quest_index == 2)
                    GLOBAL.assert(beginner:Purchase(questgiver, "torch", false, 1) and economy.quest_index == 3,
                        "new-player torch purchase did not advance the tutorial after the axe")
                    local shipping = GLOBAL.SpawnPrefab("svd_shipping_bin")
                    shipping.Transform:SetPosition(65, 0, 50)
                    economy:RecordQuestEvent(questgiver, "build:svd_shipping_bin", shipping)
                    local function ship_logs(amount, slot)
                        local logs = GLOBAL.SpawnPrefab("log")
                        logs.components.stackable:SetStackSize(amount)
                        GLOBAL.assert(shipping.components.container:GiveItem(logs, slot), "fixture could not add logs")
                    end
                    local day = GLOBAL.TheWorld.state.cycles
                    ship_logs(4, 1)
                    ship_logs(5, 2)
                    GLOBAL.TheWorld.state.cycles = day + 1
                    GLOBAL.assert(economy:SettleSales() == 0 and economy.quest_index == 3,
                        "nine logs must stay below the tutorial threshold")
                    ship_logs(1, 3)
                    GLOBAL.assert(economy.quest_index == 3, "ten logs must wait for settlement")
                    GLOBAL.TheWorld.state.cycles = day + 2
                    GLOBAL.assert(economy:SettleSales() > 0 and economy.quest_index == 4,
                        "next-day sale did not complete shipping tutorial")
                    GLOBAL.TheWorld.state.cycles = day
                    economy.pending_sales = {}
                    economy.next_sale_id = 1
                    shipping:Remove()
                    economy:RecordQuestEvent(questgiver, "exchange_gold", territory._svd_merchant_npc)
                    economy:RecordQuestEvent(questgiver, "build:researchlab")
                    GLOBAL.assert(not economy:RecordQuestEvent(questgiver, "buy_merchant", territory._svd_beginner_npc),
                        "a purchase made before stall construction counted for the tutorial")
                    local tutorial_stall = GLOBAL.SpawnPrefab("svd_wanderer_stall")
                    tutorial_stall.Transform:SetPosition(60, 0, 50)
                    questgiver:AddTag("player")
                    tutorial_stall:PushEvent("onbuilt", { builder = questgiver })
                    GLOBAL.assert(tutorial_stall.components.svd_wanderershop.shop_type == require("svd_wanderer_products").builder_id
                        and questgiver._svd_built_first_merchant, "the first random merchant must be the building merchant")
                    questgiver:RemoveTag("player")
                    economy:RecordQuestEvent(questgiver, "build:svd_wanderer_stall", tutorial_stall)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "buy_merchant", territory._svd_beginner_npc)
                        and economy.quest_index == 6, "buying from the beginner merchant did not complete the tutorial")
                    GLOBAL.assert(tutorial_stall.components.svd_wanderershop:AcceptUnlockStone(questgiver)
                        and economy.quest_index == 7, "shop unlock did not complete its tutorial task")
                    tutorial_stall:Remove()
                    territory:Remove()
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "build:treasurechest") and economy.quest_index == 8)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "build:researchlab2") and economy.quest_index == 9)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "auto_harvest") and economy.quest_index == 10)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "turkey_altar_sale") and economy.quest_index == 11)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "craft:svdrail_track_tool"))
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "rail_delivery") and economy.quest_index == 12)
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "pipeline_sale") and economy.quest_index == 13)
                    economy:RecordQuestEvent(questgiver, "build:meatrack")
                    economy:RecordQuestEvent(questgiver, "build:cookpot")
                    GLOBAL.assert(economy:ContributeQuest("smallmeat_dried", 1, inst, questgiver)
                        and economy:ContributeQuest("jammypreserves", 1, inst, questgiver) and economy.quest_index == 14,
                        "food and construction tutorial")
                    economy:RecordQuestEvent(questgiver, "kill_spider")
                    GLOBAL.assert(economy:ContributeQuest("monstermeat", 1, inst, questgiver) and economy.quest_index == 15, "spider tutorial")
                    economy:RecordQuestEvent(questgiver, "kill_hound")
                    GLOBAL.assert(economy.quest_index == 15 and economy.quests[1].requirements[1].progress == 1, "hound kill did not count")
                    GLOBAL.assert(economy:RecordQuestEvent(questgiver, "hound_wave") and economy.quest_index == 16, "hound tutorial")
                    GLOBAL.assert(economy:ContributeQuest("goldnugget", 100, inst, questgiver) and economy.quest_index == 17,
                        "power tutorial did not open")
                    GLOBAL.assert(economy.quests[1].rewards[1].item == "svdpower_gold_extractor_sketch",
                        "power tutorial reward")
                    for _, event in ipairs({ "build:svdpower_steam", "steam_fueled", "build:svdpower_pole", "power_lamp_covered" }) do
                        economy:RecordQuestEvent(questgiver, event, inst)
                    end
                    GLOBAL.assert(economy.quest_index == 18, "seasonal boss tutorial did not open")
                    local boss_quest = economy.quests[1]
                    economy:RecordQuestEvent(questgiver, boss_quest.requirements[1].event)
                    GLOBAL.assert(economy:ContributeQuest(boss_quest.requirements[2].prefab, 1, inst, questgiver)
                        and economy.quest_index == 19, "shipping milestone did not open")
                    GLOBAL.assert(economy.quests[1].rewards[1].item == "svd_shipping_bin_advanced_sketch",
                        "shipping milestone reward")
                    economy:RecordShippingRevenue(questgiver, 3000, inst)
                    GLOBAL.assert(economy.quest_index == 20, "finishing the tutorial must immediately post another daily")
                    local first_daily, second_daily = economy.quests[1], economy.quests[2]
                    GLOBAL.assert(first_daily.kind == "daily" and second_daily.kind == "daily"
                        and first_daily.id ~= second_daily.id, "the board must offer two distinct daily tasks")
                    local reroll_balance = economy.team_coins
                    GLOBAL.assert(economy:RerollQuest("daily", questgiver)
                        and economy.team_coins == reroll_balance - 50
                        and economy.quests[1].id ~= first_daily.id and economy.quests[2].id ~= second_daily.id
                        and economy.quests[1].id ~= economy.quests[2].id, "reroll must replace both daily tasks for a single fee")
                    economy.personal_coins_enabled = true
                    questgiver.userid = "SVD_QUEST_A"
                    GLOBAL.assert(economy:GetQuests("SVD_QUEST_A") ~= economy:GetQuests("SVD_QUEST_B"), "two players share personal tasks")
                    GLOBAL.assert(economy:ContributeQuest("cutgrass", 1, inst, questgiver), "personal quest submission")
                    GLOBAL.assert(economy:GetQuests("SVD_QUEST_A")[1].id == "main_2" and economy:GetQuests("SVD_QUEST_B")[1].id == "main_1"
                        and economy:GetCoins("SVD_QUEST_A") == 10 and economy:GetCoins("SVD_QUEST_B") == 0, "personal progress or rewards leaked")
                    economy.quest_accounts.SVD_QUEST_A, economy.quest_accounts.SVD_QUEST_B, economy.personal_coins.SVD_QUEST_A = nil, nil, nil
                    questgiver.userid = nil
                    economy.personal_coins_enabled = false

                    local saved_main_quest, saved_season_quest = economy.quests[1], economy.quests[3]
                    economy.quests[1] = { kind = "main", prefab = "svd_test_unmatched_main", required = 999, progress = 0, reward = "coins", amount = 1, claimed = false }
                    economy.quests[3] = { kind = "seasonal", prefab = "svd_test_unmatched_season", required = 999, progress = 0, reward = "coins", amount = 1, claimed = false }
                    local saved_random = GLOBAL.math.random
                    local function verify_daily_item_reward(reward_prefab, roll, choice)
                        GLOBAL.math.random = function(limit, upper)
                            if limit == nil and upper == nil then return roll end
                            if upper == nil then return choice end
                            return saved_random(limit, upper)
                        end
                        local day = math.max(economy.market_day, economy.quests[2].refresh_day or 0) + 1
                        local refreshed = economy:RefreshDaily(day)
                        GLOBAL.math.random = saved_random
                        GLOBAL.assert(refreshed and economy.quests[2].rewards[1].reward == "item" and economy.quests[2].rewards[1].item == reward_prefab,
                            "daily reward roll did not select the expected special mod item")
                        local quest = economy.quests[2]
                        local entry = quest.requirements[1]
                        GLOBAL.assert(economy:ContributeQuest(entry.prefab, entry.required, inst, questgiver), "special daily item quest did not complete")
                        local item = questgiver.components.inventory:FindItem(function(candidate) return candidate.prefab == reward_prefab end)
                        GLOBAL.assert(item ~= nil, "daily special reward was not delivered to the submitting player")
                        item:Remove()
                    end
                    verify_daily_item_reward("svd_wanderer_stall_permit", .85, 2)
                    verify_daily_item_reward("svd_wanderer_unlock_stone", .65, 6)
                    economy.quests[1], economy.quests[3] = saved_main_quest, saved_season_quest
                    GLOBAL.assert(saved_random == GLOBAL.math.random, "daily reward test did not restore the normal random generator")

                    local coreitem = questgiver.components.inventory:FindItem(function(item) return item.prefab == "svd_territory_core" end)
                    GLOBAL.assert(coreitem ~= nil, "completed first quest did not deliver a physical core reward")
                    local core_icon = coreitem.replica.inventoryitem
                    local image = core_icon:GetImage()
                    GLOBAL.assert((image == "svd_territory_core.tex" or image == GLOBAL.hash("svd_territory_core.tex")) and core_icon:GetAtlas() ~= nil,
                        "territory core inventory icon did not resolve after pickup")
                    questgiver.components.inventory:DropItem(coreitem)
                    coreitem:Remove()
                    questgiver:Remove()
                    economy.team_coins = beforecoins
                    economy.territory_cores = beforecores
                    economy.quest_index = 1
                    economy.quests[1] = require("svd_mainline").Open(1, GLOBAL.TheWorld.state.season)
                    economy.quests[2], economy.quests[3] = olddaily, oldseasonal
                elseif prefab == "svd_territory_core" then
                    GLOBAL.assert(inst.components.inventoryitem ~= nil, "territory core reward must be a real inventory item")
                elseif prefab == "svd_territory_marker" then
                    GLOBAL.assert(inst:HasTag("NOBLOCK") and inst:HasTag("NOCLICK") and inst.persists == false, "territory boundary marker must be non-blocking and ephemeral")
                elseif prefab == "svd_territory_stone" then
                    GLOBAL.assert(inst:HasTag("svd_territory_stone") and inst.components.workable ~= nil, "territory stone prefab is missing its construction/cleanup behavior")
                    territory_test_stone = inst
                    inst.Transform:SetPosition(0, 0, 0)
                    local hound = GLOBAL.SpawnPrefab("hound")
                    local target = GLOBAL.CreateEntity()
                    target.entity:AddTransform(); target.entity:AddNetwork(); target.entity:SetPristine()
                    target:AddTag("player")
                    target:AddComponent("health")
                    target:AddComponent("combat")
                    hound.Transform:SetPosition(0, 0, 0); target.Transform:SetPosition(0, 0, 0)
                    GLOBAL.assert(hound.components.combat ~= nil and not hound.components.combat:CanTarget(target), "ordinary hostile targeting was not suppressed inside territory")
                    hound.components.combat:GetAttacked(target, 0)
                    GLOBAL.assert(hound.components.combat._svd_getattacked_hook_count == 1, "territory combat hook was not called")
                    GLOBAL.assert(hound.components.combat._svd_retaliation_target == target and hound.components.combat._svd_retaliation_until > GLOBAL.GetTime(), "territory retaliation marker missing; player=" .. tostring(target:HasTag("player")) .. " epic=" .. tostring(hound:HasTag("epic")) .. " inside=" .. tostring(isInsideTerritory(hound)))
                    hound.components.combat._svd_retaliation_target = nil
                    hound.components.combat._svd_retaliation_until = 0
                    hound.Transform:SetPosition(31, 0, 0); target.Transform:SetPosition(31, 0, 0)
                    hound.components.combat:SetTarget(target)
                    GLOBAL.assert(hound.components.combat.target == target, "ordinary hostile could not chase a player outside territory")
                    target.Transform:SetPosition(0, 0, 0)
                    update_territory_aggro(target, 100)
                    GLOBAL.assert(hound.components.combat:CanTarget(target),
                        "the native keep-target check rejected an existing pursuit on territory entry")
                    update_territory_aggro(target, 102.99)
                    GLOBAL.assert(hound.components.combat.target == target and hound.components.combat:CanTarget(target),
                        "ordinary enemy hostility cleared before the three-second grace period")
                    GLOBAL.assert(update_territory_aggro(target, 103) and hound.components.combat.target == nil,
                        "ordinary hostile target was not cleared after the player stayed in territory for three seconds")
                    GLOBAL.assert(not hound.components.combat:CanTarget(target),
                        "ordinary hostile could target a protected player again after pursuit ended")
                    local boss = GLOBAL.SpawnPrefab("hound")
                    boss:AddTag("epic")
                    target.Transform:SetPosition(31, 0, 0); boss.Transform:SetPosition(31, 0, 0)
                    update_territory_aggro(target, 110)
                    boss.components.combat.target = target
                    target.Transform:SetPosition(0, 0, 0)
                    update_territory_aggro(target, 200); update_territory_aggro(target, 203)
                    GLOBAL.assert(boss.components.combat.target == target, "territory timer incorrectly cleared a boss target")
                    if GetModConfigData("territory_protect_structures") == true then
                        local chest = GLOBAL.SpawnPrefab("treasurechest")
                        chest.Transform:SetPosition(1, 0, 0)
                        chest.components.workable:Destroy(hound)
                        GLOBAL.assert(chest:IsValid() and chest.components.workable:CanBeWorked(), "hostile demolition bypassed territory protection")
                        chest.components.burnable:Ignite()
                        GLOBAL.assert(not chest.components.burnable:IsBurning(), "fire bypassed structure protection")
                        local hammer = GLOBAL.SpawnPrefab("hammer")
                        target.bufferedaction = GLOBAL.BufferedAction(target, chest, GLOBAL.ACTIONS.HAMMER, hammer)
                        local remaining = chest.components.workable:GetWorkLeft()
                        GLOBAL.assert(GLOBAL.ACTIONS.HAMMER.fn(target.bufferedaction)
                            and chest.components.workable:GetWorkLeft() < remaining, "player hammer did not work in protected territory")
                        target.bufferedaction = nil
                        hammer:Remove()
                        chest:Remove()
                    end
                    local deathactor = GLOBAL.CreateEntity()
                    deathactor.entity:AddTransform(); deathactor.entity:AddNetwork(); deathactor.entity:SetPristine()
                    deathactor:AddTag("player")
                    deathactor.Transform:SetPosition(0, 0, 0); deathactor:AddComponent("inventory")
                    local protecteditem = GLOBAL.SpawnPrefab("cutgrass")
                    deathactor.components.inventory:GiveItem(protecteditem)
                    deathactor.sg = { HasStateTag = function(_, tag) return tag == "dead" end }
                    deathactor.components.inventory:DropEverything(true)
                    GLOBAL.assert(deathactor.components.inventory:GetItemInSlot(1) == protecteditem, "territory death protection dropped player inventory")
                    deathactor.sg = nil
                    deathactor.Transform:SetPosition(100, 0, 100)
                    deathactor.components.inventory:DropEverything(true)
                    GLOBAL.assert(protecteditem.components.inventoryitem.owner == nil, "normal death outside territory no longer drops inventory")
                    protecteditem:Remove()
                    local ghost = GLOBAL.CreateEntity()
                    ghost.entity:AddTransform(); ghost.entity:AddNetwork(); ghost.entity:SetPristine()
                    ghost:AddTag("playerghost"); ghost.Transform:SetPosition(0, 0, 0)
                    ghost:AddComponent("health")
                    local penalty
                    ghost.components.health.DeltaPenalty = function(_, amount) penalty = amount end
                    local ghostrevives = 0
                    ghost:ListenForEvent("respawnfromghost", function() ghostrevives = ghostrevives + 1 end)
                    for _ = 1, 30 do update_territory_ghost_timer(ghost) end
                    ghost.Transform:SetPosition(100, 0, 100); update_territory_ghost_timer(ghost)
                    ghost.Transform:SetPosition(0, 0, 0)
                    for _ = 1, 59 do update_territory_ghost_timer(ghost) end
                    GLOBAL.assert(ghostrevives == 0, "territory ghost timer did not reset after leaving")
                    GLOBAL.assert(update_territory_ghost_timer(ghost) and ghostrevives == 1 and penalty == GLOBAL.TUNING.REVIVE_HEALTH_PENALTY, "territory ghost did not revive after 60 continuous seconds with normal health penalty")
                    hound:Remove(); boss:Remove(); target:Remove(); deathactor:Remove(); ghost:Remove(); inst.Transform:SetPosition(100, 0, 100)
                end
                if inst ~= territory_test_stone and inst:IsValid() then inst:Remove() end
            end
            for _, recipe in ipairs({ "svd_farm", "svd_farm_basic", "svd_meatrack_build", "svd_shipping_bin", "svd_wanderer_stall", "svd_quest_board", "svd_territory_stone" }) do
                GLOBAL.assert(GLOBAL.AllRecipes[recipe] ~= nil, "recipe not registered: " .. recipe)
            end
            GLOBAL.assert(GLOBAL.AllRecipes.svd_carrot_seeds == nil and GLOBAL.AllRecipes.svd_pumpkin_seeds == nil,
                "mod-specific seed exchange recipes should not be registered")
            local checked_products = {}
            for _, merchant in ipairs(WANDERER_CATALOG.types) do
                for _, list in ipairs({ merchant.catalog, merchant.random_goods }) do
                    for _, entry in ipairs(list) do
                        if entry.prefab ~= nil and not checked_products[entry.prefab] then
                            local item = GLOBAL.SpawnPrefab(entry.prefab)
                            GLOBAL.assert(item ~= nil and item.components.inventoryitem ~= nil, "invalid merchant product: " .. entry.prefab)
                            item:Remove()
                            checked_products[entry.prefab] = true
                        end
                    end
                end
            end
            local special = WANDERER_CATALOG.types[8]
            GLOBAL.assert(special.random_unlock == 5 and #special.random_goods > 0, "special merchant lacks its rare pool or all five unlocks")
            for _, product in ipairs(special.random_goods) do
                local fixed_price
                for _, fixed in ipairs(special.catalog) do
                    if fixed.prefab == product.prefab then fixed_price = fixed.price; break end
                end
                local matching_price = false
                for shop_id = 1, 6 do
                    for _, original in ipairs(WANDERER_CATALOG.types[shop_id].random_goods) do
                        if original.prefab == product.prefab and (fixed_price or original.price * 10) == product.price
                            and original.daily_limit == product.daily_limit and original.rarity == product.rarity then
                            matching_price = true
                            break
                        end
                    end
                end
                GLOBAL.assert(product.imported and product.rarity >= 3 and matching_price, "special merchant imported the wrong rarity, stock, or price")
            end
            local shop_stall = GLOBAL.SpawnPrefab("svd_wanderer_stall")
            local shop_buyer = GLOBAL.CreateEntity()
            shop_buyer.entity:AddTransform(); shop_buyer.entity:AddNetwork(); shop_buyer.entity:SetPristine()
            shop_buyer:AddComponent("inventory")
            shop_buyer:AddComponent("builder")
            local shop_talker_message
            shop_buyer.components.talker = { Say = function(_, message) shop_talker_message = message end }
            local shop_economy = GLOBAL.TheWorld.components.svd_economy
            local shop_oldcoins = shop_economy.team_coins
            local shop_wasday = GLOBAL.TheWorld.state.isday
            GLOBAL.TheWorld.state.isday = true
            local shop = shop_stall.components.svd_wanderershop
            shop.shop_type = WANDERER_CATALOG.types[1].id
            shop:Sync()
            shop_stall:PushEvent("onbuilt")
            local shop_npc = shop_stall._svd_wanderer_npc
            local state = GLOBAL.TheWorld.state
            local phase, is_night = state.phase, state.isnight
            state.phase, state.isnight = "night", true
            local previous_client_send = GLOBAL.SendModRPCToClient
            local visitor_index = #GLOBAL.AllPlayers + 1
            local closed_guid
            GLOBAL.AllPlayers[visitor_index] = shop_buyer
            shop_buyer.userid = "SVD_SHOP_CLOSE_PROBE"
            shop_buyer._svd_open_wanderer_stall = shop_stall
            set_wanderer_shop_tags(shop_buyer, shop.shop_type, "", shop.unlock_count, shop_stall.GUID)
            GLOBAL.SendModRPCToClient = function(rpc, userid, guid, ...)
                if userid == shop_buyer.userid and rpc == CLIENT_MOD_RPC[WANDERER_RPC_NAMESPACE].CLOSE_STALL then
                    closed_guid = guid
                else
                    return previous_client_send(rpc, userid, guid, ...)
                end
            end
            local closure_ok, closure_error = GLOBAL.pcall(shop_npc.UpdateMerchantBehavior, shop_npc)
            GLOBAL.SendModRPCToClient = previous_client_send
            GLOBAL.AllPlayers[visitor_index] = nil
            shop_buyer.userid = nil
            GLOBAL.assert(closure_ok, closure_error)
            GLOBAL.assert(closed_guid == shop_stall.GUID and shop_buyer._svd_open_wanderer_stall == nil
                and shop_buyer._svd_open_wanderer_type == nil
                and not shop_buyer:HasTag("svd_wanderer_shop_builder"),
                "a sleeping merchant must close the existing stall session for the visitor")
            GLOBAL.assert(not shop_npc._svd_furry_bedding:value() and shop_npc._svd_appearance == "builder_bedtime",
                "merchant should unroll the default straw bed at night: " .. tostring(shop_npc._svd_appearance))
            shop_npc:UpdateMerchantBehavior("night", GLOBAL.GetTime() + 3)
            GLOBAL.assert(not shop:IsOpen() and shop_npc._svd_appearance == "builder_night",
                "merchant must be asleep and closed at night")
            GLOBAL.assert(GLOBAL.ACTIONS.SVD_OPEN_WANDERER_SHOP.fn({ doer = shop_buyer, target = shop_npc })
                and not shop:IsOpen() and shop_npc._svd_appearance == "builder_wake",
                "first trade click must wake the sleeping merchant without opening the shop")
            shop_npc:UpdateMerchantBehavior("night", GLOBAL.GetTime() + 2)
            GLOBAL.assert(not shop:IsOpen() and not shop_npc:RequestTrade() and shop_npc._svd_appearance == "builder_rubeyes",
                "a waking merchant should rub both eyes before reopening")
            shop_npc:UpdateMerchantBehavior("night", GLOBAL.GetTime() + 4)
            GLOBAL.assert(shop:IsOpen() and shop_npc:RequestTrade() and shop_npc._svd_appearance == "builder_dusk",
                "the merchant should accept a second trade click after waking")
            shop_npc:UpdateMerchantBehavior("night", GLOBAL.GetTime() + 7)
            GLOBAL.assert(not shop:IsOpen() and shop_npc._svd_appearance == "builder_bedtime",
                "the merchant must put out the bed again when visitors have left")
            shop_npc:UpdateMerchantBehavior("night", GLOBAL.GetTime() + 10)
            GLOBAL.assert(not shop:IsOpen() and shop_npc._svd_appearance == "builder_night",
                "the merchant must sleep again when visitors have left")
            state.phase, state.isnight = "dusk", false
            shop_npc:UpdateMerchantBehavior()
            shop_npc._svd_next_idle = 0
            local random = GLOBAL.math.random
            GLOBAL.math.random = function(low, high) return low ~= nil and random(low, high) or .05 end
            local idle_ok, idle_error = GLOBAL.pcall(shop_npc.UpdateMerchantBehavior, shop_npc)
            GLOBAL.math.random = random
            GLOBAL.assert(idle_ok, idle_error)
            GLOBAL.assert(shop_npc._svd_appearance == "builder_doze", "the dusk idle should sometimes start dozing")
            GLOBAL.assert(not shop_npc:RequestTrade() and shop_npc._svd_appearance == "builder_startled",
                "trade should interrupt both drowsy animations with a startled jump")
            shop_npc:UpdateMerchantBehavior("dusk", GLOBAL.GetTime() + 1)
            GLOBAL.assert(shop:IsOpen() and shop_npc._svd_appearance == "builder_dusk",
                "the merchant must return to normal dusk trading after the jump")
            local old_unlocks = shop.unlock_count
            shop.unlock_count = shop:GetUnlockableCount()
            shop_npc:SyncMerchantBedding()
            GLOBAL.assert(shop_npc._svd_furry_bedding:value(), "a fully unlocked merchant must use fur bedding")
            shop.unlock_count = old_unlocks
            shop_npc:SyncMerchantBedding()
            state.phase, state.isnight = phase, is_night
            shop_npc:UpdateMerchantBehavior()
            shop_stall._svd_wanderer_npc = nil
            GLOBAL.assert(not string.find(shop:GetDescription(), T("随机商品："), 1, true),
                "stall description must not reveal its random product before the random slot is unlocked")
            local first_product = shop:GetTypeDef().catalog[1]
            shop_economy.team_coins = first_product.price
            local buy_recipe = "svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_" .. first_product.prefab
            GLOBAL.assert(not shop_buyer.components.builder:HasIngredients(buy_recipe), "wanderer goods must stay hidden before the player opens a vendor")
            set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, "", shop.unlock_count, shop_stall.GUID)
            shop_buyer._svd_open_wanderer_stall = shop_stall
            local can_make_recipe = shop_buyer.components.builder:HasIngredients(buy_recipe)
            local other_type_recipe = "svd_wanderer_buy_misc_stinger"
            GLOBAL.assert(not shop_buyer.components.builder:HasIngredients(other_type_recipe), "a vendor must not expose products from other vendor types")
            local function assert_visible_wanderer_catalog(expected_unlock)
                local visible_fixed = 0
                for _, entry in ipairs(shop:GetTypeDef().catalog) do
                    if not entry.random then
                        local recipe_name = "svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_" .. entry.prefab
                        local should_be_visible = entry.unlock == nil or expected_unlock >= entry.unlock
                        local is_visible = shop_buyer.components.builder:CanLearn(recipe_name)
                        GLOBAL.assert(is_visible == should_be_visible,
                            "wanderer panel visibility does not match sequential unlock state: " .. recipe_name
                                .. " unlock=" .. tostring(expected_unlock) .. " visible=" .. tostring(is_visible))
                        if is_visible then visible_fixed = visible_fixed + 1 end
                    end
                end
                GLOBAL.assert(visible_fixed == 4 + expected_unlock - (expected_unlock >= 5 and 1 or 0),
                    "GPT must reveal one fixed item per stone except the fifth, which opens the random slot")
            end
            assert_visible_wanderer_catalog(0)
            local matching_stall = nearby_wanderer_stall(shop_buyer, WANDERER_BUY_RECIPES[buy_recipe])
            local second_shop_stall = GLOBAL.SpawnPrefab("svd_wanderer_stall")
            second_shop_stall.components.svd_wanderershop.shop_type = shop.shop_type
            second_shop_stall.components.svd_wanderershop:Sync()
            shop_buyer._svd_open_wanderer_stall_guid = second_shop_stall.GUID
            local second_matching_stall = nearby_wanderer_stall(shop_buyer, WANDERER_BUY_RECIPES[buy_recipe])
            shop_buyer._svd_open_wanderer_stall_guid = shop_stall.GUID
            GLOBAL.assert(matching_stall == shop_stall and second_matching_stall == second_shop_stall,
                "wanderer purchase visibility must follow the exact stall opened by this player")
            second_shop_stall:Remove()
            GLOBAL.assert(GLOBAL.AllRecipes[buy_recipe] ~= nil and can_make_recipe,
                "unlocked nearby wanderer item is not enabled in the left crafting panel: recipe=" .. buy_recipe
                    .. " recipe_registered=" .. tostring(GLOBAL.AllRecipes[buy_recipe] ~= nil)
                    .. " mapping=" .. tostring(WANDERER_BUY_RECIPES[buy_recipe] ~= nil)
                    .. " matching_stall=" .. tostring(matching_stall ~= nil)
                    .. " type=" .. tostring(shop.shop_type)
                    .. " net_type=" .. tostring(shop_stall._svd_shop_type:value())
                    .. " unlocks=" .. tostring(shop.unlock_count)
                    .. " coins=" .. tostring(shop_economy.team_coins)
                    .. " isday=" .. tostring(GLOBAL.TheWorld.state.isday))
            local locked_entry
            for _, entry in ipairs(shop:GetTypeDef().catalog) do if entry.unlock == 1 and not entry.random then locked_entry = entry; break end end
            GLOBAL.assert(locked_entry ~= nil, "test shop catalog has no first locked item")
            local locked_recipe = "svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_" .. locked_entry.prefab
            GLOBAL.assert(not shop_buyer.components.builder:CanLearn(locked_recipe)
                and not shop_buyer.components.builder:HasIngredients(locked_recipe)
                and shop_buyer.components.builder:DoBuild(locked_recipe) == false,
                "a locked vendor product must be hidden and unavailable before an unlock stone is given")
            GLOBAL.assert(not shop_buyer.components.builder:DoBuild(buy_recipe)
                and not shop_buyer.components.builder:MakeRecipeFromMenu(buy_recipe),
                "the native crafting repeat paths must not complete a shop order")
            local purchased, purchase_data = purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 1, 1)
            local bought_item = shop_buyer.components.inventory:FindItem(function(item) return item.prefab == first_product.prefab end)
            GLOBAL.assert(purchased and purchase_data.price == first_product.price and bought_item ~= nil
                and shop_economy.team_coins == 0, "wanderer left-panel purchase did not charge and deliver the catalog item")
            shop:ResetDailyPurchases()
            shop.purchased_today[first_product.prefab] = 0
            shop_talker_message = nil
            GLOBAL.assert(shop_buyer.components.builder:HasIngredients(buy_recipe)
                and not purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 2, 1)
                and shop_talker_message == T("金币不足"),
                "clicking an affordable-catalog item without enough shared coins must show the coin warning")
            shop_economy.team_coins = first_product.price
            -- The crafting panel does not open the player's inventory as a
            -- container. A purchase submitted from that panel must not depend
            -- on Inventory:IsOpenedBy(), which would reject normal clicks.
            shop_buyer.components.inventory.isopen = false
            shop_buyer.components.inventory.isvisible = false
            shop:ResetDailyPurchases()
            shop.purchased_today[first_product.prefab] = 0
            local menu_purchase_ok, menu_purchase_data = purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 3, 1)
            local menu_bought_item = shop_buyer.components.inventory:FindItem(function(item) return item.prefab == first_product.prefab end)
            GLOBAL.assert(menu_purchase_ok and menu_purchase_data.price == first_product.price and menu_bought_item ~= nil
                and shop_economy.team_coins == 0,
                "left-panel menu submission without an open inventory container did not charge shared coins and deliver the catalog item")

            local daily_limit = shop:GetDailyLimit(first_product)
            shop.purchased_today[first_product.key] = daily_limit - 3
            shop_economy.team_coins = first_product.price * 12
            shop_buyer._svd_last_wanderer_purchase = nil
            local single_ok, _, single_count = purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 1, 1)
            GLOBAL.assert(single_ok and single_count == 1
                and not purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 1, 1),
                "one click must buy one item and replaying its request must have no effect")
            local batch_ok, _, batch_count = purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 2, 10)
            GLOBAL.assert(batch_ok and batch_count == 2 and shop.purchased_today[first_product.key] == daily_limit
                and shop_economy.team_coins == first_product.price * 9,
                "Ctrl purchase must buy only the remaining stock and charge its exact price")
            shop.purchased_today[first_product.key] = 0
            shop_economy.team_coins = first_product.price * 2
            local affordable_ok, _, affordable_count = purchase_wanderer_offer(shop_buyer, shop_stall.GUID, buy_recipe, 3, 10)
            GLOBAL.assert(affordable_ok and affordable_count == 2
                and shop_economy.team_coins == 0 and shop.purchased_today[first_product.key] == 2,
                "Ctrl purchase must stop at the available shared balance")

            shop.purchased_today[first_product.key] = 0
            shop_economy.team_coins = first_product.price * 12
            local button = {
                SetOnDown = function(self, fn) self.ondown = fn end,
                SetOnClick = function(self, fn) self.onclick = fn end,
                SetWhileDown = function(self, fn) self.whiledown = fn end,
                OnControl = function(self, _, down)
                    if down then self.ondown() else self.onclick() end
                    return true
                end,
                whiledown = function() error("the original long-press callback ran on a merchant offer") end,
            }
            local ctrl_held, sent = true, 0
            local original_input, original_frontend = GLOBAL.TheInput, GLOBAL.TheFrontEnd
            local button_ok, button_error = GLOBAL.pcall(function()
                GLOBAL.TheInput = {
                    IsKeyDown = function(_, key) return ctrl_held and key == GLOBAL.KEY_CTRL end,
                    IsMouseDown = function(_, button) return button == GLOBAL.MOUSEBUTTON_LEFT end,
                }
                GLOBAL.TheFrontEnd = { isprimary = true }
                wrap_wanderer_button(button, function() return buy_recipe end, function(recipe, batch)
                    sent = sent + 1
                    GLOBAL.assert(purchase_wanderer_offer(shop_buyer, shop_stall.GUID, recipe, 3 + sent, batch and 10 or 1))
                end)
                button:OnControl(CONTROL_ACCEPT, true)
                for _ = 1, 40 do button.whiledown() end
                GLOBAL.assert(sent == 0, "holding a merchant button must not submit a purchase")
                ctrl_held = false
                button:OnControl(CONTROL_ACCEPT, false)
                button:OnControl(CONTROL_ACCEPT, false)
                GLOBAL.assert(sent == 1 and shop.purchased_today[first_product.key] == 10
                    and shop_economy.team_coins == first_product.price * 2,
                    "one Ctrl release must submit exactly ten units if affordable and in stock")
                ctrl_held = false
                button:OnControl(CONTROL_ACCEPT, true)
                ctrl_held = true
                button:OnControl(CONTROL_ACCEPT, false)
                GLOBAL.assert(sent == 2 and shop.purchased_today[first_product.key] == 11
                    and shop_economy.team_coins == first_product.price,
                    "releasing a plain click after Ctrl must buy just one unit")
            end)
            GLOBAL.TheInput, GLOBAL.TheFrontEnd = original_input, original_frontend
            GLOBAL.assert(button_ok, button_error)
            GLOBAL.print("SVD_WANDERER_MOUSE_RELEASE_PASS")

            shop:ResetDailyPurchases()
            shop.purchased_today[first_product.prefab] = shop:GetDailyLimit(first_product, false)
            local capped_ok, capped_reason = shop:GetPurchaseStatus(first_product.prefab)
            GLOBAL.assert(not capped_ok and capped_reason == "limit", "ordinary goods must stop at the catalog's per-stall daily cap")

            local shop_save = shop:OnSave()
            GLOBAL.assert(shop_save.version == 4 and shop_save.purchased_today[first_product.prefab] == shop:GetDailyLimit(first_product, false),
                "daily seller purchase limits must be saved with the stall")
            local unlock_stone = GLOBAL.SpawnPrefab("svd_wanderer_unlock_stone")
            unlock_stone.components.stackable:SetStackSize(3)
            shop_buyer.components.inventory:GiveItem(unlock_stone)
            local last_unlock_event = 0
            shop_stall:ListenForEvent("svd_wanderer_unlock_changed", function(_, data)
                last_unlock_event = data ~= nil and data.unlock_count or 0
            end)
            for level = 1, 3 do
                GLOBAL.assert(GLOBAL.ACTIONS.GIVE.fn({ doer = shop_buyer, target = shop_npc, invobject = unlock_stone }),
                    "bound wanderer rejected the native unlock-stone action")
                GLOBAL.assert(shop.unlock_count == level and unlock_stone:IsValid() == (level < 3)
                    and (level == 3 or unlock_stone.components.stackable:StackSize() == 3 - level)
                    and last_unlock_event == level,
                    "one gift must consume at most one unlock stone and unlock only the next catalog item")
                set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, "", shop.unlock_count, shop_stall.GUID)
                assert_visible_wanderer_catalog(level)
            end
            for level = 4, shop:GetUnlockableCount() do
                local unlock_stone = GLOBAL.SpawnPrefab("svd_wanderer_unlock_stone")
                shop_buyer.components.inventory:GiveItem(unlock_stone)
                GLOBAL.assert(shop_npc.components.trader:AcceptGift(shop_buyer, unlock_stone, 1), "wanderer rejected an unlock stone before catalog completion")
                GLOBAL.assert(shop.unlock_count == level and last_unlock_event == level,
                    "each gifted unlock stone must unlock one next product and publish the new panel state")
                local random_prefab = shop:GetVisibleRandomOffer()
                set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, random_prefab, shop.unlock_count, shop_stall.GUID)
                assert_visible_wanderer_catalog(level)
            end
            local extra_stone = GLOBAL.SpawnPrefab("svd_wanderer_unlock_stone")
            GLOBAL.assert(shop_npc._svd_furry_bedding:value(), "the final native gift must change the bound merchant's bedding")
            shop_buyer.components.inventory:GiveItem(extra_stone)
            GLOBAL.assert(not shop_npc.components.trader:WantsToAccept(extra_stone, shop_buyer)
                and shop.unlock_count == shop:GetUnlockableCount(), "fully unlocked wanderer must refuse further unlock stones")
            extra_stone:Remove()

            shop:OnLoad(shop_save)
            GLOBAL.assert(shop.unlock_count == 0 and shop:GetTypeDef().id == shop_save.shop_type
                and shop.random_day == shop_save.random_day and shop.random_prefab == shop_save.random_prefab
                and shop.purchased_today[first_product.prefab] == shop_save.purchased_today[first_product.prefab],
                "wanderer save/load did not restore the locked catalog, purchase caps, and daily random offer")
            for level = 1, shop:GetUnlockableCount() do
                local stone = GLOBAL.SpawnPrefab("svd_wanderer_unlock_stone")
                shop_buyer.components.inventory:GiveItem(stone)
                GLOBAL.assert(shop_npc.components.trader:AcceptGift(shop_buyer, stone, 1) and shop.unlock_count == level,
                    "restored shop could not resume sequential unlocks")
                local random_prefab = shop:GetVisibleRandomOffer()
                set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, random_prefab, shop.unlock_count, shop_stall.GUID)
                assert_visible_wanderer_catalog(level)
            end

            -- Exercise the actual random-slot purchase with the new non-stackable reward.
            shop.random_day = shop:GetDay()
            shop.random_prefab = "svd_meatrack_sketch"
            shop:Sync()
            local random_product = shop:GetRandomProduct()
            GLOBAL.assert(random_product.prefab == "svd_meatrack_sketch" and random_product.price == 540, "advanced rack sketch offer is missing")
            local random_recipe = "svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_random_" .. random_product.prefab
            GLOBAL.assert(string.find(shop:GetDescription(), STRINGS.NAMES[string.upper(random_product.prefab)] or random_product.prefab, 1, true) ~= nil,
                "fully unlocked stall description must reveal today's single random product")
            set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, random_product.prefab, shop.unlock_count, shop_stall.GUID)
            shop_economy.team_coins = random_product.price
            GLOBAL.assert(shop_buyer.components.builder:HasIngredients(random_recipe), "today's unlocked random good is unavailable in the crafting panel")
            local visible_random_recipes = 0
            for _, product in ipairs(shop:GetTypeDef().random_goods) do
                local candidate = "svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_random_" .. product.key
                if shop_buyer.components.builder:CanLearn(candidate) then visible_random_recipes = visible_random_recipes + 1 end
            end
            GLOBAL.assert(visible_random_recipes == 1, "a seller's random slot must expose exactly one current daily item")
            GLOBAL.assert(purchase_wanderer_offer(shop_buyer, shop_stall.GUID, random_recipe,
                    (shop_buyer._svd_last_wanderer_purchase or 0) + 1, 1) == true
                and shop_buyer.components.inventory:FindItem(function(item) return item.prefab == random_product.prefab end) ~= nil
                and shop_economy.team_coins == 0, "random-goods recipe did not spend shared coins and award today's item")
            local rack_builder = shop_buyer.components.builder
            rack_builder:OnLoad({ recipes = { "svd_meatrack" }, buffered_builds = { svd_meatrack = true } })
            GLOBAL.assert(rack_builder:IsBuildBuffered("svd_meatrack_build") and not rack_builder:KnowsRecipe("svd_meatrack_build", true)
                and not rack_builder:DoBuild("svd_meatrack_build", GLOBAL.Vector3(0, 0, 0)), "legacy rack crafting or buffered material bypassed the sketch")
            local rack_sketch = shop_buyer.components.inventory:FindItem(function(item) return item.prefab == random_product.prefab end)
            GLOBAL.assert(GLOBAL.ACTIONS.TEACH.fn({ doer = shop_buyer, invobject = rack_sketch })
                and rack_builder:KnowsRecipe("svd_meatrack_build", true) and not rack_sketch:IsValid(), "normal learning did not unlock the advanced rack")
            shop_economy.team_coins = random_product.price
            local random_capped, random_cap_reason = shop:GetPurchaseStatus(random_product.key, true, shop_buyer)
            GLOBAL.assert(not random_capped and random_cap_reason == "limit", "random goods must be limited to one unit per day")
            shop_economy.team_coins = 49
            GLOBAL.assert(not GLOBAL.ACTIONS.SVD_REFRESH_WANDERER_STOCK.fn({ doer = shop_buyer, target = shop_stall })
                and shop:GetRandomProduct() == random_product and shop_economy.team_coins == 49, "unaffordable reroll changed the offer or balance")
            shop_economy.team_coins = 50
            GLOBAL.assert(GLOBAL.ACTIONS.SVD_REFRESH_WANDERER_STOCK.fn({ doer = shop_buyer, target = shop_stall })
                and shop:GetRandomProduct().prefab ~= random_product.prefab and shop_economy.team_coins == 0
                and shop.purchased_today["random:" .. random_product.key] == 1, "paid reroll did not rotate, debit five coins, or preserve stock")
            local old_random_day = shop.random_day
            local old_market_day = shop_economy.market_day
            local old_cycles = GLOBAL.TheWorld.state.cycles
            GLOBAL.TheWorld.state.cycles = old_random_day
            shop:ResetDailyPurchases()
            local next_day_product = shop:GetRandomProduct()
            set_wanderer_shop_tags(shop_buyer, shop:GetTypeDef().id, next_day_product.key, shop.unlock_count, shop_stall.GUID)
            GLOBAL.assert(shop.random_day == old_random_day + 1 and next_day_product.key == shop.random_prefab
                and shop:GetRandomProduct() == next_day_product and next(shop.purchased_today) == nil,
                "random slot did not refresh once per market day and stay stable for that day")
            local next_day_visible = 0
            for _, product in ipairs(shop:GetTypeDef().random_goods) do
                if shop_buyer.components.builder:CanLearn("svd_wanderer_buy_" .. shop:GetTypeDef().key .. "_random_" .. product.key) then
                    next_day_visible = next_day_visible + 1
                end
            end
            GLOBAL.assert(next_day_visible == 1, "next market day did not expose exactly one random product")
            GLOBAL.TheWorld.state.cycles = old_cycles
            shop_economy.market_day = old_market_day

            shop_stall.Transform:SetPosition(200, 0, 200)
            shop_buyer.Transform:SetPosition(200, 0, 200)
            local salvaged = {}
            shop_stall.components.workable:Destroy(shop_buyer)
            for _, entity in pairs(GLOBAL.Ents) do
                if entity:IsValid() and entity.Transform ~= nil then
                    local x, _, z = entity.Transform:GetWorldPosition()
                    if math.abs(x - 200) < 2 and math.abs(z - 200) < 2 then
                        if entity.prefab == "svd_wanderer_stall_permit" or entity.prefab == "cutstone" or entity.prefab == "rope" then
                            salvaged[entity.prefab] = (salvaged[entity.prefab] or 0) + 1
                        elseif entity.prefab == "boards" then
                            salvaged.boards = (salvaged.boards or 0) + entity.components.stackable:StackSize()
                        end
                    end
                end
            end
            GLOBAL.assert(not shop_stall:IsValid() and salvaged.boards == 2 and salvaged.cutstone == 1
                and salvaged.rope == 1 and salvaged.svd_wanderer_stall_permit == 1,
                "fully demolished wanderer stall did not return half base materials and one permit")
            shop_buyer.userid = "SVD_QA_FINISHER"
            local bin_builder = "SVD_QA_BIN_BUILDER"
            local old_quests = shop_economy.quests
            shop_economy.personal_coins_enabled = true
            for _, actor in ipairs({ bin_builder, shop_buyer }) do
                shop_economy:GetQuests(actor)[2] = { kind = "daily", prefab = "twigs", required = 2,
                    progress = 0, reward = "coins", amount = 6, claimed = false }
            end
            GLOBAL.assert(shop_economy:ContributeQuest("twigs", 1, nil, { userid = bin_builder })
                and shop_economy:GetCoins(bin_builder) == 0 and shop_economy:GetCoins(shop_buyer) == 0
                and shop_economy:ContributeQuest("twigs", 1, nil, shop_buyer)
                and shop_economy:GetCoins(shop_buyer) == 0
                and shop_economy:ContributeQuest("twigs", 1, nil, shop_buyer)
                and shop_economy:GetCoins(shop_buyer) == 6, "personal tasks and rewards must stay with the same account")
            local personal_bin = GLOBAL.SpawnPrefab("svd_shipping_bin")
            personal_bin:PushEvent("onbuilt", { builder = { userid = bin_builder } })
            local personal_good = GLOBAL.SpawnPrefab("goldnugget")
            personal_bin.components.container:GiveItem(personal_good, 1)
            GLOBAL.assert(shop_economy:SettleSales() == 2 and shop_economy:GetCoins(bin_builder) == 2
                and shop_economy:GetCoins(shop_buyer) == 6, "personal shipping must pay the offline builder")
            personal_bin:Remove()
            local personal_exchange = GLOBAL.SpawnPrefab("svd_merchant_npc")
            local exchange_gold = GLOBAL.SpawnPrefab("goldnugget")
            shop_buyer.components.inventory:GiveItem(exchange_gold)
            GLOBAL.assert(personal_exchange.components.trader:AcceptGift(shop_buyer, exchange_gold, 1)
                and shop_economy:GetCoins(shop_buyer) == 8 and shop_economy:GetCoins(bin_builder) == 2,
                "gold submitted to an exchanger must credit only the giver")
            personal_exchange:Remove()
            local beginner_stone = GLOBAL.SpawnPrefab("svd_territory_stone")
            beginner_stone.Transform:SetPosition(shop_buyer.Transform:GetWorldPosition())
            beginner_stone:PushEvent("onbuilt", { builder = shop_buyer })
            local beginner = beginner_stone._svd_beginner_npc
            local exchanger = beginner_stone._svd_merchant_npc
            local beginner_shop = beginner ~= nil and beginner.components.svd_wanderershop or nil
            GLOBAL.assert(beginner_shop ~= nil and beginner_shop:GetTypeDef().id == WANDERER_CATALOG.beginner_id
                and #beginner_shop:GetTypeDef().catalog == 11 and beginner_shop:GetUnlockableCount() == 0
                and exchanger ~= nil and exchanger:IsValid(),
                "territory lamp must spawn a beginner merchant and an exchanger together")
            set_wanderer_shop_tags(shop_buyer, WANDERER_CATALOG.beginner_id, "", 0, beginner.GUID)
            shop_buyer._svd_open_wanderer_stall = beginner
            GLOBAL.assert(purchase_wanderer_offer(shop_buyer, beginner.GUID, "svd_wanderer_buy_beginner_meatballs",
                    (shop_buyer._svd_last_wanderer_purchase or 0) + 1, 1)
                and shop_economy:GetCoins(shop_buyer) == 4 and shop_economy:GetCoins(bin_builder) == 2
                and shop_buyer.components.inventory:FindItem(function(item) return item.prefab == "meatballs" end) ~= nil,
                "beginner merchant did not deliver food from the buyer's wallet")
            beginner_stone:Remove()
            GLOBAL.assert(not beginner:IsValid() and not exchanger:IsValid(), "both merchants must disappear with their lamp")
            shop_economy:AddCoins(46, shop_buyer)
            GLOBAL.assert(shop_economy:RerollQuest("daily", shop_buyer) and shop_economy:GetCoins(shop_buyer)==50
                and shop_economy:RerollQuest("daily", shop_buyer) and shop_economy:GetCoins(shop_buyer) == 0
                and shop_economy:GetCoins(bin_builder) == 2, "daily reroll must debit only the requester")
            shop_economy.personal_coins[shop_buyer.userid] = nil
            shop_economy.personal_coins[bin_builder] = nil
            shop_economy.quests = old_quests
            shop_economy.personal_coins_enabled = false
            shop_economy.team_coins = shop_oldcoins
            GLOBAL.TheWorld.state.isday = shop_wasday
            shop_buyer:Remove()
            territory_test_stone.Transform:SetPosition(0, 0, 0)
            GLOBAL.assert(GLOBAL.AllRecipes.svd_merchant == nil, "the exchange stall recipe must be retired")
            GLOBAL.assert(GLOBAL.AllRecipes.svd_wanderer_stall.testfn(GLOBAL.Vector3(TERRITORY_RADIUS, 0, 0), 0, nil)
                and not GLOBAL.AllRecipes.svd_wanderer_stall.testfn(GLOBAL.Vector3(TERRITORY_RADIUS + 1, 0, 0), 0, nil),
                "wanderer stall placement must match the territory protection boundary")
            local ledger = GLOBAL.CreateEntity()
            ledger.entity:AddTransform()
            ledger:AddComponent("svd_economy")
            local economy = ledger.components.svd_economy
            local invalid_buyback_prefabs = {}
            for prefab in pairs(economy.PRICES) do
                if prefab ~= "armor" and prefab ~= "hat" and prefab ~= "blueprint" and prefab ~= "amulet"
                    and GLOBAL.Prefabs[prefab] == nil then
                    invalid_buyback_prefabs[#invalid_buyback_prefabs + 1] = prefab
                end
            end
            table.sort(invalid_buyback_prefabs)
            GLOBAL.print("SVD_BUYBACK_INVALID_PREFABS " .. table.concat(invalid_buyback_prefabs, ","))
            GLOBAL.assert(#invalid_buyback_prefabs == 0,
                "buyback whitelist contains non-existent DST prefabs: " .. table.concat(invalid_buyback_prefabs, ","))
            local fixed_gold_id, fixed_gold_quote = economy:SubmitSale("goldnugget", 1)
            GLOBAL.assert(fixed_gold_id ~= false and fixed_gold_quote == 2,
                "gold nugget buyback must be two team coins")
            economy.pending_sales = {}
            local rawid, rawquote = economy:SubmitSale("cutgrass", 40)
            GLOBAL.assert(rawid ~= false and rawquote == 2, "forty grass must pay two team coins")
            local logid, logquote = economy:SubmitSale("log", 10)
            GLOBAL.assert(logid ~= false and logquote == 1, "ten logs must pay one team coin")
            local subcoinid = economy:SubmitSale("monstermeat_dried", 1)
            GLOBAL.assert(subcoinid == false, "sub-coin sale must remain unsold")
            local dryid, dryquote = economy:SubmitSale("monstermeat_dried", 3)
            GLOBAL.assert(dryid ~= false and dryquote == 1, "fractional product value must round down separately")
            local honeyid, honeyquote = economy:SubmitSale("honeynuggets", 3)
            GLOBAL.assert(honeyid ~= false and honeyquote == 9, "honey nuggets must pay three coins per item")
            local unknownid = economy:SubmitSale("unregistered_prefab", 1)
            GLOBAL.assert(unknownid == false, "unregistered sale item must be rejected")
            local goldid, goldquote = economy:SubmitSale("goldnugget", 20)
            GLOBAL.assert(goldid ~= false and goldquote == 40, "gold buyback must be two coins per nugget")
            local expectedcoins = rawquote + logquote + dryquote + honeyquote + goldquote
            GLOBAL.assert(economy:SettleSales() == expectedcoins and economy.team_coins == expectedcoins, "T+1 settlement did not credit the shared ledger")
            GLOBAL.assert(economy:SettleSales() == 0 and economy.team_coins == expectedcoins, "sale settlement paid twice")
            local savedledger = economy:OnSave()
            GLOBAL.assert(savedledger.version == 8 and savedledger.team_coins == expectedcoins and #savedledger.pending_sales == 0, "economy save payload invalid")
            economy.team_coins = 0
            economy:OnLoad(savedledger)
            GLOBAL.assert(economy.team_coins == expectedcoins, "current economy data did not restore")
            ledger:Remove()
            local farm = GLOBAL.SpawnPrefab("fast_farmplot")
            local legacy_advanced_farm = GLOBAL.SpawnPrefab("svd_farm")
            GLOBAL.assert(legacy_advanced_farm.components.svd_farmprofile:GetGrowthTime() == 120
                and math.abs(legacy_advanced_farm.components.grower.growrate - 120 / GLOBAL.TUNING.SEEDS_GROW_TIME) < 0.000001,
                "legacy advanced farm does not apply its configured growth time")
            legacy_advanced_farm:Remove()
            local legacy_basic_farm = GLOBAL.SpawnPrefab("svd_farm_basic")
            GLOBAL.assert(legacy_basic_farm.components.svd_farmprofile:GetGrowthTime() == 240
                and math.abs(legacy_basic_farm.components.grower.growrate - 240 / GLOBAL.TUNING.SEEDS_GROW_TIME) < 0.000001,
                "legacy basic farm does not apply its configured growth time")
            legacy_basic_farm:Remove()
            local actor = GLOBAL.CreateEntity()
            actor.entity:AddTransform(); actor.entity:AddNetwork(); actor.entity:SetPristine()
            actor:AddComponent("inventory")
            local trader = GLOBAL.SpawnPrefab("svd_template_trader")
            local grass = GLOBAL.SpawnPrefab("cutgrass")
            actor.components.inventory:GiveItem(grass)
            GLOBAL.assert(GLOBAL.ACTIONS.GIVE.fn({ doer = actor, target = trader, invobject = grass }) == true, "normal GIVE action failed for NPC template")
            GLOBAL.assert(trader.components.svd_tradeledger.accepted_trades == 1 and trader._svd_tradecount:value() == 1, "NPC trade was not recorded and replicated by the server")
            local tradeSave = trader.components.svd_tradeledger:OnSave()
            GLOBAL.assert(tradeSave.version == 1 and tradeSave.accepted_trades == 1, "NPC custom component save data invalid")
            trader.components.svd_tradeledger:OnLoad(tradeSave)
            trader:Remove()
            local seed = GLOBAL.SpawnPrefab("svd_carrot_seeds")
            actor.components.inventory:GiveItem(seed)
            GLOBAL.assert(farm.components.grower:IsEmpty(), "advanced farm should begin empty and ready to plant")
            local planted = GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = farm, invobject = seed })
            GLOBAL.assert(planted == true, "normal PLANT action failed")
            GLOBAL.assert(not farm.components.grower:IsEmpty(), "advanced farm should contain one crop after planting")
            local crop = next(farm.components.grower.crops)
            GLOBAL.assert(crop ~= nil and crop.components.crop.product_prefab == "carrot", "specific seed crop mapping failed")
            GLOBAL.assert(math.abs(crop.components.crop.rate - 1 / 120) < 0.000001, "advanced farm grow time is not 120 seconds")
            local tomato_seed = GLOBAL.SpawnPrefab("tomato_seeds")
            actor.components.inventory:GiveItem(tomato_seed)
            GLOBAL.assert(not GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = farm, invobject = tomato_seed })
                and crop:IsValid() and next(farm.components.grower.crops) == crop
                and actor.components.inventory:Has("tomato_seeds", 1),
                "a second planting request must preserve both the growing crop and the player's seed")
            local farmsave = farm.components.grower:OnSave()
            GLOBAL.assert(farmsave ~= nil and farmsave.crops ~= nil and #farmsave.crops == 1, "planted crop is missing from grower save data")
            local oldrate = crop.components.crop.rate
            crop.components.crop.rate = 0
            crop.components.crop:DoGrow(999999)
            GLOBAL.assert(not crop:HasTag("withered"), "farm crop withered during the no-wither growth path")
            crop.components.crop.rate = oldrate
            crop.components.witherable:ForceWither()
            GLOBAL.assert(not crop:HasTag("withered") and crop.components.crop.product_prefab == "carrot",
                "farm crop withered through the native witherable component")
            local ground_crop = GLOBAL.SpawnPrefab("plant_normal_ground")
            ground_crop.components.crop:StartGrowing("carrot", GLOBAL.TUNING.SEEDS_GROW_TIME)
            ground_crop.components.witherable:ForceWither()
            GLOBAL.assert(ground_crop:HasTag("withered"), "original ground crops must remain able to wither")
            ground_crop:Remove()
            local fertilizer = GLOBAL.SpawnPrefab("poop")
            fertilizer.components.stackable:SetStackSize(4)
            actor.components.inventory:GiveItem(fertilizer)
            local savedwinter, savedtemperature = GLOBAL.TheWorld.state.iswinter, GLOBAL.TheWorld.state.temperature
            GLOBAL.TheWorld.state.iswinter = true
            GLOBAL.TheWorld.state.temperature = -10
            GLOBAL.assert(crop.components.crop:GetWorldGrowthRateMultiplier() == 1,
                "advanced farm crops must continue growing during winter cold")
            GLOBAL.assert(GLOBAL.ACTIONS.FERTILIZE.fn({ doer = actor, target = crop, invobject = fertilizer }) == true, "first poop fertilizer action failed")
            GLOBAL.assert(not crop.components.crop:IsReadyForHarvest(), "one poop application matured the crop unexpectedly")
            GLOBAL.assert(math.abs(crop.components.crop.growthpercent - 0.25) < 0.001, "one poop application did not advance one quarter")
            GLOBAL.assert(fertilizer.components.stackable:StackSize() == 3, "one fertilizer action did not consume exactly one poop")
            GLOBAL.TheWorld.state.iswinter, GLOBAL.TheWorld.state.temperature = savedwinter, savedtemperature
            for _ = 1, 3 do GLOBAL.assert(GLOBAL.ACTIONS.FERTILIZE.fn({ doer = actor, target = crop, invobject = fertilizer }) == true, "poop fertilizer application failed") end
            GLOBAL.assert(crop.components.crop:IsReadyForHarvest(), "four poop applications did not mature the crop")
            local harvested = GLOBAL.ACTIONS.HARVEST.fn({ doer = actor, target = crop })
            GLOBAL.assert(harvested == true and actor.components.inventory:Has("carrot", 2)
                and not actor.components.inventory:Has("carrot", 3), "advanced farm must yield exactly two of its mapped crop")
            GLOBAL.assert(farm.components.grower:IsEmpty(), "harvested crop did not reopen its farm plot")
            GLOBAL.assert(not actor.components.inventory:Has("carrot_seeds", 1)
                and not actor.components.inventory:Has("svd_carrot_seeds", 1), "advanced harvest unexpectedly returned a seed")
            local basic = GLOBAL.SpawnPrefab("slow_farmplot")
            GLOBAL.assert(basic:HasTag("fullfertile") or basic:HasTag("fertile"), "basic farm is not exposed to the vanilla seed planting action")
            local cornseed = GLOBAL.SpawnPrefab("corn_seeds")
            actor.components.inventory:GiveItem(cornseed)
            GLOBAL.assert(basic.components.grower:IsEmpty(), "basic farm should begin empty and ready to plant")
            local seed_actions = {}
            cornseed:CollectActions("USEITEM", actor, basic, seed_actions, false)
            GLOBAL.assert(GLOBAL.table.contains(seed_actions, GLOBAL.ACTIONS.PLANT), "vanilla corn seed has no farm planting action")
            GLOBAL.assert(GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = basic, invobject = cornseed }) == true, "basic farm PLANT action failed")
            GLOBAL.assert(not basic.components.grower:IsEmpty(), "basic farm should contain one crop after planting")
            local basiccrop = next(basic.components.grower.crops)
            GLOBAL.assert(basiccrop ~= nil and basiccrop.components.crop.product_prefab == "corn", "corn seed mapping failed")
            GLOBAL.assert(math.abs(basiccrop.components.crop.rate - 1 / 240) < 0.000001, "basic farm grow time is not 240 seconds")
            local spoiled = GLOBAL.SpawnPrefab("spoiled_food")
            spoiled.components.stackable:SetStackSize(8)
            actor.components.inventory:GiveItem(spoiled)
            savedwinter, savedtemperature = GLOBAL.TheWorld.state.iswinter, GLOBAL.TheWorld.state.temperature
            GLOBAL.TheWorld.state.iswinter = true
            GLOBAL.TheWorld.state.temperature = -10
            GLOBAL.assert(basiccrop.components.crop:GetWorldGrowthRateMultiplier() == 0,
                "basic farm winter growth must keep the vanilla cold-season pause")
            local basic_winter_growth = basiccrop.components.crop.growthpercent
            GLOBAL.assert(not basiccrop.components.crop:Fertilize(spoiled, actor)
                and basiccrop.components.crop.growthpercent == basic_winter_growth
                and spoiled.components.stackable:StackSize() == 8,
                "basic farm winter fertilizing must keep the vanilla cold-season behavior")
            GLOBAL.TheWorld.state.iswinter, GLOBAL.TheWorld.state.temperature = savedwinter, savedtemperature
            GLOBAL.assert(GLOBAL.ACTIONS.FERTILIZE.fn({ doer = actor, target = basiccrop, invobject = spoiled }) == true, "first spoiled-food fertilizer action failed")
            GLOBAL.assert(not basiccrop.components.crop:IsReadyForHarvest(), "one spoiled-food application matured the crop unexpectedly")
            GLOBAL.assert(math.abs(basiccrop.components.crop.growthpercent - 0.125) < 0.001, "one spoiled-food application did not advance one eighth")
            GLOBAL.assert(spoiled.components.stackable:StackSize() == 7, "one fertilizer action did not consume exactly one spoiled food")
            for _ = 1, 7 do GLOBAL.assert(GLOBAL.ACTIONS.FERTILIZE.fn({ doer = actor, target = basiccrop, invobject = spoiled }) == true, "spoiled-food fertilizer application failed") end
            GLOBAL.assert(basiccrop.components.crop:IsReadyForHarvest(), "eight spoiled-food applications did not mature the crop")
            GLOBAL.assert(GLOBAL.ACTIONS.HARVEST.fn({ doer = actor, target = basiccrop }) == true
                and basic.components.grower:IsEmpty()
                and actor.components.inventory:Has("corn", 1) and not actor.components.inventory:Has("corn", 2)
                and actor.components.inventory:Has("corn_seeds", 1) and not actor.components.inventory:Has("corn_seeds", 2)
                and not actor.components.inventory:Has("svd_corn_seeds", 1),
                "basic farm must yield one crop and one corresponding plantable seed")
            local soil = basic.components.grower
            local saved_cycles = soil.cycles_left
            soil.cycles_left = 0
            GLOBAL.assert(not GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = basic, invobject = tomato_seed })
                and soil:IsEmpty() and actor.components.inventory:Has("tomato_seeds", 1),
                "depleted soil must refuse planting without consuming the seed")
            soil.cycles_left = saved_cycles
            GLOBAL.assert(GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = basic, invobject = tomato_seed }) == true,
                "native tomato seed could not be planted in the empty farm")
            local tomato = next(basic.components.grower.crops)
            GLOBAL.assert(tomato ~= nil and tomato.components.crop.product_prefab == "tomato", "native tomato seed grew the wrong crop")
            tomato.components.crop:Mature()
            GLOBAL.assert(GLOBAL.ACTIONS.HARVEST.fn({ doer = actor, target = tomato }) == true
                and actor.components.inventory:Has("tomato", 1) and not actor.components.inventory:Has("tomato", 2)
                and actor.components.inventory:Has("tomato_seeds", 1) and not actor.components.inventory:Has("tomato_seeds", 2),
                "basic farm must return the matching native seed for a newer crop")
            local genericfarm = GLOBAL.SpawnPrefab("slow_farmplot")
            local genericseed = GLOBAL.SpawnPrefab("seeds")
            actor.components.inventory:GiveItem(genericseed)
            GLOBAL.assert(GLOBAL.ACTIONS.PLANT.fn({ doer = actor, target = genericfarm, invobject = genericseed }) == true, "generic seed PLANT action failed")
            local genericroot = next(genericfarm.components.grower.crops)
            local allowed = false
            for _, cropname in ipairs(legacy_crops) do if cropname == genericroot.components.crop.product_prefab then allowed = true end end
            GLOBAL.assert(allowed, "generic seed product is outside legacy crop pool")
            basic.components.grower:Reset(); basic:Remove()
            genericfarm.components.grower:Reset(); genericfarm:Remove()
            farm.components.grower:Reset(); farm:Remove()
            local rack = GLOBAL.SpawnPrefab("svd_meatrack")
            local rawmeats = {}
            for slot = 1, 2 do
                rawmeats[slot] = GLOBAL.SpawnPrefab("meat")
                GLOBAL.assert(rack.components.container:GiveItem(rawmeats[slot], slot), "player-facing rack container rejected raw meat")
            end
            local drytime = rawmeats[1].components.dryable:GetDryTime()
            GLOBAL.assert(rack.components.dryingrack.dryinginfo[rawmeats[1]] ~= nil, "a slot must start drying without waiting for a full rack")
            rawmeats[3] = GLOBAL.SpawnPrefab("meat")
            GLOBAL.assert(rack.components.container:GiveItem(rawmeats[3], 3), "player-facing rack rejected the third raw meat")
            for slot = 1, 3 do
                local dryinginfo = rack.components.dryingrack.dryinginfo[rawmeats[slot]]
                GLOBAL.assert(dryinginfo ~= nil and (dryinginfo.task ~= nil or dryinginfo.drytime ~= nil), "full rack did not dry every item")
                local remaining = dryinginfo.task ~= nil and GLOBAL.GetTaskRemaining(dryinginfo.task) or dryinginfo.drytime
                GLOBAL.assert(remaining <= drytime * 0.5 + 0.1, "advanced rack did not halve drying time")
                GLOBAL.assert(rack.components.preserver:GetPerishRateMultiplier(rawmeats[slot]) == 0, "raw meat spoiled while stored on rack")
            end
            local racksave = rack.components.dryingrack:OnSave()
            GLOBAL.assert(racksave ~= nil and racksave.info ~= nil, "in-progress drying state is missing from save data")
            rack.components.dryingrack:LongUpdate(drytime)
            for slot = 1, 3 do
                local dried = rack.components.container:GetItemInSlot(slot)
                GLOBAL.assert(dried ~= nil and dried.prefab == "meat_dried", "rack did not finish drying the full batch")
                GLOBAL.assert(rack.components.preserver:GetPerishRateMultiplier(dried) == 0, "unharvested dried meat is not preserved")
            end
            GLOBAL.assert(GLOBAL.ACTIONS.SVD_HARVEST_MEATRACK.fn({ doer = actor, target = rack }) == true, "nearby harvest action could not take the finished batch")
            GLOBAL.assert(rack.components.container:IsEmpty() and actor.components.inventory:Has("meat_dried", 3), "batch harvest did not return all finished meat")
            local dried = actor.components.inventory:FindItem(function(item) return item.prefab == "meat_dried" end)
            GLOBAL.assert(dried ~= nil and dried.components.perishable ~= nil and dried.components.perishable:IsPerishing(), "harvested meat did not resume normal perish timer")
            local refill = GLOBAL.SpawnPrefab("meat")
            GLOBAL.assert(rack.components.container:GiveItem(refill, 1) and rack.components.dryingrack.dryinginfo[refill] ~= nil,
                "an immediate refill must start drying on its own")
            local morsel_time
            for slot = 2, 3 do
                local morsel = GLOBAL.SpawnPrefab("smallmeat")
                morsel_time = morsel.components.dryable:GetDryTime()
                GLOBAL.assert(rack.components.container:GiveItem(morsel, slot), "mixed batch rejected a morsel")
            end
            rack.components.dryingrack:LongUpdate(morsel_time * 0.5 + 1)
            local full_actor = GLOBAL.CreateEntity()
            full_actor.entity:AddTransform()
            full_actor.entity:AddNetwork()
            full_actor.entity:SetPristine()
            full_actor:AddComponent("inventory")
            local full_inventory = full_actor.components.inventory
            full_inventory.maxslots = 1
            local held_log = GLOBAL.SpawnPrefab("log")
            local held_rocks = GLOBAL.SpawnPrefab("rocks")
            full_inventory:GiveItem(held_log)
            full_inventory:GiveItem(held_rocks)
            GLOBAL.assert(full_inventory:IsFull() and full_inventory:GetActiveItem() == held_rocks,
                "batch overflow test needs a full inventory and active slot")
            local finished_morsels, drop_counts = {}, {}
            for slot = 2, 3 do
                local morsel = rack.components.container:GetItemInSlot(slot)
                GLOBAL.assert(morsel ~= nil and morsel.prefab == "smallmeat_dried", "the small cuts should finish first")
                finished_morsels[#finished_morsels + 1] = morsel
                morsel:ListenForEvent("ondropped", function(item)
                    drop_counts[item] = (drop_counts[item] or 0) + 1
                end)
            end
            GLOBAL.assert(GLOBAL.ACTIONS.SVD_HARVEST_MEATRACK.fn({ doer = full_actor, target = rack }),
                "batch harvest failed with a full inventory")
            for _, morsel in ipairs(finished_morsels) do
                GLOBAL.assert(morsel:IsValid() and drop_counts[morsel] == 1 and not morsel:HasTag("INLIMBO")
                    and morsel.components.perishable:IsPerishing(), "overflow meat must drop exactly once and resume spoiling")
                morsel:Remove()
            end
            GLOBAL.assert(full_inventory:GetItemInSlot(1) == held_log and full_inventory:GetActiveItem() == held_rocks
                and rack.components.container:GetItemInSlot(1) == refill and rack.components.dryingrack.dryinginfo[refill] ~= nil,
                "batch harvest changed an occupied inventory slot or removed an unfinished cut")
            full_actor:Remove()
            rack:Remove()
            actor:Remove()
        end)
        if not ok then
            GLOBAL.print("SVD_TEST_FAIL " .. tostring(err))
        elseif territory_test_stone ~= nil then
            -- A real Deerclops leaves an empty off-season QA world on spawn.
            -- Use a persistent combat fixture with the same routing identity.
            local deerclops = CALM_DEERCLOPS and GLOBAL.SpawnPrefab("hound") or nil
            if deerclops ~= nil then
                deerclops.prefab = "deerclops"
                deerclops:AddTag("deerclops")
                deerclops:AddTag("epic")
                local x, y, z = territory_test_stone.Transform:GetWorldPosition()
                deerclops.Transform:SetPosition(x + 31, y, z)
            end
            GLOBAL.TheWorld:DoTaskInTime(.2, function()
                local marker_ok, marker_err = GLOBAL.pcall(function()
                    GLOBAL.assert(territory_test_stone:IsValid(), "territory test stone disappeared before marker check")
                    local x, _, z = territory_test_stone.Transform:GetWorldPosition()
                    if CALM_DEERCLOPS then
                        GLOBAL.assert(deerclops ~= nil and deerclops:IsValid(), "deerclops fixture failed to spawn")
                        local player = GLOBAL.CreateEntity()
                        player.entity:AddTransform(); player:AddTag("player")
                        player.Transform:SetPosition(x, 0, z)
                        deerclops.components.combat.target = player
                        clear_territory_aggressors(player)
                        local cleared = deerclops.components.combat.target == nil
                        deerclops:Remove(); player:Remove()
                        GLOBAL.assert(cleared, "deerclops pursuit survived while optional suppression was enabled")
                    end
                    local count = 0
                    for _, entity in pairs(GLOBAL.Ents) do
                        if entity:IsValid() and entity.prefab == "svd_territory_marker" then
                            local mx, _, mz = entity.Transform:GetWorldPosition()
                            local radius = GLOBAL.math.sqrt((mx - x) * (mx - x) + (mz - z) * (mz - z))
                            if GLOBAL.math.abs(radius - TERRITORY_RADIUS) < .1 then count = count + 1 end
                        end
                    end
                    GLOBAL.assert(count == 24, "territory boundary expected 24 markers; found " .. tostring(count))
                    territory_test_stone:Remove()
                    GLOBAL.TheWorld:DoTaskInTime(.1, function()
                        local remaining = 0
                        for _, entity in pairs(GLOBAL.Ents) do
                            if entity:IsValid() and entity.prefab == "svd_territory_marker" then remaining = remaining + 1 end
                        end
                        GLOBAL.assert(remaining == 0, "territory boundary markers remained after stone removal")
                        GLOBAL.print("SVD_TEST_PASS prefabs/recipes/planting/growth/fertilizer/drying/preservation/territory-markers")
                    end)
                end)
                if not marker_ok then
                    if territory_test_stone:IsValid() then territory_test_stone:Remove() end
                    GLOBAL.print("SVD_TEST_FAIL territory markers: " .. tostring(marker_err))
                end
            end)
        else
            GLOBAL.print("SVD_TEST_PASS prefabs/recipes/planting/growth/fertilizer/drying/preservation")
        end
    end)
end

modimport("railway.lua")
modimport("quest_events.lua")
modimport("turkey.lua")

modimport("power.lua")
modimport("lottery.lua")
modimport("material_fuel.lua")
modimport("crafting_order.lua")

