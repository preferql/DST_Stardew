local T = require("svd_locale").Text
-- Server-authoritative shared economy state. Prices are per full stack unless
-- an entry says otherwise; submitted quotes are copied into the pending ledger.
local function validint(n, lo, hi)
    return type(n) == "number" and n == math.floor(n) and n >= lo and n <= hi
end
local PRICE_CATALOG = require("svd_economy_prices")
local Guide = require("svdf_guide")
local Mainline = require("svd_mainline")
local Logistics = require("svd_logistics")
local Cargo = require("svdrail_cargo")
local MAX_COINS = 2147483647

local function account_id(actor)
    local id = type(actor) == "table" and actor.userid or actor
    return type(id) == "string" and id ~= "" and id or nil
end

local function coins(amount)
    return { reward = "coins", amount = amount }
end

local function item(prefab)
    return { reward = "item", item = prefab, amount = 1 }
end

local function requirement(prefab, required, alternative)
    return { prefab = prefab, required = required, alternative = alternative }
end

local function task(id, requirements, rewards)
    return { id = id, requirements = requirements, rewards = rewards }
end

local DAILY_TIERS = require("svd_daily_tasks")

local BASIC_FARM = item("svd_farm_basic_sketch")
local ADVANCED_FARM = item("svd_farm_advanced_sketch")
local ADVANCED_RACK = item("svd_meatrack_sketch")
local FIRST_SEASONAL = task("first_farm", { requirement("carrot", 5) }, { BASIC_FARM })
FIRST_SEASONAL.description = "收集5个胡萝卜并获得基础农场图纸。"
local SEASONAL_TASKS = {
    spring = {
        task("spring_carrot", { requirement("carrot", 40) }, { coins(100), BASIC_FARM }),
        task("spring_froglegs", { requirement("froglegs", 40) }, { coins(200), item("greengem") }),
        task("spring_feathers", { requirement("goose_feather", 20) }, { coins(100), ADVANCED_FARM }),
    },
    summer = {
        task("summer_cactus", { requirement("cactus_meat", 10), requirement("cactus_flower", 5) }, { coins(100), ADVANCED_RACK }),
        task("summer_scales", { requirement("dragon_scales", 2) }, { coins(100), ADVANCED_RACK }),
    },
    autumn = {
        task("autumn_acorn", { requirement("acorn", 40) }, { coins(100), BASIC_FARM }),
        task("autumn_fur", { requirement("bearger_fur", 1) }, { coins(100), ADVANCED_FARM }),
        task("autumn_log", { requirement("log", 100) }, { coins(200) }),
    },
    winter = {
        task("winter_pumpkin", { requirement("pumpkin", 40) }, { coins(500), ADVANCED_FARM }),
        task("winter_eye", { requirement("deerclops_eyeball", 1) }, { coins(100), ADVANCED_FARM }),
        task("winter_teeth", { requirement("houndstooth", 10) }, { coins(100), item("walrus_tusk") }),
    },
}

local function open_task(kind, definition)
    local quest = { kind = kind, id = definition.id, description = definition.description, repeat_event = definition.repeat_event,
        requirements = {}, rewards = definition.rewards, claimed = false }
    for index, entry in ipairs(definition.requirements) do
        quest.requirements[index] = {
            prefab = entry.prefab, alternative = entry.alternative, alternatives = entry.alternatives, event = entry.event, label = entry.label,
            required = entry.required, progress = 0, after_event = entry.after_event,
        }
    end
    return quest
end

local farmdaily = require("svdf_daily")
local function draw_daily(day, excluded, also_excluded, owner)
    local available, weight = {}, 0
    for _, tier in ipairs(DAILY_TIERS) do
        local choices = {}
        for _, definition in ipairs(tier.tasks) do
            if definition.id ~= excluded and definition.id ~= also_excluded then choices[#choices + 1] = definition end
        end
        if #choices > 0 then
            weight = weight + tier.weight
            available[#available + 1] = { choices = choices, cutoff = weight, rarity = tier.rarity }
        end
    end
    local roll = math.random() * weight
    for index, tier in ipairs(available) do
        if roll < tier.cutoff or index == #available then
            local quest = open_task("daily", farmdaily.roll(tier.choices[math.random(#tier.choices)],tier.rarity,excluded,also_excluded,owner))
            quest.rarity, quest.refresh_day = tier.rarity, day
            return quest
        end
    end
end

local function first_seasonal(season)
    local quest = open_task("seasonal", FIRST_SEASONAL)
    quest.season = season
    return quest
end

local function new_quests(day, season, owner)
    return { Mainline.Open(1, season), draw_daily(day,nil,nil,owner), first_seasonal(season), Guide.Open(1,season) }
end

local function season_of(inst)
    return inst.state ~= nil and inst.state.season or "autumn"
end

local Economy = Class(function(self, inst)
    self.inst = inst
    self.team_coins = 0
    self.personal_coins = {}
    self.personal_coins_enabled = false
    self.territory_cores = 0
    self.pending_sales = {}
    self.shipping_bins = {}
    self.next_sale_id = 1
    self.market_day = 0
    self.market_multiplier = 1
    self.quest_index = 1
    self.quest_accounts = {}
    self.pending_quest_items = {}
    self.merchant_builders = {}
    self.rod_claims = {}
    self.iridium_claims = {}
    self.quests = new_quests(0, season_of(inst))
    self.inst:WatchWorldState("cycles", function(_, cycles)
        if TheWorld.ismastersim then
            self:SettleSales()
            if self.bridge then return end
            self:FinishPeacefulDay()
            self:ReportIncome()
            self.market_day = math.max(0, cycles or self.market_day + 1)
            self.market_multiplier = self:GetDailyMultiplier(self.market_day)
            self:RefreshDaily(self.market_day)
            self.inst:PushEvent("svd_economy_dirty")
        end
    end)
    self.inst:WatchWorldState("season", function(_, season)
        if TheWorld.ismastersim and not self.bridge then self:RefreshSeasonal(season) end
    end)
end)

-- A deliberately small, explicit whitelist. Raw resources are priced per
-- submitted stack; gold uses a float quote and is rounded down at settlement.
Economy.PRICES = PRICE_CATALOG.prices
Economy.TUTORIAL_LOGS = Mainline.tutorial_logs

function Economy:GetDailyMultiplier(day)
    -- The nine-day cycle includes its rare peak in the average, so the long-run
    -- unrounded quote remains neutral against the merchant's fixed rate.
    if type(day) ~= "number" or day < 1 then return 1 end
    local cycle = { 0.65, 0.75, 0.85, 0.95, 1.05, 1.15, 1.25, 0.70, 1.65 }
    local index = (math.floor(day) - 1) % #cycle + 1
    return cycle[index]
end

function Economy:ClaimFirstMerchant(builder)
    local id = account_id(builder)
    local has_built = builder._svd_built_first_merchant or id ~= nil and self.merchant_builders[id]
    builder._svd_built_first_merchant = true
    if id ~= nil then self.merchant_builders[id] = true end
    return not has_built
end

function Economy:GetQuestState(actor)
    if not self.personal_coins_enabled then Guide.Sync(self,season_of(self.inst)); return self end
    local id = account_id(actor)
    if id == nil then return nil end
    if self.quest_accounts[id] == nil then
        self.quest_accounts[id] = {
            quest_index = 1,
            quests = new_quests(self.market_day, season_of(self.inst),id),
        }
    end
    Guide.Sync(self.quest_accounts[id],season_of(self.inst))
    return self.quest_accounts[id]
end

function Economy:GetQuests(actor)
    local state = self:GetQuestState(actor)
    return state ~= nil and state.quests or nil
end

local function refresh_daily(state, day, owner)
    if state.quests[2].refresh_day == day then return false end
    state.quests[2] = draw_daily(day,nil,nil,owner)
    if state.quest_index > Mainline.tutorial_count then
        state.quests[1] = draw_daily(day, state.quests[2].id,nil,owner)
    end
    return true
end

function Economy:RefreshDaily(day)
    if day <= 0 then return false end
    for id, state in pairs(self.quest_accounts) do refresh_daily(state, day,id) end
    return refresh_daily(self, day)
end

local function refresh_season(state, season)
    Guide.Sync(state,season)
    local changed = false
    local main = state.quests[1]
    if state.quest_index == Mainline.boss_index and main.season ~= season
        and main.requirements[1].progress == 0 and main.requirements[2].progress == 0 then
        state.quests[1] = Mainline.Open(Mainline.boss_index, season)
        changed = true
    end
    local current = state.quests[3]
    local pool = SEASONAL_TASKS[season]
    if pool == nil or (current.id == FIRST_SEASONAL.id and not current.claimed) or current.season == season then
        return changed
    end
    local quest = open_task("seasonal", pool[math.random(#pool)])
    quest.season = season
    state.quests[3] = quest
    return true
end

function Economy:RefreshSeasonal(season)
    local changed = refresh_season(self, season)
    for _, state in pairs(self.quest_accounts) do
        changed = refresh_season(state, season) or changed
    end
    if changed then self.inst:PushEvent("svd_economy_dirty") end
    return changed
end

Economy.REROLL_COSTS = { daily = 50 }

function Economy:RerollQuest(kind, actor)
    if not TheWorld.ismastersim or kind ~= "daily" then return false end
    local state = self:GetQuestState(actor)
    if state == nil then return false end
    local free = state.free_daily_day ~= self.market_day
    if not free and not self:SpendCoins(Economy.REROLL_COSTS.daily, actor) then return false, "coins" end
    state.free_daily_day = self.market_day
    local quests = state.quests
    quests[2] = draw_daily(self.market_day, quests[2].id,nil,self.personal_coins_enabled and account_id(actor) or nil)
    if state.quest_index > Mainline.tutorial_count then
        quests[1] = draw_daily(self.market_day, quests[1].id, quests[2].id,self.personal_coins_enabled and account_id(actor) or nil)
    end
    self.inst:PushEvent("svd_economy_dirty")
    return true, free
end

function Economy:GetQuestForItem(prefab, actor)
    if type(prefab) ~= "string" then return nil end
    local quests = self:GetQuests(actor)
    if quests == nil then return nil end
    local first_seasonal = quests[3].id == FIRST_SEASONAL.id and not quests[3].claimed
    -- Let the first five carrots unlock the farm even if a daily also requests carrots.
    for _, slot in ipairs(first_seasonal and { 1, 4, 3, 2 } or { 1, 4, 2, 3 }) do
        local quest = quests[slot]
        if not quest.claimed then
            for _, entry in ipairs(quest.requirements or { quest }) do
                local remaining = entry.required - entry.progress
                if remaining > 0 and (not entry.after_event or quest.requirements[1].progress > 0)
                    and (entry.prefab == prefab or entry.alternative == prefab
                    or entry.alternatives ~= nil and table.contains(entry.alternatives, prefab)) then
                    return slot, quest, remaining, entry
                end
            end
        end
    end
end

local function award_item(prefab, board, recipient)
    local reward = SpawnPrefab(prefab)
    if reward == nil then return end
    local inventory = type(recipient) == "table" and recipient.components ~= nil and recipient.components.inventory or nil
    local source = board or (type(recipient) == "table" and recipient or nil)
    if inventory ~= nil then
        inventory:GiveItem(reward, nil, source ~= nil and source.GetPosition ~= nil and source:GetPosition() or nil)
    elseif source ~= nil and source.Transform ~= nil then
        reward.Transform:SetPosition(source.Transform:GetWorldPosition())
    end
end

function Economy:DeliverQuestItems(player)
    local id = account_id(player)
    local pending = id ~= nil and self.pending_quest_items[id] or nil
    if pending == nil or player.components.inventory == nil then return end
    self.pending_quest_items[id] = nil
    for _, prefab in ipairs(pending) do award_item(prefab, nil, player) end
end

function Economy:AdvanceQuest(state, slot, quest, entry, count, board, recipient)
    local rewards = quest.rewards or { quest }
    if self.personal_coins_enabled and account_id(recipient) == nil then
        for _, reward in ipairs(rewards) do
            if reward.reward == "coins" then return false end
        end
    end
    count = math.min(count, entry.required - entry.progress)
    if count <= 0 then return false end
    entry.progress = entry.progress + count
    local completed = true
    for _, needed in ipairs(quest.requirements or { quest }) do
        if needed.progress < needed.required then completed = false; break end
    end
    if completed then
        quest.claimed = true
        if quest.id == FIRST_SEASONAL.id then
            quest.season = season_of(self.inst)
        end
        if quest.rewards ~= nil then
            local player = recipient
            if type(recipient) == "string" then
                player = nil
                for _, online in ipairs(AllPlayers or {}) do
                    if online.userid == recipient then player = online; break end
                end
            end
            for _, reward in ipairs(rewards) do
                if reward.reward == "coins" then
                    self:AddCoins(reward.amount, recipient)
                    state.quest_income=(state.quest_income or 0)+reward.amount
                else
                    local id = account_id(recipient)
                    local deliver_to_inventory = quest.kind=="farm" or quest.kind=="daily" or quest.id == "main_3" or quest.id == "main_9"
                    local mail = deliver_to_inventory and player == nil and id ~= nil
                    if mail then self.pending_quest_items[id] = self.pending_quest_items[id] or {} end
                    for _ = 1, reward.amount or 1 do
                        if mail then
                            table.insert(self.pending_quest_items[id], reward.item)
                        else
                            local drop_point = board
                            if deliver_to_inventory and player ~= nil then drop_point = player end
                            award_item(reward.item, drop_point, player)
                        end
                    end
                end
            end
        elseif quest.reward == "core" then
            self:CreditTerritoryCores(quest.amount)
            local core = SpawnPrefab("svd_territory_core")
            local given = core ~= nil and self.personal_coins_enabled and recipient ~= nil and recipient.components ~= nil
                and recipient.components.inventory ~= nil and recipient.components.inventory:GiveItem(core)
            if core ~= nil and not given and board ~= nil then
                local x, y, z = board.Transform:GetWorldPosition()
                core.Transform:SetPosition(x + .8, y, z)
            end
        elseif quest.reward == "coins" then
            self:AddCoins(quest.amount, recipient)
            state.quest_income=(state.quest_income or 0)+quest.amount
        elseif quest.reward == "item" and (quest.item == "svd_wanderer_stall_permit" or quest.item == "svd_wanderer_unlock_stone") then
            for _ = 1, math.max(1, math.min(quest.amount or 1, 10)) do
                local reward = SpawnPrefab(quest.item)
                local given = reward ~= nil and recipient ~= nil and recipient.components ~= nil and recipient.components.inventory ~= nil
                    and recipient.components.inventory:GiveItem(reward)
                if reward ~= nil and not given then
                    local x, y, z = 0, 0, 0
                    if board ~= nil then x, y, z = board.Transform:GetWorldPosition() end
                    reward.Transform:SetPosition(x, y, z)
                end
            end
        elseif quest.reward == "blueprint" and type(quest.recipe) == "string" then
            local sketch_prefab = quest.recipe == "svd_farm_basic" and "svd_farm_basic_sketch"
                or quest.recipe == "svd_farm" and "svd_farm_advanced_sketch"
                or quest.recipe == "svd_wanderer_stall" and "svd_wanderer_stall_sketch"
                or nil
            for _ = 1, math.max(1, math.min(quest.amount or 1, 10)) do
                local blueprint = SpawnPrefab(sketch_prefab or "blueprint")
                if blueprint ~= nil then
                    if sketch_prefab == nil then
                        blueprint.recipetouse = quest.recipe
                        if blueprint.components.teacher ~= nil then blueprint.components.teacher:SetRecipe(quest.recipe) end
                    end
                    if sketch_prefab == nil and blueprint.components.named ~= nil then
                        local recipe_name = STRINGS.NAMES[string.upper(quest.recipe)] or quest.recipe
                        blueprint.components.named:SetName(recipe_name .. " " .. (STRINGS.NAMES.BLUEPRINT or T("蓝图")))
                    end
                    local given = recipient ~= nil and recipient.components ~= nil and recipient.components.inventory ~= nil
                        and recipient.components.inventory:GiveItem(blueprint)
                    if not given then
                        local x, y, z = 0, 0, 0
                        if board ~= nil then x, y, z = board.Transform:GetWorldPosition() end
                        blueprint.Transform:SetPosition(x, y, z)
                    end
                end
            end
        end
        if slot == 4 then
            if quest.step==4 then state.keg_voucher_given=true end
            Guide.Sync(state,season_of(self.inst))
        end
        if slot == 1 and quest.kind == "main" then
            state.quest_index = Mainline.Next(state.quest_index)
            state.quests[1] = state.quest_index <= Mainline.tutorial_count
                and Mainline.Open(state.quest_index, season_of(self.inst))
                or draw_daily(self.market_day, state.quests[2].id,nil,self.personal_coins_enabled and account_id(recipient) or nil)
            local next_quest = state.quests[1]
            local built = state.built or {}
            if next_quest.kind == "main" then
                for _, needed in ipairs(next_quest.requirements) do
                    if built[needed.event] then
                        if needed.event == "build:svd_shipping_bin" then
                            next_quest.links = {}
                            for i, position in ipairs(built[needed.event]) do next_quest.links[i] = position end
                            needed.progress = needed.required
                        else
                            self:AdvanceQuest(state, 1, next_quest, needed, needed.required, board, recipient)
                        end
                    end
                end
            end
            self:SyncShippingQuest(state, board, recipient)
            if state.quests[1].id == "main_5" and type(recipient) == "table"
                and recipient.components ~= nil and recipient.components.talker ~= nil then
                require("svd_notice").Send(recipient, "merchant_tip")
            end
        end
    end
    self.inst:PushEvent("svd_economy_dirty")
    return true, slot, quest.claimed, count
end

function Economy:ContributeQuest(prefab, count, board, recipient)
    if not TheWorld.ismastersim or not validint(count, 1, 999) then return false end
    local slot, quest, _, entry = self:GetQuestForItem(prefab, recipient)
    if slot == nil then return false end
    return self:AdvanceQuest(self:GetQuestState(recipient), slot, quest, entry, count, board, recipient)
end

local function target_position(target)
    if target == nil or not target:IsValid() then return nil end
    local x, _, z = target.Transform:GetWorldPosition()
    return { x = x, z = z, shard = target.svd_shard }
end

local function matches_position(saved, target)
    local current = target_position(target)
    return saved ~= nil and current ~= nil
        and saved.shard == current.shard and (saved.x-current.x)^2 + (saved.z-current.z)^2 < .01
end

local function try_main_event(self, state, actor, event, target)
    local quest = state.quests[1]
    if quest.kind ~= "main" then return false end
    if event == "hound_wave" and state.quest_index == Mainline.hounds_index then
        local entry = quest.requirements[1]
        return self:AdvanceQuest(state, 1, quest, entry, entry.required - entry.progress, target, actor)
    end
    for _, entry in ipairs(quest.requirements or {}) do
        if entry.event == event then
            if event == "build:svd_shipping_bin" then
                local location = target_position(target)
                if location == nil then return false end
                quest.links = quest.links or {}
                for _, existing in ipairs(quest.links) do
                    if matches_position(existing, target) then return false end
                end
                quest.links[#quest.links+1] = location
                if entry.progress >= entry.required then return true end
            elseif event == "buy_merchant" and quest.requirements[1].progress < quest.requirements[1].required then
                return false
            elseif event == "logs_sold" then
                local linked = false
                for _, location in ipairs(quest.links or {}) do
                    if matches_position(location, target) then linked = true; break end
                end
                if not linked then return false end
            end
            return self:AdvanceQuest(state, 1, quest, entry, 1, target, actor)
        end
    end
    return false
end

function Economy:RecordQuestEvent(actor, event, target)
    local state = self:GetQuestState(actor)
    if state == nil then return false end
    if Mainline.build_events[event] then
        state.built = state.built or {}
        if event == "build:svd_shipping_bin" then
            local position = target_position(target)
            if position ~= nil then
                local bins = state.built[event] or {}
                state.built[event] = bins
                local known = false
                for _, old in ipairs(bins) do
                    if matches_position(old, target) then known = true; break end
                end
                if not known then bins[#bins + 1] = position end
            end
        else
            state.built[event] = true
        end
    end

    -- Take the slots present before the event. Completing the mainline can open
    -- a new daily in its place, and that daily starts with the next action.
    local first, second = state.quests[1], state.quests[2]
    local matched = try_main_event(self, state, actor, event, target)
    local side=state.quests[4]
    if side and not side.claimed and side.requirements[1].event == event and event then
        matched=self:AdvanceQuest(state,4,side,side.requirements[1],1,target,actor) or matched
    end
    for slot, quest in ipairs({ first, second }) do
        if quest.kind == "daily" and not quest.claimed then
            if quest.repeat_event == event then
                if self:AddCoins(quest.rewards[1].amount, actor) then
                    state.quest_income=(state.quest_income or 0)+quest.rewards[1].amount
                    quest.payout_count = (quest.payout_count or 0) + 1
                    matched = true
                end
            else
                for _, entry in ipairs(quest.requirements or {}) do
                    if entry.event == event then
                        matched = self:AdvanceQuest(state, slot, quest, entry, 1, target, actor) or matched
                    end
                end
            end
        end
    end
    return matched
end

-- These account milestones run independently of main quest #19. Delivery at
-- the board also covers old saves and offline sellers, without spawning at (0,0,0).
-- Team and personal wallets record disjoint sales. Sum both even across mode changes.
function Economy:RodSales()
    local total=self.shipping_coins or 0
    for _,state in pairs(self.quest_accounts) do
        total=total+(state.shipping_coins or 0)
        if total>=3000 then break end
    end
    return math.min(3000,total)
end

local function award_once(viewer,ledger,id,prefab)
    if not id or ledger[id] then return false end
    local item=SpawnPrefab(prefab)
    if not item then return false end
    ledger[id]=true
    local pos=viewer:GetPosition()
    if not viewer.components.inventory:GiveItem(item,nil,pos) and item:IsValid() and not item.components.inventoryitem:GetGrandOwner() then
        item.Transform:SetPosition(pos:Get())
    end
    require("svd_notice").Send(viewer, "plan", prefab)
    return true
end

function Economy:ClaimIridium(viewer)
    if not TheWorld.ismastersim or not viewer or not viewer.components.inventory or viewer:HasTag("playerghost") then return false end
    local skill=viewer.components.svd_farming
    if not skill or skill:Snapshot().level<9 then return false end
    return award_once(viewer,self.iridium_claims,account_id(viewer),"svd_sprinkler3_sketch")
end

function Economy:ClaimFarmMilestones(viewer)
    if not TheWorld.ismastersim or not viewer or not viewer.components.inventory or not account_id(viewer) then return end
    local state=self:GetQuestState(viewer)
    if not state then return end
    local side=state.quests[4]
    if side and side.step==5 and not side.claimed then
        award_once(viewer,state,"keg_voucher_given","svd_keg_voucher")
    end
    if self:RodSales()>=3000 then
        award_once(viewer,self.rod_claims,account_id(viewer),"svd_rod_sketch")
    end
end

function Economy:SyncShippingQuest(state, target, actor)
    if state.quest_index ~= Mainline.shipping_total_index then return end
    local quest = state.quests[1]
    local entry = quest.requirements[1]
    local progress = math.min(state.shipping_coins or 0, entry.required)
    if progress <= entry.progress then return end
    if type(actor) == "string" then
        for _, player in ipairs(AllPlayers or {}) do
            if player.userid == actor then actor = player; break end
        end
    end
    self:AdvanceQuest(state, 1, quest, entry, progress - entry.progress, target, actor)
end

function Economy:RecordShippingRevenue(owner, amount, target)
    local state = self:GetQuestState(owner)
    if state == nil then return end
    state.shipping_coins = math.min(MAX_COINS, (state.shipping_coins or 0) + amount)
    self:SyncShippingQuest(state, target, owner)
end

function Economy:RecordDisruptiveAction(actor)
    local state = self:GetQuestState(actor)
    if state ~= nil then state.disrupted_day = self.market_day end
end

function Economy:FinishPeacefulDay()
    if self.personal_coins_enabled then
        for _, player in ipairs(AllPlayers or {}) do
            local id = account_id(player)
            local state = id ~= nil and self.quest_accounts[id] or nil
            if state ~= nil and state.disrupted_day ~= self.market_day then
                self:RecordQuestEvent(player, "peaceful_dawn")
            end
        end
    elseif self.disrupted_day ~= self.market_day and #(AllPlayers or {}) > 0 then
        self:RecordQuestEvent(AllPlayers[1], "peaceful_dawn")
    end
end

function Economy:GetCoins(actor)
    if not self.personal_coins_enabled then return self.team_coins end
    local id = account_id(actor)
    return id ~= nil and self.personal_coins[id] or 0
end

function Economy:GetCoinLabel()
    return self.personal_coins_enabled and T("个人金币") or T("团队金币")
end

function Economy:SyncCoins(player)
    local classified = player.player_classified
    if classified == nil or classified._svd_coin_balance == nil
        or self.personal_coins_enabled and account_id(player) == nil then return false end
    classified._svd_coin_balance:set(self:GetCoins(player))
    return true
end

function Economy:SetCoins(actor, balance)
    if self.personal_coins_enabled then
        local id = account_id(actor)
        if id == nil then return false end
        self.personal_coins[id] = balance
    else
        self.team_coins = balance
    end
    for _, player in ipairs(AllPlayers or {}) do
        if not self.personal_coins_enabled or player.userid == account_id(actor) then
            self:SyncCoins(player)
        end
    end
    return true
end

function Economy:AddCoins(amount, actor)
    if not TheWorld.ismastersim or not validint(amount, 0, MAX_COINS) then return false end
    return self:SetCoins(actor, math.min(MAX_COINS, self:GetCoins(actor) + amount))
end

function Economy:SpendCoins(amount, actor)
    if not TheWorld.ismastersim or not validint(amount, 0, MAX_COINS) then return false end
    local balance = self:GetCoins(actor)
    if balance < amount then return false end
    return self:SetCoins(actor, balance - amount)
end

function Economy:CreditTerritoryCores(amount)
    if not TheWorld.ismastersim or not validint(amount, 1, 1000000) then return false end
    self.territory_cores = math.min(1000000, self.territory_cores + amount)
    return true
end

function Economy:ConsumeTerritoryCore()
    if not TheWorld.ismastersim or self.territory_cores < 1 then return false end
    self.territory_cores = self.territory_cores - 1
    return true
end

function Economy:QueueSale(prefab, stacksize, unitprice, multiplier, per_stack)
    if not TheWorld.ismastersim or type(prefab) ~= "string" or prefab == "" then return false end
    if not validint(stacksize, 1, 999) or type(unitprice) ~= "number" or unitprice < 0 then return false end
    multiplier = type(multiplier) == "number" and multiplier or self.market_multiplier
    if multiplier <= 0 or multiplier > 4 then return false end
    local quoted = math.floor(unitprice * multiplier * (per_stack and 1 or stacksize))
    local sale = { id = self.next_sale_id, prefab = prefab, stacksize = stacksize, coins = quoted, settled = false }
    self.next_sale_id = self.next_sale_id + 1
    self.pending_sales[#self.pending_sales + 1] = sale
    return sale.id, quoted
end

function Economy:GetPrice(prefab, item)
    local entry = PRICE_CATALOG.GetPrice(prefab, item)
    return entry, entry
end

local protected_until={svd_territory_core=2,svd_wanderer_stall_permit=5,
    svd_wanderer_stall_sketch=5,svd_wanderer_unlock_stone=6}
local function protected(state,key)
    return state and protected_until[key] and state.quest_index<=protected_until[key]
end

function Economy:ReportIncome()
    local function reset(s)
        s.sale_income,s.quest_income=nil,nil
    end
    for _,p in ipairs(AllPlayers or {}) do
        local s=self:GetQuestState(p)
        if s and p.components.talker and (s.sale_income or s.quest_income) then
            require("svd_notice").Send(p, "income", require("json").encode({s.sale_income or 0,s.quest_income or 0,s.credit or 0}))
            if s~=self then reset(s) end
        end
    end
    if not self.personal_coins_enabled then reset(self) end
end

local function credit(state,whole,fraction)
    local sum=(state.credit or 0)+fraction
    local extra=math.floor(sum+1e-9)
    state.credit=math.max(0,sum-extra)
    return whole+extra
end

local function quote_sale(economy, prefab, stacksize, item, owner_id)
    local entry = economy:GetPrice(prefab, item)
    if entry == nil or not validint(stacksize, 1, 9999) then return end
    if economy.personal_coins_enabled and account_id(owner_id) == nil then return end
    if protected_until[prefab] and protected(economy:GetQuestState(owner_id),prefab) then return end
    local exact=stacksize * entry.coins / entry.quantity
    local coins=math.floor(exact+1e-9)
    if coins>=1 then return coins, math.max(0,exact-coins) end
end

function Economy:SubmitSale(prefab, stacksize, item, owner_id)
    local coins,fraction = quote_sale(self, prefab, stacksize, item, owner_id)
    if coins == nil then return false end
    coins=credit(self:GetQuestState(owner_id),coins,fraction)
    local sale = { id = self.next_sale_id, prefab = prefab, stacksize = stacksize, coins = coins, settled = false, owner_id = owner_id }
    self.next_sale_id = self.next_sale_id + 1
    self.pending_sales[#self.pending_sales + 1] = sale
    return sale.id, coins
end

function Economy:RegisterShippingBin(bin)
    if bin ~= nil and bin:IsValid() then self.shipping_bins[bin] = true end
end

function Economy:UnregisterShippingBin(bin)
    self.shipping_bins[bin] = nil
end

local function shipping_groups(economy, container)
    local grouped = {}
    for _, entry in ipairs(Cargo.Manifest(container)) do
        local item = entry.item
        local price = economy:GetPrice(item.prefab, item)
        local key = item.prefab
        local group = grouped[key] or {
            prefab = key, count = 0, tag_item = item, price = price,
            harvested_pipeline = 0, stocked_pipeline = 0, direct_turkey = 0,
        }
        group.count = group.count + Logistics.Size(item)
        if item._svd_logistics ~= nil then
            local marks = Logistics.Get(item)
            group.harvested_pipeline = group.harvested_pipeline + marks[Logistics.DELIVERED]
            group.stocked_pipeline = group.stocked_pipeline + marks[Logistics.STOCK_DELIVERED]
            group.direct_turkey = group.direct_turkey + marks[Logistics.DIRECT_TURKEY] + marks[Logistics.STOCK_DIRECT_TURKEY]
        end
        grouped[key] = group
    end
    return grouped
end

local function meets_shipping_minimum(group, count)
    return group.price ~= nil and count * group.price.coins + 1e-9 >= group.price.quantity
end

local function completes_pipeline(group)
    return group.harvested_pipeline > 0
        and meets_shipping_minimum(group, group.harvested_pipeline + group.stocked_pipeline)
end

function Economy:GetPipelineTip(actor)
    local arrived = false
    for bin in pairs(self.shipping_bins) do
        if bin:IsValid() and bin.components.container ~= nil
            and (not self.personal_coins_enabled or bin._svd_owner_id == account_id(actor)) then
            for _, group in pairs(shipping_groups(self, bin.components.container)) do
                if group.harvested_pipeline > 0 then
                    if completes_pipeline(group) then
                        return bin._svd_sell_immediately and "货物已进入高级收购箱，即将结算。"
                            or "货物已进入收购箱，等待次日结算。"
                    end
                    if group.price ~= nil then arrived = true end
                end
            end
        end
    end
    return arrived and "经自动运输的同类货物还不足1金币，可以手动给祭坛补货再运输。" or Mainline.logistics_tip
end

function Economy:PreviewBin(bin)
    local s=self:GetQuestState(bin._svd_owner_id)
    if not s then return end
    local sum,held,locked=0,0,false
    for k,g in pairs(shipping_groups(self,bin.components.container)) do
        local n,f=quote_sale(self,k,g.count,g.tag_item,bin._svd_owner_id)
        if n then sum=sum+n+f
        elseif protected(s,k) then locked=true
        elseif g.price then held=held+1 end
    end
    local msg=string.format(T("预计 %d 金，已有余款 %.3f","Est. %d | Credit %.3f"),math.floor(sum+(s.credit or 0)+1e-9),s.credit or 0)
    if held>0 then msg=msg..string.format(T("\n%d 类未满 1 金，留箱","\n%d types under 1 coin stay"),held) end
    if locked then msg=msg..T("\n主线所需物品暂不出售","\nQuest items held") end
    return msg
end

local function sell_shipping_bin(economy, bin, immediate)
    if bin == nil or not bin:IsValid() or bin.components.container == nil then return end
    local container, owner = bin.components.container, bin._svd_owner_id
    if economy.bridge and not container:IsEmpty() then
        if economy.personal_coins_enabled and not account_id(owner) then return end
        if not economy.bridge:available() or not economy:GetQuestState(owner) then
            if not immediate then economy.bridge.dawn=true end
            return
        end
    end
    local pipeline, total = false, 0
    for key, group in pairs(shipping_groups(economy, container)) do
        local coins,fraction = quote_sale(economy, group.prefab, group.count, group.tag_item, owner)
        if coins ~= nil then
            if economy.bridge then coins=coins+fraction
            elseif immediate then coins=credit(economy:GetQuestState(owner),coins,fraction)
            else
                local _,paid=economy:SubmitSale(group.prefab,group.count,group.tag_item,owner)
                coins=paid
            end
            for slot = 1, container:GetNumSlots() do
                local item = container:GetItemInSlot(slot)
                if item ~= nil and item.prefab == key then
                    local removed = container:RemoveItem(item, true)
                    if removed ~= nil then removed:Remove() end
                end
            end
            total = total + coins
            pipeline = pipeline or completes_pipeline(group)
            if meets_shipping_minimum(group, group.direct_turkey) then
                economy:RecordQuestEvent(owner, "turkey_altar_sale", bin)
            end
            if key == "log" and group.count >= economy.TUTORIAL_LOGS then
                economy:RecordQuestEvent(owner, "logs_sold", bin)
            end
        end
    end
    return total, pipeline
end

function Economy:SellShippingBinNow(bin)
    if not TheWorld.ismastersim or not self.shipping_bins[bin] or not bin._svd_sell_immediately then return 0 end
    local total, pipeline = sell_shipping_bin(self, bin, true)
    if (total or 0) > 0 then
        if self.bridge then
            if pipeline then self:RecordQuestEvent(bin._svd_owner_id,"pipeline_sale",bin) end
            self.bridge:push("sale",bin._svd_owner_id,total)
            return total
        end
        self:AddCoins(total, bin._svd_owner_id)
        local s=self:GetQuestState(bin._svd_owner_id)
        s.sale_income=(s.sale_income or 0)+total
        if pipeline then self:RecordQuestEvent(bin._svd_owner_id, "pipeline_sale", bin) end
        self:RecordShippingRevenue(bin._svd_owner_id, total, bin)
    end
    return total or 0
end

-- Older v8 saves retained every paid quote. Keep only open quotes, in order.
local function unpaid_sales(sales)
    local open = {}
    for _, sale in ipairs(sales) do
        if not sale.settled then open[#open + 1] = sale end
    end
    return open
end

function Economy:SettleSales()
    if not TheWorld.ismastersim then return false end
    local pipeline_bins = {}
    local shipping_revenue = {}
    for bin in pairs(self.shipping_bins) do
        if not bin._svd_sell_immediately then
            local amount, pipeline = sell_shipping_bin(self, bin, false)
            if pipeline then pipeline_bins[bin] = true end
            if (amount or 0) > 0 then shipping_revenue[bin] = amount end
        end
    end
    local total = 0
    if self.bridge then
        for bin in pairs(pipeline_bins) do self:RecordQuestEvent(bin._svd_owner_id,"pipeline_sale",bin) end
        for bin,amount in pairs(shipping_revenue) do
            self.bridge:push("sale",bin._svd_owner_id,amount)
            total=total+amount
        end
        return total
    end
    -- A listener can queue a new quote during payment. Leave it for next dawn.
    local batch = self.pending_sales
    for index = 1, #batch do
        local sale = batch[index]
        if not sale.settled then
            sale.settled = true
            if self.personal_coins_enabled and account_id(sale.owner_id) == nil then
                -- Already accepted legacy quotes belonged to the former team wallet.
                self.team_coins = math.min(MAX_COINS, self.team_coins + sale.coins)
            else
                self:AddCoins(sale.coins, sale.owner_id)
                local s=self:GetQuestState(sale.owner_id)
                s.sale_income=(s.sale_income or 0)+sale.coins
            end
            total = total + sale.coins
        end
    end
    self.pending_sales = unpaid_sales(batch)
    for bin in pairs(pipeline_bins) do self:RecordQuestEvent(bin._svd_owner_id, "pipeline_sale", bin) end
    for bin, amount in pairs(shipping_revenue) do self:RecordShippingRevenue(bin._svd_owner_id, amount, bin) end
    if total > 0 then self.inst:PushEvent("svd_economy_dirty") end
    return total
end

function Economy:OnSave()
    return {
        version = 8,
        free_daily_day=self.free_daily_day,credit=self.credit,quest_income=self.quest_income,sale_income=self.sale_income,guide_hint=self.guide_hint,
        team_coins = self.team_coins,
        personal_coins = self.personal_coins,
        territory_cores = self.territory_cores,
        pending_sales = unpaid_sales(self.pending_sales),
        next_sale_id = self.next_sale_id,
        market_day = self.market_day,
        market_multiplier = self.market_multiplier,
        quest_index = self.quest_index,
        built = self.built,
        shipping_coins = self.shipping_coins,
        rod_claims=self.rod_claims, iridium_claims=self.iridium_claims, keg_voucher_given=self.keg_voucher_given,
        disrupted_day = self.disrupted_day,
        quest_accounts = self.quest_accounts,
        pending_quest_items = self.pending_quest_items,
        merchant_builders = self.merchant_builders,
        quests = self.quests,
    }
end

function Economy:OnLoad(data)
    if data == nil or data.version ~= 8 then return end
    if validint(data.team_coins, 0, MAX_COINS) then self.team_coins = data.team_coins end
    if type(data.personal_coins) == "table" then self.personal_coins = data.personal_coins end
    if validint(data.territory_cores, 0, 1000000) then self.territory_cores = data.territory_cores end
    if type(data.pending_sales) == "table" then self.pending_sales = unpaid_sales(data.pending_sales) end
    if validint(data.next_sale_id, 1, MAX_COINS) then self.next_sale_id = data.next_sale_id end
    if validint(data.market_day, 0, MAX_COINS) then self.market_day = data.market_day end
    if type(data.market_multiplier) == "number" and data.market_multiplier >= 0.5 and data.market_multiplier <= 4 then
        self.market_multiplier = data.market_multiplier
    end
    if type(data.merchant_builders) == "table" then self.merchant_builders = data.merchant_builders end
    if type(data.quest_accounts) == "table" then self.quest_accounts = data.quest_accounts end
    if type(data.pending_quest_items) == "table" then self.pending_quest_items = data.pending_quest_items end
    if validint(data.quest_index, 1, Mainline.tutorial_count + 1) and type(data.quests) == "table" then
        self.quest_index, self.quests = data.quest_index, data.quests
    end
    self.free_daily_day,self.credit,self.guide_hint=data.free_daily_day,data.credit,data.guide_hint
    self.quest_income,self.sale_income=data.quest_income,data.sale_income
    self.disrupted_day = data.disrupted_day
    if type(data.built) == "table" then self.built = data.built end
    self.rod_claims=type(data.rod_claims)=="table" and data.rod_claims or {}
    self.iridium_claims=type(data.iridium_claims)=="table" and data.iridium_claims or {}
    -- 0.4.16 stored no recipient for shared rewards. Only migrate attributable claims.
    if not data.rod_claims then
        for id,state in pairs(self.quest_accounts) do
            if state.rod_sketch_given then self.rod_claims[id]=true end
        end
    end
    self.keg_voucher_given=data.keg_voucher_given==true
    if validint(data.shipping_coins, 0, MAX_COINS) then self.shipping_coins = data.shipping_coins end
    -- Old test worlds may contain removed produce in saved daily orders.
    local catalog=require("svdf_data").by
    local function retired(id)
        if type(id)~="string" or not id:match("^svdf_") then return false end
        local base=id:gsub("_big$",""):gsub("_cooked$","")
        return not catalog[base]
    end
    for _,items in pairs(self.pending_quest_items) do
        for i,id in ipairs(items) do if retired(id) then items[i]="svdf_parsnip_seeds" end end
    end
    local function extend(state,owner)
        Guide.Sync(state,season_of(self.inst))
        for slot=1,2 do
            local q=state.quests[slot]
            if q and q.kind=="daily" then
                farmdaily.migrate(q)
                local invalid=false
                for _,entry in ipairs(q.requirements or {}) do
                    local a=entry.alternatives or {}
                    for i=#a,1,-1 do if retired(a[i]) then table.remove(a,i) end end
                    if retired(entry.prefab) then
                        if a[1] then entry.prefab=a[1] else invalid=true end
                    end
                end
                for _,reward in ipairs(q.rewards or {}) do
                    if retired(reward.item) then reward.item="svdf_parsnip_seeds" end
                end
                if invalid and not q.claimed then
                    state.quests[slot]=draw_daily(self.market_day,q.id,state.quests[3-slot].id,owner)
                end
            end
        end
        local quest = state.quests[1]
        if state.quest_index == 18 and quest.kind == "daily" then
            state.quests[1] = Mainline.Open(18, season_of(self.inst))
        elseif (quest.id == "main_10" and quest.requirements[1].event ~= "turkey_altar_sale")
            or (quest.id == "main_11" and quest.requirements[1].event ~= "craft:svdrail_track_tool") then
            state.quests[1] = Mainline.Open(state.quest_index, season_of(self.inst))
            if state.quest_index == 11 and state.built ~= nil and state.built["craft:svdrail_track_tool"] then
                state.quests[1].requirements[1].progress = 1
            end
        elseif quest.kind == "main" and quest.id == "main_" .. state.quest_index then
            local updated = Mainline.Open(state.quest_index, quest.season or season_of(self.inst))
            local current_first, updated_first = (quest.requirements or {})[1], updated.requirements[1]
            if state.quest_index >= 16 and (current_first == nil or current_first.event ~= updated_first.event
                or current_first.prefab ~= updated_first.prefab) then
                state.quests[1] = updated
            else
                quest.description, quest.rewards = updated.description, updated.rewards
                if quest.id == "main_2" and quest.requirements[3] == nil then
                    quest.requirements[3] = updated.requirements[3]
                end
            end
        end
    end
    extend(self)
    for id, state in pairs(self.quest_accounts) do extend(state,id) end
end

return Economy

