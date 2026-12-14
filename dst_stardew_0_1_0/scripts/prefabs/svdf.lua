local data=require("svdf_data")
local R=require("svdf_rules")
local defs=require("prefabs/farm_plant_defs").PLANT_DEFS
local T=require("svd_locale").Text
local result={}
local function guide(p,event,i)
 if p and p.userid and TheWorld.components.svd_economy then
  TheWorld.components.svd_economy:RecordQuestEvent(p,event,i)
 end
end
local DAY=TUNING.TOTAL_DAY_TIME
local function add(name,fn) table.insert(result,Prefab(name,fn)) end
local function base(anim,inv)
 local i=CreateEntity()
 i.entity:AddTransform()
 i.entity:AddAnimState()
 i.entity:AddSoundEmitter()
 i.entity:AddNetwork()
 if inv then MakeInventoryPhysics(i) end
 i.AnimState:SetBank("svdf")
 i.AnimState:SetBuild("svdf")
 i.AnimState:PlayAnimation(anim,true)
 return i
end
local function server(i)
 i.entity:SetPristine()
 if not TheWorld.ismastersim then return false end
 i:AddComponent("inspectable")
 return true
end
local function give(i,p,name,count)
 local item=SpawnPrefab(name)
 if not item then return end
 if count and count>1 then item.components.stackable:SetStackSize(count) end
 local pos=i:GetPosition()
 item.Transform:SetPosition(pos:Get())
 if p and p.components.inventory then p.components.inventory:GiveItem(item,nil,pos) end
 return item
end
local function time()
 return TheWorld.state.cycles+TheWorld.state.time
end
local function length(s)
 return TheWorld.state[s.."length"] or TUNING[string.upper(s).."_LENGTH"]
end
local function status(i)
 if i.components.crop.matured then return T("已成熟","Ready to harvest") end
 local r=data.by[i.components.crop.product_prefab]
 local left=math.max(0,i.goal-i.progress)
 return (R.allowed(r,TheWorld.state.season,i.mode) and "" or T("休眠 ","Dormant "))..string.format(T("还需 %.2f 天","%.2f days left"),left)
end
local function soil(i,r)
 local d=defs[({"carrot","potato","tomato"})[r.index%3+1]]
 i:AddComponent("farmplantstress")
 local s=i.components.farmplantstress
 i:AddComponent("farmsoildrinker")
 local water=i.components.farmsoildrinker
 water.getdrinkratefn=function() return not i.components.crop.matured and R.allowed(r,TheWorld.state.season,0) and d.moisture.drink_rate or 0 end
 water.onsoilmoisturestatechangefn=function(_,a,b) water:UpdateMoistureTime(a,b) end
 i:AddComponent("farmplanttendable")
 local tend=i.components.farmplanttendable
 tend.ontendtofn=function() s:SetStressed("happiness",false) return true end
 tend:SetTendable(true)
 local tests={
  happiness=function(_,v) return v end,
  nutrients=function(_,_,apply)
   local x,y,z=i.Transform:GetWorldPosition()
   local fm=TheWorld.components.farming_manager
   return fm and fm:CycleNutrientsAtPoint(x,y,z,d.nutrient_consumption,d.nutrient_restoration,not apply) or false
  end,
  moisture=function() return water:CalcPercentTimeHydrated()<d.moisture.min_percent end,
  family=function()
   local x,y,z=i.Transform:GetWorldPosition()
   return #TheSim:FindEntities(x,y,z,d.family_check_dist,{r.id.."_family"})<d.family_min_count
  end,
  killjoys=function()
   local x,y,z=i.Transform:GetWorldPosition()
   return #TheSim:FindEntities(x,y,z,TUNING.FARM_PLANT_KILLJOY_RADIUS,{"farm_plant_killjoy"})>d.max_killjoys_tolerance
  end,
  overcrowding=function()
   local count=0
   for _,v in ipairs(TheWorld.Map:GetEntitiesOnTileAtPoint(i.Transform:GetWorldPosition())) do
    if v:HasTag("farm_plant") then count=count+1 end
   end
   return count>TUNING.FARM_PANT_OVERCROWDING_MAX_PLANTS
  end,
  season=function() return false end,
 }
 for k,f in pairs(tests) do s:AddStressCategory(k,f) end
 i.checkpoint=function(final)
  for k,f in pairs(tests) do s:SetStressed(k,f(i,s.stressors[k],true)) end
  s:MakeCheckpoint()
  water:Reset()
  tend:SetTendable(not final)
  if final then s:CalcFinalStressState() end
 end
end
local function plant(r,field)
 return function()
  local i=base(r.id.."0")
  i:AddTag("svdf_crop")
  if field then i:AddTag("farm_plant") i:AddTag(r.id.."_family") end
  if not server(i) then return i end
  i:AddComponent("crop")
  local c=i.components.crop
  c.product_prefab=r.id
  c.Resume=function() end
  c.DoGrow=function() end
  c.Fertilize=function() return false end
  c.Mature=function() end
  c.OnLoad=nil -- overridden below
  i.components.inspectable.descriptionfn=status
  i.mode=0
  local function reset(again)
   i.again=again
   i.progress=0
   i.step=0
   i.season=TheWorld.state.season
   i.last=time()
   i.goal=R.days(r,length(i.season),i.mode,again)
   c.matured=false
   i:RemoveTag("notreadyforharvest")
   c.growthpercent=0
   i.AnimState:PlayAnimation(r.id..(again and "3" or "0"),true)
  end
  reset(false)
  if field then
   i:ListenForEvent("on_planted",function(_,evt) guide(evt and evt.doer,"svdf_plant",i) end)
   if not r.again then soil(i,r) end
   i:AddComponent("workable")
   i.components.workable:SetWorkAction(ACTIONS.DIG)
   i.components.workable:SetWorkLeft(1)
   i.components.workable:SetOnFinishCallback(function() i:Remove() end)
  else
   i.initfarm=function(farm)
    c.grower=farm
    i.mode=farm:HasTag("svd_farm_advanced") and 2 or 1
    reset(false)
   end
  end
  if not field and r.again then
   i:AddComponent("workable")
   i.components.workable:SetWorkAction(ACTIONS.DIG)
   i.components.workable:SetWorkLeft(1)
   i.components.workable:SetOnFinishCallback(function()
    if c.grower and c.grower:IsValid() then c.grower.components.grower:RemoveCrop(i) else i:Remove() end
   end)
  end
  local function render()
   c.growthpercent=math.min(1,i.progress/i.goal)
   c.matured=i.step==4
   i:RemoveTag("notreadyforharvest")
   local _,_,big=R.harvest(r,i.mode,i.components.farmplantstress and i.components.farmplantstress.stress_points or 99)
   i.large=c.matured and big
   i.AnimState:PlayAnimation(r.id..(i.large and "_big" or tostring(i.again and not c.matured and 3 or i.step)),true)
  end
  local function tick()
   local now=time()
   local dt=math.max(0,now-i.last)
   local s=i.season
   i.last=now
   i.season=TheWorld.state.season
   if c.matured then return end
   if R.allowed(r,s,i.mode) then i.progress=math.min(i.goal,i.progress+dt) end
   if not R.allowed(r,i.season,i.mode) then return end
   local target=math.min(4,math.floor(4*i.progress/i.goal+0.0000001))
   if target>i.step then
    while i.step<target do
     i.step=i.step+1
     if i.checkpoint then i.checkpoint(i.step==4) end
    end
    render()
   end
  end
  i:DoPeriodicTask(2,tick)
  i:WatchWorldState("season",tick)
  c.OnSave=function()
   tick()
   return {mode=i.mode,goal=i.goal,progress=i.progress,step=i.step,again=i.again,season=i.season,last=i.last}
  end
  c.OnLoad=function(_,v)
   if v then
    i.mode,i.goal,i.progress,i.step,i.again,i.season,i.last=v.mode,v.goal,v.progress,v.step,v.again,v.season,v.last
    render()
    i:DoTaskInTime(0,render)
   end
  end
  c.Harvest=function(_,p)
   if not c.matured then return false end
   local count,seeds=R.harvest(r,i.mode,i.components.farmplantstress and i.components.farmplantstress.stress_points or 99)
   c.matured=false
   local product=give(i,p,i.large and r.id.."_big" or r.id,count)
   guide(p,"svdf_reap",i)
   if seeds>0 and not i.large then give(i,p,r.seed,seeds) end
   if r.again then reset(true)
   elseif c.grower then c.grower.components.grower:RemoveCrop(i)
   else i:Remove() end
   return true,product
  end
  return i
 end
end
local function effect(r,eater)
 if not eater or not eater.components.locomotor then return end
 local loc=eater.components.locomotor
 local key=r.wine and "svdf_tipsy" or "svdf_boost"
 if eater[key] then eater[key]:Cancel() end
 loc:SetExternalSpeedMultiplier(eater,key,r.wine and .9 or 1.1)
 eater[key]=eater:DoTaskInTime(r.wine and 30 or 60,function()
  eater[key]=nil
  loc:RemoveExternalSpeedMultiplier(eater,key)
 end)
end
local function item(r,id,stats)
 add(id,function()
  local i=base(id,true)
  if id==r.seed then i:AddTag("deployedplant") i:AddTag("deployedfarmplant") end
  if id==r.id and r.cook then i:AddTag("cookable") end
  i.AnimState:SetRayTestOnBB(true)
  if id==r.id and r.kind=="fruit" then i:AddTag("svdf_fruit") end
  if id==r.out and r.wine then i:AddTag("svdf_wine") end
  if not server(i) then return i end
  i:AddComponent("inventoryitem")
  i:AddComponent("tradable")
  i.components.inventoryitem.atlasname="images/svdf.xml"
  i:AddComponent("stackable")
  i.components.stackable.maxsize=TUNING.STACK_SIZE_SMALLITEM
  if stats then
   i:AddComponent("edible")
   local e=i.components.edible
   e.foodtype=FOODTYPE.VEGGIE
   e.hungervalue,e.healthvalue,e.sanityvalue=unpack(stats)
   if id==r.out and (r.wine or r.key=="coffee") then e:SetOnEatenFn(function(_,p) effect(r,p) end) end
  end
  if id==r.id and r.cook then
   i:AddComponent("cookable")
   i.components.cookable.product=id.."_cooked"
  end
  if id==r.seed then
   i:AddComponent("plantable")
   i.components.plantable.product=r.id
   i.components.plantable.growtime=DAY
   i:AddComponent("farmplantable")
   i.components.farmplantable.plant=function()
    if R.allowed(r,TheWorld.state.season,0) then return r.id.."_field" end
   end
  elseif id==r.id.."_big" then
   i:AddComponent("workable")
   i.components.workable:SetWorkAction(ACTIONS.HAMMER)
   i.components.workable:SetWorkLeft(1)
   i.components.workable:SetOnFinishCallback(function()
    local more=math.random()<.75
    give(i,nil,r.id,more and 3 or 2)
    give(i,nil,r.seed,more and 2 or 3)
    i:Remove()
   end)
  elseif id~=r.out and r.key~="fiber" then
   i:AddComponent("perishable")
   i.components.perishable:SetPerishTime(DAY*r.life*(id==r.id and 1 or .65))
   i.components.perishable.onperishreplacement="spoiled_food"
   i.components.perishable:StartPerishing()
  end
  return i
 end)
end
for _,r in ipairs(data.list) do
 if not r.native then
  item(r,r.id,r.raw)
  if r.cook then item(r,r.id.."_cooked",r.cook) end
 end
 if r.seed then
  item(r,r.seed)
  add(r.id.."_field",plant(r,true))
  add(r.id.."_plot",plant(r,false))
 end
 if r.giant then item(r,r.id.."_big") end
 if r.out then item(r,r.out,r.drink) end
end
local function keg()
 local i=base("keg0")
 MakeObstaclePhysics(i,.45)
 i:AddTag("structure")
 i:AddTag("trader")
 if not server(i) then return i end
 i:AddComponent("trader")
 i.components.trader.acceptnontradable=true
 i:AddComponent("timer")
 i:AddComponent("pickable")
 local pick=i.components.pickable
 local timer=i.components.timer
 local function show()
  pick.product=i.ready and i.batch or nil pick.canbepicked=i.ready==true
  i.AnimState:PlayAnimation(i.ready and "keg2" or i.batch and "keg1" or "keg0",true)
 end
 pick:SetUp(nil) pick.FinishRegrowth=function() end
 pick.onpickedfn=function(_,p)
  guide(p,"svdf_brew",i)
  
  i.batch=nil i.ready=false show()
 end
 i.components.trader:SetAcceptTest(function(_,obj,p)
  local r=data.by[obj.prefab]
  return not i.batch and r and obj.prefab==r.id and r.out~=nil and (r.qty==1 or p and p.components.inventory and p.components.inventory:Has(r.id,r.qty))
 end)
 i.components.trader.onaccept=function(_,p,obj)
  local r=data.by[obj.prefab]
  if r.qty>1 then p.components.inventory:ConsumeByName(r.id,r.qty-1) end
  i.batch=r.out
  timer:StartTimer("brew",r.brew*DAY)
  show()
 end
 i:ListenForEvent("timerdone",function(_,v) if v.name=="brew" and i.batch then i.ready=true show() end end)
 i.components.inspectable.descriptionfn=function()
  if i.ready then return T("可以取出成品了。","Ready to collect.") end
  if i.batch then return string.format(T("还需 %.2f 天","%.2f days left"),(timer:GetTimeLeft("brew") or 0)/DAY) end
  return T("放入水果、蔬菜、小麦、啤酒花或蜂蜜。","Add fruit, vegetables, wheat, hops or honey.")
 end
 i:AddComponent("lootdropper")
 i:AddComponent("workable")
 i.components.workable:SetWorkAction(ACTIONS.HAMMER)
 i.components.workable:SetWorkLeft(4)
 i.components.workable:SetOnFinishCallback(function()
  if i.batch then local r=data.by[i.batch] give(i,nil,i.ready and i.batch or r.id,i.ready and 1 or r.qty) end
  i.components.lootdropper:DropLoot()
  i:Remove()
 end)
 i.OnSave=function(_,v) v.batch=i.batch v.ready=i.ready end
 i.OnLoad=function(_,v) if v and data.by[v.batch] then i.batch=v.batch i.ready=v.ready
  elseif v and v.batch then timer:StopTimer("brew") i.batch=nil i.ready=false end
  show() end
 show()
 return i
end
add("svdf_keg",keg)
table.insert(result,MakePlacer("svdf_keg_placer","svdf","svdf","keg0"))
return unpack(result)


