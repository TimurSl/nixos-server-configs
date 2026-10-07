import assert from 'node:assert/strict'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { createRequire } from 'node:module'
import { createServer, request as httpRequest } from 'node:http'
import { runInNewContext } from 'node:vm'

const [pluginPath, runtime] = process.argv.slice(2)
assert.ok(pluginPath && runtime, 'usage: node dsh-subscriptions-compat.mjs <plugin> <runtime>')
assert.ok(process.env.TMPDIR, 'TMPDIR must name an ephemeral writable directory')
const home = mkdtempSync(join(process.env.TMPDIR, 'subscriptions-compat.'))
const previousHome = process.env.DSH_HOME
process.env.DSH_HOME = join(home, 'home')
mkdirSync(process.env.DSH_HOME, { recursive: true })
const originalFetch = globalThis.fetch
let outboundRequests = 0
// A configured CLI version avoids the npm-version discovery path. No provider
// credentials are supplied; any other outbound fetch is an integration failure.
globalThis.fetch = async () => {
  outboundRequests++
  throw new Error('subscriptions compatibility test forbids outbound network')
}
let ctx
let server
let restoreDispatcher
try {
  cpSync(pluginPath, join(home, 'plugin'), { recursive: true })
  mkdirSync(join(home, 'plugin/node_modules'), { recursive: true })
  rmSync(join(home, 'plugin/node_modules/@deepseek-ai'), { recursive: true, force: true })
  symlinkSync(join(runtime, 'libexec/dsh/node_modules/@deepseek-ai'), join(home, 'plugin/node_modules/@deepseek-ai'))
  const requireRuntime = createRequire(join(runtime, 'libexec/dsh/package.json'))
  const importRuntime = id => import(pathToFileURL(requireRuntime.resolve(id)))
  const { Context } = await importRuntime('@deepseek-ai/cordis')
  const connection = await importRuntime('@deepseek-ai/dsh-client-connection')
  const { CredentialProvider, credentialKey } = await importRuntime('@deepseek-ai/dsh-credentials')
  const { LlmRuntime } = await importRuntime('@deepseek-ai/dsh-llm')
  const requirePlugin = createRequire(join(home, 'plugin/package.json'))
  const { MockAgent, getGlobalDispatcher, setGlobalDispatcher } = await import(pathToFileURL(requirePlugin.resolve('undici')))
  const originalDispatcher = getGlobalDispatcher()
  class OfflineAgent extends MockAgent {
    dispatch(options, handler) {
      outboundRequests++
      return super.dispatch(options, handler)
    }
  }
  const offlineAgent = new OfflineAgent()
  offlineAgent.disableNetConnect()
  setGlobalDispatcher(offlineAgent)
  restoreDispatcher = async () => { setGlobalDispatcher(originalDispatcher); await offlineAgent.close() }
  const plugin = await import(pathToFileURL(join(home, 'plugin/lib/index.js')))
  assert.equal(plugin.name, 'dsh-plugin-subscriptions')
  assert.equal(JSON.parse(readFileSync(join(pluginPath, 'package.json'), 'utf8')).version, '0.9.7')
  assert.equal(JSON.parse(readFileSync(requireRuntime.resolve('@deepseek-ai/dsh-client-connection/package.json'), 'utf8')).version, '0.2.1-alpha.1')
  const manifest = JSON.parse(readFileSync(join(pluginPath, 'package.json'), 'utf8'))
  for (const dependency of manifest.dsh.client.inject) assert.ok(requireRuntime.resolve(dependency))
  let definition
  runInNewContext(readFileSync(join(pluginPath, 'lib/client.js'), 'utf8'), {
    window: { __ModuleLoader__: { load: value => { definition = value } } },
  })
  assert.equal(definition.id, plugin.name)
  const requireLibraries = createRequire(join(runtime, 'libexec/dsh/node_modules/.pnpm/node_modules/probe.js'))
  // UI components are module-table imports, not host entrypoints. Evaluating
  // the closure factory checks packaging; the HTTP/LLM checks below use real
  // runtime services rather than placeholder transport or adapter registries.
  const browser = definition.factory(id => id.startsWith('@deepseek-ai/') ? {} : requireLibraries(id))
  assert.equal(typeof browser.apply, 'function')

  // Current CredentialProvider lifecycle plus its serialized record contract.
  // BrowserAuth itself generates the secret, only in memory in this fixture.
  class EphemeralCredentials extends CredentialProvider {
    records = new Map()
    queue = Promise.resolve()
    async resolve() { return undefined }
    async describe() { return { configured: false, writable: false } }
    async set() { throw new Error('fixture has no provider credentials') }
    async unset() {}
    async readRecord(key) { return structuredClone(this.records.get(key)) }
    async describeRecord(key) {
      const record = this.records.get(key)
      return { configured: record !== undefined, writable: true, ...(record ? { kind: record.kind } : {}) }
    }
    async listRecords() { return [...this.records].map(([key, record]) => ({ key, kind: record.kind })) }
    modifyRecord(key, mutate) {
      const write = this.queue.then(async () => {
        const next = await mutate(await this.readRecord(key))
        if (next !== undefined) this.records.set(key, structuredClone(next))
        return this.readRecord(key)
      })
      this.queue = write.then(() => {}, () => {})
      return write
    }
    async deleteRecord(key) { await this.queue; this.records.delete(key) }
  }
  ctx = new Context()
  const routes = []
  ctx.provide('webServer', { register: route => { routes.push(route); return () => {} } })
  ctx.plugin(EphemeralCredentials)
  ctx.plugin(LlmRuntime)
  ctx.plugin(connection, { trustedHosts: ['10.77.0.1:3080'] })
  ctx.plugin(plugin, { providers: ['codex'], codexClientVersion: '0.0.0-compat', pool: { enabled: false } })
  // Wait for async credential initialization and optional injection, with a
  // bounded deadline instead of assuming a fixed sleep establishes readiness.
  const deadline = Date.now() + 5000
  while (!routes.some(route => route.path === '/api') || !ctx.get('llm')?.listProviders().some(provider => provider.id === 'codex')) {
    assert.ok(Date.now() < deadline, 'Connection and subscription adapter must activate')
    await new Promise(resolve => setTimeout(resolve, 10))
  }
  const route = routes.find(candidate => candidate.path === '/api')
  assert.equal(route.kind, 'prefix')
  const hostConnection = ctx.get('connection')
  assert.equal(typeof hostConnection.fetch.register, 'function', 'new exact Fetch registry is used, not rc8 interceptor')
  const records = await ctx.get('credentials').listRecords()
  assert.deepEqual(records, [{ key: credentialKey('client-connection', 'browser-session'), kind: 'grant' }])
  assert.deepEqual(ctx.get('llm').listProviders(), [{ id: 'codex', name: 'ChatGPT (Codex)' }])
  assert.deepEqual(await ctx.get('llm').listModels('codex'), [], 'no subscription credentials means no usable models')

  server = createServer((req, res) => {
    if (new URL(req.url, 'http://fixture.invalid').pathname === '/') {
      if (hostConnection.authorizeIndex(req, res)) { res.writeHead(200); res.end('authenticated fixture index') }
      return
    }
    route.handler(req, res).catch(() => { res.writeHead(500); res.end('fixture handler failed') })
  })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  const http = (path, { host = '10.77.0.1:3080', origin = `http://${host}`, cookie, method = 'POST', body, headers = {} } = {}) =>
    new Promise((resolve, reject) => {
      const req = httpRequest({ hostname: '127.0.0.1', port: server.address().port, path, method, headers: {
        host, ...(origin === null ? {} : { origin }), ...(cookie ? { cookie } : {}),
        'content-type': 'application/json', ...headers,
      } }, res => {
        const chunks = []
        res.on('data', chunk => chunks.push(chunk))
        res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, text: Buffer.concat(chunks).toString('utf8') }))
        res.on('error', reject)
      })
      req.on('error', reject)
      req.end(body === undefined ? undefined : JSON.stringify(body))
    })
  const envelope = (endpoint, payload = {}) => ({ type: 'client-request', rpcId: 'compat', method: `subscriptions-auth.${endpoint}`, payload })
  const statusPath = '/api/subscriptions-auth.status'
  for (const host of ['127.0.0.1:3080', '10.77.0.1:3080']) {
    assert.equal((await http(statusPath, { host, body: envelope('status') })).status, 401, 'trusted authority is not authentication')
    assert.equal((await http('/', { host, method: 'GET', origin: null })).status, 401)
  }
  assert.equal((await http('/?token=invalid', { method: 'GET', origin: null })).status, 401)
  const bootstrap = async host => {
    // Never print this URL or cookie (even when an assertion fails).
    const launch = new URL(hostConnection.authenticatedUrl(`http://${host}/`))
    const response = await http(launch.pathname + launch.search, { host, method: 'GET', origin: null })
    assert.equal(response.status, 303, 'launch token must exchange for a signed browser cookie')
    assert.equal(response.headers.location, './')
    assert.equal(response.headers['cache-control'], 'no-store')
    assert.equal(response.headers['referrer-policy'], 'no-referrer')
    const setCookie = response.headers['set-cookie']?.[0]
    assert.ok(typeof setCookie === 'string', 'bootstrap must mint cookie')
    assert.ok(setCookie.includes('HttpOnly') && setCookie.includes('SameSite=Strict') && setCookie.includes('Path=/'), 'cookie retains security attributes')
    return setCookie.split(';', 1)[0]
  }
  const vpnCookie = await bootstrap('10.77.0.1:3080')
  const loopbackCookie = await bootstrap('127.0.0.1:3080')
  for (const [host, cookie] of [['10.77.0.1:3080', vpnCookie], ['127.0.0.1:3080', loopbackCookie]]) {
    assert.equal((await http('/', { host, cookie, method: 'GET', origin: null })).status, 200)
    const response = await http(statusPath, { host, cookie, body: envelope('status') })
    assert.equal(response.status, 200)
    const body = JSON.parse(response.text)
    assert.equal(body.type, 'server-response')
    assert.equal(body.rpcId, 'compat')
    assert.equal(body.result.ok, true)
    assert.deepEqual(Object.keys(body.result.value.providers).sort(), ['antigravity', 'claude', 'codex', 'copilot', 'grok'])
    for (const provider of Object.values(body.result.value.providers)) {
      assert.equal(provider.busy, false)
      assert.deepEqual(provider.accounts, [])
      assert.equal(provider.detail, undefined, 'status must not silently degrade a runtime failure')
    }
    assert.deepEqual(body.result.value.providers.codex.clientVersion, { version: '0.0.0-compat', source: 'config' })
    const settings = await http('/api/subscriptions-auth.providerSettings', { host, cookie, body: envelope('providerSettings', { provider: 'codex' }) })
    assert.equal(settings.status, 200)
    const result = JSON.parse(settings.text).result
    assert.equal(result.ok, true, 'real settings controller must use compatible adapter APIs')
    assert.equal(result.value.provider, 'codex')
    assert.deepEqual(result.value.accounts, [])
  }
  const preferences = { tools: { image_generate: false, web_search: false } }
  const saved = await http('/api/subscriptions-auth.setProviderSettings', {
    cookie: vpnCookie, body: envelope('setProviderSettings', { provider: 'codex', settings: preferences }),
  })
  assert.equal(saved.status, 200)
  assert.equal(JSON.parse(saved.text).result.ok, true, 'settings save must exercise the real adapter registration handle.replace')
  const readBack = await http('/api/subscriptions-auth.providerSettings', {
    cookie: vpnCookie, body: envelope('providerSettings', { provider: 'codex' }),
  })
  assert.deepEqual(JSON.parse(readBack.text).result.value.settings, preferences)
  const persisted = JSON.parse(readFileSync(join(process.env.DSH_HOME, 'plugins/subscriptions/provider-settings.json'), 'utf8'))
  assert.deepEqual(persisted.providers.codex, preferences, 'settings were persisted only in the ephemeral Harness home')
  const deny = async (options, expected) => {
    assert.equal((await http(statusPath, { cookie: vpnCookie, body: envelope('status'), ...options })).status, expected)
  }
  await deny({ cookie: vpnCookie + 'x' }, 401)
  await deny({ host: '127.0.0.1:3080' }, 401) // signed audience mismatch
  await deny({ origin: 'http://hostile.invalid' }, 403)
  await deny({ origin: 'null' }, 403)
  await deny({ headers: { 'sec-fetch-site': 'cross-site' } }, 403)
  await deny({ host: '10.77.0.2:3080' }, 403)
  await deny({ host: '10.77.0.1:3081' }, 403)
  assert.ok('rejection' in hostConnection.admit({ headers: { host: '10.77.0.2:3080', cookie: vpnCookie } }), 'untrusted peer must not get an operator scope')
  assert.ok('peer' in hostConnection.admit({ headers: { host: '10.77.0.1:3080', cookie: vpnCookie } }), 'authenticated trusted request gets the real operator scope')
  const mismatch = await http(statusPath, { cookie: vpnCookie, body: envelope('login', { provider: 'codex' }) })
  assert.equal(JSON.parse(mismatch.text).result.ok, false, 'exact route must reject a different RPC envelope method')
  assert.equal((await http(statusPath, { cookie: vpnCookie, method: 'GET' })).status, 404, 'auth routes are exact POST endpoints')
  assert.equal(outboundRequests, 0, 'auth status and settings must not require provider or registry network')
  console.log('Subscriptions 0.9.7 / DSH 0.2.1-alpha.1: imports, browser factory, real LLM/settings, exact Fetch RPC, token-cookie authentication and authority/origin/peer denial passed')
} finally {
  if (server?.listening) await new Promise(resolve => server.close(resolve))
  if (ctx) await ctx.fiber.dispose()
  if (restoreDispatcher) await restoreDispatcher()
  globalThis.fetch = originalFetch
  if (previousHome === undefined) delete process.env.DSH_HOME
  else process.env.DSH_HOME = previousHome
  rmSync(home, { recursive: true, force: true })
}
