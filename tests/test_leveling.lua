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
assert(math.abs(auto.dps-6.75)<1e-6 and not auto.breakdown["Heroic Strike"])
crit=20
assert(math.abs(estimate().dps-8.1)<1e-6)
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
assert(estimate().breakdown.Claw)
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
