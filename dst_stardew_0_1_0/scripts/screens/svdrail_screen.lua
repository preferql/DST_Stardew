local T = require("svd_locale").Text
local Screen = require("widgets/screen")
local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local FREQUENCIES = { -1, 1, 2, 4, 8, 16, 0 }

local function frequency_label(frequency)
    if frequency == -1 then return T("箱满运送") end
    return frequency == 0 and T("有货就运") or (T("每天 ") .. (frequency or 1) .. T(" 次"))
end
local Text = require("widgets/text")
local TextEdit = require("widgets/textedit")
local ATLAS = "images/svdrail_ui.xml"

local open_screen
local RailScreen = Class(Screen, function(self, data)
    Screen._ctor(self, "SvdRailScreen")
    self.root = self:AddChild(Widget("RailBoard"))
    self.root:SetHAnchor(ANCHOR_MIDDLE)
    self.root:SetVAnchor(ANCHOR_MIDDLE)
    self.root:SetScaleMode(SCALEMODE_PROPORTIONAL)
    local board = self.root:AddChild(Image(ATLAS, "panel.tex"))
    board:SetSize(750, 540)
    self.content = self.root:AddChild(Widget("Content"))
    self:ShowData(data)
    self.refresh = ThePlayer:DoPeriodicTask(2, function()
        if self.data.kind == "control" then
            self:Send("main", nil, self.data.page)
        end
    end)
end)

function RailScreen:Send(op, argument, page, remote)
    SendModRPCToServer(MOD_RPC.svdrail.command, self.data.id, op, argument, page, remote or self.data.remote)
end

function RailScreen:Label(value, size, x, y, width)
    local text = self.content:AddChild(Text(UIFONT, size, value or ""))
    text:SetPosition(x, y)
    text:SetColour(.97, .91, .80, 1)
    if width ~= nil then text:SetRegionSize(width, size+8); text:SetHAlign(ANCHOR_LEFT) end
    return text
end

function RailScreen:Button(title, x, y, width, callback)
    local button = self.content:AddChild(ImageButton(ATLAS, "button.tex", "button_hover.tex", "button.tex", "button_hover.tex"))
    button:ForceImageSize(width, 41)
    button:SetFont(UIFONT)
    button:SetTextSize(23)
    button:SetTextColour(.97, .91, .80, 1)
    button:SetTextFocusColour(1, .97, .87, 1)
    button:SetText(title, true)
    button:SetPosition(x, y)
    button:SetOnClick(callback)
    return button
end

function RailScreen:ShowRows(data)
    local mode, page = data.mode, data.page
    local selectable = mode == "source" or mode == "destination"
    if selectable then
        self:Label(mode == "source" and T("选择起点站") or T("选择终点站"), 25, -159, 155, 320)
        self:Label(T("箱位"), 23, 93, 155)
    else
        self:Label(T("站名"), 22, -268, 155, 152)
        self:Label(T("起点"), 22, -114, 155, 143)
        self:Label(T("终点"), 22, 32, 155, 143)
        self:Label(T("线路状态"), 22, 154, 155)
        self:Label(T("箱位"), 22, 238, 155)
    end
    if #data.rows == 0 then self:Label(data.message or T("没有符合条件的站点"), 24, 0, 35) end
    for i, row in ipairs(data.rows) do
        local y = 114 - (i-1)*42
        local name = row.name
        if selectable then
            self:Label(name, 24, -159, y, 320)
            self:Label(row.box, 23, 93, y)
            self:Button(T("选择"), 263, y, 105, function() self:Send("set_" .. mode, row.id) end)
        else
            self:Label(name, 19, -268, y, 152)
            self:Label(row.source, 19, -114, y, 143)
            self:Label(row.destination, 19, 32, y, 143)
            self:Label(row.status, 19, 154, y)
            self:Label(row.box, 18, 238, y)
            self:Button(T("调度"), 321, y, 84, function()
                self.control_page = page
                self:Send("main", nil, nil, row.id)
            end)
        end
    end
    self:Label(string.format("%d / %d", page, data.pages), 22, 0, -158)
    if page > 1 then self:Button(T("上一页"), -115, -158, 110, function() self:Send(mode, nil, page-1) end) end
    if page < data.pages then self:Button(T("下一页"), 115, -158, 110, function() self:Send(mode, nil, page+1) end) end
    if selectable then
        self:Button(T("返回"), -239, -211, 140, function() self:Send("main") end)
        self:Button(T("清空设置"), 0, -211, 140, function() self:Send("clear_" .. mode) end)
    elseif #data.rows > 0 and data.message ~= nil then
        self:Label(data.message, 22, 0, -192)
    end
end

function RailScreen:ShowData(data)
    self.data = data
    self.content:KillAllChildren()
    self:Label(data.name, 38, 0, 203)
    self.default_focus = self:Button(T("关闭", "Close"), 239, -211, 140, function() self:Close() end)
    if data.rows ~= nil then
        self:ShowRows(data)
    elseif data.mode == "frequencies" then
        self:Label(T("运行频率"), 29, 0, 142)
        for index, rate in ipairs(FREQUENCIES) do
            local title = frequency_label(rate)
            if rate == data.frequency then title = "✓ " .. title end
            self:Button(title, (index-1)%2*225-112, 70-math.floor((index-1)/2)*56, 205,
                function() self:Send("frequency", rate) end)
        end
        self:Button(T("返回"), -239, -211, 140, function() self:Send("main") end)
    elseif data.kind == "station" then
        self:Label(data.status, 27, 0, 152)
        self:Label(T("起点：") .. (data.source ~= "" and data.source or T("未设置")), 25, -138, 88, 360)
        self:Label(T("终点：") .. (data.destination ~= "" and data.destination or T("未设置")), 25, -138, 43, 360)
        self:Label(T("本地箱位：") .. data.box, 24, -138, -3, 360)
        if data.remote == nil then
            self:Button(frequency_label(data.frequency), 230, -3, 170, function() self:Send("frequencies") end)
        else
            self:Label(T("运行频率：") .. frequency_label(data.frequency), 24, -138, -48, 360)
            self:Button(T("返回总控"), -239, -211, 140, function() self:Send("overview", nil, self.control_page) end)
        end
        if data.can_source then
            self:Button(T("选择起点"), 230, 88, 170, function() self:Send("source") end)
        end
        if data.can_destination then
            self:Button(T("选择终点"), 230, 43, 170, function() self:Send("destination") end)
        end
        if data.remote == nil then
            local edit_frame = self.content:AddChild(Image(ATLAS, "button.tex"))
            edit_frame:SetSize(342, 43)
            edit_frame:SetPosition(-143, -68)
            local edit = self.content:AddChild(TextEdit(UIFONT, 25, data.name))
            edit:SetPosition(-143, -68)
            edit:SetRegionSize(308, 42)
            edit:SetTextLengthLimit(20)
            edit:SetIdleTextColour(1, .94, .8, 1)
            edit:SetEditTextColour(1, .94, .8, 1)
            edit:SetEditCursorColour(1, .94, .8, 1)
            self:Button(T("保存站名"), 230, -68, 170, function() self:Send("rename", edit:GetString()) end)
        end
        self:Button(data.enabled and T("暂停") or T("启动"), -229, -137, 160, function()
            self:Send(data.enabled and "pause" or "start")
        end)
        self:Button(T("刷新状态"), -42, -137, 160, function() self:Send("main") end)
        if data.can_retry then
            self:Button(T("重试"), 145, -137, 160, function() self:Send("start") end)
        end
        self:Label(data.message, 22, 0, -177)
    elseif data.kind == "altar" or data.kind == "logging_altar" then
        self:Label(data.status .. "　　" .. data.box, 25, 0, 148)
        for i, option in ipairs(data.options) do
            local row_spacing = data.kind == "altar" and 52 or 61
            local x, y = i % 2 == 1 and -166 or 166, 83 - math.floor((i-1)/2)*row_spacing
            local prefix = data.kind == "logging_altar" and not option.toggle and (option.enabled and T("已选 · ") or "")
                or (option.enabled and T("开启 · ") or T("关闭 · "))
            self:Button(prefix .. option.name, x, y, 272,
                function() self:Send("toggle", i) end)
        end
        self:Label(data.kind == "logging_altar" and T("左键打开储物，右键选择砍伐类别。")
            or T("左键打开储物，右键设置采摘、补种和施肥。"), 22, 0, -177)
    end
end

function RailScreen:OnControl(control, down)
    if RailScreen._base.OnControl(self, control, down) then return true end
    if control == CONTROL_CANCEL and not down then self:Close(); return true end
end

function RailScreen:Close()
    TheFrontEnd:PopScreen(self)
end

function RailScreen:OnDestroy()
    if self.refresh ~= nil then self.refresh:Cancel() end
    if open_screen == self then open_screen = nil end
    RailScreen._base.OnDestroy(self)
end

return {
    Show = function(data)
        if open_screen ~= nil and open_screen.data.id == data.id then open_screen:ShowData(data); return end
        if not data.open then return end
        if open_screen ~= nil then open_screen:Close() end
        open_screen = RailScreen(data)
        TheFrontEnd:PushScreen(open_screen)
    end,
}
