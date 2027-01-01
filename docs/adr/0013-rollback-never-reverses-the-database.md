# 13. Rollback never reverses the database

Date: 2027-01-01

## Status

Accepted, not yet built. Decided in #207.

## Context

Today migrations run when the backend container starts. On Google Cloud (#205) the same images go to
staging and then, after approval, to production, and a bad release has to be undone quickly.

Prisma migrations have no automatic way back. Reversing one by hand under pressure can lose data
that users wrote after the release.

## Decision

**Migrations run as their own step before the new version goes live.** If they fail, the old version
keeps running.

**Rollback switches back to the previous version and leaves the database as it is.** Every migration
must therefore also work with the version before it. Removing or renaming a column takes two
releases: the first stops using it, the second removes it.

## Consequences

- Undoing a release is fast and never loses data.
- A schema cleanup has to wait for the next release.
- Going back more than one release is only safe if no migration in between removed something the older
  version needs.
- This covers the server only. Old iOS app versions live much longer, see
  [ADR-0016](0016-old-app-versions-are-served-through-converters.md).
