"""Grant exact VPN hosts local UI/RPC behavior in the pinned emitted runtime.

Run only on a writable package copy, never the live Nix store. Fail on changed
upstream output; a second run leaves the same bytes. The WG edge must enforce
source addresses, exact Host, and same-origin checks separately.
"""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
base = sys.argv[2]
marker = '/* dsh-private-wg-local */'
needle = 'function isLoopbackHostname(hostname) {'
grant = '\n    ' + marker + '\n    if (hostname === "10.77.0.1" || hostname === "10.77.0.3") return true;'
for relative in ['index.js', 'client.js', 'types/loopback-hostname.js']:
    path = root / 'libexec/dsh/packages/client/connection/lib' / relative
    text = path.read_text()
    if text.count(needle) != 1:
        raise RuntimeError(f'{path}: unexpected loopback predicate count')
    if marker not in text:
        path.write_text(text.replace(needle, needle + grant, 1))
    elif text.count(marker) != 1 or needle + grant not in text:
        raise RuntimeError(f'{path}: inconsistent existing VPN patch')
launcher = root / 'bin/dsh'
text = launcher.read_text()
launcher.write_text(text.replace(base + '/libexec/dsh', str(root) + '/libexec/dsh'))
print('Patched host, client, leaf predicate and runtime launcher')
