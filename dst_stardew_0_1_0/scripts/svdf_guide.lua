-- Only the current step is saved. Append new steps to extend existing saves.
local stages = {
    {"交给任务板1根树枝，领取种子。冬天领春种，开春再种。","Give the board 1 Twig. Winter gifts are for spring.",nil,nil,nil},
    {"在锄过的土或农场播种星露谷种子。交5根胡萝卜可领基础农场图纸。","Plant a Stardew seed in tilled soil or a farm. Give the board 5 Carrots for a basic farm plan.","svdf_plant","播种","Plant",5},
    {"收获星露谷作物。成熟后可跨季采收，未成熟的普通作物过季枯萎。","Harvest a Stardew crop. Ripe crops keep. Most unripe crops wilt out of season.","svdf_reap","采收","Harvest",5},
    {"用星露谷普通单收作物（如防风草）喂鸟换种。原版、复收和珍稀作物无效。","Feed a raw Parsnip or another common single-harvest Stardew crop to a caged bird.","svdf_trade_seed","喂鸟换种","Get seeds",10},
    {"右键使用建造券，在制造栏放置酿酒桶。酿好后亲手收取饮品，薄荷代收不计。","Use the voucher, place a Keg from crafting and collect a drink yourself. Mint’s pickups do not count.","svdf_brew","收取饮品","Collect a drink",15},
}
local packs={autumn={"bokchoy","wheat"},summer={"wheat","radish"},spring={"parsnip","kale"}}
local function open(n,season)
    local row=stages[n]
    if not row then return end
    local req={required=1,progress=0,event=row[3],label=row[4],en=row[5]}
    local rewards={{reward="coins",amount=row[6]}}
    if n==4 then rewards[2]={reward="item",item="svd_keg_voucher",amount=1} end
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
    if q and q.step==4 and not q.claimed then
        q.rewards[2]={reward="item",item="svd_keg_voucher",amount=1}
    end
    if q and (q.step==3 or q.step==4 or q.step==5) and not q.claimed then
        q.description,q.en=stages[q.step][1],stages[q.step][2]
    end
    if not q or q.claimed or (q.step==1 and q.season~=season) then
        state.quests[4]=open(q and q.claimed and q.step+1 or 1,season) or q
    end
end
return {Open=open,Sync=sync}
