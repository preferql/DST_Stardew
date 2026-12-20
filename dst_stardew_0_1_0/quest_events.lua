local T = require("svd_locale").Text
local Logistics = require("svd_logistics")
local Daily = require("svdf_daily")
local QuestDisplay = require("svd_quest_display")
local BERRY_BUSHES = { berrybush = true, berrybush2 = true, berrybush_juicy = true }

local function economy()
    return TheWorld ~= nil and TheWorld.ismastersim and TheWorld.components.svd_economy or nil
end

local scroll = "svd_quest_scroll"
local scroll_atlas = "images/svd_quest_scroll_icon.xml"
local scroll_image = "svd_quest_scroll.tex"
table.insert(PrefabFiles, scroll)
table.insert(Assets, Asset("ATLAS", scroll_atlas))
table.insert(Assets, Asset("IMAGE", "images/svd_quest_scroll_icon.tex"))
RegisterInventoryItemAtlas(scroll_atlas, scroll_image)
STRINGS.NAMES.SVD_QUEST_SCROLL = T("任务卷轴")
STRINGS.RECIPE_DESC.SVD_QUEST_SCROLL = T("实时查看任务进度，提交任务物品请在任务板提交")
AddRecipe2(scroll, { Ingredient("log", 1) }, TECH.NONE, { atlas = scroll_atlas, image = scroll_image }, { "TOOLS" })

local read_scroll = AddAction("SVD_READ_QUEST_SCROLL", T("检查"), function(act)
    local item, reader = act.invobject or act.target, act.doer
    local invitem = item ~= nil and item.prefab == scroll and item.components.inventoryitem or nil
    local ledger = economy()
    if invitem == nil or ledger == nil or reader == nil or reader:HasTag("playerghost")
        or invitem:GetGrandOwner() ~= reader or reader.components.talker == nil then return false end
    local snapshot = QuestDisplay.GetSnapshot(ledger, reader)
    local page = (reader._svd_scroll_page or 0) % 4 + 1
    reader._svd_scroll_page = page
    require("svd_notice").Send(reader, "scroll", require("json").encode(snapshot), page)
    return true
end)
read_scroll.rmb = true
AddStategraphActionHandler("wilson", ActionHandler(read_scroll, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(read_scroll, "doshortaction"))
AddComponentAction("INVENTORY", "inventoryitem", function(inst, doer, actions, right)
    -- DST stores just one inventoryitem handler per mod and action type.
    if right == false or doer:HasTag("playerghost") then return end
    if inst.prefab == scroll then
        actions[#actions + 1] = read_scroll
    elseif inst.prefab == "svd_keg_voucher" then
        actions[#actions + 1] = GLOBAL.ACTIONS.SVD_REDEEM_KEG
    end
end)

local function record(player, event, target)
    local ledger = economy()
    if ledger ~= nil and player ~= nil and player:HasTag("player") then
        ledger:RecordQuestEvent(player, event, target)
    end
end

AddPlayerPostInit(function(player)
    if not TheWorld.ismastersim then return end
    player:ListenForEvent("builditem", function(actor, data)
        if data ~= nil and data.item ~= nil and data.item.prefab == "svdrail_track_tool" then
            record(actor, "craft:svdrail_track_tool", data.item)
        end
    end)
    player:ListenForEvent("picksomething", function(actor, data)
        local target = data ~= nil and data.object or nil
        if target == nil then return end
        if target.prefab == "grass" then
            record(actor, "pick_grass", target)
        elseif BERRY_BUSHES[target.prefab] then
            record(actor, "pick_berry", target)
        end
    end)
    player:ListenForEvent("working", function(actor, data)
        local target = data ~= nil and data.target or nil
        local workable = target ~= nil and target.components.workable or nil
        if workable == nil then return end
        local action = workable:GetWorkAction()
        local ledger = economy()
        if ledger ~= nil and (action == ACTIONS.CHOP or action == ACTIONS.MINE) then
            ledger:RecordDisruptiveAction(actor)
        end
    end)
    player:ListenForEvent("finishedwork", function(actor, data)
        local target = data ~= nil and data.target or nil
        local ledger = economy()
        if target == nil or ledger == nil then return end
        if data.action == ACTIONS.HAMMER and Daily.is_giant(target) then
            -- The broken crop is removed before finishedwork. Deliver overflow at the player.
            ledger:RecordQuestEvent(actor, Daily.giant_event, actor)
        elseif data.action == ACTIONS.CHOP and target:HasTag("tree") then
            ledger:RecordQuestEvent(actor, "chop_tree", target)
            if target._svd_torch_lighter ~= nil
                and (not ledger.personal_coins_enabled or target._svd_torch_lighter == actor.userid) then
                ledger:RecordQuestEvent(actor, "torch_tree", target)
            end
        elseif data.action == ACTIONS.MINE and target:HasTag("boulder") then
            ledger:RecordQuestEvent(actor, "mine_rock", target)
        end
    end)
    player:ListenForEvent("fishingcollect", function(actor) record(actor, "pond_fish") end)
    player:ListenForEvent("fishcaught", function(actor) record(actor, "ocean_fish") end)
end)

local ignite = ACTIONS.LIGHT.fn
ACTIONS.LIGHT.fn = function(act)
    local target, doer, tool = act.target, act.doer, act.invobject
    local burnable = target ~= nil and target.components.burnable or nil
    local eligible = burnable ~= nil and not burnable:IsBurning() and target:HasTag("tree")
        and tool ~= nil and tool.prefab == "torch" and doer ~= nil and doer:HasTag("player")
    local ok, reason = ignite(act)
    if ok and eligible and burnable:IsBurning() then target._svd_torch_lighter = doer.userid or true end
    return ok, reason
end

AddComponentPostInit("trap", function(self)
    local harvest = self.Harvest
    self.Harvest = function(component, doer, ...)
        local rabbit = component.issprung and component.lootprefabs ~= nil
            and table.contains(component.lootprefabs, "rabbit")
        local result = harvest(component, doer, ...)
        if rabbit then record(doer, "trap_rabbit") end
        return result
    end
end)

AddComponentPostInit("cooker", function(self)
    local cook = self.CookItem
    self.CookItem = function(component, ingredient, chef, ...)
        local food = cook(component, ingredient, chef, ...)
        if food ~= nil then record(chef, "roast_food", component.inst) end
        return food
    end
end)

AddPrefabPostInit("pigman", function(inst)
    if not TheWorld.ismastersim then return end
    inst:ListenForEvent("trade", function(pig, data)
        if data ~= nil and data.item ~= nil and data.item.prefab == "petals" then
            record(data.giver, "feed_pig", pig)
        end
    end)
end)

AddComponentPostInit("inventoryitem", function(self)
    local save, load = self.OnSave, self.OnLoad
    self.OnSave = function(component, ...)
        local data, refs
        if save ~= nil then data, refs = save(component, ...) end
        if component.inst._svd_logistics ~= nil then
            data = data or {}
            data.svd_logistics = Logistics.Get(component.inst)
        end
        return data, refs
    end
    self.OnLoad = function(component, data, ...)
        if load ~= nil then load(component, data, ...) end
        if data ~= nil and data.svd_logistics ~= nil then Logistics.Set(component.inst, data.svd_logistics) end
    end
end)

AddComponentPostInit("stackable", function(self)
    local get, put = self.Get, self.Put
    self.Get = function(component, count)
        local marked = component.inst._svd_logistics ~= nil and Logistics.Get(component.inst) or nil
        local split = get(component, count)
        if marked ~= nil and split ~= component.inst then
            local moved = Logistics.Take(marked, Logistics.Size(split))
            Logistics.Set(split, moved)
            Logistics.Set(component.inst, Logistics.Merge(marked, moved, -1))
        end
        return split
    end
    self.Put = function(component, item, ...)
        if item._svd_logistics == nil then return put(component, item, ...) end
        local marked, old = Logistics.Get(item), Logistics.Get(component.inst)
        local before = component:StackSize()
        local rest = put(component, item, ...)
        local added = component:StackSize() - before
        if added > 0 then
            local moved = Logistics.Take(marked, added)
            Logistics.Set(component.inst, Logistics.Merge(old, moved, 1))
            if rest ~= nil and rest:IsValid() then Logistics.Set(rest, Logistics.Merge(marked, moved, -1)) end
        end
        return rest
    end
end)

local function track_farm_action(action)
    local original=action.fn
    action.fn=function(act,...)
        local obj=act.target
        local event
        if obj and obj.components then
            if action==ACTIONS.HARVEST and obj.components.stewer then event="svdf_cook"
            elseif obj:HasTag("farm_plant") or obj.components.crop then event="svdf_harvest" end
        end
        local native=event=="svdf_harvest" and obj:HasTag("farm_plant") and obj.plant_def
            and not obj:HasTag("farm_plant_killjoy") and obj.components.growable
            and obj.components.growable:GetCurrentStageData().name=="full"
        local ok,why=original(act,...)
        local skill=ok and native and act.doer and act.doer.components.svd_farming
        if skill then skill:Harvest("native") end
        if ok and event and act.doer then record(act.doer,event,act.doer) end
        return ok,why
    end
end
track_farm_action(ACTIONS.HARVEST)
track_farm_action(ACTIONS.PICK)
