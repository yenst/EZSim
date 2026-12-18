local _,ns=...
local max,min=math.max,math.min
function ns.ClassSetStats(s,c,a)
    local n=s.setCounts
    if (n[530] or 0)>=4 and (c.talents["Lone Wolf"] or 0)==0 then
        a[14],a[15]=a[14]+50,a[15]+50
        s.petSetAP=50
    end
    if (n[523] or 0)>=2 then s.revengeBonus=75 end
end

local strikes={Backstab=true,["Sinister Strike"]=true,Hemorrhage=true}
local dreadnaught={["Heroic Strike"]=true,Revenge=true,["Shield Slam"]=true,["Sunder Armor"]=true}
local shots={["Auto Shot"]=true,["Aimed Shot"]=true,["Multi-Shot"]=true,["Arcane Shot"]=true}
function ns.ClassSetActions(s,c)
    local n=s.setCounts
    if not (n[479] or n[494] or n[509] or n[510] or n[530] or n[524] or n[496] or n[523]) then return end
    local crypt,bones=n[530] or 0,n[524] or 0
    for i,d in ipairs(s.actions) do
        local name=s.sources[i]
        if name=="Starfire" and (n[479] or 0)>=5 then d.crit=d.crit+.03 end
        if (n[494] or 0)>=3 and (name=="Rip" or name=="Ferocious Bite") then
            d.missRefund=(d.missRefund or 0)+30
        end
        if name=="Pet" then
            if (n[510] or 0)>=3 then d.amount=d.amount*1.03 end
        elseif shots[name] then
            if name=="Auto Shot" then
                -- Striker's 5pc makes Rapid Fire ready at 180s. That second
                -- use falls exactly outside the fixed fight duration.
                s.rapidFireCD=(n[509] or 0)>=5 and 180 or 300
                if crypt>=2 then d.cd=d.cd*(1+.4*15/180)/(1+.4*19/180) end
            elseif name=="Arcane Shot" then
                if (n[509] or 0)>=3 then d.cost=d.cost*.9 end
            elseif crypt>=8 then d.cost=max(0,d.cost-20) end
            if crypt>=6 then d.refund=50 end
        elseif bones>=4 and strikes[name] then
            d.refund=5
            d.reveals=bones>=8
        elseif bones>=8 and name=="Eviscerate" then
            d.flawChance=.05
        elseif (n[496] or 0)>=5 and name=="Thunder Clap" then
            d.amount=d.amount*1.5
        elseif (n[496] or 0)>=3 and name=="Battle Shout" then
            d.cost=d.cost*.65
        elseif (n[523] or 0)>=6 and dreadnaught[name] then
            -- Hit does not reduce dodge or parry.
            d.miss=max(0,d.miss-min(.05,s.warriorMiss))
        end
    end
end
