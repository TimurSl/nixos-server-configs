import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import test from 'node:test'
import { pathToFileURL } from 'node:url'
import { runInNewContext } from 'node:vm'

// Pass the packaged plugin root (containing host.js/client.js), or a checkout's
// plugin/ directory. No store paths or source-text compatibility assertions.
const pluginDir = process.env.KANBAN_PLUGIN_DIR ?? process.argv[2]
assert.ok(pluginDir, 'usage: KANBAN_PLUGIN_DIR=<plugin-dir> node --test dsh-kanban-compat.mjs')
const { apply } = await import(pathToFileURL(join(pluginDir, 'host.js')).href)

function fixture() {
  const routes = []
  const upgrades = []
  const tools = []
  const effects = []
  const timers = []
  const events = new Map()
  let locale = 'en'
  let started
  const writes = []
  const store = { schemaVersion: 1, boards: [{ slug: 'test', name: 'Test', tasks: [
    { id: 'task', title: 'One', body: '', status: 'todo', priority: 0, assignee: null, events: [] },
  ] }] }
  const services = {
    sandboxPolicy: { workspaceRoot: '/test-workspace', resolve: () => ({ mode: 'workspace-write', workspaceRoot: '/test-workspace' }) },
    agents: { roots: () => [{ id: 'parent', session: { id: 'parent' }, options: { provider: 'test' } }] },
    subagents: {
      list: () => ['spawn'],
      async start(name, request) {
        // This is the real host contract: AbortSignal.any rejects lookalike
        // duck-typed signals, even when they have an `aborted` property.
        const signal = AbortSignal.any([request.signal])
        signal.throwIfAborted()
        started = request
        return { id: 'run', result: new Promise(() => {}), dispose() {} }
      },
    },
    webServer: {
      register(route) { routes.push(route); return () => {} },
      registerUpgrade(route) { upgrades.push(route); return () => {} },
    },
    tools: { register(tool) { tools.push(tool); return () => {} } },
    skills: { register() { return () => {} } },
    settings: { describe: () => [{ ns: 'locale', value: { preference: locale } }] },
    llm: { listProviders: () => [] },
  }
  const ctx = {
    fs: {
      async resolve(file, { cwd }) { assert.equal(cwd, '/test-workspace'); return file },
      async readText(file) { if (file.endsWith('kanban-store.json')) return JSON.stringify(store); throw new Error('ENOENT') },
      async writeText(file, text, _a, _b, policy) {
        assert.equal(policy.mode, 'workspace-write')
        if (file.endsWith('kanban-store.json')) writes.push(JSON.parse(text))
      },
    },
    get(name) { return services[name] },
    timeout(callback, delay) {
      const timer = { callback, delay, active: true }
      timers.push(timer)
      return () => { timer.active = false }
    },
    interval: () => () => {},
    on(name, listener) { events.set(name, listener); return () => {} },
    effect(callback) { effects.push(callback()); return () => {} },
  }
  apply(ctx)
  async function rpc(method, args = {}, headers = { host: '10.77.0.1:3080', origin: 'http://10.77.0.1:3080' }) {
    const req = { method: 'POST', headers, async *[Symbol.asyncIterator]() {
      yield Buffer.from(JSON.stringify({ method, args, lang: 'en' }))
    } }
    const res = { statusCode: 200, setHeader() {}, end(body) { if (body) this.body = JSON.parse(body) } }
    await routes[0].handler(req, res)
    return res
  }
  return { routes, upgrades, tools, events, writes, rpc,
    async flushStoreWrites() {
      for (const timer of timers.filter(timer => timer.active && timer.delay === 250)) {
        timer.active = false
        timer.callback()
      }
      // Drain the persistence promise chain, not the auto-dispatch timers.
      await new Promise(resolve => setImmediate(resolve))
    },
    get started() { return started },
    setLocale(value) { locale = value; events.get('settings/document-updated')?.('locale', 1) },
  }
}

test('Kanban dispatch passes a native AbortSignal and termination aborts it', async () => {
  const f = fixture()
  const dispatched = await f.rpc('dispatch', { slug: 'test', id: 'task' })
  assert.equal(dispatched.body.ok, true, JSON.stringify(dispatched.body))
  assert.ok(f.started.signal instanceof AbortSignal)
  assert.equal(f.started.signal.aborted, false)
  await f.flushStoreWrites()
  assert.equal(f.writes.at(-1).boards[0].tasks[0].status, 'running')
  const stopped = await f.rpc('terminate', { slug: 'test', id: 'task' })
  assert.equal(stopped.body.ok, true, JSON.stringify(stopped.body))
  assert.equal(f.started.signal.aborted, true)
  await f.flushStoreWrites()
  assert.ok(f.writes.length >= 2, 'dispatch and termination must persist store transitions')
  const task = f.writes.at(-1).boards[0].tasks[0]
  assert.equal(task.status, 'triage')
  assert.equal(task.run.outcome, 'terminated')
})

test('Kanban reads settings form locale and refreshes translated tools on revision events', () => {
  const f = fixture()
  assert.ok(f.events.has('settings/document-updated'))
  assert.match(f.tools[0].description, /board|kanban/i)
  const before = f.tools.length
  f.setLocale('zh')
  assert.ok(f.tools.length > before, 'locale update must re-register translated tools')
  assert.match(f.tools.at(before).description, /看板/)
})

test('Kanban rejects hostile Origin on both RPC and WebSocket upgrade', async () => {
  const f = fixture()
  for (const origin of ['http://evil.invalid', 'http://10.77.0.1:3081', 'null']) {
    const headers = { host: '10.77.0.1:3080', origin }
    const response = await f.rpc('getStore', {}, headers)
    assert.equal(response.statusCode, 403)
    let reply
    f.upgrades[0].handler({ headers }, { end(body) { reply = body } }, Buffer.alloc(0))
    assert.match(reply, /403 Forbidden/)
  }
  assert.equal(f.writes.length, 0, 'forbidden calls must not mutate the store')
})

test('Kanban browser registers conversation and shell slots with service ordering', () => {
  let definition
  const document = { createElement: () => ({ setAttribute() {}, remove() {} }), head: { appendChild() {} } }
  runInNewContext(readFileSync(join(pluginDir, 'client.js'), 'utf8'), {
    window: { __ModuleLoader__: { load(value) { definition = value } } }, document, navigator: { language: 'en' },
  })
  const client = definition.factory(name => {
    assert.equal(name, 'react')
    return { createElement: (...args) => args }
  })
  assert.ok(client.inject.includes('slots'))
  const entries = []
  const slots = { inject(name, callback) { return callback() }, register(options, component) { entries.push({ options, component }); return () => {} } }
  client.apply({ get(name) { return name === 'slots' ? slots : undefined }, effect(callback) { return callback() } })
  assert.deepEqual(entries.map(entry => entry.options.name), ['conversation.view', 'shell.overlay'])
  assert.ok(entries.every(entry => typeof entry.component === 'function'))
})
