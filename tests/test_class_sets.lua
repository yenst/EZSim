local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    c.preset,c.consumables,c.areas="self",false,{}
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
local profiles={
    [479]="Balance",[494]="Feral Cat",[509]="Hunter",[510]="Hunter",[530]="Hunter",
    [524]="Rogue",[496]="Prot Warrior",[523]="Prot Warrior",
}
for _,id in ipairs({539,551,2076,2077,2080,2081,2079,2078}) do profiles[id]="Balance" end
local function action(s,key)
    for i,name in ipairs(s.sources) do if name==key then return s.actions[i] end end
    error(key)
end
local count=0
local slots={1,3,5,10,7,8,6,9}
ns.Items[999998]={1,0,{},0,0,0,0,0,0}
local plain=ns.Parse("item:999998")
for id,model in pairs(profiles) do
    local c=ns.Builds[model]
    if model=="Hunter" then c.talents["Lone Wolf"]=0 end
    ns.Items[999999]={1,id,{},0,0,0,0,0,0}
    local piece=ns.Parse("item:999999")
    for _,slot in ipairs(slots) do c.gear[slot]=plain end
    local set=assert(ns.Sets[id],id)
    assert(next(set[2]),set[1])
    for i,slot in ipairs(slots) do
        c.gear[slot]=piece
        if set[2][i] then
            local s=ns.Build(c)
            local before=ns.Build(c,slot,plain)
            local key=set[1].." "..i.."pc"
            assert(s.bonuses[key] and not before.bonuses[key],key)
            assert(ns.Fight(s,123456)>0 and ns.Fight(before,123456)>0,key)
            local function rises(name,field)
                assert(action(s,name)[field]>action(before,name)[field],key)
            end
            if id==479 and i==5 then rises("Starfire","crit")
            elseif id==494 then rises("Rip","missRefund")
            elseif id==509 and i==3 then assert(action(s,"Arcane Shot").cost<action(before,"Arcane Shot").cost)
            elseif id==509 then assert(s.rapidFireCD==180)
            elseif id==510 then rises("Pet","amount")
            elseif id==530 and i==2 then assert(action(s,"Auto Shot").cd<action(before,"Auto Shot").cd)
            elseif id==530 and i==4 then rises("Pet","amount")
            elseif id==530 and i==6 then assert(action(s,"Auto Shot").refund==50)
            elseif id==530 then assert(action(s,"Aimed Shot").cost==action(before,"Aimed Shot").cost-20)
            elseif id==524 and i==4 then assert(action(s,"Sinister Strike").refund==5)
            elseif id==524 then assert(action(s,"Eviscerate").flawChance==.05)
            elseif id==496 and i==5 then rises("Thunder Clap","amount")
            elseif id==523 and i==2 then rises("Revenge","amount")
            elseif id==523 then assert(action(s,"Revenge").miss<action(before,"Revenge").miss)
            end
            count=count+1
        end
    end
end
assert(count==32,count)
print(("Class-specific sets passed %d breakpoints"):format(count))
