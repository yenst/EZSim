local _,ns=...
local Theme=ns.Theme
local PAGE=6

local icons={
    Balance="Spell_Nature_StarFall", ["Feral Cat"]="Ability_Druid_CatForm",
    ["Feral Bear"]="Ability_Racial_BearForm", Hunter="ClassIcon_Hunter",
    Mage="ClassIcon_Mage", ["DPS Priest"]="Spell_Shadow_ShadowWordPain",
    Rogue="ClassIcon_Rogue", Elemental="Spell_Nature_Lightning",
    Enhancement="Spell_Nature_LightningShield", Warlock="ClassIcon_Warlock",
    ["DPS Warrior"]="Ability_Warrior_InnerRage", ["Prot Warrior"]="Ability_Warrior_DefensiveStance",
    Holy="Spell_Holy_HolyBolt",
    Protection="Ability_Paladin_ShieldOfTheTemplar",
    Retribution="Spell_Holy_AuraOfLight",
}

function ns.SpecIcon(spec)
    local icon=icons[spec]
    return icon and ("|TInterface\\Icons\\"..icon..":14:14:0:0:64:64:5:59:5:59|t ") or ""
end

-- A saved build's dominant talent tree can differ from the simulation model.
function ns.ProfileSpec(profile)
    if not profile then return end
    if profile.class and profile.class~="PALADIN" then return profile.model end
    return ns.DominantTree("PALADIN",profile.talents)
end

-- Floating menu, independent of the General form's layout.
function ns.CreateProfilePicker(source,button,text,boxed,setFont,close)
    local popup=boxed(source,Theme.input,Theme.borderControl)
    popup:Hide()
    popup:SetPoint("TOPLEFT",source,"BOTTOMLEFT",0,-2)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    local panel=CreateFrame("Frame",nil,popup)
    panel:SetAllPoints()
    panel:EnableMouseWheel(true)
    local width=source:GetWidth()
    local ids,rows,page={}, {},1
    local action,pending
    local heading=text(panel,10,Theme.muted,"CENTER")
    local function choose(id)
        if ns.SelectProfile(id) then close() end
    end
    local live=button(panel,"Live",width-8,24,function() choose(nil) end,nil,"Current gear and talents")
    live:SetPoint("TOPLEFT",4,-4)
    heading:SetPoint("BOTTOM",0,8)
    local prev,nextPage
    local function showPage(index)
        local pages=math.max(1,math.ceil(#ids/PAGE))
        page=math.max(1,math.min(index,pages))
        local count=math.min(PAGE,#ids-(page-1)*PAGE)
        popup:SetSize(width,32+count*36+(ns.db.activeProfile and 26 or 0)+(pages>1 and 24 or 0))
        heading:SetText(page.." / "..pages)
        heading:SetShown(pages>1)
        prev:SetShown(pages>1)
        nextPage:SetShown(pages>1)
        prev:SetDisabled(page==1)
        nextPage:SetDisabled(page==pages)
        for i,row in ipairs(rows) do
            local id=ids[(page-1)*PAGE+i]
            local profile=ns.profiles[id]
            row.profile=id
            row:SetShown(profile~=nil)
            if profile then
                row.label:SetText(profile.name)
                row.ownerLabel:SetText(ns.SpecIcon(ns.ProfileSpec(profile))..profile.character)
                row.tip=profile.name
                row:SetSelected(id==ns.db.activeProfile)
            end
        end
    end
    prev=button(panel,"<",26,20,function() showPage(page-1) end)
    nextPage=button(panel,">",26,20,function() showPage(page+1) end)
    prev:SetPoint("BOTTOMLEFT",4,4)
    nextPage:SetPoint("BOTTOMRIGHT",-4,4)
    panel:SetScript("OnMouseWheel",function(_,d) showPage(page-d) end)
    for i=1,PAGE do
        local row=button(panel,"Profile",width-8,34,function(self) choose(self.profile) end)
        row:SetPoint("TOPLEFT",4,-30-(i-1)*36)
        row.label:ClearAllPoints()
        row.label:SetPoint("TOPLEFT",9,-3)
        row.label:SetWidth(width-26)
        row.label:SetJustifyH("LEFT")
        row.ownerLabel=text(row,10,Theme.muted)
        row.ownerLabel:SetPoint("BOTTOMLEFT",9,3)
        row.ownerLabel:SetWidth(width-26)
        rows[i]=row
    end

    local editor=CreateFrame("Frame",nil,popup)
    editor:SetAllPoints()
    local prompt=text(editor,11,Theme.muted)
    prompt:SetPoint("TOPLEFT",8,-8)
    prompt:SetWordWrap(true)
    prompt:SetWidth(360)
    local border=boxed(editor,Theme.input,Theme.borderControl)
    border:SetPoint("BOTTOMLEFT",8,8)
    border:SetSize(211,26)
    local box=CreateFrame("EditBox",nil,border)
    box:SetPoint("TOPLEFT",7,0)
    box:SetPoint("BOTTOMRIGHT",-7,0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(24)
    local hint=text(border,11,Theme.muted)
    hint:SetPoint("LEFT",7,0)
    hint:SetText("Profile name")
    box:SetScript("OnTextChanged",function(self) hint:SetShown(self:GetText()=="") end)
    setFont(box,11)
    box:SetTextColor(unpack(Theme.text))
    local submit
    local function edit(mode)
        panel:Hide()
        popup:SetSize(376,76)
        editor:Show()
        action,pending=mode,nil
        local profile=ns.profiles[ns.db.activeProfile]
        local deleting=mode=="delete"
        border:SetShown(not deleting)
        if deleting then
            box:ClearFocus()
            prompt:SetText("Delete "..profile.name.." on "..profile.character.."?")
            submit.label:SetText("Confirm")
        else
            box:SetText(mode=="rename" and profile.name or "")
            prompt:SetText(mode=="rename" and "Rename profile" or "Save "..(ns.character or "live").." gear and talents as")
            submit.label:SetText(mode=="rename" and "Apply" or "Save")
            box:SetFocus()
            box:HighlightText()
        end
    end
    local function accept()
        local ok,err,existing=ns.EditProfile(action,pending or box:GetText())
        if ok then close() return end
        prompt:SetText(err)
        if existing then
            action,pending="replace",existing
            submit.label:SetText("Replace")
            box:ClearFocus()
            border:Hide()
        end
    end
    submit=button(editor,"Save",78,26,accept)
    submit:SetPoint("BOTTOMLEFT",225,8)
    local cancel=button(editor,"Close",59,26,close)
    cancel:SetPoint("BOTTOMRIGHT",-8,8)
    local rename=button(panel,"Rename",(width-12)/2,22,function() edit("rename") end)
    local delete=button(panel,"Delete",(width-12)/2,22,function() edit("delete") end)
    delete:SetPoint("LEFT",rename,"RIGHT",4,0)
    box:SetScript("OnEnterPressed",function() if not pending then accept() end end)
    box:SetScript("OnEscapePressed",close)
    popup:SetScript("OnEvent",function(self)
        if not self:IsMouseOver() and not source:IsMouseOver() then close() end
    end)
    popup:SetScript("OnHide",function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        box:ClearFocus()
    end)
    function popup:Open(focus)
        self:Show()
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        if focus then edit("save") return end
        editor:Hide()
        panel:Show()
        ids={}
        local active=ns.db.activeProfile
        for id,p in pairs(ns.profiles) do if not p.live then ids[#ids+1]=id end end
        table.sort(ids,function(a,b)
            local x,y=ns.profiles[a],ns.profiles[b]
            if x.owner~=y.owner then
                if x.owner==ns.owner then return true end
                if y.owner==ns.owner then return false end
                if x.character~=y.character then return x.character<y.character end
                return x.owner<y.owner
            end
            return x.name:lower()<y.name:lower()
        end)
        local index=1
        for i,id in ipairs(ids) do if id==active then index=i end end
        local capped=UnitLevel("player")==60
        live.label:SetText(capped and "Live" or (#ids==0 and "No level 60 profiles" or "Live requires level 60"))
        live:SetDisabled(not capped)
        live:SetSelected(capped and not active)
        rename:SetShown(active~=nil)
        delete:SetShown(active~=nil)
        rename:ClearAllPoints()
        rename:SetPoint("BOTTOMLEFT",4,#ids>PAGE and 28 or 4)
        showPage(math.ceil(index/PAGE))
    end
    return popup
end
