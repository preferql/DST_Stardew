-- The native placer subtracts the camera heading. -45 selects the
-- front-right sprite of the eight-direction animation bank.
local M = { FRONT_OFFSET = 0, FRONT_RIGHT_OFFSET = -45 }
local ROTATABLE = {
    svdrail_platform_placer = true, svdrail_control_placer = true,
    svdpower_steam_placer = true, svdpower_control_placer = true, svdpower_assembler_placer = true,
    svdpower_ice_maker_placer = true, svdpower_gold_extractor_placer = true,
    svdpower_cookpot_placer = true,
    svdpower_gold_suppressor_placer = true,
}

local STEAM_VIEWS = {
    "idle", "right_front", "right", "right_rear",
    "rear", "left_rear", "left", "left_front",
}

function M.SteamView(inst)
    inst.Transform:SetNoFaced()
    if TheNet:IsDedicated() then return end
    local function refresh()
        if TheCamera == nil then return end
        local relative = inst.Transform:GetRotation() + TheCamera:GetHeading()
        local index = math.floor((relative + 22.5) / 45) % #STEAM_VIEWS + 1
        local view = STEAM_VIEWS[index]
        if not inst.AnimState:IsCurrentAnimation(view) then inst.AnimState:PlayAnimation(view, true) end
    end
    refresh()
    inst:DoPeriodicTask(.05, refresh)
end

function M.RotatePreview(placer, direction)
    local component = placer ~= nil and placer.components.placer or nil
    if component == nil or component.fixedcameraoffset == nil or not ROTATABLE[placer.prefab] then return false end
    local step = 45 * direction
    -- Both the native and Geometric Placement updates use this offset.
    component.fixedcameraoffset = (component.fixedcameraoffset + step) % 360
    placer.Transform:SetRotation(placer.Transform:GetRotation() + step)
    if component.onupdatetransform ~= nil then component.onupdatetransform(placer) end
    return true
end

function M.Preserve(inst)
    local save, load = inst.OnSave, inst.OnLoad
    inst.OnSave = function(building, data, ...)
        data.svd_facing = building.Transform:GetRotation()
        if save ~= nil then return save(building, data, ...) end
    end
    inst.OnLoad = function(building, data, ...)
        if data ~= nil and type(data.svd_facing) == "number" then
            building.Transform:SetRotation(data.svd_facing)
        end
        if load ~= nil then return load(building, data, ...) end
    end
end

return M
