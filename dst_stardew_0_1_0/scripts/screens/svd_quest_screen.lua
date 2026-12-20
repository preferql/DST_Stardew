local Locale = require("svd_locale")
local T = Locale.Text
local QuestDisplay = require("svd_quest_display")
local Screen = require("widgets/screen")
local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local Text = require("widgets/text")
local Templates = require("widgets/redux/templates")

local ATLAS = "images/svdrail_ui.xml"
local FONT = "svd_quest_board_noto_bold"
local font_loaded
local MOVE_CONTROLS = {
    [CONTROL_MOVE_UP] = true, [CONTROL_MOVE_DOWN] = true,
    [CONTROL_MOVE_LEFT] = true, [CONTROL_MOVE_RIGHT] = true,
}
local INK = { .17, .10, .06, 1 }
local FRAME = { .40, .23, .11, 1 }
local CREAM = { .99, .94, .81, 1 }
local AMBER = { .99, .88, .66, 1 }
local POSITION_SETTLE = .30
local MOVEMENT_THRESHOLD_SQ = .20 ^ 2
local open_screen

local function board_font()
    if not Locale.IsChinese then return NEWFONT end
    if font_loaded == nil then
        font_loaded = pcall(function()
            local file = resolvefilepath("fonts/" .. FONT .. ".zip")
            TheSim:LoadFont(file, FONT)
            TheSim:SetupFontFallbacks(FONT, { FALLBACK_FONT_FULL })
        end)
    end
    return font_loaded and FONT or NEWFONT
end

local function block(parent, x, y, width, height, tint)
    local image = parent:AddChild(Image("images/global.xml", "square.tex"))
    image:SetSize(width, height)
    image:SetPosition(x, y)
    image:SetTint(unpack(tint))
    return image
end

local function label(parent, x, y, size, width, height, align, value, colour)
    local text = parent:AddChild(Text(board_font(), size, value or ""))
    text:SetPosition(x, y)
    text:SetRegionSize(width, height)
    text:SetHAlign(align)
    text:SetVAlign(ANCHOR_TOP)
    text:EnableWordWrap(true)
    text:SetColour(unpack(colour or INK))
    return text
end

local function make_sheet(root, x, paper)
    local sheet = root:AddChild(Widget("QuestOrder"))
    sheet:SetPosition(x, 4)
    block(sheet, 4, -5, 516, 514, { .24, .12, .05, 1 })
    block(sheet, 0, 0, 516, 514, { .77, .60, .38, 1 })
    block(sheet, 0, 0, 508, 506, paper)
    block(sheet, 0, 248, 58, 17, { .63, .45, .25, 1 })
    block(sheet, 0, 182, 452, 2, { .67, .48, .29, 1 })
    return {
        root = sheet,
        name = label(sheet, 0, 213, 36, 450, 44, ANCHOR_MIDDLE),
        description = label(sheet, 0, 109, Locale.IsChinese and 29 or 23, 452, 135, ANCHOR_LEFT),
        progress = label(sheet, 0, -32, Locale.IsChinese and 27 or 22, 452, 133, ANCHOR_LEFT),
        reward = label(sheet, 0, -127, Locale.IsChinese and 27 or 22, 452, 58, ANCHOR_LEFT),
        tip = label(sheet, 0, -196, Locale.IsChinese and 25 or 20, 452, 74, ANCHOR_LEFT),
    }
end

local function fill_sheet(sheet, entry)
    if entry == nil then
        sheet.root:Hide()
        return
    end
    sheet.root:Show()
    sheet.name:SetString(entry.name)
    sheet.description:SetString(entry.description or "")
    sheet.progress:SetString(entry.progress ~= "" and (T("进度\n") .. entry.progress) or "")
    sheet.reward:SetString(entry.reward ~= "" and (T("奖励  ") .. entry.reward) or "")
    sheet.tip:SetString(entry.tip or "")
end

local Board = Class(Screen, function(self, data)
    Screen._ctor(self, "SvdQuestBoard")
    self:AddChild(Templates.BackgroundTint())
    self.root = self:AddChild(Widget("QuestBoard"))
    self.root:SetHAnchor(ANCHOR_MIDDLE)
    self.root:SetVAnchor(ANCHOR_MIDDLE)
    self.root:SetScaleMode(SCALEMODE_PROPORTIONAL)

    block(self.root, 0, 0, 1118, 642, { .23, .12, .06, 1 })
    block(self.root, 0, 0, 1098, 624, FRAME)
    for index = 0, 5 do
        local shade = index % 2 == 0 and { .47, .28, .14, 1 } or { .43, .24, .12, 1 }
        block(self.root, 0, 250 - index * 100, 1082, 97, shade)
    end
    label(self.root, 0, 282, 38, 530, 47, ANCHOR_MIDDLE, T("任务板"), CREAM)
    self.rod_progress = label(self.root,244,282,20,324,32,ANCHOR_MIDDLE,"",CREAM)
    self.farming = label(self.root, -326, 282, 24, 390, 34, ANCHOR_LEFT, "", CREAM)
    self.left = make_sheet(self.root, -263, CREAM)
    self.right = make_sheet(self.root, 263, AMBER)
    self.main = self:Button(T("主线与每日"), -432, -284, 172, function() self:Select(false) end)
    self.season = self:Button(T("季节与支线","Season & Side"), -249, -284, 162, function() self:Select(true) end)
    self.levels = self:Button(T("种植等级","Farming"), -73, -284, 156, function() self:Select("level") end)
    self.claim = self:Button(T("领取图纸","Claim plan"), 263, -188, 240, function()
        if self.show_levels and self.data.farming and self.data.farming.level>=9 and not self.data.iridium_claimed then
            SendModRPCToServer(MOD_RPC.svdquest.iridium,self.data.id)
        end
    end)
    self.close_button = self:Button(T("关闭", "Close"), 478, 282, 112, function() self:Close() end)
    self.note = label(self.root, 268, -290, 22, 506, 32, ANCHOR_RIGHT, "", CREAM)
    self.main:SetFocusChangeDir(MOVE_RIGHT, self.season)
    self.season:SetFocusChangeDir(MOVE_LEFT, self.main)
    self.season:SetFocusChangeDir(MOVE_UP, self.close_button)
    self.season:SetFocusChangeDir(MOVE_RIGHT, self.levels)
    self.levels:SetFocusChangeDir(MOVE_LEFT, self.season)
    self.claim:SetFocusChangeDir(MOVE_DOWN, self.levels)
    self.claim:SetFocusChangeDir(MOVE_UP, self.close_button)
    self.close_button:SetFocusChangeDir(MOVE_DOWN, self.season)
    self.default_focus = self.main

    self.age, self.tick = 0, 0
    self.player = ThePlayer
    self:SetData(data)
    self:StartUpdating()
end)

function Board:Button(title, x, y, width, on_click)
    local button = self.root:AddChild(ImageButton(ATLAS, "button.tex", "button_hover.tex", "button.tex", "button_hover.tex"))
    button:ForceImageSize(width, 42)
    button:SetPosition(x, y)
    button:SetFont(board_font())
    button:SetDisabledFont(board_font())
    button:SetTextSize(25)
    button:SetText(title, true)
    button:SetTextColour(unpack(CREAM))
    button:SetTextFocusColour(1, .97, .87, 1)
    button:SetOnClick(on_click)
    return button
end

function Board:Select(seasonal)
    self.show_season = seasonal==true
    self.show_levels = seasonal=="level"
    self:Refresh()
end

function Board:SetData(data)
    local farm=data.farming
    local text=""
    if farm then
        local progress=farm.goal and (farm.xp.." / "..farm.goal.." XP") or T("满级","MAX")
        text=T("种植 ","Farming ").."Lv."..farm.level.."   "..progress
    end
    self.farming:SetString(text)
    self.rod_progress:SetString(data.rod_claimed and T("高级避雷针图纸 · 已领取","Lightning Rod plan claimed")
        or T("避雷针图纸 · 售出 ","Rod plan · Sold ")..(data.rod_sales or 0).." / 3000")
    self.data = data
    self.quests, self.two_dailies = QuestDisplay.FormatTasks(data)
    self:Refresh()
end

function Board:Refresh()
    local quests = self.quests
    self.main:SetText(self.two_dailies and T("每日任务") or T("主线与每日"), true)
    self.left.root:SetPosition(-263, 4)
    if self.show_levels then
        local farm=self.data.farming or {level=0,xp=0}
        local ready=farm.level>=9 and not self.data.iridium_claimed
        local status=self.data.iridium_claimed and T("已领取","Claimed") or ready and T("可领取","Ready") or T("未达标","Locked")
        fill_sheet(self.left,{
            name=T("种植等级","Farming").."  Lv."..farm.level,
            description=T("收获作物获得经验。达到以下等级后自动学会对应配方。","Earn XP by harvesting crops. These recipes unlock automatically."),
            progress="Lv.2   "..T("普通洒水器","Sprinkler").."\nLv.5   "..T("酿酒桶","Keg").."\nLv.6   "..T("优质洒水器","Quality Sprinkler"),
            reward="",tip=farm.goal and T("下一级  ","Next level  ")..farm.xp.." / "..farm.goal.." XP" or T("已满级","Max level")
        })
        fill_sheet(self.right,{
            name=T("铱制洒水器图纸","Iridium Sprinkler Plan"),
            description=T("种植达到 9 级后，在此领取图纸。每位玩家限领一次，阅读后学会配方。","Reach Farming 9 and claim your plan here. Each player can claim once. Read the plan to learn the recipe."),
            progress=math.min(farm.xp,6000).." / 6000 XP   "..status,reward="",tip=""
        })
        self.claim:Show()
        self.claim:SetText(ready and T("领取图纸","Claim plan") or status,true)
        if ready then self.claim:Enable() else self.claim:Disable() end
        self.levels:SetFocusChangeDir(MOVE_UP,ready and self.claim or self.close_button)
        self.note:SetString(T("高级避雷针图纸 · 团队售出 ","Rod plan · Team sales ")..self.data.rod_sales.." / 3000")
        return
    end
    self.claim:Hide()
    self.levels:SetFocusChangeDir(MOVE_UP,self.close_button)
    fill_sheet(self.left, self.show_season and quests[3] or quests[1])
    fill_sheet(self.right, self.show_season and quests[4] or quests[2])
    local action=self.two_dailies and T("右键同时刷新两项日常","Reroll both dailies") or T("右键刷新日常","Reroll daily")
    self.note:SetString(action..(self.data.free_daily and T(" · 今日首次免费"," · Free today (once)") or T(" · 每次 50 金"," · 50 coins each")))
end

function Board:OnUpdate(dt)
    if TheFrontEnd:GetActiveScreen() ~= self or self.player == nil then return end
    self.age = self.age + dt
    if self.age >= POSITION_SETTLE then
        local x, _, z = self.player.Transform:GetWorldPosition()
        if self.x == nil then
            self.x, self.z = x, z
        elseif (x - self.x)^2 + (z - self.z)^2 > MOVEMENT_THRESHOLD_SQ then
            self:Close()
            return
        end
    end
    self.tick = self.tick + dt
    if self.tick >= 1 then
        self.tick = 0
        SendModRPCToServer(MOD_RPC.svdquest.read, self.data.id)
    end
end

function Board:OnControl(control, down)
    if down and MOVE_CONTROLS[control] then
        self:Close()
        return true
    end
    if Board._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_PAUSE) then
        self:Close()
        return true
    end
end

function Board:Close()
    if self.closed then return end
    self.closed = true
    if open_screen == self then open_screen = nil end
    self:StopUpdating()
    TheFrontEnd:PopScreen(self)
end

return {
    Show = function(data, opening)
        if open_screen ~= nil and open_screen.data.id == data.id then
            open_screen:SetData(data)
        elseif opening then
            if open_screen ~= nil then open_screen:Close() end
            open_screen = Board(data)
            TheFrontEnd:PushScreen(open_screen)
        end
    end,
}
