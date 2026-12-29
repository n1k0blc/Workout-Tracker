# Throwaway spike: set logging in SwiftUI (#199). Do not merge.

## Run on an iPhone (iOS 26 or later)
1. Plug the iPhone into the Mac and tap "Trust". On the iPhone: Settings > Privacy & Security > Developer Mode, on.
2. `open Spike.xcodeproj`. In Xcode > Settings > Accounts, sign in with the Apple ID of team 7G76GKBAND.
3. Pick the iPhone as run destination and press Run.
4. Sign in with your normal account. The default server is the Pi. **Saving writes a real workout.**

For a local backend, Debug builds in the simulator
auto-sign-in when `SPIKE_API`, `SPIKE_EMAIL` and `SPIKE_PASSWORD` are passed as `SIMCTL_CHILD_*`.

## In scope
Login, today's plan or a Vorlage, per-side sets, warm-up, log/undo (tap or swipe), delete/add set,
order and set guards, rest timer, haptics, keyboard stepping, reorder, draft restore, save.

## Left out
Add/replace exercise, gym picker, lbs, last-performance prefill, past workouts, 5-hour prompt,
blueprint/template write-back, English. The rest timer only buzzes while the app is on screen.

## Observations from the agent build (simulator only)
- First build compiled on the first attempt, no Xcode project generator needed.
- Two bugs that compiled cleanly and only showed by running:
  select-all on focus silently did nothing; after restoring a draft the server setting was
  never applied, so a local test POST went to the Pi (rejected with 403, nothing written).
- Saved workout checked in the local database: warm-up without RIR, per-side columns, rest, completedAt.
- Reorder sheet opens; dragging in it was not exercised. Haptics cannot be judged in a simulator.

## API seen from Swift
- Cookie auth works with URLSession as-is, but CSRF double-submit means reading `csrf_token`
  out of the cookie jar and echoing it on every write.
- `GET /workouts/suggested` answers "nothing" with an empty body, not `null` JSON.
- Sets carry aggregate and per-side fields; the client must send both sides for unilateral.
- Completeness, set guards, rest attribution and warm-up/RIR rules live only in the web client;
  iOS has to reimplement them.
- `GET /workouts/cycle/workouts` has no exercises, so starting another cycle day needs a second call.
- Errors arrive as codes, which is what a native client needs.
