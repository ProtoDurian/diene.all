import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectNewFileRed, expectTypeGreen } from './lib/treefmt-hook.ts';

const path = 'probe-prettier.json';
// What treefmt-nix gives to Prettier.
const types = 'cjs css html js json json5 jsx md mdx mjs scss ts tsx vue yaml yml'.split(' ').map(type => `*.${type}`);

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-prettier-baseline-green',
      description: 'The generated treefmt hook passes on every tracked file of a type Prettier formats.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTypeGreen(repo, 'Prettier', types);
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
        await expectNewFileRed(repo, 'Prettier', path, '{"probe":true}\n', rewritten);
      },
    },
  ],
};

export default definition;
