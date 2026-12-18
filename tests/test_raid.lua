local ns=dofile("tests/load.lua")
local c=ns.Profile(false,"raid","Undead")
c.gear[14]=ns.Parse("item:13965")
c.gear[16]=ns.Parse("item:280206:1900")
local s=ns.Build(c)
local base,boosted={},{}
local found=false
for _,p in ipairs(s.procs) do
    if p.cd==300 and p.duration==20 and p.crit==.05 then found=true end
end
assert(found,"Blackhand's Breadth active bonus")
assert(s.magicTaken==1.10)
ns.Fight(s,42,boosted)
s.magicTaken=1
ns.Fight(s,42,base)
assert(base[1]==boosted[1] and base[14]==boosted[14],"physical damage changed")
for i=2,10 do assert(math.abs(boosted[i]-base[i]*1.10)<1e-8) end
assert(math.abs(boosted[13]-base[13]*1.10)<1e-8)
for _,preset in ipairs({"raid","party","self"}) do
    c.preset=preset
    c.consumables=false
    local off=ns.Build(c)
    c.consumables=true
    local on=ns.Build(c)
    assert(on.sp-off.sp==253 and on.regen-off.regen==4 and on.strength>off.strength)
    assert(on.windfury==off.windfury and on.armor==off.armor and on.magicTaken==off.magicTaken)
    assert(on.windfury==(preset=="raid"))
end
c.preset="raid"
c.undead=true
local function hammer(build)
    for _,p in ipairs(build.procs) do
        if p.weapon and p.ppm==1.5 then return p.damage end
    end
end
assert(hammer(ns.Build(c))==3*hammer(s))
c.preset="self"
assert(ns.Build(c).magicTaken==1)
c.gear={}
c.gear[16]=ns.Parse("item:647")
c.preset="raid"
c.talents.Precision=3
local naked=ns.Build(c)
assert(naked.strength==274 and naked.hp==4741 and naked.mana==3317)
print("Raid attributes, magic schools, Blackhand and Abysswalker passed")
