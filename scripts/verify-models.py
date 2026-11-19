#!/usr/bin/env python3
"""Validate actual exported/bundled resources, including their hashes."""
import hashlib
import json
import pathlib
import sys
root = pathlib.Path(sys.argv[1])
manifest = json.loads((root / 'bundle.json').read_text())
assert {'en', 'es'} <= set(manifest['languages']), 'Model must support English and Spanish'
assert manifest['voices'], 'No exported voices'
assert list(root.glob('*.mlpackage')), 'Missing opaque Core ML packages'
for entry in manifest['files']:
    file = root / entry['path']
    assert file.is_relative_to(root) and '..' not in pathlib.Path(entry['path']).parts
    assert file.stat().st_size == entry['size'], f'Size mismatch: {file}'
    assert hashlib.sha256(file.read_bytes()).hexdigest() == entry['sha256'], f'Hash mismatch: {file}'
print(f"Verified {len(manifest['files'])} files; languages={manifest['languages']}; voices={len(manifest['voices'])}")
