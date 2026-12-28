local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local c=ns.Builds.Mage
for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
local cases=dofile("tests/mage_reference.lua")
assert(#cases==8 and c.race=="Gnome","Incomplete Mage reference matrix")
local failures,worst=0,0
for _,case in ipairs(cases) do
    c.rotation,c.talents=case.rotation,case.talents
    c.bookFireball=case.book and c.rotation=="fire"
    c.bookMissiles=case.book and (c.rotation=="fire" or c.rotation=="arcane")
    c.bookFrostbolt=case.book and c.rotation=="frost"
    for _,mode in ipairs({"self","raid"}) do
        c.preset,c.consumables=mode,mode=="raid"
        local result=ns.Run(c,"equipped",{},500,function() end)
        local diff=100*(result.dps/case[mode]-1)
        print(("%s%s %s  %.1f vs %.1f (%+.2f%%)"):format(c.rotation,case.book and " books" or "",mode,result.dps,case[mode],diff))
        if math.abs(diff)>5 then failures=failures+1 end
        worst=math.max(worst,math.abs(diff))
    end
end
print(("%d Mage cases outside 5%%. Worst %.2f%%"):format(failures,worst))
assert(failures==0,"Mage outside the 5% tolerance")
