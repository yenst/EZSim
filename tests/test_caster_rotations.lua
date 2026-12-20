local ns=dofile("tests/load.lua")
for _,name in ipairs({"builds","demo_fire_build","destruction_build","wrack_build"}) do
    assert(loadfile("tests/"..name..".lua"))("EZSim",ns)
end
local function prepare(c)
    c.preset,c.consumables,c.areas="raid",true,{}
    for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    return c
end
local function check(c,choice,expected)
    c.rotation=choice
    assert(ns.CasterRotation(c)==expected,choice)
    local s=ns.Build(c)
    local totals,damage={},0
    for i=1,20 do damage=damage+ns.Fight(s,104729*i,totals) end
    local first=ns.Fight(s,42)
    ns.Fight(s,43)
    assert(first>0 and first==ns.Fight(s,42),choice)
    local byName,sum={},0
    for i,name in ipairs(s.sources) do
        sum=sum+(totals[i] or 0)
        if (totals[i] or 0)>0 then byName[name]=totals[i] end
    end
    assert(math.abs(sum-damage)<1e-6,choice)
    return byName
end

local mage=prepare(ns.Builds.Mage)
assert(check(mage,"auto","fire").Fireball)
assert(check(mage,"fire","fire").Fireball)
local ffb=check(mage,"ffb","ffb")
assert(ffb["Frostfire Bolt"] and ffb.Scorch and not ffb.Fireball)
mage.talents["Arcane Wrath"]=1
local hybrid=check(mage,"arcaneFire","arcaneFire")
assert(hybrid["Arcane Wrath"] and hybrid.Scorch and not hybrid.Fireball)
local arcane=check(mage,"arcane","arcane")
assert(arcane["Arcane Missiles"] and arcane["Arcane Wrath"])
assert(not check(mage,"frost","frost")["Ice Lance"])
mage.talents["Ice Lance"],mage.talents["Fingers of Frost"]=1,2
local frost=check(mage,"frost","frost")
assert(frost.Frostbolt and frost["Ice Lance"])

local demo=prepare(ns.DemoFireBuild)
assert(check(demo,"demoShadow","demoShadow")["Lash of Pain"])
assert(ns.ConsumeModel(demo)=="Warlock")
assert(check(demo,"demoFire","demoFire").Firebolt)
assert(ns.ConsumeModel(demo)=="Destruction")
assert(check(demo,"smRuin","smRuin")["Shadow Bolt"])
assert(check(demo,"wrack","demoFire").Firebolt)
assert(check(prepare(ns.DestructionBuild),"destro","destro").Incinerate)
assert(check(prepare(ns.WrackBuild),"wrack","wrack").Wrack)
print("Mage and Warlock rotation overrides, talent fallback, totals and replay passed")
