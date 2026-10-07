import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import { pathToFileURL } from 'node:url'

const pluginDir = process.env.JEV_PLUGIN_DIR
assert.ok(pluginDir, 'JEV_PLUGIN_DIR must point to the patched plugin')
const { apply, Config, isLoopbackRequest, makeBridgeRoutes } = await import(
  pathToFileURL(path.join(pluginDir, 'lib/index.js')).href
)
const packageJson = JSON.parse(readFileSync(path.join(pluginDir, 'package.json'), 'utf8'))
const effect = callback => callback()

function response() {
  return { writeHead(status) { this.status = status }, end(body) { this.body = JSON.parse(body) } }
}

test('Jev uses volatile Config and fiber-owned settings presentation, not a removed registration API', async () => {
  let provider = 'typesafe'
  const config = Config({ provider: 'typesafe' })
  for (const field of Object.values(Config.dict)) assert.equal(field.meta.volatile, true)
  assert.equal(config.provider.get(), 'typesafe')
  assert.equal(config.timeoutMs.get(), 60000)
  assert.equal(config.model.get(), undefined)
  // Preserve the reference shape produced by the real runtime schema.
  config.provider = { get: () => provider }
  const presentations = []
  const routes = []
  const tools = []
  const fiber = {}
  const settings = {
    configure(policy, owner) { presentations.push({ policy, owner }); return () => {} },
    describe: () => [{ ns: 'jev', revision: 9 }],
    writable: true,
  }
  const ctx = {
    fiber,
    logger: { info() {}, warn() {}, error() {} },
    get(name) { assert.equal(name, 'credentials'); return { describe: async () => ({ configured: true }) } },
    inject(dependencies, callback) {
      assert.ok(dependencies.every(name => ['settings', 'webServer', 'tools'].includes(name)))
      return callback({ settings, logger: this.logger, effect,
        webServer: { register(route) { routes.push(route); return () => {} } },
        tools: { register(tool) { tools.push(tool); return () => {} } },
      })
    },
  }
  apply(ctx, config)
  assert.deepEqual(presentations, [{ policy: { auto: false }, owner: fiber }])
  assert.equal(tools.length, 1)
  assert.equal(tools[0].name, 'jev')
  provider = 'custom'
  const res = response()
  await routes.find(route => route.path.endsWith('/describe')).handler(
    { method: 'POST', socket: { remoteAddress: '127.0.0.1' }, headers: {} }, res,
  )
  assert.equal(res.status, 200)
  assert.equal(res.body.value.value.provider, 'custom')
  assert.equal(res.body.value.revision, 9)
  assert.equal(res.body.value.keyConfigured, true)
  assert.match(res.body.value.endpointError, /custom provider needs a base URL/)
})

test('Jev admits only local sockets and exact single forwarded addresses', () => {
  for (const address of ['127.0.0.1', '::1', '::ffff:127.0.0.1']) {
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: address }, headers: {} }), true)
    for (const peer of ['10.77.0.1', '10.77.0.3', '127.0.0.1', '::1', '::ffff:127.0.0.1']) {
      assert.equal(isLoopbackRequest({ socket: { remoteAddress: address }, headers: { 'x-forwarded-for': peer } }), true)
    }
  }
  for (const forwarded of ['10.77.0.2', '10.77.0.4', '10.77.0.30', '', ' 10.77.0.3', '10.77.0.3 ',
    '10.77.0.3, 203.0.113.1', '127.0.0.1, ::ffff:127.0.0.1', ['10.77.0.3']]) {
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: '127.0.0.1' }, headers: { 'x-forwarded-for': forwarded } }), false)
  }
  for (const address of ['10.77.0.1', '10.77.0.3', '203.0.113.1', '']) {
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: address }, headers: { 'x-forwarded-for': '10.77.0.3' } }), false)
  }
})

test('every Jev bridge route rejects untrusted peers and hostile Origin before touching services', async () => {
  const forbidden = () => { throw new Error('unauthorized request reached a service') }
  const routes = makeBridgeRoutes({ getSettings: forbidden, getConfig: forbidden, getCredentials: forbidden, getLedger: forbidden, probe: forbidden })
  for (const route of routes) {
    for (const headers of [
      { 'x-forwarded-for': '10.77.0.4' },
      { 'x-forwarded-for': '10.77.0.3, 127.0.0.1' },
      { host: '10.77.0.1:3080', origin: 'https://evil.invalid' },
      { host: '10.77.0.1:3080', origin: 'http://10.77.0.1:3081' },
      { host: '10.77.0.1:3080', origin: 'null' },
      { 'sec-fetch-site': 'cross-site' },
    ]) {
      const res = response()
      await route.handler({ method: 'POST', socket: { remoteAddress: '127.0.0.1' }, headers }, res)
      assert.equal(res.status, 403, route.path)
      assert.equal(res.body.ok, false)
    }
  }
})

test('admitted Jev peer mutates with revision and writes reference credentials without returning secrets', async () => {
  let config = { provider: 'typesafe' }
  let secret
  let mutation
  const settings = { writable: true, describe: () => [{ ns: 'jev', revision: 4 }],
    async mutate(ns, ops, revision) { mutation = { ns, ops, revision }; config = { provider: 'custom', baseUrl: 'https://fixture.invalid/v1/systemone' } },
  }
  const credentials = {
    async describe() { return { configured: Boolean(secret) } },
    async set(ref, value) { assert.equal(ref, 'TYPESAFE_API_KEY'); secret = value },
    async unset(ref) { assert.equal(ref, 'TYPESAFE_API_KEY'); secret = undefined },
  }
  const routes = makeBridgeRoutes({ getSettings: () => settings, getConfig: () => config, getCredentials: () => credentials })
  async function call(suffix, body) {
    const req = { method: 'POST', socket: { remoteAddress: '127.0.0.1' },
      headers: { 'x-forwarded-for': '10.77.0.3', host: '10.77.0.1:3080', origin: 'http://10.77.0.1:3080' },
      async *[Symbol.asyncIterator]() { yield Buffer.from(JSON.stringify(body)) },
    }
    const res = response()
    await routes.find(route => route.path.endsWith(suffix)).handler(req, res)
    assert.equal(res.status, 200)
    assert.equal(res.body.ok, true)
    assert.ok(!JSON.stringify(res.body).includes('test-only-dummy-value'))
    return res.body.value
  }
  assert.equal((await call('/key-set', { value: 'test-only-dummy-value' })).keyConfigured, true)
  assert.equal((await call('/key-unset', {})).keyConfigured, false)
  const ops = [{ op: 'set', path: ['provider'], value: 'custom' }]
  assert.equal((await call('/mutate', { ops, expectedRevision: 4 })).value.provider, 'custom')
  assert.deepEqual(mutation, { ns: 'jev', ops, revision: 4 })
})

test('Jev browser registers the current standalone settings tab', () => {
  assert.ok(packageJson.dsh.client.inject.includes('@deepseek-ai/dsh-client-ui-settings-plugins'))
  let definition
  runInNewContext(readFileSync(path.join(pluginDir, 'lib/client.js'), 'utf8'), {
    window: { __ModuleLoader__: { load(value) { definition = value } } },
    document: { getElementById: () => null, createElement: () => ({}), head: { appendChild() {} } },
  })
  assert.equal(definition.id, packageJson.name)
  const client = definition.factory(name => {
    assert.equal(name, 'react')
    return { createElement: (type, props, ...children) => ({ type, props, children }) }
  })
  const registrations = []
  client.apply({ slots: {
    inject(name, register) { assert.equal(name, 'settings.plugins.tab'); return register() },
    register(options, component) { registrations.push({ options, component }); return () => {} },
  } })
  assert.equal(registrations.length, 1)
  const { options, component } = registrations[0]
  assert.deepEqual({ name: options.name, id: options.id, label: options.label },
    { name: 'settings.plugins.tab', id: packageJson.name, label: 'Jev' })
  assert.equal(component().type, 'ul')
})
