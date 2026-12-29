local _,ns=...
local Theme=ns.Theme
local format=string.format
local LEFT,RIGHT=300,600
local PAGE,STRIDE=14,25

local function rowDeltaText(row)
    local delta = row.delta or 0
    local hex = math.abs(delta)<=(row.ci or 0) and Theme.Hex(Theme.accent) or delta >= 0 and ns.UI.GOOD_HEX or ns.UI.BAD_HEX
    return format("%s%+.1f|r  %s%+.2f%%|r", hex, delta, hex, row.percent or 0)
end

local spellIDs = {
    ["Force Reactive Disk"]=22600, ["Siphon Health"]=18652, ["Swift Judgement"]=1310994,
    ["Instant Poison"]=11337, ["Deadly Poison"]=11354, Garrote=11290,
    ["Hand of Justice"]=15600, Ironfoe=1301046, ["Hack and Slash"]=13960,
    ["Auto Shot"]=75, ["Off hand"]=6603, White=6603, Righteousness=20293, Command=20920, Fury=20423,
    Judgement=20271, ["Holy Strike"]=10333, Consecration=20924,
    ["Hammer of Wrath"]=24239, Exorcism=10314, ["Holy Shock"]=20930,
    ["Touch of the Grave"]=127802, Windfury=10610, ["Holy Hand Grenade"]=1317268,
}

local function abilityIcon(name, spell)
    local id = spell or spellIDs[name] or ns.DamageIcons[name]
    local texture = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    if id and texture then
        local icon=texture(id)
        if icon then return icon end
    end
    if name=="Gear procs" then return "Interface\\Icons\\INV_Jewelry_TrinketPVP_01" end
    return "Interface\\Icons\\INV_Sword_04"
end

local function rowIcon(row)
    local lookup=C_Item and C_Item.GetItemIconByID or GetItemIcon
    local id=row.gear and row.gear.id
    return id and lookup and lookup(id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function thumbnail(parent,size)
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(size,size)
    icon:SetPoint("LEFT",2,0)
    icon:SetTexCoord(.07,.93,.07,.93)
    return icon
end

local function hideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

-- Keep the completed run and the next comparison separate. A profile or
-- model switch must not relabel an earlier result or a replay of it.
function ns.CreateResults(body,ui,reports,onView,onResim,onApply)
    local panel=CreateFrame("Frame",nil,body)
    panel:SetAllPoints()
    panel:Hide()
    local function label(parent,x,y,w,size,color,align)
        local f=ui.text(parent,size,color,align)
        f:SetPoint("TOPLEFT",x,-y)
        f:SetWidth(w)
        return f
    end
    local function rule(parent,y)
        local line=parent:CreateTexture(nil,"ARTWORK")
        line:SetColorTexture(unpack(Theme.hairline))
        line:SetHeight(1)
        line:SetPoint("TOPLEFT",0,-y)
        line:SetPoint("TOPRIGHT",0,-y)
    end
    local left=CreateFrame("Frame",nil,panel)
    left:SetPoint("TOPLEFT",12,-12)
    left:SetSize(LEFT,460)
    label(left,0,6,180,13):SetText("Run summary")
    local resim=ui.button(left,"Resim",94,26,onResim,"resim","Resim")
    resim:SetPoint("TOPRIGHT")
    resim.reason="Repeat this setup with fresh rolls, including the original items."
    local info=CreateFrame("Frame",nil,left)
    info:SetSize(LEFT,296)
    info:SetPoint("TOPLEFT",0,-36)
    ui.solid(info,Theme.inset)
    info:EnableMouse(true)
    info:SetScript("OnEnter",ui.showTip)
    info:SetScript("OnLeave",hideTip)
    local dps=label(info,14,13,272,24)
    local ci=label(info,14,46,272,11,Theme.muted)
    local mode=label(info,14,68,272,11,Theme.accent)
    local original=label(info,14,90,272,11,Theme.muted)
    local change=label(info,14,107,272,11)
    local fields=CreateFrame("Frame",nil,info)
    fields:SetSize(272,156)
    rule(fields,0)
    local values={}
    for i,name in ipairs({"Loadout","Model","Rotation","Talents","Buffs","Target"}) do
        local y=11+(i-1)*25
        label(fields,0,y,68,11,Theme.muted):SetText(name)
        values[i]=label(fields,69,y,203,11,nil,"RIGHT")
    end
    label(left,0,352,LEFT,13):SetText("Next comparison")
    local source=label(left,0,378,LEFT,11)
    local settings=label(left,0,397,LEFT,11,Theme.muted)
    -- The shared paste/drop box in Window.lua sits below these labels.

    local function summary(r,key,stale,nextSource,nextSettings)
        resim:SetShown(r.snapshot~=nil)
        dps:SetText(format("%.1f %sDPS|r",r.dps or 0,ns.UI.MUTED_HEX))
        ci:SetText(r.ci and r.ci>0 and format("±%.1f   95%% CI",r.ci) or "")
        local kind=r.mode=="slot" and (r.catalog and "Selected gear" or "Bag items")
            or (r.mode=="bags" or key=="bags") and "Bag scan" or r.mode=="compare" and "Comparison"
            or key=="buffs" and "Buff gains" or key=="consumes" and "Consumable gains" or "Damage"
        if r.model and r.model~="Retribution" then kind=kind.."  ·  Experimental" end
        if r.sliceUptime and key=="damage" and r.mode=="equipped" then
            kind=format("Slice and Dice  ·  %.0f%%",r.sliceUptime)
        end
        local caption=kind=="Damage" and r.seals or kind
        if stale then caption="Previous  ·  "..r.source.."  ·  "..r.preset end
        if r.partial then caption="Partial  ·  "..caption end
        mode:SetText(caption)
        mode:SetTextColor(unpack(Theme.accent))
        info.tip=kind.."  ·  "..r.source..(r.model and "  ·  "..r.model or "")
        info.reason=r.setup
        if r.sliceUptime then
            info.reason=info.reason..format("\nSlice and Dice uptime %.1f%%. Haste is included in both swing totals.",r.sliceUptime)
        end
        if r.performance and ns.db.monitor then
            info.reason=info.reason.."\n"..ui.performanceText(r.performance)
        end
        local diff=r.change
        original:SetShown(diff~=nil)
        change:SetShown(diff~=nil)
        if diff then
            original:SetText(format("Original %.1f DPS",diff.dps))
            change:SetText(ns.UI.FormatDelta(diff.delta,diff.percent,diff.ci,false))
        end
        fields:SetPoint("TOPLEFT",14,diff and -134 or -102)
        local c=r.snapshot or {}
        local split=c.talents and ns.TalentLayout[c.class] and ns.TalentTotals(c.class,c.talents)
        values[1]:SetText(r.source)
        values[2]:SetText(ns.SpecIcon(r.model)..(r.model or "—"))
        values[3]:SetText(r.rotationLabel or "—")
        values[4]:SetText(split and table.concat(split," / ") or "—")
        values[5]:SetText(r.preset..(c.consumables and " + consumes" or ""))
        values[6]:SetText(r.encounter or "Level 63")
        source:SetText(nextSource)
        settings:SetText(nextSettings)
    end

    local right=CreateFrame("Frame",nil,panel)
    right:SetPoint("TOPRIGHT",-12,-12)
    right:SetSize(RIGHT,460)
    right:EnableMouseWheel(true)
    local tabs={}
    for _,report in ipairs(reports) do
        local key,name,icon=unpack(report)
        tabs[key]=ui.button(right,name,144,26,function() onView(key) end,icon)
    end
    local heading=label(right,0,6,RIGHT,13)
    local function showTabs(r,key)
        local x=0
        for _,report in ipairs(reports) do
            local id=report[1]
            local tab=tabs[id]
            local show=r.plan and r.plan[id]
            tab:SetShown(show==true)
            if show then
                tab:SetPoint("TOPLEFT",x,0)
                tab:SetSelected(id==key)
                x=x+6+tab:GetWidth()
            end
        end
        heading:SetShown(x==0)
        if r.mode=="slot" then
            heading:SetText(ns.SlotNames[r.slot].."   ·   "..ui.gearLabel(r.snapshot.gear[r.slot]))
        else
            heading:SetText(r.mode=="bags" and "Bag upgrades" or "Item comparison")
        end
    end

    local list=CreateFrame("Frame",nil,right)
    list:SetSize(RIGHT,380)
    list:SetPoint("TOPLEFT",0,-36)
    ui.solid(list,Theme.inset)
    local title=label(list,9,7,440,11)
    local itemLevel=label(list,257,7,35,11,Theme.muted,"RIGHT")
    itemLevel:SetText("iLvl")
    local slot=label(list,312,7,92,11,Theme.muted)
    slot:SetText("Slot")
    local value=label(list,416,7,104,11,Theme.muted,"RIGHT")
    local extra=label(list,524,7,67,11,Theme.muted,"RIGHT")
    local empty=label(list,20,174,RIGHT-40,12,Theme.muted,"CENTER")
    rule(list,26)
    local count=label(right,0,439,180,11,Theme.muted)
    local help=label(right,169,439,310,11,Theme.muted,"CENTER")
    local rows,bars={},{}
    local run,view,stale,entries,gains,offset
    local draw

    local function hoverItem(self)
        local v=self.data
        if not v.link then return end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        ns.rowTooltip=true
        local ok=pcall(GameTooltip.SetHyperlink,GameTooltip,v.link)
        ns.rowTooltip=false
        if not ok or GameTooltip.NumLines and GameTooltip:NumLines()==0 then
            GameTooltip:SetText(v.gear and ui.gearLabel(v.gear) or v.link)
        end
        GameTooltip:AddLine(v.slot.."   "..ns.UI.FormatDelta(v.delta,v.percent,v.ci,run.source),1,1,1)
        if run.catalog then ns.AddCatalogDetails(v.gear) end
        if v.sets and v.sets~="" then GameTooltip:AddLine(v.sets,Theme.accent[1],Theme.accent[2],Theme.accent[3],true) end
        if v.gear and not stale then GameTooltip:AddLine("Click to try this item in "..v.slot.." for the sim.",.4,1,.85) end
        if v.warning then GameTooltip:AddLine(v.warning,.94,.72,.28,true) end
        GameTooltip:Show()
    end
    local function makeRow(i,item)
        local f=CreateFrame(item and "Button" or "Frame",nil,list)
        f:SetSize(RIGHT,STRIDE)
        f:SetPoint("TOPLEFT",0,-28-(i-1)*STRIDE)
        if i%2==1 then ui.solid(f,Theme.rowAlt) end
        f.icon=thumbnail(f,18)
        f.name=label(f,26,6,item and 224 or 178,11)
        f.percent=label(f,524,6,67,11,Theme.muted,"RIGHT")
        if item then
            ui.solid(f,Theme.hoverWash,"HIGHLIGHT")
            f.level=label(f,257,6,35,11,Theme.muted,"RIGHT")
            f.slot=label(f,312,6,98,11,Theme.muted)
            f.delta=label(f,406,6,114,11,nil,"RIGHT")
            f:SetScript("OnEnter",hoverItem)
            f:SetScript("OnLeave",hideTip)
            f:SetScript("OnClick",function(self)
                if stale or not self.data.gear then return end
                hideTip(self)
                onApply(self.data)
            end)
        else
            local track=f:CreateTexture(nil,"BACKGROUND")
            track:SetPoint("LEFT",212,0)
            track:SetSize(220,5)
            track:SetColorTexture(unpack(Theme.hairline))
            f.fill=f:CreateTexture(nil,"ARTWORK")
            f.fill:SetPoint("LEFT",212,0)
            f.fill:SetHeight(5)
            f.val=label(f,437,6,83,11,nil,"RIGHT")
        end
        return f
    end

    local function paintItem(f,v)
        local hover=GameTooltip:IsOwned(f) and GameTooltip:IsShown()
        if hover then GameTooltip:Hide() end
        f.data,f.link=v,v.link
        f.icon:SetTexture(rowIcon(v))
        f.name:SetText(v.gear and ui.gearLabel(v.gear) or v.link or "")
        local level
        if v.gear then
            if run.catalog then level=select(3,ns.CatalogDisplay(v.gear))
            else level=select(3,ns.GearInfo(v.gear)) end
        end
        f.level:SetText(level or "—")
        local note=v.warning or v.sets and v.sets~=""
        f.slot:SetText((note and Theme.Hex(Theme.accent).."•|r " or "")..v.slot)
        f.delta:SetText(rowDeltaText(v))
        f.percent:SetText(v.ci and format("±%.1f",v.ci) or "")
        if hover and f:IsMouseOver() then hoverItem(f) end
    end
    local function paintBar(f,v,peak)
        local lookup=C_Item and C_Item.GetItemIconByID or GetItemIcon
        f.icon:SetTexture(v.item and lookup and lookup(v.item) or abilityIcon(v.name,v.spell))
        f.name:SetText(v.name)
        local frac=peak>0 and math.abs(v.dps)/peak or 0
        f.fill:SetShown(frac>0)
        f.fill:SetWidth(math.max(1,math.floor(220*frac+.5)))
        f.fill:SetColorTexture(Theme.accent[1],Theme.accent[2],Theme.accent[3],.85)
        f.val:SetText(format(gains and "%+.1f" or "%.1f",v.dps))
        local share=run.dps>0 and 100*v.dps/run.dps or 0
        f.percent:SetText(gains and format("±%.1f",v.ci) or format("%.1f%%",share))
    end

    local prev=ui.button(right,"Prev",54,26,function() draw(offset-PAGE) end)
    local nextPage=ui.button(right,"Next",54,26,function() draw(offset+PAGE) end)
    prev:SetPoint("BOTTOMRIGHT",-58,0)
    nextPage:SetPoint("BOTTOMRIGHT")
    right:SetScript("OnMouseWheel",function(_,d)
        if entries and #entries>PAGE then draw(offset-3*d) end
    end)
    function draw(start)
        local n=#entries
        offset=math.max(0,math.min(start,n-PAGE))
        prev:SetShown(n>PAGE)
        nextPage:SetShown(n>PAGE)
        prev:SetDisabled(offset==0)
        nextPage:SetDisabled(offset+PAGE>=n)
        count:SetText(n>PAGE and format("%d–%d of %d",offset+1,math.min(offset+PAGE,n),n) or "")
        local items=run.mode~="equipped" or view=="bags"
        local peak=not items and n>0 and math.max(math.abs(entries[1].dps),math.abs(entries[n].dps)) or 0
        for i=1,PAGE do
            local v=entries[i+offset]
            if rows[i] and (not items or not v) then hideTip(rows[i]) rows[i]:Hide() end
            if bars[i] and (items or not v) then bars[i]:Hide() end
            if v then
                local pool=items and rows or bars
                local f=pool[i] or makeRow(i,items)
                pool[i]=f
                if items then paintItem(f,v) else paintBar(f,v,peak) end
                f:Show()
            end
        end
    end

    local function itemTitle(r)
        if r.mode~="compare" or not r.rows[1] then
            return format("%s (%d)",r.mode=="slot" and "Items" or "Upgrades",#r.rows)
        end
        local best=r.rows[1]
        local verdict=ns.UI.GOOD_HEX.."Upgrade"
        if best.delta<=best.ci then
            verdict=ns.UI.BAD_HEX.."Downgrade"
            for _,v in ipairs(r.rows) do
                if v.delta+v.ci>=0 then verdict=Theme.Hex(Theme.accent).."Too close to call" break end
            end
        end
        if r.partial then verdict=Theme.Hex(Theme.accent).."Partial estimate" end
        return verdict.."|r  ·  "..best.slot
    end
    function panel:Render(r,key,old,nextSource,nextSettings)
        if not r then self:Hide() return end
        summary(r,key,old,nextSource,nextSettings)
        showTabs(r,key)
        if run~=r or view~=key then offset=0 end
        run,view,stale=r,key,old
        local items=r.mode~="equipped" or key=="bags"
        gains=not items and r[key]
        title:SetWidth(items and 244 or 400)
        if items then
            entries=r.rows
            title:SetText(itemTitle(r))
        elseif gains then
            entries=gains.entries
            title:SetText(format("Combined   %+.1f DPS  ±%.1f",gains.total,gains.ci))
        else
            entries={}
            for name,dps in pairs(r.breakdown) do entries[#entries+1]={name=name,dps=dps} end
            table.sort(entries,function(a,b) return a.dps>b.dps end)
            title:SetText("Damage by source")
        end
        itemLevel:SetShown(items)
        slot:SetShown(items)
        value:SetText((items or gains) and "DPS change" or "DPS")
        extra:SetText((items or gains) and "95% CI" or "Share")
        help:SetText(items and not old and #entries>0 and "Click an item to try it in the simulation." or "")
        empty:SetShown(#entries==0)
        empty:SetText(r.mode=="slot" and "No eligible items for this slot." or items and "No upgrades found in bags." or "No damage recorded.")
        draw(offset)
        self:Show()
    end
    return panel
end
