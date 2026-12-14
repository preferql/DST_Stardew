local T = require("svd_locale").Text
local PopupDialogScreen = require("screens/redux/popupdialog")
local Grid = require("svdpower_grid")

local Panel = Class(PopupDialogScreen, function(self, target, set_mode)
    local lamp = target._svd_lamp_mode ~= nil
    local buttons = {}
    if lamp then
        for _, mode in ipairs({ Grid.LAMP_MODE.ON, Grid.LAMP_MODE.OFF, Grid.LAMP_MODE.AUTO }) do
            buttons[#buttons + 1] = { text = Grid.LAMP_MODE_NAMES[mode], cb = function() set_mode(mode) end }
        end
    end
    buttons[#buttons + 1] = { text = T("关闭", "Close"), cb = function() self:Close() end }
    PopupDialogScreen._ctor(self, lamp and target:GetDisplayName() or T("电网中枢"), T("正在同步……"),
        buttons, lamp and 174 or nil, "bigger", "dark_wide")
    self.target = target
    self:OnUpdate()
    self:StartUpdating()
end)

function Panel:OnControl(control, down)
    if control == CONTROL_CANCEL and not down then self:Close(); return true end
    return PopupDialogScreen.OnControl(self, control, down)
end

function Panel:OnUpdate()
    local target = self.target
    if target == nil or not target:IsValid() or ThePlayer == nil or not ThePlayer:IsNear(target, 6) then
        if TheFrontEnd:GetActiveScreen() == self then self:Close() end
        return
    end
    local value, key
    if target._svd_lamp_mode ~= nil then
        local mode = target._svd_lamp_mode:value()
        local lit = target._svd_lamp_lit:value()
        key = mode * 2 + (lit and 1 or 0)
        if self.last_text == key then return end
        value = T("当前模式：") .. (Grid.LAMP_MODE_NAMES[mode] or Grid.LAMP_MODE_NAMES[Grid.LAMP_MODE.AUTO])
            .. T("\n当前状态：") .. (lit and T("亮起") or T("熄灭"))
    else
        key = target._svdpower_report:value()
        if key == "" or self.last_text == key then return end
        value = Grid.FormatReport(key, true)
    end
    self.last_text = key
    self.dialog.body:SetString(value)
end

return Panel
