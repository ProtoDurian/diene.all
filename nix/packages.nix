{
  atomi,
  pkgs-2605,
  pkgs-unstable,
}:
let
  all = rec {
    go-base = (
      with pkgs-2605;
      {
        deadcode = gotools;
        staticcheck = go-tools;
        inherit
          gofumpt
          golangci-lint
          gotestsum
          govulncheck
          ;
      }
    );

    # ### operator-template
    # #### source: operator-template
    operator = (
      with pkgs-2605;
      {
        controller-gen = kubernetes-controller-tools;
        # etcd, kubectl and kubernetes (kube-apiserver) are for envtest: pinned here, so
        # no test downloads them (M14). The shell hook names them; they are not on PATH.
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

    atomipkgs = (
      with atomi;
      {
        inherit
          atomiutils
          cyanprint
          dlint
          go-validator
          infralint
          infrautils
          releaser
          skills-sync
          ;
      }
    );
    nix-unstable = (with pkgs-unstable; { go = go_1_26; });
    nix-2605 = (
      with pkgs-2605;
      {
        inherit
          actionlint
          git
          go-task
          infisical
          nix
          pre-commit
          shellcheck
          treefmt
          ;
      }
    );
  };
in
with all;
nix-2605 // nix-unstable // atomipkgs // go-base // operator
