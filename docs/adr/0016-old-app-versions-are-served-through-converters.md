# 16. Old app versions are served through converters until they are dropped

Date: 2027-01-01

## Status

Accepted, not yet built. Decided in #213.

## Context

The web app is replaced with every deploy, so the API never had to serve an old client. An iOS app
stays on a phone until its user updates, and a finished workout can wait there for months before it
is sent (ADR-0012). Without a rule, the next ordinary API change breaks someone's app.

The API has no versioning and no machine-readable description. It also refuses unknown request
fields.

## Decision

**The API has one version number: 1, 2, 3. It goes up only for a breaking change.** Optional
additions need no new version. Removing or renaming something, adding a required field, changing a
meaning and **tightening a limit** are breaking.

**The server's main code knows only the newest version.** For each breaking change a small converter
translates requests and responses for older apps.

**Every app request names its API version and its app version.** The API version selects the
converters. The app version decides whether the app is too old, and shows who still uses what. The
web sends neither, always uses the newest API and is never blocked.

**An app version is supported for at least 12 months after its successor is fully released.** It may
be dropped earlier if nobody has used it for 30 days, or for a security hole or a bug that damages
data.

**A finished workout is accepted forever.** It is sent with the API version it was written in, also
after the app was updated, and the converters for that one request are never removed.

**An app that is too old keeps workout logging.** Everything that needs the server asks for the
update. Finished workouts wait on the phone.

**An automatic check blocks breaking changes.** Example requests and responses for every supported
API version are replayed on each pull request.

The full contract is in the resolution of #213.

## Consequences

- The first App Store release must already send both versions and handle "too old". A build without
  this can never be told to update.
- Each breaking change costs a converter and its examples until the version is dropped.
- A database column can be removed only when every supported API version can be answered without it.
  ADR-0013 still applies on top.
- The server is released before an app that needs it, and is not rolled back below that release
  afterwards.
- A wrong setting could lock everyone out, including an App Review reviewer. The server therefore
  ignores a minimum above the newest fully released App Store version.

## Rejected alternatives

- **No version number, only compatible changes.** Cheapest, but gives no overview of which app needs
  what, and no way out when something has to break.
- **The version in the URL (`/api/v1`).** Invites a second copy of every route.
- **Locking a too-old app completely.** It would take away logging in a gym without signal, where the
  user cannot update either.
- **Apple's lookup service for the newest version.** Its use by bundle ID is undocumented, and
  developers report answers that are hours old.
