local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Protection
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function actions(slot,id)
    local s=ns.Build(c,slot,id and ns.Parse("item:"..id))
    local byName={}
    for i,d in ipairs(s.actions) do byName[s.sources[i]]=d end
    return byName
end
local disk=actions()
-- The public Protection builds include three Retribution talents which
-- aren't in the combat reference's original Protection fixture.
do
    local prior=c.talents
    c.talents=assert(ns.LoadPreset(c,"talents",1)).talents
    local trained=ns.Build(c)
    local boosted=actions()
    assert(trained.crusaderReturn==96 and trained.furyReturn==120 and trained.judgementChance==1)
    c.talents["Sanctified Judgement"]=nil
    local dry=ns.Build(c)
    assert(not dry.judgementChance and not dry.furyReturn)
    local full,empty=0,0
    for i=1,50 do
        full=full+ns.Fight(trained,104729*i)
        empty=empty+ns.Fight(dry,104729*i)
    end
    assert(full>empty)
    c.talents.Conviction,c.talents["Sacred Arbiter"]=nil,nil
    local untrained=actions()
    -- This Human's only other physical crit aura is the 1% racial.
    -- The level 63 target suppresses 1.8% with Conviction, 1% without.
    for _,name in ipairs({"White","Seal of Fury","Holy Strike"}) do
        assert(math.abs(boosted[name].crit-untrained[name].crit-.052)<1e-8,name)
    end
    for _,name in ipairs({"Consecration","Holy Shield"}) do
        assert(math.abs(boosted[name].crit-untrained[name].crit-.06)<1e-8,name)
    end
    for _,name in ipairs({"Swift Judgement","Judgement of Fury"}) do
        assert(math.abs(boosted[name].crit-untrained[name].crit)<1e-8,name)
    end
    assert(boosted["Holy Strike"].amount>untrained["Holy Strike"].amount)
    c.talents=prior
end
assert(disk["Force Reactive Disk"] and disk["Holy Shield"])
assert(disk["Swift Judgement"].cd==60 and disk["Swift Judgement"].cost==0)
assert(disk["Seal of Fury"].cost==200 and disk["Seal of Fury"].dot==30)
assert(not disk["Holy Shock"])
local shield=ns.Build(c)
local incoming=shield.protection
assert(incoming.refundChance==1 and incoming.swing==2)
-- Five guaranteed blocks with Holy Shield. Four spend a charge, three
-- restore mana and the next auto can release at most four attacks.
incoming.land,incoming.block,incoming.redoubt,incoming.reckonChance=1,1,0,1
incoming.charges,incoming.shieldEnd,incoming.openingEnd=4,10,0
incoming.redoubtEnd,incoming.refundAt,incoming.extra.pending=0,0,0
incoming.white.ready=12
incoming.holy.miss,incoming.holy.crit=0,0
local seed,mana,damage=456,0,0
local hits={}
for t=1,9,2 do
    seed,mana,damage=ns.ProtectionSwing(incoming,t,seed,mana,hits,180)
    assert(damage==(t<9 and incoming.holy.onBlock or 0))
    assert(incoming.proc.ready==t)
end
assert(incoming.extra.pending==4 and incoming.extra.ready==12)
assert(incoming.charges==0 and incoming.shieldEnd==7 and mana==3*incoming.refund)
seed,damage=ns.ShieldCopy(incoming.holy,9,seed,hits,180)
assert(damage==incoming.holy.onStrike and incoming.charges==0)
assert(math.abs(hits[incoming.holy.index]*180-5*damage)<1e-7)
assert(disk["Holy Strike"].strikeManaChance==1)
c.talents["Shield Specialization"]=1
local half=ns.Build(c)
assert(half.protection.refundChance==.5)
assert(actions()["Holy Strike"].strikeManaChance==.5)
c.talents["Shield Specialization"]=nil
assert(ns.Build(c).protection.refundChance==0 and not actions()["Holy Strike"].strikeManaChance)
c.talents["Shield Specialization"]=2
local unshielded=actions(17,22319)
assert(not unshielded["Holy Strike"].strikeManaChance)
-- Parry haste works with a held item too. Incoming crits still grant
-- Reckoning, but blocks only contribute when the shield is equipped.
assert(unshielded.White.cd<ns.Items[c.gear[16].id][6])
assert(unshielded.Reckoning.cd>disk.Reckoning.cd)
assert(disk.Reckoning.glance==.4 and disk.Reckoning.glanceFactor==disk.White.glanceFactor)
assert(incoming.refund==shield.pool*4/100)
assert(shield.start<shield.pool-160-91-110)
c.talents["Templar's Bulwark"]=nil
assert(math.abs(ns.Build(c).start-shield.start-110)<1e-8)
c.talents["Templar's Bulwark"]=1
c.talents["Holy Shock"]=1
local shock=actions()["Holy Shock"]
assert(shock.cost==325 and not shock.requireGround)
c.talents["Consecrated Ground"]=2
local marked=actions()
assert(marked["Holy Shock"].requireGround==marked.Consecration)
assert(marked["Holy Shock"].index>marked.Consecration.index and marked["Holy Shock"].index<marked["Holy Shield"].index)
local function noGround()
    local s=ns.Build(c)
    local totals={}
    s.actions[marked.Consecration.index].start=181
    ns.Fight(s,42,totals)
    return totals[shock.index] or 0
end
assert(noGround()==0)
c.talents["Consecrated Ground"]=nil
assert(noGround()>0)
local oldMob=c.mob
c.mob=8
local normal=actions()
c.talents["Divine Precision"]=2
local accurate=actions()
for _,source in ipairs({"Holy Shock","Consecration","Exorcism"}) do
    assert(math.abs(normal[source].miss-accurate[source].miss-.08)<1e-8,source)
end
for _,source in ipairs({"Holy Shield","Retribution Aura","Holy Strike","Judgement of Fury"}) do
    assert(normal[source].miss==accurate[source].miss,source)
end
c.mob,c.talents["Divine Precision"]=oldMob,nil
c.talents["Holy Shock"]=nil
c.preset="raid"
assert(not actions()["Holy Strike"].wind and actions().Reckoning.wind)
assert(actions(17,22319)["Holy Strike"].wind)
c.preset="self"
local book=actions(17,22319)
assert(not book["Force Reactive Disk"] and not book["Holy Shield"])
assert(book["Holy Strike"].cd==6)
local sword=actions(16,14541)
assert(sword["Siphon Health"] and not sword["Force Reactive Disk"])
c.talents["Swift Judgement"]=0
assert(not actions()["Swift Judgement"])
print("Protection seal refresh, shield effects and Swift Judgement passed")
c=ns.Builds["Prot Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
assert(actions().Rend and actions()["Shield Slam"])
assert(not actions(17,18425).Rend and not actions(16,9475).Rend)
print("Protection Warrior Shield Slam delay check passed")

-- No Fury means no Swift Judgement, even if its own cooldown is clear.
local p=ns.Builds.Protection
p.talents["Swift Judgement"]=1
local s=ns.Build(p,17,ns.Parse("item:272686"))
local swift
for i,name in ipairs(s.sources) do if name=="Swift Judgement" then swift=i end end
assert(s.actions[swift].seal.swift==s.actions[swift])
s.regen,s.rest,s.start=0,0,0
local empty={}
ns.Fight(s,42,empty)
assert(not empty[swift] and not empty[s.actions[swift].seal.judge.index])
s.start=200
local active={}
ns.Fight(s,42,active)
assert(active[swift] and active[swift]>0)
assert(active[swift]*180<=s.actions[swift].amount*2+.00001)
print("Swift Judgement requires an active seal and resumes on recast")

c=p
local oldPool=ns.Build(c).pool
c.talents["Divine Intellect"]=5
assert(ns.Build(c).pool>oldPool)
local ground=actions().Consecration.amount
c.talents["Champion of the Light"]=3
assert(actions().Consecration.amount>ground)

c=ns.Builds["Feral Bear"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
-- Adaptive Bear queues Maul before the pull. A later press reserves
-- Primal Bite within the next GCD and uses the idol-adjusted cost.
local tank=ns.Build(c)
local bear=actions()
assert(tank.start==55 and bear.Maul.cost==8 and bear["Primal Bite"].cost==15)
assert(bear.Maul.omen==2*2.5/60 and bear.Maul.focus and not bear["Lacerate bleed"].omen)
assert(bear["Faerie Fire"] and bear["Demoralizing Roar"] and bear["Sigmoid Revenge"])
local bite=tank.bear.bite
bite.ready=10
assert(ns.BearCanQueue(bite,8.49,8,8))
assert(not ns.BearCanQueue(bite,8.5,22,8))
assert(ns.BearCanQueue(bite,8.5,23,8) and ns.BearCanQueue(nil,8.5,8,8))
local first=ns.Fight(tank,173)
ns.Fight(tank,174)
assert(first==ns.Fight(tank,173))
-- The live UI assumes an existing bleed and no initial rage before Enrage.
c.startingRage,c.assumeBleed=nil,nil
assert(ns.Build(c).start==30 and bear.Maul.unbled<1 and not actions().Maul.unbled)
c.talents.Genesis=5
assert(math.abs(actions()["Lacerate bleed"].amount/bear["Lacerate bleed"].amount-1.10)<1e-8)
assert(actions().Lacerate.amount==bear.Lacerate.amount)
c.talents.Genesis=nil
c.preset,c.consumables,c.professions="raid",true,{Engineering=true}
local raid=actions()
assert(not raid["Faerie Fire"] and not raid["Demoralizing Roar"])
assert(raid.Lacerate.stacking<1 and bear.Lacerate.stacking==1)
assert(raid.Windfury.bonus==1 and not raid.Windfury.omen)
assert(math.abs(raid["Goblin Sapper Charge"].amount-600*1.1*1.1)<1e-8)
c.professions={}
assert(not actions()["Goblin Sapper Charge"])
local list,stats=ns.ConsumablesFor("Feral Bear")
assert(#list==8 and stats[0]==17 and stats[1]==25 and not stats[14])
for _,item in ipairs(list) do
    local s=ns.Build(c,nil,nil,item.stats)
    assert(s.sapper==(item.id~=10646) and s.arthas==(item.id~=9088))
end
print("Adaptive Bear Maul reserve, Clearcasting, bleeds, cooldowns and consumables passed")
c.preset,c.consumables="self",false
c.talents.Lacerate=nil
c.gear[18]=nil -- remove the idol's independent Swipe and Maul discount
local trained=actions()
assert(trained["Primal Bite"].cost==15 and trained.Swipe.cost==15 and trained.Maul.cost==10)
c.talents.Ferocity,c.talents["Savage Fury"]=nil,nil
local plain=actions()
assert(plain["Primal Bite"].cost==20 and plain.Swipe.cost==20 and plain.Maul.cost==15)
assert(plain["Primal Bite"].amount==trained["Primal Bite"].amount)
assert(math.abs(trained.Swipe.amount/plain.Swipe.amount-1.1)<1e-8)
print("Protection Intellect scaling and Bear ability talent masks passed")
