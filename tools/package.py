"""Validate the manifest and package only distributable addon files."""
from pathlib import Path
import subprocess
from xml.etree import ElementTree
from zipfile import ZipFile, ZIP_DEFLATED

toc = Path('EZSim.toc').read_text().splitlines()
version = next(s.split()[-1] for s in toc if s.startswith('## Version:'))
files = [s for s in toc if s and not s.startswith('#')]
scripts = []
for manifest in files:
    if manifest.endswith('.xml'):
        scripts.extend(node.attrib['file'].replace('\\','/') for node in ElementTree.parse(manifest).findall('.//{*}Script'))
files.extend(scripts)
for file in files:
    if file.endswith('.xml'):
        continue
    subprocess.run(['luac5.1','-p',file],check=True)
ElementTree.parse('Bindings.xml')
Path('dist').mkdir(exist_ok=True)
output = Path(f'dist/EZSim-{version}.zip')
with ZipFile(output,'w',ZIP_DEFLATED) as z:
    for asset in sorted(Path('Media').glob('*.tga')):
        z.write(asset, 'EZSim/'+str(asset))
    for name in ['EZSim.toc','Bindings.xml','LICENSE-WoWSims',*files]:
        z.write(name,'EZSim/'+name)
with ZipFile(output) as z:
    assert z.testzip() is None
print(output)
