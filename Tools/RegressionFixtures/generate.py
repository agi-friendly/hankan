#!/usr/bin/env python3
"""Generate a candidate in a NEW temporary directory, never update committed v1."""
import os,subprocess,sys,tempfile,shutil
from pathlib import Path
TOOLS=Path(__file__).resolve().parent
REPO=TOOLS.parents[1]
root=Path(tempfile.mkdtemp(prefix='hankan-fixtures-'))
(root/'.hankan-fixture-generation').write_text('new synthetic fixture generation\n')
for name in ['images','expectations','tools']:(root/name).mkdir()
env=dict(os.environ,HANKAN_FIXTURE_OUTPUT=str(root),PYTHONDONTWRITEBYTECODE='1')
def run(*args):subprocess.run(args,env=env,check=True)
run(sys.executable,str(TOOLS/'make_cases.py'))
run('xcrun','swiftc','-module-cache-path',str(root/'module-cache'),str(TOOLS/'render.swift'),'-o',str(root/'renderer'))
run(str(root/'renderer'),str(root))
run(sys.executable,str(TOOLS/'make_protocol.py'))
run(sys.executable,str(TOOLS/'make_metadata.py'))
source=REPO/'Tests/Fixtures/TranslationRegression/v1'
for name in ['README.md','LICENSE']:shutil.copyfile(source/name,root/name)
run(sys.executable,str(TOOLS/'verify.py'),str(root))
print('Candidate directory:',root)
print('No checked-in fixtures were overwritten. Review before adopting a new version.')
