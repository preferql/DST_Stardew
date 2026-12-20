local T = require("svd_locale").Text
local ordered_recipes = {
    -- Economy
    "svd_quest_board",
    "svd_territory_stone",
    "svd_shipping_bin",
    "svd_shipping_bin_advanced",
    "svd_wanderer_stall",
    "svd_farm_basic",
    "svdf_keg","svd_sprinkler1","svd_sprinkler2","svd_sprinkler3",
    "svd_farm",
    "svd_meatrack_build",
    "svdrail_harvest_altar",
    "svd_gold_turkey",
    "svd_quest_scroll",
    "svd_lottery_machine",

    -- Railway
    "svdrail_platform",
    "svdrail_control",
    "svdrail_track_tool",
    "svdrail_track_default_item",
    "svdrail_track_ocean_item",
    "svdrail_track_boost_item",
    "svdrail_track_damp_item",
    "svdrail_track_reverse_item",

    -- Power preview
    "svdpower_steam",
    "svdpower_rod", "svdpower_solar", "svdpower_storage",
    "svdpower_pole",
    "svdpower_control",
    "svdpower_lamp",
    "svdpower_lamp_large",
    "svdpower_turkey",
    "svdpower_cookpot",
    "svdpower_assembler",
    "svdpower_ice_maker",
    "svdpower_logging_altar",
    "svdpower_gold_extractor",
    "svdpower_electric_suppressor",
    "svdpower_gold_suppressor",
    "svdpower_refrigerator",
}

local filter_name = "SVD_CRAFTING"
STRINGS.UI.CRAFTING_FILTERS[filter_name] = T("饥荒 × 星露谷", "Stardew Valley")
AddRecipeFilter({
    name = filter_name,
    atlas = "images/svd_feedback_icons.xml",
    image = "svd_quest_board.tex",
})
STRINGS.UI.CRAFTING_FILTERS.SVD_ELECTRIC = T("电器")
AddRecipeFilter({
    name = "SVD_ELECTRIC",
    atlas = "images/svdpower_utility.xml",
    image = "svdpower_refrigerator.tex",
})

local existing_filters = { "MODS", "STRUCTURES", "GARDENING", "COOKING", "TOOLS" }
for _, name in ipairs(ordered_recipes) do
    if AllRecipes[name] ~= nil then
        AddRecipeToFilter(name, filter_name)
        if name:match("^svdpower_") and name ~= "svdpower_gold_suppressor" then
            AddRecipeToFilter(name, "SVD_ELECTRIC")
        end
        -- Keep existing category membership and move only our entries to the end.
        for _, category in ipairs(existing_filters) do
            local filter = CRAFTING_FILTERS[category]
            if filter ~= nil and type(filter.default_sort_values) == "table" and filter.default_sort_values[name] ~= nil then
                RemoveRecipeFromFilter(name, category)
                AddRecipeToFilter(name, category)
            end
        end
    end
end
