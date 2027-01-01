# 17. The web shows training data and never changes it

Date: 2027-01-01

## Status

Accepted, not yet built. Decided in #215. Replaces the plan to keep the full web app on desktop and
on every phone except iPhones.

## Context

The web app is the whole product today. Once the iOS app ships, every feature that changes data would
exist twice. The #199 spike showed what that means: the rules for logging a set live only in the web
client, so iOS becomes a second implementation of them.

The earlier plan kept the full site, mainly so that friends with an Android phone are not locked out.

## Decision

**The web shows training data and manages the account. It never creates or changes training or
nutrition data.** This is the same on every device. The one exception is the first gym, entered at
registration.

Analytics, Zyklen and Verlauf stay as read-only views, and so do registration, login and the account
settings. Everything else moves to the iOS app. The start page becomes a product page for the app.

**Only the web screens go. The API keeps its write endpoints**, because the iOS app uses them.

**The switch happens in two steps.** The product page goes live with the App Store release. The
editing screens go at most 8 weeks later, or earlier once every active user who is moving has logged
a workout in the app.

## Consequences

- Without a supported iPhone or iPad, nobody can log anything. This is accepted.
- After the switch there is no second way to log if the iOS app has a serious bug. The weeks between
  the two steps exist for that reason.
- The rules for logging a set end up in one client again, the iOS app.
- New features that change training or nutrition data are built for iOS only. Account features, such
  as password reset and deletion, are built for both.
- An unfinished web workout is lost at the switch, because it exists only in that browser. The
  editing screens announce the date beforehand.

## Rejected alternatives

- **Keep the full web app.** Every change to logging, Zyklen and Ernährung would be built twice, by
  one person.
- **Full site on desktop, reduced site on phones.** Same double work, plus unreliable device
  detection.
- **No web app, only a product page.** Charts are easier to read on a large screen, and account
  deletion and password reset should work without the app.
