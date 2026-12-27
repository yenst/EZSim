local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Hunter
c.preset,c.consumables,c.areas="raid",true,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function simulate(mode)
    c.rotation=mode
    local s=ns.Build(c)
    local first=ns.Fight(s,42)
    ns.Fight(s,43)
    assert(first>0 and first==ns.Fight(s,42))
    local byName={}
    for i,d in ipairs(s.actions) do byName[s.sources[i]]=d end
    return byName,first
end
local _,default=simulate(nil)
local _,auto=simulate("auto")
local max,dps=simulate("max")
c.talents["Trueshot Aura"]=0
local noAura=simulate("max")
assert(noAura.Melee.amount==max.Melee.amount and noAura["Auto Shot"].amount<max["Auto Shot"].amount)
c.talents["Trueshot Aura"]=1
assert(default==auto and auto==dps)
assert(max["Multi-Shot"].sharedShot==max["Aimed Shot"] and max["Multi-Shot"].raptor==max["Raptor Strike"])
local normal=simulate("normal")
assert(normal.Melee and normal["Aimed Shot"] and not normal["Multi-Shot"])
local clean=simulate("clean")
assert(clean.Melee and clean["Multi-Shot"] and not clean["Aimed Shot"])
local turret=simulate("turret")
assert(not turret.Melee and not turret["Raptor Strike"] and turret["Sniper Shot"] and turret["Aimed Shot"])
assert(turret["Auto Shot"].cd<max["Auto Shot"].cd)
assert(ns.Fight(ns.Build(c,16,ns.Parse("item:7717")),42)>0)
local multi=simulate("multi")
assert(multi["Multi-Shot"] and not multi["Aimed Shot"] and not multi.Melee)
assert(not simulate("hawks")["Summon Hawk"])
c.talents["Summon Hawk"]=1
local hawks=simulate("hawks")
assert(hawks["Summon Hawk"].sequenceArcane==hawks["Arcane Shot"])
local report=ns.Run(c,"equipped",{},100,function() end)
assert(report.breakdown["Summon Hawk"]>0 and report.breakdown["Arcane Shot"]>0)
c.talents["Strider Kick"],c.talents["Expose Prey"]=1,2
local melee=simulate("melee")
assert(melee.Melee and melee["Wing Clip"] and melee["Immolation Trap"] and melee["Strider Kick"] and melee["Mongoose Bite"])
assert(melee["Auto Shot"].cd>180 and not melee["Aimed Shot"])
local function close(a,b) assert(math.abs(a-b)<1e-8) end
c.talents["Savage Strikes"]=2
c.talents["Predator's Edge"]=5
local savage=simulate("melee")
for _,name in ipairs({"Raptor Strike","Mongoose Bite","Strider Kick","Wing Clip"}) do
    close(savage[name].crit-melee[name].crit,.04)
    close(savage[name].bonus-melee[name].bonus,name=="Raptor Strike" and .69 or .30)
end
close(savage.Melee.crit,melee.Melee.crit)
close(simulate("max")["Raptor Strike"].crit-max["Raptor Strike"].crit,.04)
c.talents["Focused Fire"]=2
close(simulate("hawks")["Summon Hawk"].amount,hawks["Summon Hawk"].amount)
c.talents["Lone Wolf"],c.talents["Focused Fire"]=0,0
local pet=simulate("turret")
c.talents["Focused Fire"],c.talents["Unleashed Fury"]=2,5
local boosted=simulate("turret")
close(boosted.Pet.amount,pet.Pet.amount*1.15*1.02)
close(boosted["Auto Shot"].amount,pet["Auto Shot"].amount*1.02)
-- Track the target is active for every creature type except Mechanical.
for mob=1,8 do
    c.mob=mob
    local tracked=simulate("turret")
    close(tracked["Auto Shot"].amount,boosted["Auto Shot"].amount*(mob==7 and 1 or 1.05))
    close(tracked.Pet.amount,boosted.Pet.amount)
end
c.mob,c.talents["Improved Tracking"]=0,0
-- EV-0336: pets take their share of attack power against a creature type.
local trinket=c.gear[13]
c.gear[13]=ns.Parse("item:10659") -- 21 attack power against Demons
for mode,name in pairs({turret="Pet",hawks="Summon Hawk"}) do
    local ordinary=simulate(mode)[name].amount
    c.mob=2
    assert(simulate(mode)[name].amount>ordinary)
    c.mob=0
end
c.gear[13]=trinket
-- EV-0302. The guardian keeps quiver speed, while the tamed pet also
-- inherits haste rating and the owner's separate melee speed multiplier.
local function speed(enchant)
    c.gear[13].enchant=enchant
    return simulate("hawks")
end
local plain=speed(0)
ns.Enchants[999999]={[19]=100}
local rating=speed(999999)
close(rating.Pet.cd,plain.Pet.cd/1.1)
close(rating["Auto Shot"].cd,plain["Auto Shot"].cd/1.1)
close(rating["Summon Hawk"].amount,plain["Summon Hawk"].amount)
ns.Enchants[999999][60]=3
local mixed=speed(999999)
close(mixed.Pet.cd,rating.Pet.cd/1.03)
close(mixed["Auto Shot"].cd,rating["Auto Shot"].cd)
close(mixed["Summon Hawk"].amount,plain["Summon Hawk"].amount)
local ranged=speed(931)
close(ranged.Pet.cd,plain.Pet.cd/1.01)
close(ranged["Auto Shot"].cd,plain["Auto Shot"].cd/1.01)
assert(ns.Enchants[2543][61]==1)
print("Hunter rotation presets, weapon swaps and paired replay passed")
