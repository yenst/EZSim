for _,name in ipairs({"engine","dungeon","tierone","other_sets","class_sets","caster_sets","coverage","set_swaps","ret_extra","caster_extra","elemental","rogue_extra","protection","rotations","rogue_consumes","procs","special","enchants","models","raid","gains","perf","frames","addon","scheduler"}) do
    dofile("tests/test_"..name..".lua")
    if name=="addon" then assert(loadfile("tests/test_addon.lua"))(true) end
end
