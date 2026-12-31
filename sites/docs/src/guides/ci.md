# Continuous Integration

On each push and pull request, [nixbot](https://nixbot.scottylabs.org) builds every flake `check` on the build farm, pushes the results to the binary cache, and posts one commit status per check. nixbot picks up every repository in the organization with the `nixbot` topic, which is set automatically on repos registered in governance.

On every system in the flake's `systems`, the shared module checks:

- `devShell`: the dev shell, so developers on `x86_64-linux`, `aarch64-linux`, and `aarch64-darwin` can get it from the binary cache

On `x86_64-linux`, it also checks:

- `hooks`: every pre-commit hook your modules enable (formatting, linting, type-checking, tests), run in the build sandbox without network access. When `scottylabs.postgres` is enabled, it gets an empty PostgreSQL database in `DATABASE_URL`. A few hooks run elsewhere instead:
  - Clippy, `cargo-nextest`, and `cargo-deny` run in the Rust checks below
  - semgrep runs in the network checks below
  - The commit message hooks run only locally
- `clippy`, `test`, and `deny` for each `buildRustService` target, built against its cached dependencies. `test` also gets an empty PostgreSQL database in `DATABASE_URL` when `scottylabs.postgres` is enabled. cargo-mutants runs only on demand (see [`buildRustService`](../reference/build-helpers.md#buildrustservice))
- `kennel`: the deploy manifest, which builds every service and site
- `<target>-<check>`: each check a target adds in its `checks`

Tests within a check run in parallel against its one database, so each test that uses it must isolate itself, for example by creating its own schema and dropping it when it finishes.

## Network checks

Checks that need the network run on Forgejo Actions instead. Create `.forgejo/workflows/ci.yml`:

```yaml
name: CI

on:
  push:
    branches: [main, staging, dev]
  pull_request:

jobs:
  checks:
    uses: ScottyLabs/kennel/.forgejo/workflows/checks.yml@main
```

Governance requires the resulting `CI / checks` and `CI / checks-1` statuses, along with `nixbot/nix-eval`, before anything merges into `main`.

The workflow runs `nix run .#ci`, which runs every check in `scottylabs.ci.checks`. These always include:

- [osv-scanner](https://github.com/google/osv-scanner), for known vulnerabilities in the lockfiles
- [semgrep](https://semgrep.dev), for insecure patterns in the code
- [lychee](https://lychee.cli.rs), for broken links in Markdown, HTML, and text files

[vulnix](https://github.com/nix-community/vulnix) can also scan the runtime closure of everything in `scottylabs.security.vulnix.packages`, which includes each service, site, and tool, once `scottylabs.security.vulnix.enable` is set.

Add a check of your own as a shell script:

```nix
scottylabs.ci.checks.openapi = "curl -fsS https://api.example.org/openapi.json | diff - openapi.json";
```

## Custom workflows

nixbot's checks run in the build sandbox without secrets. A job that needs secrets while it runs, such as a scheduled scraper, runs on Forgejo Actions and resolves a `ci` profile, which signs in to OpenBao with the job's OIDC token. Add the profile to `secretspec.toml`:

```toml
[providers]
openbao-ci = "openbao://secrets.scottylabs.org/secret?auth=jwt&role=ci&audience=openbao"

[profiles.ci.defaults]
required = false
providers = ["openbao-ci"]

[profiles.ci]
CMU_LDAP_PASSWORD = { description = "CMU directory bind password", required = true }
```

The token reads the project's `ci` profile and none of its other profiles, so `required = false` keeps the secrets inherited from `[profiles.default]` from failing resolution, and each secret the job actually needs is marked `required = true`. Then add the job:

```yaml
name: Scrape

on:
  schedule:
    - cron: "0 6 1 * *" # monthly

jobs:
  scrape:
    runs-on: native
    enable-openid-connect: true
    steps:
      - uses: https://code.forgejo.org/actions/checkout@v7

      - name: Scrape
        run: SECRETSPEC_PROFILE=ci nix develop --command cargo run -p scraper
```
