local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)

-- Check the grid and the definition IDs used by the live scanner. Links are
-- local to one tree, including horizontal links between talents on a row.
local ids={}
for class,data in pairs(ns.Classes) do
    local layout=assert(ns.TalentLayout[class])
    assert(#layout==3)
    ids[class]={}
    for _,tree in ipairs(layout) do
        local nodes,last={},-1
        for _,n in ipairs(tree.nodes) do
            local name=assert(data.names[n.id])
            assert(data.trees[name]==tree.name and not ids[class][name])
            assert(n.row>=0 and n.row<=6 and n.col>=0 and n.col<=3)
            assert(n.row*4+n.col>last and n.spell>0 and n.cap>0)
            assert((ns.EditTalent(class,{},n.id,1)~=nil)==(n.row==0 and not n.requires))
            nodes[n.id],ids[class][name],last=n,n.id,n.row*4+n.col
        end
        for _,n in ipairs(tree.nodes) do
            if n.requires then assert(nodes[n.requires].row<=n.row) end
        end
    end
    for id,name in pairs(data.names) do assert(ids[class][name]==id) end
end

-- Rebuild the reference profiles one point at a time, then refund in reverse.
local function replay(class,expected)
    local ranks,history={},{}
    for _,tree in ipairs(ns.TalentLayout[class]) do
        for _,node in ipairs(tree.nodes) do
            local name=ns.Classes[class].names[node.id]
            for rank=1,expected[name] or 0 do
                local old=ranks
                ranks=assert(ns.EditTalent(class,old,node.id,1))
                assert(old~=ranks and (old[name] or 0)==rank-1 and ranks[name]==rank)
                history[#history+1]=node.id
            end
        end
    end
    local split,total=ns.TalentTotals(class,ranks)
    assert(total==51 and split[1]+split[2]+split[3]==total)
    for i=#history,1,-1 do ranks=assert(ns.EditTalent(class,ranks,history[i],-1)) end
    assert(not next(ranks))
    return split
end
for _,c in pairs(ns.Builds) do replay(c.class,c.talents) end
for _,c in pairs(ns.Fixtures) do replay("PALADIN",c.talents) end

local prot={
    Redoubt=5,Precision=3,["Sacred Duty"]=2,["Templar's Bulwark"]=1,["Shield Specialization"]=2,
    Toughness=3,["Swift Judgement"]=1,["Improved Righteous Fury"]=3,Anticipation=5,
    ["Holy Shield"]=1,Reckoning=5,["Iron Creed"]=3,Shieldsworn=1,
    Deflection=5,["Improved Judgement"]=2,["Sanctified Judgement"]=3,Vindication=3,
    ["Pursuit of Justice"]=2,["Sacred Arbiter"]=1,
}
assert(table.concat(replay("PALADIN",prot),"/")=="0/35/16")
local function edit(ranks,name,delta)
    return ns.EditTalent("PALADIN",ranks,ids.PALADIN[name],delta)
end
local function reject(ranks,name,delta,reason)
    local old=ranks[name]
    local result,err=edit(ranks,name,delta)
    assert(not result and err:find(reason,1,true) and ranks[name]==old,err)
end
reject(prot,"Divine Strength",1,"51")
reject(prot,"Deflection",-1,"earlier")
reject(prot,"Holy Shield",-1,"Shieldsworn")
reject(prot,"Redoubt",1,"5")
reject(prot,"Spiritual Focus",-1,"refund")
reject({["Old talent"]=51},"Divine Strength",1,"51")
assert(not ns.EditTalent("MAGE",{},ids.PALADIN.Redoubt,1))
assert(not edit({},"Redoubt",.5))

-- Ten points above the third row are insufficient with a partial prerequisite.
local holy={["Divine Strength"]=5,["Improved Seals"]=4,Reverence=1}
reject(holy,"Illumination",1,"Reverence")
holy=assert(edit(holy,"Reverence",1))
holy=assert(edit(holy,"Illumination",1))
reject(holy,"Reverence",-1,"Illumination")
local shock=assert(edit(ns.Fixtures.holy_shock.talents,"Champion of the Light",-1))
shock=assert(edit(shock,"Boundless Light",1))
reject(shock,"Holy Shock",-1,"Boundless Light")
print("Talent trees, point caps, prerequisites and reversible sim-only edits passed")
