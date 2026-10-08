import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'

function replaceOnce(source, before, after, label) {
  if (after !== '' && source.split(after).length === 2 && !source.replace(after, '').includes(before)) return source
  const occurrences = source.split(before).length - 1
  if (occurrences === 0 && after === '') return source
  if (occurrences !== 1) throw new Error(`${label}: expected exactly one pinned emitted-code anchor`)
  return source.replace(before, after)
}

/** Adapt only audited package versions; never modify peer metadata. */
export function adaptBlockedPlugin(directory) {
  const manifest = JSON.parse(readFileSync(join(directory, 'package.json'), 'utf8'))
  const identity = `${manifest.name}@${manifest.version}`
  const versions = { 'dsh-plugin-subscriptions': '0.9.7', 'dsh-token-billing': '0.8.1', 'dsh-llm-verifier': '0.1.0', 'dsh-git-workspace-plugin': '0.1.0' }
  if (!Object.hasOwn(versions, manifest.name)) return undefined
  if (versions[manifest.name] !== manifest.version) throw new Error(`unsupported blocked-plugin adapter identity: ${identity}`)
  const bundleOnly = ['dsh-git-workspace-plugin', 'dsh-plugin-subscriptions'].includes(manifest.name)
  const filename = join(directory, bundleOnly ? 'cordis.patch.yml' : 'lib/index.js')
  const original = readFileSync(filename, 'utf8')
  let source = original
  if (manifest.name === 'dsh-plugin-subscriptions') {
    // This host enables the standalone Antigravity adapter. A provider ID
    // has one owner; keep the remaining subscription providers enabled.
    source = replaceOnce(source, '      name: dsh-plugin-subscriptions',
      '      name: dsh-plugin-subscriptions\n      config:\n        providers: [codex, claude, grok, copilot]', identity)
  } else if (manifest.name === 'dsh-git-workspace-plugin') {
    source = replaceOnce(source, 'name: ./node_modules/dsh-git-workspace-plugin/index.js', 'name: dsh-git-workspace-plugin', identity)
  } else if (identity === 'dsh-llm-verifier@0.1.0') {
    // Loader selects the default export: a bare apply loses inject and Config.
    source = replaceOnce(source, 'export default apply;', 'export default { name, inject, Config, apply };', identity)
  } else {
    source = replaceOnce(source, "import { installSettingsSection, settingsNamespace } from '@deepseek-ai/dsh-settings'\n", '', identity)
    source = replaceOnce(source, "export const BILLING_SETTINGS_NAMESPACE = settingsNamespace('token-billing')", "export const BILLING_SETTINGS_NAMESPACE = 'token-billing'", identity)
    source = replaceOnce(source, "  monthlyBudget: z.number().min(0).default(0),\n})", "  monthlyBudget: z.number().min(0).default(0),\n}).volatile()", identity)
    source = replaceOnce(source, '  let current = () => config ?? {}', '  const current = () => config.get()', identity)
    // Current settings discovers volatile Config from the owning Loader entry.
    // Cordis updates the volatile getter before invoking the update listener.
    source = replaceOnce(source, `  installSettingsSection(ctx, BILLING_SETTINGS_NAMESPACE, Config, config ?? {}, {
    setSource: (source) => { current = source },
    onChange: () => {
      rebuild()
      // 价格来源或刷新参数变化时，异步补一次抓取（后台进行，不阻塞）。
      refreshPrices(false).catch(() => {})
    },
  })`, `  ctx.on('internal/update', function (_config, _noSave, next) {
    if (this !== ctx.fiber) return next()
    rebuild()
    refreshPrices(false).catch(() => {})
  })`, identity)
    source = replaceOnce(source, "    ctx.on('dispose', () => {", "    ctx.effect(() => () => {", identity)
    source = replaceOnce(source, "    ctx.on('dispose', () => clearInterval(timer))", "    ctx.effect(() => () => clearInterval(timer))", identity)
  }
  if (source !== original) writeFileSync(filename, source)
  return identity
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv.length !== 3) throw new Error('usage: node dsh-blocked-plugin-adapter.mjs <plugin-directory>')
  console.log(`adapted ${adaptBlockedPlugin(process.argv[2])}`)
}
