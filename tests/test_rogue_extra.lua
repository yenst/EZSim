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
assert(not held.deadlyPoison)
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
