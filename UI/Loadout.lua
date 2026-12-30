local _,ns=...
local Theme=ns.Theme
local columns={{1,2,3,15,5,4,19,9},{10,6,7,8,11,12,13,14},{16,17,18}}
local inventory={"Head","Neck","Shoulder","Shirt","Chest","Waist","Legs","Feet","Wrist","Hands",
    "Finger0","Finger1","Trinket0","Trinket1","Back","MainHand","SecondaryHand","Ranged","Tabard"}
local partner={[11]=12,[12]=11,[13]=14,[14]=13,[16]=17,[17]=16}

local function slotKey(c,id)
    if c.gear[id] then return c.gear[id].key end
    return c.omitted and c.omitted[id]
end

local function emptyIcon(slot)
    local lookup=C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or GetInventorySlotInfo
    if lookup then
        local _,icon=lookup(inventory[slot].."Slot")
        return icon
    end
end

local function showItem(b)
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    local g=b.item
    if g then
        ns.rowTooltip=true
        local ok=pcall(GameTooltip.SetHyperlink,GameTooltip,g.link)
        ns.rowTooltip=false
        if not ok or GameTooltip.NumLines and GameTooltip:NumLines()==0 then
            GameTooltip:SetText(ns.CatalogDisplay(g) or g.link)
        end
        if not g.link:find("|Hitem:",1,true) then ns.AddCatalogDetails(g) end
    else GameTooltip:SetText(ns.SlotNames[b.slot]) end
    if g then GameTooltip:AddLine(ns.SlotNames[b.slot],1,1,1) end
    if b.blocked then GameTooltip:AddLine(b.blocked,1,.75,.35,true)
    else
        GameTooltip:AddLine("Click to pick an item or drop one here.",.8,.8,.8)
        if b.modified then
            GameTooltip:AddLine("Original   "..(b.original and b.original.link or "Empty"),1,1,1,true)
            GameTooltip:AddLine("Right-click to restore this slot.",.4,1,.85)
        end
    end
    GameTooltip:Show()
end

local function hideTip(b)
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

-- Keep icon art on a mouse-transparent child, like Shiftkit, so later
-- EllesmereUI button skin refreshes cannot strip it.
local function addWidgets(ui)
    function ui.label(parent,x,y,w,size,color,justify)
        local f=ui.text(parent,size,color,justify)
        f:SetPoint("TOPLEFT",x,-y)
        f:SetWidth(w)
        return f
    end
    function ui.tile(parent,size,badgeWidth,onEnter)
        local b=CreateFrame("Button",nil,parent)
        b:SetSize(size,size)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        local art=CreateFrame("Frame",nil,b)
        art:SetAllPoints()
        art:EnableMouse(false)
        b.edge=ui.solid(art,Theme.border)
        b.pic=art:CreateTexture(nil,"ARTWORK")
        b.pic:SetPoint("TOPLEFT",2,-2)
        b.pic:SetPoint("BOTTOMRIGHT",-2,2)
        b.pic:SetTexCoord(.07,.93,.07,.93)
        b.changed=art:CreateTexture(nil,"OVERLAY")
        b.changed:SetSize(9,4)
        b.changed:SetPoint("TOPLEFT")
        b.changed:SetColorTexture(.3,1,.85,1)
        local badge=CreateFrame("Frame",nil,art)
        b.badge=badge
        badge:SetPoint("BOTTOMRIGHT",2,-2)
        badge:SetSize(badgeWidth,14)
        ui.solid(badge,{0,0,0,.94})
        b.number=ui.text(badge,10,nil,"CENTER")
        b.number:SetPoint("CENTER")
        local hover=art:CreateTexture(nil,"OVERLAY")
        hover:SetAllPoints()
        hover:SetColorTexture(1,1,1,.14)
        hover:Hide()
        b:SetScript("OnEnter",function(self) hover:Show() onEnter(self) end)
        b:SetScript("OnLeave",function(self) hover:Hide() hideTip(self) end)
        return b
    end
end

local function createCharacter(gear,ui)
    local center=CreateFrame("Frame",nil,gear)
    center:SetSize(200,302)
    center:SetPoint("TOP",0,-9)
    local name=ui.label(center,0,6,200,14,nil,"CENTER")
    local level=ui.label(center,0,27,200,11,Theme.muted,"CENTER")
    local spec=ui.label(center,0,44,200,11,nil,"CENTER")
    local note=ui.label(center,0,284,200,10,Theme.muted,"CENTER")
    local model=CreateFrame("PlayerModel",nil,center)
    model:SetPoint("TOPLEFT",0,-62)
    model:SetSize(200,218)
    model:EnableMouse(false)
    model:SetScript("OnShow",function(self) self:SetUnit("player") end)
    local crest=center:CreateTexture(nil,"ARTWORK")
    crest:SetSize(94,94)
    crest:SetPoint("CENTER")
    crest:SetTexCoord(.07,.93,.07,.93)
    function center:Refresh(c)
        local saved=ns.profiles[ns.db.activeProfile]
        local character=saved and saved.character or ns.character or UnitName("player")
        name:SetText(character:match("^[^-]+"))
        local color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
        if color then name:SetTextColor(color.r,color.g,color.b) end
        local class=LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.class] or c.class
        level:SetText("Level 60   ·   "..class)
        spec:SetText(ns.SpecIcon(c.model)..c.model)
        local live=not saved and model.SetUnit~=nil
        model:SetShown(live)
        crest:SetShown(not live)
        if not live then crest:SetTexture("Interface\\Icons\\ClassIcon_"..c.class) end
        note:SetText(live and "Live appearance" or saved and "Saved profile" or "Live")
    end
    return center
end

function ns.CreateLoadoutEditor(body,ui,run,simSlot,done)
    addWidgets(ui)
    local editor=CreateFrame("Frame",nil,body)
    editor:SetAllPoints()
    editor:Hide()
    local content=CreateFrame("Frame",nil,editor)
    content:SetAllPoints()
    local status=ui.label(editor,12,450,602,11)
    local function message(value,color)
        status:SetTextColor(unpack(color or Theme.muted))
        status:SetText(value or "Simulation only. Your equipped items and learned talents stay unchanged.")
    end
    local slot,context,catalog,presets,pickingPreset
    local function edit(action,key,value)
        message()
        local ok,reason=ns.ChangeLoadout(action,key,value)
        if reason then message(reason,ok and Theme.accent or Theme.bad) end
        return ok
    end
    local function selectSlot(index)
        slot=index
        pickingPreset=false
        if presets then presets:Hide() end
        message()
        editor:Refresh()
    end
    function editor:Insert(link)
        if not slot then return false end
        edit("item",slot,link)
        return true
    end
    function editor:ClosePicker()
        slot=nil
        pickingPreset=false
        if presets then presets:Hide() end
        if catalog then catalog:Close() end
        message()
    end
    function editor:OpenPresets()
        self:ClosePicker()
        if not presets then
            presets=ns.CreatePresetPanel(content,ui,function(model,kind,index,name)
                if model~=select(2,ns.CurrentModel()) then editor:Refresh() return end
                if edit("preset",kind,index) then
                    selectSlot(nil)
                    message("Applied to the sim · "..name,Theme.accent)
                end
            end,function() selectSlot(nil) end)
        end
        pickingPreset=true
        self:Refresh()
    end
    local heading=ui.label(content,12,16,203,13)
    local resetGear=ui.button(content,"Reset gear",92,24,function() edit("resetGear") end)
    resetGear:SetPoint("TOPLEFT",220,-12)
    local gear=CreateFrame("Frame",nil,content)
    gear:SetSize(300,362)
    gear:SetPoint("TOPLEFT",12,-44)
    ui.solid(gear,Theme.inset)
    local character=createCharacter(gear,ui)
    local tiles={}
    local function drawSlot(b)
        local icon,color,level,_,pending=ns.GearInfo(b.item)
        b.pending=pending
        b.pic:SetTexture(icon or b.empty or 134400)
        b.pic:SetDesaturated(not b.item or b.omitted)
        b.pic:SetAlpha(b.item and 1 or .42)
        b.edge:SetColorTexture(unpack(b.slot==slot and Theme.accent or color))
        b.changed:SetShown(b.modified==true)
        b.number:SetTextColor(unpack(color))
        b.number:SetText(level or "")
        b.badge:SetShown(not b.cosmetic and level~=nil)
    end
    -- Saved profiles and pasted IDs can refer to items the client has
    -- never seen. Repaint just those slots as their details arrive.
    editor:SetScript("OnShow",function(self) self:RegisterEvent("GET_ITEM_INFO_RECEIVED") end)
    editor:SetScript("OnHide",function(self) self:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
    editor:SetScript("OnEvent",function(_,_,id,success)
        if not success then return end
        for _,b in pairs(tiles) do
            if b.pending and b.item.id==id then
                drawSlot(b)
            end
        end
    end)
    local function dropItem(b)
        if not GetCursorInfo then return end
        local kind,_,link=GetCursorInfo()
        if kind=="item" and link then
            ClearCursor()
            if b.blocked then message(b.blocked,Theme.bad)
            else edit("item",b.slot,link) end
            return true
        end
    end
    for col,slots in ipairs(columns) do
        for i,id in ipairs(slots) do
            local b=ui.tile(gear,34,21,showItem)
            if col==3 then b:SetPoint("TOP",41*(i-2),-318)
            else b:SetPoint("TOPLEFT",col==1 and 9 or 257,-9-(i-1)*39) end
            b.slot,b.empty=id,emptyIcon(id)
            b.cosmetic=id==4 or id==19
            b:SetScript("OnReceiveDrag",dropItem)
            b:SetScript("OnClick",function(self,mouse)
                hideTip(self)
                if dropItem(self) then return end
                if self.blocked then message(self.blocked,Theme.bad)
                elseif mouse=="RightButton" then
                    if self.modified then edit("resetSlot",self.slot) end
                elseif slot==self.slot then selectSlot(nil)
                else selectSlot(self.slot) end
            end)
            tiles[id]=b
        end
    end
    ui.label(content,12,415,300,11,Theme.muted):SetText("Pick a slot to browse gear. Right-click to restore.")
    local talents=ns.CreateTalentPanel(content,ui,edit,function() editor:OpenPresets() end)
    local reset=ui.button(editor,"Reset all",86,30,function() edit("reset") end)
    reset:SetPoint("BOTTOMRIGHT",-222,12)
    local collapse=ui.button(editor,"Done",84,30,done,nil,"Return to General and keep simulation edits")
    collapse:SetPoint("BOTTOMRIGHT",-132,12)
    local simulate=ui.button(editor,"Run sim",114,30,run,"run","Run the reports selected on General")
    simulate:SetPoint("BOTTOMRIGHT",-12,12)
    local loading=ui.label(editor,80,200,776,13,Theme.muted,"CENTER")
    local retry=ui.button(editor,"Retry",96,26,function() editor:Refresh() end)
    retry:SetPoint("CENTER",0,3)
    function editor:Refresh()
        local ok,c=pcall(ns.Snapshot)
        content:SetShown(ok)
        loading:SetShown(not ok)
        retry:SetShown(not ok)
        reset:SetDisabled(not ns.draft)
        local missing=ok and ns.MissingWeapon(c)
        simulate:SetDisabled(not ok or not self.canRun or missing~=nil)
        simulate.reason=missing and "First choose "..missing.."." or not self.canRun and "Select a report on General."
            or ns.draft and "Compare all edits with the original loadout." or nil
        if not ok then
            self:ClosePicker()
            loading:SetText(tostring(c):gsub("^.-:%d+: ",""))
            return
        end
        message()
        if context~=ns.db.activeProfile then self:ClosePicker() end
        context=ns.db.activeProfile
        if missing then message("Choose "..missing.." to run the sim.",Theme.accent)
        elseif c.original and ns.MissingWeapon(c.original) then
            message("The original loadout lacks a required weapon. Only edited DPS is available.",Theme.accent)
        end
        local profile=ns.profiles[context]
        heading:SetText("Gear    "..Theme.Hex(Theme.accent)..ns.ProfileLabel(context).."|r")
        resetGear:SetDisabled(not c.gearPreset and (not c.changedSlots or not next(c.changedSlots)))
        local two=ns.TwoHanded(c)
        if slot==17 and two or c.omitted and c.omitted[slot] then slot=nil end
        for id,b in pairs(tiles) do
            b.omitted=c.omitted and c.omitted[id]~=nil or false
            local g=c.gear[id]
            if b.omitted or b.cosmetic then
                if profile then g=ns.Parse(profile.links[id])
                else g=ns.Parse(GetInventoryItemLink("player",id)) end
            end
            b.blocked=b.cosmetic and "Cosmetic slot. Excluded from DPS." or b.omitted and "Unsupported item. Excluded from DPS."
                or id==17 and two and "Choose a one-handed weapon first." or nil
            b.item=g
            b.modified=c.changedSlots and c.changedSlots[id]
            b.original=c.original and c.original.gear[id]
            drawSlot(b)
        end
        character:Refresh(c)
        talents:SetShown(not slot and not pickingPreset)
        if pickingPreset then
            presets:Refresh(c)
        elseif slot then
            if not catalog then
                catalog=ns.CreateCatalogPanel(content,ui,edit,simSlot,function() selectSlot(nil) end)
            end
            catalog:Refresh(c,slot,slotKey(c,partner[slot]))
        else
            if catalog and catalog:IsShown() then catalog:Close() end
            talents:Render(c)
        end
    end
    message()
    return editor
end
