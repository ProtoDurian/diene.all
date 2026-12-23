{ pkgs, packages }:
with packages;
{
  dev = [
    obs
    prometheus.cli
    git
    go-task
    infisical
    releaser
  ];

  lint = [
    dashboard-linter
    actionlint
    dlint
    infralint
    pre-commit
    shellcheck
    skills-sync
    treefmt
  ];

  main = [
    bun
    cyanprint
    git
    nodejs
    releaser
    shellcheck
  ];

  releaser = [
    releaser
  ];

  system = [
    atomiutils
    infrautils
    nix
  ];
}
