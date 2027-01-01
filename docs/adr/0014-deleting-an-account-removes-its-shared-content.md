# 14. Deleting an account removes its shared content

Date: 2027-01-01

## Status

Accepted, not yet built. Decided in #208. Changes one rule of
[ADR-0003](0003-user-created-foods-and-meals-are-shared.md): shared rows no longer simply outlive
their creator's account.

The rule that keeps a Lebensmittel as an ingredient in another user's Mahlzeit is superseded by
[ADR-0015](0015-user-created-foods-and-meals-are-private.md). Foods and meals become private first, so
every Lebensmittel of the user is deleted. The rest of this ADR stands.

## Context

The App Store requires account deletion inside the app (Guideline 5.1.1(v)). Apple expects content
the user shared with others to be deleted too. The only exception it names is data the law requires
us to keep; it does not mention anonymizing.

`Food` and `Meal` are shared with every user, and `createdById` is nullable so that the rows survive
their creator. Deleting all of them would take ingredients out of other users' Mahlzeiten, and the
database refuses it (`MealItem.foodId` is `RESTRICT`). Diary entries are snapshots (ADR-0002) and do
not need either row.

## Decision

**Deletion is immediate and final.** The user confirms with their password. There is no grace period.

**Everything the user owns is deleted, including their Mahlzeiten and every Lebensmittel nobody else
needs.**

**A Lebensmittel used in another user's Mahlzeit stays only as an ingredient there.** It is
soft-deleted and loses its creator and its barcode. Nobody can search, scan, favourite or edit it.

**Backups are not edited.** Deleted data is gone from all copies within 40 days. The ID of each
deleted account is logged outside the database for that time, and the deletions are repeated after a
restore before the app goes back online.

## Consequences

- Other users' diaries and Mahlzeiten keep their values.
- The name of a kept ingredient stays visible in that Mahlzeit. Apple does not say whether this is
  acceptable, so some review risk remains.
- Clearing the barcode is required: a scan restores a soft-deleted Lebensmittel (ADR-0003). The next
  scan of that product creates a new one.
- A deletion by mistake cannot be undone.
- The email address can be registered again at once, as a new and empty account.
- Another phone cannot tell a deleted account from an ended session, so unsent workouts stay on it
  until a year without login or until the app is deleted.

## Rejected alternatives

- **Keep the rows without a creator**, as ADR-0003 planned. Contradicts Apple's expectation.
- **Delete every row.** Silently changes other users' Mahlzeiten.
- **Copy the Lebensmittel to the other user.** Publishes the deleted user's content again under
  someone else.
- **A recovery window.** Needs a hidden account state in every query, a cleanup job and email.
