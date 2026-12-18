-- Isolate gear changes on the same level 63 zero-resistance target as
-- WoWSims spell_hit_school_test.go and resist_coefficient_test.go.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function kit(name)
    local c=ns.Builds[name]
    c.preset,c.consumables,c.areas="self",false,{}
    ns.Items[999998]={13,0,{},2,1,2,10,20,0}
    c.gear={[16]=ns.Parse("item:999998")}
    return c
end
local function spells(c,piercing,hit)
    ns.Items[999999]={11,0,{[12]=piercing,[17]=hit or 0},0,0,0,0,0,0}
    local s=ns.Build(c,11,ns.Parse("item:999999"))
    local result={}
    for i,name in ipairs(s.sources) do result[name]=s.actions[i] end
    return result
end
local function equal(x,y) assert(math.abs(x-y)<1e-10, x.." vs "..y) end
local mage=kit("Mage")
mage.talents={}
local frost=spells(mage,0).Frostbolt
equal(frost.miss,.17)
equal(spells(mage,0,160).Frostbolt.miss,.01)
equal(spells(mage,0,170).Frostbolt.miss,0)
equal(spells(mage,0,180).Frostbolt.miss,0)
equal(spells(mage,5).Frostbolt.amount,frost.amount)
equal(spells(mage,5).Frostbolt.miss,.17-5/600)
local bonus=1+15/514
equal(spells(mage,15).Frostbolt.amount,frost.amount*bonus)
local priest=kit("DPS Priest")
local base,pierced=spells(priest,0),spells(priest,15)
equal(pierced["Shadow Word: Pain"].amount,base["Shadow Word: Pain"].amount)
equal(pierced["Mind Blast"].amount,base["Mind Blast"].amount*bonus)
equal(pierced["Mind Blast"].miss,base["Mind Blast"].miss)
equal(pierced["Mind Flay"].amount,base["Mind Flay"].amount*bonus)
equal(pierced["Mind Flay"].miss,math.max(0,base["Mind Flay"].miss-15/600))
local balance=kit("Balance")
base,pierced=spells(balance,0),spells(balance,15)
equal(pierced["Insect Swarm"].amount,base["Insect Swarm"].amount*bonus)
assert(pierced.Moonfire.amount>base.Moonfire.amount and pierced.Moonfire.amount<base.Moonfire.amount*bonus)
local ele=kit("Elemental")
base,pierced=spells(ele,0),spells(ele,15)
equal(pierced["Searing Totem"].amount,base["Searing Totem"].amount)
assert(pierced["Flame Shock"].amount>base["Flame Shock"].amount)
print("Caster hit cap, binary hit, piercing and periodic damage passed")
local gnome=ns.Build(mage)
local intel=ns.RaceStats.GNOME.Intellect
mage.race="Neutral"
local neutral=ns.Build(mage)
equal(gnome.pool,(neutral.pool+15*intel)*1.05)
assert(gnome.priority[1].cost<neutral.priority[1].cost)
print("Expansive Mind and Eureka passed")
mage.gear[16].enchant=8217
local enchanted=ns.Build(mage).priority[1]
local d=neutral.priority[1]
local chance=.08*(1-d.crit)*(1-d.miss)
equal(enchanted.crit,d.crit+(1-d.crit)*chance/(1+chance))
print("Mage Revelation proc eligibility passed")
