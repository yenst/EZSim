local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function kit(model)
    local c=ns.Builds[model]
    c.preset,c.consumables,c.areas="raid",false,{}
    for slot,g in pairs(c.gear) do
        c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
    end
    return c
end
local function action(s,want)
    for i,name in ipairs(s.sources) do if name==want then return s.actions[i] end end
    error(want)
end
local function close(a,b) assert(math.abs(a-b)<1e-8,a.." vs "..b) end

-- Temporary enchants are conditional on the weapon after the candidate
-- swap. Holding an incompatible item must also give a zero omission gain.
local function delta(c,id,slot,weapon,name,stat)
    local g=ns.Parse("item:"..weapon)
    c.consumables=false
    local bare=action(ns.Build(c,slot,g),name)[stat]
    c.consumables={[id]=true}
    local item=ns.ConsumablesFor(c.model,c.consumables)[1]
    close(action(ns.Build(c,slot,g,item.stats),name)[stat],bare)
    return action(ns.Build(c,slot,g),name)[stat]-bare
end
local c=kit("DPS Warrior")
assert(delta(c,12643,16,10626,"White","amount")>0)
close(delta(c,12643,16,647,"White","amount"),0)
assert(delta(c,12404,17,2164,"Off hand","amount")>0)
close(delta(c,12404,17,12794,"Off hand","amount"),0)
-- The potion gives 60 Strength for two 20s windows, exactly once.
local _,stats=ns.ConsumablesFor(c.model,{[13442]=true})
close(stats[0],60*40/180)
c.consumables={[13442]=true}
ns.Items[999998]={11,0,{},0,0,0,0,0,0}
local item=ns.Parse("item:999998")
local buffed=ns.Build(c,11,item).white.amount
c.consumables=false
ns.Items[999998][3][0]=stats[0]
close(ns.Build(c,11,item).white.amount,buffed)
c=kit("Mage")
close(delta(c,277502,16,812,"Fireball","crit"),.01)
close(delta(c,277502,16,10797,"Fireball","crit"),0)

c=kit("Enhancement")
c.consumables={[12217]=true}
local hot=ns.Build(c)
assert(hot.chiliProc and hot.chiliProc.icd==10)
assert(hot.stormstrike.chiliChance==.05 and hot.actions[1].chiliChance==.05)
assert(not hot.flameShock.chiliChance and not action(hot,"Magma Totem").chiliChance)
local damage={}
local dps=ns.Fight(hot,42,damage)
assert(damage[hot.chiliProc.index]>0 and hot.chiliProc.total<=18*hot.chiliProc.hit)
ns.Fight(hot,159)
close(ns.Fight(hot,42),dps)
local plain=ns.Build(c,nil,nil,ns.ChiliStats)
close(dps-ns.Fight(plain,42),damage[hot.chiliProc.index])

c=ns.Profile(false,"raid","Human")
c.professions={Engineering=true}
local ret=ns.Build(c)
local grenade,sapper={},{}
ns.Fight(ret,42,sapper)
assert(ret.rune and ret.manaPotion and ret.spellblasting)
assert(not ns.Build(c,nil,nil,ns.RuneStats).rune)
assert(not ns.Build(c,nil,nil,ns.ManaPotionStats).manaPotion)
assert(sapper[19]>0 and ns.Sources[19]=="Goblin Sapper Charge")
ns.Fight(ns.Build(c,nil,nil,ns.SapperStats),42,grenade)
assert(grenade[19]==0)
close(grenade[16],1.5*sapper[16])
c.professions={}
assert(not ns.Build(c).sapper)
print("Consumable hand restrictions, single Strength bonus, Chili and explosive cooldowns passed")
