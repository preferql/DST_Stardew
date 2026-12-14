local T = require("svd_locale").Text
local Grid = require("svdpower_grid")
local Bays = require("svdpower_bays")
local Cargo = require("svdrail_cargo")
local Transfer = require("components/svdpower_transfer")
local ATLAS = "images/svdpower_icons.xml"
local EXTRACTOR_ATLAS = "images/svdpower_gold_extractor.xml"
local UTILITY_ATLAS = "images/svdpower_utility.xml"
local containers = require("containers").params
containers.svdpower_cookpot = containers.cookpot
containers.svdpower_refrigerator = containers.icebox
containers.svdpower_assembler = containers.treasurechest
containers.svdpower_logging_altar = containers.treasurechest
containers.svdpower_steam = {
    widget = {
        slotpos = { Vector3(0, 0, 0) },
        slotbg = { { atlas = "images/svd_gold_turkey.xml", image = "svd_gold_fuel_slot.tex" } },
        animbank = "ui_chest_1x1", animbuild = "ui_chest_1x1",
        pos = Vector3(0, 200, 0),
    },
    type = "chest",
    itemtestfn = function(_, item) return item.prefab == "goldnugget" or item.prefab == "svdpower_battery" end,
}
local gold_extractor = deepcopy(containers.treasurechest)
local function toggle_extractor(player, inst)
    local extractor = type(inst) == "table" and inst.IsValid ~= nil and inst:IsValid()
        and (inst.components.svdpower_gold_extractor or inst.components.svdpower_ice_maker) or nil
    if extractor ~= nil and player:IsNear(inst, 5) and inst.components.container:IsOpenedBy(player) then
        extractor:Toggle(player)
    end
end
AddModRPCHandler("svdpower", "toggle_extractor", toggle_extractor)
gold_extractor.widget.buttoninfo = {
    text = T("启动"),
    position = Vector3(0, -157, 0),
    fn = function(inst, player)
        if player == nil then return end
        if TheWorld.ismastersim then
            toggle_extractor(player, inst)
        else
            SendModRPCToServer(GetModRPC("svdpower", "toggle_extractor"), inst)
        end
    end,
}
containers.svdpower_gold_extractor = gold_extractor
local ice_maker = deepcopy(containers.svdpower_steam)
ice_maker.widget.slotbg = nil
ice_maker.widget.buttoninfo = deepcopy(gold_extractor.widget.buttoninfo)
ice_maker.widget.buttoninfo.position = Vector3(0, -93, 0)
ice_maker.itemtestfn = function(_, item) return item.prefab == "ice" end
containers.svdpower_ice_maker = ice_maker
local electric_turkey = deepcopy(containers.treasurechest)
electric_turkey.widget.buttoninfo = {
    text = T("暂停"),
    position = Vector3(0, -245, 0),
    fn = containers.svd_gold_turkey.widget.buttoninfo.fn,
}
electric_turkey.widget.slotpos[Transfer.SAMPLE_SLOT] = Vector3(0, 160, 0)
electric_turkey.widget.slotbg = { [Transfer.SAMPLE_SLOT] = { atlas = ATLAS, image = "svdpower_sample_slot.tex" } }
containers.svdpower_turkey = electric_turkey

if not GLOBAL.TheNet:IsDedicated() then
    local sample_hint = Transfer.SAMPLE_HINT
    local hint_text = {
        [sample_hint.OLD_CARGO] = T("请取出火鸡身上“%s”以外的货物"),
        [sample_hint.NO_MATCH] = T("取货箱里没有“%s”"),
        [sample_hint.REJECTED] = T("存货箱无法存放“%s”"),
    }
    AddClassPostConstruct("widgets/containerwidget", function(widget)
        local open, close = widget.Open, widget.Close
        function widget:Close(...)
            if self._svd_sample_task ~= nil then
                self._svd_sample_task:Cancel()
                self._svd_sample_task = nil
            end
            if self._svd_filter_text ~= nil then
                self._svd_filter_text:Kill()
                self._svd_hint_text:Kill()
                self._svd_filter_text, self._svd_hint_text = nil, nil
            end
            return close(self, ...)
        end

        function widget:Open(container, doer, ...)
            local result = open(self, container, doer, ...)
            if (container._svd_turkey_paused == nil and container._svd_extractor_started == nil)
                or doer == nil then return result end
            if container._svd_sample_hint ~= nil then
                local Text = require("widgets/text")
                self._svd_filter_text = self:AddChild(Text(GLOBAL.UIFONT, 30))
                self._svd_filter_text:SetPosition(0, -167, 0)
                self._svd_hint_text = self:AddChild(Text(GLOBAL.UIFONT, 28))
                self._svd_hint_text:SetPosition(0, -201, 0)
            end
            local function refresh()
                if self.button ~= nil then
                    if container._svd_extractor_started ~= nil then
                        self.button:SetText(container._svd_extractor_started:value() and T("暂停") or T("启动"))
                    else
                        self.button:SetText(container._svd_turkey_paused:value() and T("继续") or T("暂停"))
                    end
                end
                if self._svd_filter_text == nil then return end
                local sample = container.replica.container:GetItems()[Transfer.SAMPLE_SLOT]
                local name = sample ~= nil and sample:GetDisplayName() or nil
                local hint = name ~= nil and hint_text[container._svd_sample_hint:value()] or nil
                self._svd_filter_text:SetString(name ~= nil and (T("只搬运：") .. name) or T("搬运全部物品"))
                self._svd_hint_text:SetString(hint ~= nil and string.format(hint, name) or "")
            end
            refresh()
            self._svd_sample_task = doer:DoPeriodicTask(.25, refresh)
            return result
        end
    end)
end

table.insert(PrefabFiles, "svdpower_turkey")
table.insert(PrefabFiles, "svdpower_nodes")
table.insert(PrefabFiles, "svdpower_machines")
table.insert(PrefabFiles, "svdpower_utility")
for _, asset in ipairs({
    Asset("ATLAS", ATLAS), Asset("IMAGE", "images/svdpower_icons.tex"),
    Asset("ANIM", "anim/svdpower_in.zip"), Asset("ANIM", "anim/svdpower_out.zip"),
    Asset("ANIM", "anim/firefighter_placement.zip"),
    Asset("ANIM", "anim/svdpower_bolt.zip"),
    Asset("ANIM", "anim/svdpower_bolt_gray.zip"), Asset("ANIM", "anim/svd_gold_turkey_badge_gray.zip"),
    Asset("ANIM", "anim/svdpower_ice_bolt.zip"), Asset("ANIM", "anim/svdpower_ice_bolt_gray.zip"),
    Asset("ANIM", "anim/svdpower_ice_gold.zip"), Asset("ANIM", "anim/svdpower_ice_gold_gray.zip"),
    Asset("ATLAS", UTILITY_ATLAS), Asset("IMAGE", "images/svdpower_utility.tex"),
    Asset("ATLAS", EXTRACTOR_ATLAS), Asset("IMAGE", "images/svdpower_gold_extractor.tex"),
}) do
    table.insert(Assets, asset)
end
AddMinimapAtlas(ATLAS)
AddMinimapAtlas(EXTRACTOR_ATLAS)

AddPrefabPostInit("world", function(world)
    if world.ismastersim then world:AddComponent("svdpower_world") end
end)

-- Vanilla flingos display their own coverage during nearby placement previews.
-- Keep it out of the pole preview so its centre is easy to identify.
local function hide_flingo_range_for_poles(inst)
    local deployhelper = inst.components.deployhelper
    if deployhelper == nil then return end

    local previous_start = deployhelper.onstarthelper
    local hidden
    deployhelper.onstarthelper = function(i, recipe, placer)
        if previous_start ~= nil then previous_start(i, recipe, placer) end
        local ring = i.helper
        if ring == nil then
            hidden = nil
        elseif placer ~= nil and placer.prefab == "svdpower_pole_placer" then
            ring:Hide()
            hidden = ring
        elseif hidden == ring then
            ring:Show()
            hidden = nil
        end
    end
end

AddPrefabPostInit("firesuppressor", hide_flingo_range_for_poles)
AddPrefabPostInit("svdpower_electric_suppressor", hide_flingo_range_for_poles)
AddPrefabPostInit("svdpower_gold_suppressor", hide_flingo_range_for_poles)

local function action(id, label, fn, right)
    local act = AddAction(id, label, fn)
    act.rmb = right
    act.priority = 4
    act.distance = 2.5
    AddStategraphActionHandler("wilson", ActionHandler(act, "doshortaction"))
    AddStategraphActionHandler("wilson_client", ActionHandler(act, "doshortaction"))
    return act
end

local function show_panel(target)
    if target == nil or (target._svdpower_report == nil and target._svd_lamp_mode == nil)
        or ThePlayer == nil or TheFrontEnd:GetActiveScreen() ~= ThePlayer.HUD
        or not ThePlayer:IsNear(target, 5) then return false end
    TheFrontEnd:PushScreen(require("screens/svdpower_screen")(target, function(mode)
        SendModRPCToServer(GetModRPC("svdpower", "lamp_mode"), target, mode)
    end))
    return true
end

AddClientModRPCHandler("svdpower", "report", function(x, z, lamp)
    local targets = TheSim:FindEntities(x, 0, z, .25, { lamp and "svdpower_lamp" or "svdpower_control" }, { "INLIMBO" })
    show_panel(targets[1])
end)

AddModRPCHandler("svdpower", "lamp_mode", function(player, lamp, mode)
    if type(lamp) == "table" and lamp.IsValid ~= nil and lamp:IsValid() and lamp.SvdSetLampMode ~= nil
        and type(mode) == "number" and player:IsNear(lamp, 5) then
        lamp:SvdSetLampMode(mode)
    end
end)

AddComponentPostInit("playercontroller", function(controller)
    local on_left_click = controller.OnLeftClick
    controller.OnLeftClick = function(self, down)
        if down and self.inst == ThePlayer and self:UsingMouse() and self:IsEnabled()
            and self.placer_recipe == nil and not self:IsAOETargeting()
            and self.inst.replica.inventory:GetActiveItem() == nil and TheInput:GetHUDEntityUnderMouse() == nil
            and show_panel(TheInput:GetWorldEntityUnderMouse()) then
            self:ClearActionHold()
            return
        end
        return on_left_click(self, down)
    end
end)

local function open_panel(act, lamp)
    local target, player = act.target, act.doer
    if target == nil or not target:HasTag(lamp and "svdpower_lamp" or "svdpower_control")
        or not player:IsNear(target, 5) then return false end
    if player == ThePlayer then
        return show_panel(target)
    elseif player.userid ~= nil then
        local x, _, z = target.Transform:GetWorldPosition()
        SendModRPCToClient(CLIENT_MOD_RPC.svdpower.report, player.userid, x, z, lamp == true)
    end
    return true
end
action("SVDPOWER_REPORT", T("查看电网"), function(act) return open_panel(act, false) end, false)
action("SVDPOWER_LAMP_PANEL", T("设置电灯"), function(act) return open_panel(act, true) end, false)

action("SVDPOWER_TOGGLE", T("启动／暂停"), function(act)
    local machine = act.target ~= nil and act.target.components.svdpower_machine or nil
    return machine ~= nil and act.doer:IsNear(act.target, 4) and machine:Toggle(act.doer)
end, true)

local flingo_toggle = action("SVDPOWER_FLINGO_TOGGLE", T("切换紧急模式"), function(act)
    local target = act.target
    return target ~= nil and target.SvdToggleFlingo ~= nil
        and act.doer:IsNear(target, 4) and target:SvdToggleFlingo()
end, true)

-- The built-in inherent scene action slot stores a byte, which cannot hold
-- this mod action's code. Collect the action from the replicated machine instead.
AddComponentAction("SCENE", "machine", function(target, doer, actions, right)
    if right and target:HasAnyTag("svd_electric_suppressor", "svd_gold_suppressor")
        and not target:HasTag("burnt") then
        local inventory = doer.replica.inventory
        if inventory == nil or inventory:GetActiveItem() == nil then
            actions[#actions + 1] = flingo_toggle
        end
    end
end)

local function covered(point)
    local x, y, z = point:Get()
    return #TheSim:FindEntities(x, y, z, Grid.RANGE, { "svdpower_pole" }, { "placer", "INLIMBO" }) > 0
end

local function recipe(kind, name, desc, ingredients, spacing, test, atlas)
    atlas = atlas or ATLAS
    local prefab = "svdpower_" .. kind
    STRINGS.NAMES[string.upper(prefab)] = name
    STRINGS.RECIPE_DESC[string.upper(prefab)] = desc
    RegisterInventoryItemAtlas(atlas, prefab .. ".tex")
    AddRecipe2(prefab, ingredients, TECH.SCIENCE_TWO, {
        atlas = atlas, image = prefab .. ".tex", min_spacing = spacing, testfn = test,
        placer = spacing ~= nil and prefab .. "_placer" or nil,
    }, { kind == "turkey" and "TOOLS" or "STRUCTURES" })
end

recipe("electric_suppressor", T("雪球发射机（电）"), T("开启后持续消耗2电力，无需燃料"), {
    Ingredient("gears", 2), Ingredient("ice", 15), Ingredient("transistor", 2),
}, 2.5, nil, UTILITY_ATLAS)
recipe("gold_suppressor", T("雪球发射机（金）"), T("燃料改为金块，1金块=1管燃料，能自动从标记区容器取金块"), {
    Ingredient("gears", 2), Ingredient("ice", 15), Ingredient("transistor", 2), Ingredient("goldnugget", 1),
}, 2.5, nil, UTILITY_ATLAS)
recipe("refrigerator", T("电力冰箱"), T("永久保鲜，持续消耗2电力，断电时食物正常腐坏。"), {
    Ingredient("gears", 1), Ingredient("cutstone", 1), Ingredient("transistor", 2),
}, 1.5, nil, UTILITY_ATLAS)

local ENERGY = "images/svdenergy.xml"
table.insert(Assets, Asset("ATLAS", ENERGY))
table.insert(Assets, Asset("IMAGE", "images/svdenergy.tex"))
table.insert(Assets, Asset("ANIM","anim/svdenergy.zip"))
AddMinimapAtlas(ENERGY)
RegisterInventoryItemAtlas(ENERGY,"svdpower_battery.tex")
STRINGS.NAMES.SVDPOWER_BATTERY=T("蓄电池","Battery")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVDPOWER_BATTERY=T("一块能让蒸汽机运转十天。","Enough for ten days of steam power.")
recipe("rod",T("高级避雷针","Advanced Lightning Rod"),T("雷击一天后产出一块蓄电池。","One battery a day after a strike."),{
    Ingredient("goldnugget",6),Ingredient("cutstone",2),Ingredient("transistor",2),
},1.2,nil,ENERGY)
recipe("solar",T("太阳能板","Solar Panel"),T("白天供4电，黄昏3电，夜间补缺。","4 by day, 3 at dusk. Covers night deficits."),{
    Ingredient("svdpower_battery",1),Ingredient("transistor",2),Ingredient("boards",2),
},1.5,nil,ENERGY)
recipe("storage",T("储能站","Storage Station"),T("存储电网余电，缺电时补供至多10电。","Stores surplus. Supplies up to 10."),{
    Ingredient("svdpower_battery",2),Ingredient("gears",1),Ingredient("cutstone",3),Ingredient("transistor",2),
},1.5,nil,ENERGY)
recipe("pole", T("电线杆"), T("连接附近电杆和电器。放置时可预览覆盖范围。"), {
    Ingredient("transistor", 2), Ingredient("log", 2),
}, .75)
recipe("steam", T("蒸汽机"), T("供电10。金块用1天，电池用10天。","10 power. Gold lasts 1 day, batteries 10."), {
    Ingredient("cutstone", 4), Ingredient("boards", 4), Ingredient("transistor", 3), Ingredient("gears", 1),
}, 1.65)
recipe("lamp", T("自动电灯"), T("耗电1，照明半径9。黄昏、夜晚和洞穴内自动点亮，亮起时可烤制食物。"), {
    Ingredient("transistor", 2), Ingredient("fireflies", 1), Ingredient("log", 2),
}, 1)
recipe("lamp_large", T("大型自动电灯"), T("耗电2，照明半径18。黄昏、夜晚和洞穴内通电点亮。"), {
    Ingredient("transistor", 4), Ingredient("fireflies", 2), Ingredient("log", 4),
}, 1.4)
recipe("control", T("电网中枢"), T("仅在电杆范围内建造。查看所在电网的发电、负载和设备状态。"), {
    Ingredient("transistor", 3), Ingredient("boards", 2), Ingredient("goldnugget", 1),
}, 1.2, covered)
recipe("cookpot", T("自动烹饪锅"), T("耗电2，记录最后一次烹饪配方，并自动取料烹饪，烹饪加速"), {
    Ingredient("cutstone", 3), Ingredient("charcoal", 6), Ingredient("twigs", 6), Ingredient("transistor", 2),
}, 1.6)
recipe("assembler", T("自动制造机"), T("耗电2，暂停时给予1个成品以学习配方，自动取料制造"), {
    Ingredient("gears", 2), Ingredient("transistor", 3), Ingredient("boards", 3),
}, 1.6)
recipe("ice_maker", T("制冰机"), T("消耗2电1金块，满1天产出10冰"), {
    Ingredient("cutstone", 3), Ingredient("gears", 2), Ingredient("transistor", 2), Ingredient("trinket_6", 1),
}, 1.6)
recipe("logging_altar", T("伐木祭坛"), T("耗电2，会砍伐并回收物品，可设置自动补种。"), {
    Ingredient("boards", 4), Ingredient("cutstone", 2), Ingredient("transistor", 2), Ingredient("axe", 1),
}, 1.35)
recipe("turkey", T("电动搬运火鸡"), T("耗电1，内部筛选格有物品时筛选搬运"), {
    Ingredient("gears", 1), Ingredient("transistor", 2), Ingredient("feather_robin", 3),
})
STRINGS.NAMES.SVDPOWER_GOLD_EXTRACTOR = T("自动金块提取箱")
STRINGS.NAMES.SVDPOWER_GOLD_EXTRACTOR_SKETCH = T("自动金块提取箱图纸")
STRINGS.RECIPE_DESC.SVDPOWER_GOLD_EXTRACTOR = T("耗电1，每天消耗建造者30金币生成10金块放入箱内")
RegisterInventoryItemAtlas(EXTRACTOR_ATLAS, "svdpower_gold_extractor.tex")
AddRecipe2("svdpower_gold_extractor", {
    Ingredient("goldnugget", 12), Ingredient("transistor", 2), Ingredient("gears", 2),
}, TECH.LOST, {
    atlas = EXTRACTOR_ATLAS, image = "svdpower_gold_extractor.tex",
    placer = "svdpower_gold_extractor_placer", min_spacing = 1.55,
}, { "STRUCTURES" })

-- Reuse the live bay lookup, including after a building or chest is replaced.
for prefab in pairs(Cargo.BoxPrefabs) do
    local box = AllRecipes[prefab]
    if box ~= nil then
        local original = box.overridecandeployrecipeatpointfn
        box.overridecandeployrecipeatpointfn = function(point, data, rotation, builder)
            local bay = Bays.FindPlacement(point)
            if bay ~= nil then return TheWorld.Map:IsDeployPointClear(point, bay, 1) end
            if original ~= nil then return original(point, data, rotation, builder) end
            return TheWorld.Map:IsDeployPointClear(point, nil, data.min_spacing or 3.2)
        end
    end
end
