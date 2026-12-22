# Build Helpers

The [shared flake module](./flake-options.md) passes these builders to every `perSystem` module as `helpers`:

```nix
perSystem =
  { helpers, ... }:
  {
    services.api.package = helpers.buildRustService { ... };
  };
```

Helpers build with your flake's `pkgs`, which comes from kennel's nixpkgs.

## `buildRustService`

Builds a Rust crate with [crane](https://crane.dev) and the dev shell's nightly toolchain and build settings, caching dependencies separately from the build.

### `src`

Crate or workspace root. Only Cargo-relevant files and `extraSources` enter the build.

Type: `path`, required

### `pname`

Package name. When unset, it is read from the `pname` field of `Cargo.toml`. A workspace has a virtual manifest with no package name, so a workspace must set this explicitly.

Type: `nullOr str`, default: `null`

### `version`

Package version. When unset, it is read from the `version` field of `Cargo.toml`.

Type: `nullOr str`, default: `null`

### `paths`

Scopes `src` to just these workspace-member paths plus `Cargo.toml`/`Cargo.lock`, so changes elsewhere in the workspace don't invalidate the build.

Type: `nullOr (listOf str)`, default: `null`

### `extraSources`

Files or directories, relative to `src`, to keep in the build besides the Cargo sources. List files the build reads, such as files embedded with `include_str!` or `include_bytes!` and test fixtures.

Type: `listOf str`, default: `[ ]`

### `nativeBuildInputs`

Build-time tools, applied to both the dependency build and the final build. For example `pkg-config` or `makeWrapper`.

Type: `listOf package`, default: `[ ]`

### `buildInputs`

Libraries to link against, applied to both the dependency build and the final build. For example `openssl`.

Type: `listOf package`, default: `[ ]`

### `buildArgs`

Options forwarded to crane's `buildPackage`. `doCheck` defaults to `false` and `meta.mainProgram` to `pname`. `cargoExtraArgs` defaults to `"--locked"` and applies to the dependency build, clippy, and tests as well as the package. In a workspace, set it to `"--locked -p kennel"` to build one member.

The flake module adds the package's `passthru.checks` (clippy, [cargo-nextest](https://nexte.st), and [cargo-deny](https://embarkstudios.github.io/cargo-deny/)) to `checks` for every service, site, and tool, so nixbot runs them on every push. The other languages' linters and tests run in the `hooks` check (see [Continuous Integration](../guides/ci.md)).

The `deny` check runs `cargo deny check bans licenses`. Without a `deny.toml` in `src`, it uses kennel's default, which:

- Allows common permissive licenses, plus the licenses in the project's own `license` field (`workspace.package.license` or `package.license` in the root `Cargo.toml`)
- Skips workspace crates with `publish = false`
- Bans `openssl`, `openssl-sys`, and `native-tls`. Use [rustls](https://github.com/rustls/rustls) for TLS instead
- Bans `ring`. Use [aws-lc-rs](https://github.com/aws/aws-lc-rs) for cryptography instead

A `deny.toml` in `src` replaces the default entirely. To change it, copy the default and add your project's license to `licenses.allow`.

With `scottylabs.postgres.enable`, the `test` check and the `mutants` build start an empty PostgreSQL server in the build sandbox and export `DATABASE_URL` and `PGUSER` for tests that need a database. cargo-nextest runs tests in parallel, so each test that uses the database must isolate itself, for example by creating its own schema and dropping it when it finishes.

The package also carries `passthru.mutants`, which runs [cargo-mutants](https://mutants.rs) on demand with `nix build .#<target>-mutants` for each service and tool. cargo-mutants makes small changes to the code, such as replacing a function body with `Ok(())`, and fails if the tests still pass under cargo-nextest for any of them.

It mutates the whole workspace regardless of `cargoExtraArgs`. Exclude generated code and other files you don't test in `.cargo/mutants.toml` (see [filtering files](https://mutants.rs/skip_files.html)). If `.gitignore` lists `.cargo/`, replace it with `.cargo/*` and `!.cargo/mutants.toml` so the file is committed:

```toml
exclude_globs = ["crates/entity/**"]
```

Type: `attrs`, default: `{ }`

```nix
helpers.buildRustService {
  src = ./.;
  pname = "kennel";
  version = "0.1.0";
  buildArgs.cargoExtraArgs = "--locked -p kennel";
}
```

## `buildDenoTask`

Builds a Deno project, or a single member of a Deno workspace, that has npm dependencies, running a `deno task` and copying its output directory. On Linux it patches the prebuilt native addons and drops the musl variants, which cannot be patched against a glibc host.

If `deno.lock` pins JSR packages, `src` also needs the `deno.jsr.hash` beside it. The `deno-jsr-hash` commit hook writes it whenever `deno.lock` changes.

### `src`

Directory holding `deno.lock` and `deno.json`. In a Deno workspace this is the workspace root that holds the single `deno.lock`, and `cwd` selects the member to build.

Type: `path`, required

### `cwd`

Subdirectory of `src` to build in, for a Deno workspace member. `"."` builds `src` itself. When set, `src` is the workspace root holding the shared `deno.lock`, and the task runs from `src/<cwd>`, so `output` and `entrypoint` resolve relative to the member.

Type: `str`, default: `"."`

### `pname`

Package name.

Type: `str`, required

### `version`

Package version.

Type: `str`, default: `"0.1.0"`

### `task`

The `deno task` to run.

Type: `str`, default: `"build"`

### `output`

Directory the task emits, copied verbatim to the result.

Type: `str`, default: `"dist"`

### `entrypoint`

Passed to `deno install --entrypoint` so dependency resolution ignores dependencies not reachable from it, such as test-only dependencies.

Type: `nullOr str`, default: `null`

### `compile`

Provision [denort](https://docs.deno.com/runtime/reference/cli/compile/) so `deno compile` runs inside the offline build sandbox. Enable when the task compiles a binary instead of emitting a `dist` directory.

Type: `bool`, default: `false`

```nix
helpers.buildDenoTask {
  src = ./sites/web;
  pname = "link-shortener-web";
  version = "0.1.0";
}
```

A workspace member builds from the workspace root that holds the shared `deno.lock`, with `cwd` selecting the member:

```nix
helpers.buildDenoTask {
  src = ./.;
  cwd = "apps/backend";
  pname = "housing-backend";
  entrypoint = "src/index.ts";
  compile = true;
}
```

## `buildPnpmPackage`

Builds a pnpm project, or a single member of a pnpm workspace, running a `package.json` script and copying its output directory. Dependencies are fetched with the integrity hashes in `pnpm-lock.yaml`, so a dependency without one, such as a tarball URL, fails the build. On Linux it patches the prebuilt native addons and drops the musl variants, which cannot be patched against a glibc host.

### `src`

Directory holding `pnpm-lock.yaml`. In a pnpm workspace this is the workspace root, and `cwd` selects the member to build.

Type: `path`, required

### `cwd`

Subdirectory of `src` to build in, for a pnpm workspace member. `output` resolves relative to it.

Type: `str`, default: `"."`

### `pname`

Package name.

Type: `str`, required

### `version`

Package version.

Type: `str`, default: `"0.1.0"`

### `script`

The `package.json` script to run.

Type: `str`, default: `"build"`

### `output`

Directory the script emits, copied verbatim to the result.

Type: `str`, default: `"dist"`

```nix
helpers.buildPnpmPackage {
  src = ./sites/web;
  pname = "link-shortener-web";
}
```

## `buildAndroidApp`

Builds a [Capacitor](https://capacitorjs.com) app's Android project into a release APK. To fill the Gradle lockfile, start it as `{}` and run from the repository root:

```bash
$(nix build .#checks.x86_64-linux.android.mitmCache.updateScript --print-out-paths)
```

### `src`

Workspace root holding `deno.lock`, the app, and each workspace member's `deno.json`.

Type: `path`, required

### `pname`

Package name.

Type: `str`, required

### `version`

Package version.

Type: `str`, required

### `app`

The Capacitor app's directory, relative to `src`.

Type: `str`, required

### `web`

The app's built web assets, usually a `buildDenoTask`.

Type: `package`, required

### `gradleDeps`

Gradle lockfile.

Type: `path`, required

```nix
helpers.buildAndroidApp {
  src = nativeSrc;
  pname = "quest-android";
  version = "0.1.0";
  app = "apps/mobile";
  web = mobile;
  gradleDeps = ./apps/mobile/android/deps.json;
}
```

## `buildIosApp`

Builds a Capacitor app for the iOS simulator with [xtool](https://xtool.sh/documentation/xtool/), from the Xcode project in `<app>/ios/App`. Xcode must be in the builder's Nix store; without it, the build fails with steps to add it.

Takes the arguments of `buildAndroidApp` except `gradleDeps`, plus:

### `swiftpmDepsHash`

Hash of the SwiftPM dependencies.

Type: `str`, required

```nix
helpers.buildIosApp {
  src = nativeSrc;
  pname = "quest-ios";
  version = "0.1.0";
  app = "apps/mobile";
  web = mobile;
  swiftpmDepsHash = "sha256-...";
}
```

## `buildPythonService`

Builds a [uv](https://docs.astral.sh/uv/) project into a virtual environment with [uv2nix](https://github.com/pyproject-nix/uv2nix), resolving every dependency from `uv.lock` as a Nix derivation. The result is a relocatable venv exposing each `[project.scripts]` entry under `bin/`, consumed as `${pkg}/bin/<script>`.

### `src`

Project root holding `pyproject.toml` and `uv.lock`. The package name is read from `pyproject.toml`.

Type: `path`, required

### `python`

The Python interpreter the environment is built against. Set `scottylabs.python.package` to the same interpreter so that the shell and the `hooks` check match the service.

Type: `package`, default: `pkgs.python3`

### `sourcePreference`

Whether dependencies come from prebuilt wheels (`"wheel"`) or are built from source (`"sdist"`). The build-system overlay is matched to this choice automatically.

Type: `str`, default: `"wheel"`

### `selectDeps`

Selects the locked dependency closure to install from the loaded workspace. Override to install an optional group, for example `ws: ws.deps.optionals.prod`.

Type: `function`, default: `ws: ws.deps.default`

### `overrides`

An overlay applied last over the Python package set, to supply system libraries or build tools uv2nix cannot infer for a package built from source (for example adding `pkgs.openssl` to `buildInputs`). Set `scottylabs.python.overrides` to the same overlay so that the `hooks` check can build the project's dev dependencies.

Type: `function`, default: `_final: _prev: { }`

```nix
helpers.buildPythonService {
  src = ./.;
}
```

## `buildZensical`

Builds a [Zensical](https://zensical.org) site to the result. The site is built to Zensical's default `site_dir`, so the config must not override it.

### `src`

Directory holding `zensical.toml` and the docs it points to.

Type: `path`, required

### `name`

Derivation name.

Type: `str`, default: `"docs"`

```nix
helpers.buildZensical {
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./zensical.toml
      ./docs
    ];
  };
  name = "my-project-docs";
}
```

## `buildOptionsDoc`

Renders a module set's option declarations to a CommonMark reference with nixpkgs' `nixosOptionsDoc`, producing a single markdown file listing every option with its description, type, default, and a link to the declaring module. Both options reference pages in these docs are generated with it. Only declarations are evaluated, never the merged config, so an option whose `default` reads other config must set `defaultText`. Every documented option must have a `description`, or the build fails.

### `module`

Module (or import path) declaring the options.

Type: `module`, required

### `subtree`

Selects the options to document from the evaluated options tree.

Type: `function`, required

### `root`

Repo root. Declaration paths under it become source links relative to it.

Type: `path`, required

### `repoUrl`

Source browser base URL the declaration links point to.

Type: `str`, required

```nix
helpers.buildOptionsDoc {
  module = ./nixos;
  subtree = options: options.services.kennel;
  root = ./.;
  repoUrl = "https://git.cmu.dev/ScottyLabs/kennel/src/branch/main";
}
```
