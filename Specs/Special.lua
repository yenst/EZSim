local _,ns=...
-- Convert summoned attacks into expected damage per activation, keeping
-- the regular use timer or weapon trigger. No pet events in the fight loop.
function ns.SpecialItem(s,c,a,id,slot,effects,omit)
    local v=ns.SpecialEffects[id]
    if not v or (not v.chill and (ns.Procs[id] or ns.OnUse[id])) then return end
    local damage=v.damage
    local chance,ppm=v.chance or 0,v.ppm or 0
    local magic=.83*s.magicTaken
    if v.swings then
        -- Approximate level 60 guardian attacks against a level 63 boss.
        local armor=3731-(omit=="armor" and 0 or c.preset=="raid" and 2755 or c.preset=="party" and 2250 or 0)
        damage=v.swings*v.hit*(1-.145-.4*.35+.05)*5500/(5500+armor)
        if v.buffets then
            -- Flame Buffet and Flame Breath have priority over autoattacks.
            -- One stack gives +60 fire damage at the spell coefficient for 45s.
            local landed=v.buffets*.83
            a[7]=a[7]+landed*60*45/180
            damage=damage+magic*(v.buffets*60+v.breaths*300)
        end
    elseif v.spits then
        -- Level 57 whelp versus a +6 target. Hardcasts hold its swings.
        damage=v.spits*v.hit*.50*s.magicTaken
    elseif v.chill then
        damage=v.chill*s.magicTaken
        chance=1
        if slot==17 then ppm,chance=60/ns.Items[id][6],0 end
    else
        if v.cast and (c.class=="ROGUE" or c.class=="WARRIOR" or c.model=="Feral Cat" or c.model=="Feral Bear") then return end
        if (v.mob and v.mob==s.mob) or (v.family and v.family==s.family) then
            damage=damage*v.mult
        end
        damage=damage*(v.always and s.magicTaken or magic)
    end
    effects(s,{{chance,ppm,v.icd or 0,v.duration or 0,v.cd or 0,{},damage}},slot==16,id)
end

function ns.UseBonus(s,a,v)
    if v.mana then a[31]=a[31]+5*v.mana/180 end
    if v.sp then a[5]=a[5]+v.sp end
    if v.haste then a[19]=a[19]+1000*v.haste end
    if v.physical then
        a[37]=a[37]+v.physical
        s.min,s.max=s.min+v.physical,s.max+v.physical
    end
    if v.resource then s.resourceBonus=v.resource end
    if v.poison then s.poisonBonus=v.poison end
    if v.vulnerability then s.magicTaken=s.magicTaken*(1+v.vulnerability) end
    if v.nature then s.natureUse=v.nature end
    if v.pet then s.petUse=v.pet end
    if v.detonation then s.detonation=v.detonation end
    if v.destruction then s.destruction=v.destruction end
end

function ns.UseActions(s)
    if s.resourceBonus then s.regen=s.regen+s.resourceBonus/180 end
    if not (s.natureUse or s.petUse or s.destruction) then return end
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if s.natureUse and (name=="Lightning Bolt" or name=="Chain Lightning" or name=="Earth Shock") then
            d.amount,d.cost=d.amount*(1+s.natureUse),d.cost*(1+s.natureUse)
        elseif s.petUse and (name=="Succubus" or name=="Lash of Pain" or name=="Imp") then
            d.amount=d.amount*(1+s.petUse)
        elseif s.destruction and (name=="Shadow Bolt" or name=="Immolate" or name=="Searing Pain") then
            d.crit=d.crit+s.destruction
        end
    end
end
