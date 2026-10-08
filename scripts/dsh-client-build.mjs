// Build only reviewed legacy clients; do not wrap already registered bundles.
// The factory ABI matches packages/client/tsdown.client.ts in DSH 0.2.1-alpha.1.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import vm from 'node:vm';
const runtimeVersion = '0.2.1-alpha.1';
const reviewed = new Map([
  ['dsh-git-workspace-plugin', { version: '0.1.0', source: 'client.js', external: ['react'], providers: ['@deepseek-ai/dsh-api-workspace-controller', '@deepseek-ai/dsh-client-ui-layout', '@deepseek-ai/dsh-client-ui-settings'] }],
  ['@perrylink/dsh-github', { version: '0.7.19', source: 'lib/client.js', external: ['react', '@deepseek-ai/dsh-client-ui-primitives'], providers: ['@deepseek-ai/dsh-api-remotes', '@deepseek-ai/dsh-client-ui-primitives'] }],
]);
function registered(code, name) {
  let registration;
  try { vm.runInNewContext(code, {window: {__ModuleLoader__: {load(value) {registration = value;}}}}); }
  catch {return false;}
  return registration?.id === name && typeof registration.factory === 'function';
}
function adaptGitClientSource(code) {
  const replace = (before, after) => {
    assert.equal(code.split(before).length, 2, 'unreviewed Git client source anchor');
    code = code.replace(before, after);
  };
  replace("import { createElement, useEffect, useState } from 'react'", "import { createElement, useEffect, useState, useSyncExternalStore } from 'react'");
  replace(`  const currentWorkspace = () => {
    const snapshot = ctx.workspaces.list?.getSnapshot?.() ?? ctx.workspaces.getSnapshot?.()
    const items = snapshot?.items ?? []
    const recent = snapshot?.recentWorkspaceId
    return items.find(item => item.workspaceId === recent) ?? items[0] ?? null
  }
`, '');
  replace("    const [workspace, setWorkspace] = useState(openPanel)", `    const snapshot = useSyncExternalStore(
      (listener) => ctx.workspaces.list.subscribe(listener),
      () => ctx.workspaces.list.getSnapshot(),
    )
    const [selectedWorkspaceId, setSelectedWorkspaceId] = useState('')
    const currentWorkspace = () => snapshot.items.find(item => item.workspaceId === selectedWorkspaceId) ?? snapshot.items[0] ?? null
    const [workspace, setWorkspace] = useState(openPanel)`);
  replace("        createElement(Action, { onClick: () => setCloneOpen(true) }, 'Clone repository'),", `        createElement(Action, { onClick: () => setCloneOpen(true) }, 'Clone repository'),
        createElement('select', { 'aria-label': 'Git workspace', value: currentWorkspace()?.workspaceId ?? '', onChange: event => setSelectedWorkspaceId(event.target.value) },
          ...snapshot.items.map(item => createElement('option', { key: item.workspaceId, value: item.workspaceId }, item.title))),`);
  return code;
}
export async function buildClient(root, runtimeModules) {
  const manifestPath = join(root, 'package.json');
  const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
  if (!manifest.dsh?.client) return false;
  const exp = manifest.exports?.['./client'];
  const entry = typeof exp === 'string' ? exp : exp?.default;
  assert(typeof entry === 'string', `${manifest.name}: missing client export`);
  const code = readFileSync(join(root, entry), 'utf8');
  const spec = reviewed.get(manifest.name);
  if (manifest.name === 'dsh-tier-router') {
    assert.equal(manifest.version, '0.5.0', `unreviewed tier client version: ${manifest.version}`);
    const marker = '// Reviewed 0.2.1-alpha.1 Remote adapter: retain the legacy view envelope.';
    if (!code.includes(marker)) {
      let next = code;
      const replace = (before, after) => {
        assert.equal(next.split(before).length, 2, `unreviewed Tier client anchor: ${before}`);
        next = next.replace(before, after);
      };
      replace("exports.inject = ['slots', 'locale', 'connection', 'remote']", "exports.inject = ['slots', 'locale', 'connection', 'remote', 'remote.settings', 'remote.session']");
      replace("  const t = ctx.locale.bind(NS)", "  const t = ctx.locale.bind(NS)\n  " + marker + "\n  const api = {\n    settings: {\n      describe: async () => ({ result: await ctx.remote.settings.describe() }),\n      update: async ({ ns, patch, expectedRevision }) => ({ result: await ctx.remote.settings.update(ns, patch, expectedRevision) }),\n    },\n    llm: { models: async () => ({ result: await ctx.remote.session.modelCatalog() }) },\n  }");
      replace("      const { api } = ctx.get('connection')", '      // api is the stable Remote facade above, not the removed Connection.api.');
      replace("api.settings.update({ ns: SETTINGS_NS, patch: patch() })", "api.settings.update({ ns: SETTINGS_NS, patch: patch(), expectedRevision: state.view.revision })");
      assert(registered(next, manifest.name), 'Tier client registration must remain valid');
      writeFileSync(join(root, entry), next);
    } else {
      assert(!code.includes("const { api } = ctx.get('connection')"), 'partially adapted Tier client');
    }
    manifest.peerDependencies ??= {};
    manifest.dependencies ??= {};
    for (const dependency of ['@deepseek-ai/dsh-api-remotes', '@deepseek-ai/dsh-api-session-controller']) {
      manifest.peerDependencies[dependency] ??= runtimeVersion;
      manifest.dependencies[dependency] ??= runtimeVersion;
    }
    writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n');
    return false;
  }
  if (manifest.name === '@minybear/dsh-pet') {
    assert.equal(manifest.version, '0.4.0', `unreviewed pet client version: ${manifest.version}`);
    assert(registered(code, manifest.name), 'Pet must retain its registered client factory');
    const anchor = 'function BridgeOverlay(props) {';
    const guarded = anchor + '\n\t\t\t// A remote VPN page must not send session state to the workstation loopback.\n\t\t\tif (!["localhost", "127.0.0.1", "[::1]", "::1"].includes(window.location.hostname)) return null;';
    if (!code.includes(guarded)) {
      assert.equal(code.split(anchor).length, 2, 'unreviewed Pet bridge source anchor');
      writeFileSync(join(root, entry), code.replace(anchor, guarded));
    }
    return false;
  }
  if (!spec) {
    assert(registered(code, manifest.name), `${manifest.name}: unreviewed non-registering client`);
    return false;
  }
  assert.equal(manifest.version, spec.version, `unreviewed client version: ${manifest.name}@${manifest.version}`);
  if (registered(code, manifest.name)) return false;
  const source = join(root, spec.source);
  assert(existsSync(source), `${manifest.name}: missing reviewed source`);
  // Workspaces moved out of session-controller. The Git source's live slots
  // also require their owners, not just ui-slots' contract library.
  manifest.dsh.client.inject = [...new Set([...(manifest.dsh.client.inject ?? []), ...spec.providers])];
  for (const provider of spec.providers) {
    manifest.peerDependencies ??= {};
    manifest.peerDependencies[provider] ??= '0.2.1-alpha.1';
  }
  // Preserve raw Git source. GitHub's input and output used to be the same
  // filename; emit to a distinct file so repeat builds do not bundle a bundle.
  const output = 'dsh-client.js';
  const require = createRequire(join(resolve(runtimeModules), '../package.json'));
  const { Rolldown } = await import(pathToFileURL(require.resolve('tsdown')).href);
  const bundler = await Rolldown.rolldown({ input: source, external: spec.external, platform: 'browser',
    plugins: manifest.name === 'dsh-git-workspace-plugin' ? [{ name: 'dsh-git-workspaces-client-api', transform(code, id) { return id === source ? adaptGitClientSource(code) : null; } }] : [],
    onwarn(warning) {throw new Error(warning.message);} });
  try {
    await bundler.write({ file: join(root, output), format: 'cjs',
      banner: `window.__ModuleLoader__.load({id:${JSON.stringify(manifest.name)},factory:(require)=>{`,
      intro: 'var module = {exports:{}}; var exports = module.exports;',
      footer: 'return module.exports;}});', sourcemap: false });
  } finally {await bundler.close();}
  assert(registered(readFileSync(join(root, output), 'utf8'), manifest.name), `${manifest.name}: output registration failed`);
  manifest.exports['./client'] = `./${output}`;
  manifest.dsh.client.external = [...new Set([...(manifest.dsh.client.external ?? []), ...spec.external.filter(x => x !== 'react')])];
  if (Array.isArray(manifest.files) && !manifest.files.includes(output)) manifest.files.push(output);
  writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  console.log(`built client ${manifest.name}@${manifest.version}: ${spec.source} -> ${output}`);
  return true;
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  assert(process.argv[2] && process.argv[3], 'usage: dsh-client-build.mjs PACKAGE_ROOT RUNTIME_NODE_MODULES');
  await buildClient(resolve(process.argv[2]), resolve(process.argv[3]));
}
