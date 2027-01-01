# 15. User-created foods and meals are private

Date: 2027-01-01

## Status

Accepted, not yet built. Decided in #209. Supersedes
[ADR-0003](0003-user-created-foods-and-meals-are-shared.md) and the orphaned-ingredient rule of
[ADR-0014](0014-deleting-an-account-removes-its-shared-content.md).

## Context

ADR-0003 shared every `USER` food and every meal with every user, so that one person's entry saves
the next person the work. That was decided for a handful of friends.

Two things changed. The app is going on the public App Store with open registration, so strangers
could write into data everyone sees. Guideline 1.2 then asks for a content filter, a report function
with timely responses, a way to block users and published contact details. None of that exists, and
one person would have to run it for as long as the app is listed.

The benefit also shrank: about 180k Open Food Facts products are imported, and a scan that finds
nothing locally is looked up there live.

## Decision

**A `USER` food and a meal are visible only to their creator.** To anyone else they do not exist: the
API answers 404, also when the id is used in a meal, a diary entry or a favourite. Only the catalogue
(`SEED` and `OPEN_FOOD_FACTS`) is shared, and it stays read-only.

**There is no verified flag and no moderation.** Nobody sees unreviewed data from someone else.

**A barcode is unique per user among their own, not deleted foods, and unique in the catalogue.** A
user may have their own version of a catalogue product. A scan checks the user's own foods, then the
catalogue, then Open Food Facts. Deleting an own food releases its barcode; a scan no longer restores
it.

**When this goes live, everyone gets their own copy of what they already use from someone else**: in
one of their meals, as a favourite, or in their diary. Their references then point to the copy.

## Consequences

- No row of one user refers to a food or meal of another. Deleting an account can therefore delete
  all of that user's foods and meals, without exception. This has to be live before account deletion.
- It also has to be live before the App Store release.
- A product missing from Open Food Facts has to be entered by each user who eats it.
- Friends can no longer use each other's meals. Sharing a meal by link, where the recipient saves an
  independent copy, is planned for after the first release.
- Guideline 1.2 does not explicitly exempt private content, so a small review risk remains. Contact
  details are published anyway.
- The two barcode indexes are partial, which Prisma cannot express. They are raw SQL, like the one
  for the active Zyklus.
- Sharing can be added again later. Taking shared data away from strangers would be much harder.

## Rejected alternatives

- **Keep sharing, with a verified flag.** Helps against wrong values but not with reporting and
  blocking, and needs someone to do the verifying.
- **Share after approval by the owner.** Survives neglect, but needs a review tool, and Guideline 1.2
  probably still applies.
- **Private foods, shared meals.** Meal names are free text too, and a shared meal reveals the
  private foods in it.
- **Sending a meal to another user inside the app.** Creates a way to contact strangers, so reporting
  and blocking would arguably be needed again.
