# #670 Research: how a Pro purchase reaches a watchOS app

Researched 2026-12-22 for Apple Watch spec #343 (1.8.0). Sources are Apple's developer documentation, WWDC transcripts
(read through apple-rag-mcp) and this repo. Nothing here changes code, `project.yml` or a target. Statements marked
(reasoning) are my inference from the cited sources, not something Apple states. Anything the docs don't settle is marked
**DEVICE CHECK** (needs a paired iPhone and Apple Watch, or the App Store sandbox).

## Question

If 1.8.0 ships a Pro watchOS app (forwarded system notifications stay free): does a person who buys Pro on the iPhone
have Pro on a dependent Watch app with no second purchase and no sign-in; what does Restore do; what can a Watch with no
iPhone nearby know about Pro; and can the purchase be tested without a Watch?

## Short answer

- **No second purchase, and no sign-in: Apple's docs say so for a companion pair.** "If you create a watchOS app with a
  companion iOS app, the in-app purchases are universal. Users make the purchase once, and the content is available in
  both watchOS and iOS." The page is about independent apps and points at the *original* IAP API, so it does not name
  StoreKit 2 or a dependent app. The same entitlement API (`Transaction.currentEntitlements`) lists watchOS 8.0+, and
  Apple says transactions are available "on all of the customer's devices". Treat it as confirmed in principle,
  **DEVICE CHECK** for the real app.
- **Recommended shape: the Watch asks StoreKit itself,** in its own `ProModel`-like check, and the iPhone does not send
  "Pro: yes" over WatchConnectivity. Reason: a flag sent from the iPhone would be a second source of truth that goes
  stale (refund, family removal), needs the iPhone reachable, and is a value a copied or replayed message could fake.
  StoreKit's own entitlement is signed by the App Store and checked on the device. (reasoning)
- **Fallback if the device check shows the Watch can't see the purchase:** the iPhone sends a Pro flag in the snapshot
  (research #671's `updateApplicationContext`). That works offline but trails a refund until the iPhone next runs.
- **Restore:** the Watch app needs no Restore button of its own. Apple: after a reinstall or on a new device "the app
  automatically has all transactions available to it upon initial launch". `AppStore.sync()` stays on the iPhone's Pro
  screen.
- **The Free and Pro rules in the app don't change.** `docs/agents/monetization.md` already lists Apple Watch (1.8.0) as
  Pro, forwarded notifications as free, and the price as one $4.99 unlock. One wording fix: the app's comments say
  purchases are "checked on the iPhone"; once the Watch asks too, they are checked on the device that asks.
- **Without a Watch:** the purchase logic can be tested on the Mac and in the iPhone simulator, but whether a Watch sees an
  iPhone purchase can only be seen on a paired Watch. The Watch simulator can run StoreKit Testing for a Watch-side
  check of the entitlement code itself (reasoning, **DEVICE CHECK**).

## 1. Does a purchase made on the iPhone count on a dependent Watch app?

### Docs confirm

- **Universal purchases for a companion pair.** "People can purchase watchOS apps directly from the App Store on Apple
  Watch. They can make in-app purchases directly on Apple Watch as well. If you create a watchOS app with a companion iOS
  app, the in-app purchases are universal. Users make the purchase once, and the content is available in both watchOS
  and iOS" ([Creating independent watchOS apps](https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps)).
  The page says this under independent apps and links to the original API; it doesn't repeat it for a dependent app.
- **Dependent apps need both installed.** "When a watchOS app is dependent, people need to purchase and install both
  versions of the app", and the dependent app can't be launched "until the iOS app finishes installing on iPhone" (same
  page). The app is free to download (`docs/agents/monetization.md`), so "purchase both" costs nothing here.
- **The App Store shares transactions across devices.** StoreKit "connects to the App Store on your app's behalf ... making
  the transactions for Apple In-App Purchases available to your app on all of the customer's devices"
  ([Apple In-App Purchase](https://developer.apple.com/documentation/storekit/in-app-purchase)). A purchase on another
  device arrives through `Transaction.updates` while the app runs
  ([Transaction](https://developer.apple.com/documentation/storekit/transaction)).
- **The entitlement API exists on watchOS.** `Transaction.currentEntitlements` lists "watchOS 8.0+" and emits "a transaction
  for each non-consumable" the customer is entitled to; "Products that the App Store has refunded or revoked don't
  appear" ([currentEntitlements](https://developer.apple.com/documentation/storekit/transaction/currententitlements)).
  `Product.isFamilyShareable`, `Transaction.ownershipType` and `AppStore.sync()` also list watchOS 8.0+
  ([isFamilyShareable](https://developer.apple.com/documentation/storekit/product/isfamilyshareable),
  [familyShared](https://developer.apple.com/documentation/storekit/transaction/ownershiptype-swift.struct/familyshared),
  [sync()](https://developer.apple.com/documentation/storekit/appstore/sync())).
- **No sign-in in the Watch app.** The Watch uses the Apple Account on the Watch, which StoreKit reads itself; nothing in the
  pages read asks the app to sign anyone in. (reasoning: the app has no account of its own.)
- **Family Sharing is the same transaction.** A family member's access is a transaction whose `ownershipType` is
  `familyShared` (page above); the app already counts it (`App/Pro/StoreKitProPurchasing.swift`, `ownedTransaction()`).

### Docs are silent / unconfirmed

- **DEVICE CHECK:** that a **StoreKit 2** `currentEntitlements` read inside a **dependent** Watch app, signed in with the
  same Apple Account as the iPhone, returns the unlock bought on the iPhone. The "universal" sentence is written for the
  original API and independent apps. Check: buy on the iPhone (sandbox or TestFlight offer code), open the Watch app,
  read the entitlement.
- **DEVICE CHECK:** how long after a purchase on the iPhone the Watch sees it, with the Watch app already running and
  with it launched cold; whether `Transaction.updates` fires on the Watch.
- **DEVICE CHECK:** that the Watch's Apple Account is always the iPhone's. A paired Watch normally uses the iPhone's
  account; Family Setup Watches (a child's Watch managed by a parent) have their own. No page read says what a Family
  Setup Watch sees. Out of scope unless the developer wants that case.
- **DEVICE CHECK:** whether the Watch's StoreKit needs the Watch itself online. See item 3.
- **DEVICE CHECK:** TestFlight offer-code Pro (`docs/agents/monetization.md`, "TestFlight Testers"): that a Watch app in a
  TestFlight build sees an offer-code purchase as an entitlement. Testers are on iPhones the developer doesn't own, so
  this is the developer's own Watch, plus the testers' reports.

## 2. What does Restore do?

### Docs confirm

- **Normal operation needs no restore.** "In regular operations, there's no need to call `sync()`. StoreKit automatically
  keeps up to date transaction information ... When users reinstall your app or download it on a new device, the app
  automatically has all transactions available to it upon initial launch. There's no need for users to ask your app to
  restore transactions" ([sync()](https://developer.apple.com/documentation/storekit/appstore/sync())).
- **`sync()` is user-triggered only.** "Calling `sync()` displays a system prompt that asks users to authenticate with
  their App Store credentials. Call this function only in response to an explicit user action" (same page). It is
  available on watchOS 8.0+. The iPhone app already follows this (`StoreKitProPurchasing.restore()` is called only by the
  Pro screen's Restore Purchases).
- **A restore on the iPhone changes what the Watch reads.** Restoring refreshes the App Store's transactions on that device;
  the Watch's own read (item 1) does not depend on the iPhone app having run. (reasoning)

### Docs are silent / unconfirmed

- **DEVICE CHECK:** that a Restore on the iPhone (or a purchase on another iPhone) reaches an already installed Watch app
  without the Watch app calling `sync()` itself.
- **Recommended behaviour (reasoning):** the Watch app has no Buy button and no Restore button. A person without Pro sees one
  line, "Pro on your iPhone unlocks this", and nothing else; the purchase flows stay on the iPhone's Pro screen, which
  already has Buy and Restore. This avoids a second payment sheet on a 45 mm screen and keeps the spec's "no new setting".
  If the device check shows the Watch doesn't pick up a restore, a "Check again" button calling `sync()` on the Watch is the
  fix, and is allowed (explicit user action).

## 3. What can a Watch with no iPhone nearby know about Pro?

### Docs confirm

- **Dependent apps get their data from the iPhone, independent ones from themselves.** An independent app "needs to be
  capable of accessing information on its own"; a dependent one may rely on WatchConnectivity (independent apps page).
  Research #671 recommends a dependent app, which gets its reminders from the iPhone: out of range it has nothing new
  to show anyway.
- **StoreKit keeps transactions available on the device.** "StoreKit automatically keeps up to date transaction information
  and subscription status available to your app" (sync() page). The `currentEntitlements` page says it "emits the latest
  transaction for each product the customer has an entitlement to" and doesn't say it needs a connection.

### Docs are silent / unconfirmed

- **DEVICE CHECK (the main one):** whether `currentEntitlements` on a Watch with no iPhone nearby, Bluetooth off or Wi-Fi off
  and no network, still returns a purchase it has seen before. The pages read don't say StoreKit caches transactions on the
  Watch or for how long; on the iPhone the app's own tests assume it does and the app treats "App Store hasn't answered"
  as free (`ProModel.start()`: "the person is free until it answers").
- **DEVICE CHECK:** what a Watch that has *never* seen the purchase shows when offline (expected: free, so the one-line
  "Pro on your iPhone" screen), and how it flips when the connection returns.
- **Whether it matters (reasoning):** a Watch that can't see Pro and shows nothing is a harmless failure: the nudges still
  arrive by forwarding, which is free, and the Watch app's list needs the iPhone's snapshot anyway (#671). A Watch that
  wrongly shows Pro (a refund while offline) has the same list of reminders the person already has on their iPhone; it
  gives away nothing the phone doesn't. The worst case is "Pro for as long as the Watch is offline". That is acceptable
  for a $4.99 unlock, and for a family member who just left the family group.
- **Fallback if StoreKit on the Watch needs a network:** keep the last answer in the Watch app's own storage and use it when
  the check can't be made; or read Pro from the iPhone's snapshot (#671), which the Watch has whenever it has any reminders.
  Neither is needed unless the device check shows a problem. Don't build either first.

## 4. Can the purchase be tested without a Watch?

### Docs confirm

- **StoreKit Testing in Xcode works without App Store servers**, and its "full functionality ... is available for
  automation" ([Setting up StoreKit Testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode),
  [StoreKit Test](https://developer.apple.com/documentation/storekittest)). The Xcode setup note says Developer Mode is
  needed "on devices running iOS 16 and later, visionOS, or watchOS 9 and later". "Testing StoreKit in iOS, watchOS, or
  tvOS apps requires Xcode 12 or later" (StoreKit Test). So a local StoreKit configuration is documented for a watchOS
  target, on a device and in a simulator (the pages say "devices"; they don't separate the two).
- **Family Sharing and offer codes have their own checks** in `docs/agents/device-testing.md` (Sandbox Test Family; Account
  Settings › Offer Codes). They apply the same to the Watch's read.

### Docs are silent / unconfirmed

- **DEVICE CHECK:** whether a Watch simulator paired with an iPhone simulator shares a StoreKit Testing transaction made on
  the iPhone simulator. A local StoreKit configuration is per app run, and no page read says two runs (iPhone app and Watch
  app) share one. If they don't, the iPhone-to-Watch purchase test can't run in Xcode's StoreKit environment at all and
  becomes a sandbox or TestFlight device test. (reasoning: the "universal" claim is about the App Store's servers.)
- **DEVICE CHECK:** whether Watch and iPhone simulators can be paired at all (no page found, the same gap as #671): try once.

### Plan (reasoning)

| Check | Mac or simulator | Paired iPhone and Watch |
|---|---|---|
| The Pro rule on the Watch app: "no Pro means one line, Pro means the Watch list", driven by a fake purchasing seam like `FakeProPurchasing` | yes (unit tests; the seam is the existing `ProPurchasing` protocol) | |
| Pro, refunded, revoked and family states on the Watch's own `ProModel` (fakes) | yes | |
| Watch app reads a StoreKit Testing purchase made in the same Watch app run (local configuration) | yes, if a Watch simulator accepts a configuration (unconfirmed) | |
| An iPhone purchase shows on the Watch | **no** | yes (sandbox or TestFlight) |
| Restore on the iPhone reaches the Watch | **no** | yes |
| A Watch offline, Bluetooth off, with and without a seen purchase | **no** | yes |
| Refund or leaving the family group reaches the Watch | **no** | yes (sandbox refunds are a device test; `DebugProRefund` is iPhone-only, `App/Pro/DebugProRefund.swift`) |

## 5. Do the Free and Pro rules need to change?

**No change to what is free and what is Pro.** Against `docs/agents/monetization.md`:

| Rule | With a Watch app |
|---|---|
| One app, one $4.99 non-consumable, no subscription, no second app | **Holds.** The Watch app ships inside the same app; the purchase is universal (item 1). |
| Verified on the device with StoreKit 2; no server, no account, no analytics; privacy label "Data Not Collected" | **Holds.** The Watch asks StoreKit itself; nothing leaves the devices. The privacy-label question for WatchConnectivity is research #671's (item 5 there). |
| Family Sharing on, Restore Purchases exists | **Holds.** Family-shared access is a `familyShared` transaction on the Watch too (item 1). Restore stays on the iPhone's Pro screen (item 2). |
| "Apple Watch (1.8.0)" is Pro; forwarded notifications stay free (spec #343) | **Holds.** The gate is the Watch app's content, #478. |
| Losing Pro is the same as never having had it: nothing asks them anything | **Holds, with one detail to build:** a Watch app that loses Pro shows the one-line screen and nothing else, no alert. |
| Receiving reminders is always free | **Holds.** A Done pressed on a forwarded notification is the system's and stays free. Without Pro the Watch app's own list is what is missing; the nudges still arrive. |

**Two small wording items** (reasoning; for the spec rewrite, not this ticket):

- `StoreKitProPurchasing`'s doc comments say purchases "are checked on the iPhone". With a Watch target compiling the same
  seam they'd say "on the device". The seam is `App/Pro/`, iPhone-only today (#671 table); a Watch target needs its own
  copy of `ProPurchasing` / `ProModel`, or both move to a package the Watch can compile (`ProModel` is `@Observable`, uses
  `os`, `StoreKit` only: no UIKit). The seam move belongs to the build ticket.
- #478's gate ticket: "If the research shows nothing is gateable, #478 closes with that said." This research says the Watch
  app's content is gateable, with the Watch's own StoreKit check as the gate. Nothing in item 1 blocks #478.

## Open device checks, in one list

All need a paired iPhone and Apple Watch on the same Apple Account (the project has one iPhone and no Watch yet,
`AGENTS.md`), plus the sandbox or a TestFlight offer code. Each is a fact the build ticket may depend on.

1. A dependent Watch app's StoreKit 2 `currentEntitlements` returns Pro bought on the iPhone (item 1).
2. How soon it appears, running and cold; whether `Transaction.updates` fires on the Watch (item 1).
3. Offer-code (TestFlight tester) Pro shows on the Watch (item 1).
4. Family Sharing: a member's shared Pro shows on the Watch; leaving the family takes it away (item 1).
5. A Restore on the iPhone or a purchase on a second iPhone reaches a running and an installed Watch app (item 2).
6. A refund (sandbox) reaches the Watch (item 4 plan).
7. A Watch with no iPhone nearby and no network: with a purchase seen before, and without (item 3).
8. Whether a Watch simulator can run StoreKit Testing, and can pair with an iPhone simulator at all (item 4).
9. (Optional) A Family Setup Watch's Apple Account (item 1).

## Acceptance-criteria check

| #670 criterion | Where |
|---|---|
| States, for each question, what the docs confirm and what they don't | Items 1 to 4, each with "Docs confirm" and "Docs are silent / unconfirmed" |
| Names every open point that needs a real Watch, as a device check | "Open device checks, in one list" (nine points), and the marks in each item |
| Says whether the Pro rules in the app need to change for a Watch app | Item 5: no change to what is free or Pro; two wording items for the spec rewrite |

## Sources

Apple documentation (read through apple-rag-mcp, 2026-12-22):

- Creating independent watchOS apps: https://developer.apple.com/documentation/watchos-apps/creating-independent-watchos-apps
- Apple In-App Purchase: https://developer.apple.com/documentation/storekit/in-app-purchase
- Original API for Apple In-App Purchase: https://developer.apple.com/documentation/storekit/original-api-for-in-app-purchase
- Transaction: https://developer.apple.com/documentation/storekit/transaction
- Transaction.currentEntitlements: https://developer.apple.com/documentation/storekit/transaction/currententitlements
- Transaction.ownershipType / familyShared: https://developer.apple.com/documentation/storekit/transaction/ownershiptype-swift.struct/familyshared
- Product.isFamilyShareable: https://developer.apple.com/documentation/storekit/product/isfamilyshareable
- AppStore.sync(): https://developer.apple.com/documentation/storekit/appstore/sync()
- AppStore: https://developer.apple.com/documentation/storekit/appstore
- Setting up StoreKit Testing in Xcode: https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode
- StoreKit Test: https://developer.apple.com/documentation/storekittest

WWDC:

- WWDC21 10114, Meet StoreKit 2: https://developer.apple.com/videos/play/wwdc2021/10114 (`currentEntitlements` excludes revoked
  transactions and is finite)
- WWDC20 10659, Meet StoreKit Testing in Xcode: https://developer.apple.com/videos/play/wwdc2020/10659 (testing in the simulator and
  on real devices)

This repo: `docs/agents/monetization.md`, `docs/agents/device-testing.md`, `docs/research/671-watch-data-sharing.md`,
`App/Pro/StoreKitProPurchasing.swift`, `App/Pro/ProModel.swift`, `App/Pro/DebugProRefund.swift`, `AGENTS.md`.

apple-rag-mcp had no page on whether a dependent watchOS app reads a StoreKit 2 purchase made on the iPhone, on whether
StoreKit caches transactions on the Watch while offline, on a Watch simulator running StoreKit Testing, or on Family Setup
Watches; those are marked above.
