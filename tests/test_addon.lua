-- Load the real manifest and drive it with simulated frame events.
local frames,widgets={},{}
local methods={}
local noop=function() end
local function widget(name)
    local w=setmetatable({scripts={},shown=true},{__index=methods})
    widgets[#widgets+1]=w
    if name then _G[name]=w end
    return w
end
for op in ("SetTexture SetTexCoord SetVertexColor SetFont SetFrameLevel SetToplevel EnableMouseWheel SetSize SetWidth SetHeight SetPoint ClearAllPoints SetAllPoints SetColorTexture SetFontObject SetJustifyH SetWordWrap SetTextColor SetFrameStrata SetMovable SetClampedToScreen EnableMouse RegisterForDrag SetTextInsets SetAutoFocus SetFocus SetMaxLetters HighlightText ClearFocus StartMoving StopMovingOrSizing RegisterEvent UnregisterEvent HookScript"):gmatch("%S+") do methods[op]=noop end
function methods:IsMouseOver() return self.hovered end
function methods:SetTexture(path) self.path=path end
function methods:SetScript(key,fn) self.scripts[key]=fn end
function methods:SetText(t) self.content=t end
function methods:GetText() return self.content or "" end
function methods:SetWidth(w) self.width=w end
function methods:SetHeight(h) self.height=h end
function methods:SetSize(w,h) self.width,self.height=w,h end
function methods:GetWidth() return self.width or 0 end
function methods:GetHeight() return self.height or 0 end
function methods:GetFrameLevel() return 1 end
function methods:Show() self.shown=true if self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() self.shown=false if self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetShown(v) self.shown=v end
function methods:IsShown() return self.shown end
function methods:HasScript() return true end
function methods:CreateTexture()
    local tex=widget()
    tex.alpha=1
    self.textures=self.textures or {}
    self.textures[#self.textures+1]=tex
    return tex
end
function methods:CreateFontString() return widget() end
function CreateFrame(_,name,parent)
    local f=widget(name)
    f.parent=parent
    frames[#frames+1]=f
    return f
end
local function visible(w)
    return not w or w.shown and visible(w.parent)
end
local function click(text)
    for _,w in ipairs(widgets) do
        if (w.tip==text or w.label and w.label.content==text or text=="–" and w.icon and w.icon.path=="Interface\\AddOns\\EZSim\\Media\\minus") and w.scripts.OnClick and visible(w) then w.scripts.OnClick(w) return end
    end
    error("No button "..text)
end
GameTooltip,UIParent,SlashCmdList,UISpecialFrames=widget(),widget(),{},{}
function UnitGUID() return "player-1" end
function UnitName() return "Tester","Realm" end
function UnitClass() return "Paladin","PALADIN" end
function UnitLevel() return 60 end
function UnitRace() return "Human","Human" end
-- Forever has no legacy GetNumTalentTabs / GetTalentInfo globals.
C_ClassTalents={GetActiveConfigID=function() return 7 end}
C_Traits={
    GetConfigInfo=function(id) assert(id==7) return {treeIDs={10,20}} end,
    GetTreeNodes=function(tree) return tree==10 and {1,2} or {3,4} end,
    GetNodeInfo=function(id,node)
        assert(id==7)
        if node==1 then return {currentRank=0} end
        if node==2 then return {currentRank=5,ranksPurchased=4,activeEntry={entryID=12}} end
        return {ranksPurchased=1,activeEntry={entryID=node+10}}
    end,
    GetEntryInfo=function(id,entry)
        assert(id==7)
        return {definitionID=({[12]=145961,[13]=135226,[14]=135222})[entry]}
    end,
}
local equipped={[16]="item:647:1900",[14]="item:12846:0"}
function GetInventoryItemLink(_,i) return equipped[i] end
C_Container={GetContainerNumSlots=function() return 2 end,
    GetContainerItemLink=function(_,i) return i==1 and "item:13098" or "item:11815" end}
local time,combat=0,false
function GetTime() return time/1000 end
function InCombatLockdown() return combat end
function debugprofilestop() time=time+.4 return time end
local skinTest=...
local buttons,shells,closes,refresh=0,0,0
local accent=.05
if skinTest then
    EllesmereUI={RegisterSkin=function(name,ready)
        assert(name=="EZSim")
        ready({
            GetAccentColor=function() return accent,.82,.62 end,
            GetFont=function() return "TestFont","" end,
            OnLooksChanged=function(fn) refresh=fn end,
            Shell=function() shells=shells+1 end,
            Button=function(btn,keys)
                buttons=buttons+1
                -- EllesmereUI saves texture objects when it skins the button.
                -- Opening loot later fades any art outside that set.
                local keep={}
                for _,key in ipairs(keys or {}) do
                    if btn[key] then keep[btn[key]]=true end
                end
                function btn:Restrip()
                    for _,tex in ipairs(self.textures or {}) do
                        if not keep[tex] then tex.alpha=0 end
                    end
                end
            end,
            CloseButton=function() closes=closes+1 end,
        })
    end}
end
ItemRefTooltip=widget()
function ItemRefTooltip:HookScript(key,fn) self.scripts[key]=fn end
function ItemRefTooltip:GetItem() return "Drop",self.link end
EZSimAccount=nil
EZSimDB={undead=true,useSaved=true,savedRet={links={[16]="item:647:1900"},talents={Precision=2}}}
local ns={}
for path in io.lines("EZSim.toc") do
    if path:match("%.lua$") then assert(loadfile(path))("EZSim",ns) end
end
assert(SLASH_EZSIM1=="/ezsim" and SLASH_EZSIM2=="/ezs")
local launcher
local libs={
    ["LibDataBroker-1.1"]={NewDataObject=function(_,name,obj)
        assert(name=="EZSim" and obj.type=="launcher" and obj.icon:match("Media.+mark$"))
        return obj
    end},
    ["LibDBIcon-1.0"]={Register=function(_,name,obj,db)
        assert(name=="EZSim" and db==EZSimDB.minimap and not db.hide)
        launcher=obj
    end},
}
LibStub=function(id) return libs[id] end
local events=frames[1]
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
LibStub=nil
assert(launcher and launcher.OnClick==EZSimToggle)
assert(#frames==1 and not events.scripts.OnUpdate)
local function selected() return ns.profiles[ns.db.activeProfile] end
local function named(name)
    for _,p in pairs(ns.profiles) do if p.name==name then return p end end
end
assert(selected().name=="Profile 1" and ns.Snapshot().talents.Precision==2)
assert(not ns.db.savedRet and not ns.db.useSaved)
assert(ns.ProfileSpec(selected())=="Protection")
assert(ns.ProfileSpec({talents={["Holy Shock"]=1}})=="Holy")
assert(ns.ProfileSpec({talents={Conviction=5,Precision=3}})=="Retribution")
assert(not ns.ProfileSpec({talents={Conviction=3,Precision=3}}))
assert(ns.SpecIcon("Retribution"):find("Spell_Holy_AuraOfLight"))
assert(ns.SpecIcon(nil)=="")
ns.SelectProfile(nil)
GetProfessions=function() return 1,2 end
GetProfessionInfo=function(i) return "localized",0,300,300,0,0,i==1 and 197 or 165 end
local jobs=ns.Snapshot().professions
assert(jobs.Tailoring and jobs.Leatherworking and not jobs.Blacksmithing)
GetProfessions,GetProfessionInfo=nil,nil
local commission=ns.Snapshot()
assert(commission.gear[14].id==12846 and not commission.omitted)
assert(#ns.Candidates(commission,"item:11815")==2)
local unique=ns.Candidates(commission,"item:12846")
assert(#unique==1 and unique[1].index==14)
equipped[14]=nil
local empty=ns.Build(ns.Snapshot())
assert(ns.Fight(empty,42)==ns.Fight(ns.Build(commission),42))
equipped[14]="item:99999999"
local partial=ns.Snapshot()
assert(partial.omitted and partial.omitted[14])
local swaps=ns.Candidates(partial,"item:11815")
assert(#swaps==1 and swaps[1].index==13)
assert(ns.Run(partial,"equipped",{},100,noop).dps>0)
equipped[16]="item:99999999"
assert(not pcall(ns.Snapshot))
equipped[16],equipped[14]="item:647:1900","item:12846:0"
local ranks=ns.Snapshot().talents
assert(ranks["Divine Strength"]==5 and ranks["Seal of Command"]==1 and ranks["Unsealed Wrath"]==1)
C_ClassTalents.GetActiveConfigID=function() return nil end
C_SpecializationInfo={GetCombatConfigIDForSpecGroup=function(group) assert(group==1) return 7 end}
assert(ns.Snapshot().talents["Unsealed Wrath"]==1)
C_SpecializationInfo=nil
local ok,msg=pcall(ns.Snapshot)
assert(not ok and msg:find("talents"),"missing config must explain why the sim stopped")
C_ClassTalents.GetActiveConfigID=function() return 7 end
launcher.OnClick(nil,"LeftButton")
assert(EZSimWindow.height==272)
if skinTest then
    assert(shells==1 and closes==1 and buttons==33 and ns.Theme.font=="TestFont")
    local before=#widgets
    accent=.9
    refresh()
    assert(#widgets==before and ns.Theme.accent[1]==.9)
end
function GameTooltip:AddLine(line) self.line=line end
function GameTooltip:SetOwner(owner) self.owner=owner end
function GameTooltip:IsOwned(owner) return self.owner==owner end
local function checkIcon(tip,icon)
    for _,btn in ipairs(widgets) do
        if btn.tip==tip then
            assert(btn.icon.path:match("Media.*"..icon.."$"))
            btn.scripts.OnEnter(btn)
            assert(GameTooltip:GetText():find(tip,1,true))
            if btn.toggle then
                click(tip)
                assert(btn.selected==(GameTooltip:GetText():find("On")~=nil))
                click(tip)
            end
            btn.scripts.OnLeave(btn)
            assert(not GameTooltip:IsShown())
            return
        end
    end
    error(tip)
end
assert(ns.db.speed=="balanced" and not ns.db.monitor)
for _,key in ipairs({"Eco","Fast","Balanced"}) do
    checkIcon(key,key:lower())
    click(key)
    assert(ns.db.speed==key:lower())
end
checkIcon("Performance monitor","monitor")
click("Performance monitor")
assert(ns.db.monitor)
for label,detail in pairs({Raid="reduced armor",Party="185 attack power",Self="without group buffs"}) do
    local found=false
    for _,btn in ipairs(widgets) do
        if btn.tip==label then
            btn.scripts.OnEnter(btn)
            assert(GameTooltip:IsShown() and GameTooltip:GetText()==label)
            assert(GameTooltip.line:find(detail,1,true) and GameTooltip.line:find("Consumables"))
            btn.scripts.OnLeave(btn)
            assert(not GameTooltip:IsShown())
            found=true
        end
    end
    assert(found and ns.db.preset=="raid" and ns.db.consumables)
end
click("Damage model")
assert(ns.Snapshot().model=="Protection" and ns.db.liveModel=="Protection")
click("Damage model")
assert(ns.Snapshot().model=="Retribution")
checkIcon("Consumables","flask")
checkIcon("Encounter","skull")
assert(ns.Snapshot().mob==8 and EZSimDB.undead==nil)
click("Encounter")
assert(EZSimWindow.height>300)
local created=#widgets
click("Demon")
click("Orc")
click("Mounted")
click("Snow")
click("Mountain")
click("Day")
local snapshot=ns.Snapshot()
assert(snapshot.mob==2 and snapshot.family==10 and snapshot.mounted==1 and snapshot.areas[2] and snapshot.areas[3])
click("Night")
click("Ogre")
assert(ns.db.family==11 and ns.db.areas[12] and not ns.db.areas[11] and snapshot.areas[11])
click("Done")
assert(EZSimWindow.height==272)
click("Encounter")
assert(#widgets==created)
click("Demon")
assert(ns.db.mob==0)
click("Reset")
click("Encounter")
assert(not next(ns.db.areas) and ns.db.family==0 and ns.db.mounted==0)

click("Party")
assert(ns.db.preset=="party" and ns.Snapshot().consumables)
click("Consumables")
click("Raid")
assert(ns.Snapshot().consumables==false)
click("Consumables")
click("Damage")
click("Run sim")
assert(EZSimWindow.height==272 and not ns.db.reports.damage)
click("Consumable gains")
click("Run sim")
assert(EZSimWindow.height==152)
local scheduler=frames[#frames]
local function tick()
    local before=time
    scheduler.scripts.OnUpdate()
    assert(time-before<3.4)
end
local function drain()
    local n=0
    while scheduler.scripts.OnUpdate do
        tick()
        n=n+1
        assert(n<20000)
    end
end
drain()
assert(ns.lastPerformance and ns.lastPerformance.total>0 and ns.lastPerformance.frames>0)
assert(not ns.livePerformance)
local reads=0
function GetAddOnMemoryUsage(name)
    assert(name=="EZSim")
    reads=reads+1
    return 2048
end
click("General")
for _,btn in ipairs(widgets) do
    if btn.tip=="Performance monitor" then
        btn.scripts.OnEnter(btn)
        assert(GameTooltip.line:find("2.00 MiB",1,true))
        btn.scripts.OnLeave(btn)
    end
end
assert(reads==1)
click("Performance monitor")
click("Results")
assert(not ns.db.monitor)
assert(EZSimWindow.height==202+#ns.Consumes*22)
click("General")
click("Damage")
click("Buff gains")
click("Bag upgrades")
assert(not scheduler.scripts.OnUpdate)
click("Run sim")
tick()
click("–")
assert(EZSimWindow:IsShown() and EZSimWindow.height==30)
combat=true
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_DISABLED")
assert(not scheduler.scripts.OnUpdate)
combat=false
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_ENABLED")
drain()
local cached=assert(ns.Cached("item:13098"))
assert(cached.delta>0)
SlashCmdList.EZSIM()
assert(EZSimWindow:IsShown() and EZSimWindow.height>190)
click("Bag upgrades")
assert(not scheduler.scripts.OnUpdate)
click("Buff gains")
assert(not scheduler.scripts.OnUpdate)
assert(EZSimWindow.height==202+#ns.BuffsFor(ns.Snapshot())*22)
assert(ns.Cached("item:13098")==cached)
SlashCmdList.EZSIM("item:13098")
assert(not scheduler.scripts.OnUpdate)
events.scripts.OnEvent(events,"PLAYER_EQUIPMENT_CHANGED",16)
assert(not ns.Cached("item:13098"))
click("General")
click("Self")
click("Buff gains")
assert(ns.db.reports.buffs and not scheduler.scripts.OnUpdate)
click("Consumables")
click("Consumable gains")
assert(ns.db.reports.consumes and not scheduler.scripts.OnUpdate)
click("Bag upgrades")
click("Run sim")
tick()
click("Cancel")
assert(not scheduler.scripts.OnUpdate and EZSimWindow.height>190)
click("General")
click("Run sim")
drain()
assert(EZSimWindow.height>190)
local damageHeight=EZSimWindow.height
click("Resim")
assert(scheduler.scripts.OnUpdate)
drain()
assert(EZSimWindow.height==damageHeight)
click("General")
assert(EZSimWindow.height==272)
click("Profiles")
assert(EZSimWindow.height==272)
local menu
for _,w in ipairs(frames) do
    if w.parent and w.parent.tip=="Profiles" and w.scripts.OnEvent then menu=w end
end
assert(menu and visible(menu) and menu.width==menu.parent.width)
menu.hovered=true
menu.scripts.OnEvent(menu,"GLOBAL_MOUSE_DOWN")
assert(visible(menu))
menu.hovered=false
menu.scripts.OnEvent(menu,"GLOBAL_MOUSE_DOWN")
assert(not visible(menu) and EZSimWindow.height==272)
click("Profiles")
click("Profiles")
click("Results")
assert(EZSimWindow.height==damageHeight and not scheduler.scripts.OnUpdate)
click("General")
click("Raid")
click("Consumables")
click("Run sim")
tick()
click("Cancel")
assert(not scheduler.scripts.OnUpdate and EZSimWindow.height==damageHeight)
click("General")
click("Run sim")
click("–")
tick()
combat=true
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_DISABLED")
assert(not scheduler.scripts.OnUpdate)
combat=false
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_ENABLED")
drain()
SlashCmdList.EZSIM()
click("Buff gains")
local raidBuffHeight=202+#ns.BuffsFor(ns.Snapshot())*22
assert(EZSimWindow.height==raidBuffHeight)
click("Consumable gains")
assert(not scheduler.scripts.OnUpdate)
assert(EZSimWindow.height==202+#ns.Consumes*22)
click("Buff gains")
assert(not scheduler.scripts.OnUpdate)
click("Damage")
local function visibleText(value)
    for _,w in ipairs(widgets) do
        if w.content==value and w:IsShown() then return true end
    end
end
assert(visibleText("Command + Righteousness"))
assert(EZSimWindow.height>damageHeight) -- Raid has more damage sources than Self
damageHeight=EZSimWindow.height
click("General")
click("Profiles")
click("Profile 1")
click("Party")
click("Results")
assert(EZSimWindow.height==damageHeight and not scheduler.scripts.OnUpdate)
assert(visibleText("Previous  ·  Live  ·  Raid"))
click("Buff gains")
click("Resim")
drain()
assert(visibleText("Previous  ·  Live  ·  Raid") and EZSimWindow.height==raidBuffHeight)
assert(ns.db.preset=="party" and not ns.Cached("item:13098"))
assert(not scheduler.scripts.OnUpdate)
click("General")
click("Damage")
click("Run sim")
assert(scheduler.scripts.OnUpdate,"previous baseline must not be reused")
drain()
assert(EZSimWindow.height==202+3*22 and visibleText("Buff gains"))
click("General")
click("Profiles")
click("Live")
click("Raid")
-- A chat drop is neither equipped nor in the two mocked bag slots.
ItemRefTooltip.link="item:278960"
ItemRefTooltip.scripts.OnTooltipSetItem(ItemRefTooltip)
assert(not scheduler.scripts.OnUpdate)
SlashCmdList.EZSIM()
assert(not EZSimWindow:IsShown())
click("Sim drop")
assert(EZSimWindow:IsShown())
drain()
assert(ns.Cached("item:278960").slot=="Head")
local original=ns.Cached("item:278960")
click("Resim")
assert(scheduler.scripts.OnUpdate)
drain()
assert(ns.Cached("item:278960")~=original)
click("General")
click("Encounter")
click("Done")
assert(ns.Cached("item:278960"))
click("Encounter")
click("Beast")
assert(not ns.Cached("item:278960"))
click("Reset")
click("Done")
function GameTooltip:GetItem() return "Weapon","item:280206" end
GameTooltip:Show()
EZSimDrop()
drain()
assert(ns.Cached("item:280206").index==16)
-- Simultaneous rolls reuse their frames and can expire before a click.
do
    local links={[21]="item:13098",[22]="item:11815",[23]="item:99999999"}
    local deferred,retries=nil,{}
    C_Timer={After=function(delay,fn)
        if delay==0 then
            assert(not deferred,"roll updates should coalesce")
            deferred=fn
        else
            retries[#retries+1]=fn
        end
    end}
    function GetLootRollItemLink(id) return links[id] end
    function RollOnLoot() error("Comparing must never roll") end
    local function refresh()
        events.scripts.OnEvent(events,"START_LOOT_ROLL",21)
        ns.RefreshLootRolls()
        local nextFrame=deferred
        deferred=nil
        nextFrame()
    end
    SlashCmdList.EZSIM()
    assert(not EZSimWindow:IsShown())
    GroupLootFrame1=widget()
    GroupLootFrame1.rollID=21
    local second=widget()
    second.rollID=22
    GroupLootContainer={rollFrames={second}}
    local before=#frames
    refresh()
    refresh()
    assert(#frames==before+2 and not scheduler.scripts.OnUpdate)
    local owl=frames[before+1]
    assert(owl.parent==second and owl.icon.path:match("Media.+mark$"))
    if skinTest then owl:Restrip() end
    assert(visible(owl) and owl.icon.alpha==1,"loot refresh erased the owl before hover")
    owl.scripts.OnEnter(owl)
    assert(owl.icon.alpha==1 and GameTooltip:GetText()=="EZSim – Sim drop")
    owl.scripts.OnLeave(owl)
    if skinTest then owl:Restrip() end
    assert(visible(owl) and owl.icon.alpha==1,"owl disappeared after hover")
    second.rollID=23
    refresh()
    assert(not owl:IsShown() and #retries==0)
    -- A reused frame can be shown before its new item link is available.
    second.rollID=25
    refresh()
    refresh()
    assert(not owl:IsShown() and #retries==1,"missing roll link needs one pending retry")
    links[25]="item:11815"
    table.remove(retries,1)()
    assert(visible(owl) and #retries==0 and not scheduler.scripts.OnUpdate)
    second.rollID=26
    refresh()
    second.rollID=23
    links[26]="item:13098"
    table.remove(retries,1)()
    assert(not owl:IsShown() and #retries==0,"a stale retry showed the previous roll")
    second.rollID=27
    refresh()
    for i=1,5 do
        if #retries==0 then break end
        table.remove(retries,1)()
    end
    assert(not owl:IsShown() and #retries==0,"missing links must stop retrying")
    second.rollID=22
    refresh()
    assert(owl:IsShown() and #frames==before+2)
    second.rollID=23
    owl.scripts.OnClick(owl)
    assert(not EZSimWindow:IsShown(),"frame switched to unsupported loot before click")
    second.rollID=nil
    owl.scripts.OnClick(owl)
    assert(not EZSimWindow:IsShown())
    second.rollID=24
    links[24]="item:13098:1900"
    owl.scripts.OnClick(owl)
    assert(EZSimWindow:IsShown() and scheduler.scripts.OnUpdate)
    second:Hide()
    assert(not visible(owl))
    drain()
    assert(ns.Cached(links[24]).link==links[24])
    GroupLootContainer,GroupLootFrame1,GetLootRollItemLink,RollOnLoot,C_Timer=nil,nil,nil,nil,nil
end
click("General")
click("Rotation")
assert(visibleText("Default  ·  Command + Righteousness"))
click("Unsealed Wrath SoR/SoF")
assert(visibleText("Unsealed Wrath  ·  Righteousness + Fury"))
assert(not ns.Cached("item:280206") and ns.Snapshot().rotation=="sorSof")
click("Rotation")
click("Auto")
-- Saving freezes the baseline while the player switches to a different spec.
local live=ns.Build(ns.Snapshot())
click("General")
click("Save profile")
local editor
for _,w in ipairs(widgets) do
    if w.scripts.OnEnterPressed then editor=w end
end
editor:SetText("  Raid Ret  ")
editor.scripts.OnEnterPressed(editor)
assert(selected().name=="Raid Ret" and named("Raid Ret").links[16]=="item:647:1900")
equipped[16],equipped[17]="item:11684","item:99999999"
C_ClassTalents.GetActiveConfigID=function() return nil end
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
local saved=ns.Snapshot()
assert(saved.gear[16].enchant==1900 and not saved.gear[17] and not saved.omitted)
assert(saved.talents["Unsealed Wrath"]==1 and ns.Fight(live,57)==ns.Fight(ns.Build(saved),57))
GameTooltip:Show()
EZSimDrop()
tick()
events.scripts.OnEvent(events,"PLAYER_TALENT_UPDATE")
events.scripts.OnEvent(events,"PLAYER_EQUIPMENT_CHANGED",16)
drain()
assert(ns.Cached("item:280206"))
click("General")
click("Profiles")
click("Live")
assert(not ns.Cached("item:280206") and not pcall(ns.Snapshot))
local previous=named("Raid Ret")
click("Save profile")
editor:SetText("raid ret")
click("Save")
assert(named("Raid Ret")==previous and not ns.db.activeProfile)
click("Replace")
assert(named("Raid Ret")==previous)
click("Close")
click("Profiles")
click("Raid Ret")
assert(ns.Snapshot().gear[16].id==647)
equipped[17]=nil
C_ClassTalents.GetActiveConfigID=function() return 7 end
click("Save profile")
editor:SetText("Tank")
click("Save")
assert(selected().name=="Tank" and ns.Snapshot().gear[16].id==11684)
click("Profiles")
click("Rename")
editor:SetText("Raid Ret")
click("Apply")
assert(selected().name=="Tank")
editor:SetText("Dungeon")
click("Apply")
assert(selected().name=="Dungeon" and not named("Tank"))
click("Profiles")
click("Delete")
click("Confirm")
assert(not named("Dungeon") and not ns.db.activeProfile)
assert(not ns.EditProfile("save","Live") and not ns.EditProfile("save","|cffffffff"))
click("Save profile")
editor:SetText("Raid Ret")
click("Save")
click("Replace")
assert(ns.Snapshot().gear[16].id==11684 and previous~=named("Raid Ret"))
for i=1,7 do assert(ns.EditProfile("save","Build "..i)) end
click("Profiles")
click("<")
click("Build 1")
assert(selected().name=="Build 1")
click("Profiles")
click("Live")
equipped[16]="item:647:1900"
local rows={}
for i=1,16 do rows[i]={link="item:13098",slot="Ring",delta=i,percent=i,ci=1} end
ns.Finish({mode="bags",dps=500,rows=rows})
assert(EZSimWindow.height==430)
for _,f in ipairs(frames) do
    if f.scripts.OnMouseWheel then f.scripts.OnMouseWheel(f,-1) end
end
ns.ResetView()
assert(EZSimWindow.height==272)
function GameTooltip:GetItem() return "Ring","item:13098" end
GameTooltip.line=nil
GameTooltip:Show()
EZSimQuick()
drain()
assert(GameTooltip.line and ns.Cached("item:13098").iterations==100)
click("Consumables")
assert(not ns.Cached("item:13098") and EZSimDB.consumables==false)
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(ns.Snapshot().consumables==false and not scheduler.scripts.OnUpdate)
click("Consumables")
-- Each login loads its own settings alongside the same account archive.
local mainDB=EZSimDB
local mainGUID,mainName,mainRace=UnitGUID,UnitName,UnitRace
local mainID=mainDB.activeProfile
assert(not mainID and mainDB.profiles==nil)
local altDB={preset="self",activeProfile="Raid Ret",profiles={
    ["Raid Ret"]={links={[16]="item:647:1900"},talents={Precision=3}},
}}
EZSimDB=altDB
function UnitGUID() return nil end
function UnitName() return "Alt","Second Realm" end
function UnitRace() return "Undead","Scourge" end
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(altDB.profiles)
function UnitGUID() return "player-2" end
events.scripts.OnEvent(events,"PLAYER_LOGIN")
local altID=altDB.activeProfile
assert(altID and not altDB.profiles and selected().owner=="player-2")
assert(selected().character=="Alt-Second Realm" and ns.Build(ns.Snapshot()).touch)
local serial=EZSimAccount.serial
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(EZSimAccount.serial==serial and altDB.activeProfile==altID)
EZSimDB=mainDB
UnitGUID,UnitName,UnitRace=mainGUID,mainName,mainRace
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(mainDB.preset=="raid" and not mainDB.activeProfile)
assert(ns.SelectProfile(altID) and ns.ProfileLabel(altID)=="Alt · Raid Ret")
local alt=ns.Snapshot()
assert(alt.race=="Scourge" and alt.gear[16].enchant==1900 and alt.talents.Precision==3)
assert(ns.Build(alt).touch and alt.preset=="raid" and not ns.Build(ns.Snapshot(true)).touch)
local class,level=UnitClass,UnitLevel
function UnitClass() return "Mage","MAGE" end
function UnitLevel() return 20 end
assert(ns.Snapshot().race=="Scourge" and not pcall(ns.Snapshot,true))
UnitClass,UnitLevel=class,level
assert(ns.EditProfile("rename","Alt raid"))
assert(ns.EditProfile("save","Alt raid"))
assert(selected().owner=="player-1" and ns.profiles[altID].owner=="player-2")
assert(ns.SelectProfile(altID))
assert(ns.EditProfile("delete"))
assert(not ns.profiles[altID] and named("Alt raid").owner=="player-1")
EZSimDB=altDB
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(not altDB.activeProfile and altDB.preset=="self")
do
    function UnitClass() return "Rogue","ROGUE" end
    local oldEntry=C_Traits.GetEntryInfo
    local id=next(ns.Classes.ROGUE.names)
    C_Traits.GetEntryInfo=function() return {definitionID=id} end
    equipped[16]="item:12590"
    assert(ns.Snapshot().rotation=="auto")
    ns.ResetView()
    click("Rotation")
    click("Combat Backstab")
    assert(ns.Snapshot().rotation=="backstab")
    assert(ns.EditProfile("save","Dagger"))
    assert(ns.Snapshot().rotation=="backstab")
    click("Rotation")
    click("Direct APL")
    assert(ns.Snapshot().rotation=="direct" and ns.Snapshot(true).rotation=="backstab")
    assert(not ns.SelectRotation("turret"))
    click("Rotation")
    click("Auto")
    assert(ns.Snapshot().rotation=="auto")
    assert(ns.SelectProfile(nil))
    assert(ns.Snapshot().rotation=="backstab")
    for _,case in ipairs({
        {"HUNTER","Turret (Multi-Shot)","multi"},{"MAGE","Arcane Fire","arcaneFire"},
        {"WARLOCK","SM/Ruin","smRuin"},{"PALADIN","Default","default"},{"WARRIOR","Fury 2H","fury2h"},
    }) do
        function UnitClass() return case[1],case[1] end
        if case[1]=="WARLOCK" then
            for definition,name in pairs(ns.Classes.WARLOCK.names) do
                if name=="Demonic Sacrifice" then id=definition break end
            end
        end
        ns.ResetView()
        click("Rotation")
        if case[1]=="WARLOCK" then
            click("Demon · Auto")
            assert(ns.Snapshot().demon=="Imp" and ns.Snapshot().sacrifice=="None")
            click("Sacrifice · None")
            click("Sacrifice · Auto")
            assert(ns.Snapshot().demon=="None" and ns.Snapshot().sacrifice=="Imp")
            ns.ChangeWarlockOption("soulShards",-1)
            assert(ns.Snapshot().soulShards==31 and visibleText("Soul Shards · 31"))
            click("+")
            assert(ns.Snapshot().soulShards==32)
        end
        click(case[2])
        assert(ns.Snapshot().rotation==case[3])
        if case[1]=="WARLOCK" then
            assert(ns.EditProfile("save","Warlock options"))
            ns.ChangeWarlockOption("soulShards",-7)
            assert(ns.Snapshot().soulShards==25 and ns.Snapshot(true).soulShards==32)
            assert(ns.Snapshot().sacrifice=="Imp")
            assert(ns.EditProfile("delete"))
        end
        if case[1]=="WARRIOR" then
            click("Damage model")
            assert(ns.Snapshot().rotation=="auto" and visibleText("Generic"))
            click("Damage model")
            assert(ns.Snapshot().rotation==case[3])
        end
    end
    C_Traits.GetEntryInfo=oldEntry
end
-- A different class saves its live build and the Paladin reopens it.
function UnitClass() return "Druid","DRUID" end
local entryID
for id,name in pairs(ns.Classes.DRUID.names) do
    if name=="Shifting Power" then entryID=id end
end
C_Traits.GetEntryInfo=function() return {definitionID=entryID} end
equipped[16]="item:19323"
assert(ns.Snapshot().model=="Balance")
ns.NextModel()
assert(ns.Snapshot().model=="Feral Cat")
local oldKnown=IsSpellKnown
IsSpellKnown=function(id) return id==31018 end
assert(ns.EditProfile("save","Cat"))
IsSpellKnown=oldKnown
local catID=ns.db.activeProfile
assert(selected().class=="DRUID" and selected().model=="Feral Cat")
UnitClass,UnitGUID,UnitName,UnitRace=class,mainGUID,mainName,mainRace
EZSimDB=mainDB
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(ns.SelectProfile(catID))
local cat=ns.Snapshot()
assert(cat.bookBite and cat.class=="DRUID" and cat.model=="Feral Cat" and cat.talents["Shifting Power"]==1)
assert(ns.Build(cat).sources[1]=="White")
SlashCmdList.EZSIM("item:13098")
drain()
assert(ns.Cached("item:13098"))
click("General")
click("Damage model")
assert(not ns.Cached("item:13098") and ns.Snapshot().model=="Feral Bear")
assert(selected().model=="Feral Cat")
assert(ns.SelectProfile(nil) and ns.Snapshot().model=="Retribution")
print("Manifest, UI, cross-class profiles, combat, cache and hover binding passed")

-- Under 60 only a saved endgame character may be simulated.
local originalLevel=UnitLevel
function UnitLevel() return 21 end
local legacyID=EZSimAccount.serial+1
EZSimAccount.profiles[legacyID]={live={level=21},owner=ns.owner,name="Old Rogue"}
ns.db.activeProfile=legacyID
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
ns.ResetView()
assert(not ns.HasLoadout() and EZSimWindow.height==78)
assert(not ns.SelectProfile(legacyID) and EZSimAccount.profiles[legacyID])
assert(not pcall(ns.Snapshot) and not ns.EditProfile("save","Too early"))
assert(not ns.Start("quick","item:13098") and not scheduler.scripts.OnUpdate)
assert(ns.SelectProfile(catID) and ns.HasLoadout() and ns.Snapshot().class=="DRUID")
assert(EZSimWindow.height==272)
assert(ns.SelectProfile(nil))
UnitLevel=originalLevel
events.scripts.OnEvent(events,"PLAYER_LEVEL_UP",60)
assert(ns.HasLoadout() and EZSimWindow.height==272)
