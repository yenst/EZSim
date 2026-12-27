local ns=dofile("tests/load.lua")
assert(loadfile("tests/demo_fire_build.lua"))("EZSim",ns)
assert(loadfile("tests/demo_shadow_build.lua"))("EZSim",ns)
local function close(x,y) assert(math.abs(x-y)<1e-8,x.." vs "..y) end
local function build(c,power,three,stats)
    local s={actions={},sources={},magicTaken=1,setCounts={[500]=three and 3 or 0},duration=180}
    local function passive(name,amount,cd)
        local d={amount=amount,cd=cd}
        s.actions[#s.actions+1],s.sources[#s.sources+1]=d,name
        return d
    end
    local function rank(name) return c.talents[name] or 0 end
    local function pct(name,index)
        return (ns.Classes.WARLOCK.curves[name][index or 1][rank(name)] or 0)/100
    end
    stats=stats or {[19]=0,[59]=0,[60]=0,[62]=0}
    ns.DemonPet(s,c,passive,400,power,460,.2,.085,stats,rank,pct)
    ns.CasterSetActions(s,c)
    ns.DemonBrandSource(s)
    return s
end
local imp=build(ns.DemoFireBuild,500)
local sayaad=build(ns.DemoShadowBuild,500)
assert(#imp.actions==1 and imp.sources[1]=="Firebolt")
assert(#sayaad.actions==2 and sayaad.sources[1]=="Succubus" and sayaad.sources[2]=="Lash of Pain")
local bolt,melee,lash=imp.actions[1],sayaad.actions[1],sayaad.actions[2]
local mana={mana=115,pool=1000,regen=5,updated=0,manaCost=115,cd=2,share=.5}
ns.DemonMana(mana,0)
close(mana.ready,23)
ns.DemonMana(mana,1,400)
close(mana.ready,2)
close(mana.mana,205)
ns.DemonMana(mana,2)
close(mana.mana,95)
close(mana.ready,6)
assert(bolt.demon and melee.demon and lash.demon and bolt.cd==2 and lash.cd==12)
-- Haste rating combines with the matching speed multiplier. Lash has a fixed cooldown.
local speed={[19]=50,[59]=2,[60]=3,[62]=1}
close(build(ns.DemoFireBuild,500,false,speed).actions[1].cd,bolt.cd/(1.05*1.02*1.01))
local quicker=build(ns.DemoShadowBuild,500,false,speed)
close(quicker.actions[1].cd,melee.cd/(1.05*1.03))
close(quicker.actions[2].cd,lash.cd)
assert(ns.Enchants[931][62]==1 and ns.Enchants[2543][62]==1 and not ns.Enchants[34][62])
close(melee.miss,.065+.04)
close(melee.crit,.2-.048)
close(lash.miss,.085)
close(bolt.amount,(45.2+.571*(50+60))*1.30*1.10*1.03*1.10*1.10)
-- The pet inherits the stronger school, but Brand checks its own school.
local stronger=build(ns.DemoShadowBuild,600)
assert(stronger.actions[1].amount>melee.amount and stronger.actions[2].amount>lash.amount)
close(stronger.brandDamage,sayaad.brandDamage)
assert(build(ns.DemoFireBuild,600).brandDamage>imp.brandDamage)
for _,c in ipairs({ns.DemoFireBuild,ns.DemoShadowBuild}) do
    local base,set=build(c,500),build(c,500,true)
    close(set.brandDamage/base.brandDamage,1.05)
    for i,d in ipairs(set.actions) do close(d.amount/base.actions[i].amount,1.05) end
    assert(base.brandMax==6 and base.sources[base.brandIndex]=="Demonic Brand")
    base.brandCharges,base.brandSeed=6,1
    local totals={}
    close(ns.DemonBrandHit(base,base.actions[1],3,totals),base.brandDamage*1.5)
    assert(base.brandCharges==5)
    close(totals[base.brandIndex]*180,base.brandDamage*1.5)
end
-- Revelation guarantees an owner spell crit. It isn't a character stat
-- inherited by the demon, even when the owner is wielding the enchant.
local c=ns.DemoShadowBuild
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local enchanted=ns.Build(c)
c.gear[16].enchant=0
local plain=ns.Build(c)
close(enchanted.brandCrit,plain.brandCrit)
for i,d in ipairs(enchanted.actions) do
    if d.demon then close(d.crit,plain.actions[i].crit) end
end
-- EV-0336: demons take their share of spell damage against a creature type.
c.gear[7]=ns.Parse("item:10787") -- 14 spell damage against Humanoids
local ordinary=ns.Build(c)
c.mob=6
local versus=ns.Build(c)
for i,d in ipairs(versus.actions) do
    if d.demon then assert(d.amount>ordinary.actions[i].amount) end
end
print("Demon pet inheritance, school bonuses, gear and Brand charges passed")
