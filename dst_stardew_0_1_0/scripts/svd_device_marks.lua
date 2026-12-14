local M = {}

M.BOLT = "svdpower_bolt"
M.GOLD = "svd_gold_turkey_badge"

function M.Status(inst, key, art, x, y, scale, front, existing)
    local current = net_bool(inst.GUID, "svdpower.badge_" .. key)
    if not TheNet:IsDedicated() then
        local badge = existing or CreateEntity()
        if existing == nil then
            badge.entity:AddTransform()
            badge.entity:AddAnimState()
            badge.entity:SetParent(inst.entity)
            badge.persists = false
            badge:AddTag("CLASSIFIED")
            badge:AddTag("NOCLICK")
            badge.Transform:SetPosition(0, y, x)
            badge.AnimState:SetScale(scale, scale)
            badge.AnimState:SetFinalOffset(2)
            inst:ListenForEvent("onremove", function() if badge:IsValid() then badge:Remove() end end)
        end
        local last
        inst:DoPeriodicTask(.15, function()
            local visible, keep_color = true, false
            if front ~= nil then visible, keep_color = front(inst, badge) end
            local enabled = keep_color or current:value()
            if last ~= enabled then
                local bank = enabled and art or art .. "_gray"
                badge.AnimState:SetBank(bank)
                badge.AnimState:SetBuild(bank)
                badge.AnimState:PlayAnimation("idle")
                last = enabled
            end
            if visible then badge:Show() else badge:Hide() end
        end, 0)
    end
    return function(_, enabled)
        enabled = enabled == true
        if current:value() ~= enabled then current:set(enabled) end
    end
end

function M.Front(inst)
    return inst.AnimState:GetCurrentFacing() == FACING_DOWN
end

function M.Power(inst, y, front, existing, x)
    inst.SvdSetPowerMark = M.Status(inst, "power", M.BOLT, x or 0, y, .19, front, existing)
end

function M.Attach(inst, art, symbol, x, y, scale)
    if TheNet:IsDedicated() then return end
    local mark = CreateEntity()
    mark.entity:AddTransform()
    mark.entity:AddAnimState()
    mark.entity:AddFollower()
    mark.persists = false
    mark:AddTag("CLASSIFIED")
    mark:AddTag("NOCLICK")
    mark.AnimState:SetBank(art)
    mark.AnimState:SetBuild(art)
    mark.AnimState:PlayAnimation("idle")
    mark.AnimState:SetFinalOffset(2)
    mark.AnimState:SetScale(scale, scale)
    mark.entity:SetParent(inst.entity)
    mark.Follower:FollowSymbol(inst.GUID, symbol, x, y, 0)
    inst:ListenForEvent("onremove", function()
        if mark:IsValid() then mark:Remove() end
    end)
    return mark
end

return M
