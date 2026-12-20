local F = {}
F.thresholds = {60,228,462,780,1290,1980,2880,4140,6000,9000}
F.xp = {
    coffee=4,tulip=7,parsnip=8,bean=9,jazz=10,kale=17,strawberry=18,cauliflower=23,
    rhubarb=26,ancient=38,hops=6,wheat=6,blueberry=10,sunflower=5,radish=15,
    spangle=15,poppy=20,melon=27,cabbage=28,starfruit=43,bokchoy=14,cranberry=14,
    grape=14,beet=16,amaranth=21,artichoke=22,yam=22,rose=29,gem=64,
    native=8,plot=4,
}
F.mult = {1.25,1.5,2}
function F.Level(xp)
    for i,n in ipairs(F.thresholds) do if xp<n then return i-1 end end
    return #F.thresholds
end
function F.Roll(level,random)
    random=random or math.random
    if level>=6 and random()<(level-5)*.01 then return 3 end
    if random()<.01+.02*level then return 2 end
    if random()<.02+.04*level then return 1 end
    return 0
end
function F.Id(id,g)
    return g and g>0 and id.."_q"..g or id
end
function F.Base(id)
    return id and (id:match("^(svdf_[%w_]+)_q[123]$") or id)
end
return F
