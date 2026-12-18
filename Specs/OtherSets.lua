local _,ns=...
local max,min,exp=math.max,math.min,math.exp
function ns.OtherSetStats(s,c,a,effects)
    local n=s.setCounts
    s.setDefense=((n[321] or 0)>=2 and 7 or 0)+((n[124] or 0)>=2 and 3 or 0)+((n[2135] or 0)>=3 and 5 or 0)
    if (n[444] or 0)>=3 and c.professions and c.professions.Blacksmithing then s.setDefense=s.setDefense+20 end
    if (n[241] or 0)>=2 and s.mob==3 then a[5]=a[5]+53 end
    if (n[261] or 0)>=2 and s.mob==6 then a[14],a[15]=a[14]+30,a[15]+30 end
    if (n[261] or 0)>=3 and s.areas and s.areas[12] then a[54],a[55]=a[54]+1,a[55]+1 end
    if (n[478] or 0)>=5 then s.evisDiscount=(s.evisDiscount or 0)+5 end
    if s.mob==8 then
        for id=533,536 do
            if (n[id] or 0)>=3 then s.undeadSlaying=true break end
        end
    end
    local tank=c.model=="Protection" or c.model=="Prot Warrior" or c.model=="Feral Bear"
    if tank then
        -- Incoming boss swings every two seconds, with a 60s internal cooldown on Surge.
        if (n[124] or 0)>=3 then a[5]=a[5]+70*10/(60+2/.15) end
        if (n[163] or 0)>=4 then s.enragingLight=(s.mob==8 and 60 or 20)*(1-.85^5) end
    end
    local ap=(s.mob==6 and (n[161] or 0)>=3 and 15 or 0)+(s.mob==8 and (n[163] or 0)>=3 and 30 or 0)
    a[14],a[15]=a[14]+ap,a[15]+ap
    if (n[65] or 0)>=2 then
        -- Spider's Kiss shares its 10s armor debuff across the two weapons.
        a[20]=a[20]+100*(1-.95^(20/s.speed))
    end
    local melee=not s.generic or tank or c.class=="ROGUE" or c.class=="WARRIOR" or c.model=="Enhancement" or c.model=="Feral Cat"
    if melee then
        for id,proc in pairs(ns.SetDamageProcs) do
            if (n[id] or 0)>=(id==142 and 2 or 3) then effects(s,proc,false) end
        end
    end
    if melee or c.class=="HUNTER" then
        if (n[2071] or 0)>=2 then effects(s,ns.OtherSetProcs[2071],false) end
        if melee and (n[1] or 0)>=4 then effects(s,ns.OtherSetProcs[1],false) end
        if melee and (n[2136] or 0)>=5 then
            local swamp=s.areas and s.areas[5]
            effects(s,ns.OtherSetProcs[2136],false,nil,swamp and {{areas={[5]=true},amount=2,duration=1}})
        end
    end
    if (n[2133] or 0)>=4 then
        -- One low-mana restore per fight at most. Average over the fight.
        a[31]=a[31]+(s.areas and (s.areas[6] or s.areas[7]) and 400 or 200)*5/180
    end
end

-- Fold expected bonus damage into eligible actions. This avoids changing
-- rotation RNG streams and allocating new events during the fight.
function ns.OtherSetActions(s,c,main,off)
    local n=s.setCounts
    if (n[490] or 0)>=3 and s.rest then
        s.regen,s.rest=s.regen+.15*s.rest,.85*s.rest
    end
    if (n[142] or 0)>=3 and (c.class=="ROGUE" or c.model=="Feral Cat") then
        for i,d in ipairs(s.actions) do
            if s.sources[i]=="White" or s.sources[i]=="Off hand" then
                s.regen=s.regen+.03*18*(1-d.miss)/d.cd
            end
        end
    end
    for id,pieces in pairs(n) do
        if ns.ShockSets[id] and pieces>=ns.ShockSets[id] then
            for i,d in ipairs(s.actions) do
                if s.sources[i]=="Flame Shock" or s.sources[i]=="Earth Shock" then d.crit=d.crit+.02 end
            end
        end
    end
    local necro=(n[122] or 0)>=3
    local violet=(n[2134] or 0)>=4
    local blood=(n[123] or 0)>=3
    local defias=n[161] or 0
    local swords=(n[2136] or 0)>=4
    if not (necro or violet or blood or defias>=4 or swords or s.enragingLight) then return end
    if violet and s.rest then
        local share=(s.areas and s.areas[10] and .30 or .15)*(1-exp(-15/60))
        s.regen,s.rest=s.regen+s.rest*share,s.rest*(1-share)
    end
    local swings=0
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if name=="White" or name=="Off hand" or name=="Melee" then swings=swings+(1-d.miss)/d.cd end
    end
    -- Refreshing the same bleed clips remaining ticks.
    local bleed=blood and swings>0 and 7*(1-exp(-.107*10*swings))/swings or 0
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        local extra=0
        if d.magic and not d.passive and d.amount>0 then
            if necro then extra=.139*28*s.magicTaken end
            if (n[2134] or 0)>=5 then
                -- 0.95 PPM, 15s ICD. Each summon swings for 20s at 62% of
                -- level 60 guardian DPS, with a mean 25% loss to armor and avoidance.
                local rate=.95/60
                extra=extra+max(1.5,d.cast)*rate/(1+15*rate)*20*.62*72.543495*.75
            end
        elseif not d.magic and d.amount>0 and not d.dot and (name=="White" or name=="Off hand" or name=="Melee" or not d.passive and c.class~="HUNTER") then
            local w=(name=="Off hand" or name=="Shank") and off or main
            if w and ((swords and w[4]==9 and w[5]~=4) or (defias>=5 and w[4]==2)) then
                d.miss=max(0,d.miss-.005)
            end
            if d.passive then extra=bleed end
            if defias>=4 and c.model~="Protection" and c.model~="Prot Warrior" and c.model~="Feral Bear" then extra=extra+.05*75 end
            extra=extra+(s.enragingLight or 0)*s.magicTaken
        end
        if extra>0 then
            local landed=max(0,1-d.miss)
            local expected=landed+min(landed,d.crit)*d.bonus-(d.glance or 0)*.35
            if expected>0 then d.amount=d.amount+extra*landed/expected end
        end
    end
end
