local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function close(x,y) assert(math.abs(x-y)<1e-7,x.." vs "..y) end
local function kit(model,race)
    local c,fixture={},ns.Builds[model]
    for k,v in pairs(fixture) do c[k]=v end
    c.gear,c.talents={},{}
    for k,v in pairs(fixture.talents) do c.talents[k]=v end
    c.race,c.preset,c.consumables,c.areas=race,"self",false,{}
    for i,g in pairs(fixture.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
    return c
end
local function versus(s,excluded)
    local raw,actual={},{}
    local base=ns.DamageFight(s,173,raw)
    local dps=ns.Fight(s,173,actual)
    local sum=0
    for i,name in ipairs(s.sources) do
        local d=s.actions[i]
        local share=excluded[name] and 0 or 1-(d and d.guardianShare or 0)
        close(actual[i] or 0,(raw[i] or 0)*(1+.05*share))
        sum=sum+(actual[i] or 0)
    end
    assert(dps>base)
    close(sum,dps)
    ns.Fight(s,19)
    close(ns.Fight(s,173),dps)
end
local c=kit("Elemental","Dwarf")
c.family=7
assert(ns.TargetMob(c)==0 and not ns.Build(c).versus)
c.family=20
assert(ns.TargetMob(c)==0)
c.family=12
assert(ns.TargetMob(c)==1)
versus(ns.Build(c),{["Searing Totem"]=true})
c.mob=8
assert(not ns.Build(c).versus)
c.race,c.mob,c.family="WindshaperSkyborne",0,4
versus(ns.Build(c),{["Searing Totem"]=true})
c=kit("Hunter","Troll")
c.mob,c.rotation,c.hunterPet=1,"hawks",true
c.talents["Summon Hawk"]=1
versus(ns.Build(c),{Pet=true})
c.mob,c.family=4,0
local troll=ns.Build(c)
assert(troll.racialSpeed>1 and not troll.versus)
-- Isolate Elune's Light from the Night Elf base stat offsets.
local rogue=kit("Rogue","NightElf")
local original=ns.RaceStats.NIGHTELF
ns.RaceStats.NIGHTELF={}
rogue.talents["Adrenaline Rush"]=1
rogue.talents["Improved Slice and Dice"]=3
rogue.rotation="direct"
local direct=ns.Build(rogue).actions[1].crit
rogue.rotation="configurable"
close(ns.Build(rogue).actions[1].crit-direct,.1*15/180)
rogue.race="Troll"
assert(ns.Build(rogue).racialSpeed==1)
local cat=kit("Feral Cat","NightElf")
local trained=ns.Build(cat).actions[1].crit
cat.race="Neutral"
close(trained-ns.Build(cat).actions[1].crit,.1*15/180)
ns.RaceStats.NIGHTELF=original
local mage=kit("Mage","Neutral")
mage.rotation="fire"
local power=ns.Build(mage).ball.amount
mage.race="Orc"
assert(ns.Build(mage).ball.amount>power)
c=kit("Balance","NightElf")
c.preset="raid"
local function starfire(omit)
    local cast=ns.Build(c,nil,nil,omit)
    for i,name in ipairs(cast.sources) do if name=="Starfire" then return cast.actions[i].crit end end
end
close(starfire(),starfire("crit"))
c.talents["Moonkin Form"]=nil
close(starfire()-starfire("crit"),.03)
-- A damaging DoT rolls Touch of the Grave on landing, including a
-- cast with no initial damage. Neither its ticks nor an avoided cast roll.
for _,case in ipairs({{"Warlock","Corruption",.30},{"DPS Priest","Shadow Word: Pain",.30},
    {"Rogue","Garrote",.20},{"Prot Warrior","Rend",.20}}) do
    local build=kit(case[1],"Undead")
    local state=ns.Build(build)
    local found=false
    for i,name in ipairs(state.sources) do
        if name==case[2] then
            local d=state.actions[i]
            assert(d.dot and d.graveChance==case[3],name)
            found=true
        elseif name=="Sunder Armor" or name=="Demoralizing Shout" then
            assert(not state.actions[i].graveChance,name)
        end
    end
    assert(found,case[2])
    if case[1]=="Warlock" then
        local dot=state.wrack.dots[1]
        assert(state.wrack.graveChance and dot.step)
        -- Prevent all other rolls. Even a guaranteed proc roll and a
        -- zero ICD must yield exactly one drain from a single application.
        for _,d in ipairs(state.actions) do d.graveChance=nil end
        dot.miss,dot.graveChance,state.grave.icd=0,1,0
        ns.PrepareActions(state,12)
        ns.Fight(state,912)
        close(state.grave.total,state.grave.hit)
        dot.miss=1
        ns.Fight(state,912)
        close(state.grave.total,0)
    end
end
c=kit("Protection","Undead")
local s=ns.Build(c)
local totals={}
local dps=ns.Fight(s,77,totals)
assert(s.grave and totals[s.grave.index]>0 and s.grave.total<=12*s.grave.hit+1e-7)
assert(s.sources[s.grave.index]=="Touch of the Grave")
ns.Fight(s,78)
close(dps,ns.Fight(s,77))
c.race="Scourge"
close(dps,ns.Fight(ns.Build(c),77))
local human=ns.Build(ns.Profile(false,"self","Human"))
local dwarf=ns.Build(ns.Profile(false,"self","Dwarf"))
close(dwarf.hit-human.hit,.01)
close(dwarf.spellhit-human.spellhit,.01)
local c=ns.Profile(false,"self","Human")
ns.Items[999997]={11,0,{[53]=20},0,0,0,0,0,0}
local capped=ns.Build(c,11,ns.Parse("item:999997"))
assert(capped.procResist==0 and capped.resist==0)
print("Racial hit, damage by target, guardian exclusions and Undead drain passed")
