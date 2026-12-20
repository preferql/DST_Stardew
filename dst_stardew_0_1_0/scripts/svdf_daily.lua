local data=require("svdf_data")
local Farming=require("svd_farming_rules")
local Seeds=require("svd_crop_seeds")
local function is_giant(item)
 if not (item and item.prefab) then return false end
 local native=item.prefab:match("^(.+)_oversized$")
 if native then return Seeds.IsStockCrop(native) end
 local id=Farming.Base(item.prefab):match("^(svdf_.+)_big$")
 return id~=nil and data.by[id]~=nil and data.by[id].giant==true
end
local function giant_near(players)
 for _,p in ipairs(players) do
  local inv=p.components.inventory
  if inv and (is_giant(inv:GetActiveItem()) or is_giant(inv:GetEquippedItem(EQUIPSLOTS.BODY)) or inv:FindItem(is_giant)) then return true end
  local x,y,z=p.Transform:GetWorldPosition()
  for _,obj in ipairs(TheSim:FindEntities(x,y,z,20,{"HAMMER_workable"},{"INLIMBO","burnt"})) do
   if is_giant(obj) then return true end
  end
 end
 return false
end
local giant_event="svdf_smash_giant"
local giant_label="敲开巨大作物"
local giant_info="用锤子在原地敲开新鲜巨大作物，自动领奖。无需搬到任务板。"
local function migrate(q)
 if q.id~="svd_d5_21" or q.claimed then return end
 q.description=giant_info
 local e=q.requirements[1]
 e.prefab,e.alternatives,e.alternative=nil,nil,nil
 e.event,e.label=giant_event,giant_label
end
local groups={
 veg={"carrot","potato","onion","garlic","tomato","corn","pepper","asparagus","pumpkin","eggplant"},
 fruit={"berries","berries_juicy","dragonfruit","durian","pomegranate","watermelon","cave_banana","fig"},
 wine={},alcohol={},produce={},fruitcrop={}
}
for _,r in ipairs(data.list) do
 if r.seed then
  table.insert(groups.produce,r.id)
  if r.kind=="fruit" then table.insert(groups.fruitcrop,r.id) end
 end
 if r.wine then
  table.insert(groups.alcohol,r.out)
  if r.key~="honey" and r.key~="wheat" and r.key~="hops" then table.insert(groups.wine,r.out) end
 end
end
local pool={
 {"cutgrass",10,5,"basic",3},{"log",8,5,"basic",3},{"flint",3,5,"basic",2},{"honey",2,5,"orchard",1},{"petals",3,5,"basic",2},
 {"!svdf_harvest",6,10,"basic",3,"farm"},{"!svdf_bird",2,10,"basic",2,"birdcage"},{"!pick_berry",8,8,"basic",2,"warm"},
 {"pinecone",5,5,"orchard",2},{"!svdf_cook",2,10,nil,nil,"cookpot"},
 {"veg",8,20,"better",2},{"cookedmeat",3,15,"orchard",3},{"!svdf_harvest",12,20,"better",2,"farm"},
 {"produce",6,20,"better",2,"stock"},{"honey",4,15,"hops",2},{"alcohol",2,20,"orchard",3,"stock"},
 {"ice",10,15,"basic",3,"winter"},{"fruit",4,15,"better",3},
 {"fruitcrop",12,40,"starfruit",2,"stock"},{"wine",3,50,"starfruit",2,"stock"},{"!"..giant_event,1,35,"better",4,"giant_near"},
 {{"svdf_drink_wheat","svdf_drink_hops"},1,35,"orchard",5,"stock"},
 {"wine",5,80,"gem",1,"stock"},{{"svdf_drink_starfruit","svdf_drink_ancient"},1,80,"ancient",1,"stock"}
}
local labels={veg="原版蔬菜",fruit="原版水果",fruitcrop="星露谷水果",produce="星露谷作物",["!"..giant_event]=giant_label,alcohol="任意酒",
 ["!svdf_harvest"]="采收成熟作物",["!svdf_bird"]="鸟笼换种",["!pick_berry"]="采集浆果",["!svdf_cook"]="收取锅料理"}
local seasons={
 spring={{"parsnip","kale"},{"bean","strawberry"},"summer"},
 summer={{"wheat","radish"},{"hops","blueberry"},"autumn"},
 autumn={{"bokchoy","beet"},{"grape","cranberry"},"winter"},
 winter={{"parsnip","kale"},{"bean","strawberry"},"spring"}}
local function choose(a) return a[math.random(#a)] end
local function bonus(key,n,s)
 local a=seasons[s]
 if (TheWorld.state.remainingdaysinseason or 99)<3 then a=seasons[a[3]] end
 local p
 if key=="orchard" then p=data.by[choose({"apple","apricot","cherry","orange","peach","pomegranate"})].id
 else p="svdf_"..(key=="basic" and choose(a[1]) or key=="better" and choose(a[2]) or key).."_seeds" end
 return {reward="item",item=p,amount=n}
end
local function build(j,s,players)
 local a=pool[j]
 local k,n,gate=a[1],a[2],a[6]
 local req={}
 if gate=="winter" and s~="winter" or gate=="warm" and s=="winter" then return end
 if gate=="giant_near" then
  if not giant_near(players) then return end
 elseif gate=="stock" then
  local total,held=0,{}
  for _,p in ipairs(groups[k] or k) do
   local count=0
   for _,v in ipairs(players) do
    if v.components.inventory then
     local _,num=v.components.inventory:Has(p,n)
     count=count+(num or 0)
    end
   end
   if count>0 then total=total+count table.insert(held,p) end
  end
  if k=="wine" or type(k)=="table" then
   local want=k=="wine" and n or #k
   if #held<want then return end
   for i=1,want do req[i]={prefab=held[i],required=1} end
  elseif total<n then return end
 elseif gate and gate~="winter" and gate~="warm" then
  local found=false
  for _,v in ipairs(players) do
   local x,y,z=v.Transform:GetWorldPosition()
   for _,obj in ipairs(TheSim:FindEntities(x,y,z,55,nil,{"INLIMBO"})) do
    if obj.prefab==gate or gate=="farm" and (obj:HasTag("farm_plant") or obj:HasTag("svd_farmplot") or obj:HasTag("soil"))
     or gate=="cookpot" and obj.components.stewer then found=true break end
   end
   if found then break end
  end
  if not found then return end
 end
 if #req==0 then
  local e={required=n,label=labels[k]}
  if k:sub(1,1)=="!" then e.event=k:sub(2)
  elseif groups[k] then e.prefab=groups[k][1] e.alternatives=groups[k]
  else e.prefab=k end
  req[1]=e
 end
 local rewards={{reward="coins",amount=a[3]}}
 if a[4] then rewards[2]=bonus(a[4],a[5],s) end
 return {id=string.format("svd_d5_%02d",j),requirements=req,rewards=rewards,description=gate=="giant_near" and giant_info or nil}
end
local ranges={["普通"]={1,10},["稀有"]={11,18},["罕见"]={19,22},["极其罕见"]={23,24}}
local function roll(old,tier,x,y,owner)
 local s=TheWorld and TheWorld.state and TheWorld.state.season
 if not seasons[s] then return old end
 local a=ranges[tier]
 if a and math.random()<(a[1]==23 and .10 or .30) then
  for _,v in ipairs(old.rewards) do if v.item and (v.item:find("sketch") or v.item:find("permit") or v.item:find("unlock_stone")) then return old end end
  local choices,players={},{}
  for _,p in ipairs(AllPlayers or {}) do if owner==nil or p.userid==owner then table.insert(players,p) end end
  for j=a[1],a[2] do
   local q=build(j,s,players)
   if q and q.id~=x and q.id~=y then table.insert(choices,q) end
  end
  if #choices>0 then return choose(choices) end
 end
 local amount=({pick_grass=2,trees=2,seeds=3,berries=1})[old.id]
 if amount then
  local q={}
  for k,v in pairs(old) do q[k]=v end
  q.rewards={unpack(old.rewards)}
  table.insert(q.rewards,bonus(old.id=="berries" and "better" or "basic",amount,s))
  return q
 end
 return old
end
return {roll=roll,build=build,is_giant=is_giant,giant_event=giant_event,migrate=migrate}


