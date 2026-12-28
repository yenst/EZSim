"""Compare unbuffed damage sources with result files produced by reference.py."""
import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

root, traces = map(Path, sys.argv[1:])
sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
if sha != Path('tests/registry.tsv').read_text().splitlines()[0]:
    sys.exit('Use the pinned Forever checkout')
spells = (root / 'sim/core/spelldata/spells_auto_gen.go').read_text()
names = dict(re.findall(r'\{ID: (\d+), Name: "([^"]+)"', spells))
lua = defaultdict(Counter)
for line in subprocess.check_output(['lua5.1', 'tools/sources.lua'], text=True).splitlines():
    model, source, value = line.split('\t')
    lua[model][source] += float(value)

# Match explicit IDs when the combat log uses a different name. Preserve
# separate rows for effects folded into another ability by the Lua model.
aliases = {412609: 'Deep Wounds', 20424: 'Command', 25713: 'Righteousness',
           1235827: 'Lacerate bleed', 439440: 'Windfury'}
print('model\tsource\tlua_dps\tgo_dps\tdifference')


def boss_damage(action):
    # These inputs have a single target with unit index zero. Explosives and
    # runes also log damage to the player. Go excludes it from player DPS.
    return sum(t.get('damage', 0) for t in action['targets'] if not t.get('unitIndex', 0))


for model, (suite, key) in json.loads(Path('tests/references.json').read_text()).items():
    path, = traces.glob(f'{suite}-Settings-{key}-NoBuffs-*.result.json')
    result = json.loads(path.read_text())
    seconds = result['iterationsDone'] * result['avgIterationDuration']
    player = result['raidMetrics']['parties'][0]['players'][0]
    go = Counter()
    for action in player['actions']:
        damage = boss_damage(action)
        if not damage:
            continue
        key = action['id']
        sid = key.get('spellId')
        name = aliases.get(sid) or names.get(str(sid)) or str(key)
        if key.get('otherId') == 'OtherActionAttack':
            main = 'Melee' if model == 'Hunter' else 'White'
            name = {14: main, 15: 'Off hand', 1326084: 'Reckoning'}.get(key.get('tag'), name)
        elif key.get('otherId') == 'OtherActionShoot':
            name = 'Auto Shot'
        go[name] += damage / seconds
    for pet in player.get('pets', []):
        for action in pet['actions']:
            damage = boss_damage(action)
            if damage:
                name = {11780: 'Lash of Pain', 11763: 'Firebolt', 1293697: 'Demonic Brand',
                        1293698: 'Demonic Brand'}.get(action['id'].get('spellId'), pet['name'])
                go[name] += damage / seconds
    if model == 'Retribution':
        for name in ('Judgement of Command', 'Judgement of Righteousness'):
            go['Judgement'] += go.pop(name, 0)
    if model == 'Protection':
        # The extra cast is an independent action in Lua. Go logs both
        # the ordinary and Swift Judgement damage against spell 20414.
        lua[model]['Judgement of Fury'] += lua[model].pop('Swift Judgement', 0)
    if not go or not lua[model]:
        sys.exit(f'Missing sources for {model}')
    for name in sorted(set(go) | set(lua[model])):
        actual, expected = lua[model][name], go[name]
        print(model, name, f'{actual:.2f}', f'{expected:.2f}', f'{actual-expected:+.2f}', sep='\t')
