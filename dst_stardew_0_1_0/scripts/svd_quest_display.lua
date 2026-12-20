local T = require("svd_locale").Text
local Mainline = require("svd_mainline")

local function item_name(prefab)
    return STRINGS.NAMES[string.upper(prefab)] or prefab
end

local function reward_text(reward)
    local amount = tostring(reward.amount or 1)
    if reward.reward == "core" then return T("领地核心 ×") .. amount end
    if reward.reward == "blueprint" then return T("个人配方蓝图：") .. tostring(reward.recipe or T("未知配方")) end
    if reward.reward == "item" then return item_name(reward.item or T("物品")) .. " ×" .. amount end
    return T("金币 ×") .. amount
end

local function quest_details(q, name, pipeline_tip)
    if q == nil then return { name = name, description = T("暂无任务"), progress = "", reward = "" } end
    local requirements, rewards = {}, {}
    for _, entry in ipairs(q.requirements or { q }) do
        local name = T(entry.label,entry.en) or item_name(entry.prefab)
        if entry.alternative ~= nil then name = name .. " / " .. item_name(entry.alternative) end
        requirements[#requirements + 1] = string.format("%s %d/%d", name, entry.progress or 0, entry.required or 1)
    end
    for _, reward in ipairs(q.rewards or { q }) do
        rewards[#rewards + 1] = reward_text(reward)
    end
    return {
        name = name,
        description = T(q.description,q.en) or table.concat(requirements, T("、")),
        progress = q.repeat_event ~= nil and (T("今日已获得") .. (q.payout_count or 0) .. T("金币", " coins"))
            or (q.claimed and T("已完成") or table.concat(requirements, "\n")),
        reward = table.concat(rewards, T("、")),
        daily = q.kind == "daily",
        tip = q.id == "main_5" and T(Mainline.merchant_blueprint_tip)
            or T(pipeline_tip),
    }
end

local function get_snapshot(economy, viewer)
    local quests = economy ~= nil and economy:GetQuests(viewer) or {}
    local pipeline_tip = quests[1] ~= nil and quests[1].id == "main_" .. Mainline.logistics_index
        and economy:GetPipelineTip(viewer) or nil
    local state=economy and economy:GetQuestState(viewer)
    return { quests = quests, pipeline_tip = pipeline_tip, free_daily=state and state.free_daily_day~=economy.market_day }
end

local function format_tasks(snapshot)
    local quests = snapshot.quests
    local two_dailies = quests ~= nil and quests[1] ~= nil and quests[1].kind == "daily"
    return {
        quest_details(quests and quests[1], two_dailies and T("每日一") or T("主线"), snapshot.pipeline_tip),
        quest_details(quests and quests[2], two_dailies and T("每日二") or T("每日")),
        quest_details(quests and quests[3], T("季节")),
        quest_details(quests and quests[4],T("种植支线","Farming")),
    }, two_dailies
end

local function format_scroll(snapshot)
    local tasks = format_tasks(snapshot)
    local lines = {}
    for index = 1, 4 do
        local task = tasks[index]
        local message = task.name .. T("任务\n") .. (task.progress ~= "" and task.progress or task.description)
        if task.daily or index==4 then
            message = task.name .. T("任务\n") .. task.description
            if task.progress ~= "" and task.progress ~= task.description then
                message = message .. T("\n进度  ") .. task.progress
            end
        end
        if task.reward ~= "" then message = message .. T("\n奖励  ") .. task.reward end
        lines[#lines + 1] = { message = message, duration = task.daily and 8 or 6, noanim = true }
    end
    return lines
end

local function get_scroll_lines(economy, viewer)
    return format_scroll(get_snapshot(economy, viewer))
end

return { GetSnapshot = get_snapshot, FormatTasks = format_tasks, FormatScroll = format_scroll, GetScrollLines = get_scroll_lines }
