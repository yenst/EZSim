"""Compare all long single-target traces from reference.py, including non-default builds."""
import json
from pathlib import Path
import subprocess
import sys

root, traces = map(Path, sys.argv[1:3])
selected = sys.argv[3:]
freeze = selected == ['--freeze']
if freeze:
    selected = []
models = {suite: name for name, (suite, _) in json.loads(Path('tests/references.json').read_text()).items()}
models.update(TestArcane='Mage', TestFFB='Mage', TestFrost='Mage')
slots = (1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18)
rotations = {'arms_no_stance_dance': 'arms', 'fury_2h': 'fury2h', 'clean_weave': 'clean',
             'deepFire': 'fire', 'holy_shock': 'shock', 'uw_sor_sof': 'sorSof',
             'demo_fire_brand': 'demoFire', 'demo_shadow_brand': 'demoShadow', 'aff_wrack': 'wrack'}
books = {'DPS Warrior': ['Heroic', 'Shout'], 'Prot Warrior': ['Heroic', 'Shout', 'Revenge'],
         'Hunter': ['Sting', 'Hawk'], 'Rogue': ['Backstab', 'Evis'], 'Enhancement': ['Earth'],
         'arcane': ['Missiles'], 'fire': ['Fireball', 'Missiles'], 'frost': ['Frostbolt']}


def lua(value):
    if isinstance(value, dict):
        return '{' + ','.join(f'[{lua(k)}]={lua(v)}' for k, v in value.items()) + '}'
    return json.dumps(value, ensure_ascii=False)


def profile(name, player):
    suite, settings = name.split('-Settings-')
    model = models[suite]
    cls = player['class'].removeprefix('Class')
    if cls == 'Warlock':
        model = 'Warlock'
    race, *_, apl, buffs, distance, duration = settings.split('-')
    assert player['race'] == 'Race' + race and duration == 'LongSingleTarget'
    raid = buffs == 'FullBuffs'
    # 'potions' and 'conjuredItems' are the available choices. Only the
    # selected IDs should affect the build or appear in an omission report.
    chosen = set()
    for key, value in player.get('consumables', {}).items():
        if key in ('potions', 'conjuredItems'):
            continue
        if key in ('extraIds', 'elixirIds'):
            chosen.update(value)
        elif key.endswith('Id') and value:
            chosen.add(value)
        else:
            raise ValueError(f'Unrecognized consumable setting {key} in {name}')
    consume = {item: True for item in sorted(chosen)} if chosen else False
    trees = json.loads((root / f'ui/sim/talents/trees/{cls.lower()}.json').read_text())
    talents = {t['fancyName']: int(n) for tree, ranks in zip(trees, player['talentsString'].split('-'))
               for t, n in zip(tree['talents'], ranks) if n != '0'}
    gear = {slot: f"item:{g['id']}:{g.get('enchant', 0)}:::::{g.get('randomSuffix', 0)}"
            for slot, g in zip(slots, player['equipment']['items']) if g.get('id')}
    rotation = apl.removesuffix('_book_ranks')
    if model == 'Rogue':
        variables = {v['name']: v['value'].get('const', {}).get('val') for v in player['rotation']['valueVariables']}
        rotation = ('backstab' if variables['Use Backstab'] == 'true' else
                    'configurable' if variables['Use Slice and Dice'] == 'true' else 'direct')
    else:
        rotation = rotations.get(rotation, rotation)
    c = {'class': cls.upper(), 'model': model, 'rotation': rotation, 'race': race, 'talents': talents,
         'gear': gear, 'professions': {player[key]: True for key in ('profession1', 'profession2') if player.get(key)},
         'preset': 'raid' if raid else 'self', 'consumables': consume, 'mob': 0, 'family': 0, 'areas': {}}
    if apl.endswith('_book_ranks'):
        for key in books[rotation if model == 'Mage' else model]:
            c['book' + key] = True
    if model == 'Rogue' and chosen:
        c['deadlyMain'] = player['consumables']['mhWeaponImbueId'] == 8985
    if model == 'Prot Warrior':
        c['hasBsT2'] = player['protectionWarrior']['options']['classOptions'].get('hasBsT2', False)
    if model == 'Feral Cat':
        options = player['feralCatDruid'].get('options', {})
        c['assumeBleed'] = options.get('assumeBleedActive', False)
        c['prepullClearcasting'] = options.get('prepullClearcasting', False)
    if model == 'Feral Bear':
        options = player['feralBearDruid']['options']
        c['startingRage'] = options.get('startingRage', 0)
        c['assumeBleed'] = options.get('assumeBleedActive', False)
    if model == 'Hunter':
        options = player['hunter']['options']['classOptions']
        c['hunterPet'] = options.get('petType', 'PetNone') != 'PetNone' and options.get('petUptime', 0) > 0
        if c['hunterPet']:
            c['hunterPetFamily'] = options['petType']
    if model == 'Enhancement':
        options = player['enhancementShaman']['options']['classOptions']
        c['imbue'] = options.get('imbueMh', 'None').removesuffix('Weapon')
    if model == 'Warlock':
        options = player['warlock']['options']['classOptions']
        c['demon'] = options.get('summon', 'None')
        c['sacrifice'] = options.get('sacrificedDemon', 'None')
    # Show cases with additional Go options separately, without suppressing their results.
    difference = ''
    if apl == 'arms_no_stance_dance':
        difference = 'stance dance'
    elif player.get('enableItemSwap') and player.get('itemSwap'):
        difference = 'item swap'
    return c, difference


script = ['local ns=dofile("tests/load.lua")', '''
local function compare(c)
    for slot,link in pairs(c.gear) do
        c.gear[slot]=ns.Parse(link)
        assert(ns.Items[c.gear[slot].id],link)
    end
    local s=ns.Build(c)
    local sum=0
    for i=1,500 do sum=sum+ns.Fight(s,104729*i+7919) end
    print(sum/500)
end
''']
sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
if sha != Path('tests/registry.tsv').read_text().splitlines()[0]:
    sys.exit('Use the pinned Forever checkout')
if freeze and (traces / 'revision').read_text().strip() != sha:
    sys.exit('Regenerate traces with reference.py at the pinned revision')
rows = []
tables = {'gear': {}, 'talents': {}, 'options': {}}
cases = []
for source in sorted(traces.glob('Test*-Settings-*-LongSingleTarget.request.json')):
    name = source.name.removesuffix('.request.json')
    request = json.loads(source.read_text())
    result = json.loads((traces / f'{name}.result.json').read_text())
    assert result['iterationsDone'] == request['simOptions']['iterations'] and request['encounter']['duration'] == 180
    c, difference = profile(name, request['raid']['parties'][0]['players'][0])
    if selected and c['model'] not in selected:
        continue
    value = result['raidMetrics']['dps']['avg']
    if freeze:
        assert value > 0 and result['iterationsDone'] == 500, 'Use EZSIM_ITERATIONS=500'
        # Share the many repeated loadouts and talent trees across the cases.
        gear, talents = c.pop('gear'), c.pop('talents')
        indices = []
        for key, fields in [('gear', gear), ('talents', talents), ('options', c)]:
            pool = tables[key]
            indices.append(pool.setdefault(lua(fields), len(pool) + 1))
        cases.append(f'    {{{lua(name)},{value:.6f},{",".join(map(str, indices))},{lua(difference)}}},')
    else:
        script.append(f'compare({lua(c)})')
        rows.append((name, c['model'], difference, result['iterationsDone'], value))
if freeze:
    assert len(cases) == 392, 'Review any added or removed upstream builds first'
    lines = ['-- Generated by tools/profiles.py --freeze', 'return {', f'sha="{sha}",fights=500,']
    for key, pool in tables.items():
        lines += [key + '={', *('    ' + fields + ',' for fields in pool), '},']
    lines += ['-- Request, Go DPS, gear, talents, settings, differing option', 'cases={', *cases, '},', '}']
    Path('tests/long_profiles.lua').write_text('\n'.join(lines) + '\n')
    print(f'Wrote {len(cases)} long single-target cases from {sha}')
    sys.exit(0)
values = subprocess.check_output(['lua5.1', '-'], text=True, input='\n'.join(script)).splitlines()
assert rows and len(values) == len(rows)
print('request\tmodel\tdifferent_option\tgo_fights\tgo_dps\tlua_dps\tdifference_pct')
for row, value in zip(rows, values):
    print(*row, value, f'{100 * (float(value) / row[-1] - 1):+.2f}', sep='\t')
