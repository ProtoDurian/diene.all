{
  packages,
  formatter,
  pkgs,
  pre-commit-lib,
  env,
}:
let
  envPath = pkgs.lib.makeBinPath (env.system ++ env.main ++ env.lint ++ env.dev);
  validator =
    command:
    "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH exec ${packages.atomiutils}/bin/bash ${command}'";
  run = pre-commit-lib.run;

  # pre-commit hands on no deleted file. So a check of the whole project always starts, and
  # with a `files` pattern the script asks Git, which also names the deleted files.
  wholeProject =
    hook:
    if hook.pass_filenames or true then
      hook
    else
      hook
      // {
        always_run = true;
      }
      // pkgs.lib.optionalAttrs (hook ? files && !(hook.always_run or false)) {
        entry = "${packages.atomiutils}/bin/bash ./scripts/local/when-staged.sh '${hook.files}' ${hook.entry}";
      };
in
# This hides pre-commit-lib on purpose: the lines below stay as main has them.
let
  pre-commit-lib.run =
    options: run (options // { hooks = pkgs.lib.mapAttrs (_: wholeProject) options.hooks; });
in
pre-commit-lib.run {
  src = ../.;

  # hooks
  hooks = {
    # formatter
    treefmt = {
      enable = true;
      package = formatter;
      # One process for all files, not one for each processor.
      require_serial = true;
      excludes = [
        "^\\.claude/skills/vendor/"
        "^Changelog\\.md$"
        "^docs/developer/CommitConventions\\.md$"
      ];
    };

    a-dlint = {
      enable = true;
      name = "dlint";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH ${packages.dlint}/bin/dlint lint'";
      pass_filenames = false;
      language = "system";
    };

    a-infisical = {
      enable = true;
      name = "Secrets scan";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH ./scripts/validate/secret-history.sh ${packages.infisical}/bin/infisical'";
      pass_filenames = false;
      language = "system";
    };

    a-infisical-staged = {
      enable = true;
      name = "Staged secrets scan";
      entry = "${packages.infisical}/bin/infisical scan git-changes --staged -v --redact";
      pass_filenames = false;
      language = "system";
    };

    a-markdownlint = {
      enable = true;
      name = "Markdown lint";
      entry = "${pkgs.markdownlint-cli2}/bin/markdownlint-cli2";
      files = "^(docs/standards/.*\\.md|\\.claude/skills/[^/]+/SKILL\\.md)$";
      pass_filenames = true;
      require_serial = true;
      language = "system";
    };

    a-releaser-commit = {
      enable = true;
      name = "Conventional commit";
      entry = "${packages.releaser}/bin/releaser lint-commit -c release.yaml";
      stages = [ "commit-msg" ];
      pass_filenames = true;
      language = "system";
    };

    a-skills-sync = {
      enable = true;
      name = "Vendored skills";
      entry = "${packages.skills-sync}/bin/skills-sync sync --frozen";
      pass_filenames = false;
      language = "system";
    };

    a-shellcheck = {
      enable = true;
      name = "Shellcheck";
      entry = "${packages.shellcheck}/bin/shellcheck -x --source-path=SCRIPTDIR";
      files = ".*\\.sh$";
      pass_filenames = true;
      require_serial = true;
      language = "system";
    };

    a-biome = {
      enable = true;
      name = "Biome lint";
      entry = "./node_modules/.bin/biome lint --no-errors-on-unmatched --max-diagnostics=none";
      files = "(^biome\\.json$|\\.(ts|tsx|mts|cts|js|jsx|mjs|cjs)$)";
      pass_filenames = true;
      require_serial = true;
      language = "system";
    };

    a-deadcode = {
      enable = true;
      name = "Knip repository dead code";
      entry = "./node_modules/.bin/knip";
      files = "(^package\\.json$|^tsconfig\\.json$|^knip\\.json$|\\.(ts|tsx)$)";
      pass_filenames = false;
      language = "system";
    };

    a-deadcode-production = {
      enable = true;
      name = "Knip production dead code";
      entry = "./node_modules/.bin/knip --config knip.production.json --production";
      files = "(^package\\.json$|^tsconfig\\.json$|^knip\\.production\\.json$|\\.(ts|tsx)$)";
      pass_filenames = false;
      language = "system";
    };

    a-package-metadata = {
      enable = true;
      name = "Package metadata agreement";
      entry = validator "scripts/validate/package-metadata.sh";
      files = "^(package\\.json$|LICENSE$)";
      pass_filenames = false;
      language = "system";
    };

    typecheck = {
      enable = true;
      name = "TypeScript typecheck";
      # Plain tsc does not look into the projects that `references` lists, and is green. The script does,
      # in a commit only the changed ones and those that use them. One project never starts it. Verbose, because
      # pre-commit hides what a green hook says: here the projects that the commit leaves to CI.
      verbose = true;
      entry = ''${packages.atomiutils}/bin/bash -c '${packages.atomiutils}/bin/grep -q "\"references\"" tsconfig.json && exec ${packages.bun}/bin/bun ./scripts/local/typecheck.ts; exec ./node_modules/.bin/tsc --noEmit' '';
      files = "(^bun\\.lock$|^package\\.json$|(^|/)tsconfig[^/]*\\.json$|\\.(ts|tsx|mts|cts)$)";
      pass_filenames = false;
      language = "system";
    };
  };
}
