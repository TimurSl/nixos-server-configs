// Installed-runtime integration, invoked by the existing flake check's shell command.
// Plugin-only source assertions are also runnable independently with JEV_PLUGIN_DIR.
import './dsh-jev-plugin-compat.mjs'
import assert from 'node:assert/strict'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { join } from 'node:path'
import test from 'node:test'
import { pathToFileURL } from 'node:url'

const modules = process.env.DSH_NODE_MODULES
assert.ok(modules, 'DSH_NODE_MODULES must point to the runtime supplied to dsh-jev-compat.sh')
const requireRuntime = createRequire(join(modules, 'compat-probe.cjs'))
const load = name => import(pathToFileURL(requireRuntime.resolve(name)).href)
const { boot, initProfile, readProfilePatches } = await load('@deepseek-ai/dsh-app-boot')
const { default: ConfigEditor } = await load('@deepseek-ai/dsh-config-editor')
const { default: Settings } = await load('@deepseek-ai/dsh-settings')
const plugin = await import(pathToFileURL(join(process.env.JEV_PLUGIN_DIR, 'lib/index.js')).href)

// Resolve browser ordering dependencies from THIS runtime, not a previous store build.
const manifest = JSON.parse(readFileSync(join(process.env.JEV_PLUGIN_DIR, 'package.json'), 'utf8'))
for (const dependency of manifest.dsh.client.inject) assert.ok(requireRuntime.resolve(dependency))

test('installed Loader owns Jev schema, settings edits, revision checks and presentation fiber', async () => {
  const home = process.env.DSH_HOME
  assert.ok(home, 'isolated DSH_HOME is required')
  const dir = join(home, 'profiles', 'jev-compat')
  initProfile(dir, ['compat-bundle'])
  const bundle = join(dir, 'node_modules', 'compat-bundle')
  mkdirSync(bundle, { recursive: true })
  writeFileSync(join(home, 'package.json'), '{"name":"jev-compat-installation"}\n')
  writeFileSync(join(bundle, 'package.json'), JSON.stringify({ name: 'compat-bundle', version: '1.0.0', dsh: { bundle: { patch: 'cordis.patch.yml' } } }))
  writeFileSync(join(bundle, 'cordis.patch.yml'), JSON.stringify([{ insert: [
    { id: 'config-editor', name: 'cordis:compat-editor' },
    { id: 'settings', name: 'cordis:compat-settings' },
    { id: 'jev', name: 'cordis:compat-jev', config: { provider: 'typesafe' } },
  ] }]))
  writeFileSync(join(dir, 'cordis.yml'), '[]\n')
  const profile = { name: 'jev-compat', startedBundles: ['compat-bundle'], dir,
    patchPath: join(dir, 'cordis.patch.yml'), installAnchor: join(home, 'package.json'),
    cwd: home, home, overlays: [], telemetryDisabledEnv: undefined,
  }
  const routes = []
  const tools = []
  const ctx = await boot(profile.name, join(dir, 'cordis.yml'), readProfilePatches(profile.name, profile), ctx => {
    ctx.provide('profileContext', profile)
    ctx.provide('appReady', { onReady(listener) { listener(); return () => {} } })
    ctx.provide('webServer', { register(route) { routes.push(route); return () => {} } })
    ctx.provide('tools', { register(tool) { tools.push(tool); return () => {} } })
    ctx.provide('credentials', { describe: async () => ({ configured: false }), resolve: async () => undefined })
    Object.assign(ctx.loader.builtins, { 'compat-editor': ConfigEditor, 'compat-settings': Settings, 'compat-jev': plugin })
  })
  try {
    await ctx.loader.await()
    const entry = [...ctx.loader.entries()].find(entry => entry.options.id === 'jev')
    assert.ok(entry?.fiber, 'real Jev Loader entry must activate')
    const fiber = entry.fiber
    const live = fiber.config.provider
    assert.equal(live.get(), 'typesafe')
    const descriptor = () => ctx.settings.describe().find(row => row.ns === 'jev')
    assert.equal(descriptor().applies, 'live')
    assert.equal(descriptor().autoGenerate, false, 'presentation must belong to Jev owner, not the injection child')
    assert.equal(descriptor().value.timeoutMs, 60000)
    assert.equal(tools.find(tool => tool.name === 'jev').name, 'jev')
    const before = descriptor().revision
    await ctx.settings.mutate('jev', [{ op: 'set', path: ['provider'], value: 'custom' }], before)
    assert.equal(entry.fiber, fiber, 'volatile edits must not remount Jev')
    assert.equal(fiber.config.provider, live, 'Loader must preserve live reference identity')
    assert.equal(live.get(), 'custom')
    assert.ok(descriptor().revision > before)
    await assert.rejects(ctx.settings.mutate('jev', [{ op: 'set', path: ['provider'], value: 'typesafe' }], before), /changed since it was read/)
    assert.equal(live.get(), 'custom', 'stale edit must not change the provider')
    await assert.rejects(ctx.settings.update('jev', { timeoutMs: 'invalid' }), /number/)
    const res = { writeHead(status) { this.status = status }, end(body) { this.body = JSON.parse(body) } }
    await routes.find(route => route.path.endsWith('/describe')).handler(
      { method: 'POST', socket: { remoteAddress: '127.0.0.1' }, headers: { 'x-forwarded-for': '10.77.0.3' } }, res,
    )
    assert.equal(res.status, 200)
    assert.equal(res.body.value.value.provider, 'custom')
    assert.equal(res.body.value.revision, descriptor().revision)
    assert.match(res.body.value.endpointError, /custom provider needs a base URL/)
    await entry.update({ disabled: true })
    assert.ok(!ctx.settings.describe().some(row => row.ns === 'jev'), 'disposed Jev fiber must remove its form')
  } finally {
    await ctx.fiber.dispose()
  }
})
