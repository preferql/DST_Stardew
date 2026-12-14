local function drop_contents_before_burning(inst)
    local box = inst.components.container
    local owner = inst.components.inventoryitem:GetGrandOwner()
    if box ~= nil then box:DropEverything(owner ~= nil and owner:GetPosition() or inst:GetPosition()) end
end

local function is_mod_prefab(prefab)
    return prefab:match("^svd[_r]") or prefab:match("^svdpower_")
end

if not TheNet:IsDedicated() then
    local Facing = require("svd_structure_facing")
    local function rotate_preview(direction)
        local player = ThePlayer
        if player == nil or player.HUD == nil or TheFrontEnd:GetActiveScreen() ~= player.HUD then return false end
        local controller = player.components.playercontroller
        return controller ~= nil and Facing.RotatePreview(controller.placer, direction)
    end
    TheInput:AddKeyDownHandler(KEY_R, function() rotate_preview(1) end)
    TheInput:AddControlHandler(CONTROL_SCROLLBACK, function(down)
        if down and TheInput:GetControlIsMouseWheel(CONTROL_SCROLLBACK) then rotate_preview(1) end
    end)
    TheInput:AddControlHandler(CONTROL_SCROLLFWD, function(down)
        if down and TheInput:GetControlIsMouseWheel(CONTROL_SCROLLFWD) then rotate_preview(-1) end
    end)
end

AddPrefabPostInitAny(function(inst)
    local prefab = inst.prefab
    if TheWorld == nil or not TheWorld.ismastersim or prefab == nil or not is_mod_prefab(prefab)
        or inst.components.inventoryitem == nil then return end
    if inst.components.fuel == nil then inst:AddComponent("fuel") end
    inst.components.fuel.fuelvalue = TUNING.SMALL_FUEL
    if prefab == "svdrail_track_tool" or inst:HasTag("svdpower_portable") then
        inst.components.fuel:SetOnTakenFn(drop_contents_before_burning)
    end
end)

local recipe_names = {
    slow_farmplot = "svd_farm_basic",
    fast_farmplot = "svd_farm",
    svd_meatrack = "svd_meatrack_build",
    svd_farm_basic = "svd_farm_basic",
    svd_farm = "svd_farm",
}

AddPrefabPostInitAny(function(inst)
    if TheWorld == nil or not TheWorld.ismastersim or inst.prefab == nil then return end
    local prefab = inst.prefab
    if recipe_names[prefab] == nil and not is_mod_prefab(prefab) then return end
    local recipe = AllRecipes[recipe_names[prefab] or prefab]
    local workable = inst.components.workable
    if recipe == nil or recipe.placer == nil or workable == nil or workable.action ~= ACTIONS.HAMMER then return end
    if inst.components.lootdropper == nil then inst:AddComponent("lootdropper") end
    local lootdropper = inst.components.lootdropper
    lootdropper.droprecipeloot = false
    local finish = workable.onfinish
    workable:SetOnFinishCallback(function(building, worker)
        for _, ingredient in ipairs(recipe.ingredients) do
            for _ = 1, math.max(1, math.floor(ingredient.amount / 2)) do
                lootdropper:SpawnLootPrefab(ingredient.type)
            end
        end
        if finish ~= nil then finish(building, worker) end
    end)
end)
