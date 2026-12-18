local _,ns=...
-- A talent tree is not a simulator ID. Cat and Bear share a tree, for example.
ns.Models={
    PALADIN={"Retribution","Protection"},
    DRUID={"Balance","Feral Cat","Feral Bear"},
    HUNTER={"Hunter"}, MAGE={"Mage"}, PRIEST={"DPS Priest"}, ROGUE={"Rogue"},
    SHAMAN={"Elemental","Enhancement"}, WARLOCK={"Warlock"},
    WARRIOR={"DPS Warrior","Prot Warrior"},
}
ns.Classes.PALADIN.names=ns.Talents
ns.Classes.PALADIN.trees=ns.TalentTrees

function ns.DominantTree(class,talents)
    local points={}
    local trees=ns.Classes[class].trees
    for name,n in pairs(talents) do
        local tree=trees[name]
        if tree then points[tree]=(points[tree] or 0)+n end
    end
    local best,highest=nil,0
    for tree,total in pairs(points) do
        if total>highest then best,highest=tree,total
        elseif total==highest then best=nil end
    end
    return best
end

function ns.ModelFor(class,choice)
    local models=ns.Models[class]
    if not models then return end
    for i,name in ipairs(models) do
        if name==choice then return name,i end
    end
    return models[1],1
end
