{
  packages,
  formatter,
  pkgs,
  pre-commit-lib,
  env,
}:
let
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
        "^infra/root_chart/"
        "^chart/"
        "^probes/fixtures/contracts-chart/templates/"
      ];
    };

    a-dlint = {
      enable = true;
      name = "dlint";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH ${packages.dlint}/bin/dlint lint'";
      pass_filenames = false;
      language = "system";
    };

    a-helm-lint = {
      enable = true;
      name = "Helm lint";
      entry = "${packages.infrautils}/bin/helm lint infra/root_chart";
      files = "^infra/root_chart/.*";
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

    a-wrapper-helm-docs = {
      enable = true;
      name = "Helm wrapper docs";
      entry = "${packages.atomiutils}/bin/bash ./scripts/validate/in-git.sh chart/README.md ${packages.infralint}/bin/helm-docs --chart-search-root chart";
      files = "^chart/.*";
      pass_filenames = false;
      language = "system";
    };

    a-wrapper-helm-lint = {
      enable = true;
      name = "Helm wrapper lint";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH bash scripts/validate/helm-wrapper.sh lint'";
      files = "^(chart/.*|config/.*|scripts/(local|validate)/.*)$";
      pass_filenames = false;
      language = "system";
    };

    a-wrapper-manifests = {
      enable = true;
      name = "Helm wrapper manifests";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH bash scripts/validate/helm-wrapper.sh manifests'";
      files = "^(chart/.*|config/.*|chart-checks\\.yaml|scripts/(local|validate)/.*)$";
      pass_filenames = false;
      language = "system";
    };

    # Generator hook: a stale committed schema turns pre-commit red.
    a-wrapper-values-schema = {
      enable = true;
      name = "Helm wrapper values schema";
      entry = "${packages.atomiutils}/bin/bash -c 'PATH=${envPath}:\$PATH bash scripts/validate/in-git.sh chart/values.schema.json bash scripts/validate/helm-wrapper.sh schema'";
      files = "^(chart/values\\.yaml|chart/values\\.schema\\.json|scripts/local/generate-chart-schema\\.sh)$";
      pass_filenames = false;
      language = "system";
    };
  };
}
