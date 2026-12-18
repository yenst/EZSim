local ns=dofile("tests/load.lua")
ns.db,ns.profiles={},{}
local class,level,form="MAGE",20,nil
local known,crit,bonus={},0,0
local function trainAll(id) return true end
local function trainSelected(id) return known[id] end
-- Keep the mock APIs local to these tests when running the full suite.
local env=setmetatable({
    UnitClass=function() return class,class end,
    UnitLevel=function() return level end,
    UnitPowerMax=function() return 5000 end,
    UnitDamage=function() return 10,30 end,
    UnitAttackSpeed=function() return 2 end,
    UnitRangedDamage=function() return 2,10,20 end,
    GetCritChance=function() return crit end,
    GetSpellCritChance=function() return crit end,
    GetSpellBonusDamage=function() return bonus end,
    GetShapeshiftFormID=function() return form end,
    IsSpellKnown=trainSelected,
},{__index=_G})
setfenv(assert(loadfile("Scanner.lua")),env)("EZSim",ns)
local function estimate()
    local c=ns.LiveLeveling()
    local r=ns.LevelingEstimate(c)
    local total=0
    for _,v in pairs(r.breakdown) do total=total+v end
    assert(math.abs(total-r.dps)<1e-8 and r.dps>0 and r.dps<10000)
    return r
end
known[116]=true
local frost=estimate()
assert(frost.snapshot.spells.Frostbolt.id==116 and frost.breakdown.Frostbolt>0)
assert(not frost.breakdown.White and not frost.breakdown.Fireball)
known[205]=true
local second=estimate()
assert(second.snapshot.spells.Frostbolt.id==205 and second.dps>frost.dps)
bonus=20
assert(estimate().dps>second.dps)
bonus=0
class="WARRIOR"
local auto=estimate()
assert(math.abs(auto.dps-6.75)<3*auto.ci and not auto.breakdown["Heroic Strike"])
crit=20
local boosted=estimate()
assert(math.abs(boosted.dps-8.1)<3*boosted.ci and boosted.dps>auto.dps)
class,level="ROGUE",21
known={[1758]=true,[6761]=true,[5171]=true,[1329283]=true}
env.UnitAttackSpeed=function() return 2,1.5 end
env.UnitDamage=function() return 10,30,6,12 end
env.UnitAttackPower=function() return 150,20,-10 end
local slice=estimate()
assert(slice.snapshot.ap==160 and slice.snapshot.spells.Eviscerate.extra==21)
assert(slice.sliceUptime>0 and slice.sliceUptime<=95 and not slice.breakdown.Shank)
assert(slice.breakdown["Sinister Strike"])
assert(not slice.breakdown["Slice and Dice"])
env.C_UnitAuras={GetPlayerAuraBySpellID=function(id) return id==5171 end}
env.UnitAttackSpeed=function() return 2/1.2,1.5/1.2 end
assert(math.abs(estimate().dps-slice.dps)<.001,"live haste counted twice")
env.C_UnitAuras=nil
env.UnitAttackSpeed=function() return 2,1.5 end
ns.db.levelingSlice=false
local plain=estimate()
assert(not plain.sliceUptime and plain.breakdown.Eviscerate>(slice.breakdown.Eviscerate or 0))
assert(plain.breakdown.White<slice.breakdown.White and plain.breakdown["Off hand"]<slice.breakdown["Off hand"])
ns.db.levelingSlice=nil
known[5171]=nil
assert(estimate().dps==plain.dps)
known[5171]=true
level=24
local shank=estimate()
assert(shank.breakdown.Shank and shank.snapshot.spells.Shank.extra==15)
local c=shank.snapshot
c.dagger=true
c.spells.Backstab={base=10,cost=60}
assert(ns.LevelingEstimate(c).breakdown.Backstab)
c.offDagger=true
c.spells.Mutilate={cost=60,extra=88}
assert(ns.LevelingEstimate(c).breakdown.Mutilate)
env.UnitAttackSpeed=function() return 2 end
env.UnitDamage=function() return 10,30 end
env.IsSpellKnown=nil
env.C_SpellBook={IsSpellKnown=trainAll}
for name in pairs(ns.Models) do
    class=name
    for _,lv in ipairs({1,10,25,40,59}) do
        level=lv
        local r=estimate()
        for key,spell in pairs(r.snapshot.spells) do assert(key=="Seal of Command" or spell.base>0) end
    end
end
class="DRUID"
form=1
local cat=estimate()
assert(cat.breakdown.Shred and cat.breakdown.Rake and cat.breakdown.Rip)
level=20
env.C_SpellBook.IsSpellKnown=function(id) return id~=5221 end
assert(estimate().breakdown.Claw)
env.C_SpellBook.IsSpellKnown=trainAll
level=59
form=5
assert(estimate().breakdown.Maul)
class="PALADIN"
local ret=estimate()
assert(ret.breakdown.Command and ret.breakdown.Judgement and not ret.breakdown.Righteousness)
assert(ret.snapshot.spells.Judgement.id==20965)
ret.snapshot.talents["Improved Seals"]=3
assert(ns.LevelingEstimate(ret.snapshot).dps>ret.dps)
class="SHAMAN"
ns.db.liveModel="Enhancement"
assert(estimate().breakdown["Earth Shock"])
level=60
assert(not ns.Leveling())
print("Leveling estimates passed for nine classes")
