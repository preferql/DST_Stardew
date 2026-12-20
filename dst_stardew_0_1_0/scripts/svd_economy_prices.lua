-- Per-item prices derived from 经济系统构想/价格表.txt bundle quantities and coin totals.
-- Groups below one coin stay in the bin. Sold fractions carry over.
local unit_prices = {
    heatrock=.5, svdpower_battery=2,
    -- 10% of the lowest shop quote. Iridium uses the last 400-coin offer before retirement.
    svd_sprinkler1_sketch=4, svd_sprinkler2_sketch=12.5, svd_sprinkler3_sketch=40,
    svd_keg_sketch=40, svd_rod_sketch=40, svd_solar_sketch=30, svd_storage_sketch=20,
    svd_reserved_one_sketch=12.5, svd_reserved_two_sketch=40,
    svd_farm_basic_sketch=10,
    svd_wanderer_unlock_stone=20,
    svd_wanderer_stall_permit=40,
    svd_farm_advanced_sketch=80,
    svd_territory_core=80,
    svd_meatrack_sketch=80,
    -- Transistors have no posted price. Their gold and cut stone cost 4.6 coins.
    svdpower_turkey=16, svd_gold_turkey=22, svdrail_track_tool=14,
    boards=.4, rope=.15, cutstone=.6, papyrus=.8,
    healingsalve_acid=2,
    firenettles_dried=.25,
    firenettles=.25,
    goldnugget=2,
    log=.1,
    livinglog=.4,
    driftwood_log=.2,
    cutgrass=.05,
    twigs=.05,
    charcoal=.05,
    stinger=.05,
    pinecone=.05,
    ash=.05,
    cutreeds=.2,
    boneshard=.2,
    foliage=.05,
    palmcone_seed=.05,
    palmcone_scale=.05,
    foliage_dried=.1,
    rocks=.2,
    marble=.8,
    thulecite_pieces=.4,
    thulecite=.8,
    flint=.2,
    moonrocknugget=.2,
    moonglass=.4,
    nitre=.4,
    lifeinjector=.8,
    gunpowder=.8,
    healingsalve=.8,
    spidergland=.4,
    saltrock=.4,
    bluegem=.5,
    redgem=.5,
    purplegem=.8,
    greengem=.8,
    orangegem=.8,
    yellowgem=.8,
    honeycomb=10,
    reeds=.2,
    walrus_tusk=10,
    spidereggsack=5,
    gears=10,
    beeswax=10,
    bullkelp_root=1,
    trunk_summer=5,
    trunk_winter=5,
    royal_jelly=10,
    dug_berrybush=1,
    dug_berrybush2=1,
    dug_berrybush_juicy=1,
    dug_grass=1,
    dug_marsh_bush=1,
    dug_monkeytail=1,
    dug_rock_avocado_bush=2,
    dug_sapling=1,
    dug_sapling_moon=1,
    dug_trap_starfish=2,
    feather_canary=2.5,
    feather_crow=1,
    feather_robin=.5,
    feather_robin_winter=2,
    carrot=.25,
    corn=.5,
    fig=.5,
    forgetmelots=.25,
    forgetmelots_dried=.5,
    tillweed=.5,
    tillweed_dried=.5,
    tillweedsalve=1,
    barnacle=1,
    watermelon=1,
    potato=1,
    pumpkin=1,
    tomato=1,
    asparagus=1,
    pepper=1,
    eggplant=1,
    durian=1,
    pomegranate=1,
    garlic=1,
    onion=1,
    dragonfruit=1, garlic_cooked=1, dragonfruit_cooked=1, cave_banana_cooked=.2,
    silk=.1,
    nightmarefuel=.2,
    beefalowool=.1,
    horn=1,
    lightninggoathorn=1,
    houndstooth=.4,
    cookiecuttershell=.2,
    slurtle_shellpieces=.5,
    gnarwail_horn=2,
    manrabbit_tail=.5,
    tentaclespots=.25,
    mosquitosack=.5,
    goatmilk=2,
    bonestew=8,
    meat=2,
    honeyham=4,
    dragonpie=2,
    frogglebunwich=2,
    stuffedeggplant=2,
    fishsticks=2,
    meatballs=2,
    bunnystew=2,
    justeggs=2,
    ratatouille=4,
    fruitmedley=2,
    frozenbananadaiquiri=2,
    kabobs=2,
    shroomcake=2,
    asparagussoup=2,
    powcake=1,
    monsterlasagna=1,
    taffy=4,
    leafloaf=4,
    leafymeatburger=9,
    unagi=4,
    ceviche=2,
    bananapop=4,
    guacamole=4,
    fishtacos=4,
    hotchili=.2,
    wetgoop=.2,
    honeynuggets=3,
    bananajuice=3,
    barnaclepita=4.5,
    californiaroll=4.5,
    figkabab=4.5,
    barnaclesushi=4.5,
    pepperpopper=4.5,
    watermelonicle=4.5,
    mashedpotatoes=4.5,
    salsa=4.5,
    vegstinger=4.5,
    trailmix=1.5,
    butterflymuffin=1.5,
    jammypreserves=1.5,
    sweettea=1.5,
    beefalotreat=1.5,
    pumpkincookie=3,
    surfnturf=9,
    barnaclinguine=9,
    lobsterbisque=4.5,
    jellybean=4.5,
    barnaclestuffedfishhead=9,
    lobsterdinner=9,
    flowersalad=4.5,
    seafoodgumbo=4.5,
    icecream=4.5,
    perogies=3,
    baconeggs=4.5,
    turkeydinner=9,
    koalefig_trunk=10,
    waffles=20/2,
    talleggs=20,
    mandrakesoup=20,
    butter=5,
    bearger_fur=20,
    mandrake=10,
    deerclops_eyeball=20,
    dragon_scales=20,
    furtuft=.5,
    glommerfuel=2,
    goose_feather=.5,
    malbatross_feather=.5,
    malbatross_beak=20,
    lureplantbulb=10,
    minotaurhorn=20,
    opalpreciousgem=10,
    panflute=10,
    shroom_skin=20,
    steelwool=5,
    eyeturret_item=40,
    meat_dried=4,
    cookedmeat=2, cookedsmallmeat=1, cookedmonstermeat=.25,
    drumstick_cooked=1, batwing_cooked=1, fishmeat_cooked=1, fishmeat_small_cooked=1,
    pigskin=4,
    plantmeat=2,
    plantmeat_cooked=2,
    smallmeat_dried=2,
    smallmeat=1,
    drumstick=1,
    batwing=1,
    fishmeat=1,
    bird_egg=.5,
    monstermeat=.25,
    trunk_cooked=1,
    monstermeat_dried=.5,
    milkywhites=1,
    fishmeat_dried=4,
    fishmeat_small_dried=2,
    fishmeat_small=1,
    froglegs=1,
    wobster_sheller_dead=3,
    pondeel=8,
    eel_cooked=4,
    spoiled_food=.1,
    spoiled_fish=.1,
    spoiled_fish_small=.1,
    rottenegg=.1,
    lightbulb=.1,
    poop=.2,
    guano=.4,
    acorn=.1,
    acorn_cooked=.1,
    berries=.1,
    berries_cooked=.1,
    berries_juicy=.1,
    moon_tree_blossom=.2,
    moon_tree_blossom_dried=.2,
    moonbutterflywings=.2,
    berries_juicy_cooked=.1,
    rock_avocado_fruit=.1,
    rock_avocado_fruit_ripe=.1,
    rock_avocado_fruit_ripe_cooked=.1,
    ice=.1,
    petals_evil=.2,
    petals_evil_dried=.4,
    petals=.1,
    petals_dried=.2,
    cutlichen=.1,
    succulent_picked=.1,
    succulent_picked_dried=.2,
    kelp=.1,
    kelp_cooked=.1,
    kelp_dried=.2,
    butterflywings=.2,
    honey=.2,
    red_cap=.2,
    green_cap=.2,
    blue_cap=.2,
    moon_cap=.2,
    cactus_meat=.4,
    cave_banana=.2,
    wormlight=2,
    cactus_flower=1,
    wormlight_lesser=1,
    fireflies=.5,
    killerbee=.125,
    mole=2
}
for _,r in ipairs(require("svdf_data").list) do if not r.native and r.sale>0 then unit_prices[r.id]=r.sale end if r.out and r.bottle>0 then unit_prices[r.out]=r.bottle end end
local Farming=require("svd_farming_rules")
for _,r in ipairs(require("svdf_data").list) do
    if r.seed and r.sale>0 then
        for g,k in ipairs(Farming.mult) do unit_prices[Farming.Id(r.id,g)]=r.sale*k end
    end
end
local prices = {}
for prefab, price in pairs(unit_prices) do
    prices[prefab] = { quantity = 1, coins = price }
end

local tag_prices = {
    { tag = "blueprint", quantity = 1, coins = 1 },
}

local recipe_table, recipes_by_product

local function recipe_index()
    if recipes_by_product ~= nil and recipe_table == AllRecipes then return recipes_by_product end
    recipe_table, recipes_by_product = AllRecipes, {}
    for name, recipe in pairs(AllRecipes or {}) do
        if recipe.product ~= nil and recipe.placer == nil and #(recipe.ingredients or {}) > 0
            and not name:match("^wanderingtradershop_") and recipe.actionstr ~= "WANDERINGTRADERSHOP"
            and not recipe.limitedamount and not recipe.getlimitedrecipecount and not recipe.manufactured
            and not recipe.is_deconstruction_recipe and not recipe.override_numtogive_fn
            and #(recipe.character_ingredients or {}) == 0 and #(recipe.tech_ingredients or {}) == 0 then
            local list = recipes_by_product[recipe.product] or {}
            list[#list + 1] = recipe
            recipes_by_product[recipe.product] = list
        end
    end
    return recipes_by_product
end

local function material_price(prefab, recipes, visiting)
    if unit_prices[prefab] ~= nil then return unit_prices[prefab] end
    if visiting[prefab] or prefab:match("^svdrail_track_.*_item$") then return end
    visiting[prefab] = true
    local cheapest
    for _, recipe in ipairs(recipes[prefab] or {}) do
        local total = 0
        local count = recipe.numtogive or 1
        if type(count) == "number" and count >= 1 then
            for _, ingredient in ipairs(recipe.ingredients) do
                local cost = ingredient.amount > 0 and material_price(ingredient.type, recipes, visiting) or nil
                if cost == nil then
                    total = nil
                    break
                end
                total = total + cost * ingredient.amount
            end
            if total ~= nil and (cheapest == nil or total / count < cheapest) then cheapest = total / count end
        end
    end
    visiting[prefab] = nil
    return cheapest
end

local function get_price(prefab, item)
    if prices[prefab] ~= nil then return prices[prefab] end
    if item ~= nil and item.HasTag ~= nil then
        for _, entry in ipairs(tag_prices) do
            if item:HasTag(entry.tag) then return entry end
        end
    end
    if type(prefab) ~= "string" then return end
    local price = material_price(prefab, recipe_index(), {})
    return price ~= nil and { quantity = 1, coins = price } or nil
end

local function format_unit_price(entry)
    local unit_price = entry.coins / entry.quantity
    local formatted = string.format("%.4f",unit_price)
    return (formatted:gsub("0+$", ""):gsub("%.$", ""))
end

return { prices = prices, GetPrice = get_price, FormatUnitPrice = format_unit_price }

