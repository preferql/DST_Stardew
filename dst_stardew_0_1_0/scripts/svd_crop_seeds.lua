local M = { ADAPTIVE_PREFAB = "svd_adaptive_crop_seeds" }

local stock = {
    asparagus = true, carrot = true, corn = true, dragonfruit = true, durian = true,
    eggplant = true, garlic = true, onion = true, pepper = true, pomegranate = true,
    potato = true, pumpkin = true, tomato = true, watermelon = true,
}

function M.IsStockCrop(prefab)
    return stock[prefab] == true
end

function M.IsStockSeed(prefab)
    return prefab == "seeds" or M.IsStockCrop(prefab:match("^(.+)_seeds$"))
end

function M.Matches(item, crop)
    local plantable = item.components.plantable
    return plantable ~= nil and plantable.product == crop
end

return M
