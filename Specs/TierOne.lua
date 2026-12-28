local _,ns=...
function ns.TierOneStats(s,c,a)
    local counts=s.setCounts
    for id,n in pairs(counts) do
        local target=ns.TierOneTargets[id]
        if n>=4 and target and s.mob==target.mob then
            if target.sp then a[5]=a[5]+target.sp
            else a[14],a[15]=a[14]+36,a[15]+36 end
        end
    end
    if (counts[2099] or 0)>=5 then s.evisDiscount=5 end
    if (counts[2100] or 0)>=5 then s.tapBonus=.20 end
    if (counts[2107] or 0)>=5 then s.shockCD=9 end
    if (counts[2111] or 0)>=5 then s.masteryCD=90 end
    if (counts[2115] or 0)>=5 then s.shiftCD=7 end
end

-- Only the 5pc effects that alter a damage rotation need action edits.
-- PvP/defensive cooldowns are intentionally excluded.
local cooldowns={
    [2101]={["Aimed Shot"]=1,["Multi-Shot"]=1,["Strider Kick"]=1},
    [2105]={["Shadow Word: Death"]=3},
    [2106]={["Judgement of Fury"]=.5},
    [2110]={Stormstrike=.5},
}
local fire={Pyroblast=true,Fireball=true,Scorch=true,["Fire Blast"]=true}
local function manaflare(s,c)
    local t=c.talents
    local charges=t["Fingers of Frost"] or 0
    local shatter=ns.Classes.MAGE.curves.Shatter[1][t.Shatter] or 0
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if d.magic and not d.passive then
            -- One more 15s Arcane Power window over a 180s fight.
            if not s.mage and (t["Arcane Power"] or 0)>0 then
                local extra=.30*15/180
                d.amount,d.cost=d.amount*(1+extra),d.cost*(1+extra)
            end
            if fire[name] and (t.Combustion or 0)>0 then
                s.combustion=4
            elseif not s.mage and name=="Frostbolt" and charges>0 and shatter>0 then
                -- Expected additional frozen casts for a Frostbolt filler.
                -- A new Fingers proc renews the previous charges.
                local hit=1-d.miss
                local extra=(1-.15*hit)^charges-(1-.20*hit)^charges
                d.crit=d.crit+extra*shatter/100
            end
        end
    end
end

function ns.TierOneActions(s,c)
    for id,n in pairs(s.setCounts) do
        if n>=5 then
            local reduction=cooldowns[id]
            if reduction then
                for i,d in ipairs(s.actions) do
                    local seconds=reduction[s.sources[i]]
                    if seconds then d.cd=d.cd-seconds end
                end
            elseif id==2102 then
                -- Bloodrage cooldown falls from 60s to 30s.
                if s.bloodrage then s.bloodrageCD=30
                else s.regen=s.regen+20/30-20/60 end
            elseif id==2114 then
                for i,d in ipairs(s.actions) do
                    if s.sources[i]=="Insect Swarm" then
                        d.amount=d.amount*(d.dot+4)/d.dot
                        d.dot,d.cd=d.dot+4,d.cd+4
                    end
                end
            elseif id==2098 then
                manaflare(s,c)
            end
        end
    end
end
