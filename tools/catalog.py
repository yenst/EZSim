"""Build the slot browser from the same supported records as Data/Items.lua."""


def build_catalog(db, items, skills, enums):
    names = {kind: {row['id']: row['name'] for row in db[kind]}
             for kind in ('zones', 'npcs', 'factions', 'randomSuffixes')}
    armor, weapons, ranged = ({v: k for k, v in enums(kind).items()} for kind in
                              ('ArmorType', 'WeaponType', 'RangedWeaponType'))
    enchant_types = {v: k for k, v in enums('EnchantType').items()}

    def kind(item):
        if item['type'] == 4:
            return 'Cloak'
        if item.get('armorType'):
            return armor[item['armorType']]
        if item.get('weaponType'):
            weapon = weapons[item['weaponType']]
            if weapon == 'OffHand':
                return 'Held item'
            if weapon == 'Shield':
                return weapon
            return {1: 'MH ', 2: '1H ', 3: 'OH ', 4: '2H '}[item['handType']] + weapon
        if item.get('rangedWeaponType'):
            return ranged[item['rangedWeaponType']]
        return {1: 'Head', 2: 'Neck', 11: 'Ring', 12: 'Trinket'}[item['type']]

    # Order as in ui/features/gear/components/SelectorModal/ItemSource.tsx.
    order = ('crafted', 'drop', 'quest', 'rep', 'pvp', 'soldBy')

    def describe(source):
        key, value = next(iter(source.items()))
        zone = names['zones'].get(value.get('zoneId'))
        if key == 'crafted':
            parts = ['Crafted', skills[value['profession']]]
        elif key == 'drop':
            boss = names['npcs'].get(value.get('npcId'), value.get('otherName'))
            parts = [zone, boss, value.get('category')]
        elif key == 'quest':
            parts = ['Quest', value['name'], zone]
        elif key == 'rep':
            parts = ['Reputation', names['factions'][value['repFactionId']]]
        elif key == 'pvp':
            parts = ['PvP rank' if value.get('rankGear') else 'PvP']
        elif key == 'soldBy':
            parts = ['Vendor', value['npcName'], zone]
        else:
            raise ValueError(f'Unrecognized item source {key}')
        return ' · '.join(p for p in parts if p)

    # Mirror enchantAppliesToItem in ui/sim/proto/items.ts. The same effect
    # ID can come from several recipes with different weapon restrictions.
    def enchant_fits(effect, slot, weapon, hand, projectile):
        if slot != effect['type'] and slot not in effect.get('extraTypes', []):
            return False
        et = enchant_types[effect.get('enchantType', 0)]
        if et == 'TwoHand' and hand != 4 or et == 'Staff' and weapon != 8:
            return False
        if (et == 'Shield') != (weapon == 7) or (et == 'OffHand') != (weapon == 5):
            return False
        if effect['type'] == 14:
            return projectile in (1, 2, 3)
        return projectile in (0, 5)

    enchant_sets, by_type = {}, {}
    def enchant_group(item):
        key = tuple(item.get(k, 0) for k in ('type', 'weaponType', 'handType', 'rangedWeaponType'))
        if key not in by_type:
            effects = {e['effectId']: e['name'] for e in db['enchants'] if enchant_fits(e, *key)}
            by_type[key] = enchant_sets.setdefault(tuple(effects.items()), len(enchant_sets) + 1)
        return by_type[key]

    # Index sources and suffix sets once. One item can share its roll table
    # with hundreds of others, and a slot can have hundreds of entries.
    catalog, sources, rolls = {}, {}, {}
    groups = [[] for _ in range(14)]
    def sort_key(i):
        return (-i['scalingOptions']['0']['ilvl'], -i['quality'], i['name'].lower(), i['id'])

    for i in sorted((i for i in db['items'] if i['id'] in items), key=sort_key):
        ident = i['id']
        groups[i['type'] - 1].append(ident)
        origins = sorted(i.get('sources', []), key=lambda s: order.index(next(iter(s))))
        labels = '\n'.join(dict.fromkeys(describe(s) for s in origins))
        source = sources.setdefault(labels, len(sources) + 1) if labels else 0
        variants = tuple(sorted(i.get('randomSuffixOptions', []), key=names['randomSuffixes'].__getitem__))
        roll = rolls.setdefault(variants, len(rolls) + 1) if variants else 0
        # ContentPhaseUnknown is a separate filter, not a future release.
        assert i['phase'] in (1, 2) and '|' not in i['name']
        fields = [i['scalingOptions']['0']['ilvl'], i['quality'], i['phase'], kind(i), source, roll,
                  enchant_group(i), i['name']]
        catalog[ident] = '|'.join(map(str, fields))
    assert catalog.keys() == items.keys()
    index = dict(groups=groups, sources=list(sources), rolls=[list(row) for row in rolls],
                 suffixes=names['randomSuffixes'], enchants=[dict(row) for row in enchant_sets])
    return catalog, index
