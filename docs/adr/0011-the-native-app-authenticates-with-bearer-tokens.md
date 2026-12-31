# 11. The native app authenticates with bearer tokens; the web keeps cookies

Date: 2026-12-31

## Status

Accepted, not yet built. Companion to
[ADR-0004](0004-refresh-token-rotation-is-one-atomic-write-with-a-grace-period.md), which still
governs web sessions and the atomic rotation itself.

## Context

The native iOS app (#195) must not ask a user to log in again after the first time. Cookies
work with `URLSession` as they are (the #199 spike saved a workout with no backend change), but
the cookie jar is a file whose protection the app cannot choose.

The refresh expiry already slides: every rotation grants a new 30 days.

A phone can lose a refresh response: the server commits the rotation and the app is killed
before storing the successor. On next launch it presents the predecessor, long after the
5-second grace period, which ADR-0004 reads as theft. That ends the phone's session and every
other session not rotated since, the web included.

## Decision

**Transport.** The native app sends `Authorization: Bearer` and stores its Refresh-Token in the
Keychain. The web keeps its httpOnly cookies and CSRF double-submit.

- The app asks for tokens at login or registration and gets them in the response body. It sends
  the Refresh-Token in the body to refresh or log out. No cookies are set.
- Each `RefreshToken` row records whether its session is native.
- A refresh authenticated by the web cookie never returns a token in the body, so script
  injected into the web page cannot read one.
- A request with a bearer header is authenticated by that header alone: cookies are ignored,
  with no fallback, and only such requests skip `CsrfMiddleware`.

**Lifetimes.** Access token: 15 minutes, held in memory by the app. Refresh-Token: 1 year,
sliding, for native sessions; 30 days for web sessions.

**A lost response is retried, not punished (native sessions only).** A superseded token is
accepted again if it has not expired and its successor was never used (not rotated, not logged
out). The server cancels the unused successor and issues a new one, atomically.

- The predecessor's `replacedByTokenHash` moves to the new successor, so a second lost response
  can be retried too.
- The cancelled successor gets `revokedAt` but no `replacedByTokenHash`. It can never be
  retried: presenting it is reuse.

**Storage.** `AfterFirstUnlockThisDeviceOnly`, no iCloud Keychain sync. The app clears any
stored token on its first launch after installation.

**App behaviour.** One refresh in flight at a time; the successor is stored before it is used.

**Revocation.** A "log out on all devices" action on web and iOS, with no device list. Changing
the password still ends every session.

**Not in v1.** No biometric lock on app open, no App Attest.

## Consequences

- A new phone needs one login, even when restored from a backup.
- A stolen native token stays usable for longer. Theft of a predecessor whose successor is
  unused is detected at the real app's next refresh instead of at once.
- "Log out on all devices" takes up to 15 minutes to reach a device holding a live access token.
- The backend carries two transports on the same routes.

## Rejected alternatives

- **Cookies for the native app.** No backend change, but no control over how the token is
  protected on the device.
- **A wider grace period.** Does not help an app reopened the next day.
- **90 days of inactivity.** Still logs out someone returning from a long training break.
- **Face ID on app open.** Protects only against someone holding the unlocked phone. Can be added
  without backend changes, as a Keychain access control rather than an in-app check.
- **App Attest.** Much server work, says nothing about who the user is, and the web client would
  stay open.
