# #675 Research: what can be tested without a Watch, and the Watch check plan

Planned 2026-12-22 for Apple Watch spec #343 (1.8.0), from the three research notes: [#670](670-watch-pro-purchase.md)
(Pro on a Watch), [#671](671-watch-data-sharing.md) (data between the iPhone and a Watch app) and
[#672](672-watch-getting-attention.md) (getting attention). Nothing here changes code, `project.yml` or a target.
Statements marked (reasoning) are my inference. One figure is measured on this Mac and says so; the rest of the cost
is an estimate and says so. The real-Watch device checks of #673 and #674 come first and are not repeated here.

## Short answer

- **Most of the Watch work is checked without a Watch.** The Pro rule, the snapshot, the Done queue, the iPhone's handling
  of a Done and the Watch's screens all run in unit tests or the Watch simulator. The tester's Watch is needed for what
  involves two real devices or the system's own choices: delivery, timing, forwarding, ringing, offline.
- **The tester is asked for four sittings, in this order:** (1) #673 and #674, already ticketed, on the current build;
  (2) the first Watch build, with the iPhone nearby; (3) the same build with the iPhone out of reach and the timing
  checks; (4) a final pass on the release candidate. Sittings 2 and 3 could be one if she has the time; they are split
  because 3 needs waiting and repeating, and the tester's go is needed for each (spec #343).
- **Recommended test matrix change: add a Watch build, not a Watch simulator run.** Building the Watch app for a Watch
  simulator on every `scripts/test.sh` run adds about 30 to 60 seconds (estimate). Booting and testing on a Watch
  simulator would add about 1 to 1.5 minutes more than that to the roughly 5-minute run (estimate, below).

## 1. What each tool can see

| Where | What it can see | What it can't |
|---|---|---|
| Unit tests (engine, on the Mac) | Pure logic: snapshot encode, decode and replace; `markDone` with a late, repeated or reordered Done; the Pro rule as a function of a fake `ProPurchasing`; the clock-skew rule for a Watch `doneAt` | Anything with a framework |
| Unit tests (app and Watch targets, with fakes) | The iPhone's receiver and the Watch's pending list behind a protocol seam for `WCSession`; the Watch `ProModel` with fake purchases (Pro, refunded, revoked, family) | The real `WCSession`, the real StoreKit sync |
| Watch simulator | Screens, text sizes, layout; a notification from a payload file with its buttons listed in the file ([#672](672-watch-getting-attention.md) section 1); StoreKit Testing for the Watch's own purchase read, if the simulator accepts a configuration (unconfirmed, [#670](670-watch-pro-purchase.md) section 4) | `transferUserInfo` ("The Simulator app doesn't support" it, [#671](671-watch-data-sharing.md) section 6); the system's choice of device; AlarmKit |
| Paired iPhone and Watch simulators | Possibly `updateApplicationContext` and `sendMessage` (the docs are silent: **try once**, don't rely on it). This Mac already has paired iPhone and Watch simulators (`xcrun simctl list pairs`), so pairing exists in Xcode 27; the two test simulators of the matrix are not paired with any Watch | Same as above |
| The tester's real Watch | Everything with two devices, real timing, the lock and wrist states, Focus, AlarmKit, App Store purchases | Nothing, but it costs a sitting |

## 2. The checks, each under one place

"Sim" is the Watch simulator, "Unit" is a unit test, "Watch" is the tester's real Watch. The sitting is in the last column
(1 to 4, above). The sources are the numbered open device checks in #670, #671 and #672.

### Unit tests (no Watch, no simulator)

| Check | Why it needs nothing more |
|---|---|
| Snapshot type: encode, decode, replace, latest wins | Pure Swift, engine tests on the Mac |
| Done from the Watch on the iPhone side: double Done, late Done, Done for a reminder deleted meanwhile, Done for a repeat's older occurrence | `markDone(_:occurrenceDueAt:doneAt:)` already ignores a late or repeated Done ([#671](671-watch-data-sharing.md)) |
| A Watch `doneAt` after the iPhone's `now` (clock skew) | The engine drops it; a test pins what the iPhone does then |
| The Watch's pending Done list: queued, in order, shown as "waiting for iPhone", cleared on acknowledgement | Behind a fake `WCSession` wrapper |
| Pro rules on the Watch: free shows the one line, Pro shows the list, refund or revoke goes back to one line with no alert | Fake `ProPurchasing`, the existing seam ([#670](670-watch-pro-purchase.md) section 5) |
| Quiet hours: nothing the Watch app adds is posted inside a window | Engine and fakes; only if a Watch ticket adds notifications |

### Watch simulator

| Check | Why the simulator is enough |
|---|---|
| Now and My Day list layout, empty state, long titles, the largest text size | Screens only; one real look in sitting 2 confirms the simulator's picture |
| The Watch's one-line "needs Pro" screen | Same |
| A notification from a payload file with Done, Stop and Open buttons listed in it | Shows the long look and button layout. It does **not** show what the button does, since the simulator doesn't know the iPhone app's actions |
| StoreKit Testing: the Watch app reads a purchase made in its own run | Only if the simulator accepts a configuration (unconfirmed): else it moves to the Watch column |
| Pairing a Watch simulator with an iPhone simulator, and whether the two share a StoreKit Testing purchase or a `sendMessage` | **Try once** on the first Watch build. A yes lets later tickets test more in simulators; a no changes nothing |

### Real Watch

| Check | Why a simulator can't | Sitting |
|---|---|---|
| Forwarding of ordinary, Time Sensitive and alarm nudges under iPhone locked, unlocked and in use, Watch worn and unlocked, off the wrist, and Mirror or Custom | The system's choice of device, the wrist and lock states | 1 (#673, #674) |
| Done, Stop and Open on a forwarded notification and on an alarm, which app Open opens, what is left ringing | AlarmKit and forwarding aren't in simulators (`AGENTS.md`, Testing) | 1 |
| An alarm came through as a notification, not an alarm, on a Watch | Same | 1 |
| Focus on the iPhone only, then on the Watch only | Whether one device's Focus filters the other isn't documented | 1 |
| The Watch app installs with the iPhone app from TestFlight, launches, and shows the list | A dependent app can't launch until the iPhone app is installed | 2 |
| `updateApplicationContext`: the Watch list matches the iPhone after a create, edit, Done and delete, and how long it takes | `WCSession` between real devices ([#671](671-watch-data-sharing.md) section 6) | 2 |
| A Done on the Watch, iPhone nearby: reminder done on both, nudges stop on both, the alarm or notification goes quiet on the iPhone | Real delivery and the engine on a real iPhone | 2 |
| Pro bought on the iPhone shows on the Watch app: how soon, running and cold; a Restore on the iPhone; offer-code (TestFlight tester) Pro | Whether a dependent app's StoreKit 2 read sees the iPhone's purchase ([#670](670-watch-pro-purchase.md) items 1, 2, 3, 5) | 2 |
| Double tap on the Watch: which action runs | Hardware gesture, and the Watch model must support it (record the model) | 2 |
| `transferUserInfo`: a Done with the iPhone locked, in Low Power Mode, Bluetooth off, out of range, after a restart; whether it launches the iPhone app; how long it waits | Not supported in the simulator ([#671](671-watch-data-sharing.md) items 4, 6) | 3 |
| A Watch with no iPhone nearby: the Pro state it shows with and without a purchase seen before | StoreKit cache and offline behaviour ([#670](670-watch-pro-purchase.md) item 3) | 3 |
| A sandbox refund reaches the Watch | `DebugProRefund` is iPhone-only; a sandbox refund is a device test | 3 |
| Smart alarm session, own Watch notification, battery, sound of the alert | **Only if the spec decides to build them.** [#672](672-watch-getting-attention.md) advises against building the smart alarm on the docs alone (needs the app open first, haptic only, App Review risk). If the spec leaves them out, these checks aren't planned | Not planned |
| Everything above that changed, once on the release candidate; the free tier unchanged for a person with no Watch app | The final guard before release | 4 |

### Not planned: a gap, accepted unless the developer says otherwise

- **Two paired Watches** (activation and deactivation, [#671](671-watch-data-sharing.md)): needs two Watches, and there is one
  tester Watch. It becomes a note in the release, not a check.
- **Family Setup Watch** and **Family Sharing** Pro ([#670](670-watch-pro-purchase.md) items 4, 9): needs a family group
  and a Watch with a different Apple Account. Planned only if a tester has one; it would be a fifth sitting.
- **watchOS 26** on a real Watch: one tester Watch, one watchOS version, as the iPhone side
  (`AGENTS.md`: iOS 26 paths are covered by tests only). The Watch simulator on watchOS 26.5 is the only look at it.

## 3. Tester sittings

| # | When | What | Roughly | Needs |
|---|---|---|---|---|
| 1 | Now, on the current build | #673 and #674: forwarding states, Done, Stop, Open, Focus | One sitting, both tickets | Her go; her iPhone locked and unlocked; Watch worn and off the wrist |
| 2 | First Watch build, from TestFlight | Install, list, `updateApplicationContext`, Done with the iPhone nearby, Pro purchase seen, Restore, offer code, double tap | One sitting | The build uploaded by the developer (the developer's go) |
| 3 | The same build | Out-of-range and locked Done, relaunch, delay, offline Pro, refund | One sitting; includes waiting for delivery | Same build; a sandbox account for the refund |
| 4 | Release candidate | Re-check of what changed since, and the free tier untouched | One shorter sitting | Her go |

**Four sittings.** Sittings 2 and 3 are the only ones that could merge, which gives three. If the spec adds the smart alarm,
it adds a sitting after 3. Each sitting uses only test reminders, removes them by hand, never uses Delete All Data or an
uninstall, and leaves her settings as they were (spec #343, story 27). Each records the iPhone model and iOS version and the
Watch model and watchOS version.

What keeps the count low: every check that can run without her runs first (Sim, Unit), so a sitting is spent only on a fact
only she can see, and each real-Watch check is planned after its build ticket closes, so one build can answer several.

## 4. What the Watch simulator adds to the full test run

`scripts/test.sh` today (`scripts/metrics.sh` records, 138 passing full runs up to 2026-12-21): the last eight runs took
274 to 312 seconds; the median of every pass is 163 seconds (it includes shorter, partial runs). The app tests on the two
iPhone simulators run side by side and take about 88 seconds each (median of 311 and 317 runs); the build before them and
the engine tests (about 8 seconds) are the rest.

- **Measured:** a Watch simulator cold boot, on this Mac (Apple Watch Series 12 (46mm), watchOS 27.0): **24 seconds**.
  Booted once per run and shut down at the end, as the iPhone simulators are.
- **Estimated:** building the Watch app and its tests, as a second destination in the one build before the tests: **30 to
  60 seconds** (a small target; the iPhone build for testing is the long step). Unit tests run from that build; the Watch
  tests run side by side with the iPhone ones, so their run time hides behind the 88 seconds unless they take longer.
- **Estimated total, Watch built and tested on one simulator:** about **+1 to +1.5 minutes** (24 s boot + 30 to 60 s build,
  the tests hidden), so the full run goes from roughly 5 minutes to 6 or 6.5. **Build only, no boot:** about **+30 to
  60 seconds**.
- **Cost beyond time:** the Watch simulator's runtime is a download and one more Mac setup step (`README.md` lists the
  simulators). watchOS 26.5, 27.0 and 27.2 runtimes are on this Mac already. CI has no simulator, so it builds the Watch app
  for the generic Watch simulator destination the way it does the iPhone app (about the same +30 to 60 seconds, estimate).
  A flaky pairing or boot would fail runs for harness reasons: the same risk the iPhone simulators carry
 .

**Recommendation (reasoning):** put every piece of Watch logic behind the engine or a fake, so it is tested on the Mac with
no Watch simulator at all, and add to `scripts/test.sh` only a **Watch build** (so a broken Watch target fails the run),
plus Watch simulator tests only for the few behaviours the Watch's own code has that a fake can't show. Watch screen layout
is checked once on the tester's Watch (sitting 2) and once by the developer in the simulator at the largest text size,
not on every run. Re-measure the real figures when the first Watch target exists; this ticket can't, because no Watch
target does.

## Acceptance-criteria check

| #675 criterion | Where |
|---|---|
| Each planned check is listed under simulator, unit test or real Watch, with the reason | Section 2, three tables, each row with its reason |
| The plan counts the tester sittings it needs | Section 3: four (three if sittings 2 and 3 merge) |
| It says how long the Watch simulator adds to the full test run | Section 4: 24 s boot (measured); +1 to 1.5 min tested, +30 to 60 s built only (estimates) |
