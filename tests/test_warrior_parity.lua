local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds["Prot Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function actions(slot,id)
    local s=ns.Build(c,slot,id and ns.Parse("item:"..id))
    local byName={}
    for i,name in ipairs(s.sources) do byName[name]=s.actions[i] end
    return byName
end
local trained=actions()
assert(ns.Build(c).wrathChance==.60 and trained.White.feedsRage and trained["Heroic Strike"].feedsRage)
assert(not trained.Revenge.feedsRage)
c.talents["Unbridled Wrath"]=0
assert(not ns.Build(c).wrathChance and not actions().White.feedsRage)
c.talents["Unbridled Wrath"]=5
assert(trained["Shield Slam"].missRefund==.8*17)
assert(trained["Heroic Strike"].missRefund==.8*12)
assert(trained["Revenge"].missRefund==.8*2)
assert(trained["Revenge"].index<trained["Shield Slam"].index)
assert(trained["Sunder Armor"].cd>0)
local held=actions(17,15989)
assert(not held["Off hand"] and not held["Shield Slam"] and held["Sunder Armor"].cd>0)
local clap=held["Thunder Clap"]
assert(clap.bonus==.5 and clap.miss>held.Revenge.miss)
assert(held.Retaliation.start>2 and held.Retaliation.start<=2.4)
assert(held.Revenge.cd>trained.Revenge.cd)
assert(actions(17,18826)["Gear procs"])
local dual=actions(17,272598)
assert(dual["Sunder Armor"].cd==0 and dual.Rend and not dual["Shield Slam"])
c.bookHeroic=true
local heroic=actions()
assert(heroic["Heroic Strike"].amount>trained["Heroic Strike"].amount)
assert(heroic.Revenge.amount==trained.Revenge.amount)
c.bookRevenge=true
assert(actions().Revenge.amount>trained.Revenge.amount)
c.preset,c.consumables="raid",true
local raid=actions()
assert(raid["Heroic Strike"].wind==raid.Windfury.index)
assert(raid["Sunder Armor"] and raid["Shield Slam"].wind)
assert(not raid["Thunder Clap"].wind)
print("Protection Warrior trained and book ranks, rage, queue and Windfury passed")

c=ns.Builds["DPS Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local fury=actions()
assert(fury["Heroic Strike"].missRefund==.8*fury["Heroic Strike"].cost)
assert(fury["Heroic Strike"].bonus==fury.Bloodthirst.bonus)
local shield=actions(17,18826)
assert(not shield["Gear procs"] and not shield["Off hand"])
assert(fury.Overpower.maxRage==35 and fury.Rend.maxRage==35 and fury["Spearing Strike"].maxRage==35)
assert(fury["Spearing Strike"].waitFor==fury.Whirlwind and fury["Spearing Strike"].missRefund==15)
assert(fury.Overpower.yieldTo==fury.Execute and fury["Reckless Swings"].untilTime==144)
c.rotation="fury2h"
for _,id in ipairs({10626,280023}) do
    local two=actions(16,id)
    -- The two-handed Fury list weaves Spearing Strike only for its bonus.
    assert(not two["Off hand"] and two.White.threshold==70 and not two["Spearing Strike"])
    c.mob=5
    local spear=actions(16,id)["Spearing Strike"]
    c.mob=nil
    assert(spear.untilTime==144 and two.Rend.untilTime==144)
    assert(two.Overpower.maxRage==70 and two.Rend.maxRage==30 and not two.Hamstring)
    assert(spear.stanceCap==25 and two.Overpower.stanceCap==25 and two.Rend.stanceCap==25)
    assert(math.abs(two.Bloodthirst.crit-spear.crit-.03)<1e-8)
end
c.rotation=nil
local spear=actions()["Spearing Strike"].amount
for _,target in ipairs({{mob=3},{mob=5},{mounted=1},{mob=5,mounted=1}}) do
    c.mob,c.mounted=target.mob,target.mounted
    assert(math.abs(actions()["Spearing Strike"].amount-2*spear)<1e-8)
end
c.mob,c.mounted=8,0
assert(math.abs(actions()["Spearing Strike"].amount-spear)<1e-8)
c.mob,c.mounted=nil,nil
print("DPS Warrior two-handed stance weaving and execute phase passed")

assert(fury["Reckless Swings"].lock==1.5 and fury.White.feedsRage and fury["Off hand"].feedsRage)
assert(fury["Heroic Strike"].feedsRage and not fury.Bloodthirst.feedsRage)
assert(fury.White.wound>0 and fury["Off hand"].wound>0 and not fury.Rend.wound)
local function woundAt(duration)
    local s={pool=100,start=0,regen=0,sources={"White","Deep Wounds"},wounds=2,
        actions={{amount=1,passive=true,crit=1,miss=0,bonus=1,cd=5,cost=0,cast=0,wound=40}}}
    ns.PrepareActions(s,duration)
    local totals={}
    local damage=ns.Fight(s,42,totals)
    assert(math.abs(damage-totals[1]-totals[2])<1e-8)
    return totals[2]*duration
end
-- First crit pays 10 at 3s. The second crit at 5s spreads 30+40
-- over four ticks, preserving the original 6s, 9s, ... tick clock.
assert(woundAt(2)==0 and woundAt(4)==10)
assert(math.abs(woundAt(7)-27.5)<1e-8 and woundAt(9)==45)
print("Reckless Swings eligibility and Deep Wounds rollover passed")

assert(fury["Sunder Armor"].index<fury.Overpower.index and fury["Sunder Armor"].cd==0)
assert(fury.Overpower.index<fury["Spearing Strike"].index)
assert(fury.Whirlwind.index<fury.Execute.index and fury.Execute.index<fury.Bloodthirst.index)
assert(fury.Bloodthirst.missRefund==24 and fury.Overpower.missRefund==4)
assert(fury.Overpower.cd==5 and fury["Reckless Swings"].start==13.5)
assert(not fury.Hamstring)
c.preset="raid"
local wind=actions()
assert(wind.Hamstring.cost==10 and wind.Hamstring.waitFor==wind.Whirlwind)
assert(wind.Hamstring.untilTime==144 and wind.Hamstring.wind==wind.Windfury.index)
assert(not wind["Sunder Armor"])
assert(actions(2,19577).Hamstring.cost==8)
c.gear[2]=ns.Parse("item:19577")
for _,id in ipairs({16406,16484,16510,16548,22868,23286,272478,272513,272717,272793}) do
    assert(actions(10,id).Hamstring.cost==5,id)
end
local withNeck=ns.Build(c)
local totals={}
local dps=ns.Fight(withNeck,12345,totals)
assert(totals[wind.Hamstring.index]>0 and dps==ns.Fight(withNeck,12345))
print("Fury priority, refunds, Windfury weave and Hamstring reductions passed")
c.preset="self"
local armor=actions()
local scale=armor.White.armorScale
assert(scale[0]==1 and scale[5]>scale[4] and scale[4]>scale[1])
assert(armor.Execute.armorScale==scale and not armor.Rend.armorScale)
assert(not wind.White.armorScale)
print("Sunder Armor changes physical hits only while building stacks")
c.preset,c.consumables="raid",{[13442]=true,[260814]=true}
local damage=actions()
local bomb=damage["SAF-T Clever Dynamite"]
assert(bomb.magic and bomb.cd==60 and not bomb.wind and not bomb.wound)
local both=ns.Build(c)
assert(both.ragePotion and both.potion==0 and both.dynamite)
for _,item in ipairs(ns.ConsumablesFor(c.model,c.consumables)) do
    local without=ns.Build(c,nil,nil,item.stats)
    if item.id==13442 then assert(not without.ragePotion and without.dynamite)
    else assert(without.ragePotion and not without.dynamite) end
end
c.consumables={}
assert(not ns.Build(c).ragePotion and not actions()["SAF-T Clever Dynamite"])
assert(actions().White.amount<damage.White.amount)
assert(fury.White.threshold==35 and both.potionAt==30)
c.talents["Mortal Strike"]=1
local arms=actions(16,10626)
assert(arms.White.threshold==80 and arms["Mortal Strike"].index<arms.Execute.index)
