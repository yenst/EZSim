"""Run the pinned upstream Go test generators through a temporary Go overlay."""
import json, os, pathlib, re, subprocess, sys
root, out = [pathlib.Path(x).resolve() for x in sys.argv[1:]]
revision = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
iterations = int(os.environ.get('EZSIM_ITERATIONS', '0'))
if not 0 <= iterations < 2**31:
    sys.exit('EZSIM_ITERATIONS must be a nonnegative int32')
out.mkdir(exist_ok=True, parents=True)
source = root / 'sim/core/test_suite.go'
src = source.read_text().replace('import (', 'import (\n "google.golang.org/protobuf/encoding/protojson"', 1)
start = src.index('\n', src.index('func RunTestSuite('))
end = src.index('\n}', start)
src = src[:start] + r'''
 for _, gen := range generators {
  for i := range gen.NumTests() {
   name, _, _, req := gen.GetTest(i)
   if req == nil || !strings.HasPrefix(name,"Settings-") || !strings.HasSuffix(name,"LongSingleTarget") { continue }
   if ITERATIONS > 0 { req.SimOptions.Iterations = ITERATIONS }
   path := OUTDIR + "/" + suiteName + "-" + name
   save := func(suffix string, data []byte, err error) {
    if err != nil { t.Fatal(err) }
    if err = os.WriteFile(path+suffix,data,0600); err != nil { t.Fatal(err) }
   }
   data,err := protojson.Marshal(req)
   save(".request.json",data,err)
   result := RunRaidSim(req)
   if result.Error != nil || result.RaidMetrics == nil { t.Fatalf("%s: %v", name, result.Error) }
   data,err = protojson.Marshal(result)
   save(".result.json",data,err)
  }
 }
'''.replace('OUTDIR',json.dumps(str(out))).replace('ITERATIONS',str(iterations)) + src[end:]
overlay = out / 'overlay.json'
copy = out / 'suite.go'
copy.write_text(src.replace('"strconv"',''))
overlay.write_text(json.dumps({'Replace': {str(source):str(copy)}}))
suites = [v[0][4:] for v in json.loads(pathlib.Path('tests/references.json').read_text()).values()]
suites.extend(['Arcane', 'FFB', 'Frost'])
pattern = '^Test('+'|'.join(suites)+')$'
packages = sorted({'./'+str(p.parent.relative_to(root)) for p in (root/'sim').rglob('*_test.go')
                   if re.search(r'func Test('+'|'.join(suites)+r')\(',p.read_text())})
subprocess.run(['go','test','-tags=with_db','-vet=off','-count=1','-overlay',str(overlay),'-run',pattern,*packages],cwd=root,check=True)
(out / 'revision').write_text(revision + '\n')
