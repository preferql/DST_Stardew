local Grid = require("svdpower_grid")

local function position(inst)
    local x, _, z = inst.Transform:GetWorldPosition()
    return x, z
end

local Power = Class(function(self, inst)
    self.inst = inst
    self.entities = {}
    self.reports = {}
    self.last_tick = GetTime()
    self.task = inst:DoPeriodicTask(1, function() self:Update(GetTime()) end)
end)

function Power:Register(inst, kind, capacity, cost)
    self.entities[inst] = { inst = inst, id = inst.GUID, kind = kind, capacity = capacity, cost = cost }
end

function Power:Unregister(inst)
    self.entities[inst] = nil
    self.reports[inst] = nil
end

function Power:GetReport(inst)
    return self.reports[inst]
end

function Power:OnRemoveFromEntity()
    self.task:Cancel()
end

function Power:Update(now)
    local elapsed = math.max(0, now - self.last_tick)
    self.last_tick = now
    local poles, devices = {}, {}
    for inst, node in pairs(self.entities) do
        if inst:IsValid() and (node.kind ~= "turkey" or inst:HasTag("svdpower_deployed")) then
            node.x, node.z = position(inst)
            if node.kind == "pole" then poles[#poles + 1] = node
            else devices[#devices + 1] = node end
        end
    end
    local districts, membership = Grid.Connect(poles, devices)
    self.reports = {}
    for _, node in ipairs(devices) do
        if membership[node] == nil then
            if node.inst.SvdSetPowerMark ~= nil then node.inst:SvdSetPowerMark(false) end
            if node.capacity ~= nil and node.inst.SvdSetActivity ~= nil then node.inst:SvdSetActivity(false) end
            if node.inst.SvdSetPowered ~= nil then node.inst:SvdSetPowered(false) end
            if node.inst.SvdSetReport ~= nil then node.inst:SvdSetReport(nil) end
        else
            if node.capacity ~= nil then
                node.online = node.inst:SvdTickFuel(elapsed)
                if node.inst.SvdSetActivity ~= nil then node.inst:SvdSetActivity(node.online) end
            end
            if node.cost ~= nil then
                if node.inst.SvdGetPowerCost ~= nil then
                    node.cost = node.inst:SvdGetPowerCost()
                end
                node.paused = node.inst.SvdIsPaused ~= nil and node.inst:SvdIsPaused()
                node.working = not node.paused and node.inst:SvdWantsPower()
            end
            if node.inst.SvdOnGridConnected ~= nil then node.inst:SvdOnGridConnected() end
        end
    end
    for _, district in ipairs(districts) do
        local report, powered = Grid.Allocate(district.devices,elapsed)
        report.counts.pole = #district.poles
        for _, node in ipairs(district.devices) do
            self.reports[node.inst] = report
            if node.inst.SvdSetPowerMark ~= nil then
                local enabled = powered[node] == true or (report.supply > 0 and report.supply - report.draw >= (node.cost or 0))
                node.inst:SvdSetPowerMark(enabled)
            end
            if node.inst.SvdSetReport ~= nil then node.inst:SvdSetReport(report) end
            if node.inst.SvdSetPowered ~= nil then node.inst:SvdSetPowered(powered[node] == true, elapsed) end
        end
    end
end

return Power
