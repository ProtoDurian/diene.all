import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFileRed, expectTypeGreen } from './lib/treefmt-hook.ts';

const path = 'nix/packages.nix';

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-nixfmt-baseline-green',
      description: 'The generated treefmt hook passes on every tracked Nix file.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTypeGreen(repo, 'nixfmt', ['*.nix']);
      },
    },
    {
      name: 'nixfmt-violation-reddens-treefmt-hook',
      description: 'A structural Nix formatting violation must turn the nixfmt member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        const formatted = await repo.read(path);
        await repo.patch(path, {
          find: 'all = rec {',
          replace: 'all=rec{',
        });
        // Only nixfmt puts the file back exactly as it was.
        await expectFileRed(repo, 'nixfmt', path, async () => (await repo.read(path)) === formatted);
      },
    },
  ],
};

export default definition;
