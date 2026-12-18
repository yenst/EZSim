local _,ns=...
local max,min,floor=math.max,math.min,math.floor

local function copy(t)
    local result={}
    for k,v in pairs(t) do result[k]=v end
    return result
end

-- Leveling starts with the character sheet. Add only changes relative to
-- that snapshot. Never change the original spells, items or saved profiles.
local function add(a,stats,scale)
    if stats then
        for k,v in pairs(stats) do a[k]=(a[k] or 0)+v*scale end
    end
end

local function gearStats(a,g,sign)
    if not g then return end
    add(a,ns.Items[g.id][3],sign)
    add(a,ns.Enchants[g.enchant],sign)
    local points,suffix=ns.SuffixPoints[g.id],ns.Suffixes[g.suffix]
    if points and suffix then
        for k,v in pairs(suffix) do
            a[k]=(a[k] or 0)+sign*(k>=40 and v or floor(v*points/10000+.5))
        end
    end
end

function ns.LevelCaster(class,model)
    return class=="MAGE" or class=="PRIEST" or class=="WARLOCK"
        or model=="Balance" or model=="Elemental"
end

function ns.LevelHasConsumes(level,class,model,preset)
    local key=ns.LevelCaster(class,model) and (preset=="self" and "intellect" or "power") or "agility"
    return level>=ns.LevelPresets[key][1][1]
end

local function effects(c,consumes)
    local list={}
    local function choose(key)
        local rows=ns.LevelPresets[key]
        for i=#rows,1,-1 do
            local row=rows[i]
            if row[1]<=c.level then
                local stats=row[4]
                if (row[6] or 0)>0 then
                    stats=copy(stats)
                    stats[14]=floor(stats[14]+row[6]*(min(c.level,row[7])-row[1]))
                end
                -- Already present on the live sheet. Show no additional gain.
                if c.active and (c.active[key] or key=="intellect" and c.active.arcane
                    or key=="arcane" and c.active.intellect) then stats={} end
                list[#list+1]={id=row[2],name=row[3],spell=not consumes and row[2] or nil,
                    item=consumes and row[2] or nil,stats=stats}
                break
            end
        end
    end
    if consumes then
        if not c.caster then choose("agility") if not c.ranged then choose("strength") end end
        if c.caster or c.class=="PALADIN" or c.class=="SHAMAN" then
            if c.preset=="self" then choose("intellect") end
            choose("power")
        end
    elseif c.preset=="raid" or c.preset=="party" then
        choose("shout")
        choose("arcane")
        if c.preset=="raid" then choose("might") choose("mark") end
    end
    return list
end

function ns.LevelProfile(snapshot,db)
    local c=copy(snapshot)
    c.preset,c.consumables=db.levelPreset or "self",db.levelConsumes==true
    c.mob,c.family,c.areas=db.mob,db.family,db.areas
    c.useSlice=db.levelingSlice~=false
    c.buffList,c.consumeList=effects(c,false),effects(c,true)
    if #c.consumeList==0 then c.consumables=false end
    return c
end

local function weapon(c,x,slot,replacement,delta,haste,flat)
    local hand=slot==17
    local ranged=slot==18
    local key=hand and "off" or ranged and "ranged" or "weapon"
    local clock=hand and "offSpeed" or "speed"
    local old=c.gear[slot]
    local before=old and ns.Items[old.id]
    local after=replacement and ns.Items[replacement.id]
    local factor=hand and .5 or 1
    local speed=before and before[6]>0 and before[6] or c[clock] or 0
    if c.cat or c.bear then speed=c[clock] or 0 end
    local base=c[key] or 0
    local interval=c[clock] or speed
    if after and (not old or replacement.id~=old.id) and not c.cat and not c.bear then
        if after[6]<=0 then
            if hand then x.off,x.offSpeed,x.offDagger=nil,nil,nil end
            return
        end
        if before and before[6]>0 then
            -- Preserve other live bonuses, including the observed swing haste.
            base=base-factor*((before[7]+before[8])/2+(c.ap or 0)*speed/14)
            interval=interval*after[6]/speed
        else
            base,interval=0,after[6]
        end
        speed=after[6]
        base=base+factor*((after[7]+after[8])/2+(c.ap or 0)*speed/14)
        if hand then x.offDagger=after[4]==2 else x.dagger=after[4]==2 end
    end
    if interval>0 then
        x[key]=max(0,base+factor*(delta*speed/14+flat))
        x[clock]=interval/haste
    end
end

local schools={[2]=9,[3]=7,[4]=10,[5]=8,[6]=11,[7]=6}
function ns.LevelBuild(c,slot,replacement,omit)
    local a,counts={},{}
    local x=copy(c)
    local two=slot==16 and ns.Items[replacement.id][5]==4
    if slot then
        gearStats(a,c.gear[slot],-1)
        gearStats(a,replacement,1)
        if two then gearStats(a,c.gear[17],-1) end
    end
    local mob=ns.TargetMob(c)
    local function include(g,sign)
        if not g then return end
        local group=ns.Items[g.id][2]
        if group>0 then counts[group]=(counts[group] or 0)+sign end
        local cond=ns.Conditions[g.id]
        if sign>0 and cond then
            if cond.mob then add(a,cond.mob[mob],1) end
            if cond.area then
                for area,values in pairs(cond.area) do
                    if c.areas and c.areas[area] then add(a,values,1) end
                end
            end
        end
    end
    local original={}
    for index,g in pairs(c.gear) do
        local group=ns.Items[g.id][2]
        if group>0 then original[group]=(original[group] or 0)+1 end
        if index~=slot and not (two and index==17) then include(g,1) end
    end
    include(replacement,1)
    local bonuses={}
    for id,n in pairs(original) do
        local set=ns.Sets[id]
        if set then for k,v in pairs(set[2]) do if n>=k then add(a,v,-1) end end end
    end
    for id,n in pairs(counts) do
        local set=ns.Sets[id]
        if set then for k,v in pairs(set[2]) do if n>=k then
            add(a,v,1)
            bonuses[set[1].." "..k.."pc"]=true
        end end end
    end
    local function apply(list)
        for _,e in ipairs(list or {}) do if e.stats~=omit then add(a,e.stats,1) end end
    end
    if c.preset~="self" then apply(c.buffList) end
    if c.consumables then apply(c.consumeList) end
    local str,agi,int=a[0] or 0,a[1] or 0,a[3] or 0
    local delta=(a[14] or 0)+2*str
    if c.class=="ROGUE" then delta=(a[14] or 0)+str+agi end
    if c.cat or c.bear then delta=delta+(a[16] or 0)+(c.cat and agi or 0) end
    if c.ranged then delta=(a[15] or 0)+2*agi end
    local b=ns.Classes[c.class]
    local crit=(a[18] or 0)/1400
    x.crit=max(0,c.crit+crit+agi*b.CritPerAgiMaxLevel+(a[54] or 0)/100)
    x.ap=(c.ap or 0)+delta
    x.mana=max(0,c.mana+15*int+(a[30] or 0))
    local rating=(a[17] or 0)/1000
    x.hit=rating+(a[52] or 0)/100
    x.spellHit=rating+((a[49] or 0)+(a[53] or 0))/100
    local haste=max(.1,1+(a[19] or 0)/1000)
    local castHaste=haste
    haste=max(.1,haste+(a[60] or 0)/100)
    if c.ranged then
        weapon(c,x,18,slot==18 and replacement,delta,haste,0)
    else
        weapon(c,x,16,slot==16 and replacement,delta,haste,a[37] or 0)
        if two then x.off,x.offSpeed,x.offDagger=nil,nil,nil
        elseif c.offSpeed or slot==17 then
            weapon(c,x,17,slot==17 and replacement,delta,haste,a[79] or 0)
        end
    end
    x.spells={}
    for name,spell in pairs(c.spells) do
        local d=copy(spell)
        x.spells[name]=d
        if d.school and d.school>1 then
            local extra=((a[5] or 0)+(a[schools[d.school]] or 0))*d.coef
            d.bonus,d.damage=d.bonus+extra,d.damage+extra
            d.crit=max(0,d.crit+crit+int*b.CritPerIntMaxLevel+(a[55] or 0)/100)
            d.cast=d.cast/castHaste
        end
    end
    local s=ns.PrepareLeveling(x)
    s.bonuses=bonuses
    return s
end
