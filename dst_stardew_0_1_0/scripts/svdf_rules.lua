local R={}
function R.allowed(r,season,mode)
 if mode==2 and season=="winter" then return false end
 for _,s in ipairs(r.seasons) do if season==s then return true end end
 return false
end
function R.should_wilt(r,season,mode)
 return season~=nil and r.key~="ancient" and r.key~="gem" and not R.allowed(r,season,mode)
end
function R.days(r,len,mode,again)
 if r.key=="ancient" then return again and 7 or len end
 -- A repeat interval starts at harvest and never uses the farm's speed.
 if again then return math.max(1,math.floor(len*r.again/28+.5)) end
 local days=math.max(1,math.floor(len*r.days/28))
 return days/(mode==2 and 2 or mode==1 and 1.5 or 1)
end
-- Seed recovery is identical on soil, at a farm and in a birdcage.
function R.can_seed(r)
 return r~=nil and r.seed~=nil and not r.rare and not r.again
end
function R.harvest(r,mode,stress)
 local seeds=0
 if R.can_seed(r) then
  if mode==1 then seeds=1 elseif mode==0 then seeds=stress<=6 and 2 or stress<=11 and 1 or 0 end
 end
 return r.count+(mode==2 and 1 or 0),seeds,mode==0 and r.giant and stress<=1
end
return R
