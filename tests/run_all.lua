for _,name in ipairs({"engine","talent_editor","loadout","build_presets","catalog","racials","dungeon","tierone","other_sets","class_sets","caster_sets","relics","gear_more","gear_stats","avoidance","ravager","demon_pet","warlock_nightfall","spell_parity","warrior_parity","coverage","set_swaps","ret_extra","caster_extra","mage","elemental","rogue_extra","protection","rotations","hunter_rotations","melee_rotations","caster_rotations","rogue_consumes","consumables","procs","special","forever_items","enchants","models","raid","gains","perf","frames","addon","scheduler"}) do
    dofile("tests/test_"..name..".lua")
    if name=="addon" then
        assert(loadfile("tests/test_addon.lua"))(true)
        assert(loadfile("tests/test_addon.lua"))("daylight")
    end
end
