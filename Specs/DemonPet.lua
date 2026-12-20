local _,ns=...
local max=math.max

-- sim/warlock/pets.go. The owner's power already includes Demonic
-- Knowledge. The demon gets its own copy as well as the inherited share.
function ns.DemonPet(s,c,passive,sp,firePower,shadowPower,spellCrit,resist,haste,rank,pct)
    local imp=ns.CasterRotation(c)=="demoFire"
    local best=max(sp,firePower,shadowPower)
    local power=.1*best+60*pct("Demonic Knowledge")
    local mult=(1+pct("Unholy Power"))*(1+.03*rank("Soul Link"))
    if c.race=="Orc" then mult=mult*1.05 end
    -- Both presets apply Curse of the Elements themselves outside raid.
    -- Raid's magic debuff is already in s.magicTaken.
    local curse=c.preset=="raid" and 1 or 1.10
    local magic=mult*(1+pct("Master Demonologist",imp and 1 or 3))*curse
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
        local auto=passive("Succubus",(.698*72.543495*2+(186+.17*best)/7)*.83*mult,2/haste)
        auto.glance=.4
        auto.miss=.065+max(0,.08-max(0,.17-resist)*8/17)
        auto.crit=max(0,crit-.048)
        auto.demon=true
        local lash=ns.Ranks[11780][5]
        special=passive("Lash of Pain",(lash[1]+lash[2]*power)*(1+pct("Improved Sayaad"))*magic,12,true)
    end
    special.demon=true
    special.crit=imp and crit or crit+pct("Malevolence")
    special.miss=resist
    s.brandMax=rank("Demonic Brand")*2
    s.brandDamage=(66.5+.078*(imp and firePower or shadowPower))*magic*set*use*s.magicTaken
    s.brandCrit=crit*2147483647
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
