import { capturedEnvCommand } from './helpers.ts';

const HOOK = 'nix develop --no-write-lock-file .#default -c pre-commit run treefmt';

type HookRun = { exitCode: number; output: string };

async function runHook(repo: any, selection: string): Promise<HookRun> {
  const result = await repo.exec(capturedEnvCommand(`${HOOK} ${selection}`), { timeoutMs: 240000 });
  return { exitCode: result.exitCode, output: `${result.stdout}\n${result.stderr}` };
}

/** The hook passes on every tracked file. One feature proves this for all formatters: the command is the same. */
export async function expectTreeGreen(repo: any, formatter: string): Promise<void> {
  const { exitCode, output } = await runHook(repo, '--all-files');
  if (exitCode !== 0) {
    throw new Error(`treefmt ${formatter} baseline failed: ${output}`);
  }
}

/** Runs the hook on one staged fixture, and leaves neither the file nor its index entry behind. */
async function onFixture(
  repo: any,
  path: string,
  content: string,
  check: (run: HookRun) => Promise<void> | void,
): Promise<void> {
  await repo.write(path, content);
  try {
    const staged = await repo.exec(`git add ${path}`);
    if (staged.exitCode !== 0) {
      throw new Error(`failed to stage ${path}: ${staged.stderr || staged.stdout}`);
    }
    const run = await runHook(repo, `--files ${path}`);
    // "(no files to check) Skipped" is green too, and proves nothing.
    if (/no files to check/i.test(run.output)) {
      throw new Error(`the treefmt hook does not look at ${path}: ${run.output}`);
    }
    await check(run);
  } finally {
    await repo.exec(`git reset -q -- ${path}`);
    await repo.remove(path);
  }
}

/** The hook accepts a well-formed file of the formatter's own type. */
export async function expectFixtureGreen(repo: any, formatter: string, path: string, content: string): Promise<void> {
  await onFixture(repo, path, content, ({ exitCode, output }) => {
    if (exitCode !== 0) {
      throw new Error(`treefmt ${formatter} refused a well-formed ${path}: ${output}`);
    }
  });
}

/**
 * The hook refuses the malformed file, and `isOwnDoing` shows that this formatter did it.
 * Exit 1 is the hook's "failed"; a hook that could not run exits otherwise.
 */
export async function expectFixtureRed(
  repo: any,
  formatter: string,
  path: string,
  content: string,
  isOwnDoing: (output: string) => Promise<boolean> | boolean,
): Promise<void> {
  await onFixture(repo, path, content, async ({ exitCode, output }) => {
    if (exitCode === 0) {
      throw new Error(`treefmt ${formatter} stayed green after a malformed ${path}`);
    }
    if (exitCode !== 1 || !(await isOwnDoing(output))) {
      throw new Error(`the treefmt hook went red (exit ${exitCode}), but not through ${formatter}: ${output}`);
    }
  });
}
