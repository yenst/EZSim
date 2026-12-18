local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function build(model,id,slot,city)
    local c=ns.Builds[model]
    c.preset,c.consumables,c.areas="self",false,{[10]=city}
    c.gear={[16]=ns.Parse("item:280607")}
    if model=="Protection" then c.gear[17]=ns.Parse("item:7726") end
    return ns.Build(c,slot or 13,ns.Parse("item:"..id))
end
local function plain(model,id,slot)
    ns.Items[999998]=assert(ns.Items[id])
    return build(model,999998,slot)
end
local function close(x,y) assert(math.abs(x-y)<1e-8) end
local war="Prot Warrior"
local toy=build(war,274386)
close(toy.itemDodge,.03*20/180)
close(build(war,274386,13,true).itemDodge,2*toy.itemDodge)
assert(toy.regen<plain(war,274386).regen)
local tuft=build("Feral Bear",280060)
close(tuft.itemDodge,.05*15/180)
assert(tuft.regen<plain("Feral Bear",280060).regen)
local charm=build(war,18370)
assert(charm.itemDodge>.20*6/180 and charm.itemDodge<.20*20/180)
assert(not build("DPS Warrior",18370).itemDodge)
local blade=build(war,9379,16)
assert(blade.itemParry>0 and blade.itemParry<.02)
assert(blade.white.cd<plain(war,9379,16).white.cd)
local badge=build("Protection",19948)
-- Two 20s uses, averaging 6.4 stacks across ten incoming swing intervals.
close(badge.badgeDefense,3*6.4*40/180)
assert(badge.blockRate>plain("Protection",19948).blockRate)
assert(build(war,19948).regen<plain(war,19948).regen)
print("Dodge charges, area effects, parry haste and Brittle Armor passed")
