local T = require("svd_locale").Text
require "prefabutil"
local BuilderName = require("svd_builder_name")

local assets = {
    Asset("ANIM", "anim/svd_shipping_bin.zip"),
    Asset("ANIM", "anim/svd_shipping_bin_open.zip"),
}

local function show_bin(inst, bank)
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation("idle")
end

local function onhammered(inst)
    inst.components.container:DropEverything()
    SpawnPrefab("collapse_small").Transform:SetPosition(inst.Transform:GetWorldPosition())
    inst:Remove()
end

local function make_bin(prefab, advanced)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()
    MakeObstaclePhysics(inst, .5)
    show_bin(inst, prefab)
    inst.MiniMapEntity:SetIcon(prefab .. ".tex")
    inst:AddTag("structure"); inst:AddTag("chest"); inst:AddTag("svd_shipping_bin")
    inst:SetInherentSceneAction(ACTIONS.RUMMAGE)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst._svd_sell_immediately = advanced

    inst:ListenForEvent("onbuilt", function(box, data)
        local builder = data ~= nil and data.builder or nil
        if builder ~= nil then
            box._svd_owner_id = builder.userid
            box._svd_owner_name = BuilderName.ValidName(builder.name)
        end
    end)
    inst.OnSave = function(box, data)
        data.owner_id = box._svd_owner_id
        data.owner_name = box._svd_owner_name
    end
    inst.OnLoad = function(box, data)
        if data ~= nil and type(data.owner_id) == "string" and data.owner_id ~= "" then
            box._svd_owner_id = data.owner_id
        end
        box._svd_owner_name = BuilderName.ValidName(data ~= nil and data.owner_name or nil)
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = function(box)
        local economy = TheWorld.components.svd_economy
        local pending = 0
        if economy ~= nil then
            local container = inst.components.container
            if container ~= nil then
                for slot = 1, container:GetNumSlots() do
                    local item = container:GetItemInSlot(slot)
                    if item ~= nil and economy:GetPrice(item.prefab, item) ~= nil then
                        pending = pending + (item.components.stackable ~= nil and item.components.stackable:StackSize() or 1)
                    end
                end
            end
        end
        local payout = T("出售所得团队共享。")
        if economy ~= nil and economy.personal_coins_enabled then
            payout = box._svd_owner_id ~= nil and T("出售所得归建造者。")
                or T("这个箱子缺少建造者记录。请取出商品，放入有建造者的收购箱。")
        end
        local rule = advanced and T("同类满1金即时出售，零头累计。","Instant sale at 1 coin per type. Fractions carry over.")
            or T("同类满1金明晨出售，零头累计。","Dawn sale at 1 coin per type. Fractions carry over.")
        return string.format(T("%s\n已登记物品：%d\n%s\n%s"), BuilderName.InspectLine(box), pending, rule, payout) .. "\n" .. (economy and economy:PreviewBin(box) or "")
    end
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svd_shipping_bin")
    inst.components.container.onopenfn = function(box) show_bin(box, prefab .. "_open") end
    inst.components.container.onclosefn = function(box) show_bin(box, prefab) end
    -- The vanilla treasure-chest widget already has nine slots. With no item
    -- test callback, every item can be stored and unknown items stay untouched.
    if advanced then
        -- Sell after complete item moves, including stack merges and freight provenance updates.
        inst:DoPeriodicTask(.5, function(box)
            local economy = TheWorld.components.svd_economy
            if economy ~= nil and not box.components.container:IsEmpty() then economy:SellShippingBinNow(box) end
        end)
    else
        inst:ListenForEvent("itemget", function(box, data)
            local item = data ~= nil and data.item or nil
            local economy = TheWorld.components.svd_economy
            if item == nil or economy == nil or economy:GetPrice(item.prefab, item) == nil then return end
            if box.components.talker ~= nil and (not economy.personal_coins_enabled or box._svd_owner_id ~= nil) then
                if box._summary then box._summary:Cancel() end
                box._summary=box:DoTaskInTime(.35,function(b)
                    b._summary=nil
                    local msg=economy:PreviewBin(b)
                    if msg then b.components.talker:Say(T("明晨结算\n","At dawn\n")..msg) end
                end)
            end
        end)
    end
    inst:AddComponent("talker")
    inst.components.talker.font = TALKINGFONT
    inst.components.talker.fontsize = 28
    -- Talker expects a Vector3 here (it reads .x/.y/.z), not an RGBA table.
    inst.components.talker.colour = Vector3(1, 1, 1)
    inst.components.talker.offset = Vector3(0, -400, 0)
    local economy = TheWorld.components.svd_economy
    if economy ~= nil then economy:RegisterShippingBin(inst) end
    inst:ListenForEvent("onremove", function(box)
        local current = TheWorld.components.svd_economy
        if current ~= nil then current:UnregisterShippingBin(box) end
    end)
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(onhammered)
    return inst
end

local advanced = "svd_shipping_bin_advanced"
return Prefab("svd_shipping_bin", function() return make_bin("svd_shipping_bin", false) end, assets),
    MakePlacer("svd_shipping_bin_placer", "svd_shipping_bin", "svd_shipping_bin", "idle"),
    Prefab(advanced, function() return make_bin(advanced, true) end, {
        Asset("ANIM", "anim/svd_shipping_bin_advanced.zip"),
        Asset("ANIM", "anim/svd_shipping_bin_advanced_open.zip"),
    }),
    MakePlacer(advanced .. "_placer", advanced, advanced, "idle")
