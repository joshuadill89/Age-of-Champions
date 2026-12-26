"""Resolves a merge conflict in the DEFAULT_SCENARIOS line of scripts/qa/QARunner.gd: keeps the scenarios of both sides,
with monkey last. Run it from the repo root, then check the file and git add it. Other conflicts are left to you."""
import re,sys
f='scripts/qa/QARunner.gd'; s=open(f).read()
m=re.search(r'<<<<<<< [^\n]*\n(const DEFAULT_SCENARIOS[^\n]*)\n=======\n(const DEFAULT_SCENARIOS[^\n]*)\n>>>>>>> [^\n]*\n',s)
if not m: sys.exit('no conflict in DEFAULT_SCENARIOS')
a=re.findall(r'"([^"]+)"',m[1]); b=re.findall(r'"([^"]+)"',m[2])
out=list(b)
for i,x in enumerate(a):
    if x not in out: out.insert(out.index(a[i-1])+1,x)
out.remove('monkey'); out.append('monkey')
assert set(out)==set(a)|set(b) and len(out)==len(set(out))
s=s[:m.start()]+'const DEFAULT_SCENARIOS := ['+', '.join('"%s"'%x for x in out)+']\n'+s[m.end():]
if '<<<<<<<' in s: print('other conflicts are left in the file')
open(f,'w').write(s); print(len(a),len(b),len(out),[x for x in a if x not in b])
