local Bays = require("svdpower_bays")
local Facing = require("svd_structure_facing")
local Grid = require("svdpower_grid")
local Marks = require("svd_device_marks")
require("prefabutil")

local function connect(inst, kind)
    local network = TheWorld.components.svdpower_world
    if network ~= nil then
        network:Register(inst, kind, nil, 2)
        inst:ListenForEvent("onremove", function() network:Unregister(inst) end)
    end
end

local function electric_fridge()
    local inst = Prefabs.icebox.fn()
    inst:RemoveTag("fridge")
    Marks.Power(inst, .96)
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("preserver")
    inst.components.preserver:SetPerishRateMultiplier(function() return inst._svd_refrigerating and 0 or 1 end)
    inst.SvdWantsPower = function(i) return not i:HasTag("burnt") end
    inst.SvdSetPowered = function(i, enabled) i._svd_refrigerating = enabled end
    connect(inst, "refrigerator")
    return inst
end

local function container_gold(inst)
    local box = Bays.Get(inst, -1)
    if box == nil or box:IsOpen() then return end
    for slot = 1, box:GetNumSlots() do
        local item = box:GetItemInSlot(slot)
        if item ~= nil and item.prefab == "goldnugget" then return box, item end
    end
end

local function show_meter(inst, section)
    inst.AnimState:OverrideSymbol("swap_meter", "firefighter_meter", tostring(section))
end

local function suppressor(gold)
    local inst = Prefabs.firesuppressor.fn()
    inst:AddTag(gold and "svd_gold_suppressor" or "svd_electric_suppressor")
    inst:RemoveTag("hasemergencymode")
    inst:RemoveTag("enabled")
    show_meter(inst, 0)
    if gold then
        Bays.Steam(inst)
        inst.SvdSetGoldMark = Marks.Status(inst, "gold", Marks.GOLD, 0, .94, .38)
    else
        Marks.Power(inst, .94)
        local mark = inst.SvdSetPowerMark
        local was_powered
        inst.SvdSetPowerMark = function(i, powered)
            mark(i, powered)
            if was_powered ~= powered then
                was_powered = powered
                show_meter(i, powered and 10 or 0)
            end
        end
    end
    if not TheWorld.ismastersim then return inst end

    local machine, fuel, detector = inst.components.machine, inst.components.fueled, inst.components.firedetector
    machine.enabled = false
    fuel:StopConsuming()
    fuel.StartConsuming = function() end
    fuel.accepting = false
    local emergency_mode = false
    local applied_mode
    local activate_emergency = detector.ActivateEmergencyMode
    detector.ActivateEmergencyMode = function(self, ...)
        if applied_mode == "emergency" then
            return activate_emergency(self, ...)
        end
    end
    inst._svd_powered = false
    local function update()
        if not inst:IsValid() or inst:HasTag("burnt") then return end
        local available = gold and not fuel:IsEmpty() or not gold and inst._svd_powered
        if gold then
            if not available then
                local box, item = container_gold(inst)
                local used = item ~= nil and box:RemoveItem(item, false) or nil
                if used ~= nil then
                    fuel:DoDelta(fuel.maxfuel)
                    used:Remove()
                    available = true
                end
            end
            inst:SvdSetGoldMark(available)
        end
        local mode = available and (emergency_mode and "emergency" or "normal") or "unavailable"
        if mode == applied_mode then return end
        applied_mode = mode
        -- Reset native warning and detection state before changing modes.
        -- Deactivate alone can keep an emergency standby watcher alive.
        detector:Activate()
        if mode == "normal" then
            machine:TurnOn()
        else
            -- Native TurnOff arms its original emergency watcher when allowed.
            machine:TurnOff()
        end
    end

    inst.SvdToggleFlingo = function()
        if inst:HasTag("burnt") then return false end
        emergency_mode = not emergency_mode
        if not gold and emergency_mode then
            -- Wait for the grid to approve the higher demand.
            inst._svd_powered = false
            inst:SvdSetPowerMark(false)
        end
        update()
        return true
    end
    local function can_fire()
        return inst:IsValid() and inst.on and applied_mode ~= "unavailable"
            and (gold and not fuel:IsEmpty() or not gold and inst._svd_powered)
    end
    local function spend_shot()
        if gold then
            fuel:DoDelta(-fuel.maxfuel * (emergency_mode and .02 or .01))
            update()
        end
    end
    local launch = inst.LaunchProjectile
    inst.LaunchProjectile = function(i, target)
        if not can_fire() then return end
        launch(i, target)
        spend_shot()
    end
    local find_fire = detector.onfindfire
    detector:SetOnFindFireFn(function(i, target)
        if not can_fire() then return end
        find_fire(i, target)
        if i:IsAsleep() then spend_shot() end
    end)
    fuel:SetDepletedFn(function() end)

    if gold then
        fuel:DoDelta(-fuel.currentfuel)
        show_meter(inst, fuel:GetCurrentSection())
        fuel.CanAcceptFuelItem = function(self, item)
            return item ~= nil and item.prefab == "goldnugget" and not inst:HasTag("burnt") and self:GetPercent() < 1
        end
        fuel.TakeFuelItem = function(self, item)
            if not self:CanAcceptFuelItem(item) then return false end
            -- ADDFUEL has already removed one item from the player's inventory.
            item:Remove()
            fuel:DoDelta(fuel.maxfuel)
            inst.SoundEmitter:PlaySound("dontstarve_DLC001/common/machine_fuel")
            update()
            return true
        end
        inst:DoPeriodicTask(1, update)
        Facing.Preserve(inst)
    else
        inst.SvdWantsPower = function(i) return not i:HasTag("burnt") end
        inst.SvdGetPowerCost = function() return emergency_mode and 4 or 2 end
        inst.SvdSetPowered = function(i, enabled)
            i._svd_powered = enabled
            update()
        end
        connect(inst, "electric_suppressor")
    end

    local save, load = inst.OnSave, inst.OnLoad
    inst.OnSave = function(i, data, ...)
        data.svd_emergency_mode = emergency_mode
        return save(i, data, ...)
    end
    inst.OnLoad = function(i, data, ...)
        load(i, data, ...)
        emergency_mode = data ~= nil and (data.svd_emergency_mode == true
            or (data.svd_emergency_mode == nil and data.svd_requested == false))
        applied_mode = nil
        i:DoTaskInTime(0, update)
    end
    update()
    return inst
end

local function suppressor_preview(inst)
    show_meter(inst, 0)
    local ring = Grid.RangeMarker(TUNING.FIRE_DETECTOR_RANGE)
    ring.entity:SetParent(inst.entity)
    inst:ListenForEvent("onremove", function() if ring:IsValid() then ring:Remove() end end)
end

local function electric_preview(inst)
    suppressor_preview(inst)
    Grid.PreviewPoles(inst)
end

local function gold_preview(inst)
    suppressor_preview(inst)
    Bays.Steam(inst)
end

return Prefab("svdpower_electric_suppressor", function() return suppressor(false) end, nil, { "firesuppressor" }),
    Prefab("svdpower_gold_suppressor", function() return suppressor(true) end, nil, { "firesuppressor" }),
    Prefab("svdpower_refrigerator", electric_fridge, nil, { "icebox" }),
    MakePlacer("svdpower_electric_suppressor_placer", "firefighter", "firefighter", "idle_off",
        nil, nil, nil, nil, nil, nil, electric_preview),
    MakePlacer("svdpower_gold_suppressor_placer", "firefighter", "firefighter", "idle_off",
        nil, nil, nil, nil, Facing.FRONT_OFFSET, nil, gold_preview),
    MakePlacer("svdpower_refrigerator_placer", "icebox", "ice_box", "closed",
        nil, nil, nil, nil, nil, nil, Grid.PreviewPoles)
