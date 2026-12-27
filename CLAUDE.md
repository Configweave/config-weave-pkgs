# CLAUDE.md

Follow [AGENTS.md](AGENTS.md) for the branch and pull request workflow,
commit subjects, validation, convergence tests and releases.

## Project Purpose

**config-weave-pkgs** is the standard package library for Config Weave: Linux,
Windows and SQL Server. It is a pure data/content repo — no Rust, no build. The
authoritative reference for what each package offers is `README.md`; read it
before adding or changing a package.

Config Weave v1 loads packages from a playbook's local `pkgs/` directory only,
so this library is vendored into a playbook by copying or symlinking individual
`pkgs/<name>` directories. That is deliberate: it requires no loader changes.

## Layout

Every package follows the same fixed layout — wscript sources use the `.ws`
extension, matching config-weave and vmlab:

```
pkgs/<name>/
  package.wcl               # resource, gatherer and test declarations
  resources/<r>.ws          # exports check() and apply()
  gatherers/<g>.ws          # exports gather()
  tests/<t>.ws              # optional verify() / scenario drivers
```

The `just` modules in `.just/` import helpers from `.just/shared.just`.

`playbook.wcl` at the root is the validation/documentation harness only — two
`gather` blocks and one container-safe `baseline` play. It is not part of the
public docs surface, which is why every docs command passes `--pkg-only`.

`weave.wscripti` and `wscript.toml` give the wscript LSP the exact host API.
Regenerate them with `just wscripti` after a config-weave upgrade — it rewrites
both tracked files, so never run it inside a check pipeline.

Rendered docs (`docs/`) are generated from `package.wcl` metadata and are
gitignored, so a package's documentation *is* its doc cells in `package.wcl`.

## Conventions

- **Removal is `ensure = :absent`** on the same resource that creates the thing.
  Every install/remove resource takes an `ensure` param (`:present`, the
  default, or `:absent`) instead of a separate `*_absent` resource. `ensure` is
  a **symbol**, so it must be written `:absent` — the string spelling
  `"absent"` is a validation error. Every symbol param declares its legal
  values.

## Adding a resource or module

Declare the resource, its parameters and its script path in `package.wcl`.
Implement `check()` and `apply()` in the resource script. Put shared
wscript modules in `lib/<module>.ws` within the package and import them
with `use <module>`. See `pkgs/linux_certs/lib/common.ws` and
`pkgs/linux_certs/resources/private_key.ws` for an example.

Include the package documentation and a test declaration covering the
behavior. Use a verification script in `tests/` when the test needs
additional assertions. Update the package entry in `README.md` when
its public behavior changes.
