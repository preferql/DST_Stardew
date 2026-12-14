local T = require("svd_locale").Text
local Logistics = require("svd_logistics")
local M = { CAPACITY = 9, BAY_OFFSET = 1, BAY_RADIUS = .7 }
local containers = {
    treasurechest = true,
    dragonflychest = true,
    icebox = true,
    svdpower_refrigerator = true,
    saltbox = true,
    svd_shipping_bin = true,
    svd_shipping_bin_advanced = true,
    svdrail_harvest_altar = true,
    svdpower_logging_altar = true,
    svdpower_gold_extractor = true,
}

M.BoxPrefabs = containers

function M.BayPointAt(x, y, z, rotation)
    local angle = (rotation or 0) * DEGREES
    return x + M.BAY_OFFSET * math.cos(angle), y, z - M.BAY_OFFSET * math.sin(angle)
end

function M.BayPoint(platform)
    local x, y, z = platform.Transform:GetWorldPosition()
    return M.BayPointAt(x, y, z, platform.Transform:GetRotation())
end

function M.FindBay(point)
    local x, y, z = point:Get()
    local bay, smallest_error
    for _, inst in ipairs(TheSim:FindEntities(x, y, z, M.BAY_OFFSET + M.BAY_RADIUS,
        { "svdrail_platform" }, { "placer", "INLIMBO" })) do
        local bx, _, bz = M.BayPoint(inst)
        local error = (bx - x)^2 + (bz - z)^2
        if error <= M.BAY_RADIUS^2 and (smallest_error == nil or error < smallest_error) then
            bay, smallest_error = inst, error
        end
    end
    return bay
end

function M.FindBoxAt(x, y, z, replica, accept_structure, radius, in_bay)
    local best, distance
    for _, inst in ipairs(TheSim:FindEntities(x, y, z, radius or M.BAY_RADIUS, nil, { "INLIMBO", "burnt", "placer" })) do
        local grounded_storage = containers[inst.prefab] or accept_structure
            and (inst:HasTag("chest") or inst:HasTag("structure")) and inst.replica.inventoryitem == nil
        local container = grounded_storage
            and (replica and inst.replica.container or inst.components.container) or nil
        if container ~= nil and (in_bay == nil or in_bay(inst.Transform:GetWorldPosition())) then
            local d = inst:GetDistanceSqToPoint(x, y, z)
            if distance == nil or d < distance then best, distance = container, d end
        end
    end
    return best
end

function M.FindBox(platform)
    local x, y, z = M.BayPoint(platform)
    return M.FindBoxAt(x, y, z, false, true)
end

function M.BoxStatus(box)
    if box == nil then return T("无箱") end
    local count = 0
    for slot = 1, box:GetNumSlots() do
        if box:GetItemInSlot(slot) ~= nil then count = count + 1 end
    end
    if count == 0 then return T("空箱") end
    if count == box:GetNumSlots() then return T("满箱") end
    return T("半箱")
end

local function stack_size(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

function M.Manifest(container, limit, last_slot)
    local items = {}
    for slot = 1, math.min(container:GetNumSlots(), last_slot or math.huge) do
        local item = container:GetItemInSlot(slot)
        if item ~= nil then
            items[#items + 1] = { slot = slot, item = item }
            if limit ~= nil and #items >= limit then break end
        end
    end
    return items
end

function M.Plan(items, destination, allow_partial, last_slot)
    if destination == nil then return nil end
    local slots = {}
    local num_slots = math.min(destination:GetNumSlots(), last_slot or math.huge)
    for index = 1, num_slots do
        local item = destination:GetItemInSlot(index)
        if item ~= nil then slots[index] = { item = item, size = stack_size(item) } end
    end
    local plan = {}
    for _, entry in ipairs(items) do
        local item, remaining = entry.item, entry.count or stack_size(entry.item)
        local stack = item.components.stackable
        local max_size = not destination.acceptsstacks and 1
            or (destination.infinitestacksize and math.huge)
            or (stack ~= nil and (stack.originalmaxsize or stack.maxsize) or 1)
        local function reserve(index, room)
            local count = math.min(room, remaining)
            plan[#plan + 1] = { from = entry.slot, to = index, count = count }
            return count
        end
        if stack ~= nil and destination.acceptsstacks then
            for index = 1, num_slots do
                local occupied = slots[index]
                if occupied ~= nil and occupied.item.components.stackable ~= nil
                    and occupied.item.components.stackable:CanStackWith(item)
                    and destination:CanTakeItemInSlot(item, index) then
                    local room = max_size - occupied.size
                    if room > 0 then
                        local count = reserve(index, room)
                        occupied.size, remaining = occupied.size + count, remaining - count
                        if remaining == 0 then break end
                    end
                end
            end
        end
        if remaining > 0 then
            for index = 1, num_slots do
                if slots[index] == nil and destination:CanTakeItemInSlot(item, index) then
                    local count = reserve(index, max_size)
                    slots[index], remaining = { item = item, size = count }, remaining - count
                    if remaining == 0 then break end
                end
            end
        end
        if remaining > 0 and not allow_partial then return nil end
    end
    return plan
end

function M.RestrictManifest(items, plan)
    local counts, selected = {}, {}
    for _, transfer in ipairs(plan) do
        counts[transfer.from] = (counts[transfer.from] or 0) + transfer.count
    end
    for _, entry in ipairs(items) do
        if counts[entry.slot] ~= nil then
            selected[#selected + 1] = { slot = entry.slot, item = entry.item, count = counts[entry.slot] }
        end
    end
    return selected
end

function M.Move(source, destination, plan, on_moved, route_step, track_altar_pickup)
    local from_altar = track_altar_pickup and source.inst.prefab == "svdrail_harvest_altar"
    for _, transfer in ipairs(plan) do
        local stack = source:GetItemInSlot(transfer.from)
        if stack == nil or stack_size(stack) < transfer.count then return false end
        local item
        if stack_size(stack) > transfer.count then
            item = stack.components.stackable:Get(transfer.count)
        else
            item = source:RemoveItemBySlot(transfer.from, true)
        end
        local prefab = item.prefab
        local original_marks = from_altar and item._svd_logistics or nil
        if from_altar then Logistics.MarkAltarStock(item) end
        local marks = item._svd_logistics ~= nil and Logistics.Get(item) or nil
        if not destination:GiveItem(item, transfer.to, nil, false) then
            if item:IsValid() then
                if from_altar then item._svd_logistics = original_marks end
                source:GiveItem(item, transfer.from, nil, true)
            end
            return false
        end
        local received = destination:GetItemInSlot(transfer.to)
        if received ~= nil and marks ~= nil and route_step ~= nil then
            Logistics.MarkRoute(received, marks, route_step, destination.inst:HasTag("svd_shipping_bin"))
        end
        if on_moved ~= nil then on_moved(prefab, transfer.count, marks ~= nil and Logistics.Count(marks) or 0, received) end
    end
    return true
end

return M
