local ns=dofile("tests/load.lua")
local function find(rows,id)
    for _,row in ipairs(rows) do if row.id==id then return row end end
end
local class={class="PALADIN",race="Human",gear={[11]=ns.Parse("item:13098"),[16]=ns.Parse("item:11684:1900")}}
local function browse(slot) return ns.CatalogForSlot(class,slot) end

-- Opening a catalog on a cold client must not visit the item cache or
-- inflate hundreds of combat records. Even a hidden phase is searchable.
assert(not rawget(ns.Items,11815))
local trinkets=browse(13)
local match=ns.FilterCatalog(trinkets,"JUSTICE   thaurissan blackrock")
assert(#match==1 and match[1].id==11815 and match[1].level==58)
assert(not rawget(ns.Items,11815))
local rings=browse(12)
local unknown,hidden=ns.FilterCatalog(rings,"master dragonslayers ring")
assert(#unknown==0 and hidden==1)
local dragon=ns.FilterCatalog(rings,"Master DragonSlayer's lord blackrock",true)
assert(#dragon==1 and dragon[1].id==19384 and dragon[1].phase==2)
assert(#ns.FilterCatalog(rings,"19384",true)==1)
assert(#ns.FilterCatalog(rings,"19384",true,4,84)==0)
assert(#ns.FilterCatalog(trinkets,"11815",true,4)==0)
local sorted=ns.FilterCatalog(trinkets,"",false,3,60,true)
assert(#sorted>1)
for i,r in ipairs(sorted) do
    assert(r.quality>=3 and r.level>=60 and r.phase==1)
    if i>1 then assert(sorted[i-1].name<=r.name) end
end
assert(#ns.FilterCatalog(rings,"[.%-",true)==#rings)
assert(not find(browse(15),20068) and not find(browse(5),14152))
assert(#browse(4)==0 and #browse(19)==0)
class.gear[11]=ns.Parse("item:19384")
assert(not find(browse(12),19384) and find(browse(11),19384))
class.gear[11]=ns.Parse("item:19325")
assert(not find(browse(12),21563))
class.gear[16]=ns.Parse("item:647")
assert(#browse(17)==0)
class.gear[16]=ns.Parse("item:11684")
class.omitted={[17]="Unknown"}
assert(#browse(17)==0 and not find(browse(16),647))
class.omitted=nil

-- The effect ID is kept only for a compatible item. Suffixes remain
-- independent of the enchant and survive the normal link parser.
local function withEnchant(id,e)
    return ns.Parse(ns.CatalogLink(ns.CatalogInfo(id),e)).enchant
end
assert(withEnchant(647,1900)==1900 and withEnchant(11684,1900)==1900)
assert(withEnchant(647,7662)==7662 and withEnchant(11684,7662)==0)
assert(withEnchant(7726,1704)==1704 and withEnchant(7726,1900)==0)
assert(withEnchant(17067,7659)==7659 and withEnchant(17067,1704)==0)
assert(withEnchant(11684,999999)==0)
local bracers=find(browse(9),13409)
assert(bracers and not ns.CatalogLink(bracers))
local rolls=ns.CatalogVariants(bracers)
local shadow=ns.FilterCatalog(rolls,"shadow wrath")
assert(#rolls==24 and #shadow==1 and shadow[1].suffix==13062)
local link=ns.CatalogLink(shadow[1],7665)
local draft=assert(ns.MakeDraft({class=class.class,race=class.race,gear=class.gear,talents={}},"item",9,link))
assert(draft.gear[9].key=="13409:7665:13062")
assert(ns.CatalogDisplay(draft.gear[9])=="Tearfall Bracers of Shadow Wrath")
local helm=ns.FilterCatalog(browse(1),"engineering green lens")
assert(#helm==1 and helm[1].id==10504 and #helm[1].rolls==10)

-- Check the complete generated index, including the cheap header decoder
-- used by the browser and the full record the simulator would actually use.
local seen,count,suffixCount,phases,header={},0,0,{},{}
for group,ids in ipairs(ns.CatalogIndex.groups) do
    local level=math.huge
    for _,id in ipairs(ids) do
        assert(not seen[id] and ns.Packed[id])
        local basic=ns.ItemHeader(id,header)
        local item=ns.Items[id]
        for _,k in ipairs({1,4,5,6,9,10,11}) do assert(basic[k]==item[k]) end
        local row=ns.CatalogInfo(id)
        assert(group==item[1] and row.name~="" and row.kind and row.level<=level and row.enchants)
        for _,variant in ipairs(row.rolls and ns.CatalogVariants(row) or {}) do
            local parsed=ns.Parse(ns.CatalogLink(variant))
            assert(parsed.id==id and parsed.suffix==variant.suffix and ns.Suffixes[variant.suffix])
            assert(ns.CatalogDisplay(parsed)==variant.name and ns.SuffixPoints[id])
            suffixCount=suffixCount+1
        end
        phases[row.phase]=(phases[row.phase] or 0)+1
        seen[id],count,level=true,count+1,row.level
    end
end
for id in pairs(ns.Packed) do assert(seen[id]) end
assert(count==6270 and phases[1]==5475 and phases[2]==795 and suffixCount==24861)

-- A catalog entry must be selectable by link in that exact position on
-- every model. Compare against a bag containing one of each base item.
assert(loadfile("tests/builds.lua"))("EZSim",ns)
for _,c in pairs(ns.Builds) do
    for slot,g in pairs(c.gear) do c.gear[slot]=ns.Parse("item:"..g[1]..":"..g[2]) end
end
ns.Builds.Retribution=ns.Profile(false,"self","Human")
local old,bags=C_Container,{}
for id in pairs(seen) do bags[#bags+1]="item:"..id end
C_Container={GetContainerNumSlots=function(bag) return bag==0 and #bags or 0 end,
    GetContainerItemLink=function(_,i) return bags[i] end}
local exact=0
for name,c in pairs(ns.Builds) do
    local expected={}
    for _,row in ipairs(ns.Candidates(c)) do expected[row.index..":"..row.gear.id]=row end
    for slot in pairs(ns.SlotType) do
        for _,entry in ipairs(ns.CatalogForSlot(c,slot)) do
            local key=slot..":"..entry.id
            if not (c.gear[slot] and c.gear[slot].key==entry.id..":0") then
                local row=assert(expected[key],name.." "..key)
                assert(row.warning==entry.warning)
                expected[key]=nil
                exact=exact+1
            end
        end
    end
    assert(not next(expected),name)
end
C_Container=old
print(("Catalog passed %d base items, %d suffix combinations and %d slot matches across 14 models"):format(count,suffixCount,exact))
