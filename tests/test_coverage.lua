local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local hunter=ns.Builds.Hunter
hunter.preset,hunter.consumables,hunter.areas="self",false,{}
for slot,g in pairs(hunter.gear) do hunter.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local old=ns.Build(hunter)
local new=ns.Build(hunter,10,ns.Parse("item:275619"))
assert(old.setCounts[143]==2 and new.setCounts[143]==1)
assert(ns.Sets[143][2][2][52]==2 and ns.Sets[143][2][2][53]==2)
local delta=0
for i=1,100 do
    local seed=104729*i+7919
    delta=delta+ns.Fight(new,seed)-ns.Fight(old,seed)
end
assert(delta<0,"Losing Devilsaur hit should cost DPS")
local c=ns.Profile(false,"self")
for _,id in ipairs({421,442,444}) do
    local key=ns.Sets[id][3]
    local n=id==442 and 2 or 3
    for i=1,n do
        ns.Items[999900+i]={1,id,{},0,0,0,0,0,0}
        c.gear[i]=ns.Parse("item:"..(999900+i))
    end
    local name=ns.Sets[id][1].." "..n.."pc"
    c.professions=nil
    assert(not ns.Build(c).bonuses[name])
    c.professions={[key]=true}
    assert(ns.Build(c).bonuses[name])
end
assert(ns.Procs[12791][1][7]==98 and ns.Procs[17705][1][8]==1)
assert(ns.Procs[12798][1][6][20]==165)
print("Devilsaur swap, profession gates and weapon effects passed")

-- Rebuild the three-piece Viper bonus from real, lower item-level pieces.
local wearer=ns.Profile(false,"self")
wearer.gear[5],wearer.gear[7]=ns.Parse("item:6473"),ns.Parse("item:10410")
local activated=ns.Build(wearer,8,ns.Parse("item:10411"))
assert(activated.setCounts[162]==3 and activated.bonuses["Embrace of the Viper 3pc"])
local plain=ns.Build(wearer)
assert(plain.setCounts[162]==2 and not plain.bonuses["Embrace of the Viper 3pc"])
assert(ns.Sets[162][2][2][3]==10 and ns.Sets[162][2][3][14]==10)

local function kit(name)
    local p=ns.Builds[name]
    p.preset,p.consumables,p.areas="self",false,{}
    for slot,g in pairs(p.gear) do p.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
    return p
end
local function action(s,name)
    for i,source in ipairs(s.sources) do if source==name then return s.actions[i] end end
end
local prot=kit("Protection")
assert(ns.Build(prot,10,ns.Parse("item:18326")).reflect==7)
assert(not ns.Build(wearer,10,ns.Parse("item:18326")).reflect)
prot.preset,prot.consumables="raid",{[12662]=true}
local report=ns.RunPlan(prot,{consumes=true},{},100,function() end)
assert(#report.consumes.entries==1 and report.consumes.entries[1].item==12662)
assert(ns.Build(prot).rune and not ns.Build(prot,nil,nil,ns.ConsumablesFor("Protection")[1].stats).rune)
local bear=kit("Feral Bear")
bear.preset="raid"
for key,name in pairs({thorns="Thorns",retAura="Retribution Aura"}) do
    assert(action(ns.Build(bear),name) and not action(ns.Build(bear,nil,nil,key),name))
end
hunter.talents["Lone Wolf"]=0
local pet=action(ns.Build(hunter,8,ns.Parse("item:226881")),"Pet")
assert(pet and pet.amount>0)
hunter.talents["Lone Wolf"]=1
assert(not action(ns.Build(hunter,8,ns.Parse("item:226881")),"Pet"))
local blade=ns.Build(wearer,16,ns.Parse("item:2801"))
assert(blade.perfected>0 and ns.Fight(blade,7919)>0)
local boots=ns.Build(wearer,8,ns.Parse("item:278238"))
assert(math.abs(boots.judgeCost/plain.judgeCost-.99)<1e-8)
print("Viper, individual consumables, reactive buffs, pet effects and weapon stacks passed")
