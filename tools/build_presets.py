"""Extract level 60 loadouts from the WoWSims Forever UI, independently of the DPS fixtures."""
import argparse
import io
import json
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile

# The site can ship new preset gear between engine updates. Use the actual UI
# revision, including its SIML lookup tables, even in a checkout at another HEAD.
REVISION = '30d602ae319d20f5af5ba4a708874035738d548d'
MODELS = {
    'druid/balance': 'Balance', 'druid/feralcat': 'Feral Cat', 'druid/feralbear': 'Feral Bear',
    'hunter/dps': 'Hunter', 'mage/dps': 'Mage', 'paladin/protection': 'Protection',
    'paladin/retribution': 'Retribution', 'priest/dps': 'DPS Priest', 'rogue/dps': 'Rogue',
    'shaman/elemental': 'Elemental', 'shaman/enhancement': 'Enhancement',
    'warlock/dps': 'Warlock', 'warrior/dps': 'DPS Warrior', 'warrior/protection': 'Prot Warrior',
}
SLOTS = dict(zip('head neck shoulder back chest wrist hands waist legs feet finger1 finger2 trinket1 trinket2 main_hand off_hand ranged'.split(),
                 (1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18)))
ROGUE = {
    'Mutilate': 'mutilate', 'Combat Sinister Strike': 'sinister', 'Combat Venom': 'venom',
    'Combat Backstab': 'backstab', 'Subtlety Death Mark': 'subtlety', 'Hemo Seal Fate': 'hemo',
}
ROTATIONS = {
    'SIMPLE_DEFAULT_ROTATION': 'fury', 'SIMPLE_ARMS_DEFAULT_ROTATION': 'arms',
    'ArcaneAplPreset': 'arcane', 'ArcaneFireAplPreset': 'arcaneFire', 'FFBAplPreset': 'ffb',
    'FireAplPreset': 'fire', 'FrostAplPreset': 'frost', 'APL_PRESET': 'auto',
    'ROTATION_DEFAULT': 'auto', 'ROTATION_ADAPTIVE': 'auto',
}


def lua(v):
    if isinstance(v, dict):
        return '{' + ','.join(f'[{lua(k)}]={lua(x)}' for k, x in v.items()) + '}'
    return json.dumps(v, ensure_ascii=False)


def link(item, enchant=0, suffix=0):
    return f'item:{item}:{enchant}' + (f':::::{suffix}' if suffix else '')


def equipment(path, text, names):
    if path.endswith('.json'):
        items = json.loads(text)['items']
        assert len(items) == len(SLOTS), path
        return {slot: link(row['id'], row.get('enchant', 0), row.get('randomSuffix', 0))
                for slot, row in zip(SLOTS.values(), items) if row.get('id')}
    # Gear can be in a standalone SIML fragment or the gear block of a default character.
    if 'gear:\n' in text:
        text = text.split('gear:\n', 1)[1].split('\n\n', 1)[0]
    items = {}
    for line in text.splitlines():
        parts = line.partition('//')[0].split()
        if not parts or parts[0] in ('siml', 'bonus_stats()'):
            continue
        enchant = 0
        if '+' in parts:
            assert parts[-2] == '+', line
            enchant = names['enchants'][parts[-1]]['effectId']
            parts = parts[:-2]
        assert len(parts) in (2, 3), line
        slot, item = SLOTS[parts[0]], names['items'][parts[1]]
        suffix = names['suffixes'][parts[2]] if len(parts) == 3 else 0
        assert slot not in items, line
        items[slot] = link(item, enchant, suffix)
    assert 16 in items and len(items) >= 15, path
    return items


def siml_talents(text):
    return re.search(r'^talents "([\d-]+)"', text, re.M)[1]


def extract(archive, names, spec, model):
    def read(path):
        return archive.read(f'ui/specs/{spec}/{path}').decode()

    # Follow the public list on spec.ts. Exported, commented-out and dev-only
    # options are not necessarily in the pickers.
    definition = re.sub(r'//[^\n]*', '', read('spec.ts')).split('presets: {', 1)[1]
    source = re.sub(r'//[^\n]*', '', read('presets.ts'))
    imports = dict(re.findall(r"^import (\w+) from '\./([^']+)';", source, re.M))

    def selected(field):
        match = re.search(r'\b' + field + r':\s*\[([^\]]*)\]', definition)
        return re.findall(r'Presets\.(\w+)', match[1]) if match else []

    # Keep an independent inventory for testing the hand-written priorities.
    # Adaptive Cat wraps its APL in an object which adds its own tooltip.
    titles = dict(re.findall(
        r"export const (\w+)\s*=\s*(?:\{\s*\.\.\.)?PresetUtils\.makePreset(?:Simple|APL)Rotation\('([^']+)'", source))
    rotations = [titles[key] for key in selected('rotations')]
    assert rotations and len(rotations) == len(set(rotations)), spec

    # Store every named set once. Builds refer to entries by index.
    gear, talents, builds = {}, {}, []
    sets = {key: (name, data, opts) for key, name, data, opts in re.findall(
        r"export const (\w+) = PresetUtils.makePresetGear\('([^']+)', ([\w.]+)(.*?)\);", source, re.S)}
    for key, name, group, data in re.findall(r"export const (\w+) = gear\('([^']+)', '([^']+)', (\w+)\);", source):
        sets[key] = (name, data, f"group: '{group}'")
    for key in selected('gear'):
        name, data, opts = sets[key]
        if 'devOnly: true' in opts:
            continue
        group = re.search(r"group: '([^']+)'", opts)
        if group:
            name = group[1] + ' · ' + name
        elif model == 'DPS Warrior':
            name = ('Fury' if 'FURY_PRESET_OPTIONS' in opts else 'Arms') + ' · ' + name
        path = imports[data.split('.')[0]]
        gear[key] = dict(name=name, items=equipment(path, read(path), names))

    codes = {key: (name, code) for key, name, code in re.findall(
        r"export const (\w+) = PresetUtils.makePresetTalents\('([^']+)', ([\d'\-]+|Defaults\.talents|DefaultsJson\.player\.talentsString)\);", source)}
    for key in selected('talents'):
        if key in codes:
            name, code = codes[key]
            if code.startswith('Defaults'):
                code = siml_talents(read('defaults.siml'))
            talents[key] = dict(name=name, code=code.strip("'"))

    def build(name, points, items, rotation='auto', **options):
        builds.append(dict(name=name, talents=list(talents).index(points) + 1,
                           gear=list(gear).index(items) + 1, rotation=rotation, **options))

    if model in ('Balance', 'DPS Priest', 'Elemental', 'Enhancement'):
        title = re.search(r"makePresetBuildFromSiml\('([^']+)'", source)[1]
        build(title, selected('talents')[0], 'Phase1BisGear', **({'imbue': 'Windfury'} if model == 'Enhancement' else {}))
    elif model == 'Feral Cat':
        # The site provides these pairs separately, with one common Adaptive Cat priority.
        for key in ('Cat', 'Hybrid'):
            build(key, key + 'Talents', key + 'Gear', combined=True)
    elif model == 'Hunter':
        for name, data, items in re.findall(r"^\s*build\('([^']+)', (\w+), (\w+),", source, re.M):
            body = read(imports[data])
            talents[data] = dict(name=name, code=siml_talents(body))
            apl = re.search(r'use "../apls/(\w+)\.apl\.siml"', body)[1]
            rotation = {'default': 'max', 'turret_hawk': 'hawks', 'turret': 'turret', 'melee': 'melee'}[apl]
            pet = re.search(r'^\s*pet_type (\w+)', body, re.M)
            build(name, data, items, rotation, pet=pet[1].title() if pet else 'None')
    elif model == 'Retribution':
        for name, data, items in re.findall(r"= build\('([^']+)', (\w+), \{ gear: (\w+),", source):
            talents[data] = dict(name=name, code=siml_talents(read(imports[data])))
            build(name, data, items, {'Holy Shock': 'shock', 'Unsealed Wrath': 'default'}[name])
    elif model == 'Warlock':
        for name, data in re.findall(r"^\s*build\('([^']+)', (\w+)\)", source, re.M):
            player = json.loads(read(imports[data]))['player']
            opts = player['warlock']['options']['classOptions']
            key = data.removesuffix('BuildJson')
            talents[key] = dict(name=name, code=player['talentsString'])
            rotation = {'DemoFireBrand': 'demoFire', 'DemoShadowBrand': 'demoShadow',
                        'Destro': 'destro', 'AffWrack': 'wrack'}[key]
            assert gear[key+'Gear']['items'] == equipment('build.json', json.dumps(player['equipment']), names)
            build(name, key, key+'Gear', rotation, demon=opts['summon'],
                  sacrifice=opts.get('sacrificedDemon', 'None'), soulShards=opts['soulShards'])
    else:
        entries = {key: (name, body) for key, name, body in re.findall(
            r"export const (\w+) = PresetUtils.makePresetBuild\('([^']+)', \{\n(.*?)\n\}\);", source, re.S)}
        for key in selected('builds'):
            name, body = entries[key]
            fields = dict(re.findall(r"^\s*(\w+): '?([\w ]+)'?,", body, re.M))
            group = fields.get('group')
            if group and group != name and model != 'Mage':
                name = group + ' · ' + name
            if model == 'Rogue':
                rotation = ROGUE[group]
                expected = {'subtlety': 'SIMPLE_NO_SLICE_BUILD_ROTATION', 'backstab': 'SIMPLE_BACKSTAB_BUILD_ROTATION'}
                assert fields['rotation'] == expected.get(rotation, 'SIMPLE_ROTATION')
            else:
                rotation = ROTATIONS[fields['rotation']]
            build(name, fields['talents'], fields['gear'], rotation)

    for t in talents.values():
        assert sum(int(x) for x in t['code'] if x != '-') == 51, (spec, t)
    for group in (talents.values(), gear.values(), builds):
        assert len({entry['name'] for entry in group}) == len(group) > 0, spec
    return dict(talents=list(talents.values()), gear=list(gear.values()), builds=builds, rotations=rotations)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path, help='local wowsims/forever repository')
    args = parser.parse_args()
    snapshots = subprocess.check_output(['git', 'archive', '--format=zip', REVISION, 'ui/specs', 'sim/siml/names.json'], cwd=args.root)
    with ZipFile(io.BytesIO(snapshots)) as archive:
        names = json.loads(archive.read('sim/siml/names.json'))
        data = {model: extract(archive, names, spec, model) for spec, model in MODELS.items()}
    header = '-- Generated by tools/build_presets.py from WoWSims Forever ' + REVISION
    inventory = [header, 'return {']
    lines = [header, 'local _, ns = ...', 'ns.BuildPresets = {']
    for model, groups in data.items():
        labels = ','.join(lua(title) for title in groups['rotations'])
        inventory.append('    [' + lua(model) + ']={' + labels + '},')
        lines.append('    [' + lua(model) + ']={')
        for key in ('talents', 'gear', 'builds'):
            lines.append('        ' + key + '={')
            lines.extend('            ' + lua(row) + ',' for row in groups[key])
            lines.append('        },')
        lines.append('    },')
    lines.append('}')
    inventory.append('}')
    counts = [sum(len(d[field]) for d in data.values()) for field in ('talents', 'gear', 'builds', 'rotations')]
    assert counts == [40, 60, 46, 34], counts
    Path('Data/BuildPresets.lua').write_text('\n'.join(lines)+'\n')
    Path('tests/preset_rotations.lua').write_text('\n'.join(inventory)+'\n')
    print(f'{len(data)} models, {counts[3]} rotation names, {counts[0]} talent presets, '
          f'{counts[1]} gear sets, {counts[2]} builds including two Cat combinations')


if __name__ == '__main__':
    main()
