local _,ns=...
local min,max,floor=math.min,math.max,math.floor
local ranks=ns.Ranks
ns.DamageIcons={}
for id,r in pairs(ranks) do ns.DamageIcons[r[1]]=id end

-- Experimental single-target DPS rotations. Prepare immutable attack values
-- once per swap. Only timers and accumulated damage change between fights.
function ns.PrepareDamage(s,c,a,slot,replacement,omit)
    local class,model=c.class,c.model
    local b,t=ns.Classes[class],c.talents
    local race=ns.RaceStats[c.race=="Scourge" and "UNDEAD" or c.race:upper()] or {}
    local function rank(name) return t[name] or 0 end
    local function talentValue(name,effect)
        local curve=b.curves[name]
        local row=curve and curve[effect or 1]
        return row and row[rank(name)] or 0
    end
    local function pct(name,effect) return talentValue(name,effect)/100 end
    local function raid(id,n) return c.preset=="raid" and omit~=id and n or 0 end
    local function party(id,n) return c.preset=="party" and omit~=id and n or 0 end
    local function item(index)
        local g=index==slot and replacement or c.gear[index]
        return g and ns.Items[g.id]
    end
    local main,off,bow=item(16),item(17),item(18)
    local hunter=class=="HUNTER"
    local cat,bear=model=="Feral Cat",model=="Feral Bear"
    local dual=not s.two and off and off[6]>0 and (class=="ROGUE" or class=="WARRIOR")
    local shield=not s.two and off and off[4]==7
    local tree=ns.DominantTree(class,t)
    local kings=1+raid("kings",.1)
    local mark=raid("mark",16)
    local str=floor((b.Strength+(race.Strength or 0)+a[0]+mark+raid("earth",42))*kings)
    local agi=floor((b.Agility+(race.Agility or 0)+a[1]+mark+raid("air",77))*kings)
    local int=floor((b.Intellect+(race.Intellect or 0)+a[3]+mark+raid("int",31))*kings)
    local spirit=(b.Spirit+(race.Spirit or 0)+a[13]+mark)*kings*(1+.03*rank("Dark Inspiration"))
    local spiritRegen=min(50,spirit)/4+max(0,spirit-50)/8
    int=floor(int*(1+.02*rank("Heart of the Wild")+.03*rank("Mental Strength")))
    if cat then str=floor(str*(1+.02*rank("Heart of the Wild"))) end
    local ap=b.AttackPower+a[14]+raid("shout",115)+raid("might",112)+party("ap",185)
    if hunter then
        assert(bow and bow[6]>0 and bow[11]<=3,"Equip a bow, gun or crossbow.")
        agi=floor(agi*(1+pct("Lightning Reflexes")))
        ap=b.RangedAttackPower+a[15]+2*agi+int*pct("Careful Aim")+raid("might",112)+party("ap",185)
    elseif class=="ROGUE" then ap=ap+str+agi
    else ap=ap+2*str end
    if cat or bear then ap=ap+a[16]+(cat and agi+120 or 180)+30*rank("Predatory Strikes") end
    if model=="Enhancement" then ap=ap+int*rank("Mental Dexterity")/3 end
    local crit=a[18]/1400+raid("crit",.03)+pct("Nature's Majesty")
    local haste=1+a[19]/1000+a[60]/100
    local sp=a[5]+.15*rank("Mental Quickness")*ap
    -- Average temporary stats over their estimated uptime. Direct damage
    -- effects are accounted for separately from the spell or swing.
    local procDPS=0
    for _,p in ipairs(s.procs) do
        local rate=p.cd>0 and 1/p.cd or (p.ppm>0 and p.ppm/60 or p.chance/s.speed)
        rate=rate/(1+rate*p.icd)
        local up=min(1,rate*p.duration)
        ap,sp,crit,haste=ap+p.ap*up,sp+p.sp*up,crit+p.crit*up,haste+p.haste*up
        procDPS=procDPS+rate*p.damage
    end
    local meleeCrit=crit+b.PhysicalCritPercent/100+agi*b.CritPerAgiMaxLevel+a[54]/100
        +.01*(rank("Malice")+rank("Thundering Strikes")+rank("Cruelty"))+pct("Sharpened Claws")+pct("Lethal Attacks")
    -- Expected uptime of the next three Flurry swings after a crit.
    haste=haste*(1+(1-(1-min(meleeCrit,1))^3)*pct("Flurry"))
    local spellCrit=crit+b.SpellCritPercent/100+int*b.CritPerIntMaxLevel+a[55]/100
    local hit=a[17]/1000+pct("Precision")+pct("Furious Precision")+pct("Surefooted")+pct("Nature's Reach",2)
    local miss=max(0,.08-hit-a[52]/100)+(hunter and 0 or max(0,.065-a[21]/1000))
    local resist=max(.01,.17-hit-(a[49]+a[53])/100-pct("Shadow Focus"))
    local physical=5500/(5500+max(0,3731-raid("armor",3360)-party("armor",2250)-a[20]))
    local speed=hunter and bow[6] or cat and 1 or bear and 2.5 or s.speed
    local weapon=hunter and bow or main
    local swing=((weapon[7]+weapon[8])/(2*weapon[6])+ap/14)*speed+a[37]
    if hunter then swing=swing*(1+.01*rank("Ranged Weapon Specialization")) end
    local energy=cat or class=="ROGUE"
    local rage=bear or class=="WARRIOR"
    s.pool=(energy or rage) and 100 or b.Mana+15*int-280+a[30]
    s.start=rage and 20 or s.pool
    s.regen=energy and 10 or rage and 0 or a[31]/5+raid("mana",58)+party("mana",17)
    if not energy and not rage then
        local share=(rank("Meditation")+rank("Arcane Meditation")+rank("Reflection"))/6
        if class=="MAGE" then share=share+.5 end
        s.regen=s.regen+spiritRegen*min(1,share)
        s.rest=spiritRegen*max(0,1-share)
        -- Approximate cooldown returns as a single use per 180 second fight.
        if class=="MAGE" then
            s.restore=8*16*(spiritRegen+a[31]/5)
            s.channel=8
            s.gems=true
        elseif model=="Balance" then
            s.restore=20*5*(spiritRegen+a[31]/5)
            s.channel=1.5
        elseif class=="PRIEST" then
            s.restore=5*ranks[1277328][6][1]+spirit
            s.channel=1.5
        elseif class=="SHAMAN" then
            if rank("Water Shield")>0 then s.water=s.pool*ranks[408511][5][1]/100 end
            if rank("Mana Tide Totem")>0 then s.restore,s.channel=.24*s.pool,1.5 end
        end
    end
    -- Rage from the reference boss's two-second swing, averaged over time.
    -- No incoming damage or survival score is reported.
    if bear or model=="Prot Warrior" then
        local conversion=.0091107836*63*63+3.225598133*63+4.2652911
        s.regen=2.5*.6*2601*1.25/conversion/2
    end
    s.bloodFrenzy=rank("Blood Frenzy")
    s.actions,s.sources={},{}
    local function attack(name,value,cd,cost,cast,magic)
        local i=#s.actions+1
        local d={amount=value*(magic and s.magicTaken or physical),miss=magic and resist or miss,
            crit=magic and spellCrit or meleeCrit,bonus=magic and .5 or 1,
            cd=cd,cost=cost,lock=max(energy and 1 or 1.5,cast or 0)/haste,cast=(cast or 0)/haste}
        s.sources[i],s.actions[i]=name,d
        return d
    end
    local function spell(id,school,cd,adjust,index)
        local r=ranks[id]
        local e=r[index or 5]
        local n=e[3]>0 and r[4]/e[3] or 1
        local damage=(e[1]+e[2]*(sp+a[school]))*n
        local cost=r[2]<0 and -r[2]*b.Mana/100 or r[2]
        local d=attack(r[1],damage,cd,cost,max(0,r[3]+(adjust or 0)),true)
        if n>1 then d.dot=r[4] d.crit=0 end
        return d
    end
    local function passive(name,value,period,magic)
        local d=attack(name,value,period,0,0,magic)
        d.passive=true
        return d
    end
    local melee=energy or rage or model=="Enhancement" or class=="PALADIN"
    if melee or hunter then
        local white=passive(hunter and "Auto Shot" or "White",swing,speed/haste)
        if rage then white.rage=((s.two or bear) and 4.5 or 3.46)*speed end
        if not hunter then white.glance=.4 end
        if dual then
            white.miss=miss+.19
            local oh=passive("Off hand",((off[7]+off[8])/2+ap*off[6]/14)*.5*(1+pct("Dual Wield Specialization")),off[6]/haste)
            oh.miss,oh.glance=white.miss,.4
            if rage then oh.rage=1.73*off[6] end
        end
        if melee and (s.windfury or model=="Enhancement") and not (cat or bear) then
            white.wind=#s.actions+1
            local wind=passive("Windfury",(swing+315*speed/14)*(model=="Enhancement" and 2 or 1),181)
            wind.trigger=true
        end
    end
    if procDPS>0 then
        local d=passive("Gear procs",procDPS/physical*3,3)
        d.miss,d.crit=0,0
    end

    if model=="Balance" then
        local cast=talentValue("Starlight Wrath")/1000
        local star=spell(25298,6,0,cast+talentValue("Eclipse",2)/1000)
        local wrath=spell(9912,10,0,cast)
        star.eclipse=rank("Eclipse")>0
        wrath.charges=talentValue("Eclipse",3)
        wrath.crit=wrath.crit+pct("Eclipse",5)
        star.bonus,wrath.bonus=.5+.1*rank("Vengeance"),.5+.1*rank("Vengeance")
        star.cost=star.cost*(1+pct("Moonglow"))
        wrath.cost=wrath.cost*(1+pct("Moonglow"))*(1+pct("Starlight Wrath",2))
    elseif cat or class=="ROGUE" then
        if cat then
            local tick=ranks[9896][5]
            local rip=attack("Rip",(tick[1]+5*tick[5]+4*tick[4]*ap)*6/physical,12,30)
            rip.combo,rip.dot,rip.crit=-5,12,0
            local rake=ranks[9904]
            local initial,bleed=rake[5],rake[6]
            local value=initial[1]+initial[4]*ap+3*(bleed[1]+bleed[4]*ap)
            local builder=attack("Rake",value/physical,9,40-rank("Ferocity"))
            builder.combo,builder.dot=1,9
            if rank("Shifting Power")>0 then s.shift=ranks[1322605][5][1] end
        end
        local bite=ranks[cat and 31018 or 31016]
        local fin=attack(bite[1],bite[5][1]+5*(bite[5][5]+ap*(cat and bite[5][4] or .032277)),0,bite[2])
        fin.combo=-5
        local mutilate=not cat and rank("Mutilate")>0 and dual and main[4]==2 and off[4]==2
        local backstab=not cat and main[4]==2 and not mutilate
        local r=ranks[cat and 9830 or mutilate and 1241584 or backstab and 25300 or 11294]
        local value=cat and (swing+r[5][1])*2 or mutilate and swing+(off[7]+off[8])/2+100
            or backstab and swing*1.5+r[5][1] or swing+r[5][1]
        local builder=attack(r[1],value,0,r[2]+talentValue("Shredding Attacks")+talentValue("Efficient Strikes"))
        builder.combo=mutilate and 2 or 1
        if cat then
            builder.amount=builder.amount*(1+pct("Rend and Tear"))
        else
            fin.amount=fin.amount*(1+pct("Coup de Grace"))
            builder.amount=builder.amount*(1+pct("Aggression"))
            builder.bonus=builder.bonus+pct("Lethality")
            passive("Instant Poison",112+.03*ap,dual and 4 or 8,true)
        end
    elseif bear then
        if rank("Primal Bite")>0 then attack("Primal Bite",swing+ranks[1238070][5][1],6,20) end
        if rank("Lacerate")>0 then
            local lacerate=attack("Lacerate",swing*.2+ranks[1235827][5][1]*5/physical,3,15)
            lacerate.stacking=true
        end
        attack("Maul",ranks[9881][5][1],speed/haste,15-rank("Ferocity"))
        attack("Swipe",ranks[9908][5][1]+.07*ap,0,20)
    elseif hunter then
        if rank("Aimed Shot")>0 then attack("Aimed Shot",swing+ranks[20904][5][1],6,310,2) end
        attack("Multi-Shot",swing,10,-ranks[2643][2]*b.Mana/100,.5)
        spell(25295,10,15)
        if not t["Aimed Shot"] then attack("Arcane Shot",ranks[14287][5][1]+.15*ap,6,-ranks[14287][2]*b.Mana/100,0,true) end
        if rank("Lone Wolf")>0 then
            for _,d in ipairs(s.actions) do d.amount=d.amount*1.15 end
        else passive("Pet", (90+.09*ap)*(1+.04*rank("Unleashed Fury")),2) end
    elseif model=="Mage" then
        if tree=="Fire" then
            if rank("Pyroblast")>0 and rank("Heating Up")>0 then
                local pyro=spell(18809,7,12,-ranks[18809][3])
                pyro.amount=pyro.amount+4*(ranks[18809][6][1]+.15*(sp+a[7]))*s.magicTaken
            end
            local d=spell(25306,7,0,talentValue("Accelerant")/1000)
            d.amount=d.amount*(1+.02*rank("Fire Power"))
            d.crit=d.crit+.02*rank("Critical Mass")
            d.bonus=.5+.12*rank("Ignite")
        elseif tree=="Arcane" then
            if rank("Arcane Blast")>0 then spell(1239700,6,6) end
            local d=spell(25346,6,0,5)
            d.amount,d.cost=d.amount*5,ranks[25345][2]
        else
            local d=spell(25304,8,0,-.1*rank("Improved Frostbolt"),6)
            d.bonus=.5+.1*rank("Ice Shards")
        end
    elseif model=="DPS Priest" then
        local pain=spell(10894,11,18+3*rank("Improved Shadow Word: Pain"))
        pain.amount,pain.dot=pain.amount*pain.cd/18,pain.cd
        spell(10947,11,8-.5*rank("Improved Mind Blast"))
        spell(1309636,11,12)
        local flay=spell(18807,11,0,3)
        flay.dot=nil
        flay.amount=flay.amount*(1+pct("Improved Mind Flay"))
        for _,d in ipairs(s.actions) do
            if not d.passive then
                d.amount=d.amount*(1+.02*rank("Darkness"))*(1+.1*rank("Shadowform"))*(1+.05*rank("Shadow Weaving"))
                d.cost=d.cost*(1-.5*rank("Shadowform"))
            end
        end
    elseif model=="Warlock" then
        s.tap=420+.8*sp
        -- Default to the Sayaad used by the SM/Ruin preset.
        local petPower=sp+max(a[7],a[11])
        local pet=passive("Succubus",.698*72.5435*2+(186+.17*petPower)/7,2)
        pet.amount=pet.amount*(1+pct("Unholy Power"))
        local lash=ranks[11780][5]
        passive("Lash of Pain",lash[1]+lash[2]*.1*petPower,12,true)
        if rank("Wrack")>0 then
            spell(1316697,11,6)
            spell(11713,11,24)
            spell(25311,11,18,talentValue("Improved Corruption")/1000)
        else spell(603,11,60).doom=true end
        if rank("Incinerate")>0 then
            spell(25309,7,15,0,6)
            spell(1293813,7,0)
        else
            local d=spell(11661,11,0,talentValue("Bane")/1000)
            d.amount=d.amount*(1+.02*rank("Shadow Mastery"))
            d.bonus=.5+.1*rank("Ruin")
        end
    elseif model=="Elemental" then
        local totem=ranks[10436][5]
        passive("Searing Totem",totem[1]+totem[2]*(sp+a[7]),2,true)
        local cast=talentValue("Elemental Alacrity")/1000-.5*rank("Lightning Mastery")*15/120
        local chain=spell(10605,10,6,cast)
        local bolt=spell(15208,10,0,cast)
        chain.bonus,bolt.bonus=.5+.1*rank("Elemental Fury"),.5+.1*rank("Elemental Fury")
        bolt.crit=bolt.crit+.05*rank("Call of Thunder")
        chain.crit=bolt.crit
        local low=ranks[10392]
        bolt.lowCost=low[2]
        bolt.lowRatio=(low[5][1]+low[5][2]*(sp+a[10]))*s.magicTaken/bolt.amount
        local mult=1+.01*rank("Concussion")+.05*rank("Lightning Overload")
        chain.amount,bolt.amount=chain.amount*mult,bolt.amount*mult
    elseif model=="Enhancement" then
        if rank("Stormstrike")>0 then attack("Stormstrike",swing,12-rank("Improved Stormstrike"),-ranks[17364][2]*b.Mana/100) end
        spell(10414,10,6+talentValue("Reverberation")/1000)
        if rank("Maelstrom Weapon")>0 then spell(15208,10,10,-2.5) end
    elseif model=="Protection" then
        local fury=ranks[20418][5]
        passive("Seal of Fury",fury[1]+fury[2]*(sp+a[9]),speed/haste,true)
        local judge=spell(20414,9,10-rank("Improved Judgement"))
        judge.cost=91
        spell(20924,9,8).amount=(30+.042*(sp+a[9]))*8*s.magicTaken
        if shield and rank("Holy Shield")>0 then
            local holy=spell(1239570,9,10,0,6)
            holy.amount=holy.amount*2
        end
        local strike=spell(10333,9,10-4*rank("Shieldsworn"))
        strike.amount=(strike.amount+swing*s.magicTaken)*.5
        strike.miss,strike.crit=miss,meleeCrit
        passive("Retribution Aura",20,2,true)
        if s.exorcism then spell(10314,9,15) end
    elseif class=="WARRIOR" then
        local execute=attack("Execute",ranks[20662][5][1],0,15+talentValue("Improved Execute")/10)
        execute.execute=15*physical
        if model=="Prot Warrior" then
            if shield then attack("Shield Slam",ranks[23925][6][1]+2*a[24],6,20) end
            attack("Revenge",ranks[25288][5][1],5,5)
        else
            if rank("Mortal Strike")>0 then attack("Mortal Strike",swing+ranks[21553][6][1],6,30)
            elseif rank("Bloodthirst")>0 then attack("Bloodthirst",ranks[23894][5][1]+ap*.45,6,30) end
            attack("Whirlwind",swing*(1+pct("Improved Whirlwind",2)),10+talentValue("Improved Whirlwind")/1000,25)
        end
        attack("Heroic Strike",ranks[25286][5][1],speed/haste,15-rank("Improved Heroic Strike")).reserve=30
    else error("Unknown damage model") end
    s.clocks,s.priority={},{}
    for i,d in ipairs(s.actions) do
        if hunter and not d.passive then
            d.bonus=d.bonus+pct("Mortal Shots")
            d.cost=d.cost*(1+pct("Efficiency"))
        elseif class=="WARRIOR" and not d.passive then
            d.bonus=d.bonus+pct("Impale")
        elseif class=="DRUID" then
            d.amount=d.amount*(1+pct("Naturalist",2))
        elseif not d.passive and class=="MAGE" then
            d.cost=d.cost*(1-.02*rank("Arcane Concentration"))
            d.refund=d.cost*.1*rank("Master of Elements")
        elseif not d.passive and class=="SHAMAN" then
            d.cost=d.cost*(1-.02*rank("Convection"))
            if d.lowCost then d.lowCost=d.lowCost*(1-.02*rank("Convection")) end
            d.refund=s.water
        end
        d.index=i
        d.need=d.cost+(d.reserve or 0)
        local list=d.passive and s.clocks or s.priority
        list[#list+1]=d
    end
    return s
end

-- Merge independent swing clocks with the next affordable priority action.
-- No per-event allocations. Reset all mutable state for paired replay.
local M=2147483647
function ns.DamageFight(s,seed,totals)
    local actions=s.actions
    for i=1,#actions do
        local d=actions[i]
        d.ready=d.trigger and 181 or d.execute and 144 or 0
    end
    local time,gcd,power,combo,sum,wind=0,0,s.start,0,0,0
    local shift,restore,gem,lastSpend=0,s.restore,s.gems and 0 or 181,-5
    local eclipse,stacks,expiry=0,0,0
    local clocks,priority,regen=s.clocks,s.priority,s.regen
    while time<180 do
        if time>=gem and s.pool-power>=1100 then
            power=power+ranks[gem==0 and 10058 or 10057][5][1]
            gem=time+120
        end
        if restore and power<s.pool*.2 then
            power=min(s.pool,power+restore)
            restore=nil
            gcd=time+s.channel
        end
        local wake,index=180,nil
        for i=1,#clocks do
            local d=clocks[i]
            if d.ready<wake then index,wake=d.index,d.ready end
        end
        -- Swings during a global cooldown cannot change which cast is due yet.
        if gcd<=wake then
            for i=1,#priority do
                local d=priority[i]
                local required=d.combo
                if (not required or (required<0 and combo>=5) or (required>0 and combo<5)) and (not d.eclipse or eclipse>0) then
                    local ready=d.ready>gcd and d.ready or gcd
                    if ready<=wake then
                        local missing=(d.lowCost and power<s.pool*.2 and d.lowCost or d.need)-power
                        if missing>.00001 and not s.tap then
                            if s.rest and s.rest>0 then
                                local delay=max(0,lastSpend+5-time)
                                local wait=missing<=delay*regen and missing/regen or delay+(missing-delay*regen)/(regen+s.rest)
                                if time+wait>ready then ready=time+wait end
                            elseif regen>0 then
                                local affordable=time+missing/regen
                                if affordable>ready then ready=affordable end
                            else ready=181 end
                        end
                        if ready<wake or (ready==wake and index and d.index<index) then
                            index,wake=d.index,ready
                            if ready==gcd then break end
                        end
                    end
                end
            end
        end
        if s.shift and power<30 and shift<=time then
            power=min(100,power+s.shift)
            shift=time+8
        elseif not index then break
        else
            if s.rest and wake>lastSpend+5 then power=power+s.rest*(wake-max(time,lastSpend+5)) end
            if regen>0 then power=power+(wake-time)*regen end
            if power>s.pool then power=s.pool end
            time=wake
            local d=actions[index]
            if s.tap and power+.00001<d.cost then
                power=min(s.pool,power+s.tap)
                gcd=time+1.5
            else
                local low=d.lowCost and power<s.pool*.2
                local cost=low and d.lowCost or d.cost
                if s.rest and cost>0 then lastSpend=time end
                power=power-cost
                if power<0 then power=0 end
                if d.eclipse then eclipse=eclipse-1 end
                d.ready=time+d.cd
                if not d.passive then gcd=time+d.lock end
                seed=seed*16807%M
                local roll=seed/M
                if roll>=d.miss and time+d.cast<=180 then
                    local amount=low and d.amount*d.lowRatio or d.amount
                    if d.charges then eclipse=eclipse+d.charges end
                    if d.stacking then
                        stacks=time<expiry and min(5,stacks+1) or 1
                        expiry=time+15
                        amount=amount*stacks
                    end
                    if d.doom and time+60>180 then amount=0 end
                    if d.execute then amount=amount+power*d.execute power=0 end
                    if d.dot then amount=amount*min(1,(180-time-d.cast)/d.dot) end
                    local glance=d.glance and roll<d.miss+d.glance
                    local critical=not glance and roll>1-d.crit
                    if glance then amount=amount*.65
                    elseif critical then amount=amount*(1+d.bonus) end
                    if critical and d.refund then power=min(s.pool,power+d.refund) end
                    if d.combo then combo=min(5,combo+d.combo) end
                    if critical and s.bloodFrenzy==2 and d.combo==1 then combo=min(5,combo+1) end
                    if d.rage then
                        power=power+d.rage*(critical and 2 or 1)
                        if power>100 then power=100 end
                    end
                    if d.wind and time>=wind then
                        seed=seed*16807%M
                        if seed/M<.2 then actions[d.wind].ready=time wind=time+3 end
                    end
                    sum=sum+amount
                    if totals then totals[index]=(totals[index] or 0)+amount/180 end
                end
            end
        end
    end
    return sum/180
end
