// The type check of a repository with several projects (`references` in tsconfig.json). The hook runs plain tsc for one
// project, without this script. A commit checks the projects that own a
// staged file and every project that uses those, also through others. When that is not certain, and outside a commit
// (CI, `pre-commit run --all-files`), every project is checked.
import { utimesSync } from 'node:fs';
import { dirname, join, normalize } from 'node:path';

type Config = {
  extends?: string | string[];
  compilerOptions?: { composite?: boolean };
  files?: string[];
  include?: string[];
  references?: { path: string }[];
};

const ROOT = 'tsconfig.json';
// A project that uses more than this many others would make every commit read all of them, and so would its users.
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

// tsc -b takes a file that is older than its last check for unchanged: one that was moved or unpacked here.
const touch = (path: string) => utimesSync(path, new Date(), new Date());
// tsc holds a composite project to its `references`. Any other one may import files of a project it does not name.
const composite = async (path: string): Promise<boolean> => {
  const config = await read(path).catch((): Config => ({}));
  if (config.compilerOptions?.composite !== undefined) return config.compilerOptions.composite;
  const bases = [config.extends ?? []].flat().filter(base => base.startsWith('.'));
  const found = bases.map(base => composite(join(dirname(path), base.endsWith('.json') ? base : `${base}.json`)));
  return (await Promise.all(found)).includes(true);
};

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
  if (status === 'D') deleted = true;
  else touch(file);
}

const usedBy = new Map<string, string[]>();
for (const [path, references] of uses) for (const to of references) usedBy.set(to, [...(usedBy.get(to) ?? []), path]);
const empty = (path: string) => !owns.get(path)!.length;
const withUsers = (paths: Iterable<string>) => {
  const all = new Set(paths); // a Set also walks what is added on the way
  for (const path of all) for (const user of usedBy.get(path) ?? []) if (user !== ROOT || !empty(ROOT)) all.add(user);
  return all;
};
if (!changed.size) process.exit(0);
const large = withUsers([...uses].filter(([, to]) => to.length > MOST_REFERENCES).map(([path]) => path));
const reached = withUsers(changed);
const checked = new Set([...reached].filter(path => changed.has(path) || !large.has(path)));
const left: string[] = [];
for (const path of uses.keys()) {
  if (empty(path)) continue;
  const named = await composite(path);
  if (!checked.has(path) && (reached.has(path) || !named)) left.push(path);
  if (checked.has(path) && !named) touch(path); // tsc -b 6 misses a change in a project that this one uses but does not name
}
if (left.length) console.log(`not checked here, CI does: ${left.join(', ')}`);
console.log(`${checked.size} of ${uses.size} projects`);
tsc('-b', ...(deleted ? ['--force'] : []), ...checked);
