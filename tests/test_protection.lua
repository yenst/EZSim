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
