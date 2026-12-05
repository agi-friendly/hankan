"""Reject implicit writes to checked-in fixtures or arbitrary existing directories."""
import os,tempfile
from pathlib import Path

def output_root():
    root=Path(os.environ['HANKAN_FIXTURE_OUTPUT']).resolve()
    repo=Path(__file__).resolve().parents[2]
    if root==repo or repo in root.parents:
        raise RuntimeError('Generation inside the repository is forbidden')
    if not root.is_relative_to(Path(tempfile.gettempdir()).resolve()):
        raise RuntimeError('Generation requires a system temporary directory')
    marker=root/'.hankan-fixture-generation'
    if not marker.is_file() or marker.read_text()!='new synthetic fixture generation\n':
        raise RuntimeError('Use generate.py to create a new generation directory')
    return root
