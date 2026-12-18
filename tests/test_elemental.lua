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
