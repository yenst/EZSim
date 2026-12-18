local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local profiles={
    [1]="Rogue",[65]="Rogue",[121]="Rogue",[122]="Mage",[123]="Enhancement",[124]="Protection",
    [161]="Rogue",[163]="Protection",[321]="Protection",[471]="Rogue",[486]="Rogue",
    [1968]="Protection",[2071]="Rogue",[2131]="DPS Warrior",[2135]="Protection",[2136]="Rogue",
    [2133]="Mage",[2134]="Mage",
}
local slots={1,3,5,10,7,8}
ns.Items[999998]={1,0,{},0,0,0,0,0,0}
local plain=ns.Parse("item:999998")
local function action(s,key)
    for i,name in ipairs(s.sources) do if name==key then return s.actions[i] end end
    error(key)
end
local count=0
for id,model in pairs(profiles) do
    local c=ns.Builds[model]
    ns.Items[999999]={1,id,{},0,0,0,0,0,0}
    local piece=ns.Parse("item:999999")
    for _,slot in ipairs(slots) do c.gear[slot]=plain end
    local set=assert(ns.Sets[id],id)
    assert(next(set[2]),set[1])
    c.mob=id==161 and 6 or 8
    for i,slot in ipairs(slots) do
        c.gear[slot]=piece
        if set[2][i] then
            local s=ns.Build(c)
            local before=ns.Build(c,slot,plain)
            local key=set[1].." "..i.."pc"
            assert(s.bonuses[key] and not before.bonuses[key],key)
            assert(ns.Fight(s,123456)>0 and ns.Fight(before,123456)>0,key)
            if id==122 and i==3 then assert(action(s,"Fireball").amount>action(before,"Fireball").amount) end
            if (id==123 and i==3) or id==65 and i==2 or id==161 and i==4 then
                assert(action(s,"White").amount>action(before,"White").amount,key)
            end
            if id==124 and i==3 then assert(action(s,"Consecration").amount>action(before,"Consecration").amount) end
            if id==2136 and i==5 then
                c.areas[5]=true
                assert(action(ns.Build(c),"White").crit>action(s,"White").crit)
                c.areas[5]=nil
            end
            if id==2133 and i==4 then
                c.areas[7]=true
                assert(ns.Build(c).regen>s.regen and s.regen>before.regen)
                c.areas[7]=nil
            end
            count=count+1
        end
    end
end
print(("Other Forever sets passed %d breakpoints"):format(count))

-- Compare the two-piece bonus with an otherwise identical plain swap.
local function twoPiece(id,model)
    local c=ns.Builds[model]
    ns.Items[999999]={1,id,{},0,0,0,0,0,0}
    for _,slot in ipairs(slots) do c.gear[slot]=plain end
    c.gear[1]=ns.Parse("item:999999")
    c.gear[3]=ns.Parse("item:999999")
    return ns.Build(c),ns.Build(c,3,plain)
end
for _,id in ipairs({2103,2113}) do
    local active,before=twoPiece(id,"Prot Warrior")
    local frequency=1/action(active,"White").cd-1/action(before,"White").cd
    assert(math.abs(frequency-.24*.0004*7/2)<1e-10,id)
end
local active,before=twoPiece(474,"Protection")
assert(active.blockRate>before.blockRate)
for _,id in ipairs({344,345,346,541,547,549,2072,2075,389,390,391,392,2073,2074}) do
    local set=ns.Sets[id][2]
    local threshold=set[2][5] and 6 or 2
    assert(set[threshold][2]==20,id)
end
print("Defense, block and cloth PvP thresholds passed")
