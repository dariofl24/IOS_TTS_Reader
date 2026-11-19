#!/usr/bin/env python3
"""Fetch public English/Spanish voices; no account token is needed or read."""
import concurrent.futures
import json
import pathlib
import struct
import urllib.parse
import urllib.request
ROOT = pathlib.Path(__file__).resolve().parent.parent
repo = 'gradium/phonon-voices'
def fetch(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()
revision = '0ee17205f254b5abc43b266c8a0f215565c352f7'
base = f'https://huggingface.co/{repo}/resolve/{revision}/'
voices = [json.loads(line) for line in fetch(base+'voices.jsonl').decode().splitlines() if line.strip()]
voices = [voice for voice in voices if voice['language'] in ('en', 'es')]
directory = ROOT/'.voice-input'
directory.mkdir(exist_ok=True)
def download(voice):
    data = fetch(base + urllib.parse.quote(voice['filename'], safe='/'))
    size = struct.unpack('<Q', data[:8])[0]
    header = json.loads(data[8:8+size])
    assert header.get('__metadata__', {}).get('sig') == 'ba7a5a45', f"Incompatible voice {voice['name']}"
    path = directory/(voice['name']+'.safetensors')
    path.write_bytes(data)
    return voice['name']
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as executor:
    for name in executor.map(download, voices): print('Downloaded', name, flush=True)
(ROOT/'docs/VOICE_PROVENANCE.json').write_text(json.dumps({'repo':repo,'revision':revision,'voices':voices}, indent=2, ensure_ascii=False)+'\n')
(ROOT/'PhononReader/VoiceCatalog.json').write_text(json.dumps([{key: v[key] for key in ('name', 'language', 'locale', 'gender')} for v in voices], indent=2, ensure_ascii=False)+'\n')
print(f'Prepared {len(voices)} compatible English/Spanish voices at {revision}')
