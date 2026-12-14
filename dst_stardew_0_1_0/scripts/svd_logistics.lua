local M = {
    HARVEST = 1, TURKEY = 2, RAIL = 3, COMPLETE = 4, DIRECT_TURKEY = 5,
    ALTAR_STOCK = 6, STOCK_TURKEY = 7, STOCK_RAIL = 8, STOCK_COMPLETE = 9, STOCK_DIRECT_TURKEY = 10,
    DELIVERED = 11, STOCK_DELIVERED = 12,
}

-- Keep automatically harvested cargo ahead of manually stocked cargo on a stack split.
local split_order = {
    M.DELIVERED, M.DIRECT_TURKEY, M.COMPLETE, M.RAIL, M.TURKEY, M.HARVEST,
    M.STOCK_DELIVERED, M.STOCK_DIRECT_TURKEY, M.STOCK_COMPLETE, M.STOCK_RAIL, M.STOCK_TURKEY, M.ALTAR_STOCK,
}

local routes = {
    [M.TURKEY] = {
        [M.HARVEST] = M.TURKEY, [M.RAIL] = M.COMPLETE,
        [M.ALTAR_STOCK] = M.STOCK_TURKEY, [M.STOCK_RAIL] = M.STOCK_COMPLETE,
    },
    [M.RAIL] = {
        [M.HARVEST] = M.RAIL, [M.TURKEY] = M.COMPLETE, [M.DIRECT_TURKEY] = M.COMPLETE,
        [M.ALTAR_STOCK] = M.STOCK_RAIL, [M.STOCK_TURKEY] = M.STOCK_COMPLETE, [M.STOCK_DIRECT_TURKEY] = M.STOCK_COMPLETE,
    },
    [M.DIRECT_TURKEY] = {
        [M.HARVEST] = M.DIRECT_TURKEY, [M.RAIL] = M.COMPLETE,
        [M.ALTAR_STOCK] = M.STOCK_DIRECT_TURKEY, [M.STOCK_RAIL] = M.STOCK_COMPLETE,
    },
}

function M.Size(item)
    local stack = item.components.stackable
    return stack ~= nil and stack:StackSize() or 1
end

function M.Count(marks)
    local count = 0
    for _, stage in ipairs(split_order) do count = count + (marks[stage] or 0) end
    return count
end

function M.Take(marks, count)
    local result = {}
    for _, stage in ipairs(split_order) do
        result[stage] = math.min(marks[stage] or 0, count)
        count = count - result[stage]
    end
    return result
end

function M.Get(item)
    return M.Take(item._svd_logistics or {}, M.Size(item))
end

function M.Set(item, marks)
    marks = M.Take(marks, M.Size(item))
    item._svd_logistics = M.Count(marks) > 0 and marks or nil
end

function M.Merge(a, b, direction)
    local result = {}
    for _, stage in ipairs(split_order) do
        result[stage] = a[stage] + direction * b[stage]
    end
    return result
end

function M.MarkHarvest(item)
    M.Set(item, { M.Size(item) })
end

function M.MarkAltarStock(item)
    local marks = M.Get(item)
    marks[M.ALTAR_STOCK] = M.Size(item) - M.Count(marks) + marks[M.ALTAR_STOCK]
    M.Set(item, marks)
end

function M.MarkRoute(item, moved, step, shipping)
    local marks = M.Get(item)
    local transitions = routes[step]
    for _, from in ipairs(split_order) do
        if moved[from] > 0 then
            local to = transitions[from] or from
            if shipping then
                if to == M.COMPLETE then to = M.DELIVERED end
                if to == M.STOCK_COMPLETE then to = M.STOCK_DELIVERED end
            end
            marks[from] = marks[from] - moved[from]
            marks[to] = marks[to] + moved[from]
        end
    end
    M.Set(item, marks)
end

return M
