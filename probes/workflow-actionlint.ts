import { expectFileRed, expectTypeGreen } from './lib/treefmt-hook.ts';

// `atomi/nix#precommit-treefmt-actionlint` runs the same hook on the whole tree; this row is about the workflows.
// What treefmt-nix gives to actionlint.
const workflows = ['.github', '.gitea', '.forgejo'].flatMap(host =>
  ['yml', 'yaml'].map(type => `${host}/workflows/*.${type}`),
);

export default {
  contractVersion: 1,
  sandbox: { snapshot: 'git', preserve: ['.direnv'] },
  probes: [
    {
      name: 'baseline-workflow-actionlint-green',
      description: 'Actionlint accepts every workflow independently of job-to-script validation.',
      kind: 'baseline',
      async run(repo: any) {
        await expectTypeGreen(repo, 'workflow-actionlint', workflows);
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
          const refused = (output: string): boolean =>
            output.includes(path) && output.includes('must run script with "run" section');
          await expectFileRed(repo, 'workflow-actionlint', path, refused);
        } finally {
          await repo.write(path, original);
        }
      },
    },
  ],
};
