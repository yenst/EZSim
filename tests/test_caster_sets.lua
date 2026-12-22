local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
assert(loadfile("tests/legacy_builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local slots={1,3,5,6,7,8,9,10}
local function trial(model,id,n,pieces)
    local c=ns.Builds[model]
    local gear=c.gear
    c.gear={}
    for slot,g in pairs(gear) do c.gear[slot]=g end
    for i=1,n do
        ns.Items[991000+i]={1,i<=(pieces or n) and id or 0,{},0,0,0,0,0,0}
        c.gear[slots[i]]=ns.Parse("item:"..(991000+i))
    end
    local s=ns.Build(c)
    c.gear=gear
    local actions={}
    for i,name in ipairs(s.sources) do actions[name]=s.actions[i] end
    return actions,s
end
local function check(model,id,n)
    local on,s=trial(model,id,n)
    local off,t=trial(model,0,n)
    assert(ns.Fight(s,42)>0 and ns.Fight(t,42)>0)
    return on,off,s,t
end
local function eq(x,y) assert(math.abs(x-y)<1e-8) end
for _,id in ipairs({345,346,541,547,391,392}) do
    local on,off=check("Warlock",id,(id==391 or id==392) and 3 or 4)
    eq(on.Immolate.lock,off.Immolate.lock-.2)
    eq(on.Immolate.cast,off.Immolate.cast-.2)
end
local a,b=check("Warlock",499,5)
eq(a["Shadow Bolt"].cost,b["Shadow Bolt"].cost*.85)
eq(a.Immolate.amount,b.Immolate.amount*1.05)
a,b=check("Warlock",500,3)
eq(a.Succubus.amount,b.Succubus.amount*1.05)
eq(a["Lash of Pain"].amount,b["Lash of Pain"].amount*1.05)
a,b=check("Warlock",529,4)
eq(a.Corruption.amount,b.Corruption.amount*1.12)
local warlock=ns.Builds.Warlock
local talents=warlock.talents
warlock.talents={Wrack=1}
a,b=check("Warlock",481,5)
eq(a["Death Coil"].cd,b["Death Coil"].cd*.85)
warlock.talents={Incinerate=1}
a,b=check("Warlock",529,4)
eq(a.Corruption.tick,b.Corruption.tick*1.12)
a,b=check("Warlock",499,3)
eq(a.Immolate.tick,b.Immolate.tick*1.05)
warlock.talents=talents
a,b=check("DPS Priest",508,3)
eq(a["Shadow Word: Pain"].amount,b["Shadow Word: Pain"].amount*1.05)
a,b=check("Protection",506,3)
eq(a["Judgement of Fury"].cost,b["Judgement of Fury"].cost-20)
a,b=check("Mage",503,5)
assert(a.Fireball.miss<b.Fireball.miss)
a,b=check("Mage",526,6)
assert(a.Fireball.amount>b.Fireball.amount)
-- Hold the gear slots constant when crossing the two thresholds that
-- cannot change this rotation. Evocation (28763) still has a 420s CD.
local _,frostfire=trial("Mage",526,2)
local _,single=trial("Mage",526,2,1)
assert(frostfire.duration<420)
eq(ns.Fight(frostfire,42),ns.Fight(single,42))
-- Illusionist's two-piece grants spell power. Only Flamestrike gets the
-- five-piece cast time reduction (24491).
local five,full=trial("Mage",482,5)
local _,four=trial("Mage",482,5,4)
local none=trial("Mage",482,5,0)
assert(five.Fireball.amount>none.Fireball.amount and not five.Flamestrike)
eq(ns.Fight(full,42),ns.Fight(four,42))
a,b=check("Elemental",501,3)
assert(a["Lightning Bolt"].amount>b["Lightning Bolt"].amount)
local _,_,s,t=check("Elemental",527,4)
assert(s.start>t.start and s.regen>t.regen)
print("Caster PvP, raid and dungeon set effects passed")
