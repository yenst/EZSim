local ns=dofile("tests/load.lua")
for _,name in ipairs({"builds","demo_fire_build","demo_shadow_build","destruction_build"}) do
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
for _,c in ipairs({demo,prepare(ns.DemoShadowBuild)}) do
    local fire=c==demo
    local rotation=fire and "demoFire" or "demoShadow"
    local autoPet,autoSac=ns.WarlockOptions(c,rotation)
    assert(autoPet==(fire and "Imp" or "Succubus"))
    assert(autoSac==(fire and "Succubus" or "Imp"))
    -- A sacrificed or absent pet leaves the target aura intact. Its
    -- refresh cannot starve the DoTs, and the aura deals no damage alone.
    c.demon="None"
    for _,sacrifice in ipairs({"Auto","None"}) do
        c.sacrifice=sacrifice
        local damage=check(c,rotation,rotation)
        assert(damage["Searing Pain"] and damage.Corruption and damage["Bane of Agony"])
        assert(damage[fire and "Immolate" or "Shadow Bolt"])
        assert(not damage["Demonic Brand"] and not damage.Firebolt and not damage.Succubus)
        local state=ns.Build(c)
        assert(state.brandMax==6 and not state.brandIndex)
    end
    c.demon,c.sacrifice,c.talents["Demonic Pact"]="Auto",autoSac,0
    local pet,sac=ns.WarlockOptions(c,rotation)
    assert(pet=="None" and sac==autoSac and check(c,rotation,rotation).Corruption)
end
local lock=prepare(ns.DestructionBuild)
local active=check(lock,"destro","destro")
assert(active.Incinerate and active.Succubus and active["Lash of Pain"])
local base=ns.Build(lock).destro
lock.talents["Demonic Sacrifice"]=1
for _,choice in ipairs({"auto","destro"}) do
    local damage=check(lock,choice,"destro")
    assert(damage.Incinerate and not damage.Succubus and not damage["Lash of Pain"])
    local _,_,tip=ns.RotationLabel(lock)
    assert(tip:find("Sacrifices"))
    local sac=ns.Build(lock).destro
    for _,key in ipairs({"open","imm","conflag","pain","filler"}) do
        assert(math.abs(sac[key].amount/base[key].amount-1.15)<1e-8,key)
    end
    assert(math.abs(sac.imm.tick/base.imm.tick-1.15)<1e-8)
    for _,key in ipairs({"doom","agony","burn","corr"}) do
        assert(sac[key].amount==base[key].amount and sac[key].tick==base[key].tick,key)
    end
end
local pet=check(lock,"destroPet","destro")
assert(pet.Succubus and pet["Lash of Pain"] and pet.Incinerate==active.Incinerate)
local function actions(rotation)
    lock.rotation=rotation
    local s=ns.Build(lock)
    local result={}
    for i,d in ipairs(s.actions) do result[s.sources[i]]=d end
    return result
end
local function ratio(a,b,k) assert(math.abs(a.amount/b.amount-k)<1e-8) end
local t=lock.talents
local normal,sac=actions("destroPet"),actions("destro")
t["Improved Sayaad"],t["Soul Link"],t["Master Demonologist"]=3,1,5
local buff=actions("destroPet")
ratio(buff.Succubus,normal.Succubus,1.03)
ratio(buff["Lash of Pain"],normal["Lash of Pain"],1.3*1.03*1.1)
ratio(buff.Incinerate,normal.Incinerate,1.03)
ratio(buff.Corruption,normal.Corruption,1.03*1.1)
t["Demonic Knowledge"]=3
local knowledge=actions("destroPet")
assert(knowledge.Incinerate.amount>buff.Incinerate.amount)
assert(knowledge["Lash of Pain"].amount>buff["Lash of Pain"].amount)
local alone=actions("destro")
ratio(alone.Incinerate,sac.Incinerate,1)
ratio(alone.Corruption,sac.Corruption,1)
local sm=actions("smRuin")
assert(not sm.Succubus)
t["Demonic Pact"]=1
local pact=actions("smRuin")
assert(pact.Succubus and pact["Shadow Bolt"].amount>sm["Shadow Bolt"].amount)
t["Demonic Sacrifice"]=0
local noSac=actions("smRuin")
ratio(pact["Shadow Bolt"],noSac["Shadow Bolt"],1.15)
ratio(pact.Immolate,noSac.Immolate,1)
lock.soulShards=0
lock.demon="Imp"
local empty=check(lock,"destro","destro")
assert(empty.Firebolt and not empty.Succubus and not empty.Shadowburn and not empty["Soul Fire"])
lock.soulShards=1
local one=check(lock,"destro","destro")
assert(one["Soul Fire"] and not one.Shadowburn)
lock.soulShards=2
local limited=ns.Build(lock)
limited.destro.keep=0
ns.Fight(limited,42)
assert(limited.destro.shards==0)
limited.destro.keep=1
limited.destro.burn.miss=0
ns.Fight(limited,42)
assert(limited.destro.shards==1)
t["Demonic Sacrifice"]=1
lock.sacrifice="Imp"
local petName,sacName=ns.WarlockOptions(lock,"destro")
assert(petName=="Imp" and sacName=="None")
lock.sacrifice="Succubus"
petName,sacName=ns.WarlockOptions(lock,"destro")
assert(petName=="Imp" and sacName=="Succubus")
t["Demonic Pact"]=0
assert(ns.WarlockOptions(lock,"destro")=="None")
for _,name in ipairs({"Felhunter","Voidwalker"}) do
    lock.demon,lock.sacrifice=name,"None"
    local damage=check(lock,"destro","destro")
    assert(damage[name] and not damage.Firebolt and not damage["Lash of Pain"])
    lock.sacrifice=name
    local build=ns.Build(lock)
    assert(not build.petSpell and (build.felEnergy or 0)==(name=="Voidwalker" and build.pool*.02 or 0))
    assert(ns.Fight(build,42)>0)
end
assert(check(prepare(ns.Builds.Warlock),"wrack","wrack").Wrack)
print("Mage and Warlock rotation overrides, talent fallback, totals and replay passed")
