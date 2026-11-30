# Preview Deployments

Every pull request and feature branch gets its own isolated deployment with its own database, cache, and URL.

## Lifecycle

1. PR opened: nixbot builds the PR merged into its target branch, and kennel provisions resources and deploys the `preview` profile. Each service and site is available at `{project}-{target}-pr-{number}.scottylabs.net`.
1. Push to PR: nixbot builds the new commit, rebuilding only derivations that changed, and kennel redeploys.
1. PR closed: kennel tears down all deployments for the branch, deprovisions resources (drops the database, flushes the cache, deletes the storage bucket), and removes the Caddy route.

## Status comments

After each successful PR deploy, kennel posts (and on subsequent deploys edits) a sticky comment on the pull request listing every service URL for that branch. When the PR closes and deployments are torn down, the comment is updated to reflect the teardown. Comments are identified by an HTML marker in the body so kennel can update the same comment instead of creating duplicates.

This requires the operator to configure `services.kennel.forgejo.apiTokenFile` with a Forgejo API token that has the `write:issue` scope. See the [NixOS Module reference](../reference/nixos-module.md#serviceskennelforgejoapitokenfile).

## Resource isolation

Each PR deployment gets, for every resource the project enables:

- Its own PostgreSQL database (`kennel_{project}_{branch}`)
- Its own SQLite file per service
- Its own Valkey server per service
- Its own Garage S3 bucket and API key

Connection strings are injected as environment variables. Your application code does not need to know whether it is running in production or a PR preview.

## Expiry

PR deployments that have had no activity for 7 days are hibernated: the process is stopped but the database is kept. After 30 days, the deployment and its resources are fully torn down.

## URLs

Preview URLs follow `{project}-{target}-pr-{number}.scottylabs.net` and all resolve through a single wildcard DNS record for `*.scottylabs.net`.
