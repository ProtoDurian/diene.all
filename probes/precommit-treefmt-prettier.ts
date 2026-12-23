import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFixtureGreen, expectFixtureRed } from './lib/treefmt-hook.ts';

// YAML, not JSON: in some child templates another formatter owns `.json`.
const path = 'probe-prettier.yaml';
const formatted = `probe:
  members: [one, two]
`;
const unformatted = `probe:
    members:   [ one,two ]
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-prettier-baseline-green',
      description: 'The generated treefmt hook accepts a well-formed YAML document.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectFixtureGreen(repo, 'Prettier', path, formatted);
      },
    },
    {
      name: 'prettier-violation-reddens-treefmt-hook',
      description: 'A valid but unformatted YAML document must turn the Prettier member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        // Only Prettier would write exactly this.
        await expectFixtureRed(repo, 'Prettier', path, unformatted, async () => (await repo.read(path)) === formatted);
      },
    },
  ],
};

export default definition;
