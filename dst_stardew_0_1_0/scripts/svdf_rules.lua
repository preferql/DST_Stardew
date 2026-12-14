local R={}
function R.allowed(r,season,mode)
 if mode==2 and season=="winter" then return false end
 for _,s in ipairs(r.seasons) do if season==s then return true end end
 return false
end
function R.days(r,len,mode,again)
 if r.key=="ancient" then return again and 7 or len end
 local days=math.max(1,math.floor(len*(again and r.again or r.days)/28))
 return days/(again and 1 or mode==2 and 2 or mode==1 and 1.5 or 1)
end
function R.harvest(r,mode,stress)
 local seeds=0
 if not (r.rare or r.again) then
  if mode==1 then seeds=1 elseif mode==0 then seeds=stress<=6 and 2 or stress<=11 and 1 or 0 end
 end
 return r.count*(mode==2 and 2 or 1),seeds,mode==0 and r.giant and stress<=1
end
return R
