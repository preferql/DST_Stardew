require("stategraphs/commonstates")

local function idle(inst)
    inst.sg:GoToState("idle")
end

local states = {
    State {
        name = "mint_rest",
        tags = { "mint_resting" },
        onenter = function(inst)
            inst.components.locomotor:StopMoving()
            inst.AnimState:PlayAnimation("rest_pre")
        end,
        events = { EventHandler("animover", function(inst)
            if inst.AnimState:IsCurrentAnimation("rest_pre") then inst.AnimState:PlayAnimation("rest_loop", true) end
        end) },
    },
    State {
        name = "mint_wake",
        tags = { "busy" },
        onenter = function(inst)
            inst.AnimState:PlayAnimation("rest_pst")
        end,
        events = { EventHandler("animover", idle) },
    },
    State {
        name = "svdrail_harvest",
        tags = { "busy" },
        onenter = function(inst, action)
            inst.Physics:Stop()
            inst.AnimState:PlayAnimation("gather")
            inst.sg.statemem.action = action
            inst.sg:SetTimeout(.9)
        end,
        timeline = {
            TimeEvent(9 * FRAMES, function(inst)
                local action = inst.sg.statemem.action
                if action ~= nil then action() end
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

CommonStates.AddIdle(states)
CommonStates.AddWalkStates(states)

local events = {
    CommonHandlers.OnLocomote(false, true),
    CommonHandlers.OnDeath(),
    EventHandler("attacked", function(inst)
        if not inst.components.health:IsDead() then inst.sg:GoToState("hit") end
    end),
}

return StateGraph("svd_mint", states, events, "idle")
