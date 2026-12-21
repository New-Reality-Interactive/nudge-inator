# Accessibility Nutrition Labels: the claim (1.7.3, ticket #274)

DRAFT for Brian's approval. The agent enters and publishes nothing. Evidence is from 1.7.3's build, in `docs/accessibility.md` (matrix and evidence rows). Apple's pages were read with `apple-rag-mcp` on 2026-12-21: [Overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels) and [Manage Accessibility Nutrition Labels](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/manage-accessibility-nutrition-labels).

## 1. Claim decisions

The rule: claim a feature only when every common task (T1 to T17) passes it and no cell is untested. All 17 rows of all seven columns are `passes`, none untested (the stale VO16 row is now marked superseded by VO20 and VO21).

| Feature | Decision | Evidence | Caveat to know before you approve |
| --- | --- | --- | --- |
| VoiceOver | **Claim** | VO1 to VO21 | T12 (VO21) and T17 (VO20) ran on the iPad in compatibility mode, not the iPhone: Pro stays unlocked on the phone's sandbox accounts, and the screens are the same code. VO14 and VO15 judged some steps from the code (Done, pause and tag on a received reminder; turning Sharing on, inviting, accepting, a Connection's choices, Apple Account Changed), by your decision of 2026-12-18. VO4 and VO7 failed and were fixed (VO9, VO10). |
| Voice Control | **Claim** | VC1 to VC20 | VC17: on Quiet Hours' time pills the system names both "Time"; the number works (system limit, no code change). VC14: with two or more nudging cards, "Tap Done" works only by number. VC18: each row action is listed twice (the system's). VC20 (T17) ran on the iPad, and "Buy" was renamed Purchase Pro because speech recognition hears "buy" as "by". |
| Larger Text | **Claim** | LT1 to LT23 | Evidence from the simulators plus iPhone checks (LT19, LT20); English only, so pending languages (1.11.0). The swipe tiles' words and the tab bar stay small (the system's; the Large Content Viewer and the details page cover them). |
| Dark Interface | **Claim** | DI1 to DI4 | DI4 didn't watch the alarm's Open button, the onboarding cover or the Pro screen for a flash; the first two are covered by DI3 (no color set on launch; the alarm's tint is the same in both modes). |
| Differentiate Without Color Alone | **Claim** | WC1 to WC3 | Accent picker not shipped; re-check at 1.10.0. |
| Sufficient Contrast | **Claim** | SC1 to SC15 | Light text by default is under 4.5:1 for the system's secondary colors; the claim rests on Apple's second route, Increase Contrast (SC3), and `ContrastTests` guard the app's own pairs. Accent picker not shipped; re-check at 1.10.0. |
| Reduced Motion | **Claim** | RM1 to RM7 | The system's own push and sheet transitions still move with Reduce Motion on; Apple's pages leave open whether those count (RM2). The app's own motion dissolves or is one sideways slide (RM5, RM6). |
| Captions | **Don't claim** | `docs/accessibility.md`, Captions | Not applicable: no video and no spoken or sung audio. |
| Audio Descriptions | **Don't claim** | `docs/accessibility.md`, Audio Descriptions | Not applicable: no video or timed visual content. |

Recommendation: claim all seven. If you would rather be cautious, the two weakest are VoiceOver and Voice Control, since part of their T12 and T17 evidence is from the iPad. Withholding either is a decision about the labels, not about evidence in the matrix (every cell passes).

## 2. App Store Connect answers, in the order of its form

App Store Connect › Apps › Nudge-inator › App Accessibility (iPhone only; the app has no iPad, Mac or Vision version of its own, and compatible iPhone labels carry over to Mac and Vision Pro).

1. Click **Get Started**, then **Add iPhone Support**. (The 1.7.3 version isn't live, so select iPhone and Save first if asked.)
2. "Does your app support any of the accessibility features?" **Yes**.
3. Select the features, in the form's order:
   - VoiceOver: **checked**
   - Voice Control: **checked**
   - Larger Text: **checked**
   - Dark Interface: **checked**
   - Differentiate Without Color Alone: **checked**
   - Sufficient Contrast: **checked**
   - Reduced Motion: **checked**
   - Captions: **unchecked**
   - Audio Descriptions: **unchecked**
4. **Next**, which saves a draft. **Publish** works only for a device that has a live version on the App Store, so publish after 1.7.3 is live (changes show within 24 hours).
5. Under **Accessibility URL**, **Add URL**, enter the address where you publish the page below, then **Publish**.

The agent's step stops here: you enter and publish.

**Through the API instead of the form:** `python3 -I scripts/asc-accessibility.py show` reads what App Store Connect holds (GET only). `python3 -I scripts/asc-accessibility.py set` creates or updates the iPhone declaration to the answers above, as a draft, asking first; it never sends `publish`. `--url <address>` also sets the accessibility URL, which Apple says goes live at once for a live app. Publishing is the update request's `publish` attribute, or the form's Publish button, once 1.7.3 is live; the script leaves it to you.

## 3. Accessibility page draft

For the person deciding whether to download. Everything above the rule and the bracketed notes stay out of the published page. Contact details stay out of this repo.

---

# Nudge-inator accessibility

Nudge-inator is an iPhone app that nudges you until a reminder is done. This page says which accessibility features the app supports, so you know before you download. It describes Nudge-inator 1.7.3, tested in December 2026 on an iPhone running iOS 27, plus one iPad check for the Pro screen and Settings.

## What is supported

You can complete every everyday task in the app with each feature below: setting up the app, making, editing, pausing and deleting reminders, Now and My Day, tags, Settings, Quiet Hours, sharing reminders with someone, and buying Pro.

- **VoiceOver.** Every control has a name, and the app announces changes such as a reminder being done, paused or resumed. Swipe actions on a reminder are also VoiceOver actions. The system's own screens (permission prompts, the purchase sheet, the alarm) are Apple's.
- **Voice Control.** You can reach controls by name or number. A few exceptions: the start and end time pickers in Quiet Hours are both named "Time" by iOS, so use their numbers; if several reminders are nudging at once, say a number for each Done button; a row's action list shows each action twice, which is iOS's. The Pro button is called "Purchase Pro".
- **Larger Text.** Text grows to the largest accessibility size and wraps; screens scroll to reach everything. The words under a reminder's swipe buttons and the tab bar's labels stay small (iOS draws them); the same actions are on the reminder's page at full size, and pressing and holding a tab shows it large.
- **Dark Interface.** The app follows iOS's Dark Mode in every screen.
- **Differentiate Without Color Alone.** Statuses, strengths and choices use words, icons or position as well as color.
- **Sufficient Contrast.** Text and controls meet contrast guidelines, and meet them more strongly when Increase Contrast is on.
- **Reduced Motion.** With Reduce Motion on, the app changes screens and lists with a fade. The sliding pages in the tutorials remain a single sideways movement, and iOS's own page and sheet transitions follow iOS's setting (Prefer Cross-Fade Transitions makes them fade).

## What is not supported

- Captions and Audio Descriptions don't apply: the app has no video and no speech or music to caption. Its alarm sounds are signals, and each nudge is also shown as text.
- The alarm's own screen when a reminder rings is drawn by iOS, and the app can't change it.
- Text is in English only at this release. [Remove this line if translations ship.]
- The app has no accent color picker yet; when it ships, its contrast will be checked first.

## About this information

This is from testing the common tasks, not every uncommon feature. The evidence is from release 1.7.3. The labels are checked again with every release, and again when the accent color picker (planned 1.10.0) and translations (planned 1.11.0) ship.

[Contact line: yours to add.]

---

## 4. Approval record

Brian: approve the claim decisions, the page and the answers, or say what to change. Record the approval in #274's Comments. Then enter the answers and publish them yourself.
