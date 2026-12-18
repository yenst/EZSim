local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds["Prot Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local function actions(slot,id)
    local s=ns.Build(c,slot,id and ns.Parse("item:"..id))
    local byName={}
    for i,name in ipairs(s.sources) do byName[name]=s.actions[i] end
    return byName
end
local trained=actions()
assert(trained["Shield Slam"].missRefund==.8*17)
assert(trained["Heroic Strike"].missRefund==.8*12)
assert(trained["Revenge"].missRefund==.8*2)
assert(trained["Revenge"].index<trained["Shield Slam"].index)
assert(trained["Sunder Armor"].cd>0)
local held=actions(17,15989)
assert(not held["Off hand"] and not held["Shield Slam"] and held["Sunder Armor"].cd>0)
assert(actions(17,18826)["Gear procs"])
local dual=actions(17,272598)
assert(dual["Sunder Armor"].cd==0 and dual.Rend and not dual["Shield Slam"])
c.bookHeroic=true
local heroic=actions()
assert(heroic["Heroic Strike"].amount>trained["Heroic Strike"].amount)
assert(heroic.Revenge.amount==trained.Revenge.amount)
c.bookRevenge=true
assert(actions().Revenge.amount>trained.Revenge.amount)
c.preset,c.consumables="raid",true
local raid=actions()
assert(raid["Heroic Strike"].wind==raid.Windfury.index)
assert(raid["Sunder Armor"] and raid["Shield Slam"].wind)
print("Protection Warrior trained and book ranks, rage, queue and Windfury passed")

c=ns.Builds["DPS Warrior"]
c.preset,c.consumables,c.areas="self",false,{}
for i,g in pairs(c.gear) do c.gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
local fury=actions()
assert(fury["Heroic Strike"].missRefund==.8*fury["Heroic Strike"].cost)
assert(fury["Heroic Strike"].bonus==fury.Bloodthirst.bonus)
local shield=actions(17,18826)
assert(not shield["Gear procs"] and not shield["Off hand"])
for _,id in ipairs({10626,280023}) do
    local two=actions(16,id)
    local spear=two["Spearing Strike"]
    assert(not two["Off hand"] and two.White.threshold==40)
    assert(spear.untilTime==144 and two.Rend.untilTime==144)
    assert(spear.stanceCap==25 and two.Overpower.stanceCap==25 and two.Rend.stanceCap==25)
    assert(math.abs(two.Bloodthirst.crit-spear.crit-.03)<1e-8)
end
print("DPS Warrior two-handed stance weaving and execute phase passed")
