-- Isolate gear changes on the same level 63 zero-resistance target as
-- WoWSims spell_hit_school_test.go and resist_coefficient_test.go.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function kit(name)
    local c=ns.Builds[name]
    c.preset,c.consumables,c.areas="self",false,{}
    ns.Items[999998]={13,0,{},2,1,2,10,20,0}
    c.gear={[16]=ns.Parse("item:999998")}
    return c
end
local function spells(c,piercing,hit)
    ns.Items[999999]={11,0,{[12]=piercing,[17]=hit or 0},0,0,0,0,0,0}
    local s=ns.Build(c,11,ns.Parse("item:999999"))
    local result={}
    for i,name in ipairs(s.sources) do result[name]=s.actions[i] end
    return result
end
local function equal(x,y) assert(math.abs(x-y)<1e-10, x.." vs "..y) end
local mage=kit("Mage")
mage.talents={}
local frost=spells(mage,0).Frostbolt
equal(frost.miss,.17)
equal(spells(mage,0,160).Frostbolt.miss,.01)
equal(spells(mage,0,170).Frostbolt.miss,0)
equal(spells(mage,0,180).Frostbolt.miss,0)
equal(spells(mage,5).Frostbolt.amount,frost.amount)
equal(spells(mage,5).Frostbolt.miss,.17-5/600)
local bonus=1+15/514
equal(spells(mage,15).Frostbolt.amount,frost.amount*bonus)
local priest=kit("DPS Priest")
local base,pierced=spells(priest,0),spells(priest,15)
equal(pierced["Shadow Word: Pain"].amount,base["Shadow Word: Pain"].amount)
equal(pierced["Mind Blast"].amount,base["Mind Blast"].amount*bonus)
equal(pierced["Mind Blast"].miss,base["Mind Blast"].miss)
equal(pierced["Mind Flay"].amount,base["Mind Flay"].amount*bonus)
equal(pierced["Mind Flay"].miss,math.max(0,base["Mind Flay"].miss-15/600))
local balance=kit("Balance")
base,pierced=spells(balance,0),spells(balance,15)
equal(pierced["Insect Swarm"].amount,base["Insect Swarm"].amount*bonus)
assert(pierced.Moonfire.amount>base.Moonfire.amount and pierced.Moonfire.amount<base.Moonfire.amount*bonus)
local ele=kit("Elemental")
base,pierced=spells(ele,0),spells(ele,15)
equal(pierced["Searing Totem"].amount,base["Searing Totem"].amount)
assert(pierced["Flame Shock"].amount>base["Flame Shock"].amount)
print("Caster hit cap, binary hit, piercing and periodic damage passed")
local gnome=ns.Build(mage)
local intel=ns.RaceStats.GNOME.Intellect
mage.race="Neutral"
local neutral=ns.Build(mage)
equal(gnome.pool,(neutral.pool+15*intel)*1.05)
assert(gnome.priority[1].cost<neutral.priority[1].cost)
print("Expansive Mind and Eureka passed")
mage.gear[16].enchant=8217
local enchanted=ns.Build(mage).priority[1]
local d=neutral.priority[1]
local chance=.08*(1-d.crit)*(1-d.miss)
equal(enchanted.crit,d.crit+(1-d.crit)*chance/(1+chance))
print("Mage Revelation proc eligibility passed")
mage.gear[16].enchant=0
mage.talents={["Arcane Blast"]=1,["Missile Barrage"]=2}
local arcane=spells(mage,0)
mage.gear[14]=ns.Parse("item:19959")
local active=spells(mage,0)
local am,boost=arcane["Arcane Missiles"],active["Arcane Missiles"]
equal(boost.crit,am.crit+.05/9)
equal(boost.crit*boost.bonus,am.crit*am.bonus*8/9+(am.crit+.05)*(am.bonus+.50)/9)
equal(active["Arcane Blast"].crit,arcane["Arcane Blast"].crit)
mage.gear[14]=nil
ns.Items[22589]=ns.Items[999998] -- isolate the party aura from gear stats
mage.gear[16]=ns.Parse("item:22589")
equal(spells(mage,0)["Arcane Blast"].crit,arcane["Arcane Blast"].crit+.02)
print("Mage Atiesh and Hazza'rah spell mask passed")

-- Omen grants a charge on a landed spell. A new fight resets it.
local moonkin=ns.Build(balance)
assert(moonkin.omenICD==5)
equal(spells(balance,0).Moonfire.omen,4*1.5/60)
local first=ns.Fight(moonkin,7919)
ns.Fight(moonkin,104729)
equal(first,ns.Fight(moonkin,7919))
ns.Items[999999]={11,0,{[31]=5},0,0,0,0,0,0}
equal(ns.Build(balance,11,ns.Parse("item:999999")).restore-moonkin.restore,80)
print("Omen of Clarity, Innervate and paired replay passed")

mage.talents={Ignite=5,Pyroblast=1,["Heating Up"]=1}
local fire=spells(mage,0)
equal(fire["Fire Blast"].ignite,.4)
equal(fire["Fire Blast"].bonus,.5)
for _,name in ipairs({"Pyroblast","Fireball"}) do
    equal(fire[name].ignite,.4)
    assert(fire[name].burn>0 and fire[name].interval>0)
end
mage.talents.Ignite=nil
assert(not ns.Build(mage).ignite)
local function igniteAt(duration)
    local s={pool=100,start=100,regen=0,sources={"One","Two","Ignite"},ignite=3,actions={}}
    for i=1,2 do
        s.actions[i]={amount=100,crit=1,bonus=.5,ignite=.4,lock=3,cast=0,cd=181,cost=0,miss=0}
    end
    ns.PrepareActions(s,duration)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    equal(damage,(totals[1] or 0)+(totals[2] or 0)+totals[3])
    equal(damage,ns.Fight(s,42))
    return totals[3]*duration
end
-- First hit pays 30 at 2s. At 3s the next crit rolls the remaining 30
-- into 60 new damage, restarting the two-second clock.
equal(igniteAt(1),0)
equal(igniteAt(4),30)
equal(igniteAt(5),75)
equal(igniteAt(7),120)
print("Fire Mage Ignite rollover, final ticks and paired replay passed")

local function fireAction(cd,crit)
    return {amount=100,crit=crit,bonus=.5,firePower=0,lock=1.5,cast=0,cd=cd,cost=0,miss=0}
end
local function fireFight(s,duration)
    s.pool,s.start,s.regen=100,100,0
    ns.PrepareActions(s,duration)
    local totals={}
    local dps=ns.Fight(s,42,totals)
    equal(dps,ns.Fight(s,42))
    local sum=0
    for i=1,#s.actions do sum=sum+(totals[i] or 0) end
    equal(dps,sum)
    return dps*duration
end
local ball=fireAction(3,1)
ball.burn,ball.interval=14,2
local fireSim={actions={ball},sources={"Fireball"},ball=ball}
-- Two crits at 0 and 3. Only the ticks at 2 and 5 survive.
equal(fireFight(fireSim,4.9),314)
equal(fireFight(fireSim,5),328)
ball.cd=181
equal(fireFight(fireSim,11),206)
-- Fire Power counts a Fireball burn, but excludes mixed-school Frostfire.
ball.cd,ball.firePower=3,.03
equal(fireFight(fireSim,4),150+14+150*1.03)
ball.frost=true
equal(fireFight(fireSim,4),150+14+150)
ball.frost,ball.firePower=nil,0
local pyro,blast=fireAction(0,0),fireAction(3,1)
fireSim={actions={blast,pyro},sources={"Fire Blast","Pyroblast"},blast=blast,pyro=pyro,ball={}}
-- Precast plus two critical Fire Blasts. Each adds two stacks.
equal(fireFight(fireSim,4.4),400)
equal(fireFight(fireSim,4.6),500)
blast.crit=0
equal(fireFight(fireSim,4.6),300)
equal(fireFight(fireSim,7.6),500)
blast.cd=21
equal(fireFight(fireSim,45),400)
local scorch=fireAction(0,0)
fireSim={actions={scorch},sources={"Scorch"},scorch=scorch,scorchChance=1,blast={ready=0},ball={cast=3}}
equal(fireFight(fireSim,4),100+103+106)
-- The first roll for seed 42 is below 0.001. The initial 10% boost
-- turns it into a crit and consumes the only remaining charge.
ball.crit,ball.burn,ball.cd=.901,nil,2
fireSim={actions={ball},sources={"Fireball"},ball=ball,scorchChance=0,combustion=1}
equal(fireFight(fireSim,1),150)
fireSim.combustion=nil
equal(fireFight(fireSim,1),100)
print("Fire burns, Heating Up, Scorch and replay passed")

-- Moon and Stars modifies both halves of Moonfire, not Wrath.
local stars=spells(balance,0)
balance.talents["Moon and Stars"]=nil
local plain=spells(balance,0)
equal(stars.Wrath.amount,plain.Wrath.amount)
assert(stars.Moonfire.amount>plain.Moonfire.amount)
assert(stars.Moonfire.direct>0 and stars.Moonfire.direct<1 and stars.Moonfire.period==3)
local swarm=stars["Insect Swarm"]
equal(swarm.cost,120)
assert(swarm.direct==0 and swarm.period==2 and swarm.crit>0)
equal(moonkin.innervateCost,62)

-- Six two-second ticks. The final partial tick contributes nothing.
local function periodicAt(duration,miss)
    local d={amount=600,lock=1.5,cast=0,cd=12,dot=12,period=2,direct=0,
        crit=.25,bonus=1,cost=0,miss=miss}
    local s={actions={d},sources={"Insect Swarm"},pool=100,start=100,regen=0}
    ns.PrepareActions(s,duration)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    equal(damage,totals[1] or 0)
    return damage*duration
end
equal(periodicAt(9,0),500)
equal(periodicAt(12,0),750)
-- First roll misses, the retry at 1.5s lands and ticks five times.
equal(periodicAt(12,.01),625)
print("Balance periodic crits, retries, talent masks and Innervate cost passed")

-- EV-0330: a missed bolt still rolls for Missile Barrage on cast completion.
mage.rotation="fire"
mage.talents={["Arcane Blast"]=1,["Missile Barrage"]=2}
local proc=ns.Build(mage)
local bolts={}
for i,name in ipairs(proc.sources) do bolts[name]=proc.actions[i] end
equal(bolts["Arcane Blast"].barrage,.4)
equal(bolts.Fireball.barrage,.2)
assert(not bolts.Scorch.barrage and not bolts["Fire Blast"].barrage)
bolts["Arcane Blast"].miss=1
bolts.Fireball.miss=1
proc.barrage.miss=0
local hits={}
local replay=ns.Fight(proc,42,hits)
assert((hits[proc.barrage.index] or 0)>0)
ns.Fight(proc,43)
equal(ns.Fight(proc,42),replay)
print("Missile Barrage cast completion and paired replay passed")

-- Cat Familiar stacks with the Mage's own Arcane Intellect (EV-0329).
mage.consumables={}
local before=ns.Build(mage).pool
mage.consumables[277493]=true
equal(ns.Build(mage).pool-before,12*15)
print("Mage familiar Intellect stacking passed")

-- A school talent follows the spell even with a manual rotation override.
mage.rotation="arcane"
mage.talents={["Arcane Blast"]=1}
local arcBase=spells(mage,0)
mage.talents.Ignite=5
mage.talents["Critical Mass"]=3
mage.talents["Master of Elements"]=3
local mixed=spells(mage,0)
equal(mixed["Fire Blast"].crit,arcBase["Fire Blast"].crit+.06)
equal(mixed["Fire Blast"].ignite,.4)
equal(mixed["Fire Blast"].refund,340*.3)
equal(mixed["Arcane Blast"].crit,arcBase["Arcane Blast"].crit)
assert(not mixed["Arcane Blast"].ignite and not mixed["Arcane Blast"].refund)
local arcSim=ns.Build(mage)
assert(arcSim.sources[arcSim.ignite]=="Ignite")
local bySpell={}
ns.Fight(arcSim,42,bySpell)
assert((bySpell[arcSim.ignite] or 0)>0)
mage.talents={["Ice Lance"]=1,["Fingers of Frost"]=1,["Master of Elements"]=3}
for _,kind in ipairs({"frost","ffb"}) do
    mage.rotation=kind
    mage.talents["Frost Channeling"]=nil
    local normal=spells(mage,0)
    mage.talents["Frost Channeling"]=2
    local reduced=spells(mage,0)
    for _,name in ipairs(kind=="frost" and {"Frostbolt","Ice Lance"} or {"Frostfire Bolt"}) do
        equal(reduced[name].cost,normal[name].cost*.9)
        equal(reduced[name].refund,normal[name].cost*.3)
    end
    if kind=="ffb" then equal(reduced.Scorch.cost,normal.Scorch.cost) end
end
print("Mage cross-rotation Fire talents, Frost Channeling and base-cost refunds passed")

-- Check the trainer spell ranks named by deepFire.apl.json against the
-- harvested rows. An empty kit isolates base damage and intellect scaling.
mage.rotation,mage.talents,mage.consumables="fire",{},false
mage.gear[16]=ns.Parse("item:999998")
local trainer=spells(mage,0)
for _,id in ipairs({10151,10199,10207}) do
    local r=ns.Ranks[id]
    equal(trainer[r[1]].amount,r[5][1])
end
mage.rotation="arcane"
mage.talents={["Arcane Blast"]=1,["Missile Barrage"]=2,["Arcane Wrath"]=1}
local arcRanks=spells(mage,0)
equal(arcRanks["Arcane Missiles"].amount,5*ns.Ranks[10274][5][1])
equal(arcRanks["Arcane Wrath"].amount,ns.Ranks[1326082][5][1]+.05*ns.Build(mage).pool)
print("Mage harvested Fire spells, rank 7 missiles and Arcane Wrath passed")

-- A guaranteed direct crit at 2s grants Grace at 2.01. The second cast
-- finishes normally at 4s and only the third gains the 10% speed bonus.
local function action(cast,crit,cd)
    return {amount=100,crit=crit,bonus=.5,lock=math.max(cast,1.5),cast=cast,cd=cd,cost=0,miss=0}
end
local function damage(state,length)
    state.pool,state.start,state.regen=100,100,0
    ns.PrepareActions(state,length)
    local totals={}
    local dps=ns.Fight(state,42,totals)
    local sum=0
    for i=1,#state.sources do sum=sum+(totals[i] or 0) end
    equal(dps,sum)
    equal(ns.Fight(state,42),dps)
    return dps*length
end
local hard=action(2,1,0)
hard.graceTrigger,hard.graceLock=true,2/1.1
local grace={actions={hard},sources={"Starfire"},grace={}}
equal(damage(grace,3.95),150)
equal(damage(grace,5.81),300)
equal(damage(grace,5.83),450)
local balanceSpells=spells(balance,0)
assert(balanceSpells.Moonfire.graceTrigger and not balanceSpells["Insect Swarm"].graceTrigger)
equal(balanceSpells.Moonfire.graceLock,balanceSpells.Moonfire.lock*.9/1.1)
balance.talents["Nature's Grace"]=nil
assert(not ns.Build(balance).grace)
print("Nature's Grace direct crits, delayed activation and replay passed")

-- Balance starts with the trainer's Starfire VI. When the character
-- learns VII, its higher base damage and its mana cost both change.
balance.talents={}
local trainedStar=spells(balance,0).Starfire
equal(trainedStar.amount,ns.Ranks[9876][5][1])
equal(trainedStar.cost,ns.Ranks[9876][2])
assert(not trainedStar.eclipse)
balance.bookStarfire=true
balance.talents.Eclipse=3
local learned=spells(balance,0)
equal(learned.Starfire.amount,ns.Ranks[25298][5][1])
equal(learned.Starfire.cost,ns.Ranks[25298][2])
equal(learned.Starfire.cast,trainedStar.cast-.5)
assert(learned.Starfire.eclipse and learned.Wrath.charges==2)
local open=action(1.5,0,0)
open.travel=1
local pull={actions={open},sources={"Wrath"},balanceWrath=open}
equal(damage(pull,.049),0)
equal(damage(pull,.05),100)
equal(damage(pull,1.54),100)
equal(damage(pull,1.55),200)
-- The hit-capped Wrath queues one Starfire immediately. An uncapped
-- Wrath has already queued another Wrath when the proc becomes visible.
local wrath,star=action(1.5,0,0),action(2,0,0)
star.amount,star.eclipse=250,true
wrath.charges,wrath.star=2,star
local eclipse={actions={star,wrath},sources={"Starfire","Wrath"}}
equal(damage(eclipse,3.5),350)
wrath.miss=.00001
equal(damage(eclipse,3.5),200)
print("Balance trainer and book ranks, Wrath opener and Eclipse queue passed")

-- Direct hits gain from existing stacks. Periodic damage reads the stacks
-- on the tick, including any from applications or intervening casts.
local hit=action(0,0,0)
local shadow={actions={hit},sources={"Mind Blast"},weaving={chance=1}}
equal(damage(shadow,9.1),100+103+106+109+112+115+115)
hit.cd=15
equal(damage(shadow,15.1),200)
local pain=action(0,0,18)
pain.dot,pain.amount=18,600
shadow.actions,shadow.sources,shadow.weaving={pain,hit},{"Pain","Blast"},{pain,chance=1}
equal(damage(shadow,2.9),103)
equal(damage(shadow,3.1),103+106)
hit.miss=1
equal(damage(shadow,3.1),103)
for rank,chance in ipairs({.33,.67,1}) do
    priest.talents["Shadow Weaving"]=rank
    equal(ns.Build(priest).weaving.chance,chance)
end
-- End the fight between ticks of the final channel. Improved Mind Flay
-- at rank 2 increases each tick by 35% over the previous one.
local flay=spells(priest,0)["Mind Flay"]
local channel={actions={flay},sources={"Mind Flay"},weaving={flay=flay,chance=0}}
flay.crit,flay.miss,flay.cost,flay.cd=0,0,0,10
local first=flay.amount/(1+1.35+1.35^2)
equal(damage(channel,.99),0)
equal(damage(channel,1),first)
equal(damage(channel,1.99),first)
equal(damage(channel,2),first*2.35)
equal(damage(channel,3),flay.amount)
-- The raid list drinks Spellblasting twice. Major Mana waits for 25% mana.
priest.preset,priest.consumables="raid",true
local function spellblasting()
    for _,item in ipairs(ns.ConsumablesFor(ns.ConsumeModel(priest))) do
        if item.id==250937 then return item.stats[5] end
    end
end
equal(spellblasting(),47*60/180)
local prepared=ns.Build(priest)
equal(prepared.potionAt,.25*prepared.pool)
-- Elemental Purging displaces Spellblasting against Elementals.
priest.mob=4
assert(ns.ConsumeModel(priest)=="ElementalPriest" and not spellblasting())
assert(ns.Build(priest).actions[1].amount>prepared.actions[1].amount)
priest.mob,priest.preset=nil,"self"
equal(spellblasting(),47*30/180)
print("Shadow Weaving rank chances, stack cap, expiry, misses and tick timing passed")

-- A Priest without the Flay talent still has Devouring Plague, at full
-- cost. Inner Focus in this APL is reserved for a learned Mind Flay.
priest.talents={["Inner Focus"]=1}
local trained=spells(priest,0)
local unlearned=ns.Build(priest)
assert(not trained["Mind Flay"] and not unlearned.restore)
equal(trained["Devouring Plague"].cost,985)
local totals={}
local dps=ns.Fight(unlearned,7919,totals)
assert(dps>0 and (totals[trained["Devouring Plague"].index] or 0)>0)
equal(ns.Fight(unlearned,7919),dps)
for rank=1,2 do
    priest.talents["Devouring Contagion"],priest.talents["Early Demise"]=rank,rank
    local casts=spells(priest,0)
    equal(casts["Devouring Plague"].cost,985*(1-.25*rank))
    equal(casts["Shadow Word: Death"].earlyDemise,.15*rank)
    equal(casts["Mind Blast"].crit,trained["Mind Blast"].crit)
end
local death=action(0,.8,181)
death.earlyDemise=.3
local execute={actions={death},sources={"Shadow Word: Death"}}
-- The first roll for seed 42 only crits with the execute bonus.
death.opener=7.99
equal(damage(execute,10),100)
death.opener=8
equal(damage(execute,10),150)
print("Priest spell eligibility, Devouring Contagion and Early Demise passed")

-- EV-0297. A single-target channel rolls once on landing, at instant
-- price. Only the Shadow bolt benefits from the existing Weaving stacks.
do
    local fixtures={}
    assert(loadfile("tests/builds.lua"))("EZSim",fixtures)
    local function caster(name)
        local c=fixtures.Builds[name]
        c.preset,c.consumables,c.areas="self",false,{}
        c.gear={[16]=ns.Parse("item:278229"),[14]=ns.Parse("item:278304")}
        return c
    end
    local function rates(d)
        local hits={}
        for _,h in ipairs(d.itemHits) do hits[ns.LandedSpellProcs[h.proc.id]]=h.damage end
        return hits.Soulrip,hits["Prism of Duality"]
    end
    local p=caster("DPS Priest")
    local s=ns.Build(p)
    local flay=s.weaving.flay
    local soul,prism=rates(flay)
    equal(flay.weaponDamage,s.actions[1].weaponDamage)
    p.talents["Shadow Focus"]=nil
    equal(ns.Build(p).weaving.flay.weaponDamage,flay.weaponDamage)
    p.talents.Darkness,p.talents.Shadowform=nil,nil
    local plain,nature=rates(ns.Build(p).weaving.flay)
    equal(soul,plain*1.1*1.1)
    equal(prism,nature)
    local channel={actions={flay},sources=s.sources,weaving={flay=flay,chance=1},pool=100,start=100,regen=0}
    flay.miss,flay.crit,flay.cost=0,0,0
    ns.PrepareActions(channel,6)
    local totals={}
    local dps=ns.Fight(channel,42,totals)
    for i,name in ipairs(channel.sources) do
        if name=="Soulrip" then equal(totals[i]*6,soul*2.03)
        elseif name=="Prism of Duality" then equal(totals[i]*6,prism*2) end
    end
    equal(dps,totals[1]+(soul*2.03+prism*2)/6)
    equal(dps,ns.Fight(channel,42))
    local warlock=ns.Build(caster("Warlock"))
    equal(warlock.wrack.weaponDamage,warlock.wrack.dots[1].weaponDamage)
    for _,d in ipairs(warlock.actions) do
        if d~=warlock.wrack then d.weaponDamage,d.itemHits=nil,nil end
    end
    totals={}
    ns.Fight(warlock,42,totals)
    assert(totals[warlock.wrack.weaponIndex]>0)
    local b=caster("Balance")
    b.preset="raid"
    local dark,arcane=rates(ns.Build(b).balanceWrath)
    b.talents["Moonkin Form"]=nil
    local dark2,arcane2=rates(ns.Build(b).balanceWrath)
    equal(dark,dark2)
    equal(arcane,arcane2*1.1)

    -- EV-0025. Arcane Missiles' start always lands; each of the five
    -- missiles adds a roll only on a hit.
    local m=caster("Mage")
    m.gear,m.rotation,m.talents={[16]=ns.Parse("item:17780")},"arcane",{}
    local sim=ns.Build(m)
    local missiles=sim.actions[1]
    missiles.cost,missiles.miss=0,0
    ns.PrepareActions(sim,5)
    totals={}
    ns.Fight(sim,42,totals)
    equal(totals[missiles.weaponIndex]*5,missiles.weaponDamage*6/5)
    missiles.miss,totals=1,{}
    ns.Fight(sim,42,totals)
    equal(totals[missiles.weaponIndex]*5,missiles.weaponDamage/5)
end
print("Caster item schools, separate damage sources and channel landing rolls passed")
