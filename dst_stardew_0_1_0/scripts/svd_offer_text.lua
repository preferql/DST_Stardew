local zh=require("svd_locale").IsChinese
local M={}
function M.Key(product, random)
    if not random then return product.key end
    local id=product.prefab
    return "random:" .. (id:match("_sketch$") and id or product.key)
end
function M.Describe(product,random,sold)
    local pack,limit=product.pack,product.daily_limit
    local left=math.max(0,limit-sold)
    local bulk=math.min(10,math.floor(left/pack))
    local text=random and (zh and "随机，" or "Random. ") or ""
    local price=product.price
    if zh then
        text=text..(pack>1 and price.."金/"..pack.."粒" or price.."金/件")
            .."，今日限购 "..left.."/"..limit..(pack>1 and "粒。" or "件。")
        if bulk>1 then text=text.."Ctrl＋左键最多"..bulk..(pack>1 and "包。" or "件。") end
    else
        text=text..(pack>1 and pack.." for " or "")..price..(price==1 and " coin" or " coins")
            ..(pack>1 and ". " or " each. ")..left.."/"..limit..(pack>1 and " seeds left." or " left.")
        if bulk>1 then text=text.." Ctrl+click ×"..bulk.."." end
    end
    return text
end
return M
