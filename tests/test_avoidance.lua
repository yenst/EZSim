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
local warrior=build(war,19948)
local unbuffed=plain(war,19948)
assert(warrior.regen<unbuffed.regen)
close(warrior.parry-unbuffed.parry,.0004*warrior.badgeDefense)
local bear=build("Feral Bear",19948)
close(plain("Feral Bear",19948).bear.land-bear.bear.land,.0008*bear.badgeDefense)
local function retaliation(s)
    for i,name in ipairs(s.sources) do
        if name=="Retribution Aura" then return 2/s.actions[i].cd end
    end
end
close(retaliation(plain("Protection",19948))-retaliation(badge),.0012*badge.badgeDefense)
print("Dodge charges, area effects, parry haste and Brittle Armor passed")
