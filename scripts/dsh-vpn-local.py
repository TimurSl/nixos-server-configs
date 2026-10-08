"""Grant the pinned runtime local UI behavior and exact private-WG session entry.

Run on a writable package copy only. The Nginx edge MUST admit exact /32 peers,
reject unexpected Host/Origin, and overwrite every forwarding identity header.
A loopback socket is trusted as that proxy only with the complete fixed header
contract. Local processes can impersonate the proxy; they are already within
this application's local operator trust boundary. External sockets and bare VPN
hostnames never authenticate. RPC, Fetch routes, upgrades and plugin admission
still require the upstream signed authority-bound cookie and same-origin fence.
"""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
base = sys.argv[2]
pending = {}


def replace_once(text, old, new, path):
    """Accept exactly the pinned shape or our exact idempotent replacement."""
    if new in text:
        if text.count(new) != 1 or text.count(old) != 1:
            raise RuntimeError(f'{path}: inconsistent existing session patch')
        return text
    if text.count(old) != 1:
        raise RuntimeError(f'{path}: unexpected browser-auth shape')
    return text.replace(old, new, 1)


marker = '/* dsh-private-wg-local */'
needle = 'function isLoopbackHostname(hostname) {'
grant = '\n    ' + marker + '\n    if (hostname === "10.77.0.1" || hostname === "10.77.0.3") return true;'
connection = root / 'libexec/dsh/packages/client/connection/lib'
for relative in ['index.js', 'client.js', 'types/loopback-hostname.js']:
    path = connection / relative
    text = path.read_text()
    if text.count(needle) != 1:
        raise RuntimeError(f'{path}: unexpected loopback predicate count')
    if marker not in text:
        text = text.replace(needle, needle + grant, 1)
    elif text.count(marker) != 1 or needle + grant not in text:
        raise RuntimeError(f'{path}: inconsistent existing VPN patch')
    pending[path] = text

# Applied to BOTH the bundled host and the emitted leaf consumed by imports.
# The browser bundle has no BrowserAuth and receives no authentication bypass.
helper = '''/* dsh-private-wg-session-v1 */
function dshPrivateWgAuthority(request) {
    const authority = requestAuthority(request.headers);
    if (authority === undefined) return false;
    try {
        const hostname = new URL(`http://${authority}`).hostname;
        return hostname === "10.77.0.1" || hostname === "10.77.0.3";
    } catch { return false; }
}
function dshPrivateWgProxy(request) {
    const remote = request.socket?.remoteAddress;
    if (remote !== "127.0.0.1" && remote !== "::1" && remote !== "::ffff:127.0.0.1") return false;
    const headers = request.headers;
    const authority = "10.77.0.1:3080";
    if (header(headers, "host") !== authority
        || header(headers, "x-forwarded-host") !== authority
        || header(headers, "x-forwarded-proto") !== "http") return false;
    const peer = header(headers, "x-forwarded-for");
    if ((peer !== "10.77.0.1" && peer !== "10.77.0.3")
        || header(headers, "x-real-ip") !== peer) return false;
    // Node keeps first Host/Origin values; inspect raw headers before accepting
    // any duplicate security field. Required array/coalesced values fail above.
    const securityHeaders = new Set(["host", "origin", "sec-fetch-site",
        "x-forwarded-host", "x-forwarded-proto", "x-forwarded-for", "x-real-ip"]);
    if (request.rawHeaders !== undefined) {
        if (!Array.isArray(request.rawHeaders) || request.rawHeaders.length % 2 !== 0) return false;
        const seen = new Set();
        for (let index = 0; index < request.rawHeaders.length; index += 2) {
            const name = request.rawHeaders[index];
            if (typeof name !== "string") return false;
            const lower = name.toLowerCase();
            if (!securityHeaders.has(lower)) continue;
            if (seen.has(lower)) return false;
            seen.add(lower);
        }
    }
    const optional = name => headers instanceof Headers ? headers.get(name) ?? undefined : headers[name];
    const origin = optional("origin");
    if (origin !== undefined && origin !== "http://" + authority) return false;
    const site = optional("sec-fetch-site");
    return site === undefined || site === "same-origin" || site === "none";
}
'''
for relative in ['index.js', 'types/browser-auth.js']:
    path = connection / relative
    text = pending.get(path, path.read_text())
    bundled = relative == 'index.js'
    declaration = 'var BrowserAuth = class BrowserAuth {' if bundled else 'export class BrowserAuth {'
    text = replace_once(text, declaration, helper + declaration, path)
    indent = '\t\t' if bundled else '        '
    authorize = '\tauthorizeIndex(req, res) {' if bundled else '    authorizeIndex(req, res) {'
    guard = '''
        if (dshPrivateWgAuthority(req) && !dshPrivateWgProxy(req)) {
            res.writeHead(403, { "cache-control": "no-store" });
            res.end(req.method === "HEAD" ? undefined : "forbidden");
            return false;
        }'''
    text = replace_once(text, authorize, authorize + guard, path)
    tokens = indent + 'const tokens = url.searchParams.getAll(TOKEN_QUERY);'
    automatic = '\n' + indent + 'const privateEntry = req.method === "GET" && req.url === "/" && tokens.length === 0 && dshPrivateWgProxy(req) && !this.isAuthenticated(req);'
    text = replace_once(text, tokens, tokens + automatic, path)
    branch = indent + 'if (tokens.length > 0) {'
    text = text.replace(branch, indent + 'if (tokens.length > 0 || privateEntry) {', 1) if branch in text else text
    condition = ('req.method === "GET" && url.pathname === "/" && tokens.length === 1 && authority !== void 0 && tokenMatches(tokens.join(""), this.launchToken)' if bundled else "req.method === 'GET' && url.pathname === '/' && tokens.length === 1\n                && authority !== undefined && tokenMatches(tokens.join(''), this.launchToken)")
    widened = '(' + condition + ') || privateEntry'
    if widened not in text:
        if text.count(condition) != 1:
            raise RuntimeError(f'{path}: unexpected token-exchange condition')
        text = text.replace(condition, widened, 1)
    elif text.count(widened) != 1:
        raise RuntimeError(f'{path}: inconsistent token-exchange condition')
    authenticated = '\tisAuthenticated(request) {' if bundled else '    isAuthenticated(request) {'
    text = replace_once(text, authenticated, authenticated + '\n        if (dshPrivateWgAuthority(request) && !dshPrivateWgProxy(request)) return false;', path)
    if text.count('/* dsh-private-wg-session-v1 */') != 1 or text.count('if (tokens.length > 0 || privateEntry) {') != 1:
        raise RuntimeError(f'{path}: incomplete session patch')
    pending[path] = text

launcher = root / 'bin/dsh'
text = launcher.read_text()
old_runtime = base + '/libexec/dsh'
new_runtime = str(root) + '/libexec/dsh'
if old_runtime not in text and new_runtime not in text:
    raise RuntimeError(f'{launcher}: missing expected runtime path')
pending[launcher] = text.replace(old_runtime, new_runtime)
# Validate all files before modifying any, including reapplication checks.
for path, text in pending.items():
    if path.read_text() != text:
        path.write_text(text)
print('Patched local UI predicates, exact WG session bootstrap and runtime launcher')
