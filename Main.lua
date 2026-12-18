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
            entry={rows={},stamp=serial,dps=result.dps,ci=result.ci,partial=result.partial,quick=result.mode=="quick"}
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

local function validProfile(p)
    return type(p)=="table" and type(p.links)=="table" and type(p.links[16])=="string"
        and type(p.talents)=="table"
end

local function loadProfiles(db)
    if type(db.profiles)~="table" then db.profiles={} end
    for name,p in pairs(db.profiles) do
        if type(name)~="string" or not validProfile(p) then db.profiles[name]=nil end
    end
    if validProfile(db.savedRet) then
        local i=1
        while db.profiles["Profile "..i] do i=i+1 end
        local name="Profile "..i
        db.profiles[name]=db.savedRet
        if db.useSaved then db.activeProfile=name end
    end
    db.savedRet,db.useSaved=nil,nil
    if not db.profiles[db.activeProfile] then db.activeProfile=nil end
end

function ns.SelectProfile(name)
    local db=ns.db
    if running or (name and not db.profiles[name]) then return false end
    if db.activeProfile~=name then
        db.activeProfile=name
        invalidate()
    end
    return true
end

-- Save always reads live equipment, even when comparing against a profile.
function ns.EditProfile(action,raw)
    if running then return nil,"Simulation in progress" end
    local db=ns.db
    local current=db.activeProfile
    local name=(raw or ""):match("^%s*(.-)%s*$")
    if action=="delete" then
        if not current then return nil,"Select a profile" end
        db.profiles[current]=nil
        return ns.SelectProfile(nil)
    end
    if name=="" or name:find("[|%c]") or name:lower()=="live" then
        return nil,"Choose a different name"
    end
    local existing
    for key in pairs(db.profiles) do
        if key:lower()==name:lower() then existing=key break end
    end
    if action=="rename" then
        if not current then return nil,"Select a profile" end
        if existing and existing~=current then return nil,"Name already in use" end
        local profile=db.profiles[current]
        db.profiles[current]=nil
        db.profiles[name]=profile
        return ns.SelectProfile(name)
    end
    if action=="save" and existing then return nil,"Replace "..existing.."?",existing end
    if action~="save" and (action~="replace" or existing~=name) then return nil,"Choose a profile" end
    local ok,c=pcall(ns.Snapshot,true)
    if not ok then return nil,tostring(c):gsub("^.-:%d+: ","") end
    if not c.gear[16] or not next(c.talents) then return nil,"Equip a weapon and load talents" end
    local saved={links={},talents=c.talents}
    for slot,item in pairs(c.gear) do saved.links[slot]=item.link end
    if c.omitted then
        for slot in pairs(c.omitted) do saved.links[slot]=GetInventoryItemLink("player",slot) end
        print("EZSim – Saved with unsupported items. Estimates will be partial.")
    end
    db.profiles[name]=saved
    db.activeProfile=name
    invalidate()
    return true
end

function ns.Configure(preset,consumables)
    if preset~=ns.db.preset or consumables~=ns.db.consumables then
        invalidate()
        ns.db.preset=preset
        ns.db.consumables=consumables
    end
end

-- Mob type and family are single choices. Terrain flags can coexist.
-- Replace the flags table so completed snapshots remain immutable.
function ns.ToggleCondition(group,id)
    if running then return end
    local db=ns.db
    if group=="reset" then
        if db.mob==0 and db.family==0 and not next(db.areas) then return end
        db.mob,db.family,db.areas=0,0,{}
    elseif group=="areas" then
        local areas={}
        for k,v in pairs(db.areas) do areas[k]=v end
        if areas[id] then areas[id]=nil else areas[id]=true end
        if id==11 then areas[12]=nil elseif id==12 then areas[11]=nil end
        db.areas=areas
    elseif group=="mob" or group=="family" then
        db[group]=db[group]==id and 0 or id
    else return end
    invalidate()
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
            ns.Finish({mode=mode,dps=hit.dps,ci=hit.ci,partial=hit.partial,rows=hit.rows,breakdown={}})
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
        loadProfiles(db)
        db.mob=db.mob or (db.undead and 8 or 0)
        db.undead=nil
        db.family=db.family or 0
        db.areas=db.areas or {}
        -- Preserve the old preset's consumables on the first load after upgrade.
        if db.consumables==nil then db.consumables=db.preset=="raid" end
        db.cap=math.max(100,math.min(500,math.floor((tonumber(db.cap) or 500)/100)*100))
        EZSimDB,ns.db=db,db
    elseif (running or hasResult) and (event=="PLAYER_LEVEL_UP" or not ns.db.activeProfile) then
        invalidate()
    end
end)
