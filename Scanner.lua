local _, ns = ...
local slots = {{1},{2},{3},{15},{5},{9},{10},{6},{7},{8},{11,12},{13,14},{16},{18}}
local offhand,dual = {17},{16,17}
local slotType={[17]=13}
for kind,positions in ipairs(slots) do
    for _,slot in ipairs(positions) do slotType[slot]=kind end
end
ns.SlotType=slotType
local names = {"Head","Neck","Shoulders","Shirt","Chest","Waist","Legs","Feet","Wrists","Hands",
    "Ring 1","Ring 2","Trinket 1","Trinket 2","Back","Main hand","Off hand","Ranged / Relic","Tabard"}
ns.SlotNames=names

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

function ns.ActiveTalentConfig()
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
        local id = ns.ActiveTalentConfig()
        local config = id and api.GetConfigInfo(id)
        local loading = "Active talents unavailable. Open Talents and try again."
        assert(config and config.treeIDs and #config.treeIDs>0, loading)
        for _,tree in ipairs(config.treeIDs) do
            local nodes = api.GetTreeNodes(tree)
            assert(nodes and #nodes>0, loading)
            for i,nodeID in ipairs(nodes) do
                local node = api.GetNodeInfo(id,nodeID)
                assert(node,loading)
                local rank = node.currentRank or node.ranksPurchased or node.activeRank or 0
                if rank>0 then
                    local key=node.activeEntry and node.activeEntry.entryID or node.entryIDs and node.entryIDs[1]
                    local entry = key and api.GetEntryInfo(id,key)
                    assert(entry and entry.definitionID, loading)
                    local name = ns.Classes[class].names[entry.definitionID]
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
    local id=ns.db.activeProfile
    if id then return ns.profiles[id]~=nil end
    return UnitLevel("player")==60
end

-- Forever's ChrRaces IDs (tools/database/dbc/util.go) are distinct
-- even on clients that return the same "Skyborne" token for both.
function ns.LiveRace()
    local _,token,id=UnitRace("player")
    if id==95 then return "HighOrderSkyborne" end
    if id==96 then return "WindshaperSkyborne" end
    if token=="Skyborne" and UnitFactionGroup then
        local side=UnitFactionGroup("player")
        if side=="Alliance" then return "HighOrderSkyborne" end
        if side=="Horde" then return "WindshaperSkyborne" end
    end
    return token
end

function ns.ApplyModelOptions(c,settings)
    c.rotation=ns.RotationChoice(c.model,settings)
    if c.class=="SHAMAN" then c.imbue=settings.imbue or "Windfury" end
    if c.model~="Warlock" then return end
    c.demon=settings.demon or "Auto"
    c.sacrifice=settings.sacrifice or "Auto"
    c.soulShards=math.max(0,math.min(32,math.floor(tonumber(settings.soulShards) or 32)))
end

-- General needs the weapon types for Backstab, Mutilate and Warrior Auto.
function ns.RotationPreview()
    local class,model=ns.CurrentModel()
    local saved=ns.profiles[ns.db.activeProfile]
    local c={model=model,class=class,talents=saved and saved.talents or {}}
    ns.ApplyModelOptions(c,ns.ModelSettings(model))
    if ns.draft then
        c.talents,c.gear=ns.draft.talents,ns.draft.gear
        local main=ns.draft.gear[16]
        return c,main and ns.Items[main.id]
    end
    if not ns.Rotations[model] then return c end
    if not saved and not pcall(readTalents,c.talents,class) then c.loading=true end
    local function hand(slot)
        if saved then return ns.Parse(saved.links[slot]) end
        return ns.Parse(GetInventoryItemLink("player",slot))
    end
    if model=="Rogue" then c.gear={[17]=hand(17)} end
    local main=hand(16)
    return c,main and ns.Items[main.id]
end

-- Use skill line IDs for localized clients. Classic clients also expose
-- profession ranks through the spellbook.
local professionNames={[197]="Tailoring",[165]="Leatherworking",[164]="Blacksmithing",[202]="Engineering"}
local function professions()
    local known={}
    if GetProfessions and GetProfessionInfo then
        local first,second=GetProfessions()
        for _,index in pairs({first,second}) do
            local _,_,level,_,_,_,skill,bonus=GetProfessionInfo(index)
            if skill==202 and type(level)=="number" then
                known.sapperReady=level+(tonumber(bonus) or 0)>=ns.SapperSkill
            end
            if professionNames[skill] then known[professionNames[skill]]=true end
        end
    end
    local has=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
    if has then
        for name,ranks in pairs({Tailoring={3908,3909,3910,12180},Leatherworking={2108,3104,3811,10662},
            Blacksmithing={2018,3100,3538,9785},Engineering={4036,4037,4038,12656}}) do
            for _,spell in ipairs(ranks) do
                if has(spell) then known[name]=true break end
            end
        end
    end
    if known.Engineering and known.sapperReady==nil then
        -- Older clients may expose only the localized skills panel.
        local getName=C_Spell and C_Spell.GetSpellName or GetSpellInfo
        local engineering=getName and getName(4036)
        known.sapperReady=has and has(12656) or false
        if engineering and GetNumSkillLines and GetSkillLineInfo then
            for index=1,GetNumSkillLines() do
                local name,header,_,level,temporary,bonus=GetSkillLineInfo(index)
                if name==engineering and not header and type(level)=="number" then
                    known.sapperReady=level+(tonumber(temporary) or 0)+(tonumber(bonus) or 0)>=ns.SapperSkill
                    break
                end
            end
        end
    end
    return known
end

-- Book ranks are character knowledge, separate from talent ranks. Missing
-- fields in an old saved profile keep the trainer rank on every viewer.
local bookSpells={
    WARRIOR={bookRevenge=25288,bookHeroic=25286,bookShout=25289},
    DRUID={bookBite=31018,bookStarfire=25298},
    ROGUE={bookEvis=31016,bookBackstab=25300},
    HUNTER={bookSting=25295,bookHawk=25296},
    MAGE={bookFrostbolt=25304,bookMissiles=25345,bookFireball=25306},
    SHAMAN={bookFlameShock=29228,bookEarth=25361},
}
local function knowsBook(id)
    local known=C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown
    return known and known(id) or false
end
function ns.CopyBookRanks(c,source)
    local books=bookSpells[c.class]
    if not books then return end
    for key,id in pairs(books) do
        if source then c[key]=source[key]
        else c[key]=knowsBook(id) end
    end
end

-- A skill increase or an unrelated spell update leaves the inputs intact.
function ns.TrainingChanged(c,event)
    if event=="SKILL_LINES_CHANGED" then
        local current=professions()
        if c.professions.sapperReady~=current.sapperReady then return true end
        for _,name in pairs(professionNames) do
            if c.professions[name]~=current[name] then return true end
        end
    elseif bookSpells[c.class] then
        for key,id in pairs(bookSpells[c.class]) do
            if c[key]~=knowsBook(id) then return true end
        end
    end
end

-- UnitCreatureFamily returns client family IDs. Saved profiles use the
-- WoWSims pet keys so a change of client locale keeps the same attacks.
local petFamilies={
    [1]="Wolf",[2]="Cat",[3]="Spider",[4]="Bear",[5]="Boar",[6]="Crocilisk",
    [7]="CarrionBird",[8]="Crab",[9]="Gorilla",[11]="Raptor",[12]="Tallstrider",
    [20]="Scorpid",[21]="Turtle",[24]="Bat",[25]="Hyena",[26]="BirdOfPrey",
    [27]="WindSerpent",[45]="CoreHound",[50]="Fox",
}
function ns.LiveHunterPet()
    if not UnitExists then return end
    if not UnitExists("pet") then return false end
    if not UnitCreatureFamily then return true end
    local name,id=UnitCreatureFamily("pet")
    if petFamilies[id] then return true,petFamilies[id] end
    if type(name)=="string" and name~="" then
        local lookup=C_CreatureInfo and C_CreatureInfo.GetCreatureFamilyInfo
        if lookup then
            for key,family in pairs(petFamilies) do
                local info=lookup(key)
                if info and info.name==name then return true,family end
            end
        end
        local key=name=="Owl" and "BirdOfPrey" or name=="Crocolisk" and "Crocilisk" or name:gsub(" ","")
        if ns.RotationRanks.HUNTER.families[key] then return true,key end
    end
    return true
end

function ns.ReadSource(forceLive)
    local saved=not forceLive and ns.profiles[ns.db.activeProfile]
    assert(forceLive or not ns.db.activeProfile or saved,"Waiting for character information.")
    local class,model=ns.CurrentModel(forceLive)
    assert(model and (saved and not saved.live or not saved and UnitLevel("player")==60),"Select a supported level 60 loadout.")
    local race
    if saved then race=type(saved.race)=="string" and saved.race or "Unknown"
    else race=assert(ns.LiveRace(),"Waiting for character information.") end
    local c = {class=class,model=model,gear={},talents={},race=race,
        preset=ns.db.preset,mob=ns.db.mob,family=ns.db.family,mounted=ns.db.mounted,areas=ns.db.areas,consumables=ns.db.consumables}
    for i=1,18 do
        if i~=4 then
            local link
            if saved then link=saved.links[i]
            else
                link=GetInventoryItemLink("player",i)
                if not link and GetInventoryItemID and (GetInventoryItemID("player",i) or 0)>0 then
                    error("Waiting for item data for "..names[i]..". Try again.",0)
                end
            end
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
    c.professions=saved and (saved.professions or {}) or professions()
    ns.CopyBookRanks(c,saved)
    if class=="HUNTER" then
        if saved then c.hunterPet,c.hunterPetFamily=saved.hunterPet,saved.hunterPetFamily
        else c.hunterPet,c.hunterPetFamily=ns.LiveHunterPet() end
    end
    ns.ApplyModelOptions(c,saved or ns.db)
    return c
end

-- Use identical class, faction, hand, and paired-slot rules for catalog
-- browsing, link edits, and bag scans. An item can fit up to two positions.
function ns.SlotFilter(c,onlySlot)
    local class=c.class or "PALADIN"
    local canDualWield=class=="ROGUE" or class=="WARRIOR" or class=="HUNTER"
    local restrictions=ns.ItemRestrictions
    local side=restrictions.races[c.race=="Scourge" and "Undead" or c.race]
    local function targetSlots(item)
        if not item then return end
        local targets=item[5]==3 and offhand or slots[item[1]]
        if item[5]==2 and canDualWield then targets=dual end
        if not onlySlot or targets[1]==onlySlot or targets[2]==onlySlot then return targets end
    end
    local function eligible(id,item)
        local targets=targetSlots(item)
        if not targets then return end
        if item[10] and math.floor(item[10]/ns.Classes[class].bit)%2==0 then return end
        -- Forever filters opposite-faction drops by race. Old snapshots
        -- without a known faction should still be able to compare them.
        local faction=restrictions.faction[id]
        if side and faction and faction~=side then
            return nil,nil,"This item is available to the "..faction.." only."
        end
        -- Off-hand weapons require dual wield even if the class can use
        -- their weapon type in the main hand. Frills and shields are exempt.
        if item[5]==3 and item[4]~=5 and item[4]~=7 and not canDualWield then return end
        if item[1]==13 and item[5]~=3 and item[6]<=0 then return end
        if class=="HUNTER" and item[1]==14 and (item[11]>3 or item[6]<=0) then return end
        local group=ns.EquipGroups[id]
        -- Crafted bind-on-pickup gear may predate a profession change.
        local profession=restrictions.profession[id]
        local first,second,warning
        if profession and not (c.professions and c.professions[profession]) then
            warning="Crafting requires "..profession..", which is missing from this loadout."
        end
        for _,slot in ipairs(targets) do
            local other = #targets==2 and c.gear[targets[1]+targets[2]-slot]
            local blocked = slot==17 and c.gear[16] and ns.Items[c.gear[16].id][5]==4
            -- An unmodelled item is not an empty slot. Avoid overstating gains
            -- from replacing it, including a two-hander removing the off hand.
            if c.omitted and (c.omitted[slot] or (slot==17 and c.omitted[16]) or (slot==16 and item[5]==4 and c.omitted[17])) then
                blocked=true
            end
            if other and group and group==ns.EquipGroups[other.id] then blocked=true end
            if (not onlySlot or slot==onlySlot) and not blocked and not (other and other.id==id and item[9]==1) then
                if first then second=slot else first=slot end
            end
        end
        if first then return first,second,warning end
    end
    return eligible,targetSlots
end

function ns.Candidates(c,link,onlySlot,waiting)
    local list,seen = {},{}
    local eligible,targetSlots=ns.SlotFilter(c,onlySlot)
    local function add(slot,g,warning)
        local old=c.gear[slot]
        if link or not old or old.key~=g.key then
            list[#list+1]={gear=g,index=slot,slot=names[slot],link=g.link,warning=warning}
        end
    end
    local function consider(raw)
        local g=ns.Parse(raw)
        if not g or seen[g.key] then return end
        seen[g.key]=true
        local first,second,warning=eligible(g.id,ns.Items[g.id])
        if not first then
            if link and warning then error(warning,0) end
            return
        end
        add(first,g,warning)
        if second then add(second,g,warning) end
    end
    if link then
        consider(link)
        if onlySlot and #list==0 then
            error("Use a supported item that fits "..names[onlySlot].." in this loadout.",0)
        end
        assert(#list>0,"Use a supported item link that fits your loadout.")
    else
        local bags = C_Container or _G
        for bag=0,NUM_BAG_SLOTS or 4 do
            for index=1,bags.GetContainerNumSlots(bag) do
                local raw=bags.GetContainerItemLink(bag,index)
                if not raw and bags.GetContainerItemID then
                    local id=bags.GetContainerItemID(bag,index)
                    if id and targetSlots(ns.Items[id]) then
                        -- The picker can display loaded rows while waiting.
                        -- A sim must never silently omit a possible swap.
                        if waiting then waiting[id]=true
                        else error("Waiting for item data in bag "..bag..". Try again.",0) end
                    end
                end
                consider(raw)
                ns.Checkpoint()
            end
        end
    end
    return list
end
