-- Only the current step is saved. Append new steps to extend existing saves.
local stages = {
    {"交给任务板1根树枝，领取种子。冬天领春种，开春再种。","Give the board 1 Twig. Winter gifts are for spring.",nil,nil,nil},
    {"在锄过的土或农场播种星露谷种子。交5根胡萝卜可领基础农场图纸。","Plant a Stardew seed in tilled soil or a farm. Give the board 5 Carrots for a basic farm plan.","svdf_plant","播种","Plant",5},
    {"收获成熟的星露谷作物。基础农场的一次性普通作物会返种。","Harvest a Stardew crop. Basic farms return seeds for common single-harvest crops.","svdf_reap","采收","Harvest",5},
    {"高级农场双收不返种。用普通星露谷生作物喂笼中鸟换种。","Advanced farms double crops, no seeds. Feed a common raw Stardew crop to a caged bird.","svdf_trade_seed","喂鸟换种","Get seeds",10},
    {"用炼金引擎制作酿酒桶。放入作物，等酿好后收取饮品。","Craft a Keg at an Alchemy Engine. Add produce and collect a finished drink.","svdf_brew","收取饮品","Collect a drink",15},
}
local packs={autumn={"bokchoy","wheat"},summer={"wheat","radish"},spring={"parsnip","kale"}}
local function open(n,season)
    local row=stages[n]
    if not row then return end
    local req={required=1,progress=0,event=row[3],label=row[4],en=row[5]}
    local rewards={{reward="coins",amount=row[6]}}
    if n==1 then
        req.prefab="twigs"
        local pack=packs[season] or packs.spring
        rewards={}
        for j,k in ipairs(pack) do
            rewards[j]={reward="item",item="svdf_"..k.."_seeds",amount=4-j}
        end
    end
    return {kind="farm",id="farm_"..n,step=n,season=season,description=row[1],en=row[2],
        requirements={req},rewards=rewards,claimed=false}
end
local function sync(state,season)
    local q=state.quests[4]
    if not q or q.claimed or (q.step==1 and q.season~=season) then
        state.quests[4]=open(q and q.claimed and q.step+1 or 1,season) or q
    end
end
return {Open=open,Sync=sync}
