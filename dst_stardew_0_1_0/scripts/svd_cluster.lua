-- Only the master commits money and quest progress. A secondary stores local bins,
-- a durable ordered outbox and a read cache. No player RPC accepts ledger commands.
local json = require("json")
local Notice = require("svd_notice")
local C = {}
local send, master
local MAX = 2147483647
local function uid(a)
    return type(a)=="table" and a.userid or type(a)=="string" and a or nil
end

local function online(id)
    if id then
        for _,p in ipairs(AllPlayers) do
            if p.userid==id and p:IsValid() then return p end
        end
    end
end

local function merge_state(dst,src)
    -- Preserve the furthest quest, without adding overlapping progress twice.
    local old,other=dst.quests,src.quests
    if old and other then
        for j=1,4 do
            local a,b=old[j],other[j]
            if b then
                if not a or (j==1 and src.quest_index>dst.quest_index)
                    or (j==4 and (b.step or 0)>(a.step or 0)) then
                    old[j]=b
                elseif a.id==b.id and a.season==b.season and a.refresh_day==b.refresh_day then
                    if b.claimed then old[j]=b
                    elseif not a.claimed then
                        for k,r in ipairs(a.requirements or {}) do
                            local n=b.requirements and b.requirements[k]
                            if n and n.prefab==r.prefab and n.event==r.event then
                                r.progress=math.min(r.required,math.max(r.progress,n.progress))
                            end
                        end
                    end
                end
            end
        end
    end
    dst.quest_index=math.max(dst.quest_index,src.quest_index or 1)
    for _,k in ipairs({"free_daily_day","disrupted_day"}) do
        if src[k] then dst[k]=math.max(dst[k] or -1,src[k]) end
    end
    for _,k in ipairs({"guide_hint","keg_voucher_given"}) do
        dst[k]=dst[k] or src[k]
    end
    for k,v in pairs(src.built or {}) do
        dst.built=dst.built or {}
        if k=="build:svd_shipping_bin" then
            dst.built[k]=dst.built[k] or {}
            for _,pos in ipairs(v) do table.insert(dst.built[k],pos) end
        else dst.built[k]=v end
    end
    dst.shipping_coins=math.min(MAX,(dst.shipping_coins or 0)+(src.shipping_coins or 0))
    local credit=(dst.credit or 0)+(src.credit or 0)
    local whole=math.floor(credit+1e-9)
    dst.credit=math.max(0,credit-whole)
    return whole
end

local function migrate(e,old,peer)
    -- Pre-cluster worlds had disjoint wallets. Import each secondary once.
    local function mark(s)
        for _,list in ipairs({s.built and s.built["build:svd_shipping_bin"] or {},s.quests[1].links or {}}) do
            for _,pos in ipairs(list) do pos.shard=peer end
        end
    end
    mark(old)
    e.team_coins=math.min(MAX,e.team_coins+old.team_coins+merge_state(e,old))
    for id,state in pairs(old.quest_accounts) do
        mark(state)
        local extra=0
        if not e.quest_accounts[id] then e.quest_accounts[id]=state
        else extra=merge_state(e.quest_accounts[id],state) end
        if extra>0 then e.personal_coins[id]=(e.personal_coins[id] or 0)+extra end
    end
    for id,n in pairs(old.personal_coins) do
        e.personal_coins[id]=math.min(MAX,(e.personal_coins[id] or 0)+n)
    end
    for _,field in ipairs({"merchant_builders","rod_claims","iridium_claims"}) do
        for id,v in pairs(old[field] or {}) do if v then e[field][id]=true end end
    end
    for id,items in pairs(old.pending_quest_items or {}) do
        e.pending_quest_items[id]=e.pending_quest_items[id] or {}
        for _,item in ipairs(items) do table.insert(e.pending_quest_items[id],item) end
    end
    for _,sale in ipairs(old.pending_sales or {}) do
        sale.id=e.next_sale_id
        e.next_sale_id=e.next_sale_id+1
        table.insert(e.pending_sales,sale)
    end
    for _,p in ipairs(AllPlayers) do e:SyncCoins(p) end
    e.inst:PushEvent("svd_economy_dirty")
end

-- Quest logic runs unchanged against a recipient whose inventory is the reply.
-- Spawned reward objects never enter the master's world as loose items.
local function recipient(id,reply)
    local inv={}
    function inv:GiveItem(item)
        table.insert(reply.items,item.prefab)
        item:Remove()
        return true
    end
    return {userid=id,components={inventory=inv},HasTag=function() return false end,
        GetPosition=function() return Vector3(0,0,0) end}
end

local function apply(e,peer,cmd,record)
    local r={items={},ok=true}
    local id,n,op=cmd.id,cmd.n,cmd.op
    local actor=id and recipient(id,r) or nil
    local target=cmd.x and {svd_shard=peer,IsValid=function()return true end,
        Transform={GetWorldPosition=function()return cmd.x,0,cmd.z end}} or nil
    if op=="join" then
        if cmd.old and not record.imported then migrate(e,cmd.old,peer) end
        record.imported=true
    elseif op=="add" or op=="refund" then
        r.ok=e:AddCoins(n,id)
    elseif op=="pay" then
        r.ok=e:SpendCoins(n,id)
        if not r.ok then r.notice="coins" end
    elseif op=="revenue" then
        e:RecordShippingRevenue(actor,n,target)
    elseif op=="sale" then
        local s=e:GetQuestState(id)
        local value=n+(s.credit or 0)
        local whole=math.floor(value+1e-9)
        s.credit=math.max(0,value-whole)
        e:AddCoins(whole,id)
        s.sale_income=(s.sale_income or 0)+whole
        e:RecordShippingRevenue(actor,whole,target)
    elseif op=="event" then
        e:RecordQuestEvent(actor,cmd.event,target)
    elseif op=="disrupt" then
        e:RecordDisruptiveAction(id)
    elseif op=="merchant" then
        e.merchant_builders[id]=true
    elseif op=="daily" then
        local ok,free=e:RerollQuest("daily",id)
        r.ok=ok
        r.notice=ok and (free and "free" or "paid") or "need50"
    elseif op=="claim" then
        e:ClaimFarmMilestones(actor)
    elseif op=="iridium" then
        actor.components.svd_farming={Snapshot=function()return {level=cmd.level} end}
        r.ok=e:ClaimIridium(actor)
    elseif op=="give" then
        local slot,quest=e:GetQuestForItem(cmd.base,actor)
        local used=0
        if slot==cmd.slot and quest and quest.id==cmd.quest and quest.refresh_day==cmd.day then
            local ok,_,complete,count=e:ContributeQuest(cmd.base,n,nil,actor)
            if ok then used=count end
            if complete then r.notice="reward" end
        end
        if used<n then r.returned=n-used end
    elseif op=="mail" then
        e:DeliverQuestItems(actor)
    elseif op=="return_items" then
        local mail=e.pending_quest_items[id] or {}
        e.pending_quest_items[id]=mail
        for _,v in ipairs(cmd.items) do table.insert(mail,v) end
        local p=online(id)
        if p then e:DeliverQuestItems(p) end
    end
    return r
end

local fields={"team_coins","market_day","market_multiplier","quest_index","quests","built",
    "shipping_coins","free_daily_day","credit","guide_hint","keg_voucher_given","disrupted_day"}
-- Presence excludes dormant bin owners. It is never persisted as an online list.
local function visit_remote(e,fn)
    local seen={}
    for _,p in ipairs(AllPlayers) do if p.userid then seen[p.userid]=true end end
    for peer,info in pairs(e.cluster_present) do
        if GetTime()-info.time<6 and Shard_IsWorldAvailable(peer) then
            for id in pairs(info.players) do
                if not seen[id] then
                    seen[id]=true
                    fn(peer,id)
                end
            end
        end
    end
end

local function snapshot(e,ids)
    local s={personal=e.personal_coins_enabled,total=e:RodSales(),users={}}
    for _,k in ipairs(fields) do s[k]=e[k] end
    for id in pairs(ids) do
        s.users[id]={balance=e.personal_coins[id] or 0,quests=e.personal_coins_enabled and e:GetQuestState(id) or nil,
            rod=e.rod_claims[id],iridium=e.iridium_claims[id],merchant=e.merchant_builders[id]}
    end
    return s
end

local function update(e,s)
    e.personal_coins_enabled=s.personal
    e.cluster_total=s.total
    for _,k in ipairs(fields) do e[k]=s[k] end
    for id,user in pairs(s.users) do
        e.personal_coins[id]=user.balance
        e.quest_accounts[id]=user.quests
        e.rod_claims[id]=user.rod
        e.iridium_claims[id]=user.iridium
        e.merchant_builders[id]=user.merchant
    end
    for _,p in ipairs(AllPlayers) do e:SyncCoins(p) end
    e.inst:PushEvent("svd_economy_dirty")
end

local function ack(e,msg)
    local b=e.bridge
    if msg.serial~=b.serial or not b.sent then return end
    b.sent=nil
    b.ready=true
    b.last=GetTime()
    if msg.state then update(e,msg.state) end
    if b.dawn then
        b.dawn=nil
        e:SettleSales()
    end
    local cmd=b.queue[1]
    if cmd and msg.seq==cmd.seq then
        local r=msg.reply
        local cb=b.callbacks[cmd.seq]
        b.callbacks[cmd.seq]=nil
        table.remove(b.queue,1)
        local p=online(cmd.id) or b.players[cmd.id]
        if p and not p:IsValid() then p=nil end
        if cmd.op=="pay" then
            local ok,delivered=false,false
            if cb then ok,delivered=pcall(cb,r.ok) end
            if r.ok and not (ok and delivered) then
                b:push("refund",cmd.id,cmd.n)
            end
        end
        if r.returned then
            for i=1,r.returned do table.insert(r.items,cmd.item) end
        end
        if p and p.components.inventory then
            if r.notice then Notice.Send(p,r.notice) end
            for _,name in ipairs(r.items) do
                local v=SpawnPrefab(name)
                if v then
                    if cmd.fresh and name==cmd.item and v.components.perishable then
                        v.components.perishable:SetPercent(cmd.fresh)
                    end
                    p.components.inventory:GiveItem(v,nil,p:GetPosition())
                    if not r.notice and cmd.op~="give" then Notice.Send(p,"plan",name) end
                end
            end
        elseif #r.items>0 and cmd.id then
            b:push("return_items",cmd.id,nil,{items=r.items})
        end
    end
    b:pump()
end

local function receive(e,peer,msg)
    if e.bridge then
        if peer~=tostring(master) then return end
        if msg.kind=="result" then ack(e,msg)
        elseif msg.kind=="income" then
            local p=online(msg.id)
            if p then Notice.Send(p,"income",json.encode(msg.values)) end
        end
        return
    end
    if msg.kind~="request" then return end
    e.cluster_present[peer]={players=msg.present or {},time=GetTime()}
    local book=e.cluster_book
    local record=book[peer] or {seq=0}
    book[peer]=record
    local cmd=msg.cmd
    local response={kind="result",serial=msg.serial}
    if cmd then
        if cmd.seq==record.seq+1 then
            record.reply=apply(e,peer,cmd,record)
            record.seq=cmd.seq
        end
        if cmd.seq~=record.seq then
            print("[SVD] shard ledger sequence mismatch",peer,cmd.seq,record.seq)
            return
        end
        response.seq=record.seq
        response.reply=record.reply
    end
    local s=snapshot(e,msg.ids)
    local encoded=json.encode(s)
    if cmd or msg.full or e.cluster_cache[peer]~=encoded then
        response.state=s
        e.cluster_cache[peer]=encoded
    end
    send(peer,response)
end

function C.Install(api)
    local g=api.GLOBAL
    master=g.SHARDID.MASTER
    local counter=0
    local receiving={}
    send=function(peer,message)
        local body=json.encode(message)
        counter=counter+1
        local size=900
        local parts=math.ceil(#body/size)
        for i=1,parts do
            api.SendModRPCToShard(g.SHARD_MOD_RPC.svdledger.frame,peer,counter,i,parts,
                string.sub(body,(i-1)*size+1,i*size))
        end
    end
    api.AddShardModRPCHandler("svdledger","frame",function(sender,key,i,n,part)
        local world=g.TheWorld
        local e=world and world.components.svd_economy
        if not e or not e.cluster_active then return end
        local peer=tostring(sender)
        local bykey=receiving[peer] or {}
        receiving[peer]=bykey
        for k,v in pairs(bykey) do if GetTime()-v.time>15 then bykey[k]=nil end end
        local f=bykey[key]
        if not f then f={parts={},count=0,time=GetTime()} bykey[key]=f end
        if not f.parts[i] then f.parts[i]=part f.count=f.count+1 end
        if f.count==n then
            bykey[key]=nil
            receive(e,peer,json.decode(table.concat(f.parts)))
        end
    end)
end


local function position(target)
    if target and target:IsValid() and target.Transform then
        local x,_,z=target.Transform:GetWorldPosition()
        return {x=x,z=z}
    end
    return {}
end

local function secondary(e)
    local b={queue={},serial=0,seq=0,callbacks={},players=setmetatable({},{__mode="v"}),wanted={}}
    e.bridge=b
    function b:watch(actor)
        local id=uid(actor)
        if id then
            self.wanted[id]=GetTime()+12
            if type(actor)=="table" and actor.components and actor.components.inventory then self.players[id]=actor end
        end
        return id
    end
    function b:push(op,a,n,args,callback)
        local cmd=args or {}
        cmd.op,cmd.id,cmd.n=op,self:watch(a),n
        self.seq=self.seq+1
        cmd.seq=self.seq
        table.insert(self.queue,cmd)
        if callback then self.callbacks[cmd.seq]=callback end
        return true
    end
    function b:pump()
        if not e.cluster_active or not Shard_IsWorldAvailable(master) then
            self.ready=false
            return
        end
        local now=GetTime()
        if self.sent and now-self.sent<3 then return end
        if not self.queue[1] and self.last and now-self.last<1 then return end
        local ids,present={},{}
        for _,p in ipairs(AllPlayers) do
            if p.userid then ids[p.userid]=true present[p.userid]=true end
        end
        for bin in pairs(e.shipping_bins) do
            if bin:IsValid() and bin._svd_owner_id and bin.components.container and not bin.components.container:IsEmpty() then
                ids[bin._svd_owner_id]=true
            end
        end
        for id,expiry in pairs(self.wanted) do
            if expiry<now then self.wanted[id]=nil else ids[id]=true end
        end
        local cmd=self.queue[1]
        if cmd and cmd.id then ids[cmd.id]=true end
        self.serial=self.serial+1
        local retry=self.sent~=nil
        self.sent=now
        send(master,{kind="request",cmd=cmd,ids=ids,present=present,serial=self.serial,full=retry or not self.ready})
    end
    function b:available()
        return self.ready and self.last and GetTime()-self.last<6
    end
    function b:pay(actor,cost,callback)
        if not self:available() then
            if type(actor)=="table" then Notice.Send(actor,"offline") end
            return false
        end
        return self:push("pay",actor,cost,nil,callback)
    end
    -- The cache has no authority to approve spending, even for a single frame.
    function e:SpendCoins() return false end
    function e:SetCoins() return false end
    function e:AddCoins(n,a)
        if self.personal_coins_enabled and not uid(a) then return false end
        if type(n)~="number" or n~=math.floor(n) or n<0 or n>MAX then return false end
        return b:push("add",a,n)
    end
    function e:RecordShippingRevenue(a,n,t) return b:push("revenue",a,n,position(t)) end
    function e:RodSales() return self.cluster_total or 0 end
    function e:RecordQuestEvent(a,event,t)
        if self.personal_coins_enabled and not uid(a) then return false end
        local args=position(t)
        args.event=event
        return b:push("event",a,nil,args)
    end
    function e:RecordDisruptiveAction(a) return b:push("disrupt",a) end
    function e:RerollQuest(kind,a)
        if kind~="daily" or not b:available() then return false,"offline" end
        return b:push("daily",a)
    end
    function e:DeliverQuestItems(p)
        if uid(p) then b:push("mail",p) end
    end
    function e:ClaimFarmMilestones(p)
        local id=b:watch(p)
        if not id or not b:available() then return end
        local state=self:GetQuestState(p)
        local side=state and state.quests[4]
        if (self:RodSales()>=3000 and not self.rod_claims[id])
            or (side and side.step==5 and not side.claimed and not state.keg_voucher_given) then
            return b:push("claim",p)
        end
    end
    function e:ClaimIridium(p)
        if not p or not p.components.svd_farming or not p.components.inventory or p:HasTag("playerghost")
            or not b:available() or not uid(p) or self.iridium_claims[uid(p)] then return false end
        local level=p.components.svd_farming:Snapshot().level
        return level>=9 and b:push("iridium",p,nil,{level=level})
    end
    local first=e.ClaimFirstMerchant
    function e:ClaimFirstMerchant(p)
        if not b:available() then return false end
        local ok=first(self,p)
        if ok and uid(p) then b:push("merchant",p) end
        return ok
    end
    function e:ContributeQuest(base,n,board,p,item)
        local slot,quest=self:GetQuestForItem(base,p)
        if not slot then return false end
        local perishable=item and item.components.perishable
        return b:push("give",p,n,{item=item and item.prefab or base,base=base,
            fresh=perishable and perishable:GetPercent(),slot=slot,quest=quest.id,day=quest.refresh_day})
    end
    local get=e.GetQuestState
    function e:GetQuestState(a)
        local id=b:watch(a)
        if self.personal_coins_enabled and (not id or not self.quest_accounts[id]) then return nil end
        return get(self,a)
    end
    local coins=e.GetCoins
    function e:GetCoins(a)
        b:watch(a)
        return coins(self,a)
    end
    local load,save=e.OnLoad,e.OnSave
    function e:OnLoad(data)
        if data and data.secondary then
            b.dawn=data.dawn
            b.seq=data.seq or 0
            b.queue=data.queue or {}
            b.joined=true
        elseif data and data.version==8 then
            load(self,data)
            b.legacy=save(self)
            self.pending_sales={}
        end
    end
    function e:OnSave()
        if not b.joined and b.legacy then return b.legacy end
        return {version=8,secondary=true,seq=b.seq,queue=b.queue,dawn=b.dawn}
    end
    e.inst:DoPeriodicTask(.15,function() b:pump() end)
end

function C.Bind(e)
    if TheShard:IsSecondary() then
        secondary(e)
    else
        e.cluster_book={}
        e.cluster_cache={}
        e.cluster_present={}
        local peaceful,report=e.FinishPeacefulDay,e.ReportIncome
        function e:FinishPeacefulDay()
            peaceful(self)
            local done=#AllPlayers>0
            visit_remote(self,function(peer,id)
                if not self.personal_coins_enabled and done then return end
                local state=self:GetQuestState(id)
                if state and state.disrupted_day~=self.market_day then
                    self:RecordQuestEvent(id,"peaceful_dawn")
                    done=true
                end
            end)
        end
        function e:ReportIncome()
            visit_remote(self,function(peer,id)
                local s=self:GetQuestState(id)
                if s and (s.sale_income or s.quest_income) then
                    send(peer,{kind="income",id=id,values={s.sale_income or 0,s.quest_income or 0,s.credit or 0}})
                    if s~=self then s.sale_income,s.quest_income=nil,nil end
                end
            end)
            report(self)
        end
        local save,load=e.OnSave,e.OnLoad
        function e:OnSave()
            local data=save(self)
            if next(self.cluster_book) then data.cluster_book=self.cluster_book end
            return data
        end
        function e:OnLoad(data)
            load(self,data)
            self.cluster_book=data and data.cluster_book or {}
        end
    end
    e.inst:DoTaskInTime(0,function()
        e.cluster_active=true
        local b=e.bridge
        if b and not b.joined then
            b:push("join",nil,nil,{old=b.legacy})
            b.legacy=nil
            b.joined=true
        end
    end)
end

return C
