local Cargo = require("svdrail_cargo")
local Facing = require("svd_structure_facing")
local M = { OFFSET = 2.35, HALF_SIZE = .9 }
local SEARCH_RADIUS = M.HALF_SIZE * math.sqrt(2)
local IGNORED = { "placer", "INLIMBO", "burnt" }

local function local_point(inst, direction)
    local offset = direction * M.OFFSET
    return offset * inst._svd_bay_x, 0, offset * inst._svd_bay_z
end

function M.Point(inst, direction)
    return inst.entity:LocalToWorldSpace(local_point(inst, direction))
end

local function contains(inst, direction, x, y, z)
    local bx, _, bz = inst.entity:WorldToLocalSpace(x, y, z)
    local mx, _, mz = local_point(inst, direction)
    return math.abs(bx - mx) <= M.HALF_SIZE and math.abs(bz - mz) <= M.HALF_SIZE
end

function M.Get(inst, direction)
    local x, y, z = M.Point(inst, direction)
    return Cargo.FindBoxAt(x, y, z, false, true, SEARCH_RADIUS, function(bx, by, bz)
        return contains(inst, direction, bx, by, bz)
    end)
end

function M.FindPlacement(point)
    local x, y, z = point:Get()
    local bay, smallest_error
    for _, inst in ipairs(TheSim:FindEntities(x, y, z, M.OFFSET + SEARCH_RADIUS, { "svdpower_bay" }, IGNORED)) do
        for direction = -1, inst:HasTag("svdpower_outputs") and 1 or -1, 2 do
            local bx, _, bz = M.Point(inst, direction)
            local error = (bx - x)^2 + (bz - z)^2
            if contains(inst, direction, x, y, z) and (smallest_error == nil or error < smallest_error) then
                bay, smallest_error = inst, error
            end
        end
    end
    return bay
end

function M.Marker(inst, direction, kind)
    if TheNet:IsDedicated() then return end
    local floor = CreateEntity()
    floor.entity:AddTransform()
    floor.entity:AddAnimState()
    floor.entity:SetCanSleep(false)
    floor.persists = false
    floor:AddTag("CLASSIFIED")
    floor:AddTag("NOCLICK")
    local art = "svdpower_" .. kind
    floor.AnimState:SetBank(art)
    floor.AnimState:SetBuild(art)
    floor.AnimState:PlayAnimation("idle")
    floor.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    floor.AnimState:SetLayer(LAYER_BACKGROUND)
    floor.AnimState:SetSortOrder(2)
    floor.entity:SetParent(inst.entity)
    floor.Transform:SetPosition(local_point(inst, direction))
    inst:ListenForEvent("onremove", function() if floor:IsValid() then floor:Remove() end end)
end

function M.Input(inst, preview_angle)
    local angle = preview_angle * DEGREES
    inst._svd_bay_x, inst._svd_bay_z = math.sin(angle), -math.cos(angle)
    inst:AddTag("svdpower_bay")
    M.Marker(inst, -1, "in")
end

function M.Both(inst, preview_angle)
    M.Input(inst, preview_angle)
    inst:AddTag("svdpower_outputs")
    M.Marker(inst, 1, "out")
end

function M.Steam(inst)
    M.Input(inst, Facing.FRONT_OFFSET)
end

function M.Front(inst)
    M.Both(inst, Facing.FRONT_OFFSET)
end

return M
