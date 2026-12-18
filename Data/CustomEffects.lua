local _, ns = ...

-- Argent Dawn Commission is a unique quest trinket in WoWSims leftover_db.
-- Prefer an upstream combat record if one is added in a later patch.
if not ns.Items[12846] then
    ns.Items[12846] = {12,0,{},0,0,0,0,0,1}
end

-- chance, PPM, ICD, duration, cooldown, stat map, damage, extra swings
ns.Custom = {
    -- Blackhand's Breadth marks the target for +5% crit (spell 1318944).
    [13965] = {{0,0,0,20,300,{[18]=70},0}},
    [11815] = {{.03,0,2,0,0,{},0,1}}, -- Hand of Justice
    [11684] = {{.06,0,.1,0,0,{},0,2}}, -- Ironfoe
    [9449] = {{0,0,0,30,180,{[19]=500},0}},
    -- Shahram damage, Will and Fist approximated as independent weighted rolls.
    [12592] = {{0,.35,0,0,0,{},125},{0,.25,0,20,0,{[0]=50,[1]=50,[3]=50},0},
        {0,.1,0,8,0,{[19]=300},0}},
    [19289] = {{0,1,0,0,0,{},250}},
}
ns.Crusader = {{0,1,0,15,0,{[0]=100},0}}
ns.Gloves = {[16410]=true,[16471]=true,[23274]=true}
ns.Sets[2106][2] = {[2]={[19]=10},[4]={[14]=24},[5]={}}
ns.Sets[1673][2] = {[2]={},[3]={},[4]={},[6]={[5]=23}}
ns.Soulforge = {{0,1,0,10,0,{[5]=65},0}}
ns.Sets[506][2] = {[3]={}}

-- Individual effects and their aggregate share one source of truth.
ns.Consumes = {
    {id=13512,name="Flask of Supreme Power",stats={[5]=150}},
    {id=13452,name="Elixir of the Mongoose",stats={[1]=25,[54]=2}},
    {id=12451,name="Juju Power",stats={[0]=30}},
    {id=12460,name="Juju Might",stats={[14]=40}},
    {id=8410,name="R.O.I.D.S.",stats={[0]=25}},
    {id=18269,name="Gordok Green Grog",stats={[2]=10}},
    {id=250329,name="Elixir of the Phalanx",stats={[29]=400}},
    {id=250341,name="Greater Mageblood Elixir",stats={[31]=20}},
    {id=13454,name="Greater Arcane Elixir",stats={[5]=35}},
    {id=13933,name="Lobster Stew",stats={[5]=28}},
    {id=21546,name="Elixir of Holy Power",stats={[9]=40}},
}
ns.RaidConsumes={}
for _,item in ipairs(ns.Consumes) do
    for stat,value in pairs(item.stats) do
        ns.RaidConsumes[stat]=(ns.RaidConsumes[stat] or 0)+value
    end
end

-- Some effects are modeled as a group in the preset.
ns.BuffEffects = {
    raid={
        {id="wind",name="Windfury",spell=10610},
        {id="armor",name="Armor debuffs",spell=11597},
        {id="magic",name="Magic vulnerability",spell=11722},
        {id="mana",name="Mana regeneration",spell=25918},
        {id="kings",name="Blessing of Kings",spell=20217},
        {id="mark",name="Mark of the Wild",spell=9885},
        {id="earth",name="Strength of Earth",spell=10442},
        {id="air",name="Grace of Air",spell=25359},
        {id="int",name="Arcane Intellect",spell=10157},
        {id="sta",name="Fortitude",spell=10938},
        {id="shout",name="Battle Shout",spell=11551},
        {id="might",name="Blessing of Might",spell=25782},
        {id="crit",name="Raid crit",spell=17007},
    },
    party={
        {id="ap",name="Attack power",spell=11551},
        {id="armor",name="Armor debuffs",spell=11597},
        {id="mana",name="Mana regeneration",spell=25918},
    },
}
ns.Sets[188][2] = {[2]={},[3]={[5]=18},[5]={},[6]={[31]=8}}
ns.Sets[1673][2][3] = {[31]=8}

-- Damage schools for hand-checked item procs. Other descriptors may be physical.
ns.MagicProc = {[280206]=true,[22321]=true,[19289]=true}
