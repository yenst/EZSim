local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local hunter=ns.Builds.Hunter
hunter.preset,hunter.consumables,hunter.areas="self",false,{}
for slot,g in pairs(hunter.gear) do hunter.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local old=ns.Build(hunter)
local new=ns.Build(hunter,10,ns.Parse("item:275619"))
assert(old.setCounts[143]==2 and new.setCounts[143]==1)
assert(ns.Sets[143][2][2][52]==2 and ns.Sets[143][2][2][53]==2)
local delta=0
for i=1,100 do
    local seed=104729*i+7919
    delta=delta+ns.Fight(new,seed)-ns.Fight(old,seed)
end
assert(delta<0,"Losing Devilsaur hit should cost DPS")
local c=ns.Profile(false,"self")
for _,id in ipairs({421,442,444}) do
    local key=ns.Sets[id][3]
    local n=id==442 and 2 or 3
    for i=1,n do
        ns.Items[999900+i]={1,id,{},0,0,0,0,0,0}
        c.gear[i]=ns.Parse("item:"..(999900+i))
    end
    local name=ns.Sets[id][1].." "..n.."pc"
    c.professions=nil
    assert(not ns.Build(c).bonuses[name])
    c.professions={[key]=true}
    assert(ns.Build(c).bonuses[name])
end
assert(ns.Procs[12791][1][7]==98 and ns.Procs[17705][1][8]==1)
assert(ns.Procs[12798][1][6][20]==165)
print("Devilsaur swap, profession gates and weapon effects passed")
