# 12. The iOS app saves a finished workout on the phone first and sends it once

Date: 2026-12-31

## Status

Accepted, not yet built. Decided in #203.

## Context

Logging in a gym without signal is the main reason for the native app (#195). Only workout logging
works offline; everything else is online-only with cached reads.

Three facts about the API shape the design:

- `POST /workouts` creates a new workout on every call. If the answer is lost, a retry creates a
  second one, and applies "update plan" or "save as Vorlage" twice.
- It answers 404 when something the workout refers to is gone. A custom Übung, Zyklus or Vorlage
  deleted on the web while the workout waits on the phone would cost the user the workout.
- It answers 400 when `order` disagrees with array position. Such a request never succeeds, however
  often it is retried.

## Decision

**Every workout finished in the app is written to the phone first and sent from there, online or
offline.** "Beenden" never waits for the network. The request is frozen at that moment: `date`,
`localDate`, `order` and all values are fixed and never recalculated when sending.

**The phone generates the workout's id.** `POST /workouts` takes an optional `id`. If the user
already has a workout with that id, the server returns it and writes nothing.

**A request with an `id` is saved tolerantly.** The user is no longer at the screen to fix it, so
missing references are dropped and reported instead of refused. Requests without an `id` (the web)
keep today's errors.

**A refused workout is kept, not retried in a loop.** The user can try again or discard it.

**Unsent workouts belong to an account and outlive its session.** Logout, "log out on all devices",
a password change and expiry never delete them.

**There is no conflict handling.** The last write to arrive wins. Workouts logged on the phone and
the web on the same day are both kept.

**Storage is one JSON file per workout**, not a database.

The full sync contract is in the resolution of #203.

## Consequences

- An unsent workout cannot be edited or deleted. The server may already have it, and would ignore a
  second version with the same id.
- The server must keep accepting requests written by older app versions, without a time limit
  ([ADR-0016](0016-old-app-versions-are-served-through-converters.md)).
- Until a workout is sent, the web does not know about it and still recommends today's workout.
- "Today's workout" and the "last performance" order get a second implementation on the phone, since
  the server cannot count workouts it has not received. Both sides need the same test cases (#240).
- Someone who finishes offline and does not reopen the app may have the workout sent much later: iOS
  does not guarantee background work.
- Deleting the app deletes unsent workouts.
- If the answer to a tolerant save is lost, the retry returns the stored workout without the list of
  what was dropped, so the user is not told.
- If a workout is deleted on the web just before the phone resends it, it comes back.

## Rejected alternatives

- **An `Idempotency-Key` header.** There is no standard for it, and it needs a table and a retention
  period. The id gives the same result with neither.
- **Rebuilding the request when sending.** Allows later edits, but risks recalculating the day or the
  content.
- **Refusing and asking the user to fix it.** Puts a repair screen in front of someone whose training
  is over, for a cause the server can resolve.
- **SwiftData or another database.** There are only a handful of small records, and JSON arrays keep
  the order the API demands. SwiftData does not order relationships by itself.
- **A background `URLSession`.** It survives the app being closed, but the 15-minute access token has
  usually expired by the time the connection returns.
