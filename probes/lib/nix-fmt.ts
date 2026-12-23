// What `nix fmt` runs, built from the committed flake: on a sabotaged tree `nix fmt` itself would evaluate the
// whole flake again. The healthy probes still run `nix fmt`, and so prove that it leads here.
const COMMITTED_FORMATTER =
  'nix run --no-write-lock-file "git+file://$PWD?rev=$(git rev-parse HEAD)#formatter.$(nix config show system)"';

/** What treefmt says when the file was not formatted: a run that never got that far does not, nor does another file:
 * the path ends at the next field. */
export const unformatted = (path: string): string[] => [
  'unexpected changes detected',
  `file has changed path=${path} prev_size=`,
];

export function committedFormatter(formatter: string): string {
  return `${COMMITTED_FORMATTER} -- --ci --formatters ${formatter}`;
}
