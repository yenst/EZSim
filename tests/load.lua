local ns = {}
for line in io.lines("EZSim.toc") do
    if line:match("^UI/") then break end
    if line:match("%.lua$") then assert(loadfile(line))("EZSim",ns) end
end
for _,file in ipairs({"fixtures","golden_presets"}) do
    assert(loadfile("tests/"..file..".lua"))("EZSim",ns)
end
function ns.Profile(shock,preset,race)
    local fixture=ns.Fixtures[shock and "holy_shock" or "unsealed_wrath"]
    local gear,talents={},{}
    for i,g in pairs(fixture.gear) do gear[i]=ns.Parse("item:"..g[1]..":"..g[2]) end
    for name,points in pairs(fixture.talents) do talents[name]=points end
    preset=preset or "raid"
    return {gear=gear,preset=preset,consumables=preset=="raid",race=race or "Human",mob=0,family=0,areas={},talents=talents}
end
return ns
