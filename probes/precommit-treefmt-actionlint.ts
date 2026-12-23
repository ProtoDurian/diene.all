import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectNewFileRed, expectTreeGreen } from './lib/treefmt-hook.ts';

const path = '.github/workflows/probe-actionlint.yaml';
const workflow = `name: Probe
on: push
jobs:
  probe:
    runs-on: ubuntu-latest
    steps:
      - name: Invalid expression context
        run: echo "\${{ unknown.value }}"
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-actionlint-baseline-green',
      description: 'The generated treefmt hook passes with every formatter on all tracked files.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTreeGreen(repo, 'actionlint', 'every formatter');
      },
    },
    {
      name: 'invalid-workflow-reddens-treefmt-actionlint',
      description: 'A semantically invalid workflow expression must turn the actionlint member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        const refused = (output: string): boolean =>
          output.includes(path) && output.includes('undefined variable "unknown"');
        await expectNewFileRed(repo, 'actionlint', path, workflow, refused);
      },
    },
  ],
};

export default definition;
