-- Match weather.lua's candidate radius around the original strike, not the rod.
local RODS={"lightningrod"}
local IGNORE={"playerghost","INLIMBO"}
local function lower_priority(pos)
    local busy,alternative={},false
    for _,rod in ipairs(TheSim:FindEntities(pos.x,pos.y,pos.z,40,RODS,IGNORE)) do
        if rod.prefab=="svdpower_rod" and (rod.svd_ready or
                (rod.components.timer and rod.components.timer:TimerExists("cell"))) then
            busy[#busy+1]=rod
        elseif not rod.components.lightningblocker then
            alternative=true
        end
    end
    if alternative and #busy>0 then return busy end
end

return function(world)
    local push=world.PushEvent
    function world:PushEvent(event,data,...)
        if event~="ms_sendlightningstrike" or not data or not data.x or not data.z then
            return push(self,event,data,...)
        end
        local busy=lower_priority(data)
        if not busy then return push(self,event,data,...) end
        -- Only mask redundant rods for the synchronous weather dispatch.
        -- Vanilla still selects a rod, handles blockers and spawns the actual bolt.
        for _,rod in ipairs(busy) do rod:RemoveTag("lightningrod") end
        local ok,result=pcall(push,self,event,data,...)
        for _,rod in ipairs(busy) do
            if rod:IsValid() then rod:AddTag("lightningrod") end
        end
        if not ok then error(result,0) end
        return result
    end
end
