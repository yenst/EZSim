local ns=dofile("tests/load.lua")
local failures=0
local limit=arg[1]=="--strict" and 2 or 5
-- Additional 1,000-iteration WoWSims 415a7577 runs with the Holy Shock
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
assert(failures==0,failures.." preset(s) outside "..limit.."%")
