// The type check of a repository with several projects (`references` in tsconfig.json). The hook runs plain tsc for one
// project, without this script. A commit checks the projects that own a
// staged file and every project that uses those, also through others. When that is not certain, and outside a commit
// (CI, `pre-commit run --all-files`), every project is checked.
import { dirname, join, normalize } from 'node:path';

type Config = { extends?: unknown; files?: string[]; include?: string[]; references?: { path: string }[] };

const ROOT = 'tsconfig.json';
// A project that uses more than this many others would make every commit read all of them.
const MOST_REFERENCES = 50;

const tsc = (...args: string[]): never =>
  process.exit(
    Bun.spawnSync(['./node_modules/.bin/tsc', ...args], { stdio: ['inherit', 'inherit', 'inherit'] }).exitCode ?? 1,
  );
const everything = (why: string): never => {
  console.log(`every project: ${why}`);
  // Without --force, tsc -b stays green when a file goes that another project uses.
  return tsc('-b', '--force');
};
const read = async (path: string) => Bun.JSONC.parse(await Bun.file(path).text()) as Config;

const root = await read(ROOT);
if (!process.env.GIT_INDEX_FILE) everything('not a commit');

const uses = new Map<string, string[]>();
const owns = new Map<string, Bun.Glob[]>();
const open = [ROOT];
for (let path = open.pop(); path; path = open.pop()) {
  if (uses.has(path)) continue;
  const config = path === ROOT ? root : await read(path).catch(() => everything(`${path} cannot be read`));
  const folder = dirname(path);
  const references = (config.references ?? []).map(({ path: to }) =>
    join(folder, to.endsWith('.json') ? to : `${to}/tsconfig.json`),
  );
  if (!config.files && !config.include && config.extends) everything(`${path} does not say which files it has`);
  const patterns = [...(config.files ?? []), ...(config.include ?? (config.files ? [] : ['.']))];
  uses.set(path, references);
  owns.set(
    path,
    patterns.map(pattern => {
      const full = normalize(join(folder, pattern));
      return new Bun.Glob(/[*?]|\.[a-z]+$/.test(full) ? full : join(full, '**/*'));
    }),
  );
  open.push(...references);
}

const git = Bun.spawnSync(['git', 'diff', '--cached', '--name-status', '--no-renames', '--no-ext-diff', '-z']);
if (git.exitCode !== 0) everything('git does not name the staged files');
const staged = git.stdout.toString().split('\0');
const changed = new Set<string>();
let deleted = false;
for (let at = 0; at + 1 < staged.length; at += 2) {
  const [status, file] = [staged[at]!, staged[at + 1]!];
  if (/\.(jsonc?|[cm]?jsx?)$|(^|\/)bun\.lock$/.test(file)) everything(`${file} changed`);
  if (!/\.[cm]?tsx?$/.test(file)) continue;
  if (!/^[AMD]$/.test(status)) everything(`${file} has the state ${status}`);
  const owners = [...owns].filter(([, globs]) => globs.some(glob => glob.match(file))).map(([path]) => path);
  if (!owners.length) everything(`${file} belongs to no project`);
  for (const owner of owners) changed.add(owner);
  deleted ||= status === 'D';
}

const usedBy = new Map<string, string[]>();
for (const [path, references] of uses) for (const to of references) usedBy.set(to, [...(usedBy.get(to) ?? []), path]);
const left = new Set<string>();
for (const path of changed)
  for (const user of usedBy.get(path) ?? []) {
    if (user === ROOT && !owns.get(ROOT)!.length) continue;
    if (uses.get(user)!.length > MOST_REFERENCES) left.add(user);
    else changed.add(user); // a Set also walks what is added on the way
  }
for (const path of left)
  if (!changed.has(path)) console.log(`${path} uses ${uses.get(path)!.length} projects: not checked here, CI does`);
if (!changed.size) process.exit(0);
console.log(`${changed.size} of ${uses.size} projects`);
tsc('-b', ...(deleted ? ['--force'] : []), ...changed);
