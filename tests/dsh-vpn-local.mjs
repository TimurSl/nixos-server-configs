import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { runInNewContext } from 'node:vm'

const root = process.argv[2]
assert.ok(root, 'usage: node dsh-vpn-local.mjs <dsh-package>')
const dir = join(root, 'libexec/dsh/packages/client/connection/lib')
for (const file of ['index.js', 'client.js', 'types/loopback-hostname.js']) {
  const source = readFileSync(join(dir, file), 'utf8')
  const functionSource = source.match(/function isLoopbackHostname\(hostname\) \{[\s\S]*?\n\s*\}/)?.[0]
  assert.ok(functionSource, `${file}: expected emitted loopback predicate`)
  const predicate = runInNewContext(`(${functionSource})`)
  for (const host of ['127.0.0.1', 'localhost', '[::1]', '10.77.0.1', '10.77.0.3']) {
    assert.equal(predicate(host), true, `${file}: allow ${host}`)
  }
  for (const host of ['10.77.0.2', '10.77.0.4', '192.168.1.1', 'evil.example', '10.77.0.3.evil.example']) {
    assert.equal(predicate(host), false, `${file}: deny ${host}`)
  }
}
const { isTrustedApiRequest } = await import(pathToFileURL(join(dir, 'types/api-request-trust.js')))
for (const host of ['10.77.0.1:3080', '10.77.0.3:3080']) {
  assert.equal(isTrustedApiRequest({ headers: { host, origin: `http://${host}` } }, []), true)
  assert.equal(isTrustedApiRequest({ headers: { host, origin: 'http://evil.example' } }, []), false)
  assert.equal(isTrustedApiRequest({ headers: { host, origin: 'null' } }, []), false)
  assert.equal(isTrustedApiRequest({ headers: { host, 'sec-fetch-site': 'cross-site' } }, []), false)
}
assert.equal(isTrustedApiRequest({ headers: { host: '10.77.0.2:3080' } }, []), false)
console.log('VPN local-equivalent: host bundle, browser bundle, RPC trust and cross-origin rejection passed')
