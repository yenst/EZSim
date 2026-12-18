for _,name in ipairs({"engine","dungeon","tierone","set_swaps","ret_extra","caster_extra","elemental","rogue_extra","protection","rotations","rogue_consumes","procs","models","raid","gains","perf","frames","addon","scheduler"}) do
    dofile("tests/test_"..name..".lua")
    if name=="addon" then assert(loadfile("tests/test_addon.lua"))(true) end
end
