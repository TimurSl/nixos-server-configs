// Packaging adaptations for the pinned DSH 0.2.1-alpha.1 plugin catalogue.
// Do not alias the removed client runtime to an unrelated package or bypass
// dependency validation. These bundles refer to injected services rather than
// importing the retired composition package; only their declaration edges are
// migrated here. This is not a claim of complete browser/API compatibility.
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Downstream support is restricted to the pinned catalogue and exact runtime.
// Do not turn a tested prerelease into a promise about future DSH releases.
const runtimePeerVersion = '0.2.1-alpha.1';
const runtimePeerMigrations = new Map([
  ['dsh-plugin-subscriptions', '0.9.7'],
  ['dsh-proof', '0.1.0'],
  ['dsh-token-billing', '0.8.1'],
  ['@minybear/dsh-pet', '0.4.0'],
  ['dsh-workspace-sync', '0.1.0'],
  ['dsh-git-workspace-plugin', '0.1.0'],
  ['dsh-llm-verifier', '0.1.0'],
]);
const retiredRuntime = '@deepseek-ai/dsh-client-runtime';
const sessionController = '@deepseek-ai/dsh-api-session-controller';
const remotes = '@deepseek-ai/dsh-api-remotes';
// ui-slots is the pure contract; ui-renderer provides the live slots service.
const slots = '@deepseek-ai/dsh-client-ui-renderer';
const migrations = new Map([
  ['dsh-skill-picker', [sessionController, remotes, slots,
    '@deepseek-ai/dsh-client-connection', '@deepseek-ai/dsh-client-ui-input-trigger']],
  ['dsh-files', [sessionController, remotes, slots]],
  ['@minybear/dsh-pet', [sessionController, slots]],
  ['dsh-jev-plugin', [sessionController, remotes]],
  ['dsh-model-tier', [sessionController, remotes]],
  ['dsh-tier-router', [sessionController, remotes]],
  ['dsh-git-workspace-plugin', [sessionController, remotes]],
  ['dsh-skill-manager', [sessionController, remotes]],
  ['dsh-science', [sessionController, remotes]],
]);

function emittedCode(root) {
  const files = [];
  function visit(directory, recursive) {
    let entries;
    try { entries = readdirSync(directory, { withFileTypes: true }); }
    catch (error) { if (error.code === 'ENOENT') return; throw error; }
    for (const entry of entries) {
      if (entry.name === 'node_modules') continue;
      const path = join(directory, entry.name);
      if (entry.isDirectory() && recursive) visit(path, true);
      else if (entry.isFile() && /\.(?:cjs|mjs|js)$/.test(entry.name)) files.push(path);
    }
  }
  visit(root, false);
  for (const directory of ['lib', 'dist', 'extensions', 'engines']) {
    visit(join(root, directory), true);
  }
  return files.map(path => [path, readFileSync(path, 'utf8')]);
}

export function adaptManifest(root) {
  const path = join(root, 'package.json');
  const original = readFileSync(path, 'utf8');
  const manifest = JSON.parse(original);
  const sections = ['dependencies', 'peerDependencies', 'optionalDependencies'];
  const inject = manifest.dsh?.client?.inject;
  const hasRetiredRuntime = sections.some(section => manifest[section]?.[retiredRuntime])
    || inject?.includes(retiredRuntime);

  if (hasRetiredRuntime) {
    const replacements = migrations.get(manifest.name);
    assert(replacements, `unreviewed client-runtime migration: ${manifest.name}`);
    for (const [file, code] of emittedCode(root)) {
      assert(!code.includes(retiredRuntime),
        `cannot retire a client-runtime import from emitted code: ${file}`);
    }
    for (const section of sections) {
      if (!manifest[section]?.[retiredRuntime]) continue;
      delete manifest[section][retiredRuntime];
      for (const dependency of replacements) {
        manifest[section][dependency] ??= '>=0.2.1-alpha.1 <1.0.0-0';
      }
    }
    if (inject?.includes(retiredRuntime)) {
      manifest.dsh.client.inject = [...new Set(inject.flatMap(
        dependency => dependency === retiredRuntime ? replacements : [dependency],
      ))];
    }
  }

  // The pinned Picker build bundles pinyin-pro into lib/client.js. No runtime
  // install is needed; retain the version as a build/development requirement.
  if (manifest.name === 'dsh-skill-picker' && manifest.dependencies?.['pinyin-pro']) {
    const bundle = readFileSync(join(root, 'lib/client.js'), 'utf8');
    assert(bundle.includes('// node_modules/pinyin-pro/'), 'Picker lacks bundled pinyin-pro');
    for (const [file, code] of emittedCode(root)) {
      assert(!/(['"])pinyin-pro(?:\/[^'"]*)?\1/.test(code),
        `pinyin-pro is still an external runtime import: ${file}`);
    }
    manifest.devDependencies ??= {};
    manifest.devDependencies['pinyin-pro'] ??= manifest.dependencies['pinyin-pro'];
    delete manifest.dependencies['pinyin-pro'];
  }

  if (runtimePeerMigrations.has(manifest.name)) {
    assert.equal(manifest.version, runtimePeerMigrations.get(manifest.name),
      `unreviewed runtime peer migration: ${manifest.name}@${manifest.version}`);
    for (const [dependency, requirement] of Object.entries(manifest.peerDependencies ?? {})) {
      if (dependency !== '@deepseek-ai/dsh' && !dependency.startsWith('@deepseek-ai/dsh-')) continue;
      assert.equal(typeof requirement, 'string', `invalid DSH peer: ${dependency}`);
      const alternatives = requirement.split('||').map(value => value.trim());
      if (!alternatives.includes(runtimePeerVersion)) {
        manifest.peerDependencies[dependency] = `${requirement} || ${runtimePeerVersion}`;
      }
    }
  }

  // The assembly validator recognizes optionalDependencies but not npm's
  // peerDependenciesMeta. Preserve the peer and explicitly mirror only peers
  // upstream already marks optional; never weaken a direct hard dependency.
  for (const [dependency, metadata] of Object.entries(manifest.peerDependenciesMeta ?? {})) {
    if (metadata.optional !== true || !manifest.peerDependencies?.[dependency]
      || manifest.dependencies?.[dependency]) continue;
    manifest.optionalDependencies ??= {};
    manifest.optionalDependencies[dependency] ??= manifest.peerDependencies[dependency];
  }

  const updated = `${JSON.stringify(manifest, null, 2)}\n`;
  if (original !== updated) writeFileSync(path, updated);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  assert(process.argv[2], 'usage: dsh-plugin-manifest.mjs PACKAGE_ROOT');
  adaptManifest(resolve(process.argv[2]));
}
