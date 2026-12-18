local _, ns = ...
-- Slot, set, weapon type, hand, speed, min, max, unique, class mask, ranged type, then stat/value pairs.
-- Only decode a record when it first appears in a snapshot or comparison.
ns.Items = setmetatable({}, {__index=function(cache,id)
    local packed=ns.Packed[id] or ns.LevelItems[id]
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
