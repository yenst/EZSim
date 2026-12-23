local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local function check(model,id,mob,slot)
    local c=ns.Builds[model]
    c.mob=mob or 0
    local s=ns.Build(c,slot or 18,ns.Parse("item:"..id))
    local a={}
    for i,d in ipairs(s.actions) do a[s.sources[i]]=d end
    assert(ns.Fight(s,123456)>0)
    return a,s
end
local dream,cat=check("Feral Cat",220606)
local court,plain=check("Feral Cat",278460)
ns.Builds["Feral Cat"].talents["Savage Fury"]=0
local untrained=check("Feral Cat",278460)
assert(math.abs(court.Shred.amount/untrained.Shred.amount-1.10)<1e-8)
ns.Builds["Feral Cat"].talents["Savage Fury"]=2
assert(dream.Rip.dot==14 and court.Rip.dot==12)
assert(math.abs(dream.Rip.amount/7-court.Rip.amount/6)<1e-8)
local delta=0
for i=1,100 do
    local seed=104729*i+7919
    delta=delta+ns.Fight(cat,seed)-ns.Fight(plain,seed)
end
assert(delta>0,"Idol of the Dream must beat a caster-only idol on Cat")
assert(check("Feral Cat",22397).Rake.cost==court.Rake.cost-2)
local demon=check("Feral Cat",278969,2)
local normalCat,withIdol=check("Feral Cat",278969)
assert(normalCat.Rake.dot==9 and normalCat.Shred.rake==normalCat.Rake)
assert(demon.Rake.extension==3 and normalCat.Rake.extension==1)
assert(not court.Shred.rake)
local rake={dot=9,ready=9,applied=0,tickDamage=42,extension=3}
assert(ns.ExtendRake(rake,1,180)==42 and rake.ready==10)
assert(ns.ExtendRake(rake,3,180)==0 and rake.ready==12)
assert(ns.ExtendRake(rake,12,180)==0 and rake.ready==12)
rake.ready=9
assert(ns.ExtendRake(rake,1,10)==42 and rake.ready==10)
assert(ns.ExtendRake(rake,2,10)==-42 and rake.ready==11)
local seed=123456
local first=ns.Fight(withIdol,seed)
assert(first==ns.Fight(withIdol,seed))
-- In the first six seconds the opening Rake gets four landed Shreds or
-- none. Only the original first two ticks fit before this fight ends.
for _,d in ipairs(withIdol.actions) do d.miss,d.crit=0,0 end
ns.PrepareActions(withIdol,6)
local hits,misses={},{}
ns.Fight(withIdol,seed,hits)
assert(normalCat.Rake.ready>9)
normalCat.Shred.miss=1
ns.Fight(withIdol,seed,misses)
assert(normalCat.Rake.ready==9 and hits[normalCat.Rake.index]==misses[normalCat.Rake.index])
assert(check("Feral Bear",23198).Maul.cost==check("Feral Bear",278460).Maul.cost-2)
assert(check("Balance",278460,1)["Insect Swarm"].dot>check("Balance",278460)["Insect Swarm"].dot)
assert(check("Balance",249441).Wrath.cost<check("Balance",23197).Wrath.cost)
assert(check("Elemental",228176)["Lightning Bolt"].crit>check("Elemental",22395)["Lightning Bolt"].crit)
assert(check("Enhancement",278440,8).Stormstrike.cd<check("Enhancement",278440).Stormstrike.cd)
assert(check("Enhancement",272433)["Flame Shock"].dot==check("Enhancement",22395)["Flame Shock"].dot+3)
assert(check("Protection",272434)["Swift Judgement"].cd==50)
assert(check("Protection",249442)["Seal of Fury"].cost==190)
assert(check("Hunter",16403,0,10)["Arcane Shot"].cost<check("Hunter",272495,0,10)["Arcane Shot"].cost)
print("Class relics, glove effects, DoT extensions and real Cat downgrade passed")
local ferocity,reduced=check("Feral Cat",22397)
assert(ferocity["Ferocious Bite"].rip==ferocity.Rip)
assert(ferocity["Ferocious Bite"].need==65)
local loss=0
for i=1,200 do
    local seed=104729*i+7919
    loss=loss+ns.Fight(cat,seed)-ns.Fight(reduced,seed)
end
assert(loss>0,"Rake savings should not offset losing the seventh Rip tick")

for _,id in ipairs({16463,16571,22862,23279}) do
    local s={classGloves=ns.Relics[id],actions={{amount=100}},sources={"Multi-Shot"}}
    ns.RelicActions(s,{})
    assert(s.actions[1].amount==104)
end
local mana=check("Hunter",22194,0,10)
assert(mana["Auto Shot"].returnPower==8 and not mana["Auto Shot"].simple)
assert(not check("Feral Cat",22194,0,10).White.returnPower)
local cheap=check("Elemental",263412)
local normal=check("Elemental",228176)
assert(cheap["Lightning Bolt"].cost<normal["Lightning Bolt"].cost)
assert(cheap["Lightning Bolt"].lowCost<normal["Lightning Bolt"].lowCost)
assert(cheap["Flame Shock"].cost<normal["Flame Shock"].cost)
assert(cheap["Chain Lightning"].cost==normal["Chain Lightning"].cost)

local profile=ns.Builds["Feral Cat"]
local trained,base=check("Feral Cat",220606)
local _,discount=check("Feral Cat",263411)
assert(base.shiftCost==684 and discount.shiftCost==644)
profile.talents["Natural Shapeshifter"]=3
local _,talented=check("Feral Cat",263411)
assert(talented.shiftCost==450)
profile.talents["Natural Shapeshifter"]=nil
assert(trained.White.omen==2/60 and not trained.White.focus and trained.Shred.focus)
assert(trained["Ferocious Bite"].keepEnergy)
profile.bookBite=true
local learned=check("Feral Cat",220606)
assert(learned["Ferocious Bite"].amount>trained["Ferocious Bite"].amount)
profile.bookBite=nil
local totals={}
for i=1,100 do ns.Fight(base,i*104729+7919,totals) end
-- Go's 180s reference has 11 shifts unbuffed and about 22 with raid support.
assert(totals.shifts>=950 and totals.shifts<=1200 and totals.innervates>0)
profile.preset="raid"
local _,supported=check("Feral Cat",220606)
totals={}
for i=1,100 do ns.Fight(supported,i*104729+7919,totals) end
assert(totals.shifts>=1950 and totals.shifts<=2300)
print("Cat mana, shifts, Clearcasting and Ferocious Bite ranks passed")
