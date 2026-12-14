local T = require("svd_locale").Text
local Track = require("svdrail_track")
local M = require("svdrail_passengers")
local WATER_EXIT_PROMPT = T("当前位置下车后会溺水，确定下车吗，再按一次空格可以下车")

local function pressing(control, key)
    return math.floor(control / key) % 2 == 1
end

local function set_target(cart, target, direction)
    cart.target = target
    if target == nil then return end
    local from, to = cart.current_track:GetPosition(), target:GetPosition()
    local dx, dz = to.x - from.x, to.z - from.z
    local length = math.sqrt(dx * dx + dz * dz)
    cart.forward_x, cart.forward_z = direction * dx / length, direction * dz / length
    cart.inst.Transform:SetRotation(-math.atan2(cart.forward_z, cart.forward_x) * RADIANS)
end

local function select_track(cart, previous, direction, control)
    local p = cart.current_track:GetPosition()
    local straight, left, right
    local straight_angle, left_angle, right_angle
    local branches = {}
    for _, candidate in ipairs(Track.Neighbours(cart.current_track)) do
        if candidate ~= previous then
            local q = candidate:GetPosition()
            local dx, dz = q.x - p.x, q.z - p.z
            local dot = direction * (cart.forward_x * dx + cart.forward_z * dz)
            local cross = direction * (cart.forward_z * dx - cart.forward_x * dz)
            local angle = math.atan2(cross, dot)
            if math.abs(angle) < math.pi * .75 then
                branches[#branches + 1] = { track = candidate, angle = angle }
            end
            if math.abs(angle) <= math.pi / 6 then
                if straight_angle == nil or math.abs(angle) < straight_angle then
                    straight, straight_angle = candidate, math.abs(angle)
                end
            elseif angle > 0 and angle < math.pi * .75 and (right_angle == nil or angle < right_angle) then
                right, right_angle = candidate, angle
            elseif angle < 0 and angle > -math.pi * .75 and (left_angle == nil or angle > left_angle) then
                left, left_angle = candidate, angle
            end
        end
    end
    local branch
    if #branches >= 2 then
        table.sort(branches, function(a, b) return a.angle < b.angle end)
        if pressing(control, M.LEFT) then
            branch = branches[1].track
        elseif pressing(control, M.RIGHT) then
            branch = branches[#branches].track
        elseif #branches == 3 and pressing(control, M.FORWARD) then
            branch = branches[2].track
        end
    end
    set_target(cart, branch or straight or right or left, direction)
end

local Rider = Class(function(self, inst)
    self.inst = inst
end)

function Rider:IsOverWater()
    local drownable = self.inst.components.drownable
    return drownable ~= nil and drownable:IsOverWater()
end

function Rider:ReadControl(control)
    if self.current_track ~= nil then
        if control == M.EXIT then
            if self:IsOverWater() and not self.water_exit_pending then
                self.water_exit_pending = true
                local talker = self.inst.components.talker
                if talker ~= nil then talker:Say(WATER_EXIT_PROMPT, 4, true) end
            else
                self:DropOff(true)
            end
        else
            self.control, self.control_until = control, GetTime() + .4
        end
    end
end

function Rider:LayTrack(point)
    local player = self.inst
    if self.current_track == nil or player.sg.currentstate.name ~= "svdrail_riding" then return false end
    local tool = player.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    return tool ~= nil and tool.SvdLayTrack ~= nil and tool:SvdLayTrack(player, point)
end

function Rider:SetTrack(track)
    local player = self.inst
    if self.current_track or not Track.Valid(track) or player.player_classified == nil
        or player.sg == nil or player:HasTag("playerghost")
        or player.components.health:IsDead() or player.components.rider:IsRiding()
        or player.replica.inventory:IsHeavyLifting() or player:GetCurrentPlatform() ~= nil then return false end
    local visual = SpawnPrefab("svdrail_passenger_cart")
    if visual == nil then return false end
    self.visual = visual
    visual.entity:SetParent(player.entity)
    visual.Transform:SetPosition(0, 0, 0)
    self.svdrail_mask = player.Physics:GetCollisionMask()
    self.current_track = track
    self.speed = 0
    self.control, self.control_until = 0, 0
    self.arrived_from, self.travel_sign = nil, 1
    local angle = player.Transform:GetRotation() * DEGREES
    self.forward_x, self.forward_z = math.cos(angle), -math.sin(angle)
    player.Physics:Stop()
    -- Keep ground support while removing collisions with passengers and scenery.
    player.Physics:SetCollisionMask(COLLISION.GROUND)
    player.Physics:Teleport(track.Transform:GetWorldPosition())
    if player.components.drownable ~= nil then
        self.svdrail_drownable = player.components.drownable.enabled
        player.components.drownable.enabled = false
    end
    player.sg:GoToState("svdrail_riding")
    player:StartUpdatingComponent(self)
    player.player_classified._svdrail_riding:set(true)
    M.SetLocalRiding(player, true)
    return true
end

function Rider:DropOff(leave_state)
    local player, mask = self.inst, self.svdrail_mask
    if mask == nil then return end
    self.svdrail_mask = nil
    self.water_exit_pending = nil
    if self.visual ~= nil then
        self.visual:Remove()
        self.visual = nil
    end
    self.current_track, self.target, self.arrived_from = nil, nil, nil
    self.speed = 0
    M.SetRollingSound(player, false)
    player:StopUpdatingComponent(self)
    player.Physics:Stop()
    player.Physics:SetCollisionMask(mask)
    local drownable = player.components.drownable
    if drownable ~= nil then drownable.enabled = self.svdrail_drownable end
    if player.player_classified ~= nil then player.player_classified._svdrail_riding:set(false) end
    M.SetLocalRiding(player, false)
    if leave_state and player.sg.currentstate.name == "svdrail_riding" and not player.components.health:IsDead() then
        if drownable == nil or not drownable:CheckDrownable() then
            player.sg:GoToState("idle")
        end
    end
end

function Rider:OnUpdate(dt)
    local player, track = self.inst, self.current_track
    if player.player_classified == nil or player:HasTag("playerghost")
        or player.sg.currentstate.name ~= "svdrail_riding" or not Track.Valid(track) then
        self:DropOff(true)
        return
    end
    if self.water_exit_pending and not self:IsOverWater() then self.water_exit_pending = nil end
    local now = GetTime()
    local control = now <= self.control_until and self.control or 0
    if self.target ~= nil and not Track.AreLinked(track, self.target) then
        player.Physics:Teleport(track.Transform:GetWorldPosition())
        self.target, self.speed = nil, 0
        M.SetRollingSound(player, false)
        return
    end

    local input = (pressing(control, M.FORWARD) and 1 or 0) - (pressing(control, M.BACKWARD) and 1 or 0)
    local boost, damp = track._svdrail_boost or 0, track._svdrail_damp or 0
    local moving_sign = self.speed < 0 and -1 or self.speed > 0 and 1 or input
    local speed_limit = boost > 0 and 24 or 16
    local acceleration = input * 12 + moving_sign * boost * 12 - (1.25 + damp * 3) * self.speed
    local speed = math.clamp(self.speed + acceleration * dt, -speed_limit, speed_limit)
    if math.abs(speed) < .02 then speed = 0 end
    if speed ~= 0 then
        local direction = speed < 0 and -1 or 1
        local reversed = direction ~= self.travel_sign
        if reversed and self.target ~= nil and player:GetDistanceSqToInst(track) > .001 then
            self.current_track = self.target
            set_target(self, track, direction)
        elseif reversed and Track.AreLinked(track, self.arrived_from) then
            set_target(self, self.arrived_from, direction)
        elseif self.target == nil or reversed then
            local previous = not reversed and self.arrived_from or nil
            select_track(self, previous, direction, control)
        end
        self.travel_sign = direction
        local target = self.target
        if target == nil then
            speed = 0
        else
            local p, q = player:GetPosition(), target:GetPosition()
            local dx, dz = q.x - p.x, q.z - p.z
            local distance = math.sqrt(dx * dx + dz * dz)
            local step = math.abs(speed) * dt
            if distance <= step then
                player.Physics:Teleport(q.x, 0, q.z)
                self.arrived_from, self.current_track = self.current_track, target
                if target.prefab == "svdrail_track_reverse" then
                    self.travel_sign, speed = -direction, -speed
                    set_target(self, self.arrived_from, self.travel_sign)
                else
                    select_track(self, self.arrived_from, direction, control)
                    if self.target == nil then speed = 0 end
                end
            else
                player.Physics:Teleport(p.x + dx * step / distance, 0, p.z + dz * step / distance)
            end
        end
    end
    self.speed = speed
    local rolling = math.abs(speed) > .1
    if self.visual ~= nil and self.visual._svd_rolling ~= rolling then
        self.visual._svd_rolling = rolling
        self.visual.AnimState:PlayAnimation(rolling and "empty_roll" or "empty", rolling)
    end
    M.SetRollingSound(player, rolling)
end

function Rider:OnRemoveFromEntity()
    self:DropOff(false)
end

return Rider
