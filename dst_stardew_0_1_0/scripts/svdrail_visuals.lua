local Track = require("svdrail_track")

local M = {}
local GAUGE = .36
local VIEW = 48
local tracks = {}
local render_task

local function direction(ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    local length = math.sqrt(dx * dx + dz * dz)
    return dx / length, dz / length
end

-- Both directions through a two-way joint reach the same rail endpoints.
function M.Joint(x, z, tx, tz, neighbours, exclude)
    local dx, dz = direction(x, z, tx, tz)
    local ox, oz = -dz, dx
    local best_dot, nx, nz
    for _, neighbour in ipairs(neighbours) do
        if neighbour ~= exclude then
            local bx, _, bz = neighbour.Transform:GetWorldPosition()
            local ux, uz = direction(bx, bz, x, z)
            local dot = dx * ux + dz * uz
            if best_dot == nil or dot > best_dot then
                best_dot, nx, nz = dot, -uz, ux
            end
        end
    end
    if best_dot ~= nil then
        local scale = GAUGE / math.max(.35, 1 + best_dot)
        return (ox + nx) * scale, (oz + nz) * scale
    end
    return ox * GAUGE, oz * GAUGE
end

local function visual(bank)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.persists = false
    inst:AddTag("CLASSIFIED")
    inst:AddTag("NOCLICK")
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation("idle")
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(bank == "svdrail_steel" and 4 or 2)
    return inst
end

local function stretch(inst, ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    inst.Transform:SetPosition((ax + bx) * .5, 0, (az + bz) * .5)
    inst.Transform:SetRotation(-math.atan2(dz, dx) * RADIANS)
    inst.AnimState:SetScale(math.sqrt(dx * dx + dz * dz) / Track.SPACING, 1)
end

local function draw_pair(pair, x, z, tx, tz, ox, oz, tox, toz)
    stretch(pair[1], x + ox, z + oz, tx + tox, tz + toz)
    stretch(pair[2], x - ox, z - oz, tx - tox, tz - toz)
end

local function clear(segments)
    for _, segment in pairs(segments) do
        for _, inst in ipairs(segment) do inst:Remove() end
    end
    for key in pairs(segments) do segments[key] = nil end
end

local function update_track(inst, segments, neighbours_for)
    local x, _, z = inst.Transform:GetWorldPosition()
    local neighbours = neighbours_for(inst)
    local seen = {}
    for _, other in ipairs(neighbours) do
        if inst.GUID < other.GUID then
            seen[other] = true
            if segments[other] == nil then
                local water = inst.prefab == "svdrail_track_ocean" or other.prefab == "svdrail_track_ocean"
                segments[other] = {
                    visual("svdrail_steel"), visual("svdrail_steel"),
                    visual(water and "svdrail_tie_water" or "svdrail_tie"),
                }
            end
            local pair = segments[other]
            local tx, _, tz = other.Transform:GetWorldPosition()
            local ox, oz = M.Joint(x, z, tx, tz, neighbours, other)
            local tox, toz = M.Joint(tx, tz, x, z, neighbours_for(other), inst)
            draw_pair(pair, x, z, tx, tz, ox, oz, -tox, -toz)
            pair[3].Transform:SetPosition((x + tx) * .5, 0, (z + tz) * .5)
            pair[3].Transform:SetRotation(-math.atan2(tz - z, tx - x) * RADIANS)
        end
    end
    if #neighbours <= 1 then
        seen.cap = true
        if segments.cap == nil then segments.cap = { visual("svdrail_steel"), visual("svdrail_steel") } end
        local dx, dz
        if neighbours[1] ~= nil then
            local bx, _, bz = neighbours[1].Transform:GetWorldPosition()
            dx, dz = direction(bx, bz, x, z)
        else
            local angle = inst.Transform:GetRotation() * DEGREES
            dx, dz = math.cos(angle), -math.sin(angle)
        end
        local inward = #neighbours == 0 and .88 or 0
        local ox, oz = -dz * GAUGE, dx * GAUGE
        draw_pair(segments.cap, x - inward * dx, z - inward * dz, x + .88 * dx, z + .88 * dz, ox, oz, ox, oz)
    end
    for key, segment in pairs(segments) do
        if not seen[key] then
            for _, part in ipairs(segment) do part:Remove() end
            segments[key] = nil
        end
    end
end

local function update()
    local nearby = {}
    local function neighbours_for(inst)
        if nearby[inst] == nil then nearby[inst] = Track.Neighbours(inst) end
        return nearby[inst]
    end
    for inst, segments in pairs(tracks) do
        if ThePlayer ~= nil and Track.Valid(inst) and ThePlayer:GetDistanceSqToInst(inst) <= VIEW^2 then
            update_track(inst, segments, neighbours_for)
        elseif next(segments) ~= nil then
            clear(segments)
        end
    end
end

function M.Register(inst)
    if TheNet:IsDedicated() then return end
    tracks[inst] = {}
    if render_task == nil then render_task = TheWorld:DoPeriodicTask(.25, update) end
    inst:ListenForEvent("onremove", function()
        clear(tracks[inst])
        tracks[inst] = nil
        if next(tracks) == nil then render_task:Cancel(); render_task = nil end
    end)
end

return M
