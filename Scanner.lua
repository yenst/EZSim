local _, ns = ...
local slots = {{1},{2},{3},{15},{5},{9},{10},{6},{7},{8},{11,12},{13,14},{16},{18}}
local offhand = {17}
local names = {"Head","Neck","Shoulders","","Chest","Waist","Legs","Feet","Wrists","Hands",
    "Ring 1","Ring 2","Trinket 1","Trinket 2","Back","Main hand","Off hand","Libram"}

function ns.Parse(link)
    if type(link)~="string" then return end
    local id,enchant = link:match("item:(%d+):?(%d*)")
    if not id then return end
    return {id=tonumber(id), enchant=tonumber(enchant) or 0, link=link, key=id..":"..(tonumber(enchant) or 0)}
end

function ns.Snapshot()
    assert(select(2,UnitClass("player"))=="PALADIN" and UnitLevel("player")==60,
        "EZSim supports level 60 Paladins.")
    local c = {gear={},talents={},race=select(2,UnitRace("player")),
        preset=ns.db.preset,undead=ns.db.undead}
    for i=1,18 do
        if i~=4 then
            local item = ns.Parse(GetInventoryItemLink("player",i))
            if item then
                assert(ns.Items[item.id],"Unsupported equipped item in "..names[i].." ("..item.id..")")
                c.gear[i]=item
            end
        end
    end
    for tab=1,GetNumTalentTabs() do
        for index=1,GetNumTalents(tab) do
            local name,_,_,_,rank = GetTalentInfo(tab,index)
            if name and rank and rank>0 then c.talents[name]=rank end
        end
    end
    return c
end

function ns.Candidates(c,link)
    local list,seen = {},{}
    local function consider(raw)
        local g = ns.Parse(raw)
        local item = g and ns.Items[g.id]
        if not item or seen[g.key] then return end
        seen[g.key]=true
        local targets = item[5]==3 and offhand or slots[item[1]]
        for _,slot in ipairs(targets) do
            local old = c.gear[slot]
            local other = #targets==2 and c.gear[targets[1]+targets[2]-slot]
            local blocked = slot==17 and c.gear[16] and ns.Items[c.gear[16].id][5]==4
            if not blocked and not (other and other.id==g.id and item[9]==1)
                and (link or not old or old.key~=g.key) then
                list[#list+1]={gear=g,index=slot,slot=names[slot],link=raw}
            end
        end
    end
    if link then
        consider(link)
        assert(#list>0,"Use a supported Paladin item link that fits your loadout.")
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
