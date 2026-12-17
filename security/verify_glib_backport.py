# SPDX-License-Identifier: Apache-2.0
import sys
import tomllib
import hashlib, json
from pathlib import Path
root = Path(__file__).resolve().parents[1]
binding = json.loads((root / 'security/glib-provenance.json').read_text())
payload = root / 'vendor/glib'
assert {p.relative_to(payload).as_posix() for p in payload.rglob('*') if p.is_file()} == set(binding['payloadSha256']), 'payload inventory'
for name, expected in binding['payloadSha256'].items():
    assert hashlib.sha256((payload / name).read_bytes()).hexdigest() == expected, name
if 'localHardening' in binding:
    delta = binding['localHardening']
    assert hashlib.sha256((root / delta['patch']).read_bytes()).hexdigest() == delta['patchSha256'], 'local source delta receipt'
source = (payload / 'src/variant_iter.rs').read_text()
assert 'let mut p: *mut libc::c_char' in source and '                &mut p,' in source
assert binding['version'] == '0.18.5'
manifest = tomllib.loads((root / 'src-tauri/Cargo.toml').read_text())
assert (root / 'src-tauri' / manifest['patch']['crates-io']['glib']['path']).resolve() == payload.resolve(), 'rollback patch must reference this source'
# The original payload remains independently tested and available for rollback.
lock = tomllib.loads((root / 'security/glib-regression/Cargo.lock').read_text())
def runtime_identity(path):
    graph = tomllib.loads((root / path).read_text())
    [runtime] = [p for p in graph['package'] if p['name'] == 'glib']
    assert runtime['source'] == 'registry+https://github.com/rust-lang/crates.io-index'
    assert runtime['version'] == '0.22.11'
    assert runtime['checksum'] == 'c9c4cbf1972a07741ae5ce9b23a582a90efc69745fc713f8b037b8d962f604da'
    return runtime['checksum']

assert runtime_identity('src-tauri/Cargo.lock') == runtime_identity('security/glib-runtime/Cargo.lock')
packages = [p for p in lock['package'] if p['name'] == 'glib']
assert len(packages) == 1 and packages[0]['version'] == '0.18.5'
assert 'source' not in packages[0] and 'checksum' not in packages[0], 'local path package identity'
inventory = json.loads((root / 'licenses/rust-build-inventory.json').read_text())
notices = [p for p in inventory if p['name'] == 'glib']
assert len(notices) == 1 and notices[0]['license'] == 'MIT'
assert notices[0]['source'] == 'registry+https://github.com/rust-lang/crates.io-index'
assert notices[0]['version'] == '0.22.11' and set(notices[0]['texts']) == {'COPYRIGHT', 'LICENSE'}
notices = json.loads((root / 'licenses/glib-backport-inventory.json').read_text())
assert len(notices) == 1 and notices[0]['name'] == 'glib'
assert notices[0]['source'] is None and notices[0]['license'] == 'MIT'
assert notices[0]['version'] == '0.18.5' and set(notices[0]['texts']) == {'COPYRIGHT', 'LICENSE'}
sys.stdout.write('Verified GTK3-compatible GLib source backport: ' + binding['upstreamFix'] + '\n')
