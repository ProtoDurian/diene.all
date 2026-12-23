import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFileRed, expectTreeGreen } from './lib/treefmt-hook.ts';

const path = 'nix/packages.nix';

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-nixfmt-baseline-green',
      description: 'The generated treefmt hook passes nixfmt on all tracked files.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTreeGreen(repo, 'nixfmt');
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
