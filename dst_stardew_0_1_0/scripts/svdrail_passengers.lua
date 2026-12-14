local M = {}
local Track = require("svdrail_track")
local rolling_volume = .5
local FREIGHT_SOUND = "svdrail_freight/train/rolling"
local ROLLING_CHANNEL = "svdrail_rolling"
M.FORWARD, M.BACKWARD, M.LEFT, M.RIGHT, M.EXIT = 1, 2, 4, 8, 16

function M.SetVolume(volume)
    rolling_volume = math.clamp(volume, 0, 1)
end

function M.SetRollingSound(inst, moving)
    moving = moving and rolling_volume > 0
    if moving == (inst._svdrail_rolling == true) then return end
    inst._svdrail_rolling = moving
    if moving then
        inst.SoundEmitter:PlaySound(FREIGHT_SOUND, ROLLING_CHANNEL, rolling_volume)
    else
        inst.SoundEmitter:KillSound(ROLLING_CHANNEL)
    end
end

local function send_control(player, control)
    local rider = player.components.svdrail_rider
    if rider ~= nil then
        rider:ReadControl(control)
    else
        SendModRPCToServer(MOD_RPC.svdrail.ride_control, control)
    end
end

local function send_movement(player)
    if player ~= ThePlayer then return end
    local control = 0
    if TheFrontEnd:GetActiveScreen() == player.HUD then
        if TheInput:IsControlPressed(CONTROL_MOVE_UP) then control = control + M.FORWARD end
        if TheInput:IsControlPressed(CONTROL_MOVE_DOWN) then control = control + M.BACKWARD end
        if TheInput:IsControlPressed(CONTROL_MOVE_LEFT) then control = control + M.LEFT end
        if TheInput:IsControlPressed(CONTROL_MOVE_RIGHT) then control = control + M.RIGHT end
    end
    send_control(player, control)
end

function M.HandleControl(player, control, down)
    if player ~= ThePlayer or player._svdrail_input == nil then return false end
    local exiting = control == CONTROL_ACTION or control == CONTROL_CONTROLLER_ACTION
    if exiting and not down then player._svdrail_exit_held = nil end
    if TheFrontEnd:GetActiveScreen() ~= player.HUD or IsPaused() then return false end
    if exiting then
        if down and not player._svdrail_exit_held then
            player._svdrail_exit_held = true
            send_control(player, M.EXIT)
        end
        return true
    end
    if control ~= CONTROL_SECONDARY or TheInput:GetHUDEntityUnderMouse() ~= nil then return false end
    if not down then return true end
    local inventory = player.replica.inventory
    local tool = inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local box = tool ~= nil and tool:HasTag("svdrail_track_tool") and tool.replica.container or nil
    local item = box ~= nil and box:GetItemInSlot(1) or nil
    if item == nil or inventory:GetActiveItem() ~= nil then return true end
    local point = TheInput:GetWorldPosition()
    if Track.GetPlacement(point, item.prefab == "svdrail_track_ocean_item") == nil then return true end
    local rider = player.components.svdrail_rider
    if rider ~= nil then
        rider:LayTrack(point)
    else
        SendModRPCToServer(MOD_RPC.svdrail.ride_lay_track, point.x, point.z)
    end
    return true
end

function M.SetLocalRiding(player, riding)
    if player ~= ThePlayer or player.components.playercontroller == nil then return end
    if riding == (player._svdrail_input ~= nil) then return end
    local controller = player.components.playercontroller
    controller:EnableMapControls(not riding)
    controller:Enable(not riding)
    if riding then
        player._svdrail_input = player:DoPeriodicTask(.12, send_movement, 0)
    else
        player._svdrail_input:Cancel()
        player._svdrail_input = nil
        player._svdrail_exit_held = nil
    end
end

return M
