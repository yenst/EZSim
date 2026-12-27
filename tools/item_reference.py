"""Rebuild the targeted weapon and trinket comparisons after reference.py."""
import json
import subprocess
import sys
from pathlib import Path

root, traces = (Path(arg).resolve() for arg in sys.argv[1:])
sources = json.loads(Path('tests/references.json').read_text())
sources['Holy Shock'] = ('TestRetribution', 'Human-holy_shock-HolyShock-holy_shock')
slots = {13: 13, 16: 15, 17: 16}  # Addon slot to one-based WoWSims slot
cases = {}


def compare(model, slot, item, *mobs):
    suite, key = sources[model]
    source, = traces.glob(f'{suite}-Settings-{key}-NoBuffs-*.request.json')
    request = json.loads(source.read_text())
    player = request['raid']['parties'][0]['players'][0]
    if model == 'Holy Shock':
        player.pop('itemSwap', None)
        player['enableItemSwap'] = False
    for index in ((16, 17) if slot == 'both' else (slot,)):
        player['equipment']['items'][slots[index] - 1] = {'id': item}
    request['simOptions']['iterations'] = 1000
    for mob in mobs:
        request['encounter']['targets'][0]['mobType'] = mob
        path = traces / f'item-{model}-{slot}-{item}-{mob}.json'
        path.write_text(json.dumps(request))
        cases[model, slot, item, mob] = path


for model in ('DPS Warrior', 'Prot Warrior', 'Rogue', 'Protection', 'Retribution', 'Holy Shock', 'Hunter'):
    compare(model, 16, 1728, 0)  # Teebu's Blazing Longsword
    compare(model, 16, 276786, 0, 2)  # Quel'Shalla, regular and Demon
compare('DPS Warrior', 17, 276786, 0, 2)
for model in ('DPS Warrior', 'Rogue'):
    compare(model, 'both', 276786, 0, 2)  # Two hands refresh one aura
for model in ('DPS Warrior', 'Rogue', 'Protection', 'Retribution', 'Holy Shock', 'Hunter',
              'Mage', 'Feral Cat', 'Feral Bear', 'Enhancement'):
    compare(model, 13, 280573, 0, 2)  # Right Tusk, including a spell-only control
for model in ('Balance', 'Feral Cat', 'Feral Bear', 'DPS Priest', 'Elemental', 'Enhancement',
              'Protection', 'Retribution', 'Holy Shock', 'DPS Warrior'):
    compare(model, 16, 278551, 0)  # Matron's Call
compare('Retribution', 16, 284072, 0, 8)  # Scarlet Judge's Mace, regular and Undead

values = subprocess.check_output(
    ['go', 'run', '-tags=with_db', str(Path('tools/swaps.go').resolve())],
    input=''.join(f'{path}\n' for path in cases.values()), cwd=root, text=True).splitlines()
assert len(values) == len(cases) and all(float(value) > 0 for value in values)
sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
rows = ['\t'.join(map(str, (*case, value))) for case, value in zip(cases, values)]
Path('tests/item_reference.tsv').write_text(sha + '\n' + '\n'.join(rows) + '\n')
