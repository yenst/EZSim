local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Rogue
c.preset,c.consumables,c.areas="raid",true,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function actions(omit)
    local s=ns.Build(c,nil,nil,omit)
    local result={}
    for i,d in ipairs(s.actions) do result[s.sources[i]]=d end
    return result
end
local function close(a,b) assert(math.abs(a-b)<1e-8) end
local raid,plain=actions(),actions("armor")
-- A single minor debuff alongside Expose, plus Gift on direct hits only.
for _,name in ipairs({"White","Off hand","Sinister Strike","Eviscerate"}) do
    close(raid[name].amount*(5500+3731-2250-505)/5500,plain[name].amount*(5500+3731)/5500)
end
local noGift=actions("arthas")
close(raid.Garrote.amount,noGift.Garrote.amount)
close(raid.White.amount-noGift.White.amount,8*5500/(5500+3731-2250-505))
-- A neutral race has the same base stats as Human but no critical strike racial.
c.race="Neutral"
close(plain.White.crit-actions("armor").White.crit,.01)
c.race="Human"
c.talents.Aggression=0
c.talents["Coup de Grace"]=0
-- Keep the same weapon and five-point finisher, remove the two percentages.
close(noGift.Eviscerate.amount,actions("arthas").Eviscerate.amount*1.3*1.2)
print("Rogue armor categories, Gift of Arthas, Human crit and Eviscerate modifiers passed")

local held=ns.Build(c,17,ns.Parse("item:15989"))
assert(held.deadlyPoison and not held.instantPoison)
c.deadlyMain=false
local original=ns.Build(c,17,ns.Parse("item:15989"))
assert(original.instantPoison and not original.deadlyPoison)
c.deadlyMain=nil
for _,name in ipairs(held.sources) do assert(name~="Off hand" and name~="Shank") end
assert(ns.Fight(held,7919)>0)

c.roguePreset="configurable"
c.talents={Hemorrhage=1,["Seal Fate"]=3,["Serrated Blades"]=3,["Improved Slice and Dice"]=3}
local hemo=ns.Run(c,"equipped",{},100,function() end)
assert(hemo.breakdown.Hemorrhage>0 and hemo.breakdown.Rupture>0 and hemo.sliceUptime>0)
c.roguePreset="direct"
c.talents["Death Mark"]=1
local mark=ns.Build(c)
local first=ns.Fight(mark,42)
ns.Fight(mark,43)
assert(first==ns.Fight(mark,42))
local result=ns.Run(c,"equipped",{},100,function() end)
assert(result.breakdown["Death Mark"]>0 and result.breakdown.Rupture>0 and not result.sliceUptime)

-- Check the damage masks separately from the weapon-based builder selection.
local function builder(name,aggression,opportunity)
    local s={actions={},sources={},speed=1.8}
    local damage
    local function attack(label,amount,cd,cost)
        if name==label then damage=amount end
        local d={amount=amount,cost=cost,bonus=1}
        s.actions[#s.actions+1],s.sources[#s.sources+1]=d,label
        return d
    end
    local build={rotation=name=="Backstab" and "backstab" or "direct",
        talents={[name]=1,Aggression=aggression,Opportunity=opportunity}}
    ns.RogueRotation(s,build,attack,300,120,1400,true,name=="Mutilate",1.4,1)
    return assert(damage)
end
for name,mult in pairs({Backstab=1.2,Mutilate=1.2,Hemorrhage=1,["Sinister Strike"]=1.3}) do
    close(builder(name,3,5),builder(name,0,0)*mult)
end

-- A single Mutilate can trigger both weapon imbues. Venom is already
-- active for Shank's poison roll and expires before the tick at six seconds.
c.talents={Mutilate=1,Venom=1,["Efficient Strikes"]=2,["Improved Poisons"]=2}
local muti=actions().Mutilate
assert(muti.cost==60 and muti.mutilate==.5)
local s=ns.Build(c)
local p=s.poisons
ns.ResetPoisons(p,42)
p.instantChance,p.deadlyChance=2147483647,2147483647
assert(ns.PoisonHit(p,s.shank,s.shank,0,nil,180)==0 and p.stacks==1 and p.venomEnd==6)
close(ns.PoisonHit(p,muti,s.shank,1,nil,180),p.instant*1.3)
assert(p.stacks==2)
close(ns.VenomTicks(p,6,nil,180),p.tick*2*(1.3+1))
close(ns.PoisonHit(p,muti,s.shank,7,nil,180),p.instant)

-- The Subtlety APL spends Boot Knife once, even on a missed finisher.
c.talents={["Death Mark"]=1,Hemorrhage=1,["Ghostly Strike"]=1,Premeditation=1,Preparation=1,
    ["Boot Knife"]=5,["Blood Splatter"]=1,Initiative=3,["Dirty Deeds"]=2,["Efficient Strikes"]=2}
local base=actions("armor").White.amount
c.talents["Serrated Blades"]=3
close(actions("armor").White.amount*(5500+3731*.91),base*(5500+3731))
local sub=ns.Build(c)
assert(sub.shank.points==2 and sub.shank.maxCombo==3 and sub.shank.bonusPoint==1)
assert(sub.garrote.dot==27 and sub.garrote.cost==30 and sub.garrote.bonusPoint==1)
assert(sub.rupture.ticks==6 and sub.mark.cost==20 and sub.ghost.window==7)
local hemo=actions().Hemorrhage
assert(hemo.poolForGarrote and hemo.poolForGarrote.dot==27)
-- A missed Ghostly Strike leaves Vanish as a fallback. When a bleed is
-- active, the next Ghostly Strike can precede its expiry by four seconds.
sub.ghost.ready,sub.garrote.ready,sub.garrote.expires=20,181,0
ns.RogueCooldowns(sub,0,100)
assert(sub.garrote.ready==1)
sub.garrote.expires=27
ns.RogueCooldowns(sub,2,100)
assert(sub.ghost.ready==23 and sub.garrote.ready==27)
sub.garrote.ready,sub.garrote.vanishUsed=181,true
ns.RogueCooldowns(sub,3,100)
assert(sub.garrote.ready==181)
for _,application in ipairs({sub.garrote,sub.rupture,sub.mark}) do
    assert(application.wind and application.onHit and application.offhand==false)
end
sub.boot.expires=10
assert(ns.BootKnifeCost(sub.mark,9)==10 and ns.BootKnifeCost(sub.mark,9)==20)
local again=ns.Fight(sub,42)
ns.Fight(sub,43)
assert(again==ns.Fight(sub,42))
local damage=ns.Run(c,"equipped",{},100,function() end).breakdown
assert(damage["Ghostly Strike"]>0 and damage.Garrote>0 and damage["Death Mark"]>0 and damage.Rupture>0)
-- Blood Fury raises the AP portion for two 15s windows. The stored
-- damage from Beast Slaying is subject to the same Death Mark cap.
ns.RaceStats.TESTORC,c.race=ns.RaceStats.ORC,"TestOrc"
local peer=ns.Build(c).mark
c.race="Orc"
close(ns.Build(c).mark.capPoint-245,(peer.capPoint-245)*(1+.1*30/180))
ns.RaceStats.TESTORC=nil
c.race,c.mob="Troll",0
local normal=ns.Build(c).mark
c.mob=1
local beast=ns.Build(c)
close(beast.mark.capScale*beast.versusFactor[beast.mark.index],normal.capScale)
print("Rogue Venom, two-weapon Mutilate, Boot Knife and Subtlety cooldowns passed")
