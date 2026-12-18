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
local function estimateSheet(c)
    local r=ns.Run(c,"equipped",{},500,function() end)
    r.snapshot=c
    return r
end
local function estimate()
    local c=ns.LiveLeveling()
    local r=estimateSheet(c)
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
assert(estimateSheet(c).breakdown.Backstab)
c.offDagger=true
c.spells.Mutilate={cost=60,extra=88}
assert(estimateSheet(c).breakdown.Mutilate)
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
assert(estimateSheet(ret.snapshot).dps>ret.dps)
class="SHAMAN"
ns.db.liveModel="Enhancement"
assert(estimate().breakdown["Earth Shock"])
class,level="ROGUE",21
env.GetInventoryItemLink=function(_,slot)
    if slot==16 then return "item:25" elseif slot==11 then return "item:1156" end
end
env.UnitAttackPower=function() return 100,0,0 end
env.C_UnitAuras={GetPlayerAuraBySpellID=function(id) return id==5242 or id==23028 end}
local live=ns.Snapshot()
assert(live.active.arcane and live.preset=="self" and not live.consumables)
assert(#ns.Candidates(live,"item:1076")==2)
assert(not pcall(ns.Candidates,live,"item:13098"))
local raid=ns.LevelProfile(live,{levelPreset="raid",levelConsumes=true})
local list=ns.Candidates(raid,"item:25")
list[2]=ns.Candidates(raid,"item:1482")[1]
local result=ns.RunPlan(raid,{buffs=true,consumes=true},list,100,function() end)
assert(result.rows[1].delta>0 and result.rows[2].delta==0)
assert(#result.buffs.entries==4 and #result.consumes.entries==2)
assert(result.buffs.total>0 and result.consumes.total>0)
for _,e in ipairs(result.buffs.entries) do
    if e.name=="Battle Shout" then assert(e.dps==0) end
end
assert(live.gear[16].id==25 and live.ap==100 and live.preset=="self")
class,form="DRUID",1
env.UnitAttackSpeed=function() return 1 end
env.GetInventoryItemLink=function(_,slot) if slot==16 then return "item:19323" end end
local catSheet=ns.Snapshot()
local paw=ns.Build(catSheet).actions[1].amount
catSheet.preset,catSheet.buffList="party",{{stats={[14]=14}}}
assert(math.abs(ns.Build(catSheet).actions[1].amount-paw-.75)<.00001)
class,form="HUNTER",nil
env.C_UnitAuras=nil
local hunter=ns.LevelProfile(ns.Snapshot(),{levelPreset="raid"})
assert(hunter.spells["Arcane Shot"].cost>0)
local shot=ns.Build(hunter).actions[1].amount
assert(ns.Build(hunter,nil,nil,hunter.buffList[3].stats).actions[1].amount<shot)
assert(ns.Build(hunter,nil,nil,hunter.buffList[1].stats).actions[1].amount==shot)
level=60
assert(not ns.Leveling())
print("Leveling estimates passed for nine classes")
