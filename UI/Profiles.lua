local _,ns=...
local Theme=ns.Theme
local PAGE=6

-- Created on the first click. The picker shares the main window and replaces
-- its body temporarily, leaving the current simulation result intact.
function ns.CreateProfilePicker(frame,button,text,boxed,setFont,close)
    local panel=CreateFrame("Frame",nil,frame)
    panel:SetPoint("TOPLEFT",12,-40)
    panel:SetSize(448,164)
    panel:EnableMouseWheel(true)
    local names,rows,page={}, {},1
    local action,pending
    local heading=text(panel,11,Theme.muted)
    local function choose(name)
        if ns.SelectProfile(name) then close() end
    end
    local live=button(panel,"Live",66,22,function() choose(nil) end,nil,"Current gear and talents")
    live:SetPoint("TOPLEFT",0,0)
    heading:SetPoint("LEFT",live,"RIGHT",10,0)
    local prev,nextPage
    local function showPage(index)
        local pages=math.max(1,math.ceil(#names/PAGE))
        page=math.max(1,math.min(index,pages))
        heading:SetText(pages>1 and ("Profiles   "..page.." / "..pages) or "Profiles")
        prev:SetShown(pages>1)
        nextPage:SetShown(pages>1)
        prev:SetDisabled(page==1)
        nextPage:SetDisabled(page==pages)
        for i,row in ipairs(rows) do
            local name=names[(page-1)*PAGE+i]
            row.profile=name
            row:SetShown(name~=nil)
            if name then
                row.label:SetText(name)
                row.tip=name
                row:SetSelected(name==ns.db.activeProfile)
            end
        end
    end
    prev=button(panel,"<",26,20,function() showPage(page-1) end)
    nextPage=button(panel,">",26,20,function() showPage(page+1) end)
    prev:SetPoint("TOPLEFT",188,0)
    nextPage:SetPoint("TOPLEFT",217,0)
    panel:SetScript("OnMouseWheel",function(_,d) showPage(page-d) end)
    for i=1,PAGE do
        local row=button(panel,"Profile",221,24,function(self) choose(self.profile) end)
        row:SetPoint("TOPLEFT",((i-1)%2)*227,-29-math.floor((i-1)/2)*28)
        rows[i]=row
    end

    local prompt=text(panel,11,Theme.muted)
    prompt:SetPoint("BOTTOMLEFT",0,32)
    prompt:SetWidth(448)
    local border=boxed(panel,Theme.input,Theme.borderControl)
    border:SetPoint("BOTTOMLEFT",0,0)
    border:SetSize(299,26)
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
        action,pending=mode,nil
        local name=ns.db.activeProfile
        local deleting=mode=="delete"
        border:SetShown(not deleting)
        if deleting then
            box:ClearFocus()
            prompt:SetText("Delete "..name.."?")
            submit.label:SetText("Confirm")
        else
            box:SetText(mode=="rename" and name or "")
            prompt:SetText(mode=="rename" and "Rename profile" or "Save current gear and talents as")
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
    submit=button(panel,"Save",78,26,accept)
    submit:SetPoint("BOTTOMLEFT",305,0)
    local cancel=button(panel,"Close",59,26,close)
    cancel:SetPoint("BOTTOMRIGHT",0,0)
    local rename=button(panel,"Rename",72,20,function() edit("rename") end)
    local delete=button(panel,"Delete",64,20,function() edit("delete") end)
    rename:SetPoint("TOPRIGHT",-70,0)
    delete:SetPoint("TOPRIGHT")
    box:SetScript("OnEnterPressed",function() if not pending then accept() end end)
    box:SetScript("OnEscapePressed",close)
    panel:SetScript("OnHide",function() box:ClearFocus() end)
    function panel:Open(focus)
        names={}
        local active=ns.db.activeProfile
        for name in pairs(ns.db.profiles) do names[#names+1]=name end
        table.sort(names,function(a,b) return a:lower()<b:lower() end)
        local index=1
        for i,name in ipairs(names) do if name==active then index=i end end
        live:SetSelected(not active)
        rename:SetShown(active~=nil)
        delete:SetShown(active~=nil)
        self:SetHeight(80+28*math.ceil(math.min(#names,PAGE)/2))
        self:Show()
        showPage(math.ceil(index/PAGE))
        edit("save")
        if not focus and #names>0 then box:ClearFocus() end
    end
    return panel
end
