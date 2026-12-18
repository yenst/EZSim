local name, ns = ...
local running, done, total, last, hasResult
local cache, count, serial = {},0,0

local function remember(result)
    -- Store both slots together. Sorted rows put the best swap first.
    local grouped={}
    for _,row in ipairs(result.rows) do
        local key=row.gear.key
        local entry=grouped[key]
        if not entry then
            serial=serial+1
            entry={rows={},stamp=serial,dps=result.dps,ci=result.ci,quick=result.mode=="quick"}
            grouped[key]=entry
            if not cache[key] then count=count+1 end
            cache[key]=entry
        end
        entry.rows[#entry.rows+1]=row
    end
    while count>128 do
        local oldest
        for key,v in pairs(cache) do
            if not oldest or v.stamp<cache[oldest].stamp then oldest=key end
        end
        cache[oldest]=nil
        count=count-1
    end
end

local function lookup(link)
    if count==0 then return end
    local g=ns.Parse(link)
    local entry=g and cache[g.key]
    if entry then
        serial=serial+1
        entry.stamp=serial
        return entry
    end
end

function ns.Cached(link)
    local entry=lookup(link)
    return entry and entry.rows[1]
end

local function finish(result,err)
    running=false
    if result then
        hasResult=true
        remember(result)
        if result.mode=="bags" then
            local upgrades={}
            for _,row in ipairs(result.rows) do
                if row.delta>0 then upgrades[#upgrades+1]=row end
            end
            result.rows=upgrades
        end
    end
    ns.Finish(result,err)
end

function ns.Cancel()
    if running then
        ns.Stop()
        finish(nil,"Cancelled")
    end
end

local function invalidate()
    ns.Cancel()
    cache,count,hasResult={},0,false
    ns.ResetView()
end

function ns.Configure(preset,undead,consumables)
    if preset~=ns.db.preset or undead~=ns.db.undead or consumables~=ns.db.consumables then
        invalidate()
        ns.db.preset,ns.db.undead=preset,undead
        ns.db.consumables=consumables
    end
end

local function progress(i,n)
    done,total=i,n
    local now=GetTime()
    if now-last>=.1 then
        ns.Progress(i,n,false)
        last=now
    end
end

function ns.Start(mode,link,equipped)
    if running then return false end
    ns.quick=mode=="quick"
    if mode=="quick" or mode=="compare" then
        local hit=lookup(link)
        if hit and (mode=="quick" or not hit.quick) then
            ns.Finish({mode=mode,dps=hit.dps,ci=hit.ci,rows=hit.rows,breakdown={}})
            return true
        end
        if not link then ns.Finish(nil,"Select an item first.") return false end
    end
    running,done,total,last=true,0,1,GetTime()
    ns.Progress(done,total,false)
    ns.Schedule(function()
        local gains=mode=="buffs" or mode=="consumes"
        if gains and equipped and equipped.mode=="equipped" then
            return ns.MeasureGains(equipped,mode,progress)
        end
        local c=ns.Snapshot()
        if c.omitted then
            local slots={}
            for i=1,18 do
                if c.omitted[i] then slots[#slots+1]=c.omitted[i] end
            end
            print("EZSim – Partial estimate. Skipped gear and swaps for "..table.concat(slots,", ")..".")
        end
        if gains then
            return ns.RunGains(c,mode,ns.db.cap,progress)
        end
        local list=mode=="equipped" and {} or ns.Candidates(c,link)
        return ns.Run(c,mode,list,ns.db.cap,progress)
    end,finish,function(paused) ns.Progress(done,total,paused) end)
    return true
end

local events=CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_TALENT_UPDATE")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent",function(self,event,addon)
    if event=="ADDON_LOADED" then
        if addon~=name then return end
        self:UnregisterEvent(event)
        local db=EZSimDB or {}
        db.preset=db.preset or "raid"
        db.undead=not not db.undead
        -- Preserve the old preset's consumables on the first load after upgrade.
        if db.consumables==nil then db.consumables=db.preset=="raid" end
        db.cap=math.max(100,math.min(500,math.floor((tonumber(db.cap) or 500)/100)*100))
        EZSimDB,ns.db=db,db
    elseif running or hasResult then invalidate() end
end)
