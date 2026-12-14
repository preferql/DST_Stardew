local Track = require("svdrail_track")
local Visuals = require("svdrail_visuals")

local ATLAS = "images/svdrail_icons.xml"
local TYPES = { "default", "ocean", "boost", "damp", "reverse" }

local function use_art(inst, bank)
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation("idle")
end

local function update_map_icon(track)
    track.MiniMapEntity:SetIcon(string.format("svdrail_map_%03d.tex", track._svd_track_map:value()))
end

local function refresh(inst)
    if not Track.Valid(inst) then return end
    local neighbours = Track.Neighbours(inst)
    inst._svd_track_map:set(Track.MapConnections(inst, neighbours))
    update_map_icon(inst)
    if neighbours[2] ~= nil then
        local a, b = neighbours[1]:GetPosition(), neighbours[2]:GetPosition()
        inst.Transform:SetRotation(-math.atan2(b.z-a.z, b.x-a.x) * RADIANS)
    elseif neighbours[1] ~= nil then
        inst:FacePoint(neighbours[1]:GetPosition())
    end
end

local function mark_burnt(inst)
    local adjacent = Track.Neighbours(inst)
    inst:AddTag("burnt")
    inst.MiniMapEntity:SetEnabled(false)
    inst:SetInherentSceneAction(nil)
    inst.AnimState:SetMultColour(.36, .32, .29, 1)
    inst:RemoveComponent("propagator")
    for _, other in ipairs(adjacent) do refresh(other) end
end

local function hammer(inst)
    local adjacent = Track.Neighbours(inst)
    inst.components.lootdropper:DropLoot()
    inst:Remove()
    for _, other in ipairs(adjacent) do refresh(other) end
end

local function make_track(name, kind)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetPriority(-10)
    inst.entity:AddNetwork()
    inst:AddTag("structure")
    inst:AddTag("svdrail_track")
    inst._svd_track_map = net_byte(inst.GUID, "svdrail.map", "svdrail_map_dirty")
    inst:ListenForEvent("svdrail_map_dirty", update_map_icon)
    update_map_icon(inst)
    use_art(inst, name)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    inst:SetInherentSceneAction(ACTIONS.SVDRAIL_RIDE)
    inst.entity:SetPristine()
    Visuals.Register(inst)
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("lootdropper")
    inst.components.lootdropper:SetLoot({ name .. "_item" })
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(1)
    inst.components.workable:SetOnFinishCallback(hammer)
    MakeSmallBurnable(inst, nil, nil, true)
    MakeSmallPropagator(inst)
    inst.components.burnable:SetOnBurntFn(mark_burnt)
    inst._svdrail_boost = kind == "boost" and .7 or 0
    inst._svdrail_damp = kind == "damp" and .7 or 0
    -- Store the track orientation alongside its world coordinates.
    inst.OnLoad = function(i, data)
        if data ~= nil and data.burnt then mark_burnt(i) end
        if data ~= nil and data.rotation ~= nil then i.Transform:SetRotation(data.rotation) end
    end
    inst.OnSave = function(i, data)
        data.burnt = i:HasTag("burnt")
            or i.components.burnable ~= nil and i.components.burnable:IsBurning() or nil
        data.rotation = i.Transform:GetRotation()
    end
    inst:DoTaskInTime(0, refresh)
    return inst
end

local function inventory_entity(name)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    use_art(inst, name)
    MakeInventoryFloatable(inst, "small", .05, { .8, .5, .8 })
    return inst
end

local function inventory_item(inst, image)
    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = ATLAS
    inst.components.inventoryitem.imagename = image
end

local function make_track_item(name)
    local inst = inventory_entity(name .. "_item")
    inst:AddTag("svdrail_track_item")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inventory_item(inst, name)
    inst:AddComponent("stackable")
    inst.components.stackable.maxsize = TUNING.STACK_SIZE_LARGEITEM
    inst.svdrail_track_prefab = name
    return inst
end

local function lay_track(tool, player, point)
    local container = tool.components.container
    local item = container:GetItemInSlot(1)
    if item == nil or item.svdrail_track_prefab == nil or player == nil
        or tool.components.inventoryitem.owner ~= player or player:HasTag("playerghost")
        or player.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) ~= tool then return false end
    local position, anchor = Track.GetPlacement(point, item.svdrail_track_prefab == "svdrail_track_ocean")
    if position == nil or player:GetDistanceSqToPoint(position:Get()) > 20^2 then return false end
    local rail = SpawnPrefab(item.svdrail_track_prefab)
    if rail == nil then return false end
    local consumed = container:RemoveItem(item, false)
    if consumed == nil then rail:Remove(); return false end
    consumed:Remove()
    rail.Transform:SetPosition(position:Get())
    if anchor == nil then rail.Transform:SetRotation(player.Transform:GetRotation()) end
    refresh(rail)
    for _, other in ipairs(Track.Neighbours(rail)) do refresh(other) end
    player.SoundEmitter:PlaySound("dontstarve_DLC001/common/firesupressor_craft")
    return true
end

local function equip(tool, owner)
    owner.AnimState:OverrideSymbol("swap_object", "swap_hammer", "swap_hammer")
    owner.AnimState:Show("ARM_carry")
    owner.AnimState:Hide("ARM_normal")
    tool.components.container.canbeopened = true
    tool.components.container:Open(owner)
end

local function unequip(tool, owner)
    owner.AnimState:Hide("ARM_carry")
    owner.AnimState:Show("ARM_normal")
    tool.components.container:Close(owner)
    tool.components.container.canbeopened = false
end

local function tool()
    local inst = inventory_entity("svdrail_track_tool")
    inst:AddTag("svdrail_track_tool")
    inst:AddTag("allow_action_on_impassable")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inventory_item(inst, "svdrail_track_tool")
    inst:AddComponent("equippable")
    inst.components.equippable:SetOnEquip(equip)
    inst.components.equippable:SetOnUnequip(unequip)
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("svdrail_track_tool")
    inst.components.container.canbeopened = false
    inst.SvdLayTrack = lay_track
    return inst
end

local function passenger_cart()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.Transform:SetFourFaced()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("NOCLICK")
    inst.AnimState:SetFinalOffset(1)
    use_art(inst, "svdrail_freight_cart")
    inst.AnimState:PlayAnimation("empty")
    inst.persists = false
    inst.entity:SetPristine()
    return inst
end

local prefabs = {
    Prefab("svdrail_track_tool", tool, { Asset("ANIM", "anim/svdrail_track_tool.zip") }),
    Prefab("svdrail_passenger_cart", passenger_cart, { Asset("ANIM", "anim/svdrail_freight_cart.zip") }),
}
for _, kind in ipairs(TYPES) do
    local name, variant = "svdrail_track_" .. kind, kind
    local assets = { Asset("ANIM", "anim/" .. name .. ".zip") }
    prefabs[#prefabs + 1] = Prefab(name, function() return make_track(name, variant) end, assets)
    prefabs[#prefabs + 1] = Prefab(name .. "_item", function() return make_track_item(name) end,
        { Asset("ANIM", "anim/" .. name .. "_item.zip") })
end
return unpack(prefabs)
