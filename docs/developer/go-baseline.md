# Go baseline

This repository is the Go language foundation inherited by Go services,
operators, and library templates. It adds language machinery only; application
behavior, observability wiring, environment profiles, and publishing belong to
downstream nodes.

## Toolchain

The Nix shells provide Go (from the AtomiCloud registry, which pins the patch
level), golangci-lint, govulncheck, deadcode, staticcheck, gofumpt and
gotestsum. Dates and times of day use `cloud.google.com/go/civil`, pinned in
`go.mod` (`pins.go` keeps it there until code imports it).

## Repository shape

- `lib/` contains pure domain packages.
- `adapters/` contains dependency implementations.
- `cmd/manager/` is the single composition root and wires concrete adapters
  explicitly.
- `tests/unit/` imports domain packages only through their public API.
- `tests/int/` proves adapters against real dependencies with envtest and
  testcontainers-go.
- `tests/sit/` exercises compiled artifacts from a client's perspective.

## Commands

- `task setup` installs modules and synchronizes vendored skills.
- `task build` creates `dist/manager`.
- `task typecheck` compiles source packages without running tests.
- `task test`, `task test:unit`, `task test:int`, and `task test:sit` run the
  tiered suites; `task test:sit` runs the compiled-manager journey.
- `task test:coverage`, `task test:unit:coverage`, and
  `task test:int:coverage` enforce the scoped ledgers.
- `task test:unit:watch` watches the unit tier.
- `task test:unit:quick` is feedback while you work: Go remembers a passed test
  and runs it again only when its code, or a file or variable it reads, changed.
  It has no coverage gate; `task test:unit:coverage` stays the check.
- `task vuln` scans dependencies with govulncheck.
- `task deadcode:strict` runs the four blocking staticcheck/deadcode passes:
  whole repository and production only, for each tool.
- `task deadcode` writes the nonblocking LLM review feed to
  `reports/deadcode-llm.txt`.
- `task run -- --help` runs the manager from source.
- `task preview -- --help` runs the compiled manager artifact.
- `task operator:generate` regenerates the CRDs, RBAC and deepcopy from the Go
  types and markers.
- `task operator:e2e` runs the k3d end-to-end journey on a throwaway cluster.
- `task up` and `task down` manage the local MinIO ledger dependency.

There is deliberately no `task dev`: the manager is exercised through its tiers
and the k3d journey, so an Air hot-reload loop would add machinery without a
real use case.

## Test and coverage law

Every `*_test.go` file, `export_test.go` included, must declare a package ending
in `_test`; golangci-lint's `testpackage` linter enforces it.
In a commit the golangci-lint hook looks at the packages you changed and at every
package that imports them (`scripts/local/changed-packages.sh`); CI looks at all.
Unit coverage includes only `lib/**` and must be
100%. Integration coverage includes only `adapters/**`; the operator lowers that
threshold because defensive transport-error branches of the reconcilers and the
S3/MinIO ledger store are not reachable with real dependencies. The checked-in ledger is `.config/go-base.coverage.yaml`. Each tier
writes its own profile: `reports/unit/coverage.out` and
`reports/integration/coverage.out`.

## Deadcode and vulnerability law

Four independently invoked strict components cover unused code: staticcheck and
deadcode each run once with test analysis/reachability enabled and once against
production packages only. The production deadcode component therefore rejects
a symbol reachable only from tests. None of the components has an exclusion
list. Govulncheck is a blocking CI-only job.

## Docker and Helm

The Dockerfile builds a static binary and runs it from
`gcr.io/distroless/static-debian12:nonroot` as UID/GID 65532. The root chart is
the operator manager chart: CRDs (plain templates), RBAC, the manager
Deployment, a secured metrics Service and the observability pack
(ServiceMonitor, GrafanaAlertRuleGroup and a Grafana dashboard).

## Template-maintenance boundary

Downstream authors may adapt package/module identity, sample domain code,
coverage thresholds after adding real surface, the Docker entrypoint and chart
metadata. They must preserve black-box tests, tier scoping,
all four staticcheck/deadcode components, the CI-only vulnerability gate, one
composition root, distroless nonroot runtime policy, and generated hook/probe
coverage.
