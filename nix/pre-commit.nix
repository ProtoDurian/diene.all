{
  packages,
  formatter,
  pkgs,
  pre-commit-lib,
  env,
}:
let
  validator-runtime = pkgs.buildEnv {
    name = "workspace-validator-runtime";
    paths = [
      packages.bash
      packages.git
      packages.jq
      packages.ripgrep
      packages.yq-go
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gnused
      # ### nextjs-frontend-validator-runtime
      # #### source: nextjs-frontend
      # The chart-ownership guard renders the Garden app chart per profile.
      packages.kubernetes-helm
    ];
  };
  validator =
    command:
    "${packages.bash}/bin/bash -c 'export PATH=${validator-runtime}/bin; exec ${packages.bash}/bin/bash ${command}'";
  # toolchain-smoke asserts the DECLARED env lists actually provide their binaries.
  envPath = pkgs.lib.makeBinPath (env.system ++ env.main ++ env.lint ++ env.dev);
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

  hooks = {
    treefmt = {
      enable = true;
      package = formatter;
      # One process for all files, not one for each processor.
      require_serial = true;
      excludes = [
        "^\\.claude/skills/vendor/"
        "^Changelog\\.md$"
        "^docs/developer/CommitConventions\\.md$"
        "^infra/root_chart/"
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

    # The selector is directory-shaped on purpose: every standard under
    # docs/standards/ and every first-level skill trigger is linted, so adding a
    # topic needs no edit here. Vendored skills sit deeper than one level and are
    # ignored again by .markdownlint-cli2.jsonc.
    a-markdownlint = {
      enable = true;
      name = "Markdown lint";
      entry = "${pkgs.markdownlint-cli2}/bin/markdownlint-cli2";
      files = "^(CLAUDE\\.md|README\\.md|docs/standards/.*\\.md|observability/.*\\.md|probes/observability-.*\\.md|\\.claude/skills/[^/]+/SKILL\\.md|\\.claude/skills/(grafana-alert|grafana-alert-set|grafana-dashboards|grafana-runbook|observability-check)/.*\\.md)$";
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

    # -x + SCRIPTDIR: staged-file batching splits scripts from their sources,
    # so ShellCheck must follow source= directives itself.
    a-shellcheck = {
      enable = true;
      name = "Shellcheck";
      entry = "${packages.shellcheck}/bin/shellcheck -x --source-path=SCRIPTDIR";
      files = ".*\\.sh$";
      pass_filenames = true;
      require_serial = true;
      language = "system";
    };

    # ### bun-base-hooks
    # #### source: bun-base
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
      entry = "./node_modules/.bin/knip --config knip.json";
      files = "(^package\\.json$|^tsconfig\\.json$|^knip\\.json$|\\.(ts|tsx)$)";
      pass_filenames = false;
      language = "system";
    };

    a-deadcode-production = {
      enable = true;
      name = "Knip production dead code";
      entry = "./node_modules/.bin/knip --config knip.production.json";
      files = "(^package\\.json$|^tsconfig\\.json$|^knip\\.production\\.json$|\\.(ts|tsx)$)";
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

    # ### nextjs-frontend-hooks
    # #### source: nextjs-frontend
    a-chart-ownership = {
      enable = true;
      name = "Garden app chart ownership";
      entry = validator "scripts/validate/chart-ownership.sh";
      files = "^(infra/garden_app_chart/.*|scripts/validate/chart-ownership\\.sh)$";
      pass_filenames = false;
      language = "system";
    };

    a-i18n-keys = {
      enable = true;
      name = "i18n missing-key lint";
      entry = "${packages.bun}/bin/bun scripts/validate/i18n-keys.ts";
      files = "(^messages/.*\\.json$|^scripts/validate/i18n-keys\\.ts$)";
      pass_filenames = false;
      language = "system";
    };

    a-pure-renderer = {
      enable = true;
      name = "Pure-renderer arch lint";
      entry = "${packages.bun}/bin/bun scripts/validate/pure-renderer.ts";
      files = "^src/app/.*\\.tsx$";
      pass_filenames = false;
      language = "system";
    };

    a-forbidden-runtime = {
      enable = true;
      name = "Forbidden edge runtime";
      entry = "${packages.bun}/bin/bun scripts/validate/forbidden-runtime.ts";
      files = "^src/.*\\.(ts|tsx)$";
      pass_filenames = false;
      language = "system";
    };

    a-rebrand-static = {
      enable = true;
      name = "R21 rebrand static guard";
      entry = "${packages.bun}/bin/bun scripts/validate/rebrand-static.ts";
      files = "(^config/config\\.yaml$|^src/.*\\.(ts|tsx)$)";
      pass_filenames = false;
      language = "system";
    };

    a-wrangler-config = {
      enable = true;
      name = "Wrangler config + ISR bindings";
      entry = "${packages.bun}/bin/bun scripts/validate/wrangler-config.ts";
      files = "(^wrangler\\.toml$|^scripts/validate/wrangler-config\\.ts$)";
      pass_filenames = false;
      language = "system";
    };

    a-deploy-policy = {
      enable = true;
      name = "CloudflareDeploy promotion policy";
      entry = "${packages.bun}/bin/bun scripts/validate/deploy-policy.ts";
      files = "(^scripts/ci/.*\\.sh$|^\\.github/workflows/.*\\.ya?ml$)";
      pass_filenames = false;
      language = "system";
    };

    a-pwa-manifest = {
      enable = true;
      name = "PWA manifest metadata";
      entry = "${packages.bun}/bin/bun scripts/validate/pwa-manifest.ts";
      files = "(^config/config\\.yaml$|^src/app/api/manifest/route\\.ts$)";
      pass_filenames = false;
      language = "system";
    };

    a-config-schema-gen = {
      enable = true;
      name = "Config schema gen-check";
      entry = "${packages.bun}/bin/bun scripts/local/config-schema.ts --check";
      files = "(^config/schema\\.json$|^src/config/.*\\.ts$)";
      pass_filenames = false;
      language = "system";
    };

    # ### shared-hooks
    # #### source: shared
    a-claude-links = {
      enable = true;
      name = "CLAUDE link integrity";
      entry = "${pkgs.coreutils}/bin/env SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt ${pkgs.lychee}/bin/lychee --offline --no-progress CLAUDE.md";
      files = "^(CLAUDE\\.md|docs/standards/.*\\.md)$";
      pass_filenames = false;
      language = "system";
    };
  };
}
