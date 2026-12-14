local function c(amount)
    return { reward = "coins", amount = amount }
end

local function item(prefab)
    return { reward = "item", item = prefab, amount = 1 }
end

local function event(id, name, count)
    return { id = id, requirements = { { event = name, required = count or 1, label = "完成次数" } } }
end

local function submit(id, prefab, count, alternative)
    if type(prefab) ~= "string" then count, prefab = prefab, id end
    return { id = id, requirements = { { prefab = prefab, required = count or 1, alternative = alternative } } }
end

local function task(definition, description, ...)
    definition.description = description
    definition.rewards = { ... }
    return definition
end

local PERMIT = item("svd_wanderer_stall_permit")
local UNLOCK = item("svd_wanderer_unlock_stone")
local trap_rabbit = event("trap_rabbit", "trap_rabbit")
trap_rabbit.requirements[#trap_rabbit.requirements + 1] = { prefab = "rabbit", required = 1, after_event = true }
local bounty = { id = "bounty", repeat_event = "kill_creature", requirements = {} }

return {
    { weight = 50, rarity = "普通", tasks = {
        task(event("spider", "kill_spider"), "击杀一只蜘蛛，普通，金币10。", c(10)),
        task(trap_rabbit, "用陷阱抓住并提交一只兔子，普通，金币20。", c(20)),
        task(event("pick_berry", "pick_berry"), "采集1个浆果或多汁浆果，普通，金币5。", c(5)),
        task(event("roast", "roast_food"), "烤制一个任意食物，普通，金币5。", c(5)),
        task(event("trees", "chop_tree", 5), "砍倒5棵树，普通，金币5。", c(5)),
        task(event("pick_grass", "pick_grass", 5), "采集5颗草，普通，金币5。", c(5)),
        task(event("mine", "mine_rock"), "敲开一个任意矿石或石头，普通，金币10。", c(10)),
        task(submit("honey"), "提交1个蜂蜜，普通，金币5。", c(5)),
        task(submit("silk"), "提交1个蜘蛛丝，普通，金币10。", c(10)),
        task(event("five_spiders", "kill_spider", 5), "击杀5个蜘蛛，普通，金币20。", c(20)),
        task(event("pond_fish", "pond_fish"), "用钓竿从池塘钓一条鱼，普通，金币5。", c(5)),
        task(event("ocean_fish", "ocean_fish"), "用海钓竿从海洋钓一条海鱼，普通，10金币。", c(10)),
        task(submit("monstermeat", 5), "提交5个怪物肉，普通，10金币。", c(10)),
        task(event("torch_tree", "torch_tree"), "用火把点燃一棵树并砍倒它，普通，8金币。", c(8)),
        task(submit("twigs_bulk", "twigs", 100), "提交100个小树枝，普通，解锁石1个。", UNLOCK),
        task(submit("seeds", 5), "提交5个种子，普通，金币5。", c(5)),
        task(event("peaceful", "peaceful_dawn"), "整日未砍树、未挖矿、未击杀任何生物，普通，金币30。", c(30)),
        task(event("feed_pig", "feed_pig"), "喂给猪人1个花瓣，普通，金币5。", c(5)),
        task(submit("twigs", 5), "提交5个小树枝，普通，金币5。", c(5)),
        task(submit("rocks", 5), "提交5个岩石，普通，金币10。", c(10)),
        task(submit("nitre"), "提交1个硝石，普通，金币5。", c(5)),
        task(event("trade", "merchant_trade"), "与商人交易1次，普通，金币5。", c(5)),
        task(event("wake", "wake_merchant"), "夜晚吵醒1次商人，普通，金币5。", c(5)),
    } },
    { weight = 30, rarity = "稀有", tasks = {
        task(submit("berries", 5), "提交5个浆果，稀有，金币20。", c(20)),
        task(submit("carrot", 5), "提交5个胡萝卜，稀有，金币20，商人图纸1张。", c(20), item("svd_wanderer_stall_sketch")),
        task(submit("tomato", 5), "提交5个番茄，稀有，金币40。", c(40)),
        task(submit("watermelon", 5), "提交5个西瓜，稀有，金币40。", c(40)),
        task(submit("pumpkin", 5), "提交5个南瓜，稀有，金币40。", c(40)),
        task(submit("potato", 5), "提交5个土豆，稀有，解锁石1个。", UNLOCK),
        task(submit("tomato_bulk", "tomato", 20), "提交20个番茄，稀有，金币80", c(80)),
        task(submit("watermelon_bulk", "watermelon", 20), "提交20个西瓜，稀有，金币80", c(80)),
        task(submit("pumpkin_bulk", "pumpkin", 20), "提交20个南瓜，稀有，金币80", c(80)),
        task(submit("pondfish", 4), "提交4条淡水鱼，稀有，解锁石1个。", UNLOCK),
        task(submit("fishmeat_small", 4), "提交4条小鱼块，稀有，金币40。", c(40)),
        task(submit("potato_bulk", "potato", 20), "提交20个土豆，稀有，金币100。", c(100)),
        task(event("tallbird", "kill:tallbird"), "击杀1个高鸟，稀有，金币30。", c(30)),
        task(submit("tallbirdegg"), "提交1个高鸟蛋，稀有，摊位证明1个。", PERMIT),
        task(event("werepig", "kill:werepig"), "击杀1个疯猪，稀有，金币30。", c(30)),
    } },
    { weight = 15, rarity = "罕见", tasks = {
        task(bounty, "杀死任意生物，罕见，每杀死1个生物获得1金币。", c(1)),
        task(submit("dragonfruit", 5), "提交5个火龙果，罕见，摊位证明1个。", PERMIT),
        task(submit("unlock", "svd_wanderer_unlock_stone", 1), "提交1颗解锁石，罕见，300金币。", c(300)),
        task(event("freight_logs", "freight_logs"), "铁路货运站一次运输180个木头，罕见，300金币。", c(300)),
    } },
    { weight = 5, rarity = "极其罕见", tasks = {
        task(submit("mandrake_trunk", "trunk_summer", 1, "trunk_winter"), "提交1根象鼻/冬象鼻，极其罕见，曼德拉草1个。", item("mandrake")),
        task(submit("core_trunk", "trunk_summer", 1, "trunk_winter"), "提交1根象鼻/冬象鼻，极其罕见，领地石核心1个。", item("svd_territory_core")),
    } },
}
