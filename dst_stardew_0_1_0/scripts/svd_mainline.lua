local M = {
    tutorial_logs = 10,
    boss_index = 18,
    logistics_index = 12,
    shipping_total_index = 19,
    logistics_tip = "把采摘祭坛自动采集的货物交给火鸡和火车运输，顺序不限。可以手动给祭坛补同类物品凑满1金币，送到收购箱后等结算。",
    hounds_index = 15,
    merchant_blueprint_tip = "在物品栏右键点击「商人蓝图」学习，再从制造栏建造随机商人。",
}

local BOSSES = {
    winter = { "deerclops", "deerclops_eyeball", "击败巨鹿", "在冬季击败巨鹿袭击，并提交一个巨鹿眼球，奖励一个巨鹿眼球和一根唤星者法杖和300金币" },
    autumn = { "bearger", "bearger_fur", "击败熊獾", "在秋季找到并击败熊獾，并提交一个熊獾皮，奖励一个熊獾皮和一根唤星者法杖和300金币" },
    summer = { "dragonfly", "dragon_scales", "击败龙蝇", "在夏季找到并击败火蜻蜓，并提交一个龙蝇鳞片，奖励一个龙蝇鳞片和一根唤星者法杖和300金币" },
    spring = { "moose", "goose_feather", "击败麋鹿鹅", "在春季找到并击败麋鹿鹅，并提交一根麋鹿鹅羽毛，奖励一根麋鹿鹅羽毛和一根唤星者法杖和300金币" },
}

local DESCRIPTIONS = {
    [1] = "采集1根草并提交给任务板，奖励1份完整领地石材料和10金币。",
    [2] = "建造1个领地石，并从商人购买1个斧头1个火把，奖励10金币。",
    [3] = "砍木头以建造1个收购箱并放入10个木头，次日售出奖励20金币和4岩石",
    [4] = "找兑换商人获取1黄金，建造1个科学机器，奖励1份完整商人材料和10金币。",
    [5] = "学习奖励的商人图纸，然后在领地内建造1个商人，购买1次商品，奖励2颗商人的解锁石和50金币。",
    [6] = "给予商人1颗解锁石以解锁商品，奖励1张摊位证明和2颗商人的解锁石。",
    [7] = "建造1个宝箱以存储暂时用不到的物品，奖励50金币。",
    [8] = "建造1个炼金引擎以解锁铁路与物流，奖励50金币和1个齿轮1个红宝石5个木板。",
    [9] = "建造并使用采摘祭坛，完成一次自动采集，奖励1张摊位证明和50金币。",
    [10] = "建造并使用搬运火鸡，从采摘祭坛搬运物品到收购箱自动出售，奖励1张摊位证明和50金币。注：普通搬运火鸡需要添加金块作为燃料，允许手动给祭坛添加物品以满足最低售价要求",
    [11] = "制造1个铁轨铺设工具，建造并使用铁路与货运站完成一次自动运货(注意货运站运货需要在标记区建造箱子或任意容器)，鼠标滚轮和R键可以调整货运站建设方向，奖励50金币和1张摊位证明",
    [12] = "组合使用采摘祭坛、搬运火鸡、铁路、货运站、收购箱完成一次自动运货出售，奖励300金币。注：允许手动给祭坛添加物品以满足最低售价要求",
    [13] = "建造1个晒肉架，1个烹饪锅，并提交1个任意肉干，1个果酱，奖励1张摊位证明和50金币",
    [14] = "寻找蜘蛛巢，击杀1个蜘蛛并提交1个怪物肉，奖励6个蜘蛛丝和4颗商人的解锁石。",
    [15] = "击杀3只猎狗或击败一轮定期猎狗袭击，奖励1张摊位证明和50金币。",
    [16] = "提交100个金块，奖励1颗领地石核心和300金币",
    [17] = "建造1个蒸汽机及相应取货区箱子，给箱子投入金块或蓄电池作为燃料，建造1个电线杆以广域配电，在电线杆范围内建造电灯，奖励自动金块提取箱图纸",
    [19] = "累计通过收购箱获得3000金币，奖励高级收购箱图纸",
}

local function item(prefab, amount)
    return { reward = "item", item = prefab, amount = amount or 1 }
end

local function coins(amount)
    return { reward = "coins", amount = amount }
end

local function submit(prefab, required)
    return { prefab = prefab, required = required or 1 }
end

local function objective(event, label, required)
    return { event = event, label = label, required = required or 1 }
end

local function build(prefab, label)
    return objective("build:" .. prefab, label)
end

local PERMIT = item("svd_wanderer_stall_permit")
local TUTORIAL = {
    { { submit("cutgrass") }, { item("svd_territory_core"), item("log", 2), item("rocks", 2), coins(10) } },
    { { build("svd_territory_stone", "建造领地石"), objective("buy_axe", "从商人购买斧头"),
        objective("buy_torch", "从商人购买火把") }, { coins(10) } },
    { { build("svd_shipping_bin", "建造收购箱"), objective("logs_sold", "寄售10个木头并结算") }, { coins(20), item("rocks", 4) } },
    { { objective("exchange_gold", "从兑换商人取得黄金"), build("researchlab", "建造科学机器") }, {
        item("svd_wanderer_stall_sketch"), item("boards", 4), item("cutstone", 2),
        item("rope", 2), PERMIT, coins(10),
    } },
    { { build("svd_wanderer_stall", "建造商人"), objective("buy_merchant", "从商人处购买商品") }, { item("svd_wanderer_unlock_stone", 2), coins(50) } },
    { { objective("unlock_stall", "解锁商品") }, { PERMIT, item("svd_wanderer_unlock_stone", 2) } },
    { { build("treasurechest", "建造宝箱") }, { coins(50) } },
    { { build("researchlab2", "建造炼金引擎") }, { coins(50), item("gears"), item("redgem"), item("boards", 5) } },
    { { objective("auto_harvest", "采摘祭坛收到自动采集的货物") }, { PERMIT, coins(50) } },
    { { objective("turkey_altar_sale", "火鸡从采摘祭坛送货到收购箱并结算") }, { PERMIT, coins(50) } },
    { { objective("craft:svdrail_track_tool", "制造铁轨铺设工具"),
        objective("rail_delivery", "货车自动卸货一次") }, { coins(50), PERMIT } },
    { { objective("pipeline_sale", "采集物经火鸡和铁路搬运后，由收购箱结算一次") }, { coins(300) } },
    { { build("meatrack", "建造晒肉架"), build("cookpot", "建造烹饪锅"),
        { prefab = "meat_dried", alternatives = { "smallmeat_dried", "monstermeat_dried" }, label = "任意肉干", required = 1 },
        submit("jammypreserves") },
        { PERMIT, coins(50) } },
    { { objective("kill_spider", "击杀蜘蛛"), submit("monstermeat") }, { item("silk", 6), item("svd_wanderer_unlock_stone", 4) } },
    { { objective("kill_hound", "击败猎狗或完成一轮定期袭击", 3) }, { PERMIT, coins(50) } },
    { { submit("goldnugget", 100) }, { item("svd_territory_core"), coins(300) } },
    { { build("svdpower_steam", "建造蒸汽机"), objective("steam_fueled", "蒸汽机从箱子取用燃料"),
        build("svdpower_pole", "建造电线杆"), objective("power_lamp_covered", "电灯接入电线杆范围") },
        { item("svdpower_gold_extractor_sketch") } },
    false,
    { { objective("shipping_coin_total", "收购箱累计结算金币", 3000) }, { item("svd_shipping_bin_advanced_sketch") } },
}

M.tutorial_count = #TUTORIAL
M.build_events = { steam_fueled = true, power_lamp_covered = true, ["craft:svdrail_track_tool"] = true }
for _, definition in ipairs(TUTORIAL) do
    for _, entry in ipairs(definition and definition[1] or {}) do
        if entry.event ~= nil and entry.event:sub(1, 6) == "build:" then M.build_events[entry.event] = true end
    end
end

function M.Open(index, season)
    local definition, description = TUTORIAL[index], DESCRIPTIONS[index]
    if index == M.boss_index then
        local boss = BOSSES[season] or BOSSES.autumn
        definition = { { objective("kill:" .. boss[1], boss[3]), submit(boss[2]) },
            { item(boss[2]), item("yellowstaff"), coins(300) } }
        description = boss[4]
    end
    local quest = {
        kind = "main", id = "main_" .. index, description = description,
        requirements = {}, rewards = definition[2], claimed = false,
    }
    if index == M.boss_index then quest.season = season end
    for n, entry in ipairs(definition[1]) do
        quest.requirements[n] = {
            event = entry.event, label = entry.label, prefab = entry.prefab, alternatives = entry.alternatives,
            required = entry.required, progress = 0,
        }
    end
    return quest
end

function M.Next(index)
    return math.min(index + 1, M.tutorial_count + 1)
end

return M
