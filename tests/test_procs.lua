local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Rogue
c.preset,c.consumables,c.areas="raid",true,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function run()
    local s=ns.Build(c)
    local first=ns.Fight(s,42)
    ns.Fight(s,43)
    assert(first==ns.Fight(s,42),"proc state leaked between fights")
    return ns.Run(c,"equipped",{},100,function() end).breakdown
end
local base=run()
for _,name in ipairs({"Instant Poison","Deadly Poison","Garrote","Weapon effects"}) do
    assert(base[name]>0,name)
end
c.bookEvis=true
assert(run().Eviscerate>base.Eviscerate)
c.consumables=false
c.gear[14]=ns.Parse("item:11815")
c.gear[16]=ns.Parse("item:11684")
local procs=run()
assert(not procs["Instant Poison"] and not procs["Deadly Poison"])
assert(procs.Ironfoe>0 and procs["Hand of Justice"]>0)
ns.Items[999998]={13,0,{},9,1,2.4,100,150,0}
c.gear[16]=ns.Parse("item:999998")
assert(run()["Hack and Slash"]>0)
local p={instantSeed=1,deadlySeed=1,deadlyChance=2147483647,expires=-1,tick=1}
assert(ns.PoisonHit(p,0,true)==4)
assert(ns.PoisonHit(p,3,true)==5)
assert(ns.PoisonHit(p,177,true)==1)
assert(ns.PoisonHit(p,179,true)==1)
print("Poison ticks, extra attacks, replay and finisher ranks passed")
