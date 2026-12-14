local T = require("svd_locale").Text
local Grid = { RANGE = 18, STEAM_OUTPUT = 10 }
Grid.LAMP_MODE = { AUTO = 0, ON = 1, OFF = 2 }
Grid.LAMP_MODE_NAMES = { [0] = T("自动开启"), [1] = T("长期开启"), [2] = T("长期关闭") }
local RANGE_SQ = Grid.RANGE ^ 2
local LOAD_KINDS = { "lamp", "cookpot", "assembler", "turkey", "logging_altar", "gold_extractor", "ice_maker", "lamp_large", "electric_suppressor", "refrigerator" }
local LOAD_NAMES = { T("电灯"), T("烹饪锅"), T("制造机"), T("搬运火鸡"), T("伐木祭坛"), T("金块提取箱"), T("制冰机"), T("大电灯"), T("电力雪球发射机"), T("电力冰箱") }
local LOAD_COSTS = { 1, 2, 2, 1, 2, 1, 2, 2, 2, 2 }

function Grid.InstallActivity(inst, height, blue)
    local active = net_bool(inst.GUID, "svdpower.active", "svdpoweractivedirty")
    local indicator
    local function refresh()
        if TheNet:IsDedicated() then return end
        if not active:value() then
            if indicator ~= nil then indicator:Remove(); indicator = nil end
            return
        end
        if indicator ~= nil then return end
        indicator = CreateEntity()
        indicator.entity:AddTransform()
        indicator.entity:AddAnimState()
        indicator.entity:SetParent(inst.entity)
        indicator:AddTag("CLASSIFIED")
        indicator:AddTag("NOCLICK")
        indicator.persists = false
        indicator.AnimState:SetBank("svdpower_bolt")
        indicator.AnimState:SetBuild("svdpower_bolt")
        indicator.AnimState:PlayAnimation("idle", true)
        indicator.AnimState:SetFinalOffset(2)
        local function pulse(fx)
            local phase = math.sin(GetTime() * 6)
            fx.Transform:SetPosition(0, height + phase * .09, 0)
            fx.Transform:SetScale(.25, .25, .25)
            fx.AnimState:SetMultColour(blue and .5 or 1, blue and .85 or .92, blue and 1 or .55, .72 + phase * .25)
        end
        pulse(indicator)
        indicator:DoPeriodicTask(.05, pulse)
    end
    inst:ListenForEvent("svdpoweractivedirty", refresh)
    inst:ListenForEvent("onremove", function() if indicator ~= nil then indicator:Remove() end end)
    inst.SvdSetActivity = function(_, running)
        running = running == true
        if active:value() == running then return end
        active:set(running)
        refresh()
    end
end

local function new_range_marker()
    local marker = CreateEntity()
    marker.entity:AddTransform()
    marker.entity:AddAnimState()
    marker.persists = false
    marker:AddTag("CLASSIFIED")
    marker:AddTag("NOCLICK")
    marker.AnimState:SetBank("firefighter_placement")
    marker.AnimState:SetBuild("firefighter_placement")
    marker.AnimState:PlayAnimation("idle")
    marker.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    marker.AnimState:SetLayer(LAYER_BACKGROUND)
    marker.AnimState:SetAddColour(0, .2, .05, 0)
    return marker
end

function Grid.RangeMarker(radius)
    local marker = new_range_marker()
    local scale = 1.55 * radius / TUNING.FIRE_DETECTOR_RANGE
    marker.Transform:SetScale(scale, scale, scale)
    return marker
end

function Grid.PowerRangeMarker()
    local marker = new_range_marker()
    -- The vanilla support pillar calibrates this animation in ground units.
    -- Inset the visual edge so the full stroke stays inside the real range.
    local art_radius = 1888 / 150 / 2
    local scale = (Grid.RANGE - .5) / art_radius
    marker.AnimState:SetScale(scale, scale)
    marker.AnimState:SetLightOverride(1)
    marker.AnimState:SetSortOrder(1)
    marker.AnimState:SetAddColour(0, .32, .65, 0)
    marker.AnimState:SetMultColour(.22, .72, 1, 1)
    return marker
end

function Grid.PreviewPoles(placer)
    local markers = {}
    local update = placer:DoPeriodicTask(.2, function()
        if ThePlayer == nil then return end
        local x, y, z = ThePlayer.Transform:GetWorldPosition()
        local px, _, pz = placer.Transform:GetWorldPosition()
        local seen = {}
        for _, pole in ipairs(TheSim:FindEntities(x, y, z, Grid.RANGE * 2.5, { "svdpower_pole" }, { "INLIMBO", "placer" })) do
            seen[pole] = true
            if markers[pole] == nil then
                markers[pole] = Grid.PowerRangeMarker()
                markers[pole].Transform:SetPosition(pole.Transform:GetWorldPosition())
            end
            if pole:GetDistanceSqToPoint(px, 0, pz) <= RANGE_SQ then
                markers[pole].AnimState:SetMultColour(.22, .72, 1, 1)
            else
                markers[pole].AnimState:SetMultColour(.26, .51, .69, .52)
            end
        end
        for pole, marker in pairs(markers) do
            if not seen[pole] then marker:Remove(); markers[pole] = nil end
        end
    end, 0)
    placer:ListenForEvent("onremove", function()
        update:Cancel()
        for _, marker in pairs(markers) do marker:Remove() end
    end)
end

local function near(a, b)
    return (a.x - b.x)^2 + (a.z - b.z)^2 <= RANGE_SQ
end

function Grid.Connect(poles, devices)
    local grids, visited, membership = {}, {}, {}
    -- Devices attach to their closest pole. Two regions only merge through a pole-to-pole connection.
    for _, pole in ipairs(poles) do
        if not visited[pole] then
            local district = { poles = { pole }, devices = {} }
            local queue, index = district.poles, 1
            visited[pole], membership[pole] = true, district
            while queue[index] ~= nil do
                for _, next_pole in ipairs(poles) do
                    if not visited[next_pole] and near(queue[index], next_pole) then
                        visited[next_pole], membership[next_pole] = true, district
                        queue[#queue + 1] = next_pole
                    end
                end
                index = index + 1
            end
            grids[#grids + 1] = district
        end
    end
    for _, device in ipairs(devices) do
        local closest, distance
        for _, pole in ipairs(poles) do
            local d = (device.x - pole.x)^2 + (device.z - pole.z)^2
            if d <= RANGE_SQ and (distance == nil or d < distance or d == distance and pole.id < closest.id) then
                closest, distance = pole, d
            end
        end
        if closest ~= nil then
            local district = membership[closest]
            membership[device] = district
            district.devices[#district.devices + 1] = device
        end
    end
    return grids, membership
end

function Grid.Sun()
    if TheWorld:HasTag("cave") then return 0 end
    return TheWorld.state.isday and 4 or TheWorld.state.isdusk and 3 or 0
end

-- Stored quantities use power-seconds. Reserve only the shortfall actually granted.
function Grid.Allocate(devices,elapsed)
    local dt=math.max(0,elapsed or 0)
    local banks,solar,reserve={},0,0
    local report = {
        counts = {}, active = {}, waiting = {}, paused = {}, stopped = 0, full = 0, partial = 0, idle = 0,
        capacity = 0, supply = 0, demand = 0, draw = 0, suppressor_draw = 0,
    }
    local producers, consumers, granted = {}, {}, {}
    for _, device in ipairs(devices) do
        report.counts[device.kind] = (report.counts[device.kind] or 0) + 1
        if device.kind=="solar" or device.kind=="storage" then
            local panel=device.kind=="solar"
            local i=device.inst
            if panel then
                report.capacity=report.capacity+4
                solar=solar+Grid.Sun()
            end
            local available=0
            if dt>0 and (not panel or Grid.Sun()==0) then
                available=math.min(i.svd_rate,i.svd_energy/dt)
                reserve=reserve+available
            end
            banks[#banks+1]={inst=i,panel=panel,available=available,id=device.id}
        elseif device.capacity ~= nil then
            report.capacity = report.capacity + device.capacity
            if device.online then
                producers[#producers + 1] = device
                report.supply = report.supply + device.capacity
            else
                report.stopped = report.stopped + 1
            end
        elseif device.cost ~= nil then
            report.demand = report.demand + device.cost
            if device.paused then
                report.paused[device.kind] = (report.paused[device.kind] or 0) + 1
            elseif device.working then
                consumers[#consumers + 1] = device
            end
        end
    end
    local generation=report.supply+solar
    report.supply=generation+math.floor(reserve+1e-8)
    table.sort(consumers, function(a,b) return a.id < b.id end)
    for _, device in ipairs(consumers) do
        if report.draw + device.cost <= report.supply then
            granted[device] = true
            report.draw = report.draw + device.cost
            if device.kind == "electric_suppressor" then
                report.suppressor_draw = report.suppressor_draw + device.cost
            end
            report.active[device.kind] = (report.active[device.kind] or 0) + 1
        else
            report.waiting[device.kind] = (report.waiting[device.kind] or 0) + 1
        end
    end
    table.sort(producers, function(a,b) return a.id < b.id end)
    table.sort(banks,function(a,b)
        if a.panel~=b.panel then return a.panel end
        return a.id<b.id
    end)
    local shortage=math.max(0,report.draw-generation)
    local surplus=math.max(0,generation-report.draw)
    local solar_left=math.min(surplus,solar)
    local stored,limit=0,0
    report.discharge=shortage
    report.solar=solar
    report.supply=generation+shortage
    for _,b in ipairs(banks) do
        local i=b.inst
        local change=0
        if report.draw>generation and shortage>0 then
            change=-math.min(shortage,b.available)
            shortage=math.max(0,shortage+change)
        elseif dt>0 and surplus>0 then
            change=math.min(b.panel and solar_left or surplus,(i.svd_limit-i.svd_energy)/dt)
            if b.panel then solar_left=solar_left-change end
            surplus=surplus-change
        end
        if change~=0 then i:SvdEnergy(i.svd_energy+change*dt) end
        stored=stored+i.svd_energy
        limit=limit+i.svd_limit
    end
    if #banks>0 then
        report.stored=math.floor(100*stored/TUNING.TOTAL_DAY_TIME+.00001)
        report.limit=math.floor(limit/TUNING.TOTAL_DAY_TIME+.00001)
    end
    local remaining = math.max(0,report.draw-solar-report.discharge)
    for _, device in ipairs(producers) do
        if remaining >= device.capacity then
            report.full = report.full + 1
            remaining = remaining - device.capacity
        elseif remaining > 0 then
            report.partial = report.partial + 1
            remaining = 0
        else
            report.idle = report.idle + 1
        end
    end
    return report, granted
end

function Grid.PackReport(report)
    if report == nil then return "-" end
    local count = report.counts
    local fields = {
        count.pole or 0, count.steam or 0, count.lamp or 0, count.cookpot or 0, count.assembler or 0,
        count.turkey or 0, count.logging_altar or 0, count.gold_extractor or 0, count.ice_maker or 0,
        report.stopped, report.full, report.partial, report.idle,
        report.capacity, report.supply, report.demand, report.draw,
    }
    for _, kind in ipairs(LOAD_KINDS) do
        fields[#fields + 1] = report.active[kind] or 0
        fields[#fields + 1] = report.waiting[kind] or 0
    end
    fields[#fields + 1] = count.lamp_large or 0
    fields[#fields + 1] = count.electric_suppressor or 0
    fields[#fields + 1] = count.refrigerator or 0
    for _, kind in ipairs(LOAD_KINDS) do
        fields[#fields + 1] = report.paused[kind] or 0
    end
    fields[#fields + 1] = report.suppressor_draw
    if report.limit then
        for _,v in ipairs({count.solar or 0,count.storage or 0,report.solar,report.stored,report.limit,report.discharge}) do fields[#fields+1]=v end
    end
    return table.concat(fields, ",")
end

function Grid.FormatReport(value, detailed)
    local fields = {}
    for number in value:gmatch("%d+") do fields[#fields + 1] = tonumber(number) end
    local large_lamp_field = 18 + 2 * #LOAD_KINDS
    local paused_start = large_lamp_field + 2
    local suppressor_draw_field = paused_start + #LOAD_KINDS + 1
    local extra=""
    if #fields==suppressor_draw_field+6 then
        local j=suppressor_draw_field
        extra=string.format(T("太阳能板 %d（供%d） 储能站 %d  储量 %.2f/%d  放电 %d","Panels %d (+%d)  Banks %d  Stored %.2f/%d  Out %d"),
            fields[j+1],fields[j+3],fields[j+2],fields[j+4]/100,fields[j+5],fields[j+6])
        fields[15]=fields[15]-fields[j+6]
    elseif #fields ~= suppressor_draw_field and #fields ~= suppressor_draw_field - 1 then
        return T("电网离线。请在电杆范围内接入电网。")
    end
    if detailed then
        local running, idle, paused, unpowered = {}, {}, {}, {}
        local function add(group, count, name, cost)
            if count <= 0 then return end
            local entry = string.format("%s ×%d", name, count)
            if cost ~= nil then entry = entry .. string.format(T("（%d 电力/天）"), cost) end
            group[#group + 1] = entry
        end
        for index, kind in ipairs(LOAD_KINDS) do
            local active, waiting = fields[16 + 2 * index], fields[17 + 2 * index]
            local stopped = fields[paused_start + index]
            local total = index >= 8 and fields[large_lamp_field + index - 8] or fields[index + 2]
            local name = LOAD_NAMES[index]
            local draw = LOAD_COSTS[index] * active
            if kind == "electric_suppressor" then draw = fields[suppressor_draw_field] or draw end
            add(running, active, name, draw)
            add(idle, total - active - waiting - stopped, name)
            add(paused, stopped, name)
            add(unpowered, waiting, name)
        end
        local function list(group) return #group > 0 and table.concat(group, "、") or T("无") end
        local summary=string.format(
            T("空闲中：%s\n运行中：%s\n暂停中：%s\n缺电中：%s\n\n电线杆 %d    蒸汽机 %d    缺燃料 %d    满载 %d    半载 %d    空载 %d\n发电 实际 %d / 理论 %d    耗电 实际 %d / 理论 %d"),
            list(idle), list(running), list(paused), list(unpowered), fields[1], fields[2],
            fields[10], fields[11], fields[12], fields[13], fields[15], fields[14], fields[17], fields[16])
        if extra~="" then return (summary:gsub("\n\n","\n"..extra.."\n",1)) end
        return summary
    end
    fields[3] = fields[3] + fields[large_lamp_field]
    return string.format(
        T("电线杆 %d    蒸汽机 %d    电灯 %d\n自动烹饪锅 %d    制造机 %d    搬运火鸡 %d\n伐木祭坛 %d    金块提取箱 %d    制冰机 %d\n蒸汽机    缺燃料 %d    满载 %d    半载 %d    空载 %d\n理论发电 %d    实际发电 %d\n理论耗电 %d    实际耗电 %d"),
        unpack(fields, 1, 17))..(extra~="" and "\n"..extra or "")
end

return Grid
