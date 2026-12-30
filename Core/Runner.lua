local _, ns = ...
local abs, sqrt = math.abs, math.sqrt
local function changes(old,new)
    local out={}
    for name in pairs(old) do if not new[name] then out[#out+1]="-"..name end end
    for name in pairs(new) do if not old[name] then out[#out+1]="+"..name end end
    table.sort(out)
    return table.concat(out,", ")
end

-- A draft can supply a required weapon that was missing from the source.
-- Its own reports still work, but there is no original DPS to compare with.
function ns.MissingWeapon(c)
    local main=c.gear[16] and ns.Items[c.gear[16].id]
    if not main or main[6]<=0 then return "a supported main-hand weapon" end
    if c.model=="Hunter" then
        local bow=c.gear[18] and ns.Items[c.gear[18].id]
        if not bow or bow[6]<=0 or bow[11]>3 then return "a bow, gun or crossbow" end
    end
end

local function comparable(c)
    return c.original and not ns.MissingWeapon(c.original)
end

-- Cache each baseline fight once per job, including for paired extensions.
function ns.Run(c,mode,list,cap,progress)
    local base = ns.Build(c)
    ns.Checkpoint()
    local result = {model=c.model,mode=mode,rows={},breakdown={},partial=c.omitted~=nil}
    if c.model then result.rotationLabel=ns.RotationLabel(c,c.gear[16] and ns.Items[c.gear[16].id]) end
    local totals, baseline = {}, {}
    local compareOriginal=mode=="equipped" and comparable(c)
    if compareOriginal and c.original.omitted then result.partial=true end
    local function sample(s,limit,original)
        local mean,m2,ci = 0,0,0
        for i=1,limit do
            local seed = (i*104729+(c.seed or 7919))%2147483647
            if not baseline[i] then
                baseline[i]=ns.Fight(base,seed,totals)
                ns.Checkpoint()
            end
            local value=baseline[i]
            if s then
                value=ns.Fight(s,seed)-value
                ns.Checkpoint()
            end
            local diff=value-mean
            mean=mean+diff/i
            m2=m2+diff*(value-mean)
            if i%100==0 then
                ci=1.96*sqrt(m2/(i*(i-1)))
                if s and not original and (abs(mean)>ci or ci==0) then
                    return mean,ci,i
                end
                if mode=="equipped" and (not s or original) then
                    progress(original and limit+i or i,compareOriginal and 2*limit or limit)
                end
            end
        end
        return mean,ci,limit
    end
    local n=mode=="equipped" and cap or 100
    result.dps,result.ci=sample(nil,n)
    if base.sliceHaste then result.sliceUptime=100*(totals.slice or 0)/n end
    if mode=="equipped" then
        result.profile,result.baseline=c,baseline
        if compareOriginal then
            -- The edited setup is the baseline for every report. Run the
            -- original for all the same seeds, then show edited minus original.
            local source=ns.Build(c.original)
            ns.Checkpoint()
            local diff,ci=sample(source,n,true)
            local dps=result.dps+diff
            result.change={dps=dps,delta=-diff,percent=dps>0 and -100*diff/dps or 0,ci=ci,
                sets=changes(source.bonuses,base.bonuses)}
        end
    end
    for i,name in ipairs(base.sources or ns.Sources) do
        if (totals[i] or 0)>0 then result.breakdown[name]=(result.breakdown[name] or 0)+totals[i]/n end
    end
    for i,row in ipairs(list) do
        local swap=ns.Build(c,row.index,row.gear)
        ns.Checkpoint()
        row.delta,row.ci,row.iterations=sample(swap,mode=="quick" and 100 or cap)
        row.percent=100*row.delta/result.dps
        row.sets=changes(base.bonuses,swap.bonuses)
        result.rows[i]=row
        progress(i,#list,"swap")
    end
    table.sort(result.rows,function(a,b) return a.delta>b.delta end)
    return result
end

-- Compare each omission against the same equipped fights, including their seeds.
-- Publish only completed tabs so cancellation leaves the previous view intact.
local function activeEffects(c,mode)
    local effects
    if mode=="buffs" then effects=ns.BuffsFor(c)
    elseif mode=="consumes" and c.consumables then effects=ns.ConsumablesFor(ns.ConsumeModel(c),c.consumables) end
    assert(effects,"Select an active buff or consumable preset.")
    return effects
end

-- One baseline for every selected report. Reserve a full block for each
-- adaptive swap and credit its unused fights when it finishes early.
function ns.RunPlan(c,plan,list,cap,progress)
    local modes={"buffs","consumes"}
    local baselines=comparable(c) and 2 or 1
    local offset=(baselines+#list)*cap
    local total=offset
    for _,mode in ipairs(modes) do
        if plan[mode] then total=total+(#activeEffects(c,mode)+1)*cap end
    end
    local result=ns.Run(c,"equipped",list,cap,function(i,_,phase)
        progress(phase=="swap" and (baselines+i)*cap or i,total)
    end)
    result.plan=plan
    result.includesBags=plan.bags
    for _,mode in ipairs(modes) do
        if plan[mode] then
            ns.MeasureGains(result,mode,function(i) progress(offset+i,total) end)
            offset=offset+(#result[mode].entries+1)*cap
        end
    end
    result.profile,result.baseline=nil,nil
    return result
end

function ns.MeasureGains(result,mode,progress)
    local c,baseline=result.profile,result.baseline
    local effects=activeEffects(c,mode)
    local n=#baseline
    local function measure(s,index)
        ns.Checkpoint()
        local mean,m2=0,0
        for i=1,n do
            local value=baseline[i]-ns.Fight(s,(i*104729+(c.seed or 7919))%2147483647)
            local diff=value-mean
            mean=mean+diff/i
            m2=m2+diff*(value-mean)
            ns.Checkpoint()
            if i%100==0 then progress(index*n+i,(#effects+1)*n) end
        end
        return mean,1.96*sqrt(m2/(n*(n-1)))
    end
    local without={}
    for k,v in pairs(c) do without[k]=v end
    if mode=="buffs" then without.preset="self" else without.consumables=false end
    local tab={entries={}}
    tab.total,tab.ci=measure(ns.Build(without),0)
    for i,e in ipairs(effects) do
        local gain,ci=measure(ns.Build(c,nil,nil,e.stats or e.id),i)
        tab.entries[i]={name=e.name,spell=e.spell,item=e.item or (not e.spell and e.stats and e.id),dps=gain,ci=ci}
    end
    table.sort(tab.entries,function(a,b)
        if a.dps==b.dps then return a.name<b.name end
        return a.dps>b.dps
    end)
    result[mode]=tab
    return result
end
