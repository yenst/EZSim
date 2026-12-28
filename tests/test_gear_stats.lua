local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function close(x,y) assert(math.abs(x-y)<1e-8,tostring(x).." vs "..tostring(y)) end
local function item(id) return ns.Parse("item:"..id) end
local function character(model,weapon)
    local c=ns.Builds[model]
    c.preset,c.consumables,c.areas="self",false,{}
    c.gear={[16]=item(weapon)}
    return c
end
local function action(s,name)
    for i,d in ipairs(s.actions) do if s.sources[i]==name then return d end end
    error("Missing "..name)
end
local function proc(s,id)
    for _,p in ipairs(s.procs) do if p.id==id then return p end end
    error("Missing proc "..id)
end

-- Skills belong to the weapon family and do not depend on which hand
-- provides the bonus. The off hand here is a sword, the main a dagger.
local rogue=character("Rogue",12590)
rogue.gear[17]=item(13246)
local base=ns.Build(rogue)
local daggers=ns.Build(rogue,16,item(21126))
assert(daggers.skill==3 and daggers.offSkill==0)
close(action(daggers,"White").glanceFactor,.77)
close(action(daggers,"Off hand").glanceFactor,.65)
close(action(base,"White").miss-action(daggers,"White").miss,.009)
close(action(base,"Off hand").miss,action(daggers,"Off hand").miss)
local swords=ns.Build(rogue,17,item(278447))
assert(swords.skill==0 and swords.offSkill==1)
close(action(swords,"Off hand").glanceFactor,.69)
close(action(base,"Off hand").miss-action(swords,"Off hand").miss,.003)
local hands=ns.Build(rogue,10,item(14551))
assert(hands.skill==1 and hands.offSkill==1)
local dual=character("DPS Warrior",12590)
dual.gear[17]=item(278447)
assert(ns.Build(dual).offSkill==1)
local two=ns.Build(dual,16,item(2915))
assert(two.skill==1 and two.offSkill==0)
close(ns.WeaponMiss(4),.072)
close(ns.WeaponMiss(5),.06)

-- Paw skill replaces equipped weapon skill. Neither bonuses to maces
-- nor the off-hand equipped before a two-handed swap carry over.
for _,model in ipairs({"Feral Cat","Feral Bear"}) do
    local c=character(model,2915)
    local before,after=ns.Build(c),ns.Build(c,7,item(9414))
    assert(before.skill==0 and after.skill==1)
    close(action(before,"White").miss-action(after,"White").miss,.003)
    close(action(after,"White").glanceFactor,.69)
end
local hunter=character("Hunter",12784)
hunter.gear[18]=item(18713)
local noSkill,bow=ns.Build(hunter),ns.Build(hunter,10,item(280026))
assert(bow.rangedSkill==1 and bow.skill==0)
close(action(noSkill,"Auto Shot").miss-action(bow,"Auto Shot").miss,.002)
close(action(noSkill,"Melee").miss,action(bow,"Melee").miss)
hunter.gear[18]=item(280020)
assert(ns.Build(hunter,10,item(280026)).rangedSkill==0)

-- Dodge and parry use different rating divisors. Defense from Genesis
-- Raiment supplies both dodge and miss, independently of armor.
local warrior=character("Prot Warrior",12774)
warrior.gear[17]=item(7726)
local tank=ns.Build(warrior)
close(tank.bossHit-ns.Build(warrior,13,item(4130)).bossHit,.01)
close(ns.Build(warrior,10,item(12639)).parry-tank.parry,.01)
close(ns.Build(warrior,7,item(12935)).avoidance-tank.avoidance,.024)
close(tank.bossHit-ns.Build(warrior,3,ns.Parse("item:12846:2545")).bossHit,.01)
local bear=character("Feral Bear",18531)
local before=ns.Build(bear)
close(before.bear.land-ns.Build(bear,13,item(4130)).bear.land,.01)
ns.Items[999893]={1,493,{},0,0,0,0,0,0}
for i=1,3 do bear.gear[i]=item(999893) end
close(before.bear.land-ns.Build(bear).bear.land,15*.0008)

local ret=ns.Profile(false,"self","Human")
-- Skullcrusher Mace of the Sorcerer has a separate base damage range.
-- Apply the suffix before the enchant and preserve the ordinary item row.
local sorcerer=ns.Parse("item:1608:0:::::12906")
local caster=ns.Build(ret,16,sorcerer)
local ordinary=ns.Build(ret,16,item(1608))
local enchanted=ns.Build(ret,16,ns.Parse("item:1608:1897:::::-12906"))
assert(caster.min==35 and caster.max==66 and caster.sp>ordinary.sp)
assert(enchanted.min==40 and enchanted.max==71 and enchanted.sp==caster.sp)
assert(ordinary.min==53 and ordinary.max==99)
local physical=ns.Build(ret,16,ns.Parse("item:1608:0:::::12718"))
assert(physical.min==ordinary.min and physical.max==ordinary.max)

-- Identical item IDs can have different damage in each hand. Deep Wounds
-- scales with the base weapon hit independently of the attack power term.
local pair=character("DPS Warrior",1608)
pair.gear[17]=item(1608)
local both=ns.Build(pair)
for _,slot in ipairs({16,17}) do
    local reduced=ns.Build(pair,slot,sorcerer)
    local changed,unchanged="White","Off hand"
    if slot==17 then changed,unchanged=unchanged,changed end
    assert(action(reduced,changed).amount<action(both,changed).amount)
    close(action(reduced,changed).wound/action(both,changed).wound,(35+66)/(53+99))
    close(action(reduced,unchanged).amount,action(both,unchanged).amount)
    close(action(reduced,unchanged).wound,action(both,unchanged).wound)
end
pair.gear[17]=sorcerer
close(action(ns.Build(pair,17,item(1608)),"Off hand").amount,action(both,"Off hand").amount)
local axe=ns.Build(pair,16,ns.Parse("item:1639:0:::::12905"))
assert(axe.two and axe.min==63 and axe.max==95)
assert(ns.Items[1608][7]==53 and ns.Items[1608][8]==99)

local hammer=proc(ns.Build(ret,16,item(10626)),10626)
assert(hammer.ap==102 and hammer.haste==.06 and hammer.castHaste==0 and hammer.hand==16)
for _,v in ipairs({{13246,8,100,100},{18348,3,30,36}}) do
    local id,target,ap,bonus=unpack(v)
    ret.mob=target
    local p=proc(ns.Build(ret,16,item(id)),id)
    assert(p.hand==16 and p.ap==ap+bonus and p.stats[14]==ap+bonus)
    ret.mob=0
    assert(proc(ns.Build(ret,16,item(id)),id).ap==ap)
end

-- Speed effects distinguish melee, ranged and casting speed.
local normal=ns.Build(ret,13,item(12846))
local spider=ns.Build(ret,13,item(22954))
local scrolls=ns.Build(ret,13,item(19343))
close(spider.castSpeed,normal.castSpeed)
close(spider.haste-normal.haste,.20*30/180)
close(scrolls.haste-normal.haste,.25*20/180)
close(scrolls.castSpeed-normal.castSpeed,.33*20/180)
local mage=character("Mage",22383)
local function fireball(id) return action(ns.Build(mage,13,item(id)),"Fireball") end
local plain=fireball(12846)
close(fireball(22954).cast,plain.cast)
close(plain.cast/fireball(19339).cast,1+.33*20/180)
local gain=fireball(22268).amount-plain.amount
assert(gain>0)
mage.mob=3
close(fireball(22268).amount-plain.amount,2*gain)
print("Hand, paw and bow skills, avoidance, speed effects and target-specific procs passed")
