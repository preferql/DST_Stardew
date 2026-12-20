-- Server owns the result. Only the recipient formats and displays the notice.
local T = require("svd_locale").Text
local json = require("json")
local Notice = {}
local dispatch
local messages = {
    offline = T("账本同步中，请稍后重试。","Ledger syncing. Try again shortly."),
    free = T("本次免费，下次刷新需50金。", "Free reroll. The next costs 50 coins."),
    paid = T("已刷新，花费50金。", "Rerolled for 50 coins."),
    need50 = T("金币不足，需要50金币。"),
    unavailable = T("当前无法刷新日常。", "Cannot reroll daily quests right now."),
    hint = T("用1根树枝做任务板，另交1根领种子。","Build a Quest Board with 1 Twig. Give it another for seeds."),
    reward = T("任务完成，奖励已发放"),
    locked = T("你需要解锁石"),
    coins = T("金币不足"),
    closed = T("商人现在不营业"),
    rotated = T("随机商品已刷新"),
    limit = T("今日限购数量已用完"),
    seasonal = T("当季缺货","Out of season"),
    rest = T("商人正在休息"),
    slot = T("随机商品栏位需要解锁石"),
    no_stock = T("暂无其他随机商品。","No other random item is available."),
}

local function item_name(prefab)
    return STRINGS.NAMES[string.upper(prefab)] or prefab
end

function Notice.Format(key, value, page)
    if key == "scroll" then
        local line = require("svd_quest_display").FormatScroll(json.decode(value))[page]
        if line then return line.message, line.duration end
    elseif key == "stock" then
        return T("随机商品：") .. item_name(value)
    elseif key == "unlocked" then
        local name = value == "seasonal" and T("当季种子栏位","Seasonal seed slot")
            or value == "random" and T("随机商品栏位") or item_name(value)
        return T("已解锁新商品：") .. name
    elseif key == "plan" then
        return item_name(value)
    elseif key == "merchant_tip" then
        return T(require("svd_mainline").merchant_blueprint_tip)
    elseif key == "income" then
        local data = json.decode(value)
        return string.format(T("收购 +%d   任务 +%d\n结转 %.3f 金","Sales +%d   Quests +%d\nCredit %.3f"),data[1],data[2],data[3]), 5
    end
    return messages[key], key == "hint" and 6 or nil
end

local function show(player, key, value, page)
    if player == nil or not player:IsValid() or not player.components.talker then return end
    local text, duration = Notice.Format(key, value, page)
    if text then player.components.talker:Say(text, duration, true, false, true) end
end

function Notice.Install(api)
    api.AddClientModRPCHandler("svdquest", "notice", function(key, value, page)
        show(api.GLOBAL.ThePlayer, key, value, page)
    end)
    dispatch = function(player, key, value, page)
        if player == api.GLOBAL.ThePlayer or not player.player_classified or not player.userid then
            return show(player, key, value, page)
        end
        api.SendModRPCToClient(api.CLIENT_MOD_RPC.svdquest.notice, player.userid, key, value, page)
    end
end

function Notice.Send(player, key, value, page)
    if player and player.components.talker and dispatch then
        dispatch(player, key, value, page)
    end
end

return Notice
