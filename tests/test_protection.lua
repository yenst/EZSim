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
assert(disk["Force Reactive Disk"] and disk["Holy Shield"])
assert(disk["Swift Judgement"].cd==60 and disk["Swift Judgement"].cost==0)
assert(disk["Seal of Fury"].cost==200 and disk["Seal of Fury"].dot==30)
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
assert(not empty[swift])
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
