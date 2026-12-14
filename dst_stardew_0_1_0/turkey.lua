local T = require("svd_locale").Text
local atlas = "images/svd_gold_turkey.xml"
local fuel_slot = require("components/svdpower_transfer").FUEL_SLOT
local containers = require("containers").params
local function toggle_turkey(player, id)
    local inst = type(id) == "number" and Ents[id] or nil
    local transfer = inst ~= nil and inst:IsValid() and inst.components.svdpower_transfer or nil
    if transfer ~= nil and transfer.deployed and player:IsNear(inst, 5)
        and inst.components.container:IsOpenedBy(player) then
        transfer:SetPaused(not transfer.paused)
    end
end

AddModRPCHandler("svdturkey", "toggle", toggle_turkey)

local function click_pause(inst, player)
    if player == nil then return end
    if TheWorld.ismastersim then
        toggle_turkey(player, inst.GUID)
    else
        SendModRPCToServer(MOD_RPC.svdturkey.toggle, inst.GUID)
    end
end

containers.svdpower_turkey = containers.treasurechest
containers.svd_gold_turkey = deepcopy(containers.treasurechest)
local gold_container = containers.svd_gold_turkey
gold_container.widget.buttoninfo = { text = T("暂停"), position = Vector3(0, -158, 0), fn = click_pause }
gold_container.widget.slotpos[fuel_slot] = Vector3(0, 160, 0)
gold_container.widget.slotbg = { [fuel_slot] = { atlas = atlas, image = "svd_gold_fuel_slot.tex" } }
gold_container.itemtestfn = function(_, item, slot)
    return slot ~= fuel_slot or item.prefab == "goldnugget"
end

table.insert(PrefabFiles, "svd_gold_turkey")
table.insert(Assets, Asset("ATLAS", atlas))
table.insert(Assets, Asset("IMAGE", "images/svd_gold_turkey.tex"))
table.insert(Assets, Asset("ANIM", "anim/svd_gold_turkey_badge.zip"))
RegisterInventoryItemAtlas(atlas, "svd_gold_turkey.tex")

STRINGS.NAMES.SVD_GOLD_TURKEY = T("金块搬运火鸡")
STRINGS.RECIPE_DESC.SVD_GOLD_TURKEY = T("3天耗1金块，绑定取物和存物容器后放置，自动搬运，自动取金使用")
AddRecipe2("svd_gold_turkey", { Ingredient("boards", 2), Ingredient("transistor", 2), Ingredient("goldnugget", 6) },
    TECH.SCIENCE_ONE, { atlas = atlas, image = "svd_gold_turkey.tex" }, { "TOOLS" })

local function action(id, label, fn, right)
    local act = AddAction(id, label, fn)
    act.rmb = right
    act.priority = 4
    act.distance = 2.5
    AddStategraphActionHandler("wilson", ActionHandler(act, "doshortaction"))
    AddStategraphActionHandler("wilson_client", ActionHandler(act, "doshortaction"))
    return act
end

local function is_bound_box(target)
    return target ~= nil and target.replica.container ~= nil and not target:HasTag("burnt")
        and not target:HasTag("svdpower_portable")
        and (target.replica.inventoryitem == nil or target:HasTag("structure"))
end

local function bind_to(act)
    local transfer = act.invobject ~= nil and act.invobject.components.svdpower_transfer or nil
    if act._svd_bound or transfer == nil or not is_bound_box(act.target) or not act.doer:IsNear(act.target, 4)
        or not transfer:Bind(act.doer, act.target) then return false end
    act._svd_bound = true
    return true
end

local function deploy_at(act)
    local transfer = act.invobject ~= nil and act.invobject.components.svdpower_transfer or nil
    return transfer ~= nil and transfer:Deploy(act.doer, act:GetActionPoint())
end

local bind = action("SVDPOWER_BIND", T("绑定容器"), bind_to, true)
local deploy = action("SVDPOWER_DEPLOY", T("放置搬运火鸡"), deploy_at, true)

AddStategraphState("perd", State{
    name = "svd_turkey_packed",
    tags = { "busy" },
    onenter = function(inst) inst.AnimState:PlayAnimation("idle_loop", true) end,
})

local retrieve = action("SVDPOWER_RETRIEVE", T("收回搬运火鸡"), function(act)
    local transfer = act.target ~= nil and act.target.components.svdpower_transfer or nil
    return transfer ~= nil and act.doer:IsNear(act.target, 4) and transfer:Retrieve(act.doer)
end, true)

AddComponentAction("SCENE", "inventoryitem", function(target, doer, actions, right)
    if right and target:HasTag("svdpower_portable") and target:HasTag("svdpower_deployed") then
        actions[#actions + 1] = retrieve
    end
end)

-- DST keeps one callback per mod for each action type and component pair.
AddComponentAction("USEITEM", "inventoryitem", function(item, doer, target, actions, right)
    if right and item:HasTag("svdpower_portable") and is_bound_box(target) then
        actions[#actions + 1] = bind
    elseif item.prefab == "goldnugget" and target ~= nil
        and target:HasTag("svd_gold_suppressor") and not target:HasTag("burnt") then
        local rider = doer.replica.rider
        if rider == nil or not rider:IsRiding() then
            actions[#actions + 1] = item:GetIsWet() and ACTIONS.ADDWETFUEL or ACTIONS.ADDFUEL
        end
    end
end)

AddComponentAction("POINT", "inventoryitem", function(item, doer, point, actions, right)
    if right and item:HasTag("svdpower_portable") and item._svd_turkey_bound:value()
        and TheWorld.Map:IsPassableAtPoint(point:Get()) then
        actions[#actions + 1] = deploy
    end
end)

-- DST collects scene actions first for an already-open container, even with a cursor item.
AddComponentPostInit("playeractionpicker", function(picker)
    local get_scene_actions = picker.GetSceneActions
    function picker:GetSceneActions(target, right)
        if right and self.containers[target] ~= nil and is_bound_box(target) then
            local inventory = self.inst.replica.inventory
            local item = inventory ~= nil and inventory:GetActiveItem() or nil
            if item ~= nil and item:HasTag("svdpower_portable") then
                local actions = self:GetUseItemActions(target, item, true)
                for _, buffered in ipairs(actions) do
                    if buffered.action == bind then return { buffered } end
                end
            end
        end
        return get_scene_actions(self, target, right)
    end
end)
