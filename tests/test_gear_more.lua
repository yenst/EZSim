local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function actions(model,id)
    local c=ns.Builds[model]
    c.preset,c.consumables,c.areas="self",false,{}
    c.gear={}
    local s=ns.Build(c,16,ns.Parse("item:"..id))
    local result={}
    for i,d in ipairs(s.actions) do result[s.sources[i]]=d end
    assert(ns.Fight(s,123456)>0)
    return result
end
local function compare(model,id)
    -- Same weapon and stats, without its spell modifier.
    ns.Items[999998]=assert(ns.Items[id])
    return actions(model,id),actions(model,999998)
end
local a,b=compare("Enhancement",280604)
assert(math.abs(a.Stormstrike.amount/b.Stormstrike.amount-1.10)<1e-10)
assert(a.White.amount==b.White.amount)
for _,model in ipairs({"Enhancement","Elemental"}) do
    a,b=compare(model,280607)
    assert(math.abs(a["Lightning Bolt"].crit-b["Lightning Bolt"].crit-.01)<1e-10)
    if model=="Elemental" then assert(a["Chain Lightning"].crit==b["Chain Lightning"].crit) end
end
print("Shaman quest weapon modifiers passed")

-- Check the registered proc rate and complete per-application damage.
local expected={
    [1482]={1.95,42},[3194]={1.95,70},[6681]={2.05,45},[6909]={2,84},[273841]={1.9,70},
    [870]={.95,322},[899]={1,15},[1982]={1.95,231},[3336]={.95,30},
    [3822]={1.95,35},[4449]={2.1,30},[5752]={2.05,30},[6831]={2,77},
    [10761]={2.95,42},[10772]={2,70},[13051]={1,150},[13054]={1,130},
    [274484]={2.1,168},[274952]={1.95,98},[274963]={1.45,168},
    [279895]={2.95,42},[282703]={4,21},[285102]={4.05,24},
    [286650]={1.95,90},[287005]={.6,670},
}
local function proc(id,slot,mob,family,preset)
    local c=ns.Builds.Enhancement
    c.preset,c.mob,c.family=preset or "self",mob,family
    c.gear={[16]=ns.Parse("item:280604")}
    local s=ns.Build(c,slot,ns.Parse("item:"..id))
    for _,p in ipairs(s.procs) do if p.id==id then return p end end
    error("Missing proc "..id)
end
for id,values in pairs(expected) do
    local p=proc(id,16)
    assert(ns.MeleeOnlyProc[id] and p.weapon and p.ppm==values[1] and p.damage==values[2],id)
end
assert(proc(274963,16,nil,3).damage==336)
assert(proc(867,10,8).damage==336 and proc(867,10,3).damage==112)
assert(proc(7284,10).chance==.1)
assert(proc(274609,1,1).damage==650 and proc(274609,1,3).damage==325)
assert(proc(1982,16,nil,nil,"raid").damage==231*1.1)
assert(proc(287005,16,nil,nil,"raid").damage==670)
assert(actions("Enhancement",285102)["Gear procs"])
assert(not actions("Elemental",285102)["Gear procs"])
print("Lower item level procs, target bonuses and melee gating passed")

local function equipment(name,id,slot,family)
    local c=ns.Builds[name]
    c.preset,c.consumables,c.areas,c.mob,c.family="self",false,{},nil,family
    c.gear={[16]=ns.Parse("item:280607")}
    return ns.Build(c,slot,ns.Parse("item:"..id))
end
local function find(s,id)
    for _,p in ipairs(s.procs) do if p.id==id then return p end end
end
local flask=proc(744,13,nil,8)
assert(flask.cd==300 and flask.duration==5 and flask.damage==2*proc(744,13,nil,1).damage)
assert(not find(equipment("Enhancement",10760,10,6),10760))
assert(proc(10760,10,nil,7).damage==4*.83)
assert(proc(274603,16).damage==1)
for _,id in ipairs({7747,274608}) do
    local tank=equipment("Protection",id,17)
    local p=assert(find(tank,id))
    assert(p.damage==(id==7747 and 93 or 40) and p.icd==(id==7747 and 0 or 3))
    assert(ns.LightningShieldProc[id])
end
local function regen(model,id,slot)
    ns.Items[999998]=assert(ns.Items[id])
    return equipment(model,id,slot).regen-equipment(model,999998,slot).regen
end
assert(math.abs(regen("Mage",7515,17)-800/180)<1e-8)
assert(math.abs(regen("DPS Warrior",4264,6)-30/180)<1e-8)
assert(regen("Rogue",4264,6)==0)
print("Breath of Fire, Swine Fists, incoming shields and resource use passed")

for _,id in ipairs({12797,13218}) do
    local loss=-regen("Prot Warrior",id,16)
    assert(loss>0)
    local enchanted=equipment("Prot Warrior",id..":1894",16).regen
    local plain=equipment("Prot Warrior","999998:1894",16).regen
    assert(plain>enchanted and plain-enchanted<loss,"Icy Chill overlap")
    assert(not equipment("Rogue",id,16).weaponSlow)
end
local cat=equipment("Feral Cat",19340,13)
-- Without usable mana only shifts in the Rune's opening window can fire.
cat.catMana,cat.catRegen,cat.catSpirit,cat.catInnervate,cat.catCasting=1,0,0,0,0
local totals={}
ns.Fight(cat,42,totals)
assert(totals.shifts==2)
cat.freeShift=nil
totals={}
ns.Fight(cat,42,totals)
assert(not totals.shifts)
print("Weapon slow overlap and Rune of Metamorphosis passed")

for _,model in ipairs({"Protection","Prot Warrior"}) do
    local s=equipment(model,7726,17)
    local found=false
    for i,name in ipairs(s.sources) do
        if name=="Scarlet Retribution" then
            local d=s.actions[i]
            local stance=model=="Prot Warrior" and .9 or 1
            assert(d.amount==14*stance and d.miss==0 and d.crit==0)
            assert(d.rollBase==14 and d.spread==14*.2 and d.rollScale==stance)
            assert(d.cd==1/(s.blockRate or .2))
            found=true
        end
    end
    assert(found)
end
for id,bonus in pairs({[9425]=.5,[9475]=.5,[2164]=1,[12583]=.5,[10628]=.75,[17075]=.75}) do
    local s=equipment("DPS Warrior",id,16)
    local white=s.white
    assert(white.fatal>0 and white.fatalBonus==white.fatal*bonus)
    if s.sunder then
        assert(s.sunder.fatal==white.fatal and white.fatalArmor[5]>white.fatalArmor[0])
    end
    local totals={}
    ns.Fight(s,42,totals)
    assert(totals[s.ppmIndex]>0)
    for _,d in ipairs(s.actions) do if d.fatal then d.fatalBonus=0 end end
    local flat={}
    ns.Fight(s,42,flat)
    assert(totals[s.ppmIndex]>flat[s.ppmIndex])
end
assert(not actions("Balance",2164)["Gear procs"])
local ret=ns.Build(ns.Profile(false,"self"),16,ns.Parse("item:9425"))
assert(math.abs(ret.fatalBonus-311*4/60*ret.physical*.5)<1e-8)
print("Scarlet Retribution and Fatal Wound passed")

local tank=ns.Builds["Prot Warrior"]
tank.gear={[16]=ns.Parse("item:280607"),[17]=ns.Parse("item:7726"),[13]=ns.Parse("item:272440")}
tank.areas={}
local normal=ns.Build(tank)
tank.areas={[10]=true}
local city=ns.Build(tank)
assert(math.abs(normal.blockBonus-.002)<1e-8 and math.abs(city.blockBonus-.004)<1e-8)
assert(normal.blockRate>.2 and city.blockRate>=normal.blockRate)
assert(city.blockRate*city.clapSwing<=city.bossHit+1e-9)
assert(normal.blockRate*normal.clapSwing<=normal.bossHit+1e-9)
local pal=ns.Builds.Protection
pal.gear=tank.gear
pal.areas={}
local boosted=ns.Build(pal)
ns.Items[999998]=ns.Items[272440]
local plain=ns.Build(pal,13,ns.Parse("item:999998"))
assert(boosted.blockWindow==15 and boosted.protection.swing==2 and boosted.openingBlock>0)
assert(boosted.regen==plain.regen and boosted.blockRate>plain.blockRate)
local first=ns.Fight(boosted,42)
ns.Fight(boosted,45)
assert(first==ns.Fight(boosted,42))
print("Stabilized area multiplier passed")

for _,model in ipairs({"Protection","Prot Warrior"}) do
    local tower=equipment(model,1204,17)
    local expected=(3+5*(1-.992^14))*.8/2*(model=="Prot Warrior" and .9 or 1)
    local found=false
    for i,name in ipairs(tower.sources) do
        if name=="Gear procs" then
            local d=tower.actions[i]
            assert(math.abs(d.amount/d.cd-expected)<1e-8)
            found=true
        end
    end
    assert(found)
end
assert(not equipment("Enhancement",1204,17).tower)
local marked=equipment("Protection",13143,11)
ns.Items[999998]=ns.Items[13143]
local bare=equipment("Protection",999998,11)
assert(marked.regen>bare.regen and marked.regen-bare.regen<22/180)
assert(not equipment("Elemental",13143,11).dragonMark)
print("The Green Tower and Mark of the Dragon Lord passed")

local ret=ns.Profile(false,"self")
ns.Items[999998]=ns.Items[869]
local plain=ns.Build(ret,16,ns.Parse("item:999998"))
local sword=ns.Build(ret,16,ns.Parse("item:869"))
local reduction=plain.armor-sword.armor
assert(reduction>60 and reduction<75)
local with,without=compare("Rogue",869)
assert(with.White.amount>without.White.amount)
assert(regen("Prot Warrior",5079,13)<0)
assert(not equipment("Rogue",5079,13).pullSlow)
print("Dazzling Longsword and Cold Basilisk Eye passed")
