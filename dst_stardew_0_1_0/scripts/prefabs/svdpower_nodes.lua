local T = require("svd_locale").Text
local Grid = require("svdpower_grid")
local Bays = require("svdpower_bays")
local Cargo = require("svdrail_cargo")
local Logistics = require("svd_logistics")
local Marks = require("svd_device_marks")
local BuilderName = require("svd_builder_name")
local Facing = require("svd_structure_facing")
require("prefabutil")

local function animate(inst, art)
    inst.AnimState:SetBank(art)
    inst.AnimState:SetBuild(art)
    inst.AnimState:PlayAnimation("idle")
end

local function register(inst, kind, capacity, cost)
    local grid = TheWorld.components.svdpower_world
    if grid ~= nil then
        grid:Register(inst, kind, capacity, cost)
        inst:ListenForEvent("onremove", function() grid:Unregister(inst) end)
    end
end

local function base(kind, art, clip)
    local name = "svdpower_" .. kind
    local inst = CreateEntity()
    inst.entity:AddTransform()
    if kind ~= "pole" and kind ~= "lamp" and art == nil then inst.Transform:SetEightFaced() end
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(name .. ".tex")
    if kind == "lamp" or kind == "lamp_large" then inst.entity:AddLight() end
    inst.entity:AddNetwork()
    inst:AddTag("structure")
    if clip then
        inst.AnimState:SetBank(art)
        inst.AnimState:SetBuild(art)
        inst.AnimState:PlayAnimation(clip)
    else animate(inst, art or name) end
    return inst
end

local function track_builder(inst, show_name)
    inst:ListenForEvent("onbuilt", function(i, data)
        local builder = data ~= nil and data.builder or nil
        i._svd_owner_id = builder ~= nil and builder.userid or nil
        if show_name then i._svd_owner_name = BuilderName.ValidName(builder ~= nil and builder.name or nil) end
    end)
    local save, load = inst.OnSave, inst.OnLoad
    inst.OnSave = function(i, data)
        if save ~= nil then save(i, data) end
        data.svd_owner_id = i._svd_owner_id
        if show_name then data.svd_owner_name = i._svd_owner_name end
    end
    inst.OnLoad = function(i, data)
        if load ~= nil then load(i, data) end
        i._svd_owner_id = data ~= nil and data.svd_owner_id or nil
        if show_name then
            i._svd_owner_name = BuilderName.ValidName(data ~= nil and data.svd_owner_name or nil)
        end
    end
end

local function power_quest_event(inst, event)
    local economy = TheWorld.components.svd_economy
    if economy == nil or (economy.personal_coins_enabled and inst._svd_owner_id == nil) then return false end
    economy:RecordQuestEvent(inst._svd_owner_id, event, inst)
    return true
end

local function structure(inst)
    inst:AddComponent("inspectable")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(i)
        local machine = i.components.svdpower_machine
        if machine ~= nil then machine:Destroy() end
        if i.components.container ~= nil then
            i.components.container:DropEverything()
        end
        local collapse = SpawnPrefab("collapse_small")
        if collapse ~= nil then collapse.Transform:SetPosition(i.Transform:GetWorldPosition()) end
        i:Remove()
    end)
end

local function pole()
    local inst = base("pole")
    inst:AddTag("svdpower_pole")
    MakeObstaclePhysics(inst, .15)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    register(inst, "pole")
    return inst
end

local FUEL_LOW, FUEL_CAP = 5, 20

local function refill_fuel(inst)
    local reserve = inst.components.container
    local gold = reserve:GetItemInSlot(1)
    local count = gold ~= nil and Logistics.Size(gold) or 0
    if count > FUEL_LOW then return end
    local source = Bays.Get(inst, -1)
    if source == nil then return end

    local room, plan = FUEL_CAP - count, {}
    local kind=gold and gold.prefab
    local manifest=Cargo.Manifest(source)
    -- Keep a one-slot reserve homogeneous. Prefer batteries on an empty refill.
    if not kind then
        kind="goldnugget"
        for _,e in ipairs(manifest) do
            if e.item.prefab=="svdpower_battery" then kind=e.item.prefab; break end
        end
    end
    for _, entry in ipairs(manifest) do
        if entry.item.prefab == kind then
            local moved = math.min(room, Logistics.Size(entry.item))
            plan[#plan + 1] = { from = entry.slot, to = 1, count = moved }
            room = room - moved
            if room == 0 then break end
        end
    end
    local refilled = false
    Cargo.Move(source, reserve, plan, function() refilled = true end)
    if refilled then power_quest_event(inst, "steam_fueled") end
end

local function take_fuel(inst)
    refill_fuel(inst)
    local reserve = inst.components.container
    local gold = reserve:GetItemInSlot(1)
    if not gold or (gold.prefab~="goldnugget" and gold.prefab~="svdpower_battery") then return end
    local unit=reserve:RemoveItem(gold,false)
    if not unit then return end
    local duration=(unit.prefab=="svdpower_battery" and 10 or 1)*TUNING.TOTAL_DAY_TIME
    unit:Remove()
    return duration
end

local function tick_fuel(inst, elapsed)
    local remaining = inst._svdpower_fuel
    if remaining <= 0 then
        inst._svdpower_fuel = take_fuel(inst) or 0
        if inst._svdpower_fuel==0 then return false end
        return true
    end
    remaining = remaining - elapsed
    if remaining > 0 then refill_fuel(inst) end
    while remaining <= 0 do
        local duration=take_fuel(inst)
        if not duration then
            inst._svdpower_fuel = 0
            return false
        end
        remaining = remaining + duration
    end
    inst._svdpower_fuel = remaining
    return true
end

local function steam()
    local inst = base("steam")
    Bays.Steam(inst)
    Facing.SteamView(inst)
    Marks.Power(inst, 1.28, function(i) return i.AnimState:IsCurrentAnimation("idle") end)
    inst:AddTag("chest")
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    MakeObstaclePhysics(inst, .95)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdpower_steam")
    inst._svdpower_fuel = 0
    inst.SvdTickFuel = tick_fuel
    inst.OnSave = function(i, data) data.svdpower_fuel = i._svdpower_fuel end
    inst.OnLoad = function(i, data)
        i._svdpower_fuel = data ~= nil and math.max(0, data.svdpower_fuel or 0) or 0
    end
    track_builder(inst)
    Facing.Preserve(inst)
    inst.components.inspectable.descriptionfn = function(i)
        local days = i._svdpower_fuel / TUNING.TOTAL_DAY_TIME
        local fuel_status = days > 0 and string.format(T("燃料余量 %.2f 天，满负荷最多供电10。"), days)
            or T("将金块或蓄电池放入燃料格或入料箱。","Put gold or batteries in the fuel slot or input chest.")
        local box, gold, cells = Bays.Get(i, -1), 0, 0
        if box == nil then return fuel_status .. T("\n入料区未检测到容器。") end
        for slot = 1, box:GetNumSlots() do
            local item = box:GetItemInSlot(slot)
            if item ~= nil and item.prefab == "goldnugget" then
                local stack = item.components.stackable
                gold = gold + (stack ~= nil and stack:StackSize() or 1)
            elseif item and item.prefab=="svdpower_battery" then cells=cells+Logistics.Size(item)
            end
        end
        return fuel_status .. string.format(T("\n入料箱 金块 %d，蓄电池 %d","\nInput: %d gold, %d batteries"), gold,cells)
    end
    register(inst, "steam", Grid.STEAM_OUTPUT)
    return inst
end

local function lamp(large)
    local cost = large and 2 or 1
    local inst = base(large and "lamp_large" or "lamp", "svdpower_lamp")
    inst.MiniMapEntity:SetIcon("svdpower_lamp.tex")
    if large then inst.AnimState:SetScale(1.6, 1.6, 1.6) end
    inst:AddTag("svdpower_lamp")
    inst:SetInherentSceneAction(ACTIONS.SVDPOWER_LAMP_PANEL)
    inst._svd_lamp_mode = net_tinybyte(inst.GUID, "svdpower.lamp_mode")
    inst._svd_lamp_lit = net_bool(inst.GUID, "svdpower.lamp_lit")
    inst.Light:SetRadius(Grid.RANGE * cost / 2)
    inst.Light:SetFalloff(.75)
    inst.Light:SetIntensity(.78)
    inst.Light:SetColour(1, .89, .63)
    inst.Light:Enable(false)
    MakeObstaclePhysics(inst, large and .53 or .26)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    track_builder(inst)
    inst.SvdOnGridConnected = function(i)
        if not i._svd_lamp_quest_recorded then
            i._svd_lamp_quest_recorded = power_quest_event(i, "power_lamp_covered")
        end
    end
    local modes = Grid.LAMP_MODE
    inst.SvdIsPaused = function(i) return i._svd_lamp_mode:value() == modes.OFF end
    inst.SvdWantsPower = function(i)
        local mode = i._svd_lamp_mode:value()
        return mode == modes.ON or (mode == modes.AUTO
            and (TheWorld:HasTag("cave") or TheWorld.state.isdusk or TheWorld.state.isnight))
    end
    inst.SvdSetLampMode = function(i, mode)
        if Grid.LAMP_MODE_NAMES[mode] == nil then return false end
        if i._svd_lamp_mode:value() ~= mode then i._svd_lamp_mode:set(mode) end
        if not i:SvdWantsPower() then i:SvdSetPowered(false) end
        return true
    end
    inst.components.inspectable.descriptionfn = function(i)
        if i._svd_is_lit then return T("亮着，可以烤制食物。") end
        if i:SvdIsPaused() then return T("长期关闭。左键可切换模式。") end
        if not i:SvdWantsPower() then return T("白天待机。黄昏和夜晚通电后点亮。") end
        return string.format(T("正在等待电网提供%d点电力。"), cost)
    end
    inst.SvdSetPowered = function(i, powered)
        if i._svd_is_lit == powered then return end
        i._svd_is_lit = powered
        i._svd_lamp_lit:set(powered)
        i.Light:Enable(powered)
        animate(i, powered and "svdpower_lamp_on" or "svdpower_lamp")
        if powered then
            i:AddComponent("cooker")
        elseif i.components.cooker ~= nil then
            i:RemoveComponent("cooker")
        end
    end
    local save, load = inst.OnSave, inst.OnLoad
    inst.OnSave = function(i, data, ...)
        data.svd_lamp_mode = i._svd_lamp_mode:value()
        if save ~= nil then return save(i, data, ...) end
    end
    inst.OnLoad = function(i, data, ...)
        if load ~= nil then load(i, data, ...) end
        if data ~= nil then i:SvdSetLampMode(data.svd_lamp_mode or modes.AUTO) end
    end
    register(inst, large and "lamp_large" or "lamp", nil, cost)
    return inst
end

local function control()
    local inst = base("control")
    inst._svdpower_report = net_string(inst.GUID, "svdpower.report")
    inst:AddTag("svdpower_control")
    inst:SetInherentSceneAction(ACTIONS.SVDPOWER_REPORT)
    MakeObstaclePhysics(inst, .44)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    inst.SvdSetReport = function(i, report)
        local value = Grid.PackReport(report)
        if i._svdpower_report:value() ~= value then i._svdpower_report:set(value) end
    end
    inst:SvdSetReport(nil)
    inst.components.inspectable.descriptionfn = function(i) return Grid.FormatReport(i._svdpower_report:value()) end
    register(inst, "control")
    Facing.Preserve(inst)
    return inst
end

local function ice_maker()
    local inst = base("ice_maker")
    Bays.Front(inst)
    local panel_center, half_gap, mark_y, mark_scale = .045, .165, .56, .38
    inst.SvdSetPowerMark = Marks.Status(inst, "power", "svdpower_ice_bolt", panel_center + half_gap, mark_y, mark_scale, Marks.Front)
    inst.SvdSetGoldMark = Marks.Status(inst, "gold", "svdpower_ice_gold", panel_center - half_gap, mark_y, mark_scale, Marks.Front)
    Grid.InstallActivity(inst, 1.8, true)
    inst:AddTag("chest")
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst._svd_extractor_started = net_bool(inst.GUID, "svdpower.ice_started")
    MakeObstaclePhysics(inst, .67)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdpower_ice_maker")
    inst:AddComponent("svdpower_ice_maker")
    local machine = inst.components.svdpower_ice_maker
    inst.SvdWantsPower = function() return machine:WantsPower() end
    inst.SvdSetPowered = function(_, powered, elapsed) machine:Update(powered, elapsed) end
    inst.SvdIsPaused = function() return not machine.started end
    Facing.Preserve(inst)
    inst.components.inspectable.descriptionfn = function() return machine:GetStatus() end
    register(inst, "ice_maker", nil, 2)
    return inst
end

local function logging_altar()
    local inst = base("logging_altar", "svdrail_harvest_altar")
    inst.AnimState:SetMultColour(.82, .94, 1, 1)
    inst:AddTag("chest")
    inst:AddTag("svdrail_panel")
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst:SetInherentSceneAltAction(ACTIONS.SVDRAIL_PANEL)
    MakeObstaclePhysics(inst, .55)
    inst.entity:SetPristine()
    local mark = Marks.Attach(inst, "svdpower_bolt", "body", 0, -113, .19)
    Marks.Power(inst, 0, nil, mark)
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdpower_logging_altar")
    inst:AddComponent("svdpower_logger")
    local logger = inst.components.svdpower_logger
    inst.SvdWantsPower = function() return logger:WantsPower() end
    inst.SvdIsPaused = function() return logger.paused end
    inst.SvdSetPowered = function(_, powered) logger.powered = powered end
    inst.components.inspectable.descriptionfn = function()
        if logger.paused then return T("已暂停。") end
        if logger:IsImmediateComplete() then return T("本轮已完成。可再次选择立即砍伐全部。") end
        if not logger.powered then return T("缺少电力。伐木祭坛需要2电力。") end
        if inst.components.container:IsFull() then return T("祭坛已满。取出物品后火鸡才会工作。") end
        return T("右键选择砍伐范围和自动补种设置。")
    end
    register(inst, "logging_altar", nil, 2)
    return inst
end

local function gold_extractor()
    local inst = base("gold_extractor")
    Marks.Power(inst, 1.02, Marks.Front)
    inst:AddTag("chest")
    inst:AddTag("svdpower_gold_extractor")
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst._svd_extractor_started = net_bool(inst.GUID, "svdpower.extractor_started")
    MakeObstaclePhysics(inst, .55)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    structure(inst)
    track_builder(inst, true)
    Facing.Preserve(inst)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdpower_gold_extractor")
    inst:AddComponent("svdpower_gold_extractor")
    local extractor = inst.components.svdpower_gold_extractor
    inst.SvdWantsPower = function() return extractor:WantsPower() end
    inst.SvdIsPaused = function() return not extractor.started end
    inst.SvdSetPowered = function(_, powered, elapsed) extractor:Update(powered, elapsed) end
    inst.components.inspectable.descriptionfn = function(box)
        return BuilderName.InspectLine(box) .. "\n" .. extractor:GetStatus()
    end
    register(inst, "gold_extractor", nil, 1)
    return inst
end

local function attach_preview_ring(placer, ring)
    ring.entity:SetParent(placer.entity)
    placer:ListenForEvent("onremove", function() if ring:IsValid() then ring:Remove() end end)
end

local function logging_preview(placer)
    attach_preview_ring(placer, Grid.RangeMarker(require("components/svdpower_logger").RADIUS))
    Grid.PreviewPoles(placer)
end

local function pole_preview(placer)
    attach_preview_ring(placer, Grid.PowerRangeMarker())
    Grid.PreviewPoles(placer)
end

local function steam_preview(placer)
    Bays.Steam(placer)
    Facing.SteamView(placer)
    Grid.PreviewPoles(placer)
end

local function ice_preview(placer)
    Bays.Front(placer)
    Grid.PreviewPoles(placer)
end

local function assets(name, extra)
    local list = { Asset("ANIM", "anim/svdpower_" .. name .. ".zip") }
    if extra ~= nil then list[#list + 1] = Asset("ANIM", "anim/" .. extra .. ".zip") end
    return list
end

local CELL="svdpower_battery"
local function battery()
    local i=CreateEntity()
    i.entity:AddTransform()
    i.entity:AddAnimState()
    i.entity:AddNetwork()
    MakeInventoryPhysics(i)
    i.AnimState:SetBank("svdenergy")
    i.AnimState:SetBuild("svdenergy")
    i.AnimState:PlayAnimation("battery")
    i.entity:SetPristine()
    if not TheWorld.ismastersim then return i end
    i:AddComponent("inspectable")
    i:AddComponent("inventoryitem")
    i.components.inventoryitem.atlasname="images/svdenergy.xml"
    i:AddComponent("stackable")
    i.components.stackable.maxsize=20
    MakeHauntableLaunch(i)
    return i
end

local function device(kind)
    local i=base(kind,"svdenergy",kind)
    MakeObstaclePhysics(i,kind=="rod" and .32 or .55)
    if kind=="rod" then i:AddTag("lightningrod") end
    i.entity:SetPristine()
    if TheWorld.ismastersim then structure(i) end
    return i
end

local function rod()
    local i=device("rod")
    if not TheWorld.ismastersim then return i end
    i:AddComponent("timer")
    i:AddComponent("pickable")
    local timer,pick=i.components.timer,i.components.pickable
    pick:SetUp(CELL)
    pick.FinishRegrowth=function() end
    local function refresh()
        pick.canbepicked=i.svd_ready==true
        i.AnimState:PlayAnimation(i.svd_ready and "ready" or timer:TimerExists("cell") and "charging" or "rod",true)
    end
    pick.onpickedfn=function() i.svd_ready=false; refresh() end
    i:ListenForEvent("lightningstrike",function()
        i.SoundEmitter:PlaySound("dontstarve/common/lightningrod")
        if not i.svd_ready and not timer:TimerExists("cell") then
            timer:StartTimer("cell",TUNING.TOTAL_DAY_TIME)
            refresh()
        end
    end)
    i:ListenForEvent("timerdone",function(_,data)
        if data.name=="cell" then i.svd_ready=true; refresh() end
    end)
    i.OnSave=function(_,data) data.ready=i.svd_ready end
    i.OnLoad=function(_,data)
        i.svd_ready=data and data.ready or false
        refresh()
        i:DoTaskInTime(0,refresh)
    end
    i.components.inspectable.descriptionfn=function()
        if i.svd_ready then return T("蓄电池已完成，可以收取。","Battery ready to collect.") end
        local left=timer:GetTimeLeft("cell")
        return left and string.format(T("还需 %.2f 天。","%.2f days left."),left/TUNING.TOTAL_DAY_TIME)
            or T("等待雷击。","Waiting for lightning.")
    end
    refresh()
    return i
end

local function bank(kind)
    local i=device(kind)
    if not TheWorld.ismastersim then return i end
    local solar=kind=="solar"
    i.svd_limit=(solar and 2 or 10)*TUNING.TOTAL_DAY_TIME
    i.svd_rate=solar and 4 or 10
    function i:SvdEnergy(value)
        self.svd_energy=math.max(0,math.min(self.svd_limit,value))
        local stage=math.ceil(self.svd_energy*4/self.svd_limit)
        if stage~=self.svd_stage then
            self.svd_stage=stage
            self.AnimState:PlayAnimation(stage==0 and kind or kind..stage,true)
        end
    end
    i:SvdEnergy(0)
    i.OnSave=function(_,data) data.energy=i.svd_energy end
    i.OnLoad=function(_,data) i:SvdEnergy(data and data.energy or 0) end
    i.components.inspectable.descriptionfn=function()
        local report=TheWorld.components.svdpower_world:GetReport(i)
        local state=not report and T("未接入电网","Disconnected") or solar and
            string.format(T("当前发电 %d","Solar output %d"),Grid.Sun()) or T("已接入电网","Connected")
        return state..string.format(T("\n储能 %.2f / %d 电力·天","\nStored %.2f / %d power-days"),i.svd_energy/TUNING.TOTAL_DAY_TIME,i.svd_limit/TUNING.TOTAL_DAY_TIME)
    end
    register(i,kind)
    return i
end

return Prefab(CELL,battery),
    Prefab("svdpower_rod",rod,nil,{CELL}),
    Prefab("svdpower_solar",function() return bank("solar") end),
    Prefab("svdpower_storage",function() return bank("storage") end),
    MakePlacer("svdpower_rod_placer","svdenergy","svdenergy","rod"),
    MakePlacer("svdpower_solar_placer","svdenergy","svdenergy","solar",nil,nil,nil,nil,nil,nil,Grid.PreviewPoles),
    MakePlacer("svdpower_storage_placer","svdenergy","svdenergy","storage",nil,nil,nil,nil,nil,nil,Grid.PreviewPoles),
    Prefab("svdpower_pole", pole, assets("pole", "firefighter_placement")),
    Prefab("svdpower_steam", steam, {
        Asset("ANIM", "anim/svdpower_steam.zip"),
        Asset("ANIM", "anim/ui_chest_1x1.zip"),
    }),
    Prefab("svdpower_lamp", function() return lamp(false) end, assets("lamp", "svdpower_lamp_on")),
    Prefab("svdpower_lamp_large", function() return lamp(true) end, assets("lamp", "svdpower_lamp_on")),
    Prefab("svdpower_control", control, assets("control")),
    Prefab("svdpower_ice_maker", ice_maker, assets("ice_maker")),
    Prefab("svdpower_gold_extractor", gold_extractor, assets("gold_extractor")),
    Prefab("svdpower_logging_altar", logging_altar, {
        Asset("ANIM", "anim/svdrail_harvest_altar.zip"), Asset("ANIM", "anim/firefighter_placement.zip"),
    }, { "svdrail_work_turkey" }),
    MakePlacer("svdpower_pole_placer", "svdpower_pole", "svdpower_pole", "idle", nil, nil, nil, nil, nil, nil, pole_preview),
    MakePlacer("svdpower_steam_placer", "svdpower_steam", "svdpower_steam", "idle", nil, nil, nil, nil, Facing.FRONT_OFFSET, nil, steam_preview),
    MakePlacer("svdpower_lamp_placer", "svdpower_lamp", "svdpower_lamp", "idle", nil, nil, nil, nil, nil, nil, Grid.PreviewPoles),
    MakePlacer("svdpower_lamp_large_placer", "svdpower_lamp", "svdpower_lamp", "idle", nil, nil, nil, 1.6, nil, nil, Grid.PreviewPoles),
    MakePlacer("svdpower_control_placer", "svdpower_control", "svdpower_control", "idle", nil, nil, nil, nil, Facing.FRONT_OFFSET, "eight", Grid.PreviewPoles),
    MakePlacer("svdpower_ice_maker_placer", "svdpower_ice_maker", "svdpower_ice_maker", "idle", nil, nil, nil, nil, Facing.FRONT_OFFSET, "eight", ice_preview),
    MakePlacer("svdpower_gold_extractor_placer", "svdpower_gold_extractor", "svdpower_gold_extractor", "idle", nil, nil, nil, nil, Facing.FRONT_RIGHT_OFFSET, "eight", Grid.PreviewPoles),
    MakePlacer("svdpower_logging_altar_placer", "svdrail_harvest_altar", "svdrail_harvest_altar", "idle",
        nil, nil, nil, nil, nil, nil, logging_preview)
