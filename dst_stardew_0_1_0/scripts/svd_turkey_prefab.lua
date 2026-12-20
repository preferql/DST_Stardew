local T = require("svd_locale").Text
local Marks = require("svd_device_marks")

local function make_turkey(prefab, uses_gold)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()
    MakeCharacterPhysics(inst, 40, .3)
    inst.DynamicShadow:SetSize(1.4, .65)
    inst.Transform:SetFourFaced()
    local packed = prefab .. "_packed"
    inst.AnimState:SetBank(packed)
    inst.AnimState:SetBuild(packed)
    inst.AnimState:PlayAnimation("idle_loop", true)
    inst:AddTag("svdpower_portable")
    if uses_gold then inst:AddTag("svd_gold_turkey") end
    inst._svd_turkey_paused = net_bool(inst.GUID, "svdpower.turkey_paused")
    inst._svd_turkey_bound = net_bool(inst.GUID, "svdpower.turkey_bound")
    if not uses_gold then inst._svd_sample_hint = net_tinybyte(inst.GUID, "svdpower.turkey_sample_hint") end
    inst:AddTag("notraptrigger")
    require("svd_shelter").Protect(inst)
    inst.entity:SetPristine()
    local badge = Marks.Attach(inst, uses_gold and "svd_gold_turkey_badge" or "svdpower_bolt",
        "body", 0, -107, uses_gold and .55 or .19)
    local function show_badge(i)
        return i:HasTag("svdpower_deployed") and i.AnimState:GetCurrentFacing() ~= FACING_UP
    end
    if uses_gold then
        inst.SvdSetGoldMark = Marks.Status(inst, "gold", Marks.GOLD, 0, 0, .55, show_badge, badge)
    else
        Marks.Power(inst, 0, show_badge, badge)
    end
    if not TheWorld.ismastersim then return inst end

    inst.entity:SetCanSleep(false)
    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = uses_gold and "images/svd_gold_turkey.xml" or "images/svdpower_icons.xml"
    inst.components.inventoryitem.imagename = prefab
    inst.components.inventoryitem.nobounce = true
    inst:AddComponent("container")
    inst.components.container:WidgetSetup(prefab)
    inst.components.container.canbeopened = false
    inst:AddComponent("locomotor")
    inst.components.locomotor.walkspeed = 4
    local live = uses_gold and "svd_goldcat" or "svd_voltcat"
    inst:SetStateGraph("SGsvd_cat")
    inst:AddComponent("svdpower_transfer")
    local transfer = inst.components.svdpower_transfer
    local walking_mask = inst.Physics:GetCollisionMask()
    inst.SvdSetTurkeyAppearance = function(i, deployed)
        local bank = deployed and live or packed
        -- SetBank resolves the current clip before the next state starts.
        if not deployed then i.AnimState:PlayAnimation("idle_loop", true) end
        i.AnimState:SetBank(bank)
        i.AnimState:SetBuild(bank)
        i.Physics:SetCollisionMask(deployed and walking_mask or COLLISION.GROUND)
        i.sg:GoToState(deployed and "idle" or "svd_turkey_packed")
    end
    inst.components.inventoryitem:SetOnDroppedFn(function()
        transfer:ClearBindings()
        if not transfer.deployed then
            local x, _, z = inst.Transform:GetWorldPosition()
            inst.Physics:Teleport(x, 0, z)
            inst.Physics:Stop()
        end
    end)
    if uses_gold then
        transfer:UseGoldFuel()
    else
        transfer:UseFilterSlot()
        inst.SvdWantsPower = function() return transfer:WantsPower() end
        inst.SvdIsPaused = function() return transfer.paused end
        inst.SvdSetPowered = function(_, powered) transfer.powered = powered end
        local grid = TheWorld.components.svdpower_world
        if grid ~= nil then
            grid:Register(inst, "turkey", nil, 1)
            inst:ListenForEvent("onremove", function() grid:Unregister(inst) end)
        end
    end
    transfer:SetDeployed(false)
    inst.components.inspectable.descriptionfn = function()
        if uses_gold then
            if transfer.source == nil then return T("手持它右键点击取物容器。") end
            if transfer.destination == nil or transfer.binding_output then return T("再右键点击存物容器。") end
            if not transfer.deployed then return T("已绑定两个容器。右键地面放置。") end
            return string.format(T("燃料剩余 %.1f 天。可从取物容器或随身货物补充金块。"),
                transfer.fuel / TUNING.TOTAL_DAY_TIME)
        end
        if transfer.source == nil then return T("手持它右键点击取物容器。") end
        if transfer.destination == nil then return T("再右键点击存物容器。") end
        if not transfer.deployed then return T("已绑定两个容器。右键地面放置。") end
        local sample = transfer:SamplePrefab()
        local status = transfer.powered and T("正在搬运。") or T("等待物品、空位或电力。")
        return status .. (sample ~= nil and (T("筛选：") .. (STRINGS.NAMES[string.upper(sample)] or sample))
            or T("在上方筛选格放入样品，可以指定搬运物品。"))
    end
    return inst
end

return make_turkey
