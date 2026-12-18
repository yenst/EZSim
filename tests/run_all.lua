for _,name in ipairs({"engine","leveling","models","raid","gains","perf","frames","addon","scheduler"}) do
    dofile("tests/test_"..name..".lua")
    if name=="addon" then assert(loadfile("tests/test_addon.lua"))(true) end
end
