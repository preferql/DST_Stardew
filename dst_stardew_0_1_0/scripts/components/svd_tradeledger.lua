local TradeLedger = Class(function(self, inst)
    self.inst = inst
    self.accepted_trades = 0
end)

function TradeLedger:RecordTrade()
    if not TheWorld.ismastersim then
        return false
    end
    self.accepted_trades = math.min(self.accepted_trades + 1, 255)
    if self.inst._svd_tradecount ~= nil then
        self.inst._svd_tradecount:set(self.accepted_trades)
    end
    return true
end

function TradeLedger:OnSave()
    return { version = 1, accepted_trades = self.accepted_trades }
end

function TradeLedger:OnLoad(data)
    local count = data ~= nil and data.version == 1 and data.accepted_trades or 0
    if type(count) ~= "number" or count < 0 then
        count = 0
    end
    self.accepted_trades = math.min(math.floor(count), 255)
    if self.inst._svd_tradecount ~= nil then
        self.inst._svd_tradecount:set(self.accepted_trades)
    end
end

return TradeLedger
