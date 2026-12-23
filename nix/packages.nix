{
  atomi,
  pkgs-2605,
  pkgs-unstable,
}:
let
  all = rec {
    atomipkgs = (
      with atomi;
      {
        inherit
          atomiutils
          cyanprint
          dashboard-linter
          dlint
          infralint
          infrautils
          releaser
          skills-sync
          ;
      }
    );

    nix-2605 = (
      with pkgs-2605;
      {
        inherit
          actionlint
          git
          go-task
          go-tools
          gofumpt
          golangci-lint
          gotestsum
          gotools
          govulncheck
          infisical
          nix
          pre-commit
          prometheus
          shellcheck
          treefmt
          ;
      }
    );

    operator = (
      with pkgs-2605;
      {
        controller-gen = kubernetes-controller-tools;
        inherit
          bun
          etcd
          kubebuilder
          kubectl
          kubernetes
          setup-envtest
          ;
      }
    );

    nix-unstable = (
      with pkgs-unstable;
      {
        go = go_1_26;
      }
    );
  };
in
with all;
atomipkgs // nix-2605 // nix-unstable // operator
