for _,name in ipairs({"engine","perf","frames","addon","scheduler"}) do
    dofile("tests/test_"..name..".lua")
end
