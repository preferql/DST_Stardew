local T = require("svd_locale").Text
local Track = require("svdrail_track")
local Cargo = require("svdrail_cargo")
local Passengers = require("svdrail_passengers")
local json = require("json")
local STATIONS = {}
local PAGE_SIZE = 6
local UI_ATLAS = "images/svdrail_ui.xml"
Passengers.SetVolume((GetModConfigData("train_volume") or 5) / 10)
local turkey_volume = (GetModConfigData("turkey_volume") or 0) / 10
for _, prefab in ipairs({ "svdrail_work_turkey", "svd_gold_turkey", "svdpower_turkey" }) do
    AddPrefabPostInit(prefab, function(inst)
        inst.SoundEmitter:OverrideVolumeMultiplier(turkey_volume)
    end)
end

table.insert(PrefabFiles, "svdrail_buildings")
table.insert(PrefabFiles, "svdrail_tracks")
for _, asset in ipairs({
    Asset("ANIM", "anim/svdrail_bay.zip"),
    Asset("ANIM", "anim/svdrail_preview.zip"),
    Asset("ANIM", "anim/svdrail_steel.zip"),
    Asset("ANIM", "anim/svdrail_tie.zip"),
    Asset("ANIM", "anim/svdrail_tie_water.zip"),
    Asset("ATLAS", UI_ATLAS),
    Asset("IMAGE", "images/svdrail_ui.tex"),
    Asset("ATLAS", "images/svdrail_icons.xml"),
    Asset("IMAGE", "images/svdrail_icons.tex"),
    Asset("ATLAS", "images/svdrail_station_views.xml"),
    Asset("IMAGE", "images/svdrail_station_views.tex"),
    Asset("ATLAS", "images/svdrail_map.xml"),
    Asset("IMAGE", "images/svdrail_map.tex"),
    Asset("SOUNDPACKAGE", "sound/svdrail_freight.fev"),
    Asset("SOUND", "sound/svdrail_freight.fsb"),
}) do
    table.insert(Assets, asset)
end
AddMinimapAtlas("images/svdrail_station_views.xml")
AddMinimapAtlas("images/svdrail_map.xml")

AddPrefabPostInit("player_classified", function(inst)
    inst._svdrail_riding = net_bool(inst.GUID, "svdrail.riding", "svdrail_riding_dirty")
end)

AddPlayerPostInit(function(inst)
    if TheWorld.ismastersim then inst:AddComponent("svdrail_rider") end
    local function setup_local(player)
        local classified = player.player_classified
        if classified == nil or player ~= ThePlayer or player._svdrail_classified == classified then return end
        player._svdrail_classified = classified
        local function update()
            Passengers.SetLocalRiding(player, classified._svdrail_riding:value())
        end
        player:ListenForEvent("svdrail_riding_dirty", update, classified)
        if player._svdrail_preview_task == nil then
            player._svdrail_preview_task = player:DoPeriodicTask(.08, Track.UpdatePreview)
        end
        update()
    end
    inst:ListenForEvent("playeractivated", setup_local)
    inst:DoTaskInTime(0, setup_local)
    inst:ListenForEvent("onremove", Track.RemovePreview)
end)

AddModRPCHandler("svdrail", "ride_control", function(player, control)
    if type(control) ~= "number" or control < 0 or control > Passengers.EXIT or control ~= math.floor(control) then return end
    local rider = player.components.svdrail_rider
    if rider ~= nil then rider:ReadControl(control) end
end)

AddModRPCHandler("svdrail", "ride_lay_track", function(player, x, z)
    if type(x) ~= "number" or type(z) ~= "number"
        or not (math.abs(x) < math.huge and math.abs(z) < math.huge) then return end
    local rider = player.components.svdrail_rider
    if rider ~= nil then rider:LayTrack(Vector3(x, 0, z)) end
end)

AddComponentPostInit("playercontroller", function(controller)
    local on_control = controller.OnControl
    controller.OnControl = function(self, control, down)
        if Passengers.HandleControl(self.inst, control, down) then return true end
        return on_control(self, control, down)
    end
end)

AddStategraphState("wilson", State{
    name = "svdrail_riding",
    tags = { "busy", "pinned", "nopredict" },
    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst:ClearBufferedAction()
        inst.AnimState:PlayAnimation("idle_loop", true)
    end,
    onexit = function(inst)
        inst.components.svdrail_rider:DropOff(false)
    end,
    events = {
        EventHandler("attacked", function(inst)
            inst.components.svdrail_rider:DropOff(true)
        end),
    },
})

local ride = AddAction("SVDRAIL_RIDE", T("乘车"), function(act)
    local rider = act.doer.components.svdrail_rider
    return rider ~= nil and act.target ~= nil and act.doer:IsNear(act.target, 3) and rider:SetTrack(act.target)
end)
ride.priority = 3
ride.rmb = false
ride.distance = 2
local lay = AddAction("SVDRAIL_LAY", T("铺设铁轨"), function(act)
    local tool = act.invobject
    return tool ~= nil and tool.SvdLayTrack ~= nil and tool:SvdLayTrack(act.doer, act:GetActionPoint())
end)
lay.rmb = true
lay.distance = 4
lay.mount_valid = false
for _, action in ipairs({ ride, lay }) do
    AddStategraphActionHandler("wilson", ActionHandler(action, "doshortaction"))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, "doshortaction"))
end

AddComponentAction("POINT", "equippable", function(inst, doer, point, actions, right)
    if not right or not inst:HasTag("svdrail_track_tool") then return end
    local container = inst.replica.container
    local item = container ~= nil and container:GetItemInSlot(1) or nil
    if item ~= nil and Track.GetPlacement(point, item.prefab == "svdrail_track_ocean_item") ~= nil then
        actions[#actions + 1] = lay
    end
end)

local container_params = require("containers").params
container_params.svdrail_track_tool = {
    widget = {
        slotpos = { Vector3(0, 36, 0) },
        animbank = "ui_cookpot_1x2",
        animbuild = "ui_cookpot_1x2",
        pos = Vector3(0, 15, 0),
    },
    usespecificslotsforitems = true,
    type = "hand_inv",
    itemtestfn = function(_, item) return item:HasTag("svdrail_track_item") end,
}
container_params.svdrail_harvest_altar = container_params.treasurechest
-- Remote replicas initialize their widget from the entity's prefab name.
container_params.svdrail_work_turkey = container_params.treasurechest
container_params.svd_mint_worker = container_params.treasurechest
container_params.svdrail_freight_cart = container_params.treasurechest

AddStategraphState("perd", State{
    name = "svdrail_harvest",
    tags = { "busy" },
    onenter = function(inst, harvest)
        inst.Physics:Stop()
        inst.AnimState:PlayAnimation("take")
        inst.sg.statemem.harvest = harvest
        inst.sg:SetTimeout(.9)
    end,
    timeline = {
        TimeEvent(9 * FRAMES, function(inst)
            if inst.sg.statemem.harvest ~= nil then inst.sg.statemem.harvest() end
        end),
    },
    ontimeout = function(inst) inst.sg:GoToState("idle") end,
    events = { EventHandler("animover", function(inst) inst.sg:GoToState("idle") end) },
})

local function recipe(prefab, name, description, ingredients, spacing, test)
    STRINGS.NAMES[string.upper(prefab)] = name
    STRINGS.RECIPE_DESC[string.upper(prefab)] = description
    STRINGS.CHARACTERS.GENERIC.DESCRIBE[string.upper(prefab)] = description
    local revised = prefab == "svdrail_platform" or prefab == "svdrail_control"
    local atlas = revised and "images/svdrail_station_views.xml" or "images/svdrail_icons.xml"
    local image = prefab .. (revised and "_v2.tex" or ".tex")
    RegisterInventoryItemAtlas(atlas, image)
    AddRecipe2(prefab, ingredients, TECH.SCIENCE_TWO, {
        placer = prefab .. "_placer", atlas = atlas, image = image,
        min_spacing = spacing, testfn = test,
    }, { "STRUCTURES" })
end

local function near_track(point)
    local x, y, z = point:Get()
    return Track.FindAt(x, z, 3.6) ~= nil
end

recipe("svdrail_platform", T("货运站"), T("铁路旁建造时自动绑定，标记区内可建造容器取/存货，拥有1辆货车。"), {
    Ingredient("boards", 4), Ingredient("cutstone", 2), Ingredient("goldnugget", 2),
}, 2, near_track)
AllRecipes.svdrail_platform.overridecandeployrecipeatpointfn = function(point, data, rotation)
    local x, y, z = point:Get()
    local bx, by, bz = Cargo.BayPointAt(x, y, z, rotation)
    local container = Cargo.FindBoxAt(bx, by, bz, not TheWorld.ismastersim, true)
    return near_track(point) and TheWorld.Map:IsDeployPointClear(point,
        container ~= nil and container.inst or nil, data.min_spacing or 2)
end
recipe("svdrail_control", T("铁路总控站"), T("铁路旁建造时自动绑定，可一定程度控制沿线站点。"), {
    Ingredient("boards", 4), Ingredient("transistor", 2), Ingredient("goldnugget", 3),
}, 1.5, near_track)
recipe("svdrail_harvest_altar", T("采摘祭坛"), T("收集全部含饮品、电池和蜂蜜。红宝石复活薄荷。","Collect All adds drinks, cells and honey. Red Gem revives Mint."), {
    Ingredient("boards", 5), Ingredient("goldnugget", 5), Ingredient("redgem", 1),
}, 1.35)
local function item_recipe(prefab, name, description, ingredients, image, amount, filter)
    local key = string.upper(prefab)
    STRINGS.NAMES[key] = name
    STRINGS.RECIPE_DESC[key] = description
    STRINGS.CHARACTERS.GENERIC.DESCRIBE[key] = description
    RegisterInventoryItemAtlas("images/svdrail_icons.xml", image .. ".tex")
    AddRecipe2(prefab, ingredients, TECH.SCIENCE_TWO, {
        atlas = "images/svdrail_icons.xml", image = image .. ".tex", numtogive = amount,
    }, { filter })
end

item_recipe("svdrail_track_tool", T("铁轨铺设工具"), T("装备后可铺设铁路轨道，装备后记得往工具里放入铁轨"), {
    Ingredient("gears", 1), Ingredient("spear", 1), Ingredient("goldnugget", 2),
}, "svdrail_track_tool", 1, "TOOLS")

local track_recipes = {
    { "default", T("标准铁轨"), T("用于地面的标准轨道。"), "flint", 1 },
    { "ocean", T("浮筒铁轨"), T("可以铺设在海面上。"), "mosquitosack", 1 },
    { "boost", T("助推铁轨"), T("通过后提高客车速度。"), "goldnugget", 12 },
    { "damp", T("减速铁轨"), T("通过后降低客车速度。"), "charcoal", 1 },
    { "reverse", T("反向铁轨"), T("客车驶入后会掉头。"), "pigskin", 1 },
}
for _, def in ipairs(track_recipes) do
    local prefab = "svdrail_track_" .. def[1]
    if GetModConfigData("rail_fireproof") == true then
        AddPrefabPostInit(prefab, function(inst)
            if not TheWorld.ismastersim then return end
            inst:RemoveComponent("burnable")
            inst:RemoveComponent("propagator")
        end)
    end
    STRINGS.NAMES[string.upper(prefab)] = def[2]
    STRINGS.CHARACTERS.GENERIC.DESCRIBE[string.upper(prefab)] = def[3]
    local ingredients = def[1] == "default" and { Ingredient("log", 1) }
        or { Ingredient("boards", 1), Ingredient("cutstone", 1), Ingredient(def[4], def[5]) }
    item_recipe(prefab .. "_item", def[2], def[3], ingredients, prefab, 6, "STRUCTURES")
end
STRINGS.NAMES.SVDRAIL_FREIGHT_CART = T("货运矿车")
STRINGS.NAMES.SVDRAIL_WORK_TURKEY = T("工作火鸡")
STRINGS.NAMES.SVD_MINT_WORKER = T("薄荷")

for prefab in pairs(Cargo.BoxPrefabs) do
    local box_recipe = AllRecipes[prefab]
    if box_recipe ~= nil then
        local normal_placement = box_recipe.overridecandeployrecipeatpointfn
        box_recipe.overridecandeployrecipeatpointfn = function(point, recipe_data, rotation, builder)
            local bay = Cargo.FindBay(point)
            if bay == nil then
                if normal_placement ~= nil then return normal_placement(point, recipe_data, rotation, builder) end
                return TheWorld.Map:IsDeployPointClear(point, nil, recipe_data.min_spacing or 3.2)
            end
            local x, y, z = Cargo.BayPoint(bay)
            local bay_point = Vector3(x, y, z)
            return TheWorld.Map:IsDeployPointClear(point, bay, 1)
                and TheWorld.Map:IsDeployPointClear(bay_point, bay, Cargo.BAY_RADIUS)
        end
    end
end

AddPrefabPostInit("svdrail_platform", function(inst)
    if not TheWorld.ismastersim then return end
    STATIONS[inst] = true
    inst:ListenForEvent("onremove", function() STATIONS[inst] = nil end)
end)

local function station_name(inst)
    return inst ~= nil and inst:IsValid() and inst.components.svdrail_station.name or T("未设置")
end

local function get_control_rows(track)
    local network = Track.Search(track)
    local rows = {}
    for inst in pairs(STATIONS) do
        local station = inst.components.svdrail_station
        local station_track = station:GetTrack()
        if station_track ~= nil and network[station_track] ~= nil then
            local box = Cargo.BoxStatus(Cargo.FindBox(inst))
            rows[#rows + 1] = {
                id = inst.GUID, name = station.name,
                box = box,
                source = station:GetEndpointLabel("source"), destination = station:GetEndpointLabel("destination"),
                status = station:GetStatus(),
            }
        end
    end
    return rows
end

local function get_select_rows(platform, mode)
    local controller = platform.components.svdrail_station
    local network = Track.Search(controller:GetTrack())
    local rows = {}
    for inst in pairs(STATIONS) do
        local track = controller:ResolveEndpoint(inst)
        local other = controller:GetEndpoint(mode == "source" and "destination" or "source")
        if inst ~= other and track ~= nil and network[track] ~= nil then
            rows[#rows + 1] = { id = inst.GUID, name = station_name(inst), box = Cargo.BoxStatus(Cargo.FindBox(inst)) }
        end
    end
    return rows
end

local function put_page(data, rows, page)
    table.sort(rows, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    data.pages = math.max(1, math.ceil(#rows / PAGE_SIZE))
    data.page = math.max(1, math.min(data.pages, math.floor(page or 1)))
    data.rows = {}
    local start = (data.page - 1) * PAGE_SIZE + 1
    for i = start, math.min(start + PAGE_SIZE - 1, #rows) do
        data.rows[#data.rows + 1] = rows[i]
    end
end

local function in_range(player, target)
    return player ~= nil and player:IsValid() and not player:HasTag("playerghost")
        and target ~= nil and target:IsValid() and target:HasTag("svdrail_panel")
        and player:GetDistanceSqToInst(target) <= 5^2
end

local function push_panel(player, target, mode, page, message, open, remote)
    local data = { id = target.GUID, mode = mode, message = message, open = open }
    local platform = remote or target
    local station, worker = platform.components.svdrail_station, target.components.svdrail_harvester
    if station ~= nil then
        data.kind, data.name = "station", station.name
        data.remote = remote ~= nil and remote.GUID or nil
        data.source, data.destination = station:GetEndpointLabel("source"), station:GetEndpointLabel("destination")
        data.box = Cargo.BoxStatus(Cargo.FindBox(platform))
        data.enabled = station.enabled
        data.frequency = station.frequency
        data.can_retry = station.enabled and station.fault ~= nil
        data.can_source = station:CanConfigure("source")
        data.can_destination = station:CanConfigure("destination")
        local waiting = station.frequency == -1 and T("等待起点箱满") or station.frequency == 0 and T("等待货物")
            or station.frequency == 1 and T("等待次日") or T("等待下次发车")
        local phase = { pickup = T("正在前往起点"), delivery = T("正在送货"), ["return"] = T("正在返程"), parked = station.enabled and waiting or T("停靠中") }
        local status = station:GetStatus()
        data.status = status == T("终站箱满") and T("终点站箱子已满")
            or status == T("运行中") and phase[station.phase] or status
        if status == T("玩家挡路") then data.message = data.message or T("货车已临时停靠，可打开货箱。") end
        data.message = data.message or (status == T("暂停") and station.fault or nil)
        if mode == "source" or mode == "destination" then put_page(data, get_select_rows(platform, mode), page) end
    elseif target.components.svdpower_logger ~= nil then
        local logger = target.components.svdpower_logger
        data.kind, data.name = "logging_altar", T("伐木祭坛")
        data.box = Cargo.BoxStatus(target.components.container)
        data.status = logger.paused and T("已暂停") or logger:IsImmediateComplete() and
            (logger.worker ~= nil and T("正在返回卸货") or T("本轮已完成")) or not logger.powered and T("缺少电力")
            or logger.worker ~= nil and T("工作火鸡在岗") or T("等待作业")
        data.options = logger:GetOptions()
    elseif worker ~= nil then
        data.kind, data.name = "altar", T("采摘祭坛")
        data.box = Cargo.BoxStatus(target.components.container)
        data.status = worker.dead and T("薄荷已死亡，可给予红宝石重新召唤") or T("薄荷在岗")
        data.options = worker:GetOptions()
    else
        data.kind, data.name = "control", T("铁路总控站")
        local track = target:GetControlledTrack()
        data.message = data.message or (track == nil and T("绑定轨道离线") or nil)
        put_page(data, get_control_rows(track), page)
    end
    local payload = json.encode(data)
    if ThePlayer == player and TheFrontEnd ~= nil then
        require("screens/svdrail_screen").Show(data)
    elseif player.userid ~= nil then
        SendModRPCToClient(CLIENT_MOD_RPC.svdrail.panel, player.userid, payload)
    end
end

AddClientModRPCHandler("svdrail", "panel", function(payload)
    require("screens/svdrail_screen").Show(json.decode(payload))
end)

local function command(player, target_id, operation, argument, page, remote_id)
    local target = type(target_id) == "number" and Ents[target_id] or nil
    if not in_range(player, target) then return end
    local remote
    if remote_id ~= nil and operation ~= "overview" then
        if target.GetControlledTrack == nil then return end
        remote = type(remote_id) == "number" and Ents[remote_id] or nil
        local network = Track.Search(target:GetControlledTrack())
        local platform = remote ~= nil and STATIONS[remote] and remote:IsValid()
            and remote.components.svdrail_station or nil
        local track = platform ~= nil and platform:GetTrack() or nil
        if track == nil or network[track] == nil then
            push_panel(player, target, "main", 1, T("该站已与总控站断开。"))
            return
        end
    end
    local station = (remote or target).components.svdrail_station
    local altar = target.components.svdrail_harvester or target.components.svdpower_logger
    local mode, message = "main", nil
    if station ~= nil then
        if (operation == "source" or operation == "destination") and station:CanConfigure(operation) then
            mode = operation
        elseif operation == "set_source" or operation == "set_destination" then
            local endpoint = type(argument) == "number" and Ents[argument] or nil
            local ok = station:SetEndpoint(operation == "set_source" and "source" or "destination", endpoint)
            if not ok then message = T("请选择同一铁路上有箱的站点，并先停用当前路线。") end
        elseif operation == "clear_source" or operation == "clear_destination" then
            station:ClearEndpoint(operation == "clear_source" and "source" or "destination")
        elseif remote == nil and operation == "rename" and type(argument) == "string" and #argument <= 72 then
            local clean = argument:gsub("[%c]", ""):match("^%s*(.-)%s*$")
            if clean ~= "" and not station:SetName(clean) then message = T("已有同名站点。") end
        elseif operation == "start" then
            if not station.enabled or station.fault ~= nil then
                if not station:Start() then message = station.fault end
            end
        elseif operation == "pause" and station.enabled then
            station:Pause()
        elseif remote == nil and operation == "frequency" then
            station:SetFrequency(argument)
        elseif remote == nil and operation == "frequencies" then
            mode = operation
        end
    elseif altar ~= nil and operation == "toggle" and type(argument) == "number" then
        altar:Toggle(argument)
    end
    push_panel(player, target, mode, type(page) == "number" and page or 1, message, nil, remote)
end
AddModRPCHandler("svdrail", "command", command)

local action = AddAction("SVDRAIL_PANEL", T("管理"), function(act)
    if not in_range(act.doer, act.target) then return false end
    push_panel(act.doer, act.target, "main", 1, nil, true)
    return true
end)
action.priority = 4
action.distance = 2.5
AddStategraphActionHandler("wilson", ActionHandler(action, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(action, "doshortaction"))
