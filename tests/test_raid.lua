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
    assert(on.sp-off.sp==253 and math.abs(on.regen-off.regen-4)<1e-10 and on.strength>off.strength)
    assert(on.windfury==off.windfury and on.armor==off.armor and on.magicTaken==off.magicTaken)
    assert(on.windfury==(preset=="raid"))
end
c.preset="raid"
c.mob=8
local function hammer(build)
    for _,p in ipairs(build.procs) do
        if p.weapon and p.ppm==1.5 then return p.damage end
    end
end
local undead=ns.Build(c)
assert(hammer(undead)==3*hammer(s) and undead.exorcism)
c.mob=2
local demon=ns.Build(c)
assert(hammer(demon)==hammer(undead) and demon.exorcism and undead.ap==demon.ap+36)
c.gear[1]=ns.Parse("item:278960")
c.gear[13]=ns.Parse("item:22321")
c.gear[18]=ns.Parse("item:278278")
local neutral=ns.Build(c)
c.mob=1
local beast=ns.Build(c)
assert(beast.ap==neutral.ap+60 and beast.wildSky and not beast.exorcism)
c.family=10
local orc=ns.Build(c)
local crit,flame=false,false
for i,p in ipairs(orc.procs) do
    if p.cd==300 and p.crit==.1 then crit=true end
    if p.ppm==1.95 and p.damage==3*beast.procs[i].damage then flame=true end
end
assert(crit and flame)
c.gear[13]=ns.Parse("item:19120")
c.gear[14]=ns.Parse("item:12930")
local dry=ns.Build(c)
c.areas={[1]=true,[5]=true}
local wet=ns.Build(c)
assert(wet.ap==dry.ap+28 and wet.sp==dry.sp+15)
assert(ns.Build(c,13,ns.Parse("item:22321")).ap==dry.ap-14)
c.mob,c.family=0,2
assert(ns.Build(c).exorcism)
c.mob=6
assert(not ns.Build(c).exorcism)
c.mob,c.family=0,12
assert(ns.Build(c).ap==wet.ap)
c.mob,c.family,c.areas=0,0,{}
c.preset="self"
assert(ns.Build(c).magicTaken==1)
c.gear={}
c.gear[16]=ns.Parse("item:647")
c.preset="raid"
c.talents.Precision=3
local naked=ns.Build(c)
local noStaff=ns.Build(c,nil,nil,"atiesh")
assert(naked.armor==976 and naked.arthas==8)
assert(naked.sp==noStaff.sp+33 and math.abs(naked.spellcrit-noStaff.spellcrit-.02)<1e-8)
assert(math.abs(naked.regen-noStaff.regen-11/5)<1e-8)
local normal,more={},{}
ns.Fight(naked,42,normal)
naked.sp=naked.sp+500
ns.Fight(naked,42,more)
assert(normal[16]>0 and normal[16]==more[16],"Chili does not scale with spell power")
assert(normal[15]>0 and normal[15]==more[15],"Shadow Oil does not scale with spell power")
assert(naked.strength==274 and naked.hp==4741 and naked.mana==3317)
print("Raid attributes, magic schools, Blackhand and Abysswalker passed")
