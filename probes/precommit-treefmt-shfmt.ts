import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectNewFileRed, expectTypeGreen } from './lib/treefmt-hook.ts';

const path = 'probe-shfmt.sh';
const unformatted = `#!/usr/bin/env bash
if true;then
 echo probe
fi
`;
const formatted = `#!/usr/bin/env bash
if true; then
  echo probe
fi
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-shfmt-baseline-green',
      description: 'The generated treefmt hook passes on every tracked shell file.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTypeGreen(repo, 'shfmt', ['*.sh', '*.bash', '*.envrc', '*.envrc.*']);
      },
    },
    {
      name: 'shfmt-violation-reddens-treefmt-hook',
      description: 'A valid but unformatted shell script must turn the shfmt member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        // Only shfmt writes exactly this.
        await expectNewFileRed(repo, 'shfmt', path, unformatted, async () => (await repo.read(path)) === formatted);
      },
    },
  ],
};

export default definition;
