"""Generate the actual registry of set bonuses, item effects and enchants."""
import json
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1]).resolve()
db = json.loads((root / 'assets/database/db.json').read_text())
rows = {f"item {v['id']}" for v in db['items']}
rows.update(f"enchant {v['effectId']}" for v in db['enchants'])
result = subprocess.run(['go', 'run', '-tags=with_db', str(Path('tools/coverage.go').resolve())],
                        cwd=root, input='\n'.join(sorted(rows)), capture_output=True, text=True)
if result.returncode:
    sys.exit(result.stderr)
assert 'set\t143\t2' in result.stdout and 'enchant\t803' in result.stdout
sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
Path('tests/registry.tsv').write_text(sha + '\n' + result.stdout)
