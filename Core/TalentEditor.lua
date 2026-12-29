local _,ns=...

-- Count even unrecognized ranks in an older profile against the point cap.
local function spent(ranks)
    local total=0
    for _,rank in pairs(ranks) do total=total+rank end
    return total
end

function ns.TalentTotals(class,ranks)
    local totals={0,0,0}
    for i,tree in ipairs(ns.TalentLayout[class] or {}) do
        for _,node in ipairs(tree.nodes) do
            totals[i]=totals[i]+(ranks[ns.Classes[class].names[node.id]] or 0)
        end
    end
    return totals,spent(ranks)
end

local function findNode(class,id)
    for _,tree in ipairs(ns.TalentLayout[class] or {}) do
        for _,node in ipairs(tree.nodes) do
            if node.id==id then return tree,node end
        end
    end
end

-- Validate the whole affected tree so a refund cannot strand a later talent.
-- Forever lists talents in row order. Prerequisites can be in the same row.
local function treeError(tree,names,ranks)
    local full,above,total={},{},0
    for _,node in ipairs(tree.nodes) do
        above[node.row]=above[node.row] or total
        local rank=ranks[names[node.id]] or 0
        full[node.id]=rank==node.cap
        total=total+rank
    end
    for _,node in ipairs(tree.nodes) do
        local name=names[node.id]
        if (ranks[name] or 0)>0 then
            if node.requires and not full[node.requires] then
                return name.." requires maximum rank in "..names[node.requires].."."
            end
            if above[node.row]<node.row*5 then
                return name.." needs "..(node.row*5).." points in earlier "..tree.name.." rows."
            end
        end
    end
end

function ns.EditTalent(class,ranks,id,delta)
    local tree,node=findNode(class,id)
    if not node then return nil,"Unknown talent for this class." end
    if type(delta)~="number" or delta==0 or delta%1~=0 then return nil,"Invalid rank change." end
    local names=ns.Classes[class].names
    local name=names[id]
    local rank=(ranks[name] or 0)+delta
    if rank<0 then return nil,"No more points to refund in "..name.."." end
    if rank>node.cap then return nil,"Maximum rank for "..name.." is "..node.cap.."." end
    if delta>0 and spent(ranks)+delta>51 then return nil,"Refund a point first. Level 60 allows 51 points." end
    local edited={}
    for key,value in pairs(ranks) do edited[key]=value end
    edited[name]=rank>0 and rank or nil
    local err=treeError(tree,names,edited)
    if err then return nil,err end
    return edited
end
