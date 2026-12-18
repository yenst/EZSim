local ns = {}
for line in io.lines("EZSim.toc") do
    if line:match("^UI/") then break end
    if line:match("%.lua$") then assert(loadfile(line))("EZSim",ns) end
end
for _,file in ipairs({"fixtures","golden_presets"}) do
    assert(loadfile("tests/"..file..".lua"))("EZSim",ns)
end
function ns.Profile(shock,preset,race)
    local gear={}
    for i,g in pairs(ns.Fixtures[shock and "holy_shock" or "unsealed_wrath"]) do
        gear[i]=ns.Parse("item:"..g[1]..":"..g[2])
    end
    preset=preset or "raid"
    return {gear=gear,preset=preset,consumables=preset=="raid",race=race or "Human",mob=0,family=0,areas={},talents={
        ["Divine Strength"]=5,["Improved Seals"]=5,["Divine Intellect"]=shock and 0 or 5,
        Benediction=5,Reverence=2,["Holy Conduit"]=2,["Sanctified Judgement"]=3,
        ["Divine Precision"]=shock and 2 or 0,Precision=shock and 0 or 1,["Improved Judgement"]=2,Conviction=3,
        ["Seal of Command"]=1,["Sacred Arbiter"]=1,["Two-Handed Weapon Specialization"]=3,
        Vengeance=3,["Champion of the Light"]=5,["Unsealed Wrath"]=shock and 0 or 1,
        ["Divine Favor"]=shock and 1 or 0,["Infusion of Light"]=shock and 1 or 0,
        ["Purifying Power"]=shock and 2 or 0,Vindication=shock and 3 or 0,
        ["Pursuit of Justice"]=shock and 1 or 2,Repentance=shock and 0 or 1,
        ["Unyielding Faith"]=shock and 0 or 1,["Holy Shock"]=shock and 1 or 0}}
end
return ns
