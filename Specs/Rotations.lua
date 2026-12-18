local _,ns=...
local max=math.max

function ns.RogueRotation(s,c,attack,swing,off,ap,dagger,pair,offSpeed,physical)
    local spells=ns.RotationRanks.ROGUE
    local function talent(name,i)
        local curve=ns.Classes.ROGUE.curves[name]
        local values=curve and curve[i or 1]
        return values and values[c.talents[name]] or 0
    end
    local function pct(name) return talent(name)/100 end
    -- The default APL starts visible and uses Vanish for Garrote at >=1s.
    -- Rank 6 ticks every three seconds, bypasses armor and can crit.
    local length=18+9*(c.talents["Blood Splatter"] or 0)
    local tick=(109+.0291*1.185*ap)*(1+talent("Opportunity",2)/100)
    local garrote=attack("Garrote",tick*(length/3)/physical,300,50+talent("Dirty Deeds"))
    garrote.opener,garrote.dot,garrote.combo,garrote.missRefund=1,length,1,.8*garrote.cost
    local shank=off and spells.Shank
    if shank then
        local d=attack("Shank",off*shank.base/100,10+talent("Flash of Steel",2)/1000,shank.cost)
        -- shank.go uses OutcomeMeleeSpecialCritOnly and always gives energy.
        d.miss=0
        d.returnPower=shank.extra+talent("Flash of Steel")
        s.shank=d
        -- Shank has priority over simultaneous swings.
        table.insert(s.actions,1,table.remove(s.actions))
        table.insert(s.sources,1,table.remove(s.sources))
        for _,action in ipairs(s.actions) do if action.wind then action.wind=action.wind+1 end end
    end
    local name="Sinister Strike"
    if pair and spells.Mutilate and (c.talents.Mutilate or 0)>0 then
        name="Mutilate"
    elseif dagger and spells.Backstab and (c.talents.Aggression or 0)==0 then
        name="Backstab"
    end
    local ability=spells[name]
    if not ability then return end
    local slice=c.useSlice and spells["Slice and Dice"]
    if slice then
        local d=attack("Slice and Dice",0,0,slice.cost-((s.setCounts and s.setCounts[498] or 0)>=3 and 10 or 0))
        d.slice,d.miss,d.crit=true,0,0
        d.ruthless,d.relentless=pct("Ruthlessness"),pct("Relentless Strikes")
        s.sliceHaste=1+slice.base/100
        s.sliceBase,s.sliceScale=slice.duration,1+pct("Improved Slice and Dice")
    end
    local fin=c.bookEvis and spells["Eviscerate IX"] or spells.Eviscerate
    local aggression=1+pct("Aggression")
    if fin then
        local amount=fin.base+5*(fin.extra+ap*.032277)
        -- Composure modifies the single-use Poised opener, never recurring finishers.
        local cost=max(0,fin.cost-(s.evisDiscount or 0)-15*(c.talents["Flawless Execution"] or 0))
        -- Go pctModTable applies each SPELLMOD_DAMAGE percentage multiplicatively.
        local d=attack("Eviscerate",amount*aggression*(1+pct("Coup de Grace"))*((s.setCounts and s.setCounts[497] or 0)>=5 and 1.15 or 1),0,cost)
        d.combo,d.ruthless,d.missRefund=-5,pct("Ruthlessness"),.8*cost
        d.relentless=pct("Relentless Strikes")
        if (c.talents["Cold Blood"] or 0)>0 then
            s.coldBlood=name=="Mutilate" and 4 or 5
        end
        d.finisher=name=="Mutilate" and 3 or name=="Backstab" and 4 or 5
        d.perPoint=d.amount*(fin.extra+ap*.032277)/amount
    end
    -- Go normalizes only the AP component of these special attacks.
    local normalized=swing+((dagger and 1.7 or 2.4)-s.speed)*ap/14
    local damage
    if name=="Mutilate" then
        local normalizedOff=off+(1.7-offSpeed)*ap/28*(1+pct("Dual Wield Specialization"))
        damage=normalized+normalizedOff+ability.extra
    elseif name=="Backstab" then damage=(normalized+ability.base)*1.5
    else damage=normalized+ability.base end
    local builder=attack(name,damage*aggression,0,ability.cost+talent("Efficient Strikes"))
    builder.missRefund=.8*builder.cost
    if fin or slice then builder.combo=name=="Mutilate" and 2 or 1 end
    builder.bonus=builder.bonus+pct("Lethality")
    if not slice and name=="Sinister Strike" then s.builderCost=builder.cost end
end

function ns.CatRotation(s,c,attack,swing,ap,physical,talent)
    local spells=ns.RotationRanks.DRUID
    local tear=1+talent("Rend and Tear")/100
    local genesis=1+talent("Genesis")/100
    local ferocity=c.talents.Ferocity or 0
    local rip,rake,bite=spells.Rip,spells.Rake,spells[c.bookBite and "Ferocious Bite VI" or "Ferocious Bite"]
    if rip then
        local tick=rip.base+5*rip.extra+4*rip.apCoef*ap
        local d=attack("Rip",tick*6/physical*tear*genesis,12,rip.cost)
        d.combo,d.dot,d.missRefund=-5,12,.8*d.cost
    end
    if rake then
        local value=rake.base+3*rake.extra+4*rake.apCoef*ap
        local d=attack("Rake",value/physical*tear*genesis*(1+talent("Savage Fury")/100),9,rake.cost-ferocity)
        d.combo,d.dot,d.missRefund=1,9,.8*d.cost
    end
    if (c.talents["Shifting Power"] or 0)>0 then s.shift=ns.Ranks[1322605][5][1] end
    if bite then
        local value=bite.base+5*(bite.extra+ap*bite.apCoef)
        local d=attack("Ferocious Bite",value*tear,0,bite.cost)
        d.combo,d.missRefund=-5,.8*d.cost
        d.biteEnergy=bite.energy/value
        d.keepEnergy=(c.talents["Predatory Discipline"] or 0)>0
    end
    local name="Shred"
    local a=spells[name]
    if a then
        local cost=a.cost+talent("Shredding Attacks")
        local d=attack(name,(swing+a.base)*a.extra/100*tear,0,cost)
        if rip or bite then d.combo=1 end
        d.missRefund=.8*cost
    end
end

-- Apply shared shot scaling and hit tables after resolving the trained rank.
function ns.HunterShots(sting,arcane,ap,miss,crit,improved,magicTaken)
    local scaled=ap*(magicTaken or 1)
    if sting then
        sting.amount=(sting.amount+.05*scaled*5)*(1+improved)
        sting.miss,sting.crit=miss,crit
    end
    if arcane then
        arcane.amount=arcane.amount+.105*scaled
        arcane.miss,arcane.crit,arcane.bonus=miss,crit,1
    end
end
