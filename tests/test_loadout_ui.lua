-- Driven by test_addon.lua with and without the EllesmereUI skin.
local ns,events,scheduler,frames,widgets,visible,click,drain,shift=...
local function find(predicate)
    for _,w in ipairs(frames) do
        if visible(w) and predicate(w) then return w end
    end
    error("Expected a visible control.",2)
end
local function slot(id)
    return find(function(w) return w.pic and w.slot==id end)
end
local function talent(name)
    return find(function(w) return w.node and w.name==name end)
end
local function press(w,mouse)
    assert(visible(w))
    w.scripts.OnClick(w,mouse or "LeftButton")
end
local function idle()
    assert(not scheduler.scripts.OnUpdate,"Editing must not schedule simulations")
end
local function event(key,id)
    events.scripts.OnEvent(events,key,id)
end

local inventory={[1]="item:278960",[11]="item:13098",[16]="item:11684:1900",[17]="item:7726"}
function GetInventoryItemLink(_,i) return inventory[i] end
local bag={"item:19384","item:18879","item:18821","item:19325","item:21563","item:11815"}
C_Container.GetContainerNumSlots=function(i) return i==0 and #bag or 0 end
C_Container.GetContainerItemLink=function(_,i) return bag[i] end
local points=5
C_Traits.GetConfigInfo=function() return {treeIDs={10}} end
C_Traits.GetTreeNodes=function() return {2} end
C_Traits.GetNodeInfo=function() return {currentRank=points,entryIDs={12}} end
C_Traits.GetEntryInfo=function() return {definitionID=145961} end
C_Traits.GetDefinitionInfo=function() return {overrideIcon=0} end
local function forbid() error("Simulation attempted a character change") end
C_Traits.PurchaseRank,C_Traits.RefundRank,C_Traits.CommitConfig=forbid,forbid,forbid
EquipItemByName,PickupInventoryItem,EquipCursorItem,LearnTalent=forbid,forbid,forbid,forbid
local cursor
function GetCursorInfo() if cursor then return "item",13409,cursor end end
function ClearCursor() cursor=nil end
C_Spell={GetSpellTexture=function(id) return "spell"..id end}
C_Item={
    GetItemIconByID=function(id) return "icon"..id end,
    GetItemInfo=function(link) return link,nil,3,60 end,
    GetItemQualityColor=function() return .1,.1,.9,"ff0000" end,
    GetDetailedItemLevelInfo=function() return 65 end,
}
C_PaperDollInfo={GetInventorySlotInfo=function(name) return nil,"empty"..name end}
UIParent:SetSize(800,600)
EZSimWindow:SetScale(.95)
ns.db.reports={damage=true}
ns.db.cap=100
ns.ResetView()
local finish,last=ns.Finish
ns.Finish=function(result,err)
    last=result
    return finish(result,err)
end
local fit=EZSimWindow:GetScale()
local function fixed()
    assert(EZSimWindow.width==936 and EZSimWindow.height==514 and EZSimWindow:GetScale()==fit)
    return true
end
assert(fit==780/936 and fixed())
click("Gear & talents")
idle()
assert(ns.EditingLoadout() and fixed())
for id=1,19 do assert(slot(id).clicks[2]=="RightButtonUp") end
assert(slot(1).pic.path=="icon278960" and slot(1).number:GetText()==65)
assert(slot(12).pic.path=="emptyFinger1Slot" and slot(4).blocked and slot(19).blocked)
assert(talent("Divine Strength").number:GetText()==5 and talent("Spiritual Focus").pic.gray)
assert(talent("Divine Strength").pic.path=="spell20262")
local count=#widgets
press(talent("Divine Strength"),"RightButton")
press(talent("Spiritual Focus"))
assert(ns.Snapshot().talents["Spiritual Focus"]==1 and ns.Snapshot().talents["Divine Strength"]==4)
assert(ns.Snapshot(true).talents["Divine Strength"]==5 and not ns.Snapshot(true).talents["Spiritual Focus"])
assert(talent("Divine Strength").changed:IsShown() and not talent("Spiritual Focus").pic.gray)
press(talent("Holy Shock"))
assert(not ns.Snapshot().talents["Holy Shock"])
click("Clear points")
assert(not next(ns.Snapshot().talents))
click("Reset talents")
assert(not ns.draft and #widgets==count)
-- Live, pasted and saved links may arrive before the item is cached.
local editor=find(function(w) return w.ClosePicker end)
local info,level=C_Item.GetItemInfo,C_Item.GetDetailedItemLevelInfo
C_Item.GetItemInfo=function(link) if link~="item:10504" then return info(link) end end
C_Item.GetDetailedItemLevelInfo=function(link) if link~="item:10504" then return level(link) end end
local alpha=ns.Theme.muted[4]
inventory[1]="item:10504"
event("PLAYER_EQUIPMENT_CHANGED",1)
assert(slot(1).item.id==10504 and slot(1).pending and slot(1).badge:IsShown())
assert(slot(1).number:GetText()==49,"the catalog should supply the level while the client loads")
C_Item.GetItemInfo,C_Item.GetDetailedItemLevelInfo=info,level
editor.scripts.OnEvent(editor,"GET_ITEM_INFO_RECEIVED",10504,true)
assert(not slot(1).pending and slot(1).number:GetText()==65 and ns.Theme.muted[4]==alpha)
local model=find(function(w) return w.parent and w.parent.width==200 and w.scripts.OnShow end)
model.scripts.OnShow(model)
assert(model.unit=="player")
press(slot(12))
local picker=find(function(w) return w.Refresh and w.Close and w.loadout end)
local bags=find(function(w) return w.tip=="In bags" end)
local field=find(function(w) return w.scripts.OnEnterPressed and w.scripts.OnReceiveDrag end)
local search=find(function(w) return w~=field and w.parent and w.parent.parent==picker and w.scripts.OnTextChanged end)
local minLevel=find(function(w) return w~=field and w~=search and w.parent and w.parent.parent==picker and w.scripts.OnTextChanged end)
local function query(text,box)
    box=box or search
    box:SetText(text)
    box.scripts.OnTextChanged(box,true)
end
local function choice(id,suffix)
    for _,w in ipairs(frames) do
        if visible(w) and w.choice and (not id or w.choice.id==id) and w.choice.suffix==suffix then return w end
    end
end
assert(bags.parent==picker and field.parent.parent==picker and picker.events.BAG_UPDATE_DELAYED)
assert(visible(model) and not bags.selected and bags.label:GetText()=="In bags (5)")
click("In bags")
local sim=find(function(w) return w.label and w.label.content=="Sim bags" end)
assert(visible(model) and bags.selected and not sim.disabled and not visible(minLevel))
assert(choice(19384).link=="item:19384" and not choice(19384).check:IsShown())
-- Uncached trinkets must not stall Ring 2. Wait for a missing ring before
-- ranking all items, keeping the other choices usable in the meantime.
local getLink=C_Container.GetContainerItemLink
local pendingID,requests=11815,0
C_Container.GetContainerItemID=function(_,index) if index==6 then return pendingID end end
C_Container.GetContainerItemLink=function(_,index) if index~=6 then return bag[index] end end
C_Item.RequestLoadItemDataByID=function(id) assert(id==pendingID) requests=requests+1 end
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
assert(requests==0 and not sim.disabled)
pendingID=13098
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
assert(requests==1 and sim.disabled and picker.waiting[pendingID])
picker.scripts.OnEvent(picker,"GET_ITEM_INFO_RECEIVED",pendingID,false)
assert(requests==1 and sim.disabled and sim.reason:find("Retry bags"))
assert(bags.label:GetText()=="In bags (!)")
click("Retry bags")
assert(requests==2 and sim.disabled and picker.waiting[pendingID])
C_Container.GetContainerItemLink=getLink
C_Container.GetContainerItemID=nil
picker.scripts.OnEvent(picker,"GET_ITEM_INFO_RECEIVED",11815,true)
assert(sim.disabled and requests==2)
picker.scripts.OnEvent(picker,"GET_ITEM_INFO_RECEIVED",pendingID,true)
assert(not sim.disabled and not next(picker.waiting))
C_Item.RequestLoadItemDataByID=nil
local originalBag=bag
bag={}
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
assert(sim.disabled and bags.label:GetText()=="In bags (0)" and not choice())
bag={}
for _,item in ipairs(ns.CatalogForSlot(ns.Snapshot(),12)) do
    if not item.rolls then bag[#bag+1]="item:"..item.id end
    if #bag==10 then break end
end
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
local firstRing=choice().choice
click("Next")
assert(choice().choice~=firstRing)
click("All gear")
assert(not visible(sim) and visible(minLevel) and visible(model))
click("In bags")
assert(choice().choice~=firstRing)
bag=originalBag
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
assert(not sim.disabled)
query("21563")
assert(not choice(19384))
press(choice(21563))
assert(ns.Snapshot().gear[12].id==21563 and slot(12).changed:IsShown())
assert(not choice(21563) and bags.label:GetText()=="In bags (4)")
click("Reset slot")
assert(not ns.draft and not ns.Snapshot().gear[12] and choice(21563))
query("")
field:SetText("|cff0070dd|Hitem:18879:0|h[Ring]|h|r")
field.scripts.OnTextChanged(field,true)
assert(slot(12).item.id==18879 and field:GetText()=="")
field:SetText("19384")
field.scripts.OnEnterPressed(field)
assert(slot(12).item.id==19384)
shift("item:11815")
assert(slot(12).item.id==19384,"wrong-slot link overwrote a ring")
shift("item:18821")
assert(slot(12).item.id==18821)
ChatEdit_GetActiveWindow=function() return true end
shift("item:19384")
assert(slot(12).item.id==18821)
ChatEdit_GetActiveWindow=nil
click("Empty slot")
assert(not ns.draft)
local link="|cff00ff00|Hitem:13409:7665:0:0:0:0:-13062:0|h[Bracers]|h|r"
cursor=link
slot(9).scripts.OnReceiveDrag(slot(9))
assert(not cursor and slot(9).item.suffix==13062 and slot(9).item.enchant==7665)
press(slot(9),"RightButton")
assert(not ns.draft)
press(slot(9))
cursor=link
field.scripts.OnReceiveDrag(field)
assert(not cursor and slot(9).item.link==link)
click("Reset slot")
bag={link}
picker.scripts.OnEvent(picker,"BAG_UPDATE_DELAYED")
click("In bags")
query("spellpower")
assert(choice(13409).link==link and choice(13409).source:GetText()=="Greater Spellpower")
press(choice(13409))
assert(slot(9).item.link==link and slot(9).item.suffix==13062 and slot(9).item.enchant==7665)
click("Reset slot")
-- The bag tab preserves separately enchanted copies. The catalog can
-- still reuse the current slot's enchant for a hypothetical replacement.
bag={"item:647:7662","item:647"}
press(slot(16))
assert(not bags.selected and visible(model))
query("destiny")
assert(choice(647).link=="item:647:1900")
click("In bags")
assert(bags.label:GetText()=="In bags (2)")
local enchanted=find(function(w) return w.choice and w.link=="item:647:7662" end)
assert(find(function(w) return w.choice and w.link=="item:647" end))
press(enchanted)
assert(slot(16).item.enchant==7662 and slot(17).blocked)
click("Reset slot")
click("All gear")
assert(search:GetText()=="destiny" and choice(647).link=="item:647:1900" and not ns.draft)
bag=originalBag
shift("item:647")
assert(slot(17).blocked and not slot(17).item)
press(slot(16),"RightButton")
assert(not ns.draft and slot(17).item.id==7726)
press(slot(12))
click("In bags")
idle()
click("Sim bags")
assert(not next(picker.events))
assert(scheduler.scripts.OnUpdate and not ns.EditingLoadout() and fixed())
assert(not ns.ChangeLoadout("item",12,"item:18879"))
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_DISABLED")
assert(not scheduler.scripts.OnUpdate)
scheduler.scripts.OnEvent(scheduler,"PLAYER_REGEN_ENABLED")
assert(scheduler.scripts.OnUpdate)
drain()
assert(last.mode=="slot" and last.slot==12 and #last.rows==5)
for _,row in ipairs(last.rows) do
    assert(row.index==12 and not ns.Cached(row.link))
end
bag={}
click("Resim")
drain()
assert(last.mode=="slot" and last.slot==12 and #last.rows==5)
local row=find(function(w) return w.data and w.data.gear.id==19384 end)
assert(tonumber(row.level:GetText())==65,"bag results must use the level of the actual item")
press(row)
assert(ns.EditingLoadout() and ns.Snapshot().gear[12].id==19384)
assert(ns.Snapshot().gear[11].id==13098 and not inventory[12])
press(talent("Divine Strength"),"RightButton")
click("Done")
assert(not ns.EditingLoadout() and fixed() and ns.draft)
click("Protection")
local switched=ns.Snapshot()
assert(switched.model=="Protection" and switched.original.model=="Protection")
assert(switched.gear[12].id==19384 and switched.talents["Divine Strength"]==4)
click("Retribution")
assert(fixed() and ns.Snapshot().model=="Retribution" and ns.draft)
local tab=find(function(w) return w.tip=="Gear & talents" end)
tab.scripts.OnEnter(tab)
assert(GameTooltip.line:find("Ring 2") and GameTooltip.line:find("Divine Strength"))
tab.scripts.OnLeave(tab)
click("Party")
assert(ns.Snapshot().original.preset=="party")
click("Run sim")
drain()
local edited=last
assert(edited.change and edited.snapshot.gear[12].id==19384 and not edited.snapshot.original.gear[12])
assert(edited.snapshot.talents["Divine Strength"]==4 and edited.snapshot.original.talents["Divine Strength"]==5)
assert(edited.source:find("Edited") and edited.setup:find("Ring 2") and edited.setup:find("Divine Strength"))
click("Gear & talents")
click("Reset all")
click("Results")
click("Resim")
drain()
assert(last.historical and last.change and last.snapshot.gear[12].id==19384 and not ns.draft)
assert(last.snapshot.seed and not edited.snapshot.seed)
click("General")
shift("item:18879")
drain()
assert(last.mode=="compare" and #last.rows==2 and ns.Cached("item:18879"))
click("Gear & talents")
press(talent("Divine Strength"),"RightButton")
assert(not ns.Cached("item:18879"))
event("TRAIT_CONFIG_UPDATED",7)
assert(ns.draft,"unchanged live talents discarded a draft")
points=4
event("TRAIT_CONFIG_UPDATED",7)
assert(not ns.draft and talent("Divine Strength").points==4)
press(slot(12))
shift("item:18879")
inventory[11]="item:19384"
event("PLAYER_EQUIPMENT_CHANGED",11)
assert(not ns.draft and slot(11).item.id==19384)
shift("item:18821")
assert(ns.draft)
click("Run sim")
drain()
assert(last.change and last.snapshot.gear[12].id==18821)
assert(ns.EditProfile("save","Live only"))
local profile=ns.profiles[ns.db.activeProfile]
assert(not ns.draft and not profile.links[12] and profile.talents["Divine Strength"]==4)
click("Gear & talents")
press(talent("Divine Strength"))
assert(ns.Snapshot().talents["Divine Strength"]==5 and profile.talents["Divine Strength"]==4)
local cat
for id,p in pairs(ns.profiles) do if p.name=="Cat" and p.class=="DRUID" then cat=id end end
assert(cat and ns.SelectProfile(cat))
assert(not ns.draft and talent("Shifting Power").points==1)
press(talent("Genesis"))
assert(ns.Snapshot().talents.Genesis==1 and not ns.profiles[cat].talents.Genesis)
assert(ns.SelectProfile(nil) and not ns.draft)

-- Try items that are not in bags, without paying for a bag scan during
-- selection or relying on a successful client item lookup.
press(slot(13))
local compare=find(function(w) return w.tip=="Sim selected" end)
assert(sim.disabled and not visible(sim) and compare.disabled)
local first=choice().choice
click("Item")
assert(choice().choice.name==ns.FilterCatalog(ns.CatalogForSlot(ns.Snapshot(),13),"",false,0,0,true)[1].name)
click("iLvl")
assert(choice().choice==first)
click("Next")
assert(choice().choice~=first)
picker.scripts.OnMouseWheel(picker,1)
assert(choice().choice==first)
local pageCheck=find(function(w) return w.SetChecked and w.parent.width==26 end)
press(pageCheck)
assert(pageCheck.mark:IsShown() and not compare.disabled)
click("Clear picks")
assert(compare.disabled and not pageCheck.mark:IsShown())
query("justice thaurissan")
assert(choice(11815).label:GetText()=="Hand of Justice")
choice(11815).scripts.OnEnter(choice(11815))
assert(GameTooltip:GetText()=="Hand of Justice")
choice(11815).scripts.OnLeave(choice(11815))
press(choice(11815).check)
query("13965")
press(choice(13965).check)
assert(compare.label:GetText()=="Sim selected (2)" and not ns.draft)
assert(compare.reason:find("Hand of Justice") and compare.reason:find("Blackhand's Breadth"))
click("In bags")
assert(visible(sim) and sim.disabled and not visible(compare) and search:GetText()=="")
click("All gear")
assert(search:GetText()=="13965" and choice(13965).check.mark:IsShown() and compare.label:GetText()=="Sim selected (2)")
idle()
local scan=C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots=function() error("Selected gear must not scan bags") end
click("Sim selected")
drain()
assert(last.catalog and last.mode=="slot" and last.slot==13 and #last.rows==2)
for _,v in ipairs(last.rows) do
    assert(v.index==13 and (v.gear.id==11815 or v.gear.id==13965) and not ns.Cached(v.link))
end
click("Resim")
drain()
assert(last.catalog and last.slot==13 and #last.rows==2)
C_Container.GetContainerNumSlots=scan
local result=find(function(w) return w.data and w.data.gear.id==11815 end)
assert(result.name:GetText():find("Hand of Justice") and tonumber(result.level:GetText())==58)
press(result)
assert(ns.Snapshot().gear[13].id==11815 and not inventory[13])
click("Reset all")
press(slot(12))
query("18821")
assert(not choice())
click("Phase 1")
assert(choice(18821).level:GetText():find("?",1,true))
query("68",minLevel)
assert(not choice())
query("",minLevel)
assert(choice(18821))
query("19384")
assert(not choice(),"a unique ring in Ring 1 must be excluded from Ring 2")
click("All phases")
press(slot(16))
local otherWeapon=choice()
press(otherWeapon.check)
query("647")
assert(choice(647).link=="item:647:1900")
click("Keep enchant")
assert(choice(647).link=="item:647")
click("Keep enchant")
press(choice(647))
assert(ns.Snapshot().gear[16].key=="647:1900" and not ns.Snapshot().gear[17] and inventory[17])
assert(search:GetText()=="647" and choice(647).current and compare.label:GetText()=="Sim selected (1)")
click("Reset slot")
assert(not ns.draft and slot(17).item.id==7726 and search:GetText()=="647")
press(slot(9))
query("13409")
assert(not choice(13409).check:IsShown())
press(choice(13409))
query("shadow wrath")
assert(choice(13409,13062).label:GetText()=="of Shadow Wrath")
press(choice(13409,13062))
assert(ns.Snapshot().gear[9].suffix==13062 and not inventory[9])
click("Back to items")
assert(search:GetText()=="13409" and choice(13409))
click("Back to talents")
assert(not visible(picker) and talent("Divine Strength") and visible(model))
click("Reset all")
assert(not ns.draft)
-- Two rolls of the same base item stay distinct across searches and
-- survive returning to the item list before the user starts a run.
press(slot(9))
query("tearfall")
press(choice(13409))
query("holy wrath")
press(choice(13409,13060).check)
query("shadow wrath")
press(choice(13409,13062).check)
click("Back to items")
assert(choice(13409).kind:GetText()=="2 picked")
idle()
click("Sim selected")
drain()
assert(last.catalog and last.slot==9 and #last.rows==2 and not ns.draft)
local suffixes={}
for _,v in ipairs(last.rows) do
    assert(v.gear.id==13409 and v.index==9)
    suffixes[v.gear.suffix]=true
end
assert(suffixes[13060] and suffixes[13062])
assert(fixed())
click("Gear & talents")
assert(fixed() and ns.EditingLoadout())
click("Gear & talents")
assert(fixed() and not ns.EditingLoadout())
-- Only an explicit minimize should change the outer dimensions. Simulate
-- a smaller physical display and a return to the user's skin scale.
click("–")
assert(EZSimWindow.width==236 and EZSimWindow.height==30)
SlashCmdList.EZSIM()
assert(fixed())
UIParent:SetSize(1100,420)
EZSimWindow.scripts.OnEvent(EZSimWindow,"DISPLAY_SIZE_CHANGED")
assert(EZSimWindow:GetScale()==400/514)
UIParent:SetSize(1600,900)
EZSimWindow.scripts.OnEvent(EZSimWindow,"UI_SCALE_CHANGED")
assert(EZSimWindow:GetScale()==.95 and EZSimWindow.width==936 and EZSimWindow.height==514)
idle()
ns.Finish=finish
print("Loadout UI, bag and catalog picks, suffixes, enchants, saved alt, live reset and Resim passed")
