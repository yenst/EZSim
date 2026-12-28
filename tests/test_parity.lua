local ns=dofile("tests/load.lua")
local failures=0
local limit=arg[1]=="--strict" and 2 or 5
-- Additional 1,000-iteration WoWSims runs with the Holy Shock
-- requests' itemSwap removed and enableItemSwap=false, as on Live.
local extra=dofile("tests/extra_reference.lua")
for _,race in ipairs({"Human","Undead"}) do
    for _,shock in ipairs({false,true}) do
        for _,raid in ipairs({false,true}) do
            local c=ns.Profile(shock,raid and "raid" or "self",race)
            local key=race..(shock and "-holy_shock-HolyShock-holy_shock-" or "-default-Default-default-")
                ..(raid and "FullBuffs" or "NoBuffs").."-25.0yards-LongSingleTarget"
            local reference=assert(ns.Golden[key])
            local result=ns.Run(c,"equipped",{},1000,function() end)
            local diff=100*(result.dps/reference-1)
            print(("%s  %.1f vs %.1f (%+.1f%%)"):format(key,result.dps,reference,diff))
            if shock then
                local fixed=extra[race.."_"..c.preset]
                local delta=100*(result.dps/fixed-1)
                print(("  Fixed weapon %.1f vs %.1f (%+.1f%%)"):format(result.dps,fixed,delta))
                assert(math.abs(delta)<=2,"Holy Shock fixed-weapon comparison outside 2%")
            end
            if math.abs(diff)>limit then failures=failures+1 end
        end
    end
    -- Without Seal of Command, Auto keeps Righteousness up despite Unsealed Wrath.
    for _,preset in ipairs({"self","raid"}) do
        local c=ns.Profile(false,preset,race)
        c.talents["Seal of Command"]=nil
        local reference=extra[race.."NoCommand_"..preset]
        local result=ns.Run(c,"equipped",{},1000,function() end)
        local diff=100*(result.dps/reference-1)
        print(("%s %s without Seal of Command  %.1f vs %.1f (%+.1f%%)"):format(race,preset,result.dps,reference,diff))
        assert(math.abs(diff)<=2,"Single-seal comparison outside 2%")
    end
end
-- A permanently equipped Pummeler does not activate the swap-set twist.
for _,shock in ipairs({false,true}) do
    for _,preset in ipairs({"self","raid"}) do
        local c=ns.Profile(shock,preset,"Human")
        c.gear[16],c.gear[17]=ns.Parse("item:9449"),nil
        local key=(shock and "PummelerShock_" or "Pummeler_")..preset
        local result=ns.Run(c,"equipped",{},1000,function() end)
        local diff=100*(result.dps/extra[key]-1)
        print(("%s  %.1f vs %.1f (%+.2f%%)"):format(key,result.dps,extra[key],diff))
        assert(result.breakdown.Command>0 and result.breakdown.Righteousness>0 and not result.breakdown.Fury)
        if math.abs(diff)>limit then failures=failures+1 end
    end
end
-- Hybrid tank casts Holy Shock only while the mark is active when talented.
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local tank=ns.Builds.Protection
for slot,g in pairs(tank.gear) do tank.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]..":::::"..(g[3] or 0)) end
for _,ground in ipairs({0,2}) do
    tank.talents={["Divine Strength"]=5,Reverence=2,["Improved Seals"]=5,["Purifying Power"]=2,
        ["Divine Favor"]=1,["Holy Conduit"]=2,["Divine Precision"]=2,["Infusion of Light"]=1,
        ["Consecrated Ground"]=ground,["Holy Shock"]=1,Redoubt=5,Precision=3,["Sacred Duty"]=2,
        ["Templar's Bulwark"]=1,["Shield Specialization"]=2,Toughness=2,["Swift Judgement"]=1,
        ["Improved Righteous Fury"]=3,Anticipation=3,["Holy Shield"]=1,Reckoning=5,["Iron Creed"]=2-ground}
    for _,preset in ipairs({"self","raid"}) do
        tank.preset,tank.areas,tank.consumables=preset,{},preset=="raid" and {[12662]=true} or false
        local key=(ground==2 and "ShockGround_" or "ShockPlain_")..preset
        local result=ns.Run(tank,"equipped",{},1000,function() end)
        local diff=100*(result.dps/extra[key]-1)
        print(("%s  %.1f vs %.1f (%+.2f%%)"):format(key,result.dps,extra[key],diff))
        assert(result.breakdown["Holy Shock"]>0)
        if math.abs(diff)>limit then failures=failures+1 end
    end
end
assert(failures==0,failures.." preset(s) outside "..limit.."%")
