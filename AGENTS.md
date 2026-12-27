# Contributing to config-weave-pkgs

Start a branch from `next` and open a pull request into `next`. See
[CLAUDE.md](CLAUDE.md) for package layout and resource conventions.

Use Conventional Commit subjects scoped by package, for example
`feat(windows_iis): add a site binding`. Mark breaking changes with
`!` before the colon, as in `fix(linux_files)!: require absolute paths`.
The release workflow derives the version from commit subjects.

## Validate every change

Use the Config Weave release pinned by `config_weave_version` in
`justfile`. With Cargo installed, run `just install-tool` and put Cargo's
binary directory on `PATH`. To work with a local build instead, set
`CONFIG_WEAVE` to its executable path.

From the repository root, run `just ci::check`. The recipe in
`.just/ci/mod.just` runs `config-weave validate .` to parse WCL, check
schemas and compile the Jarrah scripts for every package and the harness
playbook.
The top-level `just check` and `just validate` currently run the same
validation. It needs no network, VM or elevated privileges.

## Test resource changes

Validation alone cannot prove convergence. When adding or changing a
resource, run its tests before merge. Use one `package:test` filter per
run on a machine with the tools. For example, from the repository root:

```sh
config-weave test . linux_files:template_renders
```

Every test requires vmlab and KVM. Tests declaring `image` boot an OCI
image in a micro-VM and need no template. Tests declaring `template` and
multi-VM scenarios also need the templates they name. See
[Development](README.md#development) for Windows guest requirements.
Avoid unfiltered runs, which include every test and scenario. The
`mssql:win_bi` scenario alone can take about an hour.

Keep setup small because package installs can take minutes.
`config-weave check` and the test runner check all steps against the initial
state. During `config-weave apply`, each step is checked after the steps
it `requires` have run. The test protocol applies twice to verify
idempotence, so do not add a duplicate step. Include each test's summary
and any failures in the pull request.

## GitHub checks and releases

Manually run the [Release workflow](.github/workflows/release.yml) on
`next` and merge `next` into `main` after GitHub checks pass. The workflow
runs validation on manual dispatch and pushes to `release/**` and `main`.
It does not run automatically on pull requests or pushes to `next`.

Only pushes to `main` also run the version job. Once checks pass, the
workflow tags HEAD and publishes a GitHub release if the HEAD commit
has a `pre-release: true` (vX.Y.Z-alpha) or `release: true` (vX.Y.Z)
trailer.
