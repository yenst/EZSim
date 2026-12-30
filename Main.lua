local name, ns = ...
local running, done, total, last, hasResult, liveSnapshot
local cache, count, serial = {},0,0

local function remember(result)
    -- Store both slots together. Sorted rows put the best swap first.
    local grouped={}
    for _,row in ipairs(result.rows) do
        local key=row.gear.key
        local entry=grouped[key]
        if not entry then
            serial=serial+1
            entry={snapshot=result.snapshot,rotationLabel=result.rotationLabel,sliceUptime=result.sliceUptime,
                rows={},stamp=serial,dps=result.dps,ci=result.ci,partial=result.partial,quick=result.mode=="quick"}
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
        -- Slot reports can contain just one of two eligible ring/trinket
        -- positions. They cannot answer a later whole-item comparison.
        if not result.historical and result.mode~="slot" then remember(result) end
        if result.mode=="bags" or result.includesBags then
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
    cache,count,hasResult,liveSnapshot={},0,false,nil
    ns.ResetView(true)
end

function ns.ChangeLoadout(action,key,value)
    if running then return nil,"Simulation in progress." end
    local draft,message
    if action~="reset" then
        local ok,c=pcall(ns.Snapshot)
        if not ok then return nil,tostring(c):gsub("^.-:%d+: ","") end
        draft,message=ns.MakeDraft(c,action,key,value)
        if not draft and message then return nil,message end
    end
    if draft or ns.draft then
        ns.draft=draft
        invalidate()
    end
    return true,message
end

local function validProfile(p)
    return type(p)=="table" and type(p.links)=="table" and type(p.links[16])=="string"
        and type(p.talents)=="table"
end

-- Stable account IDs let other characters keep their selection after a rename.
local function allocateID()
    EZSimAccount.serial=EZSimAccount.serial+1
    return EZSimAccount.serial
end

local function findProfile(owner,name)
    for id,p in pairs(ns.profiles) do
        if not p.live and p.owner==owner and p.name:lower()==name:lower() then return id end
    end
end

local function loadProfiles(db)
    local guid=UnitGUID("player")
    -- Forever's UnitFullName returns first name and surname. Keep both
    -- in the short profile label and obtain the realm separately.
    local player,second=(UnitFullName or UnitName)("player")
    local realm=not UnitFullName and second
    local race=ns.LiveRace()
    if not realm or realm=="" then realm=GetRealmName and GetRealmName() end
    if not realm or realm=="" then realm=GetNormalizedRealmName and GetNormalizedRealmName() end
    if not guid or not player or player==UNKNOWNOBJECT or not race or not realm or realm=="" then return false end
    if UnitFullName and second and second~="" then player=player.." "..second end
    ns.owner,ns.character=guid,player.."-"..realm
    EZSimAccount=EZSimAccount or {}
    EZSimAccount.profiles=EZSimAccount.profiles or {}
    ns.profiles=EZSimAccount.profiles
    local serial=tonumber(EZSimAccount.serial) or 0
    for id,p in pairs(ns.profiles) do
        serial=math.max(serial,id)
        if p.owner==guid then p.character=ns.character end
    end
    EZSimAccount.serial=serial

    -- Old snapshots had no race field. Only their owning character can import them.
    local legacy=db.profiles or {}
    if validProfile(db.savedRet) then
        local i=1
        while legacy["Profile "..i] do i=i+1 end
        local name="Profile "..i
        legacy[name]=db.savedRet
        if db.useSaved then db.activeProfile=name end
    end
    for name,p in pairs(legacy) do
        if type(name)=="string" and validProfile(p) then
            local label,i=name,1
            while findProfile(guid,label) do
                i=i+1
                label=name.." "..i
            end
            local id=allocateID()
            p.name,p.owner,p.character,p.race=label,guid,ns.character,p.race or race
            ns.profiles[id]=p
            if db.activeProfile==name then db.activeProfile=id end
        end
    end
    db.profiles,db.savedRet,db.useSaved=nil,nil,nil
    if not ns.profiles[db.activeProfile] or ns.profiles[db.activeProfile].live then db.activeProfile=nil end
    return true
end

function ns.ProfileLabel(id)
    local p=ns.profiles[id]
    if not p then return "Live" end
    if p.owner==ns.owner then return p.name end
    return p.character:match("^[^-]+").." · "..p.name
end

function ns.SelectProfile(id)
    if running or (id and (not ns.profiles[id] or ns.profiles[id].live)) then return false end
    if ns.db.activeProfile~=id then
        ns.draft=nil
        ns.db.activeProfile=id
        invalidate()
    end
    return true
end

-- Saves always belong to the live character, even when viewing an alt.
function ns.EditProfile(action,raw)
    if running then return nil,"Simulation in progress" end
    if not ns.owner then return nil,"Waiting for character information" end
    local current=ns.db.activeProfile
    local selected=ns.profiles[current]
    if action=="delete" then
        if not selected then return nil,"Select a profile" end
        ns.profiles[current]=nil
        return ns.SelectProfile(nil)
    end
    local name=(raw or ""):match("^%s*(.-)%s*$")
    if name=="" or name:find("[|%c]") or name:lower()=="live" then
        return nil,"Choose a different name"
    end
    if action=="rename" then
        if not selected then return nil,"Select a profile" end
        local existing=findProfile(selected.owner,name)
        if existing and existing~=current then return nil,"Name already in use" end
        selected.name=name
        return true
    end
    local existing=findProfile(ns.owner,name)
    if action=="save" and existing then
        local old=ns.profiles[existing]
        return nil,"Replace "..old.name.." on "..old.character.."?",old.name
    end
    if action~="save" and (action~="replace" or not existing) then return nil,"Choose a profile" end
    local ok,c=pcall(ns.Snapshot,true)
    if not ok then return nil,tostring(c):gsub("^.-:%d+: ","") end
    if not c.gear[16] or not next(c.talents) then return nil,"Equip a weapon and load talents" end
    local saved={professions=c.professions,class=c.class,model=c.model,links={},talents=c.talents,name=name,owner=ns.owner,character=ns.character,race=c.race}
    ns.CopyBookRanks(saved,c)
    -- Preserve the live character's choices when saving on a different
    -- model, e.g. a Fury rotation saved while viewing Protection.
    for _,model in ipairs(ns.Models[c.class]) do
        if ns.Rotations[model] then
            saved.rotations=saved.rotations or {}
            saved.rotations[model]=ns.RotationChoice(model,ns.db)
        end
    end
    saved.demon,saved.sacrifice,saved.soulShards=c.demon,c.sacrifice,c.soulShards
    saved.imbue,saved.hunterPet=c.imbue,c.hunterPet
    saved.hunterPetFamily=c.hunterPetFamily
    for slot,item in pairs(c.gear) do saved.links[slot]=item.link end
    if c.omitted then
        for slot in pairs(c.omitted) do saved.links[slot]=GetInventoryItemLink("player",slot) end
        print("EZSim – Saved with unsupported items. Estimates will be partial.")
    end
    local id=existing or allocateID()
    ns.profiles[id]=saved
    ns.draft=nil
    if ns.db.profileModels then ns.db.profileModels[id]=nil end
    ns.db.activeProfile=id
    invalidate()
    return true
end

function ns.SelectRotation(id)
    if running then return false end
    local _,model=ns.CurrentModel()
    if not ns.Rotations[model] or (id~="auto" and not ns.RotationOption(model,id)) then return false end
    if ns.RotationChoice(model,ns.ModelSettings(model))==id then return true end
    local settings=ns.ModelSettings(model,true)
    settings.rotations=settings.rotations or {}
    settings.rotations[model]=id
    invalidate()
    return true
end

local nextImbue={Windfury="Flametongue",Flametongue="Frostbrand",Frostbrand="Rockbiter",Rockbiter="None",None="Windfury"}
function ns.NextImbue()
    if running or select(2,ns.CurrentModel())~="Enhancement" then return end
    local settings=ns.ModelSettings("Enhancement",true)
    settings.imbue=nextImbue[settings.imbue or "Windfury"] or "Windfury"
    invalidate()
end

local nextDemon={Auto="Imp",Imp="Succubus",Succubus="Voidwalker",Voidwalker="Felhunter",Felhunter="None",None="Auto"}
function ns.ChangeWarlockOption(key,delta)
    if running or select(2,ns.CurrentModel())~="Warlock" then return end
    local settings=ns.ModelSettings("Warlock",true)
    if key=="soulShards" then
        settings.soulShards=math.max(0,math.min(32,(tonumber(settings.soulShards) or 32)+delta))
    elseif key=="demon" or key=="sacrifice" then
        settings[key]=nextDemon[settings[key] or "Auto"] or "Auto"
        -- As in the Forever picker, an explicit choice wins a conflict.
        local pick=settings[key]
        if pick~="None" and pick~="Auto" then
            local c=ns.RotationPreview()
            local pet,sac=ns.WarlockOptions(c,ns.CasterRotation(c))
            if key=="demon" and pet~=pick then settings.sacrifice="None"
            elseif key=="sacrifice" and (c.talents["Demonic Sacrifice"] or 0)>0 and
                (sac~=pick or pet=="None") then settings.demon="None" end
        end
    else return end
    invalidate()
end

-- Talent points alone cannot distinguish e.g. Feral Cat and Feral Bear.
-- Keep the role independent of both the saved build and temporary edits.
function ns.SelectModel(name)
    if running or not name then return end
    local class,current=ns.CurrentModel()
    if current==name or ns.ModelFor(class,name)~=name then return end
    if ns.db.activeProfile then
        ns.db.profileModels=ns.db.profileModels or {}
        ns.db.profileModels[ns.db.activeProfile]=name
    else ns.db.liveModel=name end
    invalidate()
end

function ns.Configure(preset,consumables)
    if preset~=ns.db.preset or consumables~=ns.db.consumables then
        ns.db.preset=preset
        ns.db.consumables=consumables
        invalidate()
    end
end

-- Mob type, family and mounted are single choices. Terrain flags can coexist.
-- Replace the flags table so completed snapshots remain immutable.
function ns.ToggleCondition(group,id)
    if running then return end
    local db=ns.db
    if group=="reset" then
        if db.mob==0 and db.family==0 and db.mounted==0 and not next(db.areas) then return end
        db.mob,db.family,db.mounted,db.areas=0,0,0,{}
    elseif group=="areas" then
        local areas={}
        for k,v in pairs(db.areas) do areas[k]=v end
        if areas[id] then areas[id]=nil else areas[id]=true end
        if id==11 then areas[12]=nil
        elseif id==12 then areas[11]=nil
        elseif id>=14 and id<=17 then
            for season=14,17 do if season~=id then areas[season]=nil end end
        end
        db.areas=areas
    elseif group=="mob" or group=="family" or group=="mounted" then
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

function ns.Start(mode,link,plan,replay,historical)
    if running then return false end
    ns.quick=mode=="quick"
    if not replay and not ns.HasLoadout() then
        ns.Finish(nil,"Select a saved level 60 profile.")
        return false
    end
    if mode=="quick" or mode=="compare" then
        local hit=not replay and lookup(link)
        if hit and (mode=="quick" or not hit.quick) then
            ns.Finish({mode=mode,dps=hit.dps,ci=hit.ci,partial=hit.partial,snapshot=hit.snapshot,
                rotationLabel=hit.rotationLabel,sliceUptime=hit.sliceUptime,rows=hit.rows,breakdown={}})
            return true
        end
        if not link and not replay then ns.Finish(nil,"Select an item first.") return false end
    end
    running,done,total,last=true,0,1,GetTime()
    ns.Progress(done,total,false)
    ns.Schedule(function()
        local c
        if replay then
            c={}
            for k,v in pairs(replay.snapshot) do c[k]=v end
            -- Skip a full block of paired seeds, including for omitted effects.
            c.seed=((c.seed or 7919)+500*104729)%2147483647
        else
            c=ns.Snapshot()
            if not ns.db.activeProfile then liveSnapshot=c.original or c end
        end
        if c.omitted then
            local slots={}
            for i=1,18 do
                if c.omitted[i] then slots[#slots+1]=c.omitted[i] end
            end
            print("EZSim – Partial estimate. Skipped gear and swaps for "..table.concat(slots,", ")..".")
        end
        local list={}
        if replay then
            for i,row in ipairs(replay.candidates or replay.rows) do
                list[i]={gear=row.gear,index=row.index,slot=row.slot,link=row.link,warning=row.warning}
                if i%8==0 then ns.Checkpoint() end
            end
        elseif mode=="plan" then
            if plan.bags then list=ns.Candidates(c) end
        elseif mode=="slot" then
            if plan.links then
                -- Recheck only the explicitly marked catalog entries
                -- against this snapshot. No bag scan or item cache needed.
                for i,raw in ipairs(plan.links) do
                    list[i]=ns.Candidates(c,raw,plan.slot)[1]
                    if i%8==0 then ns.Checkpoint() end
                end
            else
                list=ns.Candidates(c,nil,plan.slot)
            end
        elseif mode~="equipped" then
            list=ns.Candidates(c,link)
        end
        local result
        if mode=="plan" then
            result=ns.RunPlan(c,plan,list,ns.db.cap,progress)
            if plan.bags then result.candidates=list end
        else
            result=ns.Run(c,mode,list,ns.db.cap,progress)
            if mode=="slot" then
                local selection=replay or plan
                result.slot=selection.slot
                result.catalog=selection.catalog or selection.links~=nil
            end
        end
        result.snapshot=c
        result.historical=historical
        return result
    end,finish,function(paused) ns.Progress(done,total,paused) end)
    return true
end

local events=CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_TALENT_UPDATE")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("UNIT_PET")
if C_Traits then
    events:RegisterEvent("TRAIT_CONFIG_UPDATED")
    events:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
end
events:SetScript("OnEvent",function(self,event,value)
    if event=="ADDON_LOADED" then
        if value~=name then return end
        ns.draft=nil
        self:UnregisterEvent(event)
        local db=EZSimDB or {}
        if not ns.Speeds[db.speed] then db.speed="balanced" end
        db.monitor=db.monitor==true
        db.preset=db.preset or "raid"
        db.reports=db.reports or {damage=true}
        if not loadProfiles(db) then self:RegisterEvent("PLAYER_LOGIN") end
        db.mob=db.mob or (db.undead and 8 or 0)
        db.undead=nil
        db.family=db.family or 0
        db.mounted=db.mounted or 0
        db.areas=db.areas or {}
        -- Preserve the old preset's consumables on the first load after upgrade.
        if db.consumables==nil then db.consumables=db.preset=="raid" end
        db.cap=math.max(100,math.min(500,math.floor((tonumber(db.cap) or 500)/100)*100))
        EZSimDB,ns.db=db,db
        ns.RegisterMinimap()
        self:RegisterEvent("START_LOOT_ROLL")
    elseif event=="START_LOOT_ROLL" then
        ns.RefreshLootRolls()
    elseif event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" or event=="UNIT_NAME_UPDATE" then
        if event=="UNIT_NAME_UPDATE" and value~="player" then return end
        -- The name or realm can still be unavailable at PLAYER_LOGIN.
        if loadProfiles(ns.db) then
            self:UnregisterEvent("PLAYER_LOGIN")
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
            self:UnregisterEvent("UNIT_NAME_UPDATE")
            invalidate()
        elseif event=="PLAYER_LOGIN" then
            self:UnregisterEvent(event)
            self:RegisterEvent("PLAYER_ENTERING_WORLD")
            self:RegisterEvent("UNIT_NAME_UPDATE")
        end
    elseif event=="SPELLS_CHANGED" or event=="SKILL_LINES_CHANGED" then
        if liveSnapshot and ns.TrainingChanged(liveSnapshot,event) then invalidate() end
    elseif event=="UNIT_PET" then
        if value=="player" and liveSnapshot and liveSnapshot.class=="HUNTER" then
            local active,family=ns.LiveHunterPet()
            if liveSnapshot.hunterPet~=active or liveSnapshot.hunterPetFamily~=family then invalidate() end
        end
    elseif not ns.db.activeProfile then
        if event=="TRAIT_CONFIG_UPDATED" and value then
            local active=ns.ActiveTalentConfig()
            if active and value~=active then return end
        end
        -- An open editor also shows non-weapon changes before the first sim.
        local edited=ns.draft~=nil
        if edited and ns.DraftSourceChanged() then
            ns.draft=nil
            print("EZSim – Live gear or talents changed. Simulation edits reset.")
        end
        if event~="PLAYER_EQUIPMENT_CHANGED" or running or hasResult or value==16 or value==17 or edited or ns.EditingLoadout() then
            invalidate()
        end
    end
end)
