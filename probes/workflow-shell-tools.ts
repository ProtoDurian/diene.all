import { expectGreen, expectRedBecause } from './lib/helpers.ts';

const gate = 'nix develop .#ci -c ./scripts/validate/workflow-shell-tools.sh';

export default {
  contractVersion: 1,
  sandbox: { snapshot: 'git', preserve: ['.direnv'] },
  probes: [
    {
      name: 'baseline-workflow-shell-tools-green',
      description: 'Every workflow job that runs a script in a Nix shell calls only tools that the shell has.',
      kind: 'baseline',
      async run(repo: any) {
        await expectGreen(repo, gate, 'workflow-shell-tools');
      },
    },
    ...[
      ['plain', 'skills-sync sync'],
      ['if', 'if skills-sync sync; then echo x; fi'],
      ['while', 'while skills-sync sync; do echo x; done'],
      ['variable', 'FOO=bar skills-sync sync'],
      ['timeout', 'timeout 60 skills-sync sync'],
    ].map(([form, line]) => ({
      name: `mutation-workflow-shell-tools-${form}-caught`,
      description: `A publish script that calls a lint-only tool (${form} form), which the CD shell lacks, must turn the check red.`,
      kind: 'mutation',
      async run(repo: any) {
        await repo.patch('scripts/ci/publish.sh', {
          find: './scripts/validate/publish-version.sh',
          replace: `./scripts/validate/publish-version.sh\n${line}`,
        });
        await expectRedBecause(repo, gate, 'workflow-shell-tools', ['skills-sync']);
      },
    })),
    {
      name: 'mutation-workflow-shell-tools-missing-script-caught',
      description: 'A publish script that calls a script file which does not exist must turn the check red.',
      kind: 'mutation',
      async run(repo: any) {
        await repo.patch('scripts/ci/publish.sh', {
          find: './scripts/validate/publish-version.sh',
          replace: './scripts/validate/publish-version.sh\n./scripts/ci/does-not-exist.sh',
        });
        await expectRedBecause(repo, gate, 'workflow-shell-tools', ['does-not-exist.sh', 'does not exist']);
      },
    },
  ],
};
