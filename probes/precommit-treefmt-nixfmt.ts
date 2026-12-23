import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFixtureGreen, expectFixtureRed } from './lib/treefmt-hook.ts';

const path = 'nix/probe-nixfmt.nix';
const formatted = `{ pkgs }:
rec {
  all = [ pkgs.hello ];
}
`;
const unformatted = `{pkgs}:
rec{
  all=[pkgs.hello];
}
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-nixfmt-baseline-green',
      description: 'The generated treefmt hook accepts a well-formed Nix file.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectFixtureGreen(repo, 'nixfmt', path, formatted);
      },
    },
    {
      name: 'nixfmt-violation-reddens-treefmt-hook',
      description: 'A structural Nix formatting violation must turn the nixfmt member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        // Only nixfmt would write exactly this.
        await expectFixtureRed(repo, 'nixfmt', path, unformatted, async () => (await repo.read(path)) === formatted);
      },
    },
  ],
};

export default definition;
