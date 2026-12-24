import { describe, expect, test } from 'bun:test';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const probesDir = fileURLToPath(new URL('../', import.meta.url));
// The only probe files that never use a saved shell, each with its reason. Do not wrap their entries.
const ENTERS_THE_SHELL = new Map([
  ['dev-shell.ts', 'entering the shell is what it proves'],
  ['direnv.ts', 'entering the shell is what it proves'],
  [
    'binary-smoke.ts',
    'it proves what the CURRENT shell holds; a saved shell is only checked against flake.lock and the ' +
      'file existing, so a changed shell file could leave an old shell reporting a tool as present',
  ],
]);
// The parent's own call in binary-smoke.ts (`declared-binary-inventory-operates`) is inherited unchanged
// until `main` takes the same fix; every probe this branch adds there must enter the real shell.
const WORKSPACE_PROBES_MARKER = "name: 'workspace-binary-smoke-";
const probeFiles = readdirSync(probesDir)
  .filter(name => name.endsWith('.ts') && !ENTERS_THE_SHELL.has(name))
  .sort();

const CONST_WITH_ENTRY = /^const\s+([A-Za-z_$][\w$]*)\s*=\s*(['"`])([\s\S]*?)\2;/gm;

type Site = { file: string; wrapped: boolean; snippet: string };

function execSites(file: string, source: string): Site[] {
  const entryConsts = new Set<string>();
  for (const match of source.matchAll(CONST_WITH_ENTRY)) {
    if (match[3].includes('nix develop')) entryConsts.add(match[1]);
  }

  const sites: Site[] = [];
  for (const match of source.matchAll(/repo\.exec\(\s*/g)) {
    const rest = source.slice(match.index + match[0].length);
    if (rest.startsWith('capturedEnvCommand(')) {
      const inner = rest.slice('capturedEnvCommand('.length, 400);
      const isEntry = entryConsts.has(inner.match(/^[A-Za-z_$][\w$]*/)?.[0] ?? '') || inner.includes('nix develop');
      if (isEntry) sites.push({ file, wrapped: true, snippet: inner.slice(0, 60) });
      continue;
    }
    const identifier = rest.match(/^[A-Za-z_$][\w$]*/)?.[0];
    if (identifier && entryConsts.has(identifier)) {
      sites.push({ file, wrapped: false, snippet: identifier });
      continue;
    }
    const literal = rest.match(/^(['"`])((?:\\.|(?!\1)[\s\S])*?)\1/);
    if (literal?.[2].includes('nix develop')) {
      sites.push({ file, wrapped: false, snippet: literal[2].slice(0, 60) });
    }
  }
  return sites;
}

const allSites = probeFiles.flatMap(file => execSites(file, readFileSync(join(probesDir, file), 'utf8')));

describe('captured-env coverage of direct repo.exec shell entries', () => {
  test('no probe enters a development shell without going through capturedEnvCommand', () => {
    const unwrapped = allSites.filter(site => !site.wrapped).map(site => `${site.file}: ${site.snippet}`);
    expect(unwrapped).toEqual([]);
  });

  // A tripwire: change this list only together with the call sites it names.
  test('the wrapped set is the known shell-entering call sites', () => {
    const expected = ['helm-check.ts', 'helm-reload.ts', 'hook-enforce-exec.ts', 'hook-shellcheck.ts'].filter(file =>
      existsSync(join(probesDir, file)),
    );
    const wrapped = allSites.filter(site => site.wrapped);
    expect([...new Set(wrapped.map(site => site.file))].sort()).toEqual(expected);
  });

  test('the probes that prove the shell itself never use a saved one', () => {
    for (const file of ['dev-shell.ts', 'direnv.ts']) {
      expect(readFileSync(join(probesDir, file), 'utf8')).not.toContain('capturedEnvCommand');
    }
    const helpers = readFileSync(join(probesDir, 'lib/helpers.ts'), 'utf8');
    expect(helpers).toContain("new Set(['dev-shell', 'direnv'])");
  });

  test('binary-smoke is the one named exception: this branch adds no call that uses a saved shell', () => {
    expect(ENTERS_THE_SHELL.get('binary-smoke.ts')).toContain('CURRENT shell');
    const source = readFileSync(join(probesDir, 'binary-smoke.ts'), 'utf8');
    const added = source.slice(source.indexOf(WORKSPACE_PROBES_MARKER));
    expect(added.startsWith(WORKSPACE_PROBES_MARKER)).toBe(true);
    expect(added).not.toContain('capturedEnvCommand');
    expect(added).toContain('nix develop');
  });
});
