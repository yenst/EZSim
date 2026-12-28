local _,ns=...
BINDING_HEADER_EZSIM="EZSim"
BINDING_NAME_EZSIM_QUICK="Quick-sim hovered item"

local function display(tip)
    if ns.rowTooltip or tip~=GameTooltip then return end
    local _,link=tip:GetItem()
    local row=link and ns.Cached(link)
    if row then
        tip:AddLine("EZSim   "..ns.UI.FormatDelta(row.delta,row.percent,row.ci).."   "..row.slot,.94,.72,.28)
        if row.warning then tip:AddLine(row.warning,.94,.72,.28,true) end
        tip:Show()
    end
end

function EZSimQuick()
    if not GameTooltip:IsShown() then return end
    local _,link=GameTooltip:GetItem()
    if link and not ns.Cached(link) then ns.Start("quick",link) end
end

function ns.QuickFinish(result,err)
    ns.quick=false
    if err then print("EZSim – "..tostring(err):gsub("^.-:%d+: ","")) return end
    local best=result and result.rows and result.rows[1]
    if best and GameTooltip:IsShown() then
        local _,link=GameTooltip:GetItem()
        if link==best.link then display(GameTooltip) end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,display)
elseif GameTooltip:HasScript("OnTooltipSetItem") then
    GameTooltip:HookScript("OnTooltipSetItem",display)
end
