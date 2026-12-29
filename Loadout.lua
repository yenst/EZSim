local _,ns=...

local function copy(t)
    local result={}
    for k,v in pairs(t) do result[k]=v end
    return result
end

local function sameRanks(a,b)
    for name,n in pairs(a) do if n~=(b[name] or 0) then return false end end
    for name,n in pairs(b) do if n~=(a[name] or 0) then return false end end
    return true
end

local function sameItem(a,b)
    return a==b or a and b and a.key==b.key
end

-- Some talent events fire without a change, e.g. while inspecting another
-- configuration. Only abandon Live edits if their source actually changed.
function ns.DraftSourceChanged()
    local base=ns.draft.original
    local ok,c=pcall(ns.ReadSource,true)
    if not ok or c.class~=base.class or not sameRanks(c.talents,base.talents) then return true end
    for i=1,18 do
        if not sameItem(c.gear[i],base.gear[i]) or (c.omitted and c.omitted[i])~=(base.omitted and base.omitted[i]) then
            return true
        end
    end
end

-- Read settings, profession ranks, pet etc. at run time, on both sides of
-- the comparison. Save profile always asks for the unedited live snapshot.
function ns.Snapshot(forceLive)
    local source=ns.ReadSource(forceLive)
    local draft=not forceLive and ns.draft
    if not draft then return source end
    local c=copy(source)
    c.original=source
    c.gear,c.talents=copy(draft.gear),copy(draft.talents)
    c.changedSlots,c.changedTalents=draft.changedSlots,draft.changedTalents
    return c
end

function ns.TwoHanded(c)
    local main=c.gear[16]
    return main and ns.Items[main.id][5]==4
end

-- Every action produces a new table. Older results and Resim retain the
-- exact gear, ranks and original baseline used when the job started.
function ns.MakeDraft(c,action,key,value)
    local original=c.original or c
    local gear,talents=copy(c.gear),c.talents
    local warning
    if action=="talent" then
        talents,warning=ns.EditTalent(c.class,talents,key,value)
        if not talents then return nil,warning end
    elseif action=="clearTalents" then talents={}
    elseif action=="resetTalents" then talents=original.talents
    elseif action=="resetGear" then gear=original.gear
    elseif action=="item" or action=="resetSlot" or action=="empty" then
        local slot=key
        if not ns.SlotNames[slot] or slot==4 or slot==19 then return nil,"Select a combat slot." end
        if c.omitted and c.omitted[slot] then return nil,"This slot has an unsupported item." end
        if slot==17 and ns.TwoHanded(c) then return nil,"Choose a one-handed weapon first." end
        if action=="resetSlot" then
            local old=original.gear[slot]
            value=old and old.link
        elseif action=="empty" then
            if slot==16 or slot==18 and c.class=="HUNTER" then return nil,"This slot needs a weapon." end
            value=nil
        elseif not value then return nil,"Enter an item link or item ID." end
        if value then
            -- A reset also has to fit. A unique item may have moved to
            -- the other ring, trinket or weapon slot since the first edit.
            local ok,rows=pcall(ns.Candidates,c,value,slot)
            if not ok then return nil,rows end
            gear[slot],warning=rows[1].gear,rows[1].warning
        else
            gear[slot]=nil
        end
        if slot==16 and gear[16] and ns.Items[gear[16].id][5]==4 then
            gear[17]=nil
        elseif slot==16 and action=="resetSlot" and ns.TwoHanded(c) then
            -- Restore a displaced shield only on an explicit reset. Taking
            -- a one-hand comparison row must match that exact single swap.
            gear[17]=original.gear[17]
        end
    else return nil,"Unknown loadout action." end

    local changed={}
    for slot=1,18 do
        if not sameItem(gear[slot],original.gear[slot]) then changed[slot]=true end
    end
    local ranksChanged=not sameRanks(talents,original.talents)
    if not next(changed) and not ranksChanged then return end
    return {class=c.class,original=original,gear=gear,talents=talents,changedSlots=changed,changedTalents=ranksChanged},warning
end
