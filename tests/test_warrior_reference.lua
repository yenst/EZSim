-- Every DPS Warrior rotation, gear phase and buff preset against 1,000 Go fights.
local ns=dofile("tests/load.lua")
local failures,worst=0,0
local cases=dofile("tests/warrior_reference.lua")
assert(#cases==60,"Incomplete Warrior reference matrix")
for _,case in ipairs(cases) do
    local gear={}
    for slot,item in pairs(case.gear) do gear[slot]=ns.Parse(("item:%d:%d:::::%d"):format(unpack(item))) end
    local c={class="WARRIOR",model="DPS Warrior",rotation=case.rotation,race=case.race,talents=case.talents,gear=gear,
        preset=case.preset,consumables=case.preset=="raid",mob=0,family=0,areas={}}
    local dps=ns.Run(c,"equipped",{},500,function() end).dps
    local difference=100*(dps/case.dps-1)
    print(("%s  %.1f vs %.1f (%+.1f%%)"):format(case.name,dps,case.dps,difference))
    if math.abs(difference)>5 then failures=failures+1 end
    worst=math.max(worst,math.abs(difference))
end
print(("%d warrior cases outside 5%%. Worst %.1f%%"):format(failures,worst))
assert(failures==0,"DPS Warrior outside the 5% tolerance")
