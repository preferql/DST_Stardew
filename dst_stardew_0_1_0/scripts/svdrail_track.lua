local M = {}

local TAGS = { "svdrail_track" }
local EXCLUDED = { "burnt", "INLIMBO", "placer" }
local LINK_DISTANCE = 2.5
local MIN_LINK_DISTANCE = 1.7
local MAX_JUNCTION_LINKS = 4
local JUNCTION_CLEARANCE = 2
M.SPACING = 2.35

function M.Valid(track)
    return track ~= nil and track:IsValid() and track:HasTag("svdrail_track")
        and not track:HasTag("burnt")
end

function M.FindAt(x, z, radius)
    local best, distance
    for _, track in ipairs(TheSim:FindEntities(x, 0, z, radius, TAGS, EXCLUDED)) do
        local tx, _, tz = track.Transform:GetWorldPosition()
        local d = (tx - x)^2 + (tz - z)^2
        if M.Valid(track) and (distance == nil or d < distance or d == distance and track.GUID < best.GUID) then
            best, distance = track, d
        end
    end
    return best
end

local function junction_clearance(x, z)
    local proposed, adjacent, links = {}, {}, {}
    for _, track in ipairs(TheSim:FindEntities(x, 0, z, LINK_DISTANCE, TAGS, EXCLUDED)) do
        local tx, _, tz = track.Transform:GetWorldPosition()
        if M.Valid(track) and (tx-x)^2 + (tz-z)^2 >= MIN_LINK_DISTANCE^2 then
            adjacent[#adjacent + 1] = track
            links[track] = true
        end
    end
    if #adjacent > MAX_JUNCTION_LINKS then return false end
    local cached = { [proposed] = adjacent }
    local function neighbours(track)
        if cached[track] == nil then
            cached[track] = M.Neighbours(track)
            if links[track] then table.insert(cached[track], proposed) end
        end
        return cached[track]
    end
    -- Walk an arm along consecutive unbranched pieces up to the clearance limit.
    local function next_junction(previous, track)
        for distance = 1, JUNCTION_CLEARANCE do
            local connections = neighbours(track)
            if #connections > 2 then return track, distance end
            if #connections < 2 then return end
            previous, track = track, connections[1] == previous and connections[2] or connections[1]
        end
    end
    for _, track in ipairs(adjacent) do
        local connections = neighbours(track)
        if #connections > MAX_JUNCTION_LINKS then return false end
        if #connections == 3 then
            -- This connection turns this piece into a junction. Test every arm.
            for _, arm in ipairs(connections) do
                if next_junction(track, arm) ~= nil then return false end
            end
        end
    end
    if #adjacent >= 3 then
        for _, arm in ipairs(adjacent) do
            if next_junction(proposed, arm) ~= nil then return false end
        end
    elseif #adjacent == 2 then
        local first, first_distance = next_junction(proposed, adjacent[1])
        local second, second_distance = next_junction(proposed, adjacent[2])
        if first ~= nil and second ~= nil and first ~= second
            and first_distance + second_distance - 1 < JUNCTION_CLEARANCE then return false end
    end
    return true
end

function M.GetPlacement(point, water)
    if point == nil then return end
    local x, _, z = point:Get()
    local anchor = M.FindAt(x, z, 3)
    if anchor ~= nil then
        local ax, _, az = anchor.Transform:GetWorldPosition()
        local dx, dz = x-ax, z-az
        local distance = math.sqrt(dx*dx + dz*dz)
        if distance < .3 then return end
        x, z = ax + M.SPACING*dx/distance, az + M.SPACING*dz/distance
    end
    local map = TheWorld.Map
    if M.FindAt(x, z, MIN_LINK_DISTANCE) ~= nil or map:GetPlatformAtPoint(x, z) ~= nil then return end
    if water then
        if not map:IsOceanAtPoint(x, 0, z) then return end
    elseif not map:IsPassableAtPoint(x, 0, z) then
        return
    end
    if junction_clearance(x, z) then return Vector3(x, 0, z), anchor end
end

function M.AreLinked(a, b)
    if a == b or not M.Valid(a) or not M.Valid(b) then return false end
    local x, _, z = a.Transform:GetWorldPosition()
    local bx, _, bz = b.Transform:GetWorldPosition()
    local d = (x - bx)^2 + (z - bz)^2
    return d >= MIN_LINK_DISTANCE^2 and d <= LINK_DISTANCE^2
end

function M.Neighbours(track)
    local x, _, z = track.Transform:GetWorldPosition()
    local adjacent = {}
    for _, candidate in ipairs(TheSim:FindEntities(x, 0, z, LINK_DISTANCE, TAGS, EXCLUDED)) do
        if M.AreLinked(track, candidate) then adjacent[#adjacent + 1] = candidate end
    end
    table.sort(adjacent, function(a, b) return a.GUID < b.GUID end)
    return adjacent
end

function M.MapConnections(track, neighbours)
    local x, _, z = track.Transform:GetWorldPosition()
    local result, slots = 0, {}
    for _, candidate in ipairs(neighbours) do
        local bx, _, bz = candidate.Transform:GetWorldPosition()
        local sector = math.floor(math.atan2(bz - z, bx - x) / (math.pi / 4) + .5) % 8
        if slots[sector] == nil then
            slots[sector] = true
            result = result + 2^sector
        end
    end
    return result
end

function M.Search(start, finish)
    if not M.Valid(start) then return {} end
    local parents = { [start] = false }
    local queue, index = { start }, 1
    while queue[index] ~= nil do
        local track = queue[index]
        if track == finish then break end
        for _, next_track in ipairs(M.Neighbours(track)) do
            if parents[next_track] == nil then
                parents[next_track] = track
                queue[#queue + 1] = next_track
            end
        end
        index = index + 1
    end
    return parents
end

function M.Path(start, finish)
    if not M.Valid(finish) then return nil end
    local parents = M.Search(start, finish)
    if parents[finish] == nil then return nil end
    local path, track = {}, finish
    repeat
        path[#path + 1] = track
        track = parents[track]
    until not track
    for i = 1, math.floor(#path / 2) do
        path[i], path[#path - i + 1] = path[#path - i + 1], path[i]
    end
    return path
end

function M.RemovePreview(player)
    if player._svdrail_preview ~= nil then
        player._svdrail_preview:Remove()
        player._svdrail_preview = nil
    end
end

function M.UpdatePreview(player)
    if player ~= ThePlayer then return end
    local inventory = player.replica.inventory
    local tool = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
    local container = tool ~= nil and tool:HasTag("svdrail_track_tool") and tool.replica.container or nil
    local item = container ~= nil and container:GetItemInSlot(1) or nil
    local point = item ~= nil and inventory:GetActiveItem() == nil and TheInput:GetHUDEntityUnderMouse() == nil
        and not player:HasTag("playerghost")
        and TheInput:GetWorldPosition() or nil
    local position, anchor = M.GetPlacement(point, item ~= nil and item.prefab == "svdrail_track_ocean_item")
    local preview = player._svdrail_preview
    if position == nil or player:GetDistanceSqToPoint(position:Get()) > 20^2 then
        if preview ~= nil then preview:Hide() end
        return
    end
    if preview == nil then
        preview = CreateEntity()
        preview.entity:AddTransform()
        preview.entity:AddAnimState()
        preview:AddTag("NOCLICK")
        preview:AddTag("placer")
        preview.persists = false
        preview.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
        preview.AnimState:SetLayer(LAYER_BACKGROUND)
        preview.AnimState:SetSortOrder(4)
        preview.AnimState:SetMultColour(.7, 1, .7, .6)
        player._svdrail_preview = preview
    end
    local bank = "svdrail_preview"
    if preview._svdrail_bank ~= bank then
        preview._svdrail_bank = bank
        preview.AnimState:SetBank(bank)
        preview.AnimState:SetBuild(bank)
        preview.AnimState:PlayAnimation("idle")
    end
    preview.Transform:SetPosition(position:Get())
    if anchor ~= nil then preview:FacePoint(anchor:GetPosition())
    else preview.Transform:SetRotation(player.Transform:GetRotation()) end
    preview:Show()
end

return M
