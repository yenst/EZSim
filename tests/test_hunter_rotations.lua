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
-- Efficiency discounts attacks, not Mark or Rapid Fire. The pre-pull
-- Mark expires 98 seconds into combat and its refresh uses one global.
local mark,fire=max["Hunter's Mark"],max["Rapid Fire"]
assert(mark.cost==60 and mark.opener==98 and mark.cd==120 and not mark.passive and not mark.visit)
assert(fire.cost==100 and fire.opener==5 and fire.passive)
assert(mark.ready>180 and fire.ready>180 and mark.amount==0 and fire.amount==0)
c.bookHawk=true
local bookHawk=simulate("max")
assert(bookHawk["Auto Shot"].amount>max["Auto Shot"].amount and bookHawk.Melee.amount==max.Melee.amount)
local beast=simulate("melee")
do
    -- The Go APL still walks out without Strider Kick. The first
    -- Sting travels 25 yards before triggering its 15-second DoT.
    local h=beast["Wing Clip"].visit
    assert(h.melee and not h.kick)
    h.sting.ready=h.sting.cd
    ns.HunterMove(h,h.sting,0,1.5)
    assert(h.sting.ready==h.sting.cd+25/40)
    assert(ns.HunterReady(h.clip,15.5,h.reserve+1)==15.5)
    assert(ns.HunterReady(h.clip,15.75,h.reserve+1)>180)
    assert(ns.HunterReady(h.sting,h.sting.ready,h.reserve+1)==h.sting.ready)
    assert(ns.HunterReady(h.clip,15.75,h.reserve)==15.75)
    assert(ns.HunterReady(h.sting,h.sting.ready,h.reserve)>180)
    assert(not ns.HunterSwing(h,15.5,h.reserve+1))
    local shot=15.5+h.reload
    assert(h.rangedAt==shot)
    assert(ns.HunterSwing(h,15.75,h.reserve+1)>h.sting.ready and h.rangedAt==shot)
    local at=h.sting.ready
    h.sting.ready=at+h.sting.cd
    ns.HunterMove(h,h.sting,at,at+1.5)
    assert(h.auto.ready==shot and h.arrival>h.shot and h.shot>shot)
end
c.bookHawk=nil
assert(simulate("melee")["Auto Shot"].amount==beast["Auto Shot"].amount)
-- Each Serpent Sting rank uses its own mana cost and five ticks.
c.bookSting=true
local sting=simulate("max")["Serpent Sting"]
c.bookSting=nil
local trainer=max["Serpent Sting"]
assert(math.abs(sting.cost/trainer.cost-250/230)<1e-8)
assert(sting.amount>trainer.amount and sting.dot==15 and trainer.dot==15)
c.talents["Trueshot Aura"]=0
local noAura=simulate("max")
assert(noAura.Melee.amount==max.Melee.amount and noAura["Auto Shot"].amount==max["Auto Shot"].amount)
assert(ns.Build(c,nil,nil,"trueshot").actions[1].amount<noAura["Auto Shot"].amount)
c.preset="self"
local solo=simulate("max")
c.talents["Trueshot Aura"]=1
local own=simulate("max")
assert(own.Melee.amount==solo.Melee.amount and own["Auto Shot"].amount>solo["Auto Shot"].amount)
c.preset="raid"
assert(ns.Build(c,nil,nil,"trueshot").actions[1].amount==max["Auto Shot"].amount)
assert(default==auto and auto==dps)
assert(max["Multi-Shot"].sharedShot==max["Aimed Shot"] and max["Multi-Shot"].raptor==max["Raptor Strike"])
local normal=simulate("normal")
assert(normal.Melee and normal["Aimed Shot"] and not normal["Multi-Shot"])
assert(normal["Rapid Fire"].opener==0)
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
do
    c.rotation="max"
    local withoutMight=ns.Build(c,nil,nil,"might").hunter
    close(withoutMight.auto.amount,max["Auto Shot"].amount)
    assert(withoutMight.main.amount<max.Melee.amount)
    -- Keep Arthas' flat damage out of the spell multiplier comparison.
    local trained=ns.Build(c,nil,nil,"arthas").hunter
    c.talents["Ranged Weapon Specialization"]=0
    local plain=ns.Build(c,nil,nil,"arthas").hunter
    for _,key in ipairs({"auto","aimed","multi","sting","arcane"}) do
        close(trained[key].amount,plain[key].amount*1.05)
    end
    close(trained.main.amount,plain.main.amount)
    close(trained.auto.ppmDamage,plain.auto.ppmDamage)
    c.talents["Ranged Weapon Specialization"]=5
    -- Flame Lash (22321) receives Lone Wolf on melee hits and shots.
    c.talents["Lone Wolf"]=0
    local without=ns.Build(c).hunter
    close(trained.auto.ppmDamage,without.auto.ppmDamage*1.15)
    close(trained.main.ppmDamage,without.main.ppmDamage*1.15)
    c.talents["Lone Wolf"]=1
    -- Only the two shared-cooldown shots are available. Raptor's
    -- readiness is checked now, before the shot's 0.5s delay.
    local function selectsMulti(raptor)
        local s=ns.Build(c)
        local h,totals=s.hunter,{}
        for _,d in ipairs(s.actions) do d.start=181 end
        h.aimed.start,h.multi.start,h.raptor.start=.5,.5,raptor
        h.aimed.visit,h.multi.visit=nil,nil
        h.aimed.miss,h.multi.miss=0,0
        s.duration=3
        ns.Fight(s,42,totals)
        assert(totals[h.multi.index] or totals[h.aimed.index])
        return totals[h.multi.index]
    end
    assert(selectsMulti(.4) and not selectsMulti(.401))
end
-- The weave presets can spend melee globals, including on an Expose
-- Prey proc. Both efficiency discounts apply to strikes, only one to traps.
assert(max["Immolation Trap"] and max["Wing Clip"] and not turret["Immolation Trap"])
c.talents["Resourcefulness"],c.talents["Lacerating Strikes"],c.talents.Surefooted=2,1,3
local survival=simulate("max")
close(survival["Raptor Strike"].cost,100*.85*.4)
close(survival["Mongoose Bite"].cost,65*.85*.4)
close(survival["Immolation Trap"].cost,245*.4)
close(survival["Auto Shot"].miss,math.max(0,max["Auto Shot"].miss-.03))
close(survival["Immolation Trap"].miss,max["Immolation Trap"].miss-.03)
local h=ns.Build(c).hunter
assert(h.ticks==7 and h.interval==3 and h.resource==1 and h.rapid==.5)
h.applied,h.tick=0,0
assert(ns.HunterBleed(h,0,700,nil,180)==0)
-- The replacement at 5.99s keeps just the three-second tick of the first Bite.
close(ns.HunterBleed(h,5.99,350,nil,180),40*(1+h.bleedCrit))
close(ns.HunterBleed(h,180,0,nil,180),140*(1+h.bleedCrit))
local hits=ns.Run(c,"equipped",{},100,function() end).breakdown
assert(hits["Mongoose Bite"]>0 and hits["Strider Kick"]>0 and hits["Lacerating Strikes"]>0)
c.talents["Resourcefulness"],c.talents["Lacerating Strikes"],c.talents.Surefooted=nil,nil,nil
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
c.hunterPet=false
assert(not simulate("max").Pet)
c.talents["Sniper Shot"]=0
assert(simulate("max")["Aimed Shot"] and not simulate("turret")["Sniper Shot"])
c.talents["Sniper Shot"],c.hunterPet=1,true
-- Isolate damage multipliers from the raid's flat per-hit Gift of Arthas.
c.preset="self"
local race=c.race
c.race="Orc"
local command=simulate("hawks")
-- Keep the same base stats when comparing the racial damage multipliers.
ns.RaceStats.TESTORC,c.race=ns.RaceStats.ORC,"TestOrc"
local peer=simulate("hawks")
close(command.Pet.amount,peer.Pet.amount*1.05)
-- The hawk inherits Blood Fury's temporary AP but no Command multiplier.
assert(command["Summon Hawk"].amount>peer["Summon Hawk"].amount)
assert(command["Summon Hawk"].amount<peer["Summon Hawk"].amount*(1+.1*30/180))
assert(command["Summon Hawk"].guardianShare>0 and command["Summon Hawk"].guardianShare<1)
ns.RaceStats.TESTORC,c.race=nil,race
local pet=simulate("turret")
c.talents["Focused Fire"],c.talents["Unleashed Fury"]=2,5
local boosted=simulate("turret")
close(boosted.Pet.amount,pet.Pet.amount*1.15*1.02)
close(boosted["Auto Shot"].amount,pet["Auto Shot"].amount*1.02)
do
    c.hunterPetFamily="Cat"
    close(simulate("turret").Pet.amount,boosted.Pet.amount)
    c.hunterPetFamily="Turtle"
    assert(simulate("turret").Pet.amount<boosted.Pet.amount)
    c.hunterPetFamily="Unknown"
    close(simulate("turret").Pet.amount,boosted.Pet.amount)
    c.hunterPetFamily=nil
    c.talents.Ferocity,c.talents.Frenzy,c.talents["Bestial Discipline"],c.talents["Bestial Wrath"]=5,5,2,1
    local bm=simulate("turret")
    assert(bm.Pet.amount>boosted.Pet.amount and bm.Pet.petWrath==1.5 and bm["Bestial Wrath"].cost==206)
    c.hunterPet=false
    assert(not simulate("turret")["Bestial Wrath"])
    c.hunterPet=true
    c.talents.Ferocity,c.talents.Frenzy,c.talents["Bestial Discipline"],c.talents["Bestial Wrath"]=nil,nil,nil,nil
end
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
c.preset="raid"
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

-- A one-hand sword and a dagger. Felstriker has no passive stats, so
-- changing hands isolates the white hit table and the per-hand bonuses.
c.talents={["Efficiency"]=5,["Strider Kick"]=1,["Summon Hawk"]=1}
c.gear[16],c.gear[17]=ns.Parse("item:13036"),nil
c.professions={Engineering=true}
local single=simulate("melee")
c.gear[17]=ns.Parse("item:12590")
c.hunterPet=true
local dual=simulate("melee")
local off=dual["Off hand"]
assert(off.offhand and not off.wind and not off.queue and off.glance==.4)
close(off.opener,dual.Melee.opener+off.cd/2)
close(off.miss,dual.Melee.miss)
assert(off.miss>single.Melee.miss)
for _,name in ipairs({"Auto Shot","Raptor Strike","Strider Kick","Wing Clip","Windfury"}) do
    close(dual[name].miss,single[name].miss)
end
assert(dual.Melee.queue==dual["Raptor Strike"])
c.hunterPet=false
local alone=simulate("melee")
assert(dual.Pet and not alone.Pet)
for _,field in ipairs({"amount","miss","cd","opener"}) do
    close(alone["Off hand"][field],off[field])
end
c.hunterPet=true
-- Compare before the raid's flat per-hit Gift of Arthas bonus.
local base=ns.Build(c,nil,nil,"arthas").hunter.off.amount
c.talents["Predator's Edge"]=5
local edge=simulate("melee")
close(ns.Build(c,nil,nil,"arthas").hunter.off.amount,1.5*base)
close(edge.Melee.amount,dual.Melee.amount)
c.gear[17].enchant=1897
local enchanted=simulate("melee")
assert(enchanted["Off hand"].amount>edge["Off hand"].amount)
close(enchanted.Melee.amount,edge.Melee.amount)
c.gear[17]=ns.Parse("item:278665")
local proc=simulate("melee")
assert(proc["Off hand"].ppmDamage>(proc.Melee.ppmDamage or 0)*1.8/2.7)
local held=ns.Build(c,17,ns.Parse("item:15989"))
assert(not held.hunter.off and held.hunter.main.miss==single.Melee.miss)
assert(not ns.Build(c,16,ns.Parse("item:7717")).hunter.off)

c.gear[17]=ns.Parse("item:12590")
for _,mode in ipairs({"max","clean","normal","melee"}) do
    local actions=simulate(mode)
    local shot=actions["Aimed Shot"] or actions["Multi-Shot"]
    local kick=actions["Strider Kick"]
    assert(kick.sharedShot==shot)
    assert(shot.sharedShot==kick or shot.sharedThird==kick)
    assert(actions["Goblin Sapper Charge"] and actions["Ez-Thro Dynamite II"].opener==61)
    local totals=ns.Run(c,"equipped",{},20,function() end).breakdown
    if mode=="normal" or mode=="melee" then
        assert(totals["Off hand"]>0)
    else
        -- Max and Clean start on arrival, then leave before this 1.7s
        -- dagger can complete a half swing. Auto Shot resets it each visit.
        assert((totals["Off hand"] or 0)==0)
    end
end
for _,mode in ipairs({"turret","multi","hawks"}) do
    local actions=simulate(mode)
    assert(not actions["Off hand"] and not actions["Goblin Sapper Charge"])
    assert(actions["Ez-Thro Dynamite II"].opener==1)
    close(actions["Serpent Sting"].lowCost,80*.85)
    if mode~="multi" then close(actions["Aimed Shot"].lowCost,75*.85) end
end
c.rotation="turret"
c.talents["Sniper Shot"],c.talents["Mortal Shots"]=1,5
local opening=ns.Build(c)
opening.duration=1
ns.Fight(opening,42)
-- Only the pre-pull Sniper is first. It leaves the opening global for
-- Serpent Sting, then returns to the bottom of the normal priority.
close(opening.hunter.sniper.ready,ns.HunterRanks.sniper.cd)
assert(opening.priority[#opening.priority]==opening.hunter.sniper)
assert(opening.hunter.sting.ready>0)
close(opening.hunter.sting.bonus,1.3)
local ordinary=ns.Build(c)
c.talents["Bestial Discipline"],c.talents["Deadly Aspects"]=2,5
local trained=ns.Build(c)
assert(trained.actions[1].cd<ordinary.actions[1].cd)
close(trained.regen-ordinary.regen,ordinary.rest*.5)
close(trained.rest,ordinary.rest*.5)
-- Beastmaster 4pc uses only the swings actually made. A replaced
-- main-hand attack, a miss and an unused off-hand timer never roll.
for slot,id in pairs({[1]=226887,[3]=226884,[5]=226886,[10]=226883,[16]=13036,[17]=12590}) do
    c.gear[slot]=ns.Parse("item:"..id)
end
local withSet=simulate("max")
assert(withSet.Melee.autoMana and withSet["Off hand"].autoMana and withSet["Auto Shot"].autoMana)
assert(not withSet["Raptor Strike"].autoMana and not withSet["Multi-Shot"].autoMana)
local set=ns.Build(c)
do
    -- A flying Auto Shot cannot pay for an otherwise unaffordable
    -- instant or cast-time shot before walking into melee.
    local h=set.hunter
    h.auto.ready,h.reach,h.manaAt=h.auto.cd,.9,.55
    for _,shot in ipairs({h.sting,h.multi}) do
        assert(ns.HunterReady(shot,0,shot.cost+199)>1)
        assert(ns.HunterReady(shot,0,shot.cost+200)==0)
    end
end
for _,d in ipairs(set.actions) do if d.autoMana then d.miss=1 end end
ns.Fight(set,42)
assert(set.autoManaSeed==(42+463)*48271%2147483647)
assert(set.hunter.manaAt==0)
print("Hunter rotation presets, weapon swaps and paired replay passed")
