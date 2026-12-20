local T=require("svd_locale").Text
local atlas="images/svd_irrigation.xml"
table.insert(PrefabFiles,"svd_irrigation")
table.insert(Assets,Asset("ANIM","anim/svd_irrigation.zip"))
table.insert(Assets,Asset("ATLAS",atlas))
table.insert(Assets,Asset("IMAGE","images/svd_irrigation.tex"))
local names={
    keg={"酿酒桶图纸","Keg Blueprint"},
    rod={"高级避雷针图纸","Lightning Rod Plan"},
    solar={"太阳能板图纸","Solar Panel Plan"},
    storage={"储能站图纸","Storage Plan"},
    sprinkler1={"普通洒水器图纸","Sprinkler Plan"},
    sprinkler2={"优质洒水器图纸","Quality Sprinkler Plan"},
    sprinkler3={"铱制洒水器图纸","Iridium Sprinkler Plan"},
}
for key,row in pairs(names) do
    STRINGS.NAMES["SVD_"..string.upper(key).."_SKETCH"]=T(row[1],row[2])
end
local tiers={
    {"普通洒水器","Sprinkler",2,1,{Ingredient("goldnugget",1),Ingredient("cutstone",1),Ingredient("twigs",4)}},
    {"优质洒水器","Quality Sprinkler",6,5,{Ingredient("goldnugget",1),Ingredient("cutstone",3),Ingredient("twigs",4),Ingredient("transistor",1)}},
    {"铱制洒水器","Iridium Sprinkler",9,9,{Ingredient("svdpower_battery",1),Ingredient("gears",1),Ingredient("bluegem",1),Ingredient("transistor",1),Ingredient("cutstone",3)}},
}
for j,t in ipairs(tiers) do
    local id="svd_sprinkler"..j
    local up=string.upper(id)
    STRINGS.NAMES[up]=T(t[1],t[2])
    STRINGS.RECIPE_DESC[up]=T("种植"..t[3].."级，每晨浇"..t[4].."块耕地。","Farming "..t[3]..". Waters "..t[4].." tile(s) at dawn.")
    STRINGS.CHARACTERS.GENERIC.DESCRIBE[up]=STRINGS.RECIPE_DESC[up]
    if j==3 then
        STRINGS.RECIPE_DESC[up]=T("种植9级到任务板等级页领图纸。","Farming 9. Claim the plan at the quest board.")
    end
    RegisterInventoryItemAtlas(atlas,id..".tex")
    AddRecipe2(id,t[5],TECH.LOST,{placer=id.."_placer",min_spacing=.75,atlas=atlas,image=id..".tex"},{"GARDENING"})
end

STRINGS.NAMES.SVD_KEG_VOUCHER=T("酿酒桶建造券","Keg Voucher")
STRINGS.CHARACTERS.GENERIC.DESCRIBE.SVD_KEG_VOUCHER=T("右键使用，免费建造一次酿酒桶。","Use to place one free Keg from crafting.")
-- Use DST's native prepaid building slot. No temporary recipe unlock,
-- no material removal, and cancelling a placement does not lose the credit.
local redeem=AddAction("SVD_REDEEM_KEG",T("兑换建造机会","Redeem Keg"),function(act)
    local p,item=act.doer,act.invobject
    if not p or p:HasTag("playerghost") or not item or item.prefab~="svd_keg_voucher"
        or not item:IsValid() or not item.components.inventoryitem
        or item.components.inventoryitem:GetGrandOwner()~=p then return false end
    local builder=p.components.builder
    if not builder then return false end
    if builder:IsBuildBuffered("svdf_keg") then
        if p.components.talker then p.components.talker:Say(T("请先放置已预制的酿酒桶。","Place your buffered Keg first.")) end
        return false
    end
    builder:SetBuildBuffered("svdf_keg",true)
    item:Remove()
    p:PushEvent("refreshcrafting")
    if p.components.talker then p.components.talker:Say(T("打开制造栏，放置酿酒桶。","Place your Keg from the crafting menu.")) end
    return true
end)
redeem.rmb=true
AddStategraphActionHandler("wilson",ActionHandler(redeem,"doshortaction"))
AddStategraphActionHandler("wilson_client",ActionHandler(redeem,"doshortaction"))
