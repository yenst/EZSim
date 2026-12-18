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

-- Raid consumables. Separate Holy damage from general spell power.
-- ROIDS, Juju Power/Might, Mongoose, Grog, Phalanx, Mageblood,
-- Supreme Power, Greater Arcane, Lobster Stew and Holy Power.
ns.RaidConsumes = {[0]=25+30,[1]=25,[2]=10,[14]=40,[29]=400,[31]=20,
    [5]=150+35+28,[9]=40,[54]=2}
ns.Sets[188][2] = {[2]={},[3]={[5]=18},[5]={},[6]={[31]=8}}
ns.Sets[1673][2][3] = {[31]=8}

-- Damage schools for hand-checked item procs. Other descriptors may be physical.
ns.MagicProc = {[280206]=true,[22321]=true,[19289]=true}
