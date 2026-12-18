-- Report the same per-source totals as the addon for the unbuffed fixtures.
local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
assert(loadfile("tests/wrack_build.lua"))("EZSim",ns)
ns.Builds.Wrack=ns.WrackBuild
assert(loadfile("tests/destruction_build.lua"))("EZSim",ns)
ns.Builds.Destruction=ns.DestructionBuild
assert(loadfile("tests/demo_fire_build.lua"))("EZSim",ns)
assert(loadfile("tests/demo_shadow_build.lua"))("EZSim",ns)
ns.Builds.DemoFire,ns.Builds.DemoShadow=ns.DemoFireBuild,ns.DemoShadowBuild
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do
        c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0))
    end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
for name,c in pairs(ns.Builds) do
    local s,totals=ns.Build(c),{}
    for i=1,500 do ns.Fight(s,104729*i+7919,totals) end
    for i,label in ipairs(s.sources or ns.Sources) do
        if (totals[i] or 0)>0 then print(name,label,totals[i]/500) end
    end
end
