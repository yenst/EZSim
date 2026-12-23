local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Elemental
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do
    c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
end
local function check(s)
    local chain,shock=s.priority[1],s.priority[2]
    assert(s.sources[chain.index]=="Chain Lightning" and s.sources[shock.index]=="Flame Shock")
    assert(math.abs(chain.cd-chain.cast-6)<1e-8)
    return chain.cast
end
local cast=check(ns.Build(c))
ns.Items[999998]={11,0,{[19]=100},0,0,0,0,0,0}
assert(check(ns.Build(c,11,ns.Parse("item:999998")))<cast)
print("Elemental priority and cast-completion cooldown passed")
local pool=ns.Build(c).pool
c.talents["Ancestral Knowledge"]=5
assert(ns.Build(c).pool>pool)
c.talents["Mental Quickness"]=1
local bolt=ns.Build(c).priority[1].amount
c.talents["Mental Dexterity"]=3
assert(ns.Build(c).priority[1].amount>bolt)

c=ns.Builds.Enhancement
c.preset,c.consumables,c.areas="self",false,{}
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
local base=ns.Build(c).maelstrom
c.talents["Call of Thunder"],c.talents["Lightning Overload"],c.talents["Elemental Fury"]=1,2,3
local hybrid=ns.Build(c)
assert(math.abs(hybrid.maelstrom.crit-base.crit-.05)<1e-8)
assert(math.abs(hybrid.maelstrom.amount/base.amount-1.10)<1e-8)
local checked=0
for i,name in ipairs(hybrid.sources) do
    if name=="Earth Shock" or name=="Lightning Bolt" or name=="Fire Nova" or name=="Flame Shock" then
        assert(hybrid.actions[i].bonus==.8,name)
        checked=checked+1
    end
end
assert(checked==4)
print("Shared Shaman stat, lightning and crit talents passed")
