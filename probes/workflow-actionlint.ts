import { expectGreen, expectRedBecause } from './lib/helpers.ts';

// `atomi/nix#precommit-treefmt-actionlint` runs the same hook on the whole tree; this row is about the workflows.
const gate = 'nix develop .#default -c pre-commit run treefmt --files .github/workflows/*';

export default {
  contractVersion: 1,
  sandbox: { snapshot: 'git', preserve: ['.direnv'] },
  probes: [
    {
      name: 'baseline-workflow-actionlint-green',
      description: 'Actionlint accepts every workflow independently of job-to-script validation.',
      kind: 'baseline',
      async run(repo: any) {
        await expectGreen(repo, gate, 'workflow-actionlint');
      },
    },
    {
      name: 'mutation-workflow-actionlint-caught',
      description: 'A focused sabotage must turn the workflow-actionlint mechanism red.',
      kind: 'mutation',
      expectedImpact: ['fmt-actionlint'],
      async run(repo: any) {
        const path = '.github/workflows/⚡reusable-precommit.yaml';
        const original = await repo.read(path);
        try {
          await repo.patch(path, {
            find: '        run: durian-shell .#precommit -c ./scripts/ci/pre-commit.sh',
            replace: '        runs: durian-shell .#precommit -c ./scripts/ci/pre-commit.sh',
          });
          await expectRedBecause(repo, gate, 'workflow-actionlint', [path, 'must run script with "run" section']);
        } finally {
          await repo.write(path, original);
        }
      },
    },
  ],
};
