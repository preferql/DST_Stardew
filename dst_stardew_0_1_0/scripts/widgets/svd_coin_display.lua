local T = require("svd_locale").Text
local Widget = require("widgets/widget")
local Image = require("widgets/image")
local Text = require("widgets/text")

local CoinDisplay = Class(Widget, function(self, owner, status)
    Widget._ctor(self, "SvdCoinDisplay")
    self.owner, self.status = owner, status
    self.fallback = self:AddChild(Widget("CoinFrame"))
    local outer = self.fallback:AddChild(Image("images/global.xml", "square.tex"))
    outer:SetTint(.13, .09, .055, 1)
    local trim = self.fallback:AddChild(Image("images/global.xml", "square.tex"))
    trim:SetTint(.45, .30, .17, 1)
    local inset = self.fallback:AddChild(Image("images/global.xml", "square.tex"))
    inset:SetTint(.16, .11, .07, 1)
    self.outer, self.trim, self.inset = outer, trim, inset
    self.bg = self:AddChild(Image("images/global.xml", "square.tex"))
    self.bg:Hide()
    self.icon = self:AddChild(Image("images/svd_hud_coin.xml", "svd_hud_coin.tex"))
    self.icon:ScaleToSize(18, 18)
    self.amount = self:AddChild(Text(UIFONT, 17, ""))
    self.amount:SetPosition(8, 0, 0)
    self.amount:SetHAlign(ANCHOR_MIDDLE)
    self.amount:SetColour(1, .96, .89, 1)
    self:SetClickable(false)
    self:OnUpdate()
    self:StartUpdating()
end)

function CoinDisplay:OnUpdate()
    local classified = self.owner.player_classified
    local counter = classified ~= nil and classified._svd_coin_balance or nil
    local coins = counter ~= nil and counter:value() or 0
    if coins ~= self.coins then
        self.coins = coins
        self.amount:SetString(T("金币", "Coins ") .. coins)
        self.amount:ResetRegionSize()
        self.text_width = self.amount:GetRegionSize()
    end
    local required_width = self.text_width + 34
    local width = math.max(66, required_width)
    local temperature = self.status.temperature
    if temperature ~= nil and temperature.bg ~= nil and temperature.bg.atlas ~= nil and temperature:IsVisible() then
        local badge = temperature:GetLocalPosition()
        local frame = temperature.bg:GetLocalPosition()
        local sx, sy = temperature:GetLooseScale()
        local base_width, height = temperature.bg:GetScaledSize()
        width = math.max(base_width, required_width)
        if self.bg.atlas ~= temperature.bg.atlas or self.bg.texture ~= temperature.bg.texture then
            self.bg:SetTexture(temperature.bg.atlas, temperature.bg.texture)
        end
        self.bg:SetSize(width, height)
        self.bg:Show()
        self.fallback:Hide()
        local y = badge.y + frame.y * sy
        local outside = self.status.worldtemp
        if outside ~= nil and outside.bg ~= nil and outside:IsVisible() then
            local _, scale = outside:GetLooseScale()
            y = math.min(y, outside:GetLocalPosition().y + outside.bg:GetLocalPosition().y * scale)
        end
        self:SetPosition(badge.x + frame.x * sx + (base_width - width) / 2, y - height - 5, 0)
    else
        self.bg:Hide()
        self.fallback:Show()
        local heart = self.status.heart:GetLocalPosition()
        self.outer:SetSize(width, 25)
        self.trim:SetSize(width - 5, 20)
        self.inset:SetSize(width - 11, 15)
        self:SetPosition(heart.x + (66 - width) / 2, heart.y - 105, 0)
    end
    self.icon:SetPosition(14 - width / 2, 0, 0)
end

return CoinDisplay
