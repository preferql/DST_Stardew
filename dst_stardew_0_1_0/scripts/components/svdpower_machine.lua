local T = require("svd_locale").Text
local Cargo = require("svdrail_cargo")
local Bays = require("svdpower_bays")
local ASSEMBLY_TIME = 3
local COOK_TIME_MULTIPLIER = .5

local function amount(item)
    return item.components.stackable ~= nil and item.components.stackable:StackSize() or 1
end

local function ingredients_in(box)
    local list = {}
    for slot = 1, box:GetNumSlots() do
        local item = box:GetItemInSlot(slot)
        if item ~= nil then list[#list + 1] = item.prefab end
    end
    return list
end

local function amounts_for(names)
    local result = {}
    for _, name in ipairs(names) do result[name] = (result[name] or 0) + 1 end
    return result
end

local function take_list(input, requested)
    if input == nil then return nil end
    local remaining, selected = {}, {}
    for prefab, count in pairs(requested) do remaining[prefab] = count end
    for _, entry in ipairs(Cargo.Manifest(input)) do
        local prefab = entry.item.prefab
        local needed = remaining[prefab] or 0
        if needed > 0 then
            entry.count = math.min(needed, amount(entry.item))
            selected[#selected + 1] = entry
            remaining[prefab] = needed - entry.count
        end
    end
    for _, count in pairs(remaining) do if count > 0 then return nil end end
    return selected
end

local function spawn_result(prefab, count)
    local result = SpawnPrefab(prefab)
    if result ~= nil and result.components.stackable ~= nil then
        result.components.stackable:SetStackSize(count)
    end
    return result
end

local function room_for(box, count, result)
    return box ~= nil and result ~= nil and Cargo.Plan({ { slot = 1, item = result, count = count } }, box, false) or nil
end

local function material_recipe(recipe, prefab)
    if recipe == nil or recipe.product ~= prefab or recipe.placer ~= nil or #recipe.ingredients == 0
        or recipe.name:match("^wanderingtradershop_") or recipe.actionstr == "WANDERINGTRADERSHOP"
        or recipe.limitedamount or recipe.getlimitedrecipecount or recipe.manufactured or recipe.is_deconstruction_recipe
        or recipe.override_numtogive_fn
        or recipe.builder_tag or recipe.builder_skill or recipe.canbuild or recipe.require_special_event
        or #(recipe.character_ingredients or {}) > 0 or #(recipe.tech_ingredients or {}) > 0 then return nil end
    local materials = {}
    for _, ingredient in ipairs(recipe.ingredients) do
        if ingredient.type == prefab or ingredient.amount < 1 or not Prefabs[ingredient.type] then return nil end
        materials[ingredient.type] = (materials[ingredient.type] or 0) + ingredient.amount
    end
    return { result = prefab, count = recipe.numtogive or 1, ingredients = materials, name = recipe.name }
end

local function build_recipe(prefab)
    local chosen = material_recipe(AllRecipes[prefab], prefab)
    if chosen ~= nil then return chosen end
    for _, recipe in pairs(AllRecipes) do
        if chosen == nil or recipe.name < chosen.name then
            chosen = material_recipe(recipe, prefab) or chosen
        end
    end
    return chosen
end

local function matches_saved_recipe(old, recipe)
    if old == nil or recipe == nil or old.count ~= recipe.count then return false end
    for name, count in pairs(old.ingredients) do
        if recipe.ingredients[name] ~= count then return false end
    end
    for name in pairs(recipe.ingredients) do
        if old.ingredients[name] == nil then return false end
    end
    return true
end

local Machine = Class(function(self, inst)
    self.inst = inst
    self.kind = inst.prefab == "svdpower_cookpot" and "cookpot" or "assembler"
    self.paused = self.kind == "assembler"
    self.powered = false
    self.clock = GetTime()
    self.task = inst:DoPeriodicTask(.1, function() self:Tick(GetTime()) end)
end)

function Machine:InitCooker()
    self.kind = "cookpot"
    self.paused = false
    local stewer = self.inst.components.stewer
    self.native_cook = stewer.StartCooking
    local native_can_cook = stewer.CanCook
    stewer.CanCook = function(component)
        return (self.job == nil or self.paused) and native_can_cook(component)
    end
    stewer.StartCooking = function(component, player)
        local box = self.inst.components.container
        if component:IsDone() or not box:IsFull() or (self.job ~= nil and not self.paused) then return end
        if self.job ~= nil and self:HasOriginalPotIngredients() then
            self.paused = false
            return
        end
        local names = ingredients_in(box)
        if #names ~= 4 then return end
        self.recent = names
        self.next_dish = nil
        self.paused = false
        self:StartCooking(names, false, player ~= nil and player.userid or nil)
    end
end

function Machine:CanLearn(item)
    return self.kind == "assembler" and self.paused and item ~= nil and build_recipe(item.prefab) ~= nil
end

function Machine:Learn(item, giver)
    self.recipe = build_recipe(item.prefab)
    if giver ~= nil and giver.components.talker ~= nil then
        giver.components.talker:Say(T("已学习制造配方。右键启动。"))
    end
end

function Machine:Toggle(player)
    self.paused = not self.paused
    if self.kind == "assembler" and self.paused then
        if self.job ~= nil and not self.job.paid then
            self:Refund()
            self.job = nil
        end
        self:SetAssemblerWorking(false)
    end
    if self.kind == "cookpot" and self.job ~= nil then
        self:SetPotWorking(false)
        if not self.paused and not self:HasOriginalPotIngredients() then self.job = nil end
    end
    if player ~= nil and player.components.talker ~= nil then
        player.components.talker:Say(self.paused and T("已暂停") or T("已启动"))
    end
    return true
end

function Machine:SetAssemblerWorking(working)
    if self.visual_working == working then return end
    self.visual_working = working
    local inst = self.inst
    inst:SvdSetActivity(working)
    if inst.SoundEmitter == nil then return end
    if working then
        inst.SoundEmitter:PlaySound("dontstarve/common/researchmachine_lvl2_idle_LP", "svd_assembly", .30)
    else
        inst.SoundEmitter:KillSound("svd_assembly")
    end
end

function Machine:SetPotWorking(working)
    if self.visual_working == working then return end
    self.visual_working = working
    local inst = self.inst
    local box = inst.components.container
    box.canbeopened = not working
    if working then
        box:Close()
        inst.components.stewer.onstartcooking(inst)
    else
        inst.Light:Enable(false)
        inst.SoundEmitter:KillSound("snd")
        inst.AnimState:PlayAnimation(box:IsEmpty() and "idle_empty" or "idle_full")
    end
end

function Machine:HasOriginalPotIngredients()
    local present = amounts_for(ingredients_in(self.inst.components.container))
    for prefab, number in pairs(self.job.ingredients) do
        if present[prefab] ~= number then return false end
    end
    return self.inst.components.container:IsFull()
end

function Machine:StartCooking(names, automatic, chef_id, product, time)
    local cooking = require("cooking")
    if product == nil then product, time = cooking.CalculateRecipe("cookpot", names) end
    local recipe = product ~= nil and cooking.GetRecipe("cookpot", product) or nil
    if recipe == nil then return end
    self.job = {
        result = product, count = recipe.stacksize or 1, ingredients = amounts_for(names),
        remaining = TUNING.BASE_COOK_TIME * (time or 1) * (self.inst.components.stewer.cooktimemult or 1)
            * COOK_TIME_MULTIPLIER,
        automatic = automatic, chef_id = chef_id,
    }
end

function Machine:StartingPlan()
    local reserve_box = self.inst.components.container
    if self.job ~= nil or not reserve_box:IsEmpty() then return nil end
    if self.kind == "cookpot" then
        local stewer = self.inst.components.stewer
        if self.recent == nil or stewer.product ~= nil or reserve_box:IsOpen() then return nil end
    elseif self.recipe == nil then
        return nil
    end
    local input, output = Bays.Get(self.inst, -1), Bays.Get(self.inst, 1)
    if input == nil or output == nil then return nil end
    local requested = self.kind == "cookpot" and amounts_for(self.recent) or self.recipe.ingredients
    local selected = take_list(input, requested)
    if selected == nil then return nil end
    if self.kind == "cookpot" then
        if self.next_dish == nil then
            local cooking = require("cooking")
            local product, time = cooking.CalculateRecipe("cookpot", self.recent)
            local recipe = product ~= nil and cooking.GetRecipe("cookpot", product) or nil
            if recipe == nil then return nil end
            self.next_dish = { result = product, time = time, count = recipe.stacksize or 1 }
        end
    end
    local chosen = self.kind == "cookpot" and self.next_dish or self.recipe
    local count = self.kind == "cookpot" and chosen.count or 1
    local item = spawn_result(chosen.result, count)
    local plan = room_for(output, count, item)
    if item ~= nil then item:Remove() end
    if plan == nil then return nil end
    local reserve = Cargo.Plan(selected, reserve_box, false)
    if reserve == nil then return nil end
    return input, reserve
end

function Machine:WantsPower()
    if self.paused or self.inst:HasTag("burnt") then return false end
    if self.job ~= nil then
        return self.job.automatic and (self.job.remaining > 0 or self:HasRoomForResult())
    end
    return self:StartingPlan() ~= nil
end

function Machine:HasRoomForResult()
    local box = Bays.Get(self.inst, 1)
    if box == nil then return false end
    local count = self.kind == "cookpot" and self.job.count or 1
    local result = spawn_result(self.job.result, count)
    local room = room_for(box, count, result) ~= nil
    if result ~= nil then result:Remove() end
    return room
end

function Machine:Refund()
    local reserve = self.inst.components.container
    local input = Bays.Get(self.inst, -1)
    if input ~= nil then Cargo.Move(reserve, input, Cargo.Plan(Cargo.Manifest(reserve), input, true)) end
    local x, y, z = Bays.Point(self.inst, -1)
    for _, item in ipairs(reserve:RemoveAllItems()) do
        item.Transform:SetPosition(x, y, z)
    end
end

function Machine:StartAutomatic()
    local input, plan = self:StartingPlan()
    if input == nil then return end
    if not Cargo.Move(input, self.inst.components.container, plan) then self:Refund(); return end
    if self.kind == "cookpot" then
        local chosen = self.next_dish
        self:StartCooking(self.recent, true, nil, chosen.result, chosen.time)
        self.next_dish = nil
    else
        self.job = { result = self.recipe.result, count = self.recipe.count, remaining = ASSEMBLY_TIME,
            automatic = true, recipe = self.recipe }
    end
end

function Machine:Finish()
    local job = self.job
    if not job.automatic then
        self.job = nil
        self:SetPotWorking(false)
        local stewer = self.inst.components.stewer
        local original = stewer.cooktimemult
        local chef
        for _, player in ipairs(AllPlayers) do
            if player.userid == job.chef_id then chef = player; break end
        end
        stewer.cooktimemult = 0
        self.native_cook(stewer, chef)
        stewer.cooktimemult = original
        return
    end
    local output = Bays.Get(self.inst, 1)
    local count = self.kind == "cookpot" and job.count or 1
    local result = spawn_result(job.result, count)
    if room_for(output, count, result) == nil then
        if result ~= nil then result:Remove() end
        return
    end
    -- Use the actual inventory API again after planning. If another mod
    -- rejects the item, keep the entire batch ready for a later retry.
    if not output:GiveItem(result, nil, nil, false) then
        if result:IsValid() then result:Remove() end
        return
    end
    self.inst.components.container:DestroyContents()
    if self.kind == "assembler" and job.count > 1 then
        job.count, job.remaining, job.paid = job.count - 1, ASSEMBLY_TIME, true
        return
    end
    self.job = nil
    if self.kind == "cookpot" then self:SetPotWorking(false) end
end

function Machine:Tick(now)
    local elapsed = now - self.clock
    self.clock = now
    if self.paused or self.inst:HasTag("burnt") then return end
    if self.job == nil then
        if self.powered then self:StartAutomatic() end
        if self.kind == "assembler" and self.job == nil then self:SetAssemblerWorking(false) end
        return
    end
    if self.kind == "cookpot" and not self:HasOriginalPotIngredients() then
        self.job = nil
        self:SetPotWorking(false)
        return
    end
    local running = not self.job.automatic or self.powered
    if self.kind == "cookpot" then self:SetPotWorking(running) end
    if self.kind == "assembler" then self:SetAssemblerWorking(running) end
    if running then
        self.job.remaining = math.max(0, self.job.remaining - elapsed)
        if self.job.remaining == 0 then self:Finish() end
    end
end

function Machine:Destroy()
    self.task:Cancel()
    self.inst.components.container:DropEverything()
end

function Machine:OnSave()
    return { paused = self.paused, recent = self.recent, recipe = self.recipe, job = self.job }
end

function Machine:OnLoad(data)
    if data ~= nil then
        self.paused, self.recent, self.recipe, self.job = data.paused == true, data.recent, data.recipe, data.job
        if self.kind == "assembler" then
            self.recipe = self.recipe ~= nil and build_recipe(self.recipe.result) or nil
            if self.job ~= nil then
                local original = self.job.recipe or data.recipe
                local recipe = original ~= nil and material_recipe(AllRecipes[original.name or ""], self.job.result)
                    or build_recipe(self.job.result)
                if not matches_saved_recipe(original, recipe) then
                    if not self.job.paid then self.inst:DoTaskInTime(0, function() self:Refund() end) end
                    self.job = nil
                elseif self.job.recipe == nil then
                    self.job.recipe, self.job.remaining = recipe, ASSEMBLY_TIME
                end
            end
        end
    end
end

return Machine
