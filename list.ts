// bun list.ts <working copy>   every shell command of the fault tests that installs the packages, once each -> commands.json
const d = process.argv[2]!, all = new Map<string, string[]>();
for await (const f of new Bun.Glob('*.ts').scan(`${d}/probes`)) { const t = await Bun.file(`${d}/probes/${f}`).text(); if (!t.includes('bun install --frozen-lockfile')) continue; let n = 0;
  for (const m of t.matchAll(/(["'`])(nix develop \.#ci -c bash -lc (?:\\.|(?!\1).)*)\1/gs)) { const c = (0, eval)(`${m[1]}${m[2]}${m[1]}`) as string; if (!c.includes('bun install --frozen-lockfile')) continue; all.set(c, [...(all.get(c) ?? []), f]); n++; }
  if (!n) throw new Error(`${f}: no command found`); }
const out = [...all].map(([command, files]) => ({ command, files })).sort((a, b) => +a.command.includes('next build') - +b.command.includes('next build')); await Bun.write('commands.json', JSON.stringify(out, null, 1)); console.log(out.length, 'commands,', new Set(out.flatMap(o => o.files)).size, 'files');
