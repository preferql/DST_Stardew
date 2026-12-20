local T = require("svd_locale").Text
local Catalog = require("svd_wanderer_products")

local Shop = Class(function(self, inst)
    self.inst = inst
    self.shop_type = inst:HasTag("svd_beginner_npc") and Catalog.beginner_id or Catalog.RollWandererType()
    self.unlock_count = 0
    self.random_day = -1
    self.random_prefab = ""
    self.purchase_day = -1
    self.purchased_today = {}
    self:Sync()
    self:GetRandomProduct()
    inst:WatchWorldState("cycles", function()
        self:ResetDailyPurchases()
        self:GetRandomProduct()
        inst:PushEvent("svd_wanderer_random_stock_changed", { prefab = self.random_prefab })
    end)
end)

function Shop:GetTypeDef()
    return Catalog.types[self.shop_type]
end

function Shop:UseBuilderType()
    self.shop_type = Catalog.builder_id
    self.random_day, self.random_prefab = -1, ""
    self:Sync()
    self:GetRandomProduct()
    local npc = self.inst._svd_wanderer_npc
    if npc ~= nil and npc:IsValid() then npc:SetMerchantAppearance(self.shop_type) end
end

function Shop:IsOpen()
    if self.shop_type == Catalog.beginner_id then return true end
    local npc = self.inst._svd_wanderer_npc
    if npc ~= nil and npc:IsValid() then return npc:CanTrade() end
    return not TheWorld.state.isnight
end

function Shop:GetDay()
    return math.max(1, math.floor(TheWorld.state.cycles or 0) + 1)
end

function Shop:ResetDailyPurchases()
    local day = self:GetDay()
    if self.purchase_day ~= day then
        self.purchase_day = day
        self.purchased_today = {}
    end
end

function Shop:StockSummary()
    self:ResetDailyPurchases()
    local summary={}
    local random=self:GetRandomProduct()
    local current=random and require("svd_offer_text").Key(random,true)
    for k,v in pairs(self.purchased_today) do
        if k==current or not k:match("^random:") then summary[k]=v end
    end
    return require("json").encode(summary)
end

function Shop:GetDailyLimit(product)
    return product.daily_limit
end

function Shop:Sync()
    if self.inst._svd_shop_type ~= nil then self.inst._svd_shop_type:set(self.shop_type) end
    if self.inst._svd_shop_unlocks ~= nil then self.inst._svd_shop_unlocks:set(self.unlock_count) end
    if self.inst._svd_shop_random ~= nil then self.inst._svd_shop_random:set(self.random_prefab) end
end

local data=require("svdf_data")
local data_by_seed={}
for _,r in ipairs(data.list) do if r.seed and not r.rare then data_by_seed[r.seed]=true end end
function Shop:SeedStock()
 local season=TheWorld.state.season
 local stamp=tostring(self:GetDay())..season
 if self.seed_stamp~=stamp then
  self.seed_stamp=stamp
  self.seed_stock={}
  local choices={}
  if season~="winter" then
   for _,v in ipairs(self:GetTypeDef().catalog) do
    local r=data.by[v.prefab]
    if r and r.key~="parsnip" and table.contains(r.seasons,season) then table.insert(choices,v.key) end
   end
  end
  for i=1,math.min(7,#choices) do table.insert(self.seed_stock,table.remove(choices,math.random(#choices))) end
 end
 return self.seed_stock
end
function Shop:SeedSlot(key)
 if key=="svdf_parsnip_seeds" then return 0 end
 for j,v in ipairs(self:SeedStock()) do if v==key then return math.max(0,j-3) end end
 return 99
end
function Shop:DisplayOffer()
 local offer=self:GetVisibleRandomOffer()
 if self.shop_type~=9 then return offer end
 local a={offer,"svdf_parsnip_seeds"}
 for j,v in ipairs(self:SeedStock()) do if j<=self.unlock_count+3 then table.insert(a,v) end end
 return table.concat(a,"|")
end
function Shop:GetRandomProduct()
    local def = self:GetTypeDef()
    if def.random_unlock == nil then return nil end
    if self.random_day ~= self:GetDay() or def.random_by_key[self.random_prefab] == nil then
        self.random_day = self:GetDay()
        self.random_prefab = Catalog.RollRandomProduct(def).key
        self:Sync()
    end
    return def.random_by_key[self.random_prefab]
end

function Shop:GetVisibleRandomOffer()
    local unlock = self:GetTypeDef().random_unlock
    local product = unlock ~= nil and self.unlock_count >= unlock and self:GetRandomProduct() or nil
    return product ~= nil and product.key or ""
end

function Shop:RefreshRandomProduct(actor, approved)
    local def = self:GetTypeDef()
    if not TheWorld.ismastersim or def.random_unlock == nil then return false end
    if not self:IsOpen() then return false, T("商人正在休息"), "rest" end
    if self.unlock_count < def.random_unlock then return false, T("随机商品栏位需要解锁石"), "slot" end
    local economy = TheWorld.components.svd_economy
    if economy and economy.bridge and not approved then
        local old,day=self.random_prefab,self:GetDay()
        local ok=economy.bridge:pay(actor,Catalog.random_refresh_cost,function(paid)
            if not paid or not actor:IsValid() or actor:HasTag("playerghost") or not self.inst:IsValid()
                or not actor:IsNear(self.inst,6) or day~=self:GetDay() or self.random_prefab~=old then return false end
            local done,_,key,value=self:RefreshRandomProduct(actor,true)
            require("svd_notice").Send(actor,key or "no_stock",value)
            return done
        end)
        return ok,nil,"pending"
    end
    local next_product = Catalog.RollRandomProduct(def, self:GetRandomProduct().prefab)
    if next_product == nil then return false end
    if economy == nil or not approved and not economy:SpendCoins(Catalog.random_refresh_cost, actor) then return false, T("金币不足"), "need50" end
    self.random_prefab = next_product.key
    self:Sync()
    self.inst:PushEvent("svd_wanderer_random_stock_changed", { prefab = next_product.prefab })
    return true, T("随机商品：") .. (STRINGS.NAMES[string.upper(next_product.prefab)] or next_product.prefab), "stock", next_product.prefab
end

function Shop:GetUnlockableCount()
    return self:GetTypeDef().max_unlock
end

function Shop:GetNextUnlock()
    if self.unlock_count>=self:GetUnlockableCount() then return nil end
    if self.shop_type==9 and self.unlock_count<4 then
        local key=self:SeedStock()[self.unlock_count+4]
        if key then return self:GetCatalogOffer(key,false) end
        return {seasonal=true}
    end
    return self:GetTypeDef().unlocks[self.unlock_count+1]
end

function Shop:CanUnlockNext()
    return self:GetNextUnlock() ~= nil
end

function Shop:UnlockNext()
    if not TheWorld.ismastersim then return false end
    local entry = self:GetNextUnlock()
    if entry == nil then return false, "complete" end
    self.unlock_count = self.unlock_count + 1
    self:Sync()
    self.inst:PushEvent("svd_wanderer_unlock_changed", { unlock_count = self.unlock_count })
    return true, entry
end

function Shop:GetCatalogOffer(key, random)
    local def = self:GetTypeDef()
    if random then return def.random_by_key[key], def.random_unlock end
    for _, entry in ipairs(def.catalog) do
        if entry.key == key then return entry, self.shop_type==9 and self:SeedSlot(key) or entry.unlock end
    end
end

function Shop:GetPurchaseStatus(key, random, doer, approved)
    if not self:IsOpen() then return false, "closed" end
    local product, unlock = self:GetCatalogOffer(key, random)
    if product == nil then return false, "unavailable" end
    if unlock ~= nil and self.unlock_count < unlock then return false, "locked" end
    if random and self:GetRandomProduct().key ~= key then return false, "rotated" end
    self:ResetDailyPurchases()
    local stock_key = require("svd_offer_text").Key(product, random)
    if (self.purchased_today[stock_key] or 0) + product.pack > self:GetDailyLimit(product) then return false, "limit" end
    local economy = TheWorld.components.svd_economy
    if economy == nil or not approved and economy:GetCoins(doer) < product.price then return false, "coins" end
    return true, product, stock_key
end

function Shop:Purchase(doer, key, random, requested, approved)
    if not TheWorld.ismastersim or doer == nil or not doer:IsValid() then return false, "invalid" end
    local ok, item_or_reason, stock_key = self:GetPurchaseStatus(key, random, doer, approved)
    if not ok then
        require("svd_notice").Send(doer, item_or_reason)
        return false, item_or_reason
    end
    local entry, economy = item_or_reason, TheWorld.components.svd_economy
    local purchased = self.purchased_today[stock_key] or 0
    -- Stock and saves always count individual items, including old single-seed purchases.
    local remaining = math.floor((self:GetDailyLimit(entry) - purchased) / entry.pack)
    local packs = math.min(requested == 10 and 10 or 1, remaining, math.floor((approved or economy:GetCoins(doer)) / entry.price))
    local price=entry.price*packs
    if approved and price~=approved then return false,"changed" end
    if economy.bridge and not approved then
        local day=self:GetDay()
        return economy.bridge:pay(doer,price,function(paid)
            if not paid or not doer:IsValid() or doer:HasTag("playerghost") or not self.inst:IsValid()
                or self:GetDay()~=day or not doer:IsNear(self.inst._svd_wanderer_npc or self.inst,6) then return false end
            return self:Purchase(doer,key,random,requested,price)
        end)
    end
    local count = packs * entry.pack
    local items = {}
    for _ = 1, count do
        local item = SpawnPrefab(entry.prefab)
        if item == nil then
            for _, spawned in ipairs(items) do spawned:Remove() end
            return false, "item"
        end
        items[#items + 1] = item
    end
    if not approved and not economy:SpendCoins(price, doer) then
        for _, item in ipairs(items) do item:Remove() end
        return false, "coins"
    end
    self.purchased_today[stock_key] = purchased + count
    self.inst:PushEvent("svd_wanderer_count_changed")
    local inventory = doer.components.inventory
    local x, y, z = doer.Transform:GetWorldPosition()
    for _, item in ipairs(items) do
        local given = inventory ~= nil and inventory:GiveItem(item)
        if not given and item:IsValid() then item.Transform:SetPosition(x, y, z) end
    end
    if entry.prefab == "axe" then economy:RecordQuestEvent(doer, "buy_axe", self.inst) end
    if entry.prefab == "torch" then economy:RecordQuestEvent(doer, "buy_torch", self.inst) end
    economy:RecordQuestEvent(doer, "buy_merchant", self.inst)
    economy:RecordQuestEvent(doer, "merchant_trade", self.inst)
    economy.inst:PushEvent("svd_economy_dirty")
    return true, entry, count
end

function Shop:AcceptUnlockStone(giver)
    local ok, entry = self:UnlockNext()
    local economy = TheWorld.components.svd_economy
    if ok and economy ~= nil then economy:RecordQuestEvent(giver, "unlock_stall", self.inst) end
    if ok and giver ~= nil and giver.components.talker ~= nil then
        local item = self.shop_type==9 and self.unlock_count<=4 and "seasonal" or entry.random and "random" or entry.prefab
        require("svd_notice").Send(giver, "unlocked", item)
    end
    return ok, entry
end

function Shop:GetDescription()
    local def = self:GetTypeDef()
    local next_entry = self:GetNextUnlock()
    local next_name = T("全部商品已解锁")
    if self.shop_type==9 and self.unlock_count<4 then
        next_name=T("当季种子栏位","Seasonal seed slot")
    elseif next_entry then
        next_name=next_entry.random and T("随机商品栏位") or (STRINGS.NAMES[string.upper(next_entry.prefab)] or next_entry.prefab)
    end
    local description = string.format(T("%s。左键点击商人打开商品栏。给予解锁石按序解锁（%d/%d，下一项：%s）。"),
        def.name, self.unlock_count, self:GetUnlockableCount(), next_name)
    if def.random_unlock ~= nil and self.unlock_count >= def.random_unlock then
        local random = self:GetRandomProduct()
        description = description .. string.format(T("随机商品：%s。右键摊位花费 %d 金币刷新。"),
            STRINGS.NAMES[string.upper(random.prefab)] or random.prefab, Catalog.random_refresh_cost)
    end
    return description
end

function Shop:OnSave()
    self:ResetDailyPurchases()
    return { version = 4, seed_stamp=self.seed_stamp,seed_stock=self.seed_stock, shop_type = self.shop_type, unlock_count = self.unlock_count, random_day = self.random_day, random_prefab = self.random_prefab,
        purchase_day = self.purchase_day, purchased_today = self.purchased_today }
end

-- Kimi used source rarity and price in the saved key before the plan pool changed.
-- Map only the three removed keys. Fixed slots and other stalls keep their own counts.
local legacy_kimi = {
    svd_farm_advanced_sketch_3_540_1 = "svd_farm_advanced_sketch",
    svd_meatrack_sketch_3_540_1 = "svd_meatrack_sketch",
    svd_meatrack_sketch_4_540_1 = "svd_meatrack_sketch",
}

local function restore_kimi_plans(self)
    local counts = self.purchased_today
    for old, prefab in pairs(legacy_kimi) do
        local n = counts["random:" .. old]
        if type(n) == "number" then
            local key = "random:" .. prefab
            counts[key] = math.max(counts[key] or 0, n)
            counts["random:" .. old] = nil
        end
    end
    local current = legacy_kimi[self.random_prefab]
    if current then
        for _, offer in ipairs(self:GetTypeDef().random_goods) do
            if offer.prefab == current then
                self.random_prefab = offer.key
                return
            end
        end
    end
end

function Shop:OnLoad(data)
    if data == nil then return end
    if data.seed_stock then
        local valid=true
        for _,key in ipairs(data.seed_stock) do
            if not data_by_seed[key] then valid=false break end
        end
        if valid then self.seed_stamp,self.seed_stock=data.seed_stamp,data.seed_stock end
    end
    if data.version == 2 or data.version == 3 or data.version == 4 then
        if not self.inst:HasTag("svd_beginner_npc") and type(data.shop_type) == "number"
            and data.shop_type ~= Catalog.beginner_id and Catalog.types[data.shop_type] ~= nil then
            self.shop_type = data.shop_type
        end
        if type(data.unlock_count) == "number" then
            local unlocked = data.version < 4 and data.unlock_count == 4 and self:GetTypeDef().random_unlock or data.unlock_count
            self.unlock_count = math.max(0, math.min(self:GetUnlockableCount(), math.floor(unlocked)))
        end
        self.random_day = type(data.random_day) == "number" and data.random_day or -1
        self.random_prefab = type(data.random_prefab) == "string" and data.random_prefab or ""
        if data.version >= 3 then
            self.purchase_day = type(data.purchase_day) == "number" and data.purchase_day or -1
            self.purchased_today = type(data.purchased_today) == "table" and data.purchased_today or {}
        end
    end
    if self.shop_type == 8 then restore_kimi_plans(self) end
    if self:GetTypeDef().random_unlock and not self:GetTypeDef().random_by_key[self.random_prefab] then self:GetRandomProduct() end
    self:Sync()
end

return Shop
