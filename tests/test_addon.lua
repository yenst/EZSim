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
for op in ("SetTexture SetTexCoord SetVertexColor SetFont SetFrameLevel SetToplevel EnableMouseWheel SetSize SetWidth SetHeight SetPoint ClearAllPoints SetAllPoints SetColorTexture SetFontObject SetJustifyH SetWordWrap SetTextColor SetFrameStrata SetMovable SetClampedToScreen EnableMouse RegisterForDrag SetTextInsets SetAutoFocus ClearFocus StartMoving StopMovingOrSizing RegisterEvent UnregisterEvent HookScript"):gmatch("%S+") do methods[op]=noop end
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
function methods:CreateTexture() return widget() end
function methods:CreateFontString() return widget() end
function CreateFrame(_,name)
    local f=widget(name)
    frames[#frames+1]=f
    return f
end
local function click(text)
    for _,w in ipairs(widgets) do
        if (w.tip==text or w.label and w.label.content==text or text=="–" and w.icon and w.icon.path=="Interface\\AddOns\\EZSim\\Media\\minus") and w.scripts.OnClick then w.scripts.OnClick(w) return end
    end
    error("No button "..text)
end
GameTooltip,UIParent,SlashCmdList,UISpecialFrames=widget(),widget(),{},{}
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
            Button=function() buttons=buttons+1 end,
            CloseButton=function() closes=closes+1 end,
        })
    end}
end
local ns={}
for path in io.lines("EZSim.toc") do
    if path:match("%.lua$") then assert(loadfile(path))("EZSim",ns) end
end
local events=frames[1]
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(#frames==1 and not events.scripts.OnUpdate)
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
SlashCmdList.EZSIM()
assert(EZSimWindow.height==112)
if skinTest then
    assert(shells==1 and closes==1 and buttons==11 and ns.Theme.font=="TestFont")
    local before=#widgets
    accent=.9
    refresh()
    assert(#widgets==before and ns.Theme.accent[1]==.9)
end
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
checkIcon("Consumables","flask")
checkIcon("Undead / Demon","skull")
checkIcon("Buff gains","buffs")
checkIcon("Consumable gains","potion")
click("Party")
assert(ns.db.preset=="party" and ns.Snapshot().consumables)
click("Consumables")
click("Raid")
assert(ns.Snapshot().consumables==false)
click("Consumables")
click("Consumable gains")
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
        assert(n<8000)
    end
end
drain()
assert(EZSimWindow.height==202+11*22)
click("Damage")
assert(not scheduler.scripts.OnUpdate)
click("Scan Bags")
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
click("Buff gains")
drain()
assert(EZSimWindow.height==202+13*22)
assert(ns.Cached("item:13098")==cached)
SlashCmdList.EZSIM("item:13098")
assert(not scheduler.scripts.OnUpdate)
events.scripts.OnEvent(events,"PLAYER_EQUIPMENT_CHANGED",16)
assert(not ns.Cached("item:13098"))
click("Self")
click("Buff gains")
assert(not scheduler.scripts.OnUpdate)
click("Consumables")
click("Consumable gains")
assert(not scheduler.scripts.OnUpdate)
click("Raid")
click("Buff gains")
tick()
click("Cancel")
assert(not scheduler.scripts.OnUpdate and EZSimWindow.height==112)
click("Consumables")
click("Sim Equipped")
tick()
click("Cancel")
assert(not scheduler.scripts.OnUpdate)
click("Sim Equipped")
drain()
assert(EZSimWindow.height>190)
local damageHeight=EZSimWindow.height
click("Buff gains")
tick()
click("Cancel")
assert(not scheduler.scripts.OnUpdate and EZSimWindow.height==damageHeight)
click("Buff gains")
click("–")
tick()
combat=true
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_DISABLED")
assert(not scheduler.scripts.OnUpdate)
combat=false
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_ENABLED")
drain()
SlashCmdList.EZSIM()
assert(EZSimWindow.height==202+13*22)
click("Consumable gains")
drain()
assert(EZSimWindow.height==202+11*22)
click("Buff gains")
assert(not scheduler.scripts.OnUpdate)
click("Damage")
assert(EZSimWindow.height==damageHeight)
local rows={}
for i=1,16 do rows[i]={link="item:13098",slot="Ring",delta=i,percent=i,ci=1} end
ns.Finish({mode="bags",dps=500,rows=rows})
assert(EZSimWindow.height==430)
for _,f in ipairs(frames) do
    if f.scripts.OnMouseWheel then f.scripts.OnMouseWheel(f,-1) end
end
ns.ResetView()
assert(EZSimWindow.height==112)
function GameTooltip:GetItem() return "Ring","item:13098" end
function GameTooltip:AddLine(line) self.line=line end
GameTooltip:Show()
EZSimQuick()
drain()
assert(GameTooltip.line and ns.Cached("item:13098").iterations==100)
click("Consumables")
assert(not ns.Cached("item:13098") and EZSimDB.consumables==false)
events.scripts.OnEvent(events,"ADDON_LOADED","EZSim")
assert(ns.Snapshot().consumables==false and not scheduler.scripts.OnUpdate)
click("Consumables")
print("Manifest, UI, minimized scans, combat, cache, cancellation and hover binding passed")
