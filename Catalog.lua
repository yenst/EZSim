local _,ns=...
local index=ns.CatalogIndex

-- Names and filters come from the pinned database. Reading a slot never
-- requests every item from the game client or decodes its combat stats.
function ns.CatalogInfo(id)
    local data=ns.ItemCatalog[id]
    if not data then return end
    local level,quality,phase,kind,source,roll,enchants,name=data:match("^(%d+)|(%d+)|(%d+)|([^|]+)|(%d+)|(%d+)|(%d+)|(.+)$")
    return {id=id,name=name,level=tonumber(level),quality=tonumber(quality),phase=tonumber(phase),
        kind=kind,source=index.sources[tonumber(source)],rolls=index.rolls[tonumber(roll)],
        enchants=index.enchants[tonumber(enchants)]}
end

function ns.CatalogDisplay(g)
    local row=ns.CatalogInfo(g.id)
    if row then
        local suffix=index.suffixes[g.suffix]
        return row.name..(suffix and " "..suffix or ""),row.quality,row.level
    end
end

function ns.CatalogForSlot(c,slot)
    local group=index.groups[ns.SlotType[slot]]
    local rows,header={},{}
    if not group then return rows end
    local eligible=ns.SlotFilter(c,slot)
    for _,id in ipairs(group) do
        local fits,_,warning=eligible(id,ns.ItemHeader(id,header))
        if fits then
            local row=ns.CatalogInfo(id)
            row.warning=warning
            rows[#rows+1]=row
        end
    end
    return rows
end

-- Don't present the unrolled base item as a complete piece of equipment.
-- Expand just the selected item, preserving each distinct roll in Resim.
function ns.CatalogVariants(item)
    local variants={}
    for _,suffix in ipairs(item.rolls) do
        variants[#variants+1]={id=item.id,name=item.name.." "..index.suffixes[suffix],suffix=suffix,
            level=item.level,quality=item.quality,phase=item.phase,kind=item.kind,
            source=item.source,warning=item.warning,enchants=item.enchants}
    end
    return variants
end

function ns.CatalogLink(row,enchant)
    if row.rolls then return end
    local id=row.enchants[enchant] and enchant or 0
    local link="item:"..row.id
    if row.suffix then return link..":"..id..":0:0:0:0:-"..row.suffix..":0" end
    return id>0 and link..":"..id or link
end

local function normalize(value)
    return value:lower():gsub("%p","")
end

local function matches(row,terms)
    if #terms==0 then return true end
    if not row.search then
        row.search=normalize(row.name.." "..row.kind.." "..(row.source or ""))
    end
    for _,term in ipairs(terms) do
        if not (tonumber(term)==row.id or row.search:find(term,1,true)) then return false end
    end
    return true
end

-- The generated order is descending base item level with stable ties.
-- Keep the phase restriction specific to browsing, never to bags or links.
function ns.FilterCatalog(rows,query,allPhases,minQuality,minLevel,byName)
    local terms,result,hidden={},{},0
    for word in normalize(query or ""):gmatch("%S+") do terms[#terms+1]=word end
    for _,row in ipairs(rows) do
        if row.quality>=(minQuality or 0) and row.level>=(minLevel or 0) and matches(row,terms) then
            if row.phase==1 or allPhases then result[#result+1]=row
            else hidden=hidden+1 end
        end
    end
    if byName then
        table.sort(result,function(a,b)
            if a.name==b.name then return a.id<b.id end
            return a.name<b.name
        end)
    end
    return result,hidden
end
