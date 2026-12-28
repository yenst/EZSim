local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local function swap(c,slot,id)
    local item=ns.Parse("item:"..c.gear[slot].id..":"..id)
    return ns.Build(c,slot,item)
end
local function action(s,name)
    for i,d in ipairs(s.sources) do if d==name then return s.actions[i] end end
end
local function result(s)
    local total=0
    for i=1,40 do total=total+ns.Fight(s,104729*i) end
    return total/40
end
for _,c in ipairs({ns.Profile(false,"self"),ns.Builds.Rogue}) do
    c.gear[16].enchant=0
    if c.gear[17] then c.gear[17].enchant=0 end
    local plain=result(ns.Build(c))
    for _,id in ipairs({36,803,1898,1897}) do
        assert(result(swap(c,16,id))>plain,id)
    end
    c.mob=1
    assert(result(swap(c,16,912))==plain)
    assert(result(swap(c,16,853))>plain)
    c.mob=2
    assert(result(swap(c,16,912))>plain)
end
local rogue=ns.Builds.Rogue
local mh,oh=swap(rogue,16,803),swap(rogue,17,803)
assert(action(mh,"White").ppmDamage>action(oh,"White").ppmDamage)
assert(action(oh,"Off hand").ppmDamage>action(mh,"Off hand").ppmDamage)
assert(result(oh)>result(ns.Build(rogue)))
local hunter=ns.Builds.Hunter
local plain,scope=swap(hunter,18,0),swap(hunter,18,664)
assert(action(scope,"Auto Shot").amount>action(plain,"Auto Shot").amount)
assert(action(scope,"Melee").amount==action(plain,"Melee").amount)
assert(action(swap(hunter,18,8720),"Auto Shot").crit>action(plain,"Auto Shot").crit)
local mage=ns.Builds.Mage
mage.mob=7
assert(result(swap(mage,16,7210))>result(swap(mage,16,0)))
assert(result(swap(mage,16,7942))>result(swap(mage,16,0)))
for _,name in ipairs({"Protection","Prot Warrior"}) do
    assert(action(swap(ns.Builds[name],17,1704),"Shield Spike").amount>0)
end
print("Weapon enchant procs, enchanted hand, creature type, scopes and shield spikes passed")

-- Icy Chill has no damage event. Fewer incoming attacks reduce rage and
-- block-triggered damage, while a non-tanking Rogue has identical output.
local pal=ns.Builds.Protection
local normal,chilled=swap(pal,16,0),swap(pal,16,1894)
assert(chilled.chillHands==1 and chilled.blockRate<normal.blockRate)
-- The damage per blocked swing is unchanged. The slower boss offers
-- fewer chances to trigger the shield in its ten-second window.
assert(chilled.protection.swing>normal.protection.swing)
assert(action(chilled,"Holy Shield").onBlock==action(normal,"Holy Shield").onBlock)
local ratio=action(chilled,"Retribution Aura").cd/action(normal,"Retribution Aura").cd
assert(ratio>1 and ratio<1.25)
for _,name in ipairs({"Feral Bear","Prot Warrior"}) do
    local c=ns.Builds[name]
    assert(swap(c,16,1894).regen<swap(c,16,0).regen,name)
end
assert(result(swap(rogue,16,1894))==result(swap(rogue,16,0)))
assert(result(swap(rogue,10,2613))==result(swap(rogue,10,0)))
assert(result(swap(rogue,15,2621))==result(swap(rogue,15,0)))
print("Icy Chill swing frequency and threat-only enchants passed")
