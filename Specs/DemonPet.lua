local _,ns=...
local max=math.max

-- Resolve the preset's demon before applying pet-dependent talents.
-- Forever's 18791 boosts Fire, 18789 boosts Shadow. Pact permits a
-- different demon to remain active alongside the sacrifice.
function ns.WarlockOptions(c,rotation,choice)
    local t=c.talents
    local pet,sac=c.demon,c.sacrifice
    local pact=(t["Demonic Pact"] or 0)>0
    local brand=rotation=="demoFire" or rotation=="demoShadow"
    if not pet or pet=="Auto" then pet=rotation=="demoFire" and "Imp" or "Succubus" end
    if not sac or sac=="Auto" then
        sac=(rotation=="demoFire" or rotation=="destro") and "Succubus" or "Imp"
        if brand and not pact then sac="None" end
    end
    if (t["Demonic Sacrifice"] or 0)==0 then sac="None" end
    if rotation=="destro" and (choice or c.rotation)=="destroPet" then
        pet,sac="Succubus","None"
    elseif sac~="None" then
        if not pact then pet="None" elseif pet==sac then sac="None" end
    end
    return pet,sac
end

function ns.WarlockDemonEffects(c,rotation,rank,pct)
    local pet,sac=ns.WarlockOptions(c,rotation)
    local active,imp=pet~="None",pet=="Imp"
    local owner=active and 1+.03*rank("Soul Link") or 1
    local fire=owner*(sac=="Succubus" and 1.15 or 1)
    local shadow=owner*(sac=="Imp" and 1.15 or 1)
    if active then
        if imp then fire=fire*(1+pct("Master Demonologist"))
        elseif pet=="Succubus" then shadow=shadow*(1+pct("Master Demonologist",3)) end
    end
    return active,fire,shadow,sac
end

-- sim/warlock/pets.go. The owner's power already includes Demonic
-- Knowledge. The demon gets its own copy as well as the inherited share.
function ns.DemonPet(s,c,passive,sp,firePower,shadowPower,spellCrit,resist,stats,rank,pct,intellect)
    local pet=ns.WarlockOptions(c,ns.CasterRotation(c))
    local imp=pet=="Imp"
    -- EV-0302. The demon takes the full rating. Owner speed effects
    -- apply separately to a melee swing and an Imp's Firebolt.
    local haste=(1+stats[19]/1000)*(1+stats[imp and 62 or 60]/100)
    if imp then haste=haste*(1+stats[59]/100) end
    local best=max(sp,firePower,shadowPower)
    local power=.1*best+60*pct("Demonic Knowledge")
    local mult=(1+pct("Unholy Power"))*(1+.03*rank("Soul Link"))
    if c.race=="Orc" then mult=mult*1.05 end
    -- Both presets apply Curse of the Elements themselves outside raid.
    -- Raid's magic debuff is already in s.magicTaken.
    local curse=c.preset=="raid" and 1 or 1.10
    if pet=="Voidwalker" then mult=mult*.5 elseif pet=="Felhunter" then mult=mult*.8 end
    local mastery=imp and pct("Master Demonologist") or pet=="Succubus" and pct("Master Demonologist",3) or 0
    local magic=mult*(1+mastery)*curse
    local crit=max(0,spellCrit)
    local set=(s.setCounts[500] or 0)>=3 and 1.05 or 1
    local use=1+(s.petUse or 0)
    local special
    if imp then
        -- Improved Imp increases Firebolt damage, its dummy cast-time
        -- effect is ignored by Go. Model continuous casts as in the APL.
        local r=ns.Ranks[11763]
        special=passive("Firebolt",(r[5][1]+r[5][2]*power)*(1+pct("Improved Imp",2))*magic*set*use,r[3]/haste,true)
    else
        -- 416189 affects only melee. The Unspoken 3pc and pet trinket
        -- are applied to these names by CasterSets.lua and Special.lua.
        local scale=pet=="Voidwalker" and .494 or pet=="Felhunter" and .691 or .698
        local baseAP=pet=="Felhunter" and 129*2 or 186
        local auto=passive(pet,(scale*72.543495*2+(baseAP+.17*best)/7)*.83*mult,2/haste)
        auto.glance=.4
        auto.miss=.065+max(0,.08-max(0,.17-resist)*8/17)
        auto.crit=max(0,crit-.048)
        auto.demon=true
        if pet=="Succubus" then
            local lash=ns.Ranks[11780][5]
            special=passive("Lash of Pain",(lash[1]+lash[2]*power)*(1+pct("Improved Sayaad"))*magic,12,true)
        end
    end
    if special then
        special.demon=true
        special.crit=imp and crit or crit+pct("Malevolence")
        special.miss=resist
        s.petSpell=special
        special.pool=(imp and 576+264*5 or 1066+70*11.5)*(1+pct("Fel Vitality"))
        special.regen=(intellect or 0)*(imp and .30 or .10)/5
        special.share=pct("Demonic Energies",2)
        special.manaCost=ns.Ranks[imp and 11763 or 11780][2]
    end
    if rank("Demonic Brand")==0 then return end
    s.brandMax=rank("Demonic Brand")*2
    s.brandDamage=(66.5+.078*(imp and firePower or shadowPower))*magic*set*use*s.magicTaken
    s.brandCrit=crit*2147483647
end

-- Update only on a special or Life Tap. Swings continue while waiting for mana.
function ns.DemonMana(d,time,tap)
    local mana=math.min(d.pool,d.mana+(time-d.updated)*d.regen)
    if tap then
        mana=math.min(d.pool,mana+tap*d.share)
    else
        mana=mana-d.manaCost
        d.cooldown=time+d.cd
    end
    d.updated,d.mana=time,mana
    local wait=mana>=d.manaCost and 0 or d.regen>0 and (d.manaCost-mana)/d.regen or 181
    d.ready=max(d.cooldown,time+wait)
end

function ns.DemonBrandSource(s)
    if not s.brandMax or s.brandMax==0 then return end
    s.brandIndex=#s.sources+1
    s.sources[s.brandIndex]="Demonic Brand"
    ns.DamageIcons["Demonic Brand"]=1293696
end

-- The brand itself always hits and cannot consume another charge.
function ns.DemonBrandHit(s,d,time,totals)
    s.brandCharges=s.brandCharges-1
    s.brandSeed=s.brandSeed*16807%2147483647
    local damage=s.brandDamage
    if s.brandSeed<s.brandCrit then damage=damage*1.5 end
    if totals then totals[s.brandIndex]=(totals[s.brandIndex] or 0)+damage/s.duration end
    return damage
end
