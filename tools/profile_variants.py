"""Compare Hunter weapons, Rogue presets or every allowed race with pinned WoWSims traces."""
import argparse
import csv
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('root', type=Path, help='pinned WoWSims Forever checkout')
parser.add_argument('traces', type=Path, help='all500 directory from reference.py')
parser.add_argument('matrix', choices=['hunter', 'rogue', 'races'])
parser.add_argument('--out', type=Path, help='output directory (default: matrix name next to all500)')
args = parser.parse_args()
root, traces = args.root.resolve(), args.traces.resolve()
out = (args.out or traces.parent / args.matrix).resolve()
tools = Path(__file__).resolve().parent
pin = (tools.parent / 'tests/registry.tsv').read_text().splitlines()[0]
for cmd in ('git', 'go', 'lua5.1'):
    if not shutil.which(cmd):
        parser.error(f'Put {cmd} on PATH before running profile comparisons')
if not (root / 'go.mod').is_file() or subprocess.check_output(
        ['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip() != pin:
    parser.error(f'Use the Forever checkout at {pin}')
if not (traces / 'revision').is_file() or (traces / 'revision').read_text().strip() != pin:
    parser.error(f'Regenerate {traces} with reference.py at {pin}')
if out == traces or out == root or root in out.parents:
    parser.error('Choose a separate output directory outside the Forever checkout')


def race_cases():
    # Keep gear and buffs fixed, even for race-restricted drops. These
    # compare the damage engines, not the live candidate filter.
    source = (root / 'ui/sim/player/classes/capabilities_auto_gen.ts').read_text()
    choices = {cls: re.findall(r'Race\.Race(\w+)', row) for cls, row in re.findall(
        r'\[Class\.Class(\w+)\]: \[(Race\.Race[^\]]+)\]', source)}
    if len(choices) != 9:
        parser.error('Check CLASS_RACES in capabilities_auto_gen.ts')
    requests = sorted(traces.glob('Test*-Settings-*-LongSingleTarget.request.json'))
    if len(requests) != 392:
        parser.error(f'Expected 392 reference.py traces, found {len(requests)}')
    seen = {}
    for path in requests:
        request = json.loads(path.read_text())
        if request['simOptions']['iterations'] != 500:
            parser.error('Regenerate the traces with EZSIM_ITERATIONS=500')
        player = request['raid']['parties'][0]['players'][0]
        original = player['race'].removeprefix('Race')
        prefix, suffix = path.name.removesuffix('.request.json').split('-Settings-' + original + '-')
        # Upstream sometimes removes a redundant raid aura after its first
        # run. Preserve distinct requests even when their labels coincide.
        player['race'] = ''
        signatures = seen.setdefault((prefix, suffix), set())
        signature = json.dumps(request, sort_keys=True)
        if signature in signatures:
            continue
        tag = f'from{original}-' if signatures else ''
        signatures.add(signature)
        for race in choices[player['class'].removeprefix('Class')]:
            copy = json.loads(signature)
            copy['raid']['parties'][0]['players'][0]['race'] = 'Race' + race
            name = f'{prefix}-Settings-{race}-{tag}{suffix}'
            yield dict(path=str(out / name), request=copy)


def hunter_cases():
    # Match the upstream test talent strings and PetNone options. The BM case
    # uses the MM request with the Go suite's BM talents to enable Summon Hawk.
    bm = re.search(r'var DefaultBMTalents\s*=\s*"([\d-]+)"', (root / 'sim/hunter/hunter_test.go').read_text())
    if not bm:
        parser.error('Check DefaultBMTalents in sim/hunter/hunter_test.go')
    presets = {'max': 'default', 'clean': 'clean_weave', 'normal': 'normal_weave', 'melee': 'melee',
               'turret': 'turret', 'multi': 'turret_multi', 'hawks': 'turret_hawk'}
    weapons = {'solo': 0, 'fast': 18392, 'mid': 12590, 'slow': 18310, 'prebis': None}
    jobs = []
    for mode, apl in presets.items():
        for spec in (('BM',) if mode == 'hawks' else ('MM', 'SV')):
            talent = 'SV' if spec == 'SV' else 'DefaultTalents'
            for buffs in ('FullBuffs', 'NoBuffs'):
                suffix = f'{buffs}-12.0yards-LongSingleTarget'
                source = traces / f'TestHunter-Settings-Orc-prebis_weave-{talent}-Default-default-{suffix}.request.json'
                if not source.is_file():
                    parser.error(f'Missing {source}. Regenerate the Hunter traces with reference.py')
                template = source.read_text()
                for gear, off in weapons.items():
                    if mode in ('turret', 'multi', 'hawks') and gear not in ('solo', 'mid'):
                        continue
                    if gear == 'prebis' and mode != 'melee':
                        continue
                    request = json.loads(template)
                    request['simOptions']['iterations'] = 500
                    player = request['raid']['parties'][0]['players'][0]
                    if spec == 'BM':
                        player['talentsString'] = bm[1]
                    if off is not None:
                        player['equipment']['items'][14:16] = [{'id': 13036}, {'id': off} if off else {}]
                    name = f'TestHunter-Settings-Orc-{gear}-{spec}-Default-{mode}-{suffix}'
                    jobs.append(dict(path=str(out / name), apl=apl, meleeGear=off is None, request=request))
    if len(jobs) != 88:
        parser.error('Expected 88 Hunter cases. Review the rotation and weapon matrix')
    return jobs


def rogue_cases():
    directory = root / 'ui/specs/rogue/dps'
    presets = (directory / 'presets.ts').read_text()
    talents = dict(re.findall(r"export const (TALENTS_\w+) = PresetUtils.makePresetTalents\('[^']+', '([0-9-]+)'\);", presets))
    imports = dict(re.findall(r"^import (\w+) from '\./(gear_sets/[^']+)';", presets, re.M))
    gear = {key: json.loads((directory / imports[file]).read_text()) for key, file in re.findall(
        r"^export const (\w+) = PresetUtils.makePresetGear\('[^']+', (\w+),", presets, re.M)}
    builds = re.findall(r"export const PRESET_BUILD_(\w+) = PresetUtils.makePresetBuild\('[^']+', \{(.*?)\}\);", presets, re.S)
    if len(builds) != 12:
        parser.error('Review the Rogue build presets in ui/specs/rogue/dps/presets.ts')
    # Go supplies the raid and target. Compare each preset unbuffed, with
    # the Go test consumes, then with the UI consumes and weapon imbues.
    for name, body in builds:
        settings = dict(re.findall(r'(\w+): (\w+),', body))
        rotation = {'SIMPLE_ROTATION': 'configurable', 'SIMPLE_BACKSTAB_BUILD_ROTATION': 'backstab',
                    'SIMPLE_NO_SLICE_BUILD_ROTATION': 'direct'}[settings['rotation']]
        for raid in ('NoBuffs','FullBuffs','Preset'):
            for race in ('Human','Orc'):
                buffs = 'NoBuffs' if raid == 'NoBuffs' else 'FullBuffs'
                suffix = f'{buffs}-0.0yards-LongSingleTarget'
                src = traces / f'TestRogue-Settings-{race}-muti-Mutilate-Rogue-default-{suffix}.request.json'
                request = json.loads(src.read_text())
                player = request['raid']['parties'][0]['players'][0]
                player['equipment'] = gear[settings['gear']]
                player['talentsString'] = talents[settings['talents']]
                for var in player['rotation']['valueVariables']:
                    if var['name'] == 'Use Slice and Dice':
                        var['value']['const']['val'] = str(rotation != 'direct').lower()
                    if var['name'] == 'Use Backstab':
                        var['value']['const']['val'] = str(rotation == 'backstab').lower()
                if raid == 'Preset':
                    con = player['consumables']
                    con.update(flaskId=274275, elixirIds=[13452, 250335, 247755],
                               extraIds=[12460, 12451, 8412, 12217], mhImbueId=18262, ohImbueId=18262)
                    if settings['settings'] == 'DP_MH_Settings':
                        con.update(mhWeaponImbueId=8985, ohWeaponImbueId=8928)
                tag = 'live' if raid == 'Preset' else 'std'
                file = f'TestRogue-Settings-{race}-{name}-{tag}-{rotation}-{suffix}'
                yield dict(path=str(out / file), request=request)


jobs = list({'hunter': hunter_cases, 'rogue': rogue_cases, 'races': race_cases}[args.matrix]())
expected = {Path(job['path'] + '.request.json') for job in jobs}
if len(expected) != len(jobs) or not jobs:
    sys.exit('Missing or duplicated request names')
if set(out.glob('Test*-Settings-*-LongSingleTarget.request.json')) - expected:
    parser.error(f'{out} contains other reference cases. Use a clean --out directory')
out.mkdir(parents=True, exist_ok=True)
print(f'Running {len(jobs)} {args.matrix} cases at 500 fights each in {out}', flush=True)
try:
    subprocess.run(['go', 'run', '-mod=readonly', '-tags=with_db', str(tools / 'profile_variants.go')],
                   cwd=root, input=json.dumps(jobs), text=True, check=True)
    table = subprocess.check_output([sys.executable, str(tools / 'profiles.py'), root, out],
                                    cwd=tools.parent, text=True)
except subprocess.CalledProcessError as error:
    sys.exit(f'{args.matrix} comparison failed in {error.cmd[0]}. Check the diagnostic above')
(out / 'revision').write_text(pin + '\n')
(out / 'comparison.tsv').write_text(table)
rows = list(csv.DictReader(table.splitlines(), delimiter='\t'))
if len(rows) != len(jobs):
    sys.exit(f'Expected {len(jobs)} {args.matrix} results, found {len(rows)}. Inspect the traces in {out}')
errors = {r['request']: 100 * (float(r['lua_dps']) / float(r['go_dps']) - 1) for r in rows}
misses = [name for name, delta in errors.items() if abs(delta) > 5]
for name in misses:
    print(f'{name} {errors[name]:+.2f}%')
worst = max(errors, key=lambda name: abs(errors[name]))
print(f'{args.matrix} DPS within 5%: {len(rows)-len(misses)}/{len(rows)}. Worst {errors[worst]:+.2f}% ({worst})')
sys.exit(bool(misses))
