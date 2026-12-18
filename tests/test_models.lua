local ns=dofile("tests/load.lua")
assert(loadfile("tests/builds.lua"))("EZSim",ns)
local function noop() end
local count=0
for class,models in pairs(ns.Models) do
    for _,model in ipairs(models) do
        if model~="Retribution" then
            local c=assert(ns.Builds[model],model)
            assert(class==c.class and ns.ModelFor(class,model)==model)
            c.preset,c.consumables,c.areas="raid",true,{}
            for slot,g in pairs(c.gear) do
                local item=ns.Items[g[1]]
                assert(item,model.." "..g[1])
                c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2])
            end
            local s=ns.Build(c)
            local dps=ns.Fight(s,42)
            assert(dps>0 and dps==ns.Fight(s,42),model)
            local swaps=ns.Candidates(c,c.gear[16].link)
            local plan={damage=true,bags=true,buffs=true,consumes=true}
            local r=ns.RunPlan(c,plan,swaps,100,noop)
            assert(r.model==model and #r.buffs.entries==13 and #r.consumes.entries==11)
            assert(r.buffs.total>0 and r.consumes.total>0,model)
            if class=="MAGE" then
                assert(not pcall(ns.Candidates,c,"item:19323"),"Mage cannot equip 2H mace")
                assert(not pcall(ns.Candidates,c,"item:12620"),"Mage cannot equip plate")
            elseif class=="ROGUE" then
                assert(#swaps==2 and not pcall(ns.Candidates,c,"item:19323"))
            end
            local sum=0
            for _,value in pairs(r.breakdown) do sum=sum+value end
            assert(math.abs(sum-r.dps)<1e-7 and r.ci>0,model)
            local same=false
            for _,row in ipairs(r.rows) do
                if row.index==16 then assert(row.delta==0) same=true end
            end
            assert(same,model)
            c.preset,c.consumables="self",false
            assert(ns.Run(c,"equipped",{},100,noop).dps<r.dps,model)
            count=count+1
            print(model,math.floor(r.dps),table.concat(s.sources,", "))
        end
    end
end
assert(count==13)
