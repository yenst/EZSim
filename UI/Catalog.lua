local _,ns=...
local Theme=ns.Theme
local PAGE=8
local qualities={{0,"Any quality"},{2,"Uncommon +"},{3,"Rare +"},{4,"Epic +"},{5,"Legendary"}}

function ns.GearColor(quality)
    local lookup=C_Item and C_Item.GetItemQualityColor or GetItemQualityColor
    if quality and lookup then
        local r,g,b=lookup(quality)
        if r then return {r,g,b,1} end
    end
    return Theme.muted
end

-- Use the exact item link for bag items, equipment and result rows.
-- Uncached links can still display the database's base level and color.
function ns.GearInfo(g)
    if not g then return nil,Theme.border end
    local get=C_Item and C_Item.GetItemInfo or GetItemInfo
    local texture=C_Item and C_Item.GetItemIconByID or GetItemIcon
    local detail=C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo
    local quality,level,name
    if get then
        local n,_,q,l=get(g.link)
        name,quality,level=n,q,l
    end
    local raw=not g.link:find("|Hitem:",1,true)
    local label,q,ilvl
    if raw or not quality or not level then label,q,ilvl=ns.CatalogDisplay(g) end
    return texture and texture(g.id) or 134400,ns.GearColor(quality or q),detail and detail(g.link) or level or ilvl,
        g.link:match("|h%[(.-)%]|h") or (not raw and name) or label or name or ("Item "..g.id),get and not name
end

function ns.AddCatalogDetails(g)
    local info=ns.CatalogInfo(g.id)
    if not info then return end
    local text=info.kind.."    ·    iLvl "..info.level.."    ·    ID "..info.id
    GameTooltip:AddLine(text,.8,.8,.8)
    if info.phase~=1 then GameTooltip:AddLine("Unknown phase. Availability unconfirmed.",1,.75,.35) end
    if info.source then GameTooltip:AddLine(info.source,.7,.84,1,true) end
    if info.enchants[g.enchant] then GameTooltip:AddLine(info.enchants[g.enchant],.4,1,.65,true) end
    if g.suffix and ns.CatalogIndex.suffixes[g.suffix] then
        GameTooltip:AddLine("Sim suffix   "..ns.CatalogIndex.suffixes[g.suffix],.4,1,.85)
    end
end

local function hideTip(b)
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

-- Decorate only the eligible bag links when their tab is opened. Do not
-- replace the real enchant or random suffix with a catalog suggestion.
local function prepareBags(choices)
    local changed=false
    for _,row in ipairs(choices) do
        if not row.id then
            changed=true
            local g=row.gear
            local info=ns.CatalogInfo(g.id)
            row.id,row.kind,row.quality=g.id,info and info.kind or row.slot,info and info.quality or 0
            row.icon,row.color,row.level,row.name,row.pending=ns.GearInfo(g)
            row.level=row.level or 0
            local effect=info and info.enchants[g.enchant]
            row.source=effect and effect:gsub("^Enchant .- %- ","") or g.enchant>0 and "Enchant "..g.enchant or "None"
            row.search=nil
        end
    end
    if not changed then return end
    table.sort(choices,function(a,b)
        if a.level~=b.level then return a.level>b.level end
        if a.name~=b.name then return a.name<b.name end
        return a.gear.key<b.gear.key
    end)
end

-- Both sources share one slot picker in the space normally used by talents.
function ns.CreateCatalogPanel(parent,ui,edit,simSlot,close)
    local panel=CreateFrame("Frame",nil,parent)
    panel:SetPoint("TOPRIGHT",-12,-12)
    panel:SetSize(600,426)
    panel:Hide()
    panel:EnableMouseWheel(true)
    local rows,items,filtered,marked={},{},{},{}
    local catalog,bags={},{}
    local view=catalog
    local slot,other,baseline,missing
    local page,quality,allPhases,keep=1,1,false,true
    local variants,previous,inputChange,hidden
    local draw,filter,openVariants,back,switch,retryBags
    local title=ui.label(panel,0,4,295,13)
    local reset=ui.button(panel,"Reset slot",82,24,function() edit("resetSlot",slot) end)
    reset:SetPoint("TOPLEFT",304,0)
    local remove=ui.button(panel,"Empty slot",82,24,function() edit("empty",slot) end)
    remove:SetPoint("TOPLEFT",392,0)
    local returnButton=ui.button(panel,"Back to talents",120,24,function() back() end)
    returnButton:SetPoint("TOPRIGHT")
    local allTab=ui.button(panel,"All gear",82,26,function() switch(catalog) end)
    allTab:SetPoint("TOPLEFT",0,-32)
    local bagTab=ui.button(panel,"In bags",112,26,function() switch(bags) end,"bag","In bags")
    bagTab:SetPoint("TOPLEFT",88,-32)
    local enchant=ui.button(panel,"Keep enchant",112,26,function() keep=not keep draw(page) end,
        nil,"Reuse this slot's enchant on compatible catalog items")
    enchant.toggle=true
    enchant:SetPoint("TOPLEFT",206,-32)

    local function field(x,y,width,placeholder,pad)
        local frame=ui.boxed(panel,Theme.input,Theme.borderControl)
        frame:SetSize(width,26)
        frame:SetPoint("TOPLEFT",x,-y)
        local hint=ui.label(frame,7,7,width-12,11,Theme.muted)
        hint:SetText(placeholder)
        local box=CreateFrame("EditBox",nil,frame)
        ui.setFont(box,11)
        box:SetTextColor(unpack(Theme.text))
        box:SetPoint("TOPLEFT",7,0)
        box:SetPoint("BOTTOMRIGHT",pad or -7,0)
        box:SetAutoFocus(false)
        box:SetScript("OnEscapePressed",function(self) self:SetText("") self:ClearFocus() end)
        return frame,box,hint
    end
    local linkFrame,linkBox,linkHint=field(324,32,276,"Drop or paste item link or ID")
    local function clearLink()
        linkBox:SetText("")
        linkBox:ClearFocus()
    end
    local function submit()
        local raw=linkBox:GetText()
        local id=raw:match("^%s*(%d+)%s*$")
        local link=ui.extract(raw) or id and "item:"..id
        clearLink()
        edit("item",slot,link)
    end
    local function drop()
        if not GetCursorInfo then return end
        local kind,_,link=GetCursorInfo()
        if kind=="item" and link then
            ClearCursor()
            clearLink()
            edit("item",slot,link)
        end
    end
    linkBox:SetScript("OnTextChanged",function(self,user)
        linkHint:SetShown(self:GetText()=="")
        if user and self:GetText():find("|Hitem:",1,true) then submit() end
    end)
    linkBox:SetScript("OnEnterPressed",submit)
    linkFrame:EnableMouse(true)
    for _,f in ipairs({linkFrame,linkBox}) do
        f:SetScript("OnReceiveDrag",drop)
        f:SetScript("OnMouseDown",drop)
    end
    local searchField,search,searchHint=field(0,64,292,"Search item, ID, type, boss or zone",-28)
    local minimumField,minimum,minHint=field(298,64,78,"Min iLvl")
    for _,box in ipairs({search,minimum}) do
        box:SetScript("OnTextChanged",function() if not inputChange then filter(1) end end)
        box:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    end
    local bagHint=ui.label(panel,300,71,300,11,Theme.muted,"RIGHT")
    bagHint:SetText("Bag items keep their own enchants and suffixes.")
    minimum:SetMaxLetters(3)
    if minimum.SetNumeric then minimum:SetNumeric(true) end
    local clearSearch=ui.button(searchField,"",22,22,function() search:SetText("") end,"close","Clear search")
    clearSearch.toggle=false
    clearSearch:SetPoint("RIGHT",-2,0)
    local rarity=ui.button(panel,"Any quality",108,26,function()
        quality=quality%#qualities+1
        filter(1)
    end,nil,"Cycle minimum quality")
    rarity:SetPoint("TOPLEFT",382,-64)
    local phase=ui.button(panel,"Phase 1",104,26,function()
        allPhases=not allPhases
        filter(1)
    end,nil,"Switch between Phase 1 and all phases")
    phase.reason="All phases also includes items with unknown availability."
    phase:SetPoint("TOPRIGHT",0,-64)

    local list=CreateFrame("Frame",nil,panel)
    list:SetSize(600,258)
    list:SetPoint("TOPLEFT",0,-96)
    ui.solid(list,Theme.inset)
    local empty=ui.label(list,12,128,576,12,Theme.muted,"CENTER")
    empty:SetWordWrap(true)
    local function column(label,x,w,sort)
        local b=CreateFrame("Button",nil,list)
        b:SetSize(w,25)
        b:SetPoint("TOPLEFT",x,0)
        b.label=ui.label(b,0,6,w,11,Theme.muted)
        b.label:SetText(label)
        b:SetScript("OnClick",function() view.byName=sort filter(1) end)
        ui.solid(b,Theme.hoverWash,"HIGHLIGHT")
        return b.label
    end
    local itemColumn=column("Item",54,208,true)
    local levelColumn=column("iLvl",272,49,false)
    ui.label(list,330,6,70,11,Theme.muted):SetText("Type")
    local sourceColumn=ui.label(list,402,6,190,11,Theme.muted)

    local prev=ui.button(panel,"Prev",49,26,function() draw(page-1) end)
    prev:SetPoint("TOPLEFT",0,-362)
    local nextPage=ui.button(panel,"Next",49,26,function() draw(page+1) end)
    nextPage:SetPoint("TOPLEFT",53,-362)
    local count=ui.label(panel,112,369,226,11,Theme.muted)
    local clear=ui.button(panel,"Clear picks",92,26,function() marked={} draw(page) end)
    clear:SetPoint("TOPRIGHT",-162,-362)
    local function selectedLinks()
        local links={}
        for _,r in pairs(marked) do
            links[#links+1]=ns.CatalogLink(r,keep and baseline and baseline.enchant)
        end
        table.sort(links)
        return links
    end
    local compare=ui.button(panel,"Sim selected",156,26,function()
        simSlot(slot,selectedLinks())
    end,"run","Sim selected")
    compare:SetPoint("TOPRIGHT",0,-362)
    local sim=ui.button(panel,"Sim bags",156,26,function() simSlot(slot) end,"run","Compare every eligible bag item in this slot")
    sim:SetPoint("TOPRIGHT",0,-362)
    local note=ui.label(panel,0,403,600,11,Theme.muted)

    local function check(parent,handler,tip)
        local b=CreateFrame("Button",nil,parent)
        b:SetSize(26,25)
        b:SetPoint("LEFT")
        b.box=ui.boxed(b,Theme.input,Theme.borderControl)
        b.box:SetSize(14,14)
        b.box:SetPoint("CENTER")
        b.mark=ui.glyph(b.box,"check",12,Theme.accent)
        b.mark:SetPoint("CENTER")
        b:SetScript("OnClick",handler)
        b:SetScript("OnEnter",function(self)
            self.box.edge:SetColorTexture(unpack(Theme.accent))
            if tip then
                GameTooltip:SetOwner(self,"ANCHOR_TOP")
                GameTooltip:SetText(tip)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave",function(self)
            self.box.edge:SetColorTexture(unpack(Theme.borderControl))
            hideTip(self)
        end)
        function b:SetChecked(on)
            self.mark:SetShown(on)
            self.mark:SetVertexColor(unpack(Theme.accent))
        end
        return b
    end
    local head=CreateFrame("Frame",nil,list)
    head:SetPoint("TOPLEFT")
    head:SetSize(26,25)
    local pageCheck=check(head,function(self)
        local remove=self.mark:IsShown()
        for _,b in ipairs(rows) do
            if b.key then marked[b.key]=not remove and b.choice or nil end
        end
        draw(page)
    end,"Check or clear the items on this page")
    local function tooltip(b)
        local row=b.choice
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        ns.rowTooltip=true
        local ok=pcall(GameTooltip.SetHyperlink,GameTooltip,b.link or ("item:"..row.id))
        ns.rowTooltip=false
        if not ok or GameTooltip.NumLines and GameTooltip:NumLines()==0 then GameTooltip:SetText(row.name) end
        if not row.gear or not b.link:find("|Hitem:",1,true) then
            ns.AddCatalogDetails(row.gear or b.link and ns.Parse(b.link) or row)
        end
        if row.warning then GameTooltip:AddLine(row.warning,1,.75,.35,true) end
        if not row.gear and keep and baseline and baseline.enchant>0 and not row.enchants[baseline.enchant] then
            GameTooltip:AddLine("The current enchant cannot be carried over.",1,.75,.35,true)
        end
        local tip=row.gear and "Click to use this bag item in the simulation."
            or row.rolls and "Click to choose a random suffix." or b.current and "Current simulation item."
            or "Click to try this item. Check it to compare."
        GameTooltip:AddLine(tip,.4,1,.85)
        GameTooltip:Show()
    end
    for i=1,PAGE do
        local b=CreateFrame("Button",nil,list)
        b:SetSize(600,29)
        b:SetPoint("TOPLEFT",0,-26-(i-1)*29)
        if i%2==1 then ui.solid(b,Theme.rowAlt) end
        b.wash=ui.solid(b,Theme.hoverWash,"ARTWORK")
        ui.solid(b,Theme.hoverWash,"HIGHLIGHT")
        b.check=check(b,function()
            if b.key then
                if marked[b.key] then marked[b.key]=nil else marked[b.key]=b.choice end
                draw(page)
            end
        end)
        b.symbol=ui.label(b,0,7,26,13,Theme.accent,"CENTER")
        b.icon=b:CreateTexture(nil,"ARTWORK")
        b.icon:SetSize(22,22)
        b.icon:SetPoint("LEFT",26,0)
        b.icon:SetTexCoord(.07,.93,.07,.93)
        b.label=ui.label(b,54,8,212,11)
        b.level=ui.label(b,272,8,48,11,Theme.muted)
        b.kind=ui.label(b,330,8,70,10,Theme.muted)
        b.source=ui.label(b,402,2,193,10)
        b.detail=ui.label(b,402,15,193,10,Theme.muted)
        b:SetScript("OnEnter",tooltip)
        b:SetScript("OnLeave",hideTip)
        b:SetScript("OnClick",function(self)
            hideTip(self)
            if self.choice.rolls then openVariants(self.choice)
            elseif not self.current then edit("item",slot,self.link) end
        end)
        rows[i]=b
    end
    panel:SetScript("OnMouseWheel",function(_,delta) draw(page-delta) end)
    local function isCurrent(row)
        return baseline and baseline.id==row.id and (baseline.suffix or 0)==(row.suffix or 0)
            and (baseline.enchant==0 or keep and row.enchants[baseline.enchant]~=nil)
    end
    local function selections()
        local picked,rolls,names=0,{},{}
        for key,row in pairs(marked) do
            if isCurrent(row) then
                marked[key]=nil
            else
                picked=picked+1
                if row.suffix then rolls[row.id]=(rolls[row.id] or 0)+1 end
                if picked<=8 then names[#names+1]=row.name end
            end
        end
        table.sort(names)
        if picked>#names then names[#names+1]="… and "..(picked-#names).." more" end
        clear:SetDisabled(picked==0)
        compare.label:SetText("Sim selected ("..picked..")")
        compare:SetDisabled(picked==0 or missing~=nil)
        compare.reason=missing and "First choose "..missing.."." or
            picked==0 and "Check items in the list to compare them in "..ns.SlotNames[slot].."." or
            ns.SlotNames[slot].."    ·    "..picked.." selected\n"..table.concat(names,"\n")
        return rolls
    end
    function draw(index)
        local pages=math.max(1,math.ceil(#filtered/PAGE))
        page=math.max(1,math.min(index,pages))
        local offset=(page-1)*PAGE
        prev:SetDisabled(page==1)
        nextPage:SetDisabled(page==pages)
        local range=#filtered==0 and "No matches" or (offset+1).."–"..math.min(offset+PAGE,#filtered).." of "..#filtered
        count:SetText(range..(hidden>0 and "    ·    "..hidden.." hidden by phase" or ""))
        local rolls=selections()
        enchant:SetShown(view==catalog and baseline~=nil and baseline.enchant>0)
        enchant:SetSelected(keep)
        local icon=C_Item and C_Item.GetItemIconByID or GetItemIcon
        local any,all=false,true
        for i,b in ipairs(rows) do
            local row=filtered[offset+i]
            local refreshTip=GameTooltip:IsOwned(b) and GameTooltip:IsShown()
            if refreshTip then GameTooltip:Hide() end
            b.choice,b.key=row,nil
            b:SetShown(row~=nil)
            if row then
                b.current=not row.gear and not row.rolls and isCurrent(row)
                b.link=row.link or ns.CatalogLink(row,keep and baseline and baseline.enchant)
                b.key=not row.gear and not b.current and ns.CatalogLink(row) or nil
                local checked=b.key and marked[b.key]~=nil
                b.check:SetShown(b.key~=nil)
                b.check:SetChecked(checked==true)
                if b.key then any=true if not checked then all=false end end
                b.symbol:SetText(row.rolls and ">" or b.current and "•" or "")
                local pickedRolls=row.rolls and rolls[row.id]
                b.wash:SetShown(checked or b.current or pickedRolls~=nil)
                b.icon:SetTexture(row.icon or icon and icon(row.id) or 134400)
                b.label:SetText(row.suffix and ns.CatalogIndex.suffixes[row.suffix] or row.name)
                b.label:SetTextColor(unpack(row.color or ns.GearColor(row.quality)))
                b.level:SetText(row.level>0 and row.level..(row.phase and row.phase~=1 and "  ?" or "") or "")
                b.kind:SetText(pickedRolls and pickedRolls.." picked" or row.rolls and #row.rolls.." rolls" or row.kind)
                local first=row.source and row.source:match("^[^\n]+") or "Unknown"
                local main,detail=first:match("^(.-) · (.+)$")
                b.source:SetPoint("TOPLEFT",402,detail and -2 or -8)
                b.source:SetText(main or first)
                b.detail:SetText(detail or "")
                if refreshTip and b:IsMouseOver() then tooltip(b) end
            end
        end
        pageCheck:SetShown(any)
        pageCheck:SetChecked(any and all)
    end

    local function updateTitle()
        local suffixes=view==catalog and variants
        if suffixes then
            title:SetText("Suffixes    "..Theme.Hex(Theme.accent)..previous.item.name.."|r")
        else
            local _,color,_,name,pending=ns.GearInfo(baseline)
            panel.pending=pending
            title:SetText(ns.SlotNames[slot].."    "..Theme.Hex(baseline and color or Theme.muted)..(name or "Empty").."|r")
        end
        returnButton.label:SetText(suffixes and "Back to items" or "Back to talents")
    end
    function filter(index)
        if not slot then return end
        local text=search:GetText()
        local owned=view==bags
        if owned then
            prepareBags(bags.items)
            filtered,hidden=ns.FilterCatalog(bags.items,text,true,nil,nil,view.byName)
            empty:SetText(bags.error or bags.loading and "Waiting for bag item data…"
                or #bags.items==0 and "No eligible bag items for this slot. Try All gear."
                or "No matches in your bags. Try a different search.")
            note:SetText(bags.error or bags.loading and "Waiting for bag item data before comparing this slot."
                or "Click to try an item. Sim bags compares all eligible bag items, even outside this search.")
            searchHint:SetText("Search bag items, ID, type or enchant")
        else
            filtered,hidden=ns.FilterCatalog(variants or items,text,allPhases,qualities[quality][1],
                tonumber(minimum:GetText()),view.byName)
            empty:SetText(hidden>0 and "No Phase 1 matches. Choose All phases to see "..hidden.." more."
                or "No matches. Try a different search or lower the filters.")
            note:SetText("Click to try an item. Check items across pages to compare. Choose a suffix for random gear.")
            searchHint:SetText(variants and "Search suffixes" or "Search item, ID, type, boss or zone")
        end
        updateTitle()
        allTab:SetSelected(not owned)
        bagTab:SetSelected(owned)
        minimumField:SetShown(not owned)
        rarity:SetShown(not owned)
        phase:SetShown(not owned)
        bagHint:SetShown(owned)
        clear:SetShown(not owned)
        compare:SetShown(not owned)
        sim:SetShown(owned)
        retryBags:SetShown(owned and (bags.loading or bags.error~=nil))
        sourceColumn:SetText(owned and "Enchant" or "Source")
        itemColumn:SetText(not owned and variants and "Suffix" or view.byName and "Item   A–Z" or "Item")
        itemColumn:SetTextColor(unpack(view.byName and Theme.accent or Theme.muted))
        levelColumn:SetTextColor(unpack(view.byName and Theme.muted or Theme.accent))
        phase.label:SetText(allPhases and "All phases" or "Phase 1")
        phase:SetSelected(allPhases)
        rarity.label:SetText(qualities[quality][2])
        rarity:SetSelected(quality~=1)
        clearSearch:SetShown(text~="")
        searchHint:SetShown(text=="")
        minHint:SetShown(minimum:GetText()=="")
        empty:SetShown(#filtered==0)
        draw(index)
    end
    local function setQuery(value,reset)
        inputChange=true
        search:SetText(value)
        if reset then minimum:SetText("") end
        inputChange=false
        search:ClearFocus()
        minimum:ClearFocus()
    end
    function switch(nextView)
        if view==nextView then return end
        view.page,view.query=page,search:GetText()
        view=nextView
        setQuery(view.query or "")
        filter(view.page or 1)
    end
    function openVariants(row)
        previous={page=page,text=search:GetText(),item=row}
        variants=ns.CatalogVariants(row)
        setQuery("")
        filter(1)
    end
    function back()
        if view==bags or not variants then close() return end
        local restore=previous
        variants,previous=nil,nil
        setQuery(restore.text)
        filter(restore.page)
    end
    local function scanBags(retry)
        local waiting=not retry and panel.waiting
        panel.waiting={}
        local ok,list=pcall(ns.Candidates,panel.loadout,nil,slot,panel.waiting)
        bags.items=ok and list or {}
        bags.error=not ok and tostring(list) or nil
        bags.loading=next(panel.waiting)~=nil
        if bags.loading then
            for id in pairs(panel.waiting) do
                -- A failed request must not loop on a client event. Only
                -- the Retry button re-requests IDs already in flight.
                local previous=waiting and waiting[id]
                if previous=="failed" then
                    panel.waiting[id]="failed"
                    bags.error="Could not load bag item "..id..". Click Retry bags."
                elseif not previous and C_Item and C_Item.RequestLoadItemDataByID then
                    C_Item.RequestLoadItemDataByID(id)
                end
            end
        end
        bagTab.label:SetText("In bags ("..(bags.error and "!" or bags.loading and "…" or #bags.items)..")")
    end
    local function updateBags()
        sim.reason=missing and "First choose "..missing.."." or bags.error or bags.loading and "Waiting for bag item data." or nil
        sim:SetDisabled(#bags.items==0 or missing~=nil or bags.loading or bags.error~=nil)
        if view==bags then filter(page) end
    end
    retryBags=ui.button(panel,"Retry bags",92,26,function()
        scanBags(true)
        updateBags()
    end)
    retryBags:SetPoint("TOPRIGHT",-162,-362)
    -- Keep the count in sync in either tab, only while a slot is open.
    panel:SetScript("OnShow",function(self)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    end)
    panel:SetScript("OnHide",function(self)
        self:UnregisterEvent("BAG_UPDATE_DELAYED")
        self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        self.loadout,self.waiting=nil,nil
        search:ClearFocus()
        minimum:ClearFocus()
        clearLink()
    end)
    panel:SetScript("OnEvent",function(self,event,id,success)
        if not self.loadout then return end
        if event=="BAG_UPDATE_DELAYED" or self.waiting[id] then
            if event=="GET_ITEM_INFO_RECEIVED" and not success then self.waiting[id]="failed" end
            scanBags()
            updateBags()
        elseif success then
            if self.pending and baseline and baseline.id==id then updateTitle() end
            local refresh
            for _,row in ipairs(bags.items) do
                if row.pending and row.id==id then row.id=nil refresh=true end
            end
            if refresh and view==bags then filter(page) end
        end
    end)
    function panel:Close()
        slot,other,baseline,variants,previous=nil,nil,nil,nil,nil
        items,marked,filtered,bags.items={},{},{},nil
        self:Hide()
    end
    function panel:Refresh(c,id,partner)
        local slotChanged,pairedChange=slot~=id,other~=partner
        local rescan=slotChanged or pairedChange or not self.loadout
            or (baseline and baseline.key)~=(c.gear[id] and c.gear[id].key)
        slot,other,baseline,missing=id,partner,c.gear[id],ns.MissingWeapon(c)
        self.loadout=c
        reset:SetDisabled(not (c.changedSlots and c.changedSlots[slot]))
        remove:SetDisabled(not baseline or slot==16 or slot==18 and c.class=="HUNTER")
        if rescan then scanBags() end
        if slotChanged then
            view=catalog
            bags.page,bags.query=nil,nil
            items,marked=ns.CatalogForSlot(c,slot),{}
            variants,previous=nil,nil
            clearLink()
            setQuery("",true)
            filter(1)
        elseif pairedChange then
            -- A two-hander can displace a shield during a preview. Keep
            -- the search and any picks that still fit the revised pair.
            items=ns.CatalogForSlot(c,slot)
            local valid={}
            for _,item in ipairs(items) do valid[item.id]=true end
            for key,row in pairs(marked) do
                if not valid[row.id] then marked[key]=nil end
            end
            if previous and not valid[previous.item.id] then
                if view==catalog then back()
                else
                    catalog.page,catalog.query=previous.page,previous.text
                    variants,previous=nil,nil
                end
            elseif view==catalog then filter(page) end
        elseif view==catalog then
            updateTitle()
            draw(page)
        end
        updateBags()
        self:Show()
    end
    return panel
end
