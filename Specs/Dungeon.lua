local _,ns=...
local max=math.max

function ns.DungeonStats(s,c,a)
    local counts=s.setCounts
    if (counts[187] or 0)>=5 or (counts[1679] or 0)>=4 then
        -- Furious Storm (450626 -> 27775). Use the mean uptime from
        -- 1 PPM on paid spell casts or white melee swings.
        a[5]=a[5]+65*10/60
    end
end

-- Approximate resource procs before scheduling. PPM is normalized by hand
-- speed, so a faster off-hand raises swing count and lowers chance equally.
local function swings(s,cat)
    local factor,total=1,0
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if name=="White" then
            factor=(cat and 1 or s.speed)/d.cd
            total=total+factor*(1-d.miss)
            if d.wind then total=total+factor*(1-d.miss)*.2*(1-s.actions[d.wind].miss) end
        elseif name=="Off hand" then
            total=total+factor*(1-d.miss)
        end
    end
    return total
end

function ns.DungeonActions(s,c)
    local n=s.setCounts
    local energy=c.class=="ROGUE" or c.model=="Feral Cat"
    local rage=c.model=="Feral Bear" or c.class=="WARRIOR"
    if not energy and not rage then
        local perCast=(n[181] or 0)>=5 or (n[1671] or 0)>=4 or (n[182] or 0)>=5 or (n[1675] or 0)>=4
        local bounty=(n[185] or 0)>=5 or (n[1667] or 0)>=4
        -- Sudden Insight rolls 5% per cast. Nature's Bounty rolls by time
        -- spent casting at 1 PPM, with a 1.5 second floor even for instants.
        if perCast or bounty then
            for _,d in ipairs(s.actions) do
                if d.magic and not d.passive and d.cost>0 then
                    local mana=200*(perCast and .05 or max(d.cast,1.5)/60)
                    d.cost=max(0,d.cost-mana)
                    if d.lowCost then d.lowCost=max(0,d.lowCost-mana) end
                end
            end
        end
    end
    if not energy and not rage and ((n[186] or 0)>=5 or (n[1669] or 0)>=4) then
        -- 450577 uses landed melee and ranged autos instead.
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="White" or name=="Off hand" or name=="Melee" or name=="Auto Shot" then
                s.regen=s.regen+200*.05*(1-d.miss)/d.cd
            end
        end
    end
    if (n[185] or 0)>=5 or (n[1667] or 0)>=4 then
        -- Nature's Bounty (450608): spell casts, melee swings and
        -- incoming swings restore different resources.
        if energy then
            s.regen=s.regen+4*5*swings(s,c.model=="Feral Cat")/60
        elseif rage then
            s.regen=s.regen+10/60
        end
    end
    if (n[184] or 0)>=5 or (n[1676] or 0)>=4 then
        if energy then
            s.regen=s.regen+20*.8*swings(s,c.model=="Feral Cat")/60
        end
    end
    if (n[189] or 0)>=5 or (n[1778] or 0)>=4 then
        if c.class=="WARRIOR" then s.regen=s.regen+10*swings(s,false)/60 end
    end
end
