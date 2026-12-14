local data=require("svdf_data")
local R=require("svdf_rules")
local T=require("svd_locale").Text
local cooking=require("cooking")
local function name(id,zh,en)
 STRINGS.NAMES[string.upper(id)]=T(zh,en)
 RegisterInventoryItemAtlas("images/svdf.xml",id..".tex")
end
table.insert(PrefabFiles,"svdf")
table.insert(Assets,Asset("ANIM","anim/svdf.zip"))
table.insert(Assets,Asset("ATLAS","images/svdf.xml"))
table.insert(Assets,Asset("IMAGE","images/svdf.tex"))
AddMinimapAtlas("images/svdf.xml")
for _,r in ipairs(data.list) do
 if not r.native then
  name(r.id,r.zh,r.en)
  if r.cook then name(r.id.."_cooked","烤"..r.zh,"Roasted "..r.en) end
  if r.kind~="other" then AddIngredientValues({r.id},{[r.kind]=1},r.cook~=nil) end
 end
 if r.seed then
  name(r.seed,r.seedzh,r.seeden)
  STRINGS.NAMES[string.upper(r.id.."_field")]=T(r.zh,r.en)
  STRINGS.NAMES[string.upper(r.id.."_plot")]=T(r.zh,r.en)
 end
 if r.giant then name(r.id.."_big","巨大"..r.zh,"Giant "..r.en) end
 if r.out then name(r.out,r.dzh,r.den) end
end
name("svdf_keg","酿酒桶","Keg")
STRINGS.RECIPE_DESC.SVDF_KEG=T("将作物酿成酒或蔬菜汁。","Brew wine, beer and juice.")
AddRecipe2("svdf_keg",{Ingredient("boards",4),Ingredient("rope",2),Ingredient("goldnugget",2)},TECH.SCIENCE_TWO,{placer="svdf_keg_placer",atlas="images/svdf.xml",image="svdf_keg.tex"},{"COOKING","GARDENING"})
AddComponentPostInit("grower",function(g)
 local old=g.PlantItem
 function g:PlantItem(seed,doer)
  local r=data.by[seed.prefab]
  if seed.prefab=="svd_adaptive_crop_seeds" and seed.components.plantable and data.by[seed.components.plantable.product] and data.by[seed.components.plantable.product].seed then return false end
  if not r or seed.prefab~=r.seed then return old(self,seed,doer) end
  local f=self.inst
  if not f:HasTag("svd_farmplot") or not self:IsEmpty() or not self:IsFertile() or f:HasTag("burnt")
   or not R.allowed(r,TheWorld.state.season,f:HasTag("svd_farm_advanced") and 2 or 1) then return false end
  local plant=SpawnPrefab(r.id.."_plot")
  if not plant then return false end
  local pos=f:GetPosition()
  local off=self.croppoints[1]
  plant.Transform:SetPosition(pos.x+off.x,pos.y+off.y,pos.z+off.z)
  plant.persists=false
  plant.initfarm(f)
  self.crops[plant]=true
  self.isempty=false
  f:AddTag("NOCLICK")
  if self.onplantfn then self.onplantfn(seed) end
  seed:Remove()
  if doer and doer.userid and TheWorld.components.svd_economy then
   TheWorld.components.svd_economy:RecordQuestEvent(doer,"svdf_plant",self.inst)
  end
  TheWorld:PushEvent("itemplanted",{doer=doer,pos=pos})
  return true
 end
end)
AddPrefabPostInit("birdcage",function(i)
 if not TheWorld.ismastersim then return end
 local t=i.components.trader
 local accept,receive=t.test,t.onaccept
 t:SetAcceptTest(function(inst,item,giver,...)
  local r=data.by[item.prefab]
  if r and r.seed and item.prefab==r.id then
   local bird=i.components.occupiable and i.components.occupiable:GetOccupant()
   return not r.rare and bird~=nil and not bird:HasTag("bird_mutant_rift") and not bird:HasTag("bird_mutant")
  end
  return accept(inst,item,giver,...)
 end)
 t.onaccept=function(inst,giver,item,...)
  local r=data.by[item.prefab]
  if r and r.seed and r.id==item.prefab and not r.rare and not item.components.edible then
   inst.components.lootdropper:SpawnLootPrefab(r.seed)
  else receive(inst,giver,item,...) end
  if giver and (r and r.seed or Prefabs[item.prefab.."_seeds"]) and TheWorld.components.svd_economy then
   TheWorld.components.svd_economy:RecordQuestEvent(giver,"svdf_bird",inst)
   if r and r.seed and not r.rare and r.id==item.prefab then
    TheWorld.components.svd_economy:RecordQuestEvent(giver,"svdf_trade_seed",inst)
   end
  end
 end
end)


