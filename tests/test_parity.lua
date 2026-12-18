local ns=dofile("tests/load.lua")
local failures=0
local limit=arg[1]=="--strict" and 2 or 5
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
            if math.abs(diff)>limit then failures=failures+1 end
        end
    end
end
assert(failures==0,failures.." preset(s) outside "..limit.."%")
