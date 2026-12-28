local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
assert(loadfile("tests/legacy_builds.lua"))("EZSim",ns)
local function kit(name)
    local c=ns.Builds[name]
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
    return c
end

local prot=kit("Protection")
local function block(stats,omit)
    ns.Items[999998]={11,0,stats,0,0,0,0,0,0}
    return ns.Build(prot,11,ns.Parse("item:999998"),omit).blockRate
end
prot.preset="raid" -- full Holy Shield coverage isolates rating changes
local base=block({})
-- Five rating points give 1% block. Thunder Clap slows the boss by 20%.
assert(math.abs(block({[23]=5})-base-.01/2.4)<1e-8)
assert(math.abs(block({[22]=10})-base-.004/2.4)<1e-8)
local fast=block({},"clap")
assert(math.abs(block({[23]=5},"clap")-fast-.005)<1e-8)
assert(math.abs(block({[22]=10},"clap")-fast-.002)<1e-8)

-- A Shieldsworn Holy Strike and Seal of Fury can each trigger the
-- equipped weapon even though neither can chain Windfury Totem.
local teebu=ns.Build(prot,16,ns.Parse("item:1728"))
local spells={}
for i,d in ipairs(teebu.actions) do spells[teebu.sources[i]]=d end
local seal=spells["Seal of Fury"]
assert(spells["Holy Strike"].ppmDamage==spells.White.ppmDamage and not spells["Holy Strike"].wind)
assert(seal.sealWeapon==spells.White.ppmDamage and seal.onSwing>0)
assert(spells.White.fury==seal and spells.Reckoning.fury==seal and not spells["Holy Strike"].fury)
assert(not spells.Consecration.weaponDamage and not spells["Judgement of Fury"].weaponDamage)
local totals={}
ns.Fight(teebu,42,totals)
assert(totals[teebu.ppmIndex]>0 and totals[seal.index]>0)
-- A two-handed damage proc rolls on Holy Strike as well as autos.
local thunder=ns.Build(prot,16,ns.Parse("item:17223"))
local gearProc
for i,name in ipairs(thunder.sources) do
    if name=="Gear procs" then gearProc=thunder.actions[i] end
end
assert(gearProc and gearProc.amount/gearProc.cd>200*1.5/60)

local mage=kit("Mage")
mage.gear={[16]=mage.gear[16]} -- isolate costs from dungeon-set mana procs
local a=ns.Build(mage).priority[1]
mage.talents["Arcane Concentration"]=0
local b=ns.Build(mage).priority[1]
assert(math.abs(a.cost/b.cost-(1-.10*(1-a.miss)))<1e-8)

-- Evocation multiplies Spirit regen only. MP5 still ticks normally.
local initial=ns.Build(mage)
ns.Items[999998]={11,0,{[31]=15},0,0,0,0,0,0}
local mp5=ns.Build(mage,11,ns.Parse("item:999998"))
assert(initial.restore==mp5.restore and math.abs(mp5.regen-initial.regen-3)<1e-8)

-- Same gear both ways. Only the 5pc Lightning Mastery cooldown changes.
local ele=kit("Elemental")
for i,id in ipairs({280963,280962,280961,280958,280960,16670,16671,16673}) do
    local slots={1,3,5,10,7,8,9,6}
    ele.gear[slots[i]]=ns.Parse("item:"..id)
end
local on=ns.Build(ele)
ns.Items[280960][2]=0
local off=ns.Build(ele)
ns.Items[280960][2]=2111
assert(on.masteryCD==90 and off.masteryCD==120)
assert(on.masteryChain.focus)
local gain=0
for i=1,100 do
    local seed=104729*i+7919
    local dps=ns.Fight(on,seed)
    assert(dps==ns.Fight(on,seed))
    gain=gain+dps-ns.Fight(off,seed)
end
assert(gain>0,"Elemental 5pc should gain damage on the reference loadout")
print("Protection rating, Mage Clearcasting and Elemental Mastery passed")

local lock=kit("Warlock")
local function warlockActions()
    local s=ns.Build(lock)
    local byName={}
    for i,d in ipairs(s.actions) do byName[s.sources[i]]=d end
    return byName,s
end
local w,build=warlockActions()
local pet,lash=w.Succubus,w["Lash of Pain"]
assert(pet.glance==.4 and math.abs(pet.miss-(.065+.08-(.17-lash.miss)*8/17))<1e-8)
assert(w["Bane of Doom"].agony==w["Bane of Agony"] and w["Bane of Agony"].amplify)
assert(w["Bane of Doom"].bonus==1 and w["Shadow Bolt"].vulnerability==.2)
assert(w.Corruption.shadow==.2 and not w.Immolate.shadow and not lash.shadow)
local first={}
local dps=ns.Fight(build,12345,first)
assert(first[pet.index]>0 and dps==ns.Fight(build,12345))
lock.talents["Malevolence"]=0
lock.talents["Pandemic"]=0
lock.talents["Amplify Curse"]=0
local plain=warlockActions()
assert(plain.Succubus.crit==pet.crit and plain["Lash of Pain"].crit<lash.crit)
assert(not plain["Bane of Agony"].amplify and plain["Bane of Doom"].bonus==.5)
print("Warlock Sayaad inheritance, vulnerability mask, Bane and Pandemic checks passed")
