require("prefabutil")
local bank="svd_irrigation"
local result={}
local function voucher()
    local i=CreateEntity()
    i.entity:AddTransform()
    i.entity:AddAnimState()
    i.entity:AddNetwork()
    MakeInventoryPhysics(i)
    i.AnimState:SetBank("blueprint")
    i.AnimState:SetBuild("blueprint")
    i.AnimState:PlayAnimation("idle")
    MakeInventoryFloatable(i,"med",nil,0.75)
    i.entity:SetPristine()
    if not TheWorld.ismastersim then return i end
    i:AddComponent("inventoryitem")
    i.components.inventoryitem:ChangeImageName("blueprint")
    i:AddComponent("inspectable")
    return i
end
table.insert(result,Prefab("svd_keg_voucher",voucher,{Asset("ANIM","anim/blueprint.zip"),Asset("INV_IMAGE","blueprint")}))
local function water(inst)
    local mgr=TheWorld.components.farming_manager
    local day=TheWorld.state.cycles
    if not mgr or inst.watered_day==day then return end
    inst.watered_day=day
    local x,_,z=inst.Transform:GetWorldPosition()
    local step=TILE_SCALE or 4
    for dx=-1,1 do
        for dz=-1,1 do
            local dist=math.abs(dx)+math.abs(dz)
            if dist<inst.svd_tier then
                local tx,tz=x+step*dx,z+step*dz
                if TheWorld.Map:GetTileAtPoint(tx,0,tz)==WORLD_TILES.FARMING_SOIL
                    and not mgr:IsSoilMoistAtPoint(tx,0,tz) then
                    mgr:AddSoilMoistureAtPoint(tx,0,tz,TUNING.WATERINGCAN_WATER_AMOUNT)
                end
            end
        end
    end
end
local function sprinkler(tier)
    local id="svd_sprinkler"..tier
    local function fn()
        local inst=CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        inst.AnimState:SetBank(bank)
        inst.AnimState:SetBuild(bank)
        inst.AnimState:PlayAnimation(id,true)
        inst:AddTag("structure")
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end
        inst.svd_tier=tier
        inst:AddComponent("inspectable")
        inst:AddComponent("lootdropper")
        inst:AddComponent("workable")
        inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
        inst.components.workable:SetWorkLeft(3)
        inst.components.workable:SetOnFinishCallback(function(i)
            i.components.lootdropper:DropLoot()
            i:Remove()
        end)
        inst:WatchWorldState("cycles",water)
        inst.OnSave=function(i,t)t.watered_day=i.watered_day end
        inst.OnLoad=function(i,t)i.watered_day=t and t.watered_day or nil end
        return inst
    end
    table.insert(result,Prefab(id,fn))
    table.insert(result,MakePlacer(id.."_placer",bank,bank,id))
end
for tier=1,3 do sprinkler(tier) end
return unpack(result)

