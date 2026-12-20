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
print("Hunter rotation presets, weapon swaps and paired replay passed")
