require("stategraphs/commonstates")

local function idle(inst)
    inst.sg:GoToState("idle")
end

local function carrying(inst)
    for slot = 1, 9 do
        if inst.components.container:GetItemInSlot(slot) ~= nil then return true end
    end
    return false
end

local states = {
    State {
        name = "svd_turkey_packed",
        tags = { "busy" },
        onenter = function(inst) inst.AnimState:PlayAnimation("idle_loop", true) end,
    },
    State {
        name = "idle",
        tags = { "idle", "canrotate" },
        onenter = function(inst)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation(carrying(inst) and "loaded_idle" or "idle_loop", true)
            inst.sg:SetTimeout(8)
        end,
        ontimeout = function(inst)
            if not carrying(inst) then inst.AnimState:PlayAnimation("rest_loop", true) end
        end,
    },
    State {
        name = "gesture",
        tags = { "busy" },
        onenter = function(inst, clip)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation(clip)
            inst.sg:SetTimeout((clip == "look" or clip == "hiss") and .8 or .4)
        end,
        events = { EventHandler("animover", idle) },
        ontimeout = idle,
    },
}

CommonStates.AddWalkStates(states, nil, {
    startwalk = function(inst) return carrying(inst) and "carry_pre" or "walk_pre" end,
    stopwalk = function(inst) return carrying(inst) and "carry_pst" or "walk_pst" end,
    walk = function(inst) return carrying(inst) and "carry" or "walk_loop" end,
})

return StateGraph("svd_cat", states, {
    CommonHandlers.OnLocomote(false, true),
    EventHandler("onopen", function(inst, data)
        if inst:HasTag("svdpower_deployed") then
            inst.components.locomotor:Stop()
            if data ~= nil and data.doer ~= nil then inst:FacePoint(data.doer:GetPosition()) end
            inst.sg:GoToState("gesture", math.random(4) == 1 and "hiss" or "look")
        end
    end),
    EventHandler("onclose", function(inst)
        if inst:HasTag("svdpower_deployed") then idle(inst) end
    end),
}, "svd_turkey_packed")
