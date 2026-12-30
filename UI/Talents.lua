local _,ns=...
local Theme=ns.Theme
local empty,partial,full={.26,.26,.26,1},{.32,1,.44,1},{1,.79,.22,1}

local function talentTip(b)
    local n=b.node
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(b.spell)
    else GameTooltip:SetText(b.name) end
    GameTooltip:AddLine("Sim rank "..b.points.." / "..n.cap.."    ·    Original "..b.original,.4,1,.85)
    if n.requires then GameTooltip:AddLine("Requires maximum rank in "..b.requires..".",1,.8,.4,true) end
    if n.row>0 then GameTooltip:AddLine((n.row*5).." points required in earlier rows.",.8,.8,.8) end
    GameTooltip:Show()
end

local function position(n)
    return 16+43*n.col,44+45*n.row
end

-- Shiftkit's four-column grid, rank badges and prerequisite links. Read the
-- pinned layout by definition ID so another character's trees work offline.
function ns.CreateTalentPanel(parent,ui,edit,openPresets)
    local panel=CreateFrame("Frame",nil,parent)
    panel:SetPoint("TOPRIGHT",-12,-12)
    panel:SetSize(600,426)
    local heading=ui.label(panel,0,4,271,13)
    local presets=ui.button(panel,"Presets",94,24,openPresets,nil,"Presets")
    presets.reason="Try a full build, talent preset or gear set in this simulation."
    presets:SetPoint("TOPRIGHT",-222,0)
    local clear=ui.button(panel,"Clear points",100,24,function() edit("clearTalents") end,nil,"Refund all simulated talent points")
    clear:SetPoint("TOPRIGHT",-116,0)
    local reset=ui.button(panel,"Reset talents",110,24,function() edit("resetTalents") end,nil,"Restore the original talent ranks")
    reset:SetPoint("TOPRIGHT")
    ui.label(panel,0,403,600,11,Theme.muted):SetText("Left-click to add a point. Right-click to refund one. Refund dependent talents first.")
    local trees={}
    for i=1,3 do
        local f=CreateFrame("Frame",nil,panel)
        f:SetSize(196,362)
        f:SetPoint("TOPLEFT",(i-1)*202,-32)
        ui.solid(f,Theme.inset)
        f.title=ui.label(f,4,13,188,12,nil,"CENTER")
        f.tiles,f.links={},{}
        trees[i]=f
    end

    local function newTalent(f)
        local b=ui.tile(f,34,16,talentTip)
        b:SetScript("OnClick",function(self,mouse)
            edit("talent",self.node.id,mouse=="RightButton" and -1 or 1)
            if GameTooltip:IsOwned(self) then talentTip(self) end
        end)
        return b
    end

    local function drawTree(f,tree,c,points)
        local names=ns.Classes[c.class].names
        local source=c.original or c
        local positions,count={},0
        local texture=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
        f.title:SetText(tree.name.."   |cffffd264"..points.."|r")
        for i,node in ipairs(tree.nodes) do
            local b=f.tiles[i] or newTalent(f)
            f.tiles[i]=b
            local name=names[node.id]
            local rank=c.talents[name] or 0
            local original=source.talents[name] or 0
            if b.node~=node then
                local x,y=position(node)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT",x,-y)
                b.node,b.name,b.requires=node,name,names[node.requires]
                local definition=not ns.db.activeProfile and C_Traits and C_Traits.GetDefinitionInfo and C_Traits.GetDefinitionInfo(node.id)
                b.spell=definition and definition.spellID or node.spell
                local icon=definition and definition.overrideIcon
                if not icon or icon==0 then icon=texture and texture(b.spell) end
                b.pic:SetTexture(icon or 134400)
            end
            positions[node.id]=node
            b.points,b.original=rank,original
            b.pic:SetDesaturated(rank==0)
            b.pic:SetAlpha(rank==0 and .44 or 1)
            local color=rank==0 and empty or rank==node.cap and full or partial
            b.edge:SetColorTexture(unpack(color))
            b.number:SetTextColor(unpack(color))
            b.number:SetText(rank)
            b.badge:SetShown(rank>0)
            b.changed:SetShown(rank~=original)
            b:Show()
        end
        for i=#tree.nodes+1,#f.tiles do f.tiles[i]:Hide() end
        for _,n in ipairs(tree.nodes) do
            if n.requires then
                count=count+1
                local line=f.links[count] or f:CreateLine(nil,"ARTWORK")
                f.links[count]=line
                local x,y=position(positions[n.requires])
                local u,v=position(n)
                line:SetThickness(2)
                line:SetColorTexture(.91,.72,.35,(c.talents[names[n.id]] or 0)>0 and .94 or .3)
                line:SetStartPoint("TOPLEFT",x+17,-y-17)
                line:SetEndPoint("TOPLEFT",u+17,-v-17)
                line:Show()
            end
        end
        for i=count+1,#f.links do f.links[i]:Hide() end
    end

    function panel:Render(c)
        local split,total=ns.TalentTotals(c.class,c.talents)
        local left=51-total
        local remaining=left==1 and "1 point left" or left.." points left"
        heading:SetText("Talents    "..Theme.Hex(Theme.accent)..table.concat(split," / ").."|r    ·    "..remaining)
        reset:SetDisabled(not c.changedTalents and not c.talentPreset)
        clear:SetDisabled(total==0)
        for i,tree in ipairs(ns.TalentLayout[c.class]) do drawTree(trees[i],tree,c,split[i]) end
    end
    return panel
end
