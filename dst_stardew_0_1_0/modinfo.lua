local chinese = locale == "zh" or locale == "zht" or locale == "zhr"
local english = {
    ["仅用于测试世界启动时的 Prefab 和组件初始化。"] = "Checks prefab and component initialization when a test world starts.",
    ["仅用于隔离测试世界的两次服务器启动存档往返验证。"] = "Tests saving and loading across two server starts in a dedicated test world.",
    ["伐木及两种搬运火鸡的音量。0 为静音，原版火鸡照常发声。"] = "Volume for logging and hauling turkeys. 0 mutes them. Vanilla Gobblers keep their sounds.",
    ["关闭"] = "Off",
    ["创建测试存档"] = "Create Test Save",
    ["各自使用"] = "Personal",
    ["团队共享"] = "Shared",
    ["团队共享余额，或按任务完成者、收购箱建造者和兑换者分别结算。"] = "Share a team balance or use separate balances for quest rewards, shipping and exchanges.",
    ["存档重载开发验证"] = "Save/Reload Developer Test",
    ["开发者启动检查"] = "Developer Startup Checks",
    ["开启"] = "On",
    ["开启后，地面和海上的铁轨都不会燃烧。"] = "Prevents tracks on land and water from burning.",
    ["控制客运和货运矿车的行驶音效，0 为静音。"] = "Travel sounds for passenger and freight minecarts. 0 mutes both.",
    ["本mod目前可以与棱镜、神话书说、六格装备栏、路牌传送、能力勋章、几何种植、Show Me（Origin)、LOL标记、人物属性显示、自动堆叠等mod兼容。与改变堆叠上限的mod不兼容。\n开局用1根树枝建任务板，再交1根领种子。主线共19步，种植支线独立。日常每天首次手动刷新免费，之后每次50金。收购箱同类满1金出售，成交零头累计。\n关于金币，若金币设定为团队，则任务进度团队共享，任务奖励只有1份。若金币设定为各自使用，则任务进度和任务奖励各自计算。\n二级科技解锁电力设备，电力设备都需要由电线杆接入电网，蒸汽机可用金块或电池。高级避雷针受雷击一天后产出电池。太阳能板白天供4电、黄昏供3电，储能站可存余电补缺。收集全部时薄荷也收取饮品、电池和蜂蜜。\n本mod建筑建造时，可以通过R/鼠标滚轮调整建筑方向和标记区方向。\n\n用收购箱和商人经营基地，再用采集祭坛、货运铁路与电网搭建自动化。\n首发测试版，建议新开世界，无需前置模组。\n\n后续迭代方向：\n①扩展星露谷玩法的收集包，给商人添加好感度系统，升级小摊，添加商人建筑。\n②增加更多电器，补充更多自动化功能，例如防御建筑光棱塔。\n③增加更多生活气息，添加新配方，例如金币熔炼为金砖，更耐用也能作为新配方材料，可以建造金砖装饰，增加舒适度等等。"] = "Build a Quest Board with 1 Twig. Give it another for seeds. Farming is separate from the 19 main quests. The first daily quest reroll each day is free, then 50 coins. Shipping sells each item type worth at least 1 coin. Fractions carry over.\nShared coins give the team one quest log and one payout. With personal coins, each player earns separate rewards and tracks their own progress.\nUnlock electrical equipment with an Alchemy Engine. Connect your equipment to Power Poles and fuel Steam Engines with Gold Nuggets or Batteries. Advanced Lightning Rods yield a Battery a day after a strike. Solar Panels supply 4 power by day and 3 at dusk. Storage Stations cover shortages. Collect All includes keg drinks, batteries and honey.\nPress R or scroll while placing a mod structure to rotate it and its marked bays.\n\nTrade with merchants and sell items through Shipping Bins. Automate your base with Harvest Altars, freight rail and power grids.\nA new world is recommended. No dependencies.\n\nTested with Legend of the Myth, Legion, six-slot equipment, signpost travel, Medal, Geometric Placement, Show Me (Origin), LOL Ping, status displays and auto-stacking mods. Mods that change stack limits are incompatible.\n\nPlans include bundles, merchant friendships, upgraded stalls and shops, automated defenses, and new recipes for gold bars and decorations.",
    ["校验并清理"] = "Verify and Clean Up",
    ["模组火鸡音量"] = "Mod Turkey Volume",
    ["矿车行驶音量"] = "Minecart Volume",
    ["让巨鹿也受领地的仇恨压制和三秒清除规则影响。"] = "Applies the territory's aggression reduction and three-second target clearing to Deerclops.",
    ["金币归属"] = "Coin Mode",
    ["防止领地内建筑自燃，并保护无生命值的建筑免受撞击、地陷和火灾。玩家仍可用锤子拆除。"] = "Prevents territory structures from catching fire on their own and shields structures without health from impacts, sinkholes and fire. Hammers still work.",
    ["防火铁路"] = "Fireproof Rails",
    ["阻止从定期猎犬袭击中分配给领地内玩家的猎犬。领地之外照常生成。"] = "Prevents scheduled hounds assigned to players inside the territory from spawning. Hounds still spawn outside.",
    ["领地保护建筑"] = "Territory Protection",
    ["领地抑制巨鹿敌意"] = "Calm Deerclops in Territory",
    ["领地阻止定期猎犬袭击"] = "Block Hound Waves in Territory",
    ["饥荒 × 星露谷"] = "Don't Starve Together × Stardew Valley",
}
local function T(text)
    return chinese and text or english[text] or text
end

name = T("饥荒 × 星露谷")
description = T("本mod目前可以与棱镜、神话书说、六格装备栏、路牌传送、能力勋章、几何种植、Show Me（Origin)、LOL标记、人物属性显示、自动堆叠等mod兼容。与改变堆叠上限的mod不兼容。\n开局用1根树枝建任务板，再交1根领种子。主线共19步，种植支线独立。日常每天首次手动刷新免费，之后每次50金。收购箱同类满1金出售，成交零头累计。\n关于金币，若金币设定为团队，则任务进度团队共享，任务奖励只有1份。若金币设定为各自使用，则任务进度和任务奖励各自计算。\n二级科技解锁电力设备，电力设备都需要由电线杆接入电网，蒸汽机可用金块或电池。高级避雷针受雷击一天后产出电池。太阳能板白天供4电、黄昏供3电，储能站可存余电补缺。收集全部时薄荷也收取饮品、电池和蜂蜜。\n本mod建筑建造时，可以通过R/鼠标滚轮调整建筑方向和标记区方向。\n\n用收购箱和商人经营基地，再用采集祭坛、货运铁路与电网搭建自动化。\n首发测试版，建议新开世界，无需前置模组。\n\n后续迭代方向：\n①扩展星露谷玩法的收集包，给商人添加好感度系统，升级小摊，添加商人建筑。\n②增加更多电器，补充更多自动化功能，例如防御建筑光棱塔。\n③增加更多生活气息，添加新配方，例如金币熔炼为金砖，更耐用也能作为新配方材料，可以建造金砖装饰，增加舒适度等等。")
author = "prefe"
version = "0.4.6"
icon_atlas = "modicon.xml"
icon = "modicon.tex"
forumthread = ""
api_version = 10
dst_compatible = true
client_only_mod = false
all_clients_require_mod = true

local train_volumes = {}
for value = 0, 10 do
    train_volumes[#train_volumes + 1] = { description = "" .. value, data = value }
end

configuration_options = {
    {
        name = "turkey_volume",
        label = T("模组火鸡音量"),
        hover = T("伐木及两种搬运火鸡的音量。0 为静音，原版火鸡照常发声。"),
        options = train_volumes,
        default = 0,
    },
    {
        name = "train_volume",
        label = T("矿车行驶音量"),
        hover = T("控制客运和货运矿车的行驶音效，0 为静音。"),
        options = train_volumes,
        default = 5,
    },
    {
        name = "rail_fireproof",
        label = T("防火铁路"),
        hover = T("开启后，地面和海上的铁轨都不会燃烧。"),
        options = { { description = T("关闭"), data = false }, { description = T("开启"), data = true } },
        default = false,
    },
    {
        name = "coin_mode",
        label = T("金币归属"),
        hover = T("团队共享余额，或按任务完成者、收购箱建造者和兑换者分别结算。"),
        options = {
            { description = T("团队共享"), data = "team" },
            { description = T("各自使用"), data = "personal" },
        },
        default = "personal",
    },
    {
        name = "territory_protect_structures",
        label = T("领地保护建筑"),
        hover = T("防止领地内建筑自燃，并保护无生命值的建筑免受撞击、地陷和火灾。玩家仍可用锤子拆除。"),
        options = { { description = T("关闭"), data = false }, { description = T("开启"), data = true } },
        default = true,
    },
    {
        name = "territory_calm_deerclops",
        label = T("领地抑制巨鹿敌意"),
        hover = T("让巨鹿也受领地的仇恨压制和三秒清除规则影响。"),
        options = { { description = T("关闭"), data = false }, { description = T("开启"), data = true } },
        default = false,
    },
    {
        name = "territory_block_hound_waves",
        label = T("领地阻止定期猎犬袭击"),
        hover = T("阻止从定期猎犬袭击中分配给领地内玩家的猎犬。领地之外照常生成。"),
        options = { { description = T("关闭"), data = false }, { description = T("开启"), data = true } },
        default = false,
    },
    {
        name = "save_reload_mode",
        label = T("存档重载开发验证"),
        hover = T("仅用于隔离测试世界的两次服务器启动存档往返验证。"),
        options = {
            { description = T("关闭"), data = "off" },
            { description = T("创建测试存档"), data = "create" },
            { description = T("校验并清理"), data = "verify" },
        },
        default = "off",
    },
    {
        name = "run_startup_tests",
        label = T("开发者启动检查"),
        hover = T("仅用于测试世界启动时的 Prefab 和组件初始化。"),
        options = {
            { description = T("关闭"), data = false },
            { description = T("开启"), data = true },
        },
        default = false,
    },
}

