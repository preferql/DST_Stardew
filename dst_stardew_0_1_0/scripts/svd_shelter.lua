-- Server-owned shelter animations. The worker remains the only owner of its pack.
local M={}
local logs={log=true,livinglog=true,driftwood_log=true}

function M.Protect(i)
    i:AddTag("notarget")
    i:AddTag("noattack")
    i:AddTag("houndfriend")
end

function M.Wet()
    return TheWorld.state.israining or TheWorld.state.issnowing
end

local function level(storage,mint)
    if storage:IsFull() then return 2 end
    for _,item in pairs(storage.slots) do
        if mint and item.components.edible and not item:HasTag("spoiled")
            or not mint and logs[item.prefab] then return 1 end
    end
    return 0
end

local function wake_clip(self,stay)
    if not self.entered_at then return "wake0" end
    local t=GetTime()-self.entered_at
    if stay then return t<3.25 and "stir0" or t<6.5 and "stir1" or t<9.5 and "stir2" or "stir3" end
    return t<3.25 and "wake0" or t<6.5 and "wake1" or t<9.5 and "wake2" or "leave"
end

local function cancel_transition(self)
    if self.shelter_task then
        self.shelter_task:Cancel()
        self.shelter_task=nil
    end
end

local function queue_loop(self,clip,seconds)
    local inst=self.inst
    cancel_transition(self)
    inst.AnimState:PushAnimation(clip,true)
    -- An offscreen altar can stop advancing its animation queue. Keep the
    -- server's final pose current without waking the entire structure.
    self.shelter_task=inst:DoTaskInTime(seconds+.1,function()
        self.shelter_task=nil
        if self.sheltered and not self.leaving_until and not inst.AnimState:IsCurrentAnimation(clip) then
            inst.AnimState:PlayAnimation(clip,true)
        end
    end)
end

-- A full logging altar is a separate reason to sleep, even during daylight.
-- All other sheltered workers are only waiting out weather until nightfall.
local function settle(self,arriving)
    if not self.sheltered or self.leaving_until then return end
    local i=self.inst
    local full_logger=i.components.svdpower_logger~=nil and i.components.container:IsFull()
    if not full_logger and not M.Wet() then return end -- Work owns the exit
    local sleep=full_logger or TheWorld.state.isnight==true
    if self.shelter_sleep==sleep then return end
    self.shelter_sleep=sleep
    local anim=i.AnimState
    if sleep then
        self.entered_at=GetTime()
        anim:PlayAnimation(arriving and "enter" or "doze")
        queue_loop(self,"sleep",12)
    else
        if arriving then
            anim:PlayAnimation("tuck")
        else
            anim:PlayAnimation(wake_clip(self,true))
        end
        self.entered_at=nil
        queue_loop(self,"watch",arriving and 10/12 or .6)
    end
end

function M.Refresh(i)
    local mint=i.components.svdrail_harvester
    local owner=mint or i.components.svdpower_logger
    if not owner then return end
    local n=level(i.components.container,mint)
    local a=i.AnimState
    local function toggle(name,show)
        if show then a:Show(name) else a:Hide(name) end
    end
    if mint then
        toggle("snack",n==1)
        toggle("fruit",n==2)
        if mint.dead then
            a:SetSymbolMultColour("body",.88,.54,.30,1)
            a:SetSymbolMultColour("gem",.24,.20,.23,1)
        else
            a:SetSymbolMultColour("body",1,1,1,1)
            a:SetSymbolMultColour("gem",1,1,1,1)
        end
    else
        toggle("log0",n>0)
        toggle("log1",n>0)
        toggle("log2",n==2)
        local bright=owner.powered and 1 or .3
        a:SetSymbolMultColour("gem",bright,bright,bright,1)
    end
    toggle("snowleft",TheWorld.state.issnowcovered)
    toggle("snowright",TheWorld.state.issnowcovered)
    i._svd_stock=n
    settle(owner,false)
end

function M.Attach(i)
    i.AnimState:PlayAnimation("open",true)
    local function queue()
        if not i._svd_stock_task then
            i._svd_stock_task=i:DoTaskInTime(0,function()
                i._svd_stock_task=nil
                M.Refresh(i)
            end)
        end
    end
    i:ListenForEvent("itemget",queue)
    i:ListenForEvent("itemlose",queue)
    i:WatchWorldState("issnowcovered",queue)
    i:WatchWorldState("isnight",queue)
    M.Refresh(i)
    queue()
end

local function enter(self,w)
    w.components.locomotor:Stop()
    w.Physics:Stop()
    w.Physics:SetActive(false)
    w:AddTag("NOCLICK")
    w:Hide()
    self.sheltered=true
    settle(self,true)
    M.Refresh(self.inst)
end

function M.Reset(self)
    cancel_transition(self)
    self.sheltered=nil
    self.shelter_sleep=nil
    self.entered_at=nil
    self.shelter_since=nil
    self.leaving_until=nil
    if self.inst:IsValid() then
        self.inst.AnimState:PlayAnimation("open",true)
        M.Refresh(self.inst)
    end
end

-- A short exit transition is shared by the weather, task and unloading paths.
function M.Wake(self,w)
    self.shelter_since=nil
    if not self.sheltered then return false end
    if not self.leaving_until then
        cancel_transition(self)
        self.leaving_until=GetTime()+.60
        self.inst.AnimState:PlayAnimation(wake_clip(self))
        return true
    end
    if GetTime()<self.leaving_until then return true end
    M.Reset(self)
    w.Physics:SetActive(true)
    w:RemoveTag("NOCLICK")
    w:Show()
    w.sg:GoToState("idle")
    return false
end

-- Only called after the worker's normal target selection, or a blocked unload.
function M.Rest(self,w,needed)
    if self.leaving_until or not needed then return M.Wake(self,w) end
    if self.sheltered then
        settle(self,false)
        return true
    end
    if w.components.container:IsOpen() or w.sg:HasStateTag("busy") then
        self.shelter_since=nil
        return false
    end
    self.shelter_since=self.shelter_since or GetTime()
    if GetTime()-self.shelter_since<6 then return false end
    if w:GetDistanceSqToInst(self.inst)>1.35^2 then
        if w.sg:HasStateTag("mint_resting") then
            w.sg:GoToState("mint_wake")
        else
            local point=self.inst:GetPosition()
            w:FacePoint(point)
            w.components.locomotor:GoToPoint(point,nil,false)
        end
    else
        enter(self,w)
    end
    return true
end

return M
