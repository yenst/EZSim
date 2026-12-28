local ns=dofile("tests/load.lua")
local function check(c,mode,ref,fire)
    c.preset,c.consumables,c.areas=mode,mode=="raid",{}
    local s=ns.Build(c)
    local f=s.destro
    assert(f.demo and f.fireBuild==fire and s.brandMax==6)
    assert(ns.ConsumeModel(c)==(fire and "Destruction" or "Warlock"))
    local totals,sum={},0
    for i=1,500 do sum=sum+ns.Fight(s,104729*i+7919,totals) end
    local parts=0
    for i in ipairs(s.sources) do parts=parts+(totals[i] or 0) end
    assert(math.abs(sum-parts)<1e-7)
    assert(totals[s.brandIndex]>0 and totals[f.open.index]>0)
    local diff=sum/500/ref-1
    print(("%s Brand %s %.2f vs Go %.2f (%+.2f%%)"):format(fire and "Fire" or "Shadow",mode,sum/500,ref,100*diff))
    assert(math.abs(diff)<.05)
    local first=ns.Fight(s,1357)
    ns.Fight(s,2468)
    assert(ns.Fight(s,1357)==first)
    for _,d in ipairs(s.actions) do if d.demon then d.miss=1 end end
    totals={}
    ns.Fight(s,1357,totals)
    assert((totals[s.brandIndex] or 0)==0)
    s.brandCharges,s.brandEnd=2,150
    assert(ns.DemonReady(s,f,f.pain,147,33)==181)
    assert(ns.DemonReady(s,f,f.pain,148,32)==148)
    if fire then
        f.decimate,f.decimateVisible,f.open.ready=180,120.25,120
        f.doom.expires=0
        assert(ns.DemonReady(s,f,f.open,120,60)==181)
        assert(ns.DemonReady(s,f,f.open,120.25,59.75)==120)
        assert(ns.DemonReady(s,f,f.open,177,3)==181)
        assert(ns.DemonReady(s,f,f.open,175,5)==f.open.ready)
        f.doom.expires=150
        assert(ns.DemonReady(s,f,f.open,135,45)==120)
        assert(ns.DemonReady(s,f,f.open,135.01,44.99)==181)
        assert(ns.DemonReady(s,f,f.open,150,30)==120)
        -- During the last fifteen seconds of an active Doom, Searing Pain
        -- takes priority over both kinds of voluntary Life Tap.
        f.doom.expires=90
        assert(ns.DemonTap(s,f,75,105,1000))
        assert(not ns.DemonTap(s,f,75.01,104.99,1000))
        if mode=="self" then
            assert(not ns.DemonTap(s,f,68,112,2500))
            assert(ns.DemonTap(s,f,68.01,111.99,2500))
            assert(not ns.DemonTap(s,f,70,110,2600))
            assert(not ns.DemonTap(s,f,115,65,2500))
            assert(ns.DemonTap(s,f,115.01,64.99,2500))
        end
        s.brandCharges=0
        assert(not ns.DemonTap(s,f,70,110,1000))
        -- The second precast is independent of the shard spent on the first.
        f.open.miss,f.imm.miss=0,0
        ns.PrepareActions(s,3)
        for _,shards in ipairs({1,0}) do
            f.initialShards=shards
            local pull={}
            ns.Fight(s,42,pull)
            assert(((pull[f.open.index] or 0)>0)==(shards==1))
            assert(pull[f.imm.index]>0 and math.abs(f.imm.applied-(f.imm.cast-.1))<1e-8)
            assert(f.pulled and f.shards==0)
        end
    end
end
for _,name in ipairs({"fire","shadow"}) do
    assert(loadfile("tests/demo_"..name.."_build.lua"))("EZSim",ns)
    local fire=name=="fire"
    local c=fire and ns.DemoFireBuild or ns.DemoShadowBuild
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
    check(c,"self",c.reference,fire)
    check(c,"raid",c.raid,fire)
end
