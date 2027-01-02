# AGENTS.md

This repository is the source for every PostShiba SDK. Each one lives in `packages/<name>`. The `postshiba/postshiba-*` repositories are one-way mirrors.

- Read `CONTRACT.md` before changing client behavior. Shared fixtures are in `fixtures/catalog`.
- Tests mock HTTP. Never call the production API from a test.
- Leave publishing to a maintainer. Do not run `script/split-push` or pass `--publish` to `script/npm-publish` or `script/crate-publish`.

## Cursor Cloud specific instructions

Run commands from the repository root. In a multi-repo environment that is `/agent/repos/sdks`.

### Setup

`.cursor/environment.json` runs `.cursor/install.sh` during each environment build. It installs every toolchain and dependency and warms the build caches. It needs no secrets.

Rerun it when a toolchain or dependency is missing, or after you change a manifest or lockfile. It is idempotent and accepts package names, so on an unprepared VM set up only what you need:

```sh
.cursor/install.sh ruby go
```

### Build, test, and lint

```sh
script/check test go          # one action, one package
script/check all python ruby  # build, test, and lint
script/check                  # everything, about a minute when warm
script/check exec script/test # any command with the SDK toolchains on PATH
```

Check the packages you touched. Run the full sweep only for contract-wide changes. `script/check --help` lists the package names.

The toolchains live in `~/.local/share/postshiba-sdks`, apart from other repositories on the same VM. Plain commands such as `cargo test` or `mix test` usually find them inside this checkout. If one picks the wrong version, run `. .cursor/env.sh` first.

### Other checks

- `python3 script/contract-check` is the only CI job. It compares `CONTRACT.md` with the live OpenAPI document, so it can fail because the API changed.
- `script/npm-check` verifies the npm tarballs. Run it after changing a JavaScript package's exports or build.
- `script/crate-publish` without flags dry-runs the crates.io release of `packages/laravel-rust`.
- `sh packages/blood/test` covers Blood, which `script/test` leaves out. After a contract change, run `python3 packages/blood/generate.py`.

### Maintenance

When you add a package or raise a toolchain requirement, update `.cursor/install.sh` and `script/check`. Logs from the last install are in `~/.local/share/postshiba-sdks/logs`.
