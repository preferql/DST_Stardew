local T = require("svd_locale").Text
-- The early mod loader cannot query unloaded inventory atlases on a headless server.
-- Base-atlas icons use the default; these entries come from the game's inventory atlas XMLs.
local secondary_atlases = {
    ["images/svd_reward_items.xml"] = {
        "svd_territory_core", "svd_wanderer_stall_permit", "svd_wanderer_unlock_stone",
    },
    ["images/inventoryimages1.xml"] = {
        "asparagus", "barnacle", "bullkelp_root", "cookiecuttershell",
    },
    ["images/inventoryimages2.xml"] = {
        "driftwood_log", "dug_bananabush", "dug_monkeytail", "dug_rock_avocado_bush", "dug_sapling_moon", "dug_trap_starfish",
        "fig", "firenettles", "fishmeat", "forgetmelots", "garlic", "gnarwail_horn",
        "malbatross_beak", "malbatross_feather", "milkywhites", "moon_cap", "moon_tree_blossom", "moonbutterflywings",
        "moonglass", "nutrientsgoggleshat", "palmcone_seed", "pepper",
    },
    ["images/inventoryimages3.xml"] = {
        "plantregistryhat", "potato", "rock_avocado_fruit_rockhard", "saltrock", "sweettea", "tillweed",
    },
    ["images/inventoryimages4.xml"] = {
        "wintersfeastfuel",
    },
}
local icon_atlas = {["svdpower_battery.tex"]="images/svdenergy.xml"}
for atlas, icons in pairs(secondary_atlases) do
    for _, icon in ipairs(icons) do icon_atlas[icon .. ".tex"] = atlas end
end

-- Catalog rows specify prefab, daily stock, unit price, rarity and optional offer key.
local alternate_icons = {
    rock_avocado_fruit = "rock_avocado_fruit_rockhard.tex",
    tomato = "quagmire_tomato.tex",
    onion = "quagmire_onion.tex",
}

local function product(row)
    local prefab = row[1]
    local image = alternate_icons[prefab] or prefab:match("^svd_.*_sketch$") and "blueprint.tex" or prefab .. ".tex"
    return {
        prefab = prefab,
        daily_limit = row[2],
        pack = row.pack or 1,
        price = row[3],
        rarity = row[4],
        key = row[5] or prefab,
        image = image,
        atlas = icon_atlas[image] or "images/inventoryimages.xml",
    }
end

local function merchant(id, key, name, emblem, regular, unlockable, extras, only_extras)
    local def = { id = id, key = key, name = name, sign = emblem, catalog = {}, random_goods = {}, random_by_key = {} }
    local function add_random(entry)
        if def.random_by_key[entry.key] == nil then def.random_goods[#def.random_goods + 1] = entry end
        def.random_by_key[entry.key] = entry
    end
    for _, row in ipairs(extras or {}) do add_random(product(row)) end
    for _, row in ipairs(regular) do
        local entry = product(row)
        def.catalog[#def.catalog + 1] = entry
        if extras ~= nil and not only_extras and def.random_by_key[entry.key] == nil then add_random(entry) end
    end
    for index, row in ipairs(unlockable or {}) do
        local entry = product(row)
        entry.unlock = index
        def.catalog[#def.catalog + 1] = entry
        if not only_extras and def.random_by_key[entry.key] == nil then add_random(entry) end
    end
    if extras ~= nil then
        def.random_unlock = 5 -- reserved unlock level, independent of later offers
        def.catalog[#def.catalog + 1] = { random = true, unlock = def.random_unlock }
    end
    return def
end

local types = {
    merchant(1, "builder", T("建筑商人"), "log", {
        {"log", 20, 1, 1}, {"cutgrass", 40, 1, 1}, {"twigs", 40, 1, 1}, {"flint", 20, 1, 1},
    }, {
        {"rocks", 40, 2, 1}, {"nitre", 10, 4, 2}, {"marble", 5, 4, 2}, {"livinglog", 5, 16, 3},
    }, {
        {"moonrocknugget", 5, 8, 2}, {"gears", 1, 60, 3}, {"thulecite_pieces", 6, 3, 2}, {"thulecite", 5, 20, 3},
        {"dug_trap_starfish", 4, 20, 3}, {"nightmarefuel", 8, 3, 2}, {"pigskin", 4, 9, 2}, {"manrabbit_tail", 4, 15, 2},
        {"silk", 20, 1, 2}, {"houndstooth", 5, 16, 2}, {"saltrock", 5, 4, 2}, {"redgem", 1, 60, 2},
        {"svd_wanderer_unlock_stone", 1, 120, 3}, {"svd_wanderer_stall_permit", 1, 240, 3}, {"townportaltalisman", 5, 10, 3},
        {"greenamulet", 1, 420, 4}, {"greenstaff", 1, 420, 4}, {"svd_territory_core", 1, 540, 4},
        {"svd_farm_basic_sketch", 1, 180, 2}, {"svd_farm_advanced_sketch", 1, 540, 3}, {"svd_meatrack_sketch", 1, 540, 3},
    }),
    merchant(2, "misc", T("杂物商人"), "honeycomb", {
        {"stinger", 40, 1, 1}, {"charcoal", 40, 1, 1}, {"ash", 40, 1, 1}, {"petals", 20, 1, 1},
    }, {
        {"beardhair", 10, 2, 2}, {"boneshard", 5, 10, 2}, {"honeycomb", 1, 60, 3}, {"cutreeds", 10, 2, 2},
    }, {
        {"moonrocknugget", 5, 8, 2}, {"walrus_tusk", 1, 120, 3}, {"driftwood_log", 1, 1, 1}, {"pinecone", 40, 1, 1},
        {"moonglass", 8, 4, 2}, {"jellybean", 1, 20, 4}, {"hivehat", 1, 500, 4}, {"shroom_skin", 1, 300, 4},
        {"bluegem", 1, 60, 2}, {"svd_wanderer_unlock_stone", 1, 120, 3}, {"lureplantbulb", 1, 100, 3}, {"lifeinjector", 5, 2, 2},
        {"mosquitosack", 8, 5, 2}, {"glommerfuel", 4, 20, 3}, {"steelwool", 4, 30, 3}, {"svd_meatrack_sketch", 1, 540, 3},
        {"svd_territory_core", 1, 540, 4}, {"krampus_sack", 1, 540, 4},
    }),
    merchant(3, "forager", T("采集商人"), "berries", {
        {"pinecone", 40, 1, 1}, {"acorn", 40, 2, 1}, {"cutreeds", 10, 3, 2}, {"berries", 40, 1, 1},
    }, {
        {"dug_berrybush", 5, 5, 2}, {"dug_grass", 5, 10, 2}, {"dug_sapling", 5, 10, 2}, {"guano", 5, 5, 2},
    }, {
        {"boneshard", 5, 10, 2}, {"purplegem", 1, 90, 3}, {"spoiled_food", 10, 3, 1}, {"dug_berrybush2", 5, 5, 2},
        {"dug_sapling_moon", 5, 10, 2}, {"dug_berrybush_juicy", 5, 20, 3}, {"twiggy_nut", 5, 20, 3}, {"palmcone_seed", 5, 20, 3},
        {"dug_monkeytail", 5, 30, 3}, {"lureplantbulb", 1, 100, 3},
        {"dug_rock_avocado_bush", 20, 30, 4, "dug_rock_avocado_bush_bulk"}, {"dug_rock_avocado_bush", 5, 60, 3},
        {"mandrake", 1, 200, 4}, {"barnacle", 5, 10, 2}, {"lightbulb", 10, 3, 1}, {"wormlight", 5, 10, 2},
        {"wormlight_lesser", 5, 5, 1}, {"foliage", 40, 1, 1}, {"carrot", 20, 2, 1}, {"green_cap", 5, 3, 2},
        {"red_cap", 5, 2, 1}, {"blue_cap", 5, 3, 2}, {"moon_cap", 5, 6, 2}, {"moon_tree_blossom", 5, 6, 2},
        {"cave_banana", 10, 3, 2}, {"dug_bananabush", 5, 60, 3}, {"rock_avocado_fruit", 5, 9, 1},
        {"petals", 10, 2, 1}, {"petals_evil", 10, 4, 2}, {"fig", 5, 6, 2}, {"bullkelp_root", 5, 10, 2},
        {"svd_wanderer_unlock_stone", 1, 120, 3}, {"ice", 40, 3, 1}, {"dug_marsh_bush", 10, 10, 1}, {"svd_territory_core", 1, 540, 4},
    }),
    merchant(4, "farmer", T("农业商人"), "seeds", {
        {"seeds", 5, 2, 2}, {"poop", 5, 5, 2}, {"forgetmelots", 5, 5, 1}, {"carrot_seeds", 40, 1, 1},
    }, {
        {"plantregistryhat", 1, 60, 2}, {"corn_seeds", 20, 2, 1}, {"tillweed", 5, 10, 2}, {"durian", 5, 20, 2},
    }, {
        {"nutrientsgoggleshat", 1, 180, 3}, {"svd_farm_basic_sketch", 1, 180, 2}, {"svd_farm_advanced_sketch", 1, 540, 3},
        {"firenettles", 5, 5, 1}, {"potato", 5, 40, 3}, {"watermelon", 5, 20, 1}, {"pumpkin", 5, 30, 2},
        {"pomegranate", 5, 30, 2}, {"dragonfruit", 1, 180, 3}, {"tomato", 4, 20, 2}, {"asparagus", 5, 20, 1},
        {"pepper", 5, 20, 1}, {"eggplant", 5, 40, 2}, {"garlic", 5, 20, 1}, {"onion", 5, 20, 1}, {"svd_territory_core", 1, 540, 4},
        {"mandrake", 1, 200, 4}, {"tillweed", 5, 8, 1}, {"greengem", 1, 360, 4}, {"svd_wanderer_unlock_stone", 1, 120, 3},
    }),
    merchant(5, "materials", T("素材商人"), "silk", {
        {"beefalowool", 20, 1, 1}, {"horn", 1, 10, 2}, {"pigskin", 4, 9, 2}, {"silk", 10, 1, 1},
    }, {
        {"manrabbit_tail", 4, 15, 2}, {"cookiecuttershell", 5, 2, 1}, {"spidergland", 10, 4, 2}, {"tallbirdegg", 1, 20, 2},
    }, {
        {"spiderhat", 1, 40, 2}, {"spidereggsack", 1, 60, 2}, {"gears", 1, 60, 3}, {"stinger", 40, 1, 1}, {"boneshard", 5, 10, 2},
        {"lightninggoathorn", 1, 20, 2}, {"houndstooth", 5, 16, 2}, {"livinglog", 5, 16, 3}, {"minotaurhorn", 1, 1000, 4}, {"deerclops_eyeball", 1, 1000, 4},
        {"goatmilk", 5, 30, 2}, {"feather_canary", 2, 50, 3}, {"feather_crow", 5, 25, 2}, {"feather_robin", 10, 15, 1},
        {"nightmarefuel", 8, 3, 2}, {"beardhair", 10, 2, 2}, {"dragon_scales", 1, 1000, 4}, {"furtuft", 5, 30, 2}, {"bearger_fur", 1, 1000, 4},
        {"goose_feather", 10, 30, 3}, {"malbatross_feather", 10, 30, 3}, {"malbatross_beak", 1, 300, 4}, {"gnarwail_horn", 2, 60, 2},
        {"glommerfuel", 4, 20, 3}, {"glommerwings", 1, 30, 3}, {"lureplantbulb", 1, 100, 3}, {"milkywhites", 5, 10, 2},
        {"tentaclespots", 5, 10, 1}, {"mosquitosack", 5, 10, 2}, {"walrus_tusk", 1, 120, 3}, {"steelwool", 4, 30, 3}, {"svd_wanderer_unlock_stone", 1, 120, 3},
        {"yellowgem", 1, 180, 3}, {"butter", 1, 50, 2}, {"butterflywings", 5, 4, 1}, {"moonbutterflywings", 5, 8, 2},
        {"rottenegg", 10, 5, 2}, {"bird_egg", 10, 3, 1}, {"slurtle_shellpieces", 8, 5, 3}, {"svd_territory_core", 1, 540, 4},
    }),
    merchant(6, "food", T("白饭商人"), "meat", {
        {"meat", 20, 6, 2}, {"smallmeat", 20, 4, 1}, {"monstermeat", 20, 3, 1}, {"batwing", 5, 5, 2},
    }, {
        {"fishmeat", 5, 6, 1}, {"perogies", 5, 10, 2}, {"honey", 10, 1, 1}, {"drumstick", 5, 5, 2},
    }, {
        {"butter", 1, 50, 2}, {"butterflywings", 5, 4, 1}, {"moonbutterflywings", 5, 8, 2}, {"bird_egg", 10, 3, 1},
        {"svd_wanderer_unlock_stone", 1, 120, 3}, {"deerclops_eyeball", 1, 1000, 4}, {"mandrakesoup", 1, 50, 3},
        {"svd_meatrack_sketch", 1, 540, 4}, {"plantmeat", 5, 10, 2}, {"svd_territory_core", 1, 540, 4},
        {"gears", 1, 60, 3}, {"wintersfeastfuel", 5, 20, 2},
    }),
    merchant(7, "beginner", T("新手商人"), nil, {
        {"meatballs", 10, 4}, {"sweettea", 10, 8}, {"healingsalve", 10, 4}, {"lifeinjector", 10, 8},
        {"axe", 10, 1}, {"pickaxe", 10, 1}, {"spear", 10, 3}, {"torch", 10, 1}, {"heatrock", 10, 5},
        {"armorwood", 10, 5}, {"backpack", 10, 4},
    }),
}

-- GPT keeps its original 60-coin rotation at cell 9. A separate catalog
-- entry leaves that pool, Kimi's import price and existing stock keys intact.
local builder_gears = product({"gears", 1, 120, 3})
builder_gears.unlock = 6
table.insert(types[1].catalog, builder_gears)

-- Kimi's first nine cells are stable. New offers come after the original random cell.
local special = merchant(8, "special", T("特殊品商人"), "blueprint", {
    {"svd_wanderer_unlock_stone", 1, 500, 2}, {"svd_territory_core", 1, 2000, 3},
    {"svd_farm_basic_sketch", 1, 500, 2}, {"svd_meatrack_sketch", 1, 2000, 4},
}, {
    {"svd_wanderer_stall_permit", 1, 1000, 3}, {"svd_farm_advanced_sketch", 1, 3000, 4},
    {"svd_sprinkler2_sketch", 1, 250, 3}, {"svd_rod_sketch", 1, 800, 4},
}, {}, true)
types[8]=special
local function append_offer(row, level)
    local offer=product(row)
    offer.unlock=level
    table.insert(special.catalog,offer)
end
append_offer({"svd_keg_sketch",1,800,3},6)
append_offer({"svd_solar_sketch",1,600,4},7)
append_offer({"svd_storage_sketch",1,400,3},8)
append_offer({"svd_sprinkler1_sketch",1,80,2})

-- Kimi's full catalog sets the price even before a permanent slot is unlocked.
-- Keep the canonical product key so daily purchase records survive upgrades.
-- Basis points per roll on standard stalls. Lottery tickets are independent.
local chance = {
    svd_farm_basic_sketch=100, svd_farm_advanced_sketch=25, svd_meatrack_sketch=25,
    svd_sprinkler1_sketch=200, svd_sprinkler2_sketch=100, svd_rod_sketch=50,
    svd_keg_sketch=125, svd_solar_sketch=50, svd_storage_sketch=75,
    svdpower_battery=100,
}
local function add_specials(def)
    local function add(offer)
        offer.chance=assert(chance[offer.prefab])
        assert(not def.random_by_key[offer.key], offer.key)
        def.random_by_key[offer.key]=offer
        table.insert(def.random_goods,offer)
    end
    for _,entry in ipairs(special.catalog) do
        if entry.prefab and entry.prefab:match("_sketch$") then
            -- Preserve each original quote. Distinct keys let the same item roll at either price.
            local key=def.random_by_key[entry.prefab] and entry.prefab.."_half" or entry.prefab
            add(product({entry.prefab,1,entry.price/2,entry.rarity,key}))
        end
    end
    add(product({"svdpower_battery",1,60,3}))
end
local fixed_prices={}
for _,item in ipairs(special.catalog) do
    if item.prefab then fixed_prices[item.prefab]=item.price end
end
local imported={}
for id=1,6 do
    add_specials(types[id])
    for _,entry in ipairs(types[id].random_goods) do
        -- The discount pool already supplies a single copy of each Kimi plan.
        if entry.rarity>=3 and (entry.chance or not entry.prefab:match("_sketch$")) then
            local key=string.format("%s_%d_%d_%d",entry.prefab,entry.rarity,entry.price,entry.daily_limit)
            if not imported[key] then
                -- Keep the original offer key for saved rotations and daily stock.
                local price=fixed_prices[entry.prefab] or entry.price*10
                local v=product({entry.prefab,entry.daily_limit,price,entry.rarity,key})
                v.imported=true
                special.random_by_key[key]=v
                table.insert(special.random_goods,v)
                imported[key]=true
            end
        end
    end
end

-- The beginner merchant's established save ID is not part of the stall pool.
local wanderer_ids = { 1, 2, 3, 4, 5, 6, 8, 9 }
local rarity_weights = { 80, 15, 4, 1 }

local function roll_random_product(def, excluded_prefab)
    local groups = { {}, {}, {}, {} }
    local special_roll = def.id~=8 and def.random_unlock and math.random(10000) or nil
    for _, item in ipairs(def.random_goods) do
        if item.prefab ~= excluded_prefab then
            if item.chance then
                special_roll=special_roll-item.chance
                if special_roll<=0 then return item end
            else
                local group = groups[item.rarity]
                group[#group + 1] = item
            end
        end
    end
    local weight = 0
    for level, group in ipairs(groups) do
        if #group > 0 then weight = weight + rarity_weights[level] end
    end
    if weight == 0 then return nil end
    local roll = math.random(weight)
    for level, group in ipairs(groups) do
        if #group > 0 then
            roll = roll - rarity_weights[level]
            if roll <= 0 then return group[math.random(#group)] end
        end
    end
end

-- Retain the published lottery scope (types 1..8), one ticket per prefab.
local lottery = { random_goods = {} }
do
    local listed = {}
    for _, merchant_type in ipairs(types) do
        for _, catalog in ipairs({ merchant_type.catalog, merchant_type.random_goods }) do
            for _, offer in ipairs(catalog) do
                if offer.prefab ~= nil then
                    local rarity = offer.rarity or 1
                    local entry = listed[offer.prefab]
                    if entry == nil then
                        entry = { prefab = offer.prefab, rarity = rarity }
                        listed[offer.prefab] = entry
                        table.insert(lottery.random_goods, entry)
                    else
                        entry.rarity = math.max(entry.rarity, rarity)
                    end
                end
            end
        end
    end
end

local regular,random={},{}
for _,r in ipairs(require("svdf_data").list) do
 if r.seed then
  -- Limits count seeds, while the price applies to the whole pack.
  local row={r.seed,r.limit,r.price,r.tier,pack=r.pack}
  icon_atlas[r.seed..".tex"]="images/svdf.xml"
  table.insert(random,row)
  if not r.rare then table.insert(regular,row) end
 end
end
local mm=merchant(9,"minimax",T("种子商人","Seed Merchant").." MiniMax","seeds",regular,{},random,true)
types[9]=mm
mm.random_unlock=5
mm.catalog[#mm.catalog].unlock=5
add_specials(mm)
for j=1,4 do mm.catalog[4+j].unlock=j end

-- Derive the actual number of stone slots per seller, without counting free rows.
for _,def in ipairs(types) do
    def.unlocks={}
    def.max_unlock=0
    for i,entry in ipairs(def.catalog) do
        if entry.random then def.random_position=9 end
        if entry.unlock then
            assert(not def.unlocks[entry.unlock],def.key)
            def.unlocks[entry.unlock]=entry
            def.max_unlock=math.max(def.max_unlock,entry.unlock)
        end
    end
    for level=1,def.max_unlock do assert(def.unlocks[level],def.key) end
end
return {
    types = types,
    beginner_id = 7,
    builder_id = 1,
    RollWandererType = function() return wanderer_ids[math.random(#wanderer_ids)] end,
    random_refresh_cost = 50,
    RollRandomProduct = roll_random_product,
    RollLottery = function() return roll_random_product(lottery) end,
}
