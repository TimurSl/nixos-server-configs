import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import { pathToFileURL } from 'node:url'

const pluginDir = process.env.JEV_PLUGIN_DIR
assert.ok(pluginDir, 'JEV_PLUGIN_DIR must point to the packaged plugin')

const packageJson = JSON.parse(readFileSync(path.join(pluginDir, 'package.json'), 'utf8'))
const clientSource = readFileSync(path.join(pluginDir, 'lib/client.js'), 'utf8')
const { Config, apply, isLoopbackRequest } = await import(
  pathToFileURL(path.join(pluginDir, 'lib/index.js')).href
)

test('the host registers Jev settings with DSH and reads live settings', async () => {
  const base = {
    enabled: true,
    provider: 'typesafe',
    model: '',
    baseUrl: '',
    timeoutMs: 60000,
    maxStateChars: 40000,
    maxQuestions: 200,
    dataDir: '',
    dailyCallLimit: 500,
    dailyTokenLimit: 5000000,
  }
  let liveConfig = base
  const registrations = []
  const routes = []
  const tools = []
  const settings = {
    register(...args) {
      registrations.push(args)
      return { get: () => liveConfig }
    },
    describe: () => [{ ns: 'jev', revision: 7 }],
    mutate: async () => {},
    writable: true,
  }
  const credentials = {
    describe: async () => ({ configured: false }),
    resolve: async () => undefined,
    set: async () => {},
    unset: async () => {},
  }
  const effect = (callback) => callback()
  const ctx = {
    logger: { warn() {}, info() {}, error() {} },
    get(name) {
      assert.equal(name, 'credentials')
      return credentials
    },
    inject(dependencies, callback) {
      if (dependencies.includes('webServer')) {
        return callback({
          settings,
          webServer: { register(route) { routes.push(route); return () => {} } },
          effect,
        })
      }
      if (dependencies.includes('tools')) {
        return callback({ tools: { register(tool) { tools.push(tool); return () => {} } }, effect })
      }
      if (dependencies.includes('settings')) return callback({ settings, logger: this.logger, effect })
      throw new Error(`unexpected injection: ${dependencies.join(', ')}`)
    },
  }

  apply(ctx, base)

  assert.equal(registrations.length, 1, 'the DSH settings service must own the Jev namespace')
  assert.equal(String(registrations[0][0]), 'jev')
  assert.equal(registrations[0][1], Config)
  assert.deepEqual(registrations[0][2], { base })
  assert.equal(tools.length, 1)
  assert.equal(tools[0].name, 'jev')

  liveConfig = { ...base, provider: 'custom', baseUrl: '' }
  const describeRoute = routes.find((route) => route.path.endsWith('/describe'))
  assert.ok(describeRoute, 'the settings bridge must register its describe route')
  const response = {
    status: 0,
    body: '',
    writeHead(status) { this.status = status },
    end(body) { this.body = body },
  }
  await describeRoute.handler(
    { method: 'POST', socket: { remoteAddress: '127.0.0.1' }, headers: {} },
    response,
  )
  assert.equal(response.status, 200)
  const result = JSON.parse(response.body)
  assert.equal(result.value.value.provider, 'custom', 'bridge reads the current Settings scope')
  assert.match(result.value.endpointError, /custom provider needs a base URL/)
})

test('the private bridge accepts only explicit VPN peers behind a loopback proxy', () => {
  for (const peer of ['10.77.0.1', '10.77.0.3']) {
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: '127.0.0.1' }, headers: { 'x-forwarded-for': peer } }), true)
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: peer }, headers: {} }), false)
  }
  for (const forwarded of ['10.77.0.4', '10.77.0.3, 203.0.113.1', '', '10.77.0.30']) {
    assert.equal(isLoopbackRequest({ socket: { remoteAddress: '127.0.0.1' }, headers: { 'x-forwarded-for': forwarded } }), false)
  }
  assert.equal(
    isLoopbackRequest({
      socket: { remoteAddress: '127.0.0.1' },
      headers: { 'x-forwarded-for': '10.77.0.2' },
    }),
    false,
  )
  assert.equal(isLoopbackRequest({ socket: { remoteAddress: '127.0.0.1' }, headers: {} }), true)
  assert.equal(
    isLoopbackRequest({
      socket: { remoteAddress: '127.0.0.1' },
      headers: { 'x-forwarded-for': '127.0.0.1, ::ffff:127.0.0.1' },
    }),
    true,
  )
})

test('the browser half contributes a standalone Jev tab in the DSH settings UI', () => {
  const clientInject = packageJson.dsh?.client?.inject ?? []
  assert.ok(
    clientInject.includes('@deepseek-ai/dsh-client-ui-settings-plugins'),
    'the settings-tab slot provider must be loaded before the Jev client',
  )

  let definition
  const document = {
    getElementById: () => null,
    createElement: () => ({ id: '', textContent: '' }),
    head: { appendChild() {} },
  }
  runInNewContext(clientSource, {
    window: { __ModuleLoader__: { load(value) { definition = value } } },
    document,
    fetch: async () => { throw new Error('fetch is not used by this registration test') },
  })
  assert.equal(definition.id, packageJson.name)
  const client = definition.factory((name) => {
    assert.equal(name, 'react')
    return { createElement: (type, props, ...children) => ({ type, props: props ?? {}, children }) }
  })
  const registrations = []
  client.apply({
    slots: {
      inject(name, register) { assert.equal(name, 'settings.plugins.tab'); return register() },
      register(options, component) { registrations.push({ options, component }); return () => {} },
    },
  })
  assert.equal(registrations.length, 1)
  assert.deepEqual(
    {
      name: registrations[0].options.name,
      id: registrations[0].options.id,
      label: registrations[0].options.label,
    },
    { name: 'settings.plugins.tab', id: packageJson.name, label: 'Jev' },
  )
  assert.equal(registrations[0].component().type, 'ul', 'the existing card renders inside a list in its tab')
})
