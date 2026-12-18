local _, ns = ...
local slots = {{1},{2},{3},{15},{5},{9},{10},{6},{7},{8},{11,12},{13,14},{16},{18}}
local offhand,dual = {17},{16,17}
local names = {"Head","Neck","Shoulders","","Chest","Waist","Legs","Feet","Wrists","Hands",
    "Ring 1","Ring 2","Trinket 1","Trinket 2","Back","Main hand","Off hand","Ranged / Relic"}

function ns.Parse(link)
    if type(link)~="string" then return end
    local id,enchant = link:match("item:(%d+):?(%d*)")
    if not id then return end
    local suffix=math.abs(tonumber(link:match("item:%d+:%d*:%d*:%d*:%d*:%d*:(%-?%d+)")) or 0)
    local key=id..":"..(tonumber(enchant) or 0)
    if suffix>0 then key=key..":"..suffix end
    return {id=tonumber(id), enchant=tonumber(enchant) or 0, suffix=suffix,link=link,key=key}
end

local function activeConfig()
    local class = C_ClassTalents
    local id = class and class.GetActiveConfigID and class.GetActiveConfigID()
    if id then return id end
    local spec = C_SpecializationInfo
    if spec and spec.GetCombatConfigIDForSpecGroup then
        local group = spec.GetActiveSpecGroup and spec.GetActiveSpecGroup() or 1
        return spec.GetCombatConfigIDForSpecGroup(group)
    end
end

local function readTalents(ranks,class,optional)
    local api = C_Traits
    if api and api.GetConfigInfo and api.GetTreeNodes and api.GetNodeInfo and api.GetEntryInfo then
        local id = activeConfig()
        local config = id and api.GetConfigInfo(id)
        local loading = "Active talents unavailable. Open Talents and try again."
        if optional and not (config and config.treeIDs) then return end
        assert(config and config.treeIDs and #config.treeIDs>0, loading)
        for _,tree in ipairs(config.treeIDs) do
            local nodes = api.GetTreeNodes(tree)
            if optional and not nodes then return end
            assert(nodes and #nodes>0, loading)
            for i,nodeID in ipairs(nodes) do
                local node = api.GetNodeInfo(id,nodeID)
                local rank = node and (node.currentRank or node.ranksPurchased) or 0
                if rank>0 and node.activeEntry then
                    local entry = api.GetEntryInfo(id,node.activeEntry.entryID)
                    local name = entry and ns.Classes[class].names[entry.definitionID]
                    if name then ranks[name]=rank end
                end
                if i%8==0 then ns.Checkpoint() end
            end
        end
        return
    end

    if optional and not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return end
    assert(GetNumTalentTabs and GetNumTalents and GetTalentInfo,
        "Cannot read talents. No supported talent API is available.")
    for tab=1,GetNumTalentTabs() do
        for index=1,GetNumTalents(tab) do
            local name,_,_,_,rank = GetTalentInfo(tab,index)
            if name and rank and rank>0 then ranks[name]=rank end
        end
    end
end

function ns.CurrentModel(forceLive)
    local saved=not forceLive and ns.profiles[ns.db.activeProfile]
    local class=saved and (saved.class or "PALADIN") or select(2,UnitClass("player"))
    local choices=ns.db.profileModels or {}
    if saved and saved.live then return class,saved.live.model end
    local choice
    if saved then choice=choices[ns.db.activeProfile] or saved.model
    else choice=ns.db.liveModel end
    return class,ns.ModelFor(class,choice)
end

function ns.UseSlice()
    if ns.Leveling() then return ns.db.levelingSlice~=false end
    return ns.db.useSlice==true
end

function ns.Snapshot(forceLive)
    local saved=not forceLive and ns.profiles[ns.db.activeProfile]
    if saved and saved.live then return ns.LevelProfile(saved.live,ns.db) end
    if not saved and UnitLevel("player")<60 then
        local c=ns.LiveLeveling(forceLive)
        if forceLive then return c end
        return ns.LevelProfile(c,ns.db)
    end
    local class,model=ns.CurrentModel(forceLive)
    assert(model and (saved or UnitLevel("player")==60),"Select a supported level 60 loadout.")
    local c = {class=class,model=model,gear={},talents={},race=saved and saved.race or select(2,UnitRace("player")),
        preset=ns.db.preset,mob=ns.db.mob,family=ns.db.family,areas=ns.db.areas,consumables=ns.db.consumables}
    if class=="ROGUE" then c.useSlice=ns.UseSlice() end
    for i=1,18 do
        if i~=4 then
            local link
            if saved then link=saved.links[i] else link=GetInventoryItemLink("player",i) end
            local item=ns.Parse(link)
            if item then
                if ns.Items[item.id] then
                    c.gear[i]=item
                elseif i==16 then
                    error("Unsupported main-hand weapon ("..item.id..").",0)
                else
                    c.omitted=c.omitted or {}
                    c.omitted[i]=names[i].." ("..item.id..")"
                end
            end
        end
    end
    if saved then
        for name,rank in pairs(saved.talents) do c.talents[name]=rank end
    else
        readTalents(c.talents,class)
    end
    return c
end

function ns.Candidates(c,link)
    local list,seen = {},{}
    local function consider(raw)
        local g = ns.Parse(raw)
        local item = g and ns.Items[g.id]
        if not item or seen[g.key] then return end
        if c.level then
            local limit=ns.ItemLimits[g.id] or 0
            local armor=limit%10
            local required=math.floor(limit/10)
            local info=C_Item and C_Item.GetItemInfo or GetItemInfo
            if required==0 and info then required=select(5,info(raw)) or 0 end
            if required>c.level then return end
            if c.level<40 and (armor==4 or armor==3 and (c.class=="HUNTER" or c.class=="SHAMAN")) then return end
            if g.suffix>0 and (not ns.Suffixes[g.suffix] or not ns.SuffixPoints[g.id]) then return end
        end
        local class=c.class or "PALADIN"
        if item[10] and math.floor(item[10]/ns.Classes[class].bit)%2==0 then return end
        seen[g.key]=true
        local targets = item[5]==3 and offhand or slots[item[1]]
        if item[5]==2 and (class=="ROGUE" or class=="WARRIOR" or class=="HUNTER") then targets=dual end
        if item[1]==13 and item[5]~=3 and item[6]<=0 then return end
        if class=="HUNTER" and item[1]==14 and (item[11]>3 or item[6]<=0) then return end
        for _,slot in ipairs(targets) do
            local old = c.gear[slot]
            local other = #targets==2 and c.gear[targets[1]+targets[2]-slot]
            local blocked = slot==17 and c.gear[16] and ns.Items[c.gear[16].id][5]==4
            if c.level and slot==17 and item[6]>0 and not c.dual then blocked=true end
            if c.level and slot==18 and c.class=="HUNTER" and not c.ranged then blocked=true end
            -- An unmodelled item is not an empty slot. Avoid overstating gains
            -- from replacing it, including a two-hander removing the off hand.
            if c.omitted and (c.omitted[slot] or (slot==17 and c.omitted[16]) or (slot==16 and item[5]==4 and c.omitted[17])) then
                blocked=true
            end
            if not blocked and not (other and other.id==g.id and item[9]==1)
                and (link or not old or old.key~=g.key) then
                list[#list+1]={gear=g,index=slot,slot=names[slot],link=raw}
            end
        end
    end
    if link then
        consider(link)
        assert(#list>0,c.level and "Choose a supported item for this level and loadout." or "Use a supported item link that fits your loadout.")
    else
        local bags = C_Container or _G
        for bag=0,NUM_BAG_SLOTS or 4 do
            for index=1,bags.GetContainerNumSlots(bag) do
                consider(bags.GetContainerItemLink(bag,index))
                ns.Checkpoint()
            end
        end
    end
    return list
end

function ns.Leveling()
    if not ns.db then return false end
    if ns.db.activeProfile then
        local profile=ns.profiles[ns.db.activeProfile]
        return profile and profile.live~=nil or false
    end
    local level=UnitLevel("player")
    return level and level>0 and level<60
end

local function trained(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) then return true end
    return (IsSpellKnown and IsSpellKnown(id)) or (IsPlayerSpell and IsPlayerSpell(id))
end

-- Read client values only once per explicit run. Spell IDs identify actual
-- trained ranks, including lower ranks if the player skipped the trainer.
function ns.LiveDruidModel()
    local form=GetShapeshiftFormID and GetShapeshiftFormID()
    if form==1 then return "Feral Cat" end
    if form==5 or form==8 then return "Feral Bear" end
    return "Balance"
end

function ns.LiveLeveling(forceLive)
    local class,model=ns.CurrentModel(forceLive)
    local group=assert(ns.LevelingRanks[class],"Unsupported leveling class.")
    local level=UnitLevel("player")
    if class=="DRUID" then model=ns.LiveDruidModel() end
    local cat,bear=model=="Feral Cat",model=="Feral Bear"
    local c={level=level,class=class,model=model,spells={},cat=cat,bear=bear,
        mana=UnitPowerMax("player",0),caster=ns.LevelCaster(class,model)}
    c.gear,c.talents,c.active={},{},{}
    c.race=UnitRace and select(2,UnitRace("player"))
    for slot=1,18 do
        if slot%8==0 then ns.Checkpoint() end
        if slot~=4 then
            local link=GetInventoryItemLink and GetInventoryItemLink("player",slot)
            local g=ns.Parse(link)
            if g and ns.Items[g.id] and (g.suffix==0 or ns.Suffixes[g.suffix] and ns.SuffixPoints[g.id]) then
                c.gear[slot]=g
            elseif link then
                c.omitted=c.omitted or {}
                c.omitted[slot]=names[slot]
            end
        end
    end
    ns.Checkpoint()
    local aura=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if aura then
        for id,key in pairs(ns.LevelAuraAliases) do
            if aura(id) then c.active[key]=true end
        end
        for key,rows in pairs(ns.LevelPresets) do
            for _,row in ipairs(rows) do
                if aura(row[5]) then c.active[key]=true break end
            end
        end
    end
    if level>=10 then readTalents(c.talents,class,true) end
    local low,high,offLow,offHigh=UnitDamage("player")
    local speed,offSpeed=UnitAttackSpeed("player")
    c.weapon=((low or 0)+(high or 0))/2
    c.speed=speed or 0
    c.crit=GetCritChance()/100
    if offSpeed and offSpeed>0 and offHigh and offHigh>0 then
        c.offSpeed,c.off=offSpeed,((offLow or 0)+offHigh)/2
    end
    c.dual=c.offSpeed~=nil or trained(674)
    if class=="ROGUE" then
        local function dagger(slot)
            local link=GetInventoryItemLink and GetInventoryItemLink("player",slot)
            local item=link and ns.Parse(link)
            local data=item and ns.Items[item.id]
            if data then return data[4]==2 end
            local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
            return link and instant and select(7,instant(link))==15
        end
        c.dagger,c.offDagger=dagger(16),dagger(17)
        c.useSlice=ns.UseSlice()
        local energy=UnitPowerMax("player",3)
        if energy and energy>=100 and energy<200 then c.energy=energy end
    end
    if UnitAttackPower then
        local ap,pos,neg=UnitAttackPower("player")
        c.ap=ap+pos+neg
    end
    if class=="HUNTER" and UnitRangedDamage then
        local interval,lo,hi=UnitRangedDamage("player")
        if interval and interval>0 and lo and hi and hi>0 then
            if UnitRangedAttackPower then
                local ap,pos,neg=UnitRangedAttackPower("player")
                c.ap=ap+pos+neg
            end
            c.speed,c.ranged=interval,(lo+hi)/2
            c.crit=(GetRangedCritChance and GetRangedCritChance()/100) or c.crit
        end
    end
    -- Rank, ID, required level, school, points, per level, base/max level,
    -- coefficient, cast seconds, tick period, duration, cost, extra effect and AP coefficient.
    local function learn(name,row)
        local _,id,_,school,points,growth,base,cap,coef,cast,period=unpack(row)
        local value=points+growth*math.max(0,math.min(level,cap>0 and cap or level)-base)
        local bonus,crit=0,c.crit
        if school>1 then
            if GetSpellBonusDamage then bonus=coef*GetSpellBonusDamage(school) end
            if GetSpellCritChance then crit=GetSpellCritChance(school)/100 end
        end
        if name=="Arcane Shot" then crit=c.crit end
        if cast>0 and C_Spell and C_Spell.GetSpellInfo then
            local info=C_Spell.GetSpellInfo(id)
            if info and info.castTime and info.castTime>=0 then cast=info.castTime/1000 end
        end
        local a=ns.RankData(row)
        if a.cost<0 then
            local costs=C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id)
            a.cost=costs and costs[1] and costs[1].cost or math.floor(-a.cost*c.mana/100)
        end
        a.school,a.coef=school,coef
        a.id,a.base,a.bonus,a.damage=id,value,bonus,value+bonus
        a.cast,a.period,a.crit,a.rank=cast,period,crit,row[1]
        c.spells[name]=a
    end
    ns.Checkpoint()
    for name,rows in pairs(group) do
        if not name:match("^Judgement") then
            for _,row in ipairs(rows) do
                if row[3]<=level and trained(row[2]) then learn(name,row) break end
            end
        end
    end
    -- The sheet already reflects any active Slice. Reconstruct the unbuffed
    -- intervals before the rotation applies haste to both swing clocks.
    if class=="ROGUE" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        for _,rank in ipairs(group["Slice and Dice"]) do
            if C_UnitAuras.GetPlayerAuraBySpellID(rank[2]) then
                local haste=1+rank[5]/100
                c.speed=c.speed*haste
                if c.offSpeed then c.offSpeed=c.offSpeed*haste end
                break
            end
        end
    end
    local command=c.spells["Seal of Command"]
    if command then command.coef=.29 command.bonus=.29*(GetSpellBonusDamage and GetSpellBonusDamage(2) or 0) end
    local seal=command or c.spells["Seal of Righteousness"]
    if seal and trained(20271) then
        local ranks=group[command and "Judgement of Command" or "Judgement of Righteousness"]
        for _,row in ipairs(ranks) do
            if row[1]==seal.rank then
                learn("Judgement",row)
                local judge=c.spells.Judgement
                if command then judge.damage=judge.base/2+judge.bonus end
                break
            end
        end
    end
    return c
end
