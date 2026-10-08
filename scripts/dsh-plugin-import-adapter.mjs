// Narrow host import adaptations for the pinned DSH 0.2.1-alpha.1 runtime.
// Runtime dependencies belong in the manifest, not devDependencies: the
// declarative assembler only links production edges. Never bypass its checks.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const runtimeVersion = '0.2.1-alpha.1';
const reviewedVersions = new Map([
  ['dsh-tier-router', '0.5.0'],
  ['dsh-skill-manager', '0.3.2'],
  ['dsh-antigravity', '0.0.4'],
]);
const hostImports = new Map([
  ['dsh-tier-router', ['@deepseek-ai/dsh-tools', '@deepseek-ai/schemastery']],
  ['dsh-skill-manager', ['@deepseek-ai/dsh-client-connection']],
]);

export function adaptImports(root) {
  const manifestPath = join(root, 'package.json');
  const original = readFileSync(manifestPath, 'utf8');
  const manifest = JSON.parse(original);
  const dependencies = hostImports.get(manifest.name);
  if (!dependencies && manifest.name !== 'dsh-antigravity') return;
  assert.equal(manifest.version, reviewedVersions.get(manifest.name),
    `unreviewed plugin version: ${manifest.name}@${manifest.version}`);
  const codePath = join(root, 'lib/index.js');
  const code = readFileSync(codePath, 'utf8');
  let updatedCode = code;
  if (manifest.name === 'dsh-antigravity') {
    // CallId was renamed to ToolCallId. The pinned runtime still brands the
    // same tool-call id string; patch the import and both stream call sites.
    const legacySites = ['  CallId,', 'id: CallId(toolId)'];
    if (/\bCallId\b/.test(code)) {
      assert(code.split(legacySites[0]).length === 2
        && code.split(legacySites[1]).length === 3
        && (code.match(/\bCallId\b/g) ?? []).length === 3,
      'unreviewed Antigravity CallId usage');
      updatedCode = code.replace('  CallId,', '  ToolCallId,')
        .replaceAll('id: CallId(toolId)', 'id: ToolCallId(toolId)');
    } else {
      assert(code.includes('  ToolCallId,')
        && code.split('id: ToolCallId(toolId)').length === 3,
      'unreviewed Antigravity ToolCallId adaptation');
    }
  }
  for (const dependency of dependencies ?? []) {
    assert(code.includes(`from '${dependency}'`) || code.includes(`from "${dependency}"`),
      `review host import before adapting ${manifest.name}: ${dependency}`);
    manifest.peerDependencies ??= {};
    manifest.peerDependencies[dependency] ??= dependency === '@deepseek-ai/schemastery'
      ? '3.18.5-alpha.1' : runtimeVersion;
    assert(manifest.peerDependencies[dependency], `missing reviewed version: ${dependency}`);
  }
  const updated = `${JSON.stringify(manifest, null, 2)}\n`;
  if (updatedCode !== code) writeFileSync(codePath, updatedCode);
  if (original !== updated) writeFileSync(manifestPath, updated);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  assert(process.argv[2], 'usage: dsh-plugin-import-adapter.mjs PACKAGE_ROOT');
  adaptImports(resolve(process.argv[2]));
}
