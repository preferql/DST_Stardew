require "prefabutil"

local assets = {
    Asset("ANIM", "anim/ui_meatrack_multi_3x1.zip"),
    Asset("ANIM", "anim/meat_rack_multi.zip"),
    Asset("ANIM", "anim/meat_rack.zip"),
    Asset("ANIM", "anim/meat_rack_food.zip"),
    Asset("ANIM", "anim/firepit.zip"),
    Asset("ANIM", "anim/svd_meatrack_hearth.zip"),
}

local HEAT_BONUS = { .10, .25, .50, .50 }
local function set_hearth_art(inst)
    inst.AnimState:SetBank("svd_meatrack_hearth")
    inst.AnimState:SetBuild("firepit")
    inst.AnimState:PlayAnimation("idle")
    inst.AnimState:SetFinalOffset(1)
end

local function spawn_hearth(rack)
    local hearth = SpawnPrefab("firepit")
    if hearth == nil then return end
    rack._svd_hearth = hearth
    hearth.persists = false
    hearth.disable_charcoal = true
    hearth.queued_charcoal = nil
    hearth:RemoveComponent("workable")
    hearth:RemoveComponent("cooker")
    hearth:RemoveTag("cooker")
    hearth:RemoveComponent("hauntable")
    hearth.Physics:SetActive(false)
    -- A shared world anchor keeps the compiled stone center aligned when the camera rotates.
    hearth.Transform:SetPosition(rack.Transform:GetWorldPosition())
    set_hearth_art(hearth)
    hearth.components.fueled:SetPercent(rack._svd_saved_fuel or 0)
    rack._svd_saved_fuel = nil
end

local function hide_mouseover(inst)
    if inst ~= nil and inst:IsValid() and inst.AnimState ~= nil then
        inst.AnimState:Hide("mouseover")
        -- DST's multi-rack hover target can restore its red fill after Hide.
        -- Keep the symbol fully transparent as well, including on hover.
        inst.AnimState:SetSymbolMultColour("mouseover", 1, 1, 1, 0)
    end
end

local function showitem(inst, slot, name, build)
    inst.AnimState:OverrideSymbol("swap_rope" .. tostring(slot), "meat_rack", "swap_rope")
    inst.AnimState:OverrideSymbol("swap_dried" .. tostring(slot), build or "meat_rack_food", name)
    -- OverrideSymbol can make the multi-rack restore its red hit-area overlay.
    -- Hide it after the swaps, not before them.
    hide_mouseover(inst)
end

local function hideitem(inst, slot)
    local suffix = tostring(slot)
    inst.AnimState:OverrideSymbol("swap_rope" .. suffix, "meat_rack", "swap_rope_empty")
    inst.AnimState:ClearOverrideSymbol("swap_dried" .. suffix)
    hide_mouseover(inst)
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform(); inst.entity:AddAnimState(); inst.entity:AddNetwork()
    inst.AnimState:SetBank("meat_rack_multi"); inst.AnimState:SetBuild("meat_rack"); inst.AnimState:PlayAnimation("idle", true)
    -- Match the stock meat rack: its mouseover overlay is not part of the idle art.
    hide_mouseover(inst)
    -- The engine can re-show the multi-rack's red hit-area overlay when its
    -- hover state changes. Suppress it after those events as well as at spawn.
    inst:ListenForEvent("onmouseover", function(i) i:DoTaskInTime(0, hide_mouseover) end)
    inst:ListenForEvent("onmouseout", function(i) i:DoTaskInTime(0, hide_mouseover) end)
    for slot = 1, 3 do inst.AnimState:OverrideSymbol("swap_rope" .. tostring(slot), "meat_rack", "swap_rope_empty") end
    inst:AddTag("svd_meatrack")
    inst._svd_harvestable = net_bool(inst.GUID, "svd_meatrack.harvestable", "svd_meatrack_harvestdirty")
    inst._svd_harvestable:set(false)
    inst.entity:AddMiniMapEntity(); inst.MiniMapEntity:SetIcon("svd_meatrack.tex")
    inst:AddTag("structure"); inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("container"); inst.components.container:WidgetSetup("svd_meatrack")
    inst:AddComponent("dryingrack")
    local rack = inst.components.dryingrack
    rack:EnableDrying()
    rack:SetShowItemFn(showitem)
    rack:SetHideItemFn(hideitem)
    inst:DoTaskInTime(0, spawn_hearth)
    inst:ListenForEvent("onremove", function(rack_inst)
        local hearth = rack_inst._svd_hearth
        if hearth ~= nil and hearth:IsValid() then hearth:Remove() end
    end)
    inst.OnSave = function(rack_inst, data)
        local hearth = rack_inst._svd_hearth
        data.hearth_fuel = hearth ~= nil and hearth:IsValid() and hearth.components.fueled:GetPercent()
            or rack_inst._svd_saved_fuel
    end
    inst.OnLoad = function(rack_inst, data)
        if data ~= nil and type(data.hearth_fuel) == "number" then
            rack_inst._svd_saved_fuel = math.clamp(data.hearth_fuel, 0, 1)
        end
    end
    -- Add heat progress to the native timer at the current fire stage.
    inst:DoPeriodicTask(1, function(rack_inst)
        local hearth = rack_inst._svd_hearth
        if hearth == nil or not hearth:IsValid() or rack.dryingpaused then return end
        local section = hearth.components.fueled:GetCurrentSection()
        if HEAT_BONUS[section] ~= nil then rack:LongUpdate(HEAT_BONUS[section]) end
    end)

    local function sync_harvestable()
        local ready = false
        for slot = 1, inst.components.container:GetNumSlots() do
            local item = inst.components.container:GetItemInSlot(slot)
            if item ~= nil and item.components.dryable == nil then
                ready = true
                break
            end
        end
        inst._svd_harvestable:set(ready)
    end

    -- Each slot uses the native rack timer at twice the default drying rate.
    local original_on_get_item = rack.OnGetItem
    rack.OnGetItem = function(self, item, slot)
        local dryable = item.components.dryable
        if dryable == nil then return original_on_get_item(self, item, slot) end
        local getdrytime = dryable.GetDryTime
        dryable.GetDryTime = function(component) return getdrytime(component) * 0.5 end
        local ok, result = pcall(original_on_get_item, self, item, slot)
        dryable.GetDryTime = getdrytime
        if not ok then error(result) end
        return result
    end

    local original_load_info = rack.LoadInfo_Internal
    rack.LoadInfo_Internal = function(self, data)
        -- Old saves may have raw meat waiting for the other two slots.
        for slot = 1, self.container:GetNumSlots() do
            local item = self.container:GetItemInSlot(slot)
            if item ~= nil and item.components.dryable ~= nil and self.dryinginfo[item] == nil then
                self:OnGetItem(item, slot)
            end
        end
        original_load_info(self, data)
        inst:DoTaskInTime(0, sync_harvestable)
    end

    inst:ListenForEvent("itemget", function()
        inst:DoTaskInTime(0, sync_harvestable)
        inst:DoTaskInTime(0, hide_mouseover)
    end)
    inst:ListenForEvent("itemlose", function()
        inst:DoTaskInTime(0, function()
            if not inst:IsValid() then return end
            sync_harvestable()
            hide_mouseover(inst)
        end)
    end)

    -- Meat placed on the rack never spoils while stored; after removal it keeps
    -- its own normal perish clock.
    inst.components.preserver:SetPerishRateMultiplier(function() return 0 end)
    inst:AddComponent("lootdropper"); inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER); inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(function(i) i.components.container:DropEverything(); i.components.lootdropper:DropLoot(); i:Remove() end)
    inst:DoTaskInTime(0, hide_mouseover)
    return inst
end
return Prefab("svd_meatrack", fn, assets, { "firepit" }), MakePlacer("svd_meatrack_placer", "meat_rack_multi", "meat_rack", "idle", nil, nil, nil, nil, nil, nil, function(inst)
    inst.AnimState:Hide("mouseover")
    local preview = CreateEntity()
    preview.entity:AddTransform()
    preview.entity:AddAnimState()
    preview:AddTag("FX")
    preview:AddTag("NOCLICK")
    preview.persists = false
    preview.entity:SetParent(inst.entity)
    set_hearth_art(preview)
    inst.components.placer:LinkEntity(preview)
end)
