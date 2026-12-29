local _, ns = ...
-- Slot, set, weapon type, hand, speed, min, max, unique, class mask, ranged type, then stat/value pairs.
-- Only decode a record when it first appears in a snapshot or comparison.
ns.Items = setmetatable({}, {__index=function(cache,id)
    local packed=ns.Packed[id]
    if not packed then return end
    local item, stats, key = {}, {}
    local i=0
    for value in packed:gmatch("[^,]+") do
        i=i+1
        if i<=10 then item[i]=tonumber(value)
        elseif i%2==1 then key=tonumber(value)
        else stats[key]=tonumber(value) end
    end
    table.insert(item,3,stats)
    cache[id]=item
    return item
end})

-- A slot browser only needs the equip rules. Reuse one scratch table
-- instead of permanently decoding hundreds of stat maps on every browse.
function ns.ItemHeader(id,header)
    local loaded=rawget(ns.Items,id)
    if loaded then return loaded end
    local packed=ns.Packed[id]
    if not packed then return end
    local kind,weapon,hand,speed,unique,mask,ranged=packed:match(
        "^(%d+),%d+,(%d+),(%d+),([^,]+),[^,]+,[^,]+,(%d+),(%d+),(%d+)")
    header[1],header[4],header[5],header[6]=tonumber(kind),tonumber(weapon),tonumber(hand),tonumber(speed)
    header[9],header[10],header[11]=tonumber(unique),tonumber(mask),tonumber(ranged)
    return header
end
