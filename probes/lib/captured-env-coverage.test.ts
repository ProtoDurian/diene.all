import { describe, expect, test } from 'bun:test';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const probesDir = fileURLToPath(new URL('../', import.meta.url));
// Entering the shell is what these two prove: never wrap their entries.
const ENTERS_THE_SHELL = new Set(['dev-shell.ts', 'direnv.ts']);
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
    const expected = [
      'binary-smoke.ts',
      'helm-check.ts',
      'helm-reload.ts',
      'hook-enforce-exec.ts',
      'hook-shellcheck.ts',
    ].filter(file => existsSync(join(probesDir, file)));
    const wrapped = allSites.filter(site => site.wrapped);
    expect([...new Set(wrapped.map(site => site.file))].sort()).toEqual(expected);
  });

  test('the probes that prove the shell itself never use a saved one', () => {
    for (const file of ENTERS_THE_SHELL) {
      expect(readFileSync(join(probesDir, file), 'utf8')).not.toContain('capturedEnvCommand');
    }
    const helpers = readFileSync(join(probesDir, 'lib/helpers.ts'), 'utf8');
    expect(helpers).toContain("new Set(['dev-shell', 'direnv'])");
  });
});
