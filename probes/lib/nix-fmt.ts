// What `nix fmt` runs, built from the committed flake: on a sabotaged tree `nix fmt` itself would evaluate the
// whole flake again. The healthy probes still run `nix fmt`, and so prove that it leads here.
const COMMITTED_FORMATTER =
  'nix run --no-write-lock-file "git+file://$PWD?rev=$(git rev-parse HEAD)#formatter.$(nix config show system)"';

/** treefmt's own words for "a file was not formatted": a run that never got that far does not say them. */
export const UNFORMATTED = 'unexpected changes detected';

export function committedFormatter(formatter: string): string {
  return `${COMMITTED_FORMATTER} -- --ci --formatters ${formatter}`;
}
