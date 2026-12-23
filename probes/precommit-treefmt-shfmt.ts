import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFixtureGreen, expectFixtureRed } from './lib/treefmt-hook.ts';

const path = 'probe-shfmt.sh';
const formatted = `#!/usr/bin/env bash
if true; then
  echo probe
fi
`;
const unformatted = `#!/usr/bin/env bash
if true;then
 echo probe
fi
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-shfmt-baseline-green',
      description: 'The generated treefmt hook accepts a well-formed shell script.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectFixtureGreen(repo, 'shfmt', path, formatted);
      },
    },
    {
      name: 'shfmt-violation-reddens-treefmt-hook',
      description: 'A valid but unformatted shell script must turn the shfmt member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        // Only shfmt would write exactly this.
        await expectFixtureRed(repo, 'shfmt', path, unformatted, async () => (await repo.read(path)) === formatted);
      },
    },
  ],
};

export default definition;
