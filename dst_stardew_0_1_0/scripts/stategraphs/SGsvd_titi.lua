require("stategraphs/commonstates")

local function idle(inst)
    inst.sg:GoToState("idle")
end

local states = {
    State {
        name = "idle",
        tags = { "idle", "canrotate" },
        onenter = function(inst)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation("idle_loop", true)
            inst.sg:SetTimeout(6)
        end,
        ontimeout = function(inst)
            inst.AnimState:PlayAnimation("rest_loop", true)
        end,
    },
    State {
        name = "gesture",
        tags = { "busy" },
        onenter = function(inst, clip)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation(clip)
            inst.sg:SetTimeout(clip == "look" and .95 or .4)
        end,
        events = { EventHandler("animover", idle) },
        ontimeout = idle,
    },
    State {
        name = "svdrail_harvest",
        tags = { "busy" },
        onenter = function(inst, work)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation(work.digging and "dig" or "chop")
            inst.sg.statemem.work = work
            inst.sg:SetTimeout(.9)
        end,
        timeline = {
            TimeEvent(9 * FRAMES, function(inst)
                local work = inst.sg.statemem.work
                if work ~= nil then work.action() end
            end),
        },
        ontimeout = idle,
    },
    State {
        name = "hit",
        tags = { "busy" },
        onenter = function(inst)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation("hit")
        end,
        events = { EventHandler("animover", idle) },
    },
    State {
        name = "death",
        tags = { "busy", "dead" },
        onenter = function(inst)
            inst.components.locomotor:StopMoving()
            RemovePhysicsColliders(inst)
            inst.AnimState:PlayAnimation("death")
        end,
    },
}

CommonStates.AddWalkStates(states)
return StateGraph("svd_titi", states, {
    CommonHandlers.OnLocomote(false, true),
    CommonHandlers.OnDeath(),
    EventHandler("attacked", function(inst)
        if not inst.components.health:IsDead() then inst.sg:GoToState("hit") end
    end),
    EventHandler("onopen", function(inst, data)
        if not inst.components.health:IsDead() then
            inst.components.locomotor:Stop()
            if not inst.sg:HasStateTag("busy") then
                if data ~= nil and data.doer ~= nil then inst:FacePoint(data.doer:GetPosition()) end
                inst.sg:GoToState("gesture", "look")
            end
        end
    end),
}, "idle")
