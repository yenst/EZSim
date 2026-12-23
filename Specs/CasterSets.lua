local _,ns=...
local max,min=math.max,math.min

function ns.CasterSetStats(s,c,a)
    local n=s.setCounts
    if (n[526] or 0)>=6 then
        -- Elemental Vulnerability grants 200 spell power to the next
        -- landed spell on 20% of hits. Assume one caster consumes it.
        a[5]=a[5]+200*.20
    end
    if (n[501] or 0)>=3 then
        -- Stormcaller's Wrath rolls once per Shock, Chain or Bolt cast.
        -- Elemental fills gaps with bolts. Enhancement mostly uses shocks.
        local casts=c.model=="Enhancement" and 8/6 or 8/2
        a[10]=a[10]+50*(1-.8^casts)
    end
    if (n[527] or 0)>=2 then s.totemDiscount=-.12 end
    if (n[527] or 0)>=4 then a[31]=a[31]+5*5*.25 end
    if (n[525] or 0)>=8 then
        -- Epiphany, 5% per cast, refreshed for 30s at the mean cast rate.
        a[31]=a[31]+24*(1-.95^(30/2))
    end
end

function ns.CasterSetActions(s,c)
    local n=s.setCounts
    if c.class=="WARLOCK" then
        local pvp=(n[345] or 0)>=4 or (n[346] or 0)>=4 or (n[541] or 0)>=4 or (n[547] or 0)>=4
            or (n[391] or 0)>=3 or (n[392] or 0)>=3
        local corruption=1+((n[481] or 0)>=3 and .02 or 0)+((n[529] or 0)>=4 and .12 or 0)
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="Corruption" then
                d.amount=d.amount*corruption
                if d.tick then d.tick=d.tick*corruption end
            elseif name=="Death Coil" and (n[481] or 0)>=5 then d.cd=d.cd*.85
            elseif name=="Immolate" then
                if (n[499] or 0)>=3 then
                    d.amount=d.amount*1.05
                    if d.tick then d.tick=d.tick*1.05 end
                end
                if pvp then
                    local haste=math.max(1.5,2-.1*(c.talents.Bane or 0))/d.lock
                    d.cast=max(0,d.cast-.2/haste)
                    d.lock=max(1/haste,d.lock-.2/haste)
                end
            elseif name=="Shadow Bolt" and (n[499] or 0)>=5 then d.cost=d.cost*.85
            elseif (name=="Succubus" or name=="Lash of Pain" or name=="Voidwalker" or name=="Felhunter") and (n[500] or 0)>=3 then
                d.amount=d.amount*1.05
            end
        end
    elseif (n[503] or 0)>=5 then
        -- Enigma's Answer stacks 5% hit for 20s on a miss. Estimate
        -- consecutive stacks using the reduced miss rate at each stack.
        for _,d in ipairs(s.actions) do
            if d.magic and not d.passive then
                local chance,extra=1,0
                for stack=0,3 do
                    local miss=max(0,d.miss-stack*.05)
                    chance=chance*(1-(1-miss)^(20/max(d.lock,1)))
                    extra=extra+chance*min(.05,miss)
                end
                d.miss=max(0,d.miss-extra)
            end
        end
    elseif (n[508] or 0)>=3 or (n[506] or 0)>=3 then
        for i,d in ipairs(s.actions) do
            local name=s.sources[i]
            if name=="Shadow Word: Pain" then d.amount=d.amount*1.05
            elseif name=="Judgement of Fury" then d.cost=max(0,d.cost-100*.20) end
        end
    end
end
