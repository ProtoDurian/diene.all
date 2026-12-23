import { capturedEnvCommand } from './helpers.ts';

const HOOK = 'nix develop --no-write-lock-file .#default -c pre-commit run treefmt';

async function runHook(repo: any, command: string): Promise<{ exitCode: number; output: string }> {
  const result = await repo.exec(capturedEnvCommand(command), { timeoutMs: 240000 });
  const output = `${result.stdout}\n${result.stderr}`;
  // "(no files to check) Skipped" is green too, and proves nothing.
  if (/no files to check/i.test(output)) {
    throw new Error(`the treefmt hook looked at no file: ${command}\n${output}`);
  }
  return { exitCode: result.exitCode, output };
}

/** The hook passes on every tracked file. */
export async function expectTreeGreen(repo: any, formatter: string): Promise<void> {
  const { exitCode, output } = await runHook(repo, `${HOOK} --all-files`);
  if (exitCode !== 0) {
    throw new Error(`treefmt ${formatter} baseline failed: ${output}`);
  }
}

/** The hook passes on every tracked file of the formatter's own type, so this row stands without the others. */
export async function expectTypeGreen(repo: any, formatter: string, patterns: readonly string[]): Promise<void> {
  const list = `git ls-files -z -- ${patterns.map(pattern => `'${pattern}'`).join(' ')}`;
  if ((await repo.exec(list)).stdout === '') {
    throw new Error(`treefmt ${formatter}: no tracked file matches ${patterns.join(' ')}`);
  }
  const { exitCode, output } = await runHook(repo, `${list} | xargs -0 ${HOOK} --files`);
  if (exitCode !== 0) {
    throw new Error(`treefmt ${formatter} baseline failed: ${output}`);
  }
}

/**
 * The hook refuses the sabotaged file at `path`, and `isOwnDoing` shows that this formatter did it, to this file.
 * Exit 1 is the hook's "failed"; a hook that could not run exits otherwise.
 */
export async function expectFileRed(
  repo: any,
  formatter: string,
  path: string,
  isOwnDoing: (output: string) => Promise<boolean> | boolean,
): Promise<void> {
  const { exitCode, output } = await runHook(repo, `${HOOK} --files ${path}`);
  if (exitCode === 0) {
    throw new Error(`treefmt ${formatter} stayed green after a malformed ${path}`);
  }
  if (exitCode !== 1 || !(await isOwnDoing(output))) {
    throw new Error(`the treefmt hook went red (exit ${exitCode}), but not through ${formatter} on ${path}: ${output}`);
  }
}

/** The same for a new file: staged, and gone again afterwards with its index entry. */
export async function expectNewFileRed(
  repo: any,
  formatter: string,
  path: string,
  content: string,
  isOwnDoing: (output: string) => Promise<boolean> | boolean,
): Promise<void> {
  await repo.write(path, content);
  // The other features may run as controls against this sandbox and must not see the file.
  try {
    const staged = await repo.exec(`git add ${path}`);
    if (staged.exitCode !== 0) {
      throw new Error(`failed to stage ${path}: ${staged.stderr || staged.stdout}`);
    }
    await expectFileRed(repo, formatter, path, isOwnDoing);
  } finally {
    await repo.exec(`git reset -q -- ${path}`);
    await repo.remove(path);
  }
}
