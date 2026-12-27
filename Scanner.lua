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
    -- Forever also encodes random properties as bonus IDs. Only inspect
    -- the counted bonus list, never the trailing modifier values.
    if suffix==0 and ns.SuffixPoints[tonumber(id)] then
        local fields=link:match("item:([%d:%-]+)")
        local index,last=0,13
        for value in (fields..":"):gmatch("([^:]*):") do
            index=index+1
            if index==13 then last=13+(tonumber(value) or 0)
            elseif index>13 and ns.Suffixes[tonumber(value)] then
                suffix=tonumber(value)
                break
            end
            if index>=last then break end
        end
    end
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

local function readTalents(ranks,class)
    local api = C_Traits
    if api and api.GetConfigInfo and api.GetTreeNodes and api.GetNodeInfo and api.GetEntryInfo then
        local id = activeConfig()
        local config = id and api.GetConfigInfo(id)
        local loading = "Active talents unavailable. Open Talents and try again."
        assert(config and config.treeIDs and #config.treeIDs>0, loading)
        for _,tree in ipairs(config.treeIDs) do
            local nodes = api.GetTreeNodes(tree)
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
    local choice
    if saved then choice=choices[ns.db.activeProfile] or saved.model
    else choice=ns.db.liveModel end
    return class,ns.ModelFor(class,choice)
end

function ns.HasLoadout()
    return ns.db.activeProfile~=nil or UnitLevel("player")==60
end

local function warlockOptions(c,settings)
    if c.model~="Warlock" then return end
    c.demon=settings.demon or "Auto"
    c.sacrifice=settings.sacrifice or "Auto"
    c.soulShards=math.max(0,math.min(32,math.floor(tonumber(settings.soulShards) or 32)))
end

-- General only needs talents and the main hand to explain Auto.
function ns.RotationPreview()
    local class,model=ns.CurrentModel()
    local saved=ns.profiles[ns.db.activeProfile]
    local c={model=model,class=class,rotation=ns.RotationChoice(model,saved or ns.db),
        talents=saved and saved.talents or {}}
    warlockOptions(c,saved or ns.db)
    if not ns.Rotations[model] then return c end
    if not saved and not pcall(readTalents,c.talents,class) then c.loading=true end
    local link
    if saved then link=saved.links[16] else link=GetInventoryItemLink("player",16) end
    local main=link and ns.Parse(link)
    return c,main and ns.Items[main.id]
end

-- Use skill line IDs for localized clients. Classic clients also expose
-- profession ranks through the spellbook.
local function professions()
    local known={}
    local ids={[197]="Tailoring",[165]="Leatherworking",[164]="Blacksmithing"}
    if GetProfessions and GetProfessionInfo then
        local first,second=GetProfessions()
        for _,index in pairs({first,second}) do
            local skill=select(7,GetProfessionInfo(index))
            if ids[skill] then known[ids[skill]]=true end
        end
    end
    local has=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
    if has then
        for name,ranks in pairs({Tailoring={3908,3909,3910,12180},Leatherworking={2108,3104,3811,10662},
            Blacksmithing={2018,3100,3538,9785}}) do
            for _,spell in ipairs(ranks) do
                if has(spell) then known[name]=true break end
            end
        end
    end
    return known
end

function ns.Snapshot(forceLive)
    local saved=not forceLive and ns.profiles[ns.db.activeProfile]
    local class,model=ns.CurrentModel(forceLive)
    assert(model and (saved and not saved.live or not saved and UnitLevel("player")==60),"Select a supported level 60 loadout.")
    local c = {class=class,model=model,gear={},talents={},race=saved and saved.race or select(2,UnitRace("player")),
        preset=ns.db.preset,mob=ns.db.mob,family=ns.db.family,mounted=ns.db.mounted,areas=ns.db.areas,consumables=ns.db.consumables}
    c.professions=saved and (saved.professions or {}) or professions()
    if class=="WARRIOR" then
        if saved then
            c.bookRevenge,c.bookHeroic=saved.bookRevenge,saved.bookHeroic
        else
            local known=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
            c.bookRevenge=known and known(25288) or false
            c.bookHeroic=known and known(25286) or false
        end
    end
    if class=="DRUID" then
        if saved then c.bookBite=saved.bookBite
        else
            local known=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
            c.bookBite=known and known(31018) or false
        end
    end
    if class=="ROGUE" then
        if saved then c.bookEvis=saved.bookEvis
        else
            local known=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
            c.bookEvis=known and known(31016) or false
        end
    end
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
    c.rotation=ns.RotationChoice(model,saved or ns.db)
    warlockOptions(c,saved or ns.db)
    return c
end

function ns.Candidates(c,link)
    local list,seen = {},{}
    local function consider(raw)
        local g = ns.Parse(raw)
        local item = g and ns.Items[g.id]
        if not item or seen[g.key] then return end
        local class=c.class or "PALADIN"
        if item[10] and math.floor(item[10]/ns.Classes[class].bit)%2==0 then return end
        seen[g.key]=true
        local targets = item[5]==3 and offhand or slots[item[1]]
        if item[5]==2 and (class=="ROGUE" or class=="WARRIOR" or class=="HUNTER") then targets=dual end
        if item[1]==13 and item[5]~=3 and item[6]<=0 then return end
        if class=="HUNTER" and item[1]==14 and (item[11]>3 or item[6]<=0) then return end
        local group=ns.EquipGroups[g.id]
        for _,slot in ipairs(targets) do
            local old = c.gear[slot]
            local other = #targets==2 and c.gear[targets[1]+targets[2]-slot]
            local blocked = slot==17 and c.gear[16] and ns.Items[c.gear[16].id][5]==4
            -- An unmodelled item is not an empty slot. Avoid overstating gains
            -- from replacing it, including a two-hander removing the off hand.
            if c.omitted and (c.omitted[slot] or (slot==17 and c.omitted[16]) or (slot==16 and item[5]==4 and c.omitted[17])) then
                blocked=true
            end
            if other and group and group==ns.EquipGroups[other.id] then blocked=true end
            if not blocked and not (other and other.id==g.id and item[9]==1)
                and (link or not old or old.key~=g.key) then
                list[#list+1]={gear=g,index=slot,slot=names[slot],link=raw}
            end
        end
    end
    if link then
        consider(link)
        assert(#list>0,"Use a supported item link that fits your loadout.")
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
