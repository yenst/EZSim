local ns=dofile("tests/load.lua")
local function noop() end
local function run(c) return ns.Run(c,"equipped",{},100,noop) end
for _,preset in ipairs({"raid","party","self"}) do
    local c=ns.Profile(false,preset,"Undead")
    c.consumables=true
    local result=run(c)
    for _,mode in ipairs({"buffs","consumes"}) do
        if mode=="buffs" and preset=="self" then
            assert(not pcall(ns.MeasureGains,result,mode,noop))
        else
            local progress=0
            ns.MeasureGains(result,mode,function(i,n)
                assert(i>progress and i<=n)
                progress=i
            end)
            local tab=result[mode]
            assert(progress==100*(#tab.entries+1))
            local total=progress+100
            progress=0
            local direct=ns.RunPlan(c,{[mode]=true},{},100,function(i,n)
                assert(n==total and i>progress and i<=n)
                progress=i
            end)
            assert(progress==total and direct.dps==result.dps)
            assert(direct[mode].total==tab.total)
            for i,e in ipairs(tab.entries) do
                assert(direct[mode].entries[i].dps==e.dps)
            end
            local off=ns.Profile(false,preset,"Undead")
            off.consumables=mode=="buffs"
            if mode=="buffs" then off.preset="self" end
            assert(math.abs(result.dps-run(off).dps-tab.total)<1e-8)
            local prev=math.huge
            for _,e in ipairs(tab.entries) do
                assert(e.dps<=prev and e.ci>=0)
                prev=e.dps
                if e.name=="Windfury" or e.item==13512 then
                    local s=ns.Build(c)
                    if e.item then s.sp=s.sp-150 else s.windfury=false end
                    local sum=0
                    for i=1,100 do sum=sum+ns.Fight(s,i*104729+7919) end
                    assert(math.abs(result.dps-sum/100-e.dps)<1e-8)
                end
            end
        end
    end
    assert(c.preset==preset and c.consumables and result.dps==run(c).dps)
end
print("Paired gains, independent totals, sorting and baseline reuse passed")

-- All four reports use a single baseline, even with adaptive bag swaps.
local c=ns.Profile(false,"raid","Undead")
c.consumables=true
local plan={damage=true,buffs=true,consumes=true,bags=true}
local fight,calls,done=ns.Fight,0,0
ns.Fight=function(...)
    calls=calls+1
    return fight(...)
end
local swaps={{index=14,gear=ns.Parse("item:11815")}}
local expected=(1+#swaps+1+#ns.BuffEffects.raid+1+#ns.Consumes)*100
local all=ns.RunPlan(c,plan,swaps,100,function(i,n)
    assert(n==expected and i>done and i<=n)
    done=i
end)
ns.Fight=fight
assert(done==expected and calls==expected and all.plan==plan)
assert(all.rows[1].iterations==100 and all.buffs and all.consumes and next(all.breakdown))
assert(not all.baseline and not all.profile)
print("Combined reports share one baseline and progress bar")
