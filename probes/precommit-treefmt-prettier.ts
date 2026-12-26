import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectNewFileRed, expectTreeGreen } from './lib/treefmt-hook.ts';

const path = 'probe-prettier.json';

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-prettier-baseline-green',
      description: 'The generated treefmt hook passes Prettier on all tracked files.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTreeGreen(repo, 'prettier');
      },
    },
    {
      name: 'prettier-violation-reddens-treefmt-hook',
      description: 'A valid but unformatted JSON document must turn the Prettier member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        // Only Prettier writes exactly this.
        const rewritten = async () => (await repo.read(path)) === '{ "probe": true }\n';
        await expectNewFileRed(repo, 'prettier', path, '{"probe":true}\n', rewritten);
      },
    },
  ],
};

export default definition;
