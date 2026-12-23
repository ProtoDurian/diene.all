import type { ProbeDefinition } from '@cyanprint/contracts';
import { expectFixtureGreen, expectFixtureRed, expectTreeGreen } from './lib/treefmt-hook.ts';

const path = '.github/workflows/probe-actionlint.yaml';
const workflow = (expression: string): string => `name: Probe
on: push
jobs:
  probe:
    runs-on: ubuntu-latest
    steps:
      - name: Expression context
        run: echo "\${{ ${expression} }}"
`;

const definition: ProbeDefinition = {
  contractVersion: 1,
  sandbox: { snapshot: 'git' },
  probes: [
    {
      name: 'treefmt-actionlint-baseline-green',
      description:
        'The generated treefmt hook passes with every formatter on all tracked files, and accepts a valid workflow.',
      kind: 'baseline',
      timeoutMs: 240000,
      async run(repo) {
        await expectTreeGreen(repo, 'actionlint');
        await expectFixtureGreen(repo, 'actionlint', path, workflow('github.sha'));
      },
    },
    {
      name: 'invalid-workflow-reddens-treefmt-actionlint',
      description: 'A semantically invalid workflow expression must turn the actionlint member red.',
      kind: 'mutation',
      timeoutMs: 240000,
      async run(repo) {
        const refused = (output: string): boolean => output.includes('undefined variable "unknown"');
        await expectFixtureRed(repo, 'actionlint', path, workflow('unknown.value'), refused);
      },
    },
  ],
};

export default definition;
