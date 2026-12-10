# Accessibility: criteria, common tasks and testing matrix

What Apple requires before Nudge-inator may claim each Accessibility Nutrition Label, what a person must be able to do for a claim to be true, and the matrix that records what has been proven. 1.7.2 (spec #590) evaluates and fixes; 1.7.3 (spec #257) checks on the iPhone and claims. Later releases re-evaluate with the same method.

Apple's pages were read with `apple-rag-mcp` on 2026-12-07. All are under [App Store Connect Help, Manage App Accessibility](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels). Re-read them before a claim: they can change.

## The rule for every label

- "To indicate support for an accessibility feature in the Accessibility Nutrition Labels, users must be able to complete **all of the common tasks** of your app using that feature." One failing common task means the feature isn't claimed.
- Labels are per device family. Nudge-inator is iPhone-only, so there is one matrix.
- A bug "significant enough to change your answer" means don't indicate support. Answers must be accurate (App Review Guideline 2.3) and kept up to date.
- Content a person typed (titles, notes, tags) is user-generated: it has to be handled well where it's part of a common task, not authored accessibly.
- An accessibility URL can say more, such as how uncommon tasks fare or which areas don't support a feature. It doesn't excuse a failing common task.

## Criteria by feature

"Not confirmed" lists what Apple's pages don't say. Each of those is a device check, not an assumption.

### VoiceOver

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/voiceover-evaluation-criteria). Claim when people can "navigate and interact with visual elements, including text, media, buttons, and controls, using only VoiceOver", and complete every common task "without sighted assistance".

- Every control has a concise, accurate label that makes sense out of context (which reminder will a Delete delete?). The label doesn't repeat the control type or state. Decorative images are ignored.
- Element type, state and value are spoken.
- All visible text is spoken, and every text field works. Status banners and important alerts are announced.
- Order is logical; every visible element can be reached and left; nothing behind a sheet or dialog is reachable; focus moves into new content; a background refresh doesn't reset the reading position.
- Everything tappable or draggable works with VoiceOver. Swipe actions and long presses are also VoiceOver actions. Modal views can be dismissed with the escape gesture.

**Not confirmed:** how system screens the app only presents (permission prompts, the purchase sheet, the contact picker, the mail and message composers, the alarm) count toward a label.

### Voice Control

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/voice-control-evaluation-criteria). Claim when people can "complete all of the common tasks, actions, and functions of your app using only Voice Control, without touching the display".

- "Show numbers" numbers every interactive element, and "Show names" names every one.
- Spoken names match the visible text.
- Swipes, long presses and hidden controls have a voice-only way, such as a custom action.
- Scrolling works, and text can be dictated, selected and deleted in every field.

**Not confirmed:** system screens, as for VoiceOver.

### Larger Text

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/larger-text-evaluation-criteria). Claim when people "can enlarge text to at least 200% or the maximum font size for the system". Dynamic Type passes 200% at AX3 and body text passes 300% at AX5.

- "Body text in the primary ... views should increase in size without affecting readability through overlapping layouts or severe truncation."
- Truncated text is allowed if "the full text is available in a different view".
- Side-by-side elements wrap or stack. Meaningful icons grow too.
- Controls that can't reasonably grow, such as tab bar items, need another way, such as the Large Content Viewer.
- Test small to extra large accessibility sizes, and right-to-left languages.
- Zoom and Hover Text don't count.

**Not confirmed:** whether landscape must pass. The app is tested in both orientations anyway (#590).

### Dark Interface

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/dark-interface-evaluation-criteria). Claim when the app is dark by default, or "allows the user to enable a mode or setting that keeps the interface dark", which includes the system's Dark Mode. Nudge-inator follows Dark Mode.

- The interface stays dark for every common task: "Even temporary flashes of bright content may cause discomfort." That includes the launch and the transitions.
- Apple advises testing dark with Increase Contrast, and warns against low-contrast gray on black.

**Not confirmed:** system screens, as for VoiceOver.

### Differentiate Without Color Alone

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/differentiate-without-color-alone-evaluation-criteria). Claim when the common tasks "don't rely on color as the **only** way to convey information".

- Selection states and values also use text, icons, shape, position or order.
- Apple suggests testing with the Grayscale color filter: if you can't use the app in grayscale, redesign.

### Sufficient Contrast

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/sufficient-contrast-evaluation-criteria). Claim when the interface for the common tasks "meets general contrast guidelines by default — usually 4.5 to 1 for most text elements". If it doesn't by default, an app built with Apple's UI frameworks must "verify that the Increase Contrast setting applies sufficient contrast".

- Non-text controls and states, such as a selection: 3:1 is "commonly recommended".
- Check both light and dark.
- Include translucency. Test with Increase Contrast on and Reduce Transparency off, and with both on. Apple also says to turn on Bold Text with them before testing.

**Not confirmed:** a different ratio for large text. Judge text at 4.5:1 and record any case that depends on it.

### Reduced Motion

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/reduced-motion-evaluation-criteria). An app with no problematic motion triggers may claim it. Otherwise, each trigger must be disabled or changed when Reduce Motion is on.

- Triggers named: depth simulation (parallax, animated blur, depth of field), multi-axis or multi-speed motion, spinning, vortex, and scaling. For auto-advancing or ongoing motion, consider stopping it or giving a control that does.
- Decorative motion: consider stopping it. Motion that carries meaning (a status change, a move in the hierarchy): don't just remove it; use a dissolve, highlight fade or color shift.

**Not confirmed:** whether the system's own navigation and sheet transitions count against an app.

### Captions: does not apply

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/captions-evaluation-criteria). The label is for an app that "provides captions for video played through your app, including game interstitials and audible dialogue", or "text transcripts of audio-only content, such as music lyrics or spoken dialogue in podcasts".

Nudge-inator plays no video and no spoken or sung audio. Its only sounds are alarm and notification sounds, and the previews of them in the sound picker. The page also mentions "other relevant sounds" presented by an app; our reading is that an alarm tone is a signal, not content with anything to transcribe: the nudge it announces is on screen as text, and each tone is listed by name. Not claimed, and not in the matrix.

### Audio Descriptions: does not apply

[Criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/audio-descriptions-evaluation-criteria). The label is for an app that "provides narrated descriptions of relevant on-screen content for video played in your app", including other "on-screen time-based content" such as opening sequences and cut scenes. Nudge-inator has none: its tutorials are still pages a person moves through. Not claimed, and not in the matrix.

## Common tasks

Apple's checklist: the app's primary functionality, plus first launch, login, purchase and settings. A task includes its empty states and any question or error it can raise.

| ID | Task | What the person must be able to do |
| --- | --- | --- |
| T1 | First launch | Read the welcome, Continue, and answer the notification and alarm prompts (also Alarms for Urgent Nudges, when only alarms are left to ask). |
| T2 | Create a reminder | Fill in New Reminder: title, notes, Starts, Repeat (with Custom and End Repeat), strength, pace, Break Through Focus, sound, tags; save or cancel. |
| T3 | View and edit a reminder | Open details, understand status and schedule, edit and save or discard, including what is Locked while Nudging. Edit is also a row's swipe and VoiceOver action. |
| T4 | Now | See what is Nudging, Waiting for You, Coming Up and closed in the Last 24 Hours, and open any of them. |
| T5 | My Day | See today's rows and counts, move between days, filter by count and by tag. |
| T6 | Reminders tab | Read the list, search, filter, sort and clear them. |
| T7 | Tags | Add and make tags on a reminder; on the Tags tab search, filter and sort; open Tag details and the tag's reminders; rename and delete a tag. |
| T8 | Done | Mark a Nudging reminder Done from its card, row, swipe action and details. |
| T9 | Pause and resume | Pause a reminder, resume it, and choose a new time when asked. |
| T10 | Delete | Delete a reminder from its details or its row's swipe and VoiceOver action, and confirm. |
| T11 | Act on a nudge from outside the app | Use a notification's Done action; tap a notification or the alarm's Open button and land on the reminder. The alarm's own screen is the system's. |
| T12 | Settings and permissions | Read the permission rows and banners and open iOS Settings from them; Send a Test Nudge; set Default Pace and Default Alarm Sound; open the tutorials and About; Delete All Data. |
| T13 | Quiet hours | Add, edit, turn on and off and delete a schedule; use Quiet Now; read the quiet hours banner. |
| T14 | Connect with someone | Turn Sharing on and off, invite, accept an invite, change a Connection's choices, disconnect, and answer Connection Ended and the sheet shown after the Apple Account changes. |
| T15 | Send a reminder | Choose people on Send To; in Sent, read how each copy is going, search and filter, edit and delete. |
| T16 | Received reminders | Accept or remove one that waits; read who it's from, its change note and a Canceled note; Done, pause, remove, tag, and choose whether to share its status. |
| T17 | Purchase Pro | On the Pro screen, read what Pro adds and its price, Buy and Restore Purchases; reach it from Settings and from the Pro prompt on a receive-only Connection (Send To, Invite Someone). The purchase sheet is the system's. |

**Not applicable:**

- **Login.** The app has no account or sign-in. Sharing uses the iCloud account already on the iPhone.
- **Widget.** The app has none: its widget extension is empty on purpose, for AlarmKit. A release that adds a widget adds a task here.
- **Share Activity.** Not a common task: it is a record read after something has gone wrong with Sharing. The evaluations don't have to cover it.

## Testing matrix: iPhone

Every cell starts **untested**. A tested cell holds **passes**, **fails** or **not applicable**, then the reference of its evidence row, such as `passes (LT3)`. A task is passes only when every screen and step of it passes.

| Task | VoiceOver | Voice Control | Larger Text | Dark Interface | Without Color | Contrast | Reduced Motion |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T1 First launch | untested | untested | passes (LT8, LT18), pending languages | passes (DI1, DI3), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3, SC10), accent picker not shipped | untested (RM2, RM3), pending the iPhone (#267) |
| T2 Create | untested | untested | passes (LT9, LT18, LT19), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC5, SC9), accent picker not shipped | untested (RM2, RM3), pending the iPhone (#267) |
| T3 View and edit | untested | untested | passes (LT4, LT9), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC4, SC5, SC9), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T4 Now | untested | untested | fails (LT1), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3, SC4), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T5 My Day | untested | untested | fails (LT2), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | fails (SC6), accent picker not shipped | fails (RM1), pending the iPhone (#267) |
| T6 Reminders tab | untested | untested | passes (LT3, LT10), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3, SC5), accent picker not shipped | fails (RM1), pending the iPhone (#267) |
| T7 Tags | untested | untested | fails (LT20), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3, SC5), accent picker not shipped | fails (RM1), pending the iPhone (#267) |
| T8 Done | untested | untested | passes (LT5), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3), accent picker not shipped | fails (RM1), pending the iPhone (#267) |
| T9 Pause and resume | untested | untested | passes (LT4, LT11), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC9), accent picker not shipped | untested (RM2, RM3), pending the iPhone (#267) |
| T10 Delete | untested | untested | passes (LT5), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | passes (SC1, SC2, SC3, SC4, SC5), accent picker not shipped | fails (RM1), pending the iPhone (#267) |
| T11 Nudge outside the app | untested | untested | passes (LT4, LT17), pending languages | passes (DI1, DI3), pending transitions (#266, #267) | passes (WC1, WC2), accent picker not shipped | passes (SC1, SC2, SC3, SC10), accent picker not shipped | untested (RM2, RM3), pending the iPhone (#267) |
| T12 Settings and permissions | untested | untested | passes (LT12, LT18), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | fails (SC8), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T13 Quiet hours | untested | untested | passes (LT13, LT18, LT19), pending languages | passes (DI1), pending transitions (#266, #267) | passes (WC1), accent picker not shipped | fails (SC7), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T14 Connect | untested | untested | passes (LT14, LT18), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | fails (SC7), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T15 Send | untested | untested | passes (LT3, LT4, LT5, LT9, LT10), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC5, SC9), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T16 Received | untested | untested | passes (LT4, LT5, LT9, LT11, LT15, LT19), pending languages | passes (DI1, DI2), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC9), accent picker not shipped | untested (RM2, RM3, RM4), pending the iPhone (#267) |
| T17 Purchase Pro | untested | untested | passes (LT16, LT18), pending languages | passes (DI1, DI2, DI3), pending transitions (#266, #267) | passes (WC1, WC3), accent picker not shipped | passes (SC1, SC2, SC3, SC5, SC9, SC10), accent picker not shipped | untested (RM2, RM3), pending the iPhone (#267) |

## Recording results

The evaluations in 1.7.2 run mainly on the simulators, as spec #590 sets out; the iPhone checks are #266 and #267.

| Ticket | Records |
| --- | --- |
| #260 | Larger Text: the tabs, lists, rows, details and empty states. |
| #261 | Larger Text: forms, sheets, Settings and the pages under it (the Pro screen, Connections and the tutorials among them), onboarding and banners. |
| #262 | Sufficient Contrast. |
| #263 | Dark Interface and Without Color. |
| #265 | Reduced Motion, with its inventory of animations. |
| #266 | VoiceOver, on the iPhone. |
| #267 | Voice Control, and Reduced Motion on the iPhone. |
| #274 | Claim or don't claim, from the filled matrix. |

For each result:

1. Set the cell in the matrix.
2. Add a row under the feature's heading below: its reference, the tasks, the result, what was checked and seen, and the simulator or iPhone with its iOS version. Screenshots are git-ignored, so the row says what they showed; the ticket's Comments name their folder.
3. A gap's fix-ticket write-up goes in the evaluating ticket's Comments, and the row names that ticket.
4. When a fix or a device check changes a result, add a new row and point the cell at it. Old rows stay.
5. What a result doesn't cover yet goes after it in the cell, such as `passes (LT3), pending languages`, or `passes (SC2), accent picker not shipped`.

Two tickets fill one column (Larger Text, Reduced Motion). The first adds its evidence rows, and a cell stays **untested** until the whole task is covered, unless it already fails; the second completes it. #265's results from code and simulator stand until #267 checks them on the iPhone. Until then an untested cell may name its evidence rows, such as `untested (RM2, RM3), pending the iPhone (#267)`, so the second ticket knows what to check.

The spike's findings (#259) go in its Comments, not here.

## Evidence

### VoiceOver (VO)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |

### Voice Control (VC)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |

### Larger Text (LT)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |
| LT1 | T4 | fails | The Now tab (Nudging cards, Waiting for You, Coming Up and Last 24 Hours rows), its empty state, and a Nudging and a Coming up reminder's details, at the largest size (AX5) in portrait, landscape and right to left (landscape), light and dark. In portrait text grows, wraps and stacks: no overlap, no truncation; the rows and empty state do the same in landscape. In landscape at AX5 a Nudging card's title stays on one line and is cut off ("Reply to Alex about the l…"), before and after Done, so a long title can't be read on Now without turning the phone (its details page shows it whole). Gap written out in #260. Opening the other reminders is LT4. Content scrolls under the floating tab bar and the bar's glass, which are the system's. Pending languages: the build has English only. | iPhone 15 simulator, iOS 27.2 (all three); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT2 | T5 | fails | Rows, counts, other days and the empty state pass at AX5 in portrait, light and dark. In landscape at the accessibility sizes the day shown ("Tuesday, December 8", "Tomorrow, …") is only the bar's subtitle, at a fixed small size, and a long press on it shows no Large Content Viewer: the person can't read which day they are on without turning the phone. Gap written out in #260. The Filter sheet is #261's. | iPhone 15 simulator, iOS 27.2 (all three); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT3 | T6, T7, T15 (the tabs' part) | passes | The Reminders tab (Mine and Sent lists, search field, counts, empty states), the Tags tab and Tag details at AX5 in portrait, landscape and right to left (landscape), light and dark, and the tag's reminders in portrait (in landscape the walk stops at Tag details, whose Reminders row is below the fold). Rows wrap; long tag names hyphenate and wrap. Every empty state scrolls to its last line in landscape. Mine \| Sent stays small, and a long press shows both choices large (the system's control). In landscape the pinned search field, with Mine \| Sent under it, leaves about a third of the window to the list; it reads and scrolls. The cells stay untested: the Filter and Sort sheets, New Tag, renaming and Send To are #261's. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT4 | T3, T9, T16 (the details' part) | passes | The details screens (own, Sent and received, with its From line) at AX5 in portrait, landscape and right to left (landscape), light and dark: every row wraps, nothing is cut. The cells stay untested: the edit form, the new-time question and accepting a received reminder are #261's. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT5 | T8, T10 | passes | Done on a Now card, with a My Day row's Done button, from a row's swipe tile and on details; Delete from details and from a row's swipe tile on Reminders, Tags and Sent, then its question. Portrait, landscape and right to left (landscape), light and dark. The Now card's cut-off title in landscape is LT1's gap; its Done button reads whole. The swipe tiles are the system's: their icons show, but their words (Done, Edit, Delete, List) stay small at AX5, and each action is also on the details page at full size (List is Tag details' Reminders row). At AX5 in landscape a delete question's popover shows its title and button, and its message scrolls inside it to the last line; in portrait it shows whole. Pending languages. | iPhone 15 simulator, iOS 27.2 |
| LT6 | All | passes | The tab bar's items don't grow. At AX5 a long press on one shows the Large Content Viewer with its icon and name (screen recording). | iPhone 15 simulator, iOS 27.2 |
| LT7 | T4 to T7 | passes | A sample at the default size and at AX1 (Accessibility Medium, the smallest accessibility size): rows that sit side by side at the default size (time, title, status) stack at AX1 and stay stacked at AX5. Nothing overlaps at any size. | iPhone 15 Pro simulator, iOS 26.5 |
| LT8 | T1 | passes | Welcome at AX5 in portrait, landscape and right to left (landscape), light and dark, and after turning the phone five times: the text grows and wraps, and the page scrolls to Continue. The notification and alarm prompts are the system's. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT9 | T2, T3 (the forms' part) | passes | New Reminder and Edit Reminder at AX5, every row to the end of the form: title and notes, Starts, Repeat and its menu (every preset to Custom), the Custom sheet, End Repeat with After and On Date, strength and pace (menus at the accessibility sizes), Break Through Focus, Sound and its page, Tags and its page, Send To, How It Nudges, the Discard Changes question, a nudging reminder's Locked rows and the Custom sheet as it locks, and a received reminder's form. Rows wrap and stack; nothing overlaps or is cut. In landscape the system's menus show two or three items at a time and scroll to the last one, and the Discard Changes popover's message scrolls inside it, as LT5's delete question does. The keyboard: in portrait, New Reminder, New Tag, Rename Tag and the form's Tags page scroll so their hint and list read above it; in landscape only the field shows above the keyboard, which the simulator can't settle; the iPhone check is LT19. The Send To and Tags pages are T15's too. Completes LT4's cell for T3. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT10 | T5, T6, T7, T15 (the sheets' part) | passes | The Filter sheets of My Day, Reminders, Sent and Tags, with and without From others, their Discard Changes question and the bar's Filter menu; the Sort menus of Reminders and Tags; New Tag and Rename Tag (their name field in portrait is LT20's gap); Send To, with a receive-only connection's Pro badge. AX5, portrait, landscape and right to left (landscape), light and dark. Rows wrap; each sheet scrolls to its end; the Sort menus scroll to their last item in landscape. The Pro badge on a Send To row stays smaller than the row, and the note under the list says the same in words. Completes LT3's cells for T6, T7 and T15 (with LT4's details, LT5's delete and LT9's form); My Day stays `fails (LT2)`. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT11 | T9 (the question's part) | passes | Pause Reminder and Resume Reminder on a nudging and a paused reminder, the Choose a New Time question and Choose Time's form, at AX5, portrait, landscape and right to left (landscape), light and dark. In portrait the question shows whole; in landscape its popover shows the title and Choose Time, and its message scrolls inside it. Completes LT4's cell for T9. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT12 | T12 | passes | Settings to its last row, with every permission off in turn (Notifications, Alarms, Time Sensitive, Badges off and not set) and each tab's permission banner to its Open Settings; Send a Test Nudge and its Sent; Default Pace and its Every menu; Default Alarm Sound and its Use for All Reminders question; About; the four tutorials to their last page; the Delete All Data question. AX5, portrait, landscape and right to left (landscape), light and dark. Text wraps and stacks; banners and pages scroll to their end. The tutorials' pills stop growing at the largest standard size on purpose: they are decoration VoiceOver skips, their words are the page's heading and body at full size (#470). The bar title of a tutorial is cut ("How Alarm Sound…"): it is the system's one-line inline title, not the app's own text held to one line as in LT1 (#599), and the Settings row that opens the page says it in full. In landscape the Delete All Data question shows its title and Delete, its message scrolls to its last line, and Cancel is clipped under Delete; it passes because a tap outside the question cancels, an equal way out, and no text is lost (the developer's decision, #261). Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT13 | T13 | passes | Quiet Hours with no schedule and with one, Quiet Now off and on, the Add Schedule sheet to its days, the holding banner on Now, My Day and Reminders, and How Quiet Hours Work. AX5, portrait, landscape and right to left (landscape), light and dark. Rows wrap; the sheet and banner scroll to their end. Edit Schedule, with its Schedule switch, Delete Schedule and its question, is LT19. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT14 | T14 | passes | Sharing on and off, the Turn Off Sharing sheet, Connections, a connection's page with its Delivery Mode menu, the Disconnect sheet to its button, an invited person's page, Invite Someone (with Pro, and the Pro screen without it), an invite received and its Connected sheet, Connection Ended, Apple Account Changed, and the paused and offline banners. AX5, portrait, landscape and right to left (landscape), light and dark. Rows wrap; long words hyphenate (Discon-nect); each sheet scrolls to its end. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT15 | T16 (accepting) | passes | A reminder from Riley Park that waits to be accepted (Ask me first): its note, Accept and Remove at full size, then its schedule, at AX5, portrait, landscape and right to left (landscape), light and dark. Once accepted it is the received details of LT4; Done, pause, tags and the share-status choice are LT5's, LT11's and LT9's (a received reminder's form). The change note and the Canceled note on the details page are LT19. Completes LT4's cell for T16. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT16 | T17 | passes | The Pro screen without and with Pro, to Buy Pro and Restore Purchases, and the Pro screen from Send To and Invite Someone on a receive-only connection, at AX5, portrait, landscape and right to left (landscape), light and dark. Text wraps; the screen scrolls to its buttons. The purchase sheet is the system's. Pending languages. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, light and dark); iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT17 | T11 | passes | The notification and the alarm are the system's and follow the system's text size; tapping one lands on the reminder's details, which LT4 covers. No run of its own: read from the code, with LT4's screens. Pending languages. | None of its own; LT4's: iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait) |
| LT18 | T1, T2, T12, T13, T14, T17 | passes | A sample at AX1 and at the default size: Welcome, New Reminder, Settings, a permission banner, the Pro screen, Quiet Hours, the Reminders filter and the keyboard sheets. Rows that sit side by side at the default size stack at AX1, as LT7 found for the tabs. Nothing overlaps at any size. | iPhone 15 Pro simulator, iOS 26.5 (portrait, AX1 and default); iPhone 15 simulator, iOS 27.2 (landscape, AX1) |
| LT19 | T2, T7, T13, T16 | passes | The iPhone check of what the simulator couldn't settle, at AX5 in portrait and landscape, light. New Reminder with the keyboard up in landscape: the title and what was typed read above the keyboard, the bar's Cancel and Add stay whole, and the form scrolls, narrowly, to every row; with the keyboard down every row to How It Nudges reads whole. New Tag in landscape: the whole name reads, and the hint scrolls into view above the keyboard (portrait is LT20). Edit Schedule (`quiet-hours-page` seed): the Schedule switch, Starts, Ends, the days, their note and Delete Schedule wrap in both orientations; the Delete This Schedule? question is a popover whose message scrolls to Delete, with no Cancel, and a tap outside it cancels, as on Delete All Data (LT12). A received reminder from the stand-in's Riley Park: the change note ("Riley Park changed this · Today at …", with each change) and the Canceled note wrap and read whole in both orientations. The notification banners are the system's (LT17). Completes T2, T13 and T16. Pending languages. | iPhone 15, iOS 27.2.1 (portrait and landscape, light) |
| LT20 | T7 | fails | New Tag in portrait at AX5, with the keyboard up: the name field stays one line, so a long name ("Garden and balcony chores") scrolls sideways as it is typed and its start can't be seen ("…alcony chores"). New Reminder's title wraps onto more lines instead. Rename Tag uses the same sheet. In landscape the whole name reads (LT19), and once saved the name wraps everywhere (LT3). Gap written out in #261. Pending languages. | iPhone 15, iOS 27.2.1 (portrait, light) |

### Dark Interface (DI)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |
| DI1 | All but T11's system screens | passes | The whole screenshot walk in the dark appearance at the default size, portrait (330 screens on each simulator): Welcome, Now with its cards, banners and empty state, My Day, Reminders (Mine and Sent), Tags and Tag details, every details page (own, Sent, received), New and Edit Reminder with their pages, menus, the Custom and End Repeat sheets and a nudging reminder's Locked rows, the Filter and Sort sheets, swipe tiles, every delete and Discard Changes question, Settings with every permission off and its banners, Default Pace and Default Alarm Sound with its question, Quiet Hours and Add Schedule, Sharing, Connections, a connection's page, Invite Someone, Disconnect, Apple Account Changed, Share Activity, the Pro screen and the four tutorials. Every screen, sheet, question and banner is dark; no light panel, no image without a dark variant, no fixed light color. Text uses the system's label colors and the design system's color tokens, each of which has a dark variant (all 13 in the asset catalog). The fixed colors are white glyphs on the colored tiles of the Settings rows, tags and people, and white step numbers on the accent in the tutorials; each sits on its own colored fill, not on the background, so none is a light panel. The bright accent fills (Done, Continue, Buy Pro) are buttons, not flashes. Contrast in dark, with and without Increase Contrast, including the white step numbers on the lighter dark accent, is Sufficient Contrast's (#262). Connection Ended is the Disconnect sheet's other mode, built the same way. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, dark) |
| DI2 | T2, T3, T9, T12, T14, T15, T16, T17 | passes | The screens the walk can't reach, shot in dark at AX5 by #261's temporary tests: Choose a New Time, Pause and Resume, a received reminder waiting and accepted, Invite Someone with Pro, a connection's Delivery Mode, the Pro screen from Settings and from Send To, Send a Test Nudge's Sent, the Delete All Data question, About and every tutorial page. All dark, as DI1. The invite received sheet was shot only in light; it uses only the system's colors (read from the code), as the sheets above do. | iPhone 15 simulator, iOS 27.2 (portrait, landscape and right to left in landscape, AX5, dark) |
| DI3 | T1, T11, T17 | passes | The launch screen sets no color, so the system shows `systemBackground`, which is dark in Dark Mode (Apple's UILaunchScreen docs, read with `apple-rag-mcp`): no white flash at launch. The notification, the permission prompts and the purchase sheet are the system's and follow Dark Mode. The alarm is the system's too, with two colors the app sets: its tint is the accent's dark variant in either appearance, and its Open button's text is black on that tint, so it is the same in light and dark and never a light panel. Tapping a notification or the alarm's Open lands on the reminder's details (DI1). The transitions between screens were not watched: stills can't show a flash, so the iPhone checks (#266, #267) watch for one. | None of its own; DI1's: iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, dark) |

### Differentiate Without Color Alone (WC)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |
| WC1 | All | passes | The walk's light shots at the default size (the 1.7.1 release run; no app code has changed since) converted to grayscale, and a sample of DI1's dark shots converted too. Every state is carried by more than color: the reminder statuses (Nudging, Coming up, Missed, Done, Paused, Skipped) are words, Done also has a checkmark; strengths are a pill with the word and a bar icon (the Now card's colored edge repeats it); nudge levels in How It Nudges are words (Normal, High, Urgent) with a bell or alarm icon; My Day's counts are numbers with words; the "Now" line on My Day is labelled; warnings and banners are text with an icon in an outlined box; badges are numbers; filter, sort, sound and day choices are checkmarks; segmented choices are a raised segment; switches show their state by the knob's position; a disabled button (save with no title, Reset with no change) is only dimmer, the system's way of showing a disabled control, which passes as a judgement (the developer's decision, #263); locked rows have a lock; swipe tiles have an icon and a word; the selected tab has a capsule behind it; page dots are positions; a receive-only connection's Pro badge is the word Pro. Nothing is lost in grayscale. | iPhone 15 simulator, iOS 27.2 (light); iPhone 15 Pro simulator, iOS 26.5 (dark) |
| WC2 | T11 | passes | The notification and the alarm are the system's; the reminder they land on is WC1's details page. | None of its own; WC1's: iPhone 15 simulator, iOS 27.2 (light); iPhone 15 Pro simulator, iOS 26.5 (dark) |
| WC3 | T2, T3, T9, T12, T14, T15, T16, T17 | passes | DI2's dark AX5 shots of the screens the walk can't reach, and the light shots of the invite received sheet, converted to grayscale: Choose a New Time, Pause and Resume, a received reminder waiting and accepted, a connection's Delivery Mode, Invite Someone with Pro, the Pro screen, Send To with a receive-only connection, Send a Test Nudge's Sent, the Delete All Data question, About and the tutorials. Each state reads as WC1 found: Paused, Waiting and Sent are words, strengths a pill with the word and bar icon, Delivery Mode's choice a word, the share-status switch its knob, the Pro badge the word Pro, the tutorial's page by its dots. Nothing is lost in grayscale. | iPhone 15 simulator, iOS 27.2 (portrait, AX5, dark; the invite received sheet light) |

### Sufficient Contrast (SC)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |
| SC1 | All | passes | The whole screenshot walk in light with Increase Contrast, Bold Text and Reduce Transparency on (#596's run: 328 screens on iOS 27.2, 327 on iOS 26.5; a list's number of scrolled shots depends on the time of day the walk runs, so counts differ between runs without a screen missing), every screen looked at, and each kind of text and control measured on the shots (ratio of the text's color to its background, WCAG's formula). With Increase Contrast, the system's colors and the design system's tokens reach their Increase Contrast variants: secondary text (a row's status, date and tags), section headings, footers, empty-state descriptions and swipe captions 5.33 to 5.97 (3.29 to 3.44 by default, SC3); tab labels 18.85; the accent as page dots on the grouped background 8.81, and as a checkmark on a row 10.47; a chosen segment's black text on its white segment 21; text on the accent (Done, Continue, Buy Pro) and the white glyphs on the colored tiles of Settings rows, tags and people at least 4.54; the switch's on fill 4.54 and its off track 4.45 (judged, SC5). The audit (`performAccessibilityAudit(for: .contrast)`, #259's harness) flagged text passing under the bars and sheet headers, which Reduce Transparency makes opaque, so those are noise; its other leads were measured, and each is a disabled or locked control (SC5) or one of SC6 to SC8. The same on both simulators. Everything passes but SC6 to SC8, recorded there. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light, the three settings on) |
| SC2 | All | passes | The whole walk in dark with the three settings on (326 screens on iOS 27.2, 327 on iOS 26.5; the counts differ as SC1's do; on iOS 27.2 the Reminders filter test failed a check of the walk's own after its last screen was taken, so no screen is missing), every screen looked at and measured as SC1. Secondary text (status, dates, tags) and section headings 7.11, footers and empty-state descriptions 8.48, a checkmark 10.17, chevrons and the switch's off track 4.95, menu and question text 4.77, tab labels 16.05, the accent 13.06, the colored status words and the negative token (Missed, Nudging, Off, "Add a title to save.") 8.09, the accent buttons' black text at least 10.97. The Quiet Hours empty hint, light's gap in SC7, is 5.32 in dark. A text field's placeholder is 4.26 (judged, SC5). The system's segmented control (Strength, Pace, Mine \| Sent, All Tags \| Any Tag; the app sets none of its colors) draws its chosen segment's white text on a lighter gray with Increase Contrast: 3.52 in a form's card and 4.85 on the background, against 4.84 by default (SC3), so it meets Apple's first route, the default, and Increase Contrast lowers it. The audit's leads were as SC1's: text passing under the bars and sheet headers, disabled controls, and the zero counts (SC6). Everything passes but SC6 and SC8, recorded there. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, dark, the three settings on) |
| SC3 | All | passes | The walk at the default settings, in light (the 1.7.1 release run on iOS 27.2, where no app code has changed since, and a run of this ticket's on iOS 26.5) and in dark (DI1's run, both simulators), measured as SC1. By default in light, secondary text (status, dates, tags) and empty-state descriptions are 3.44, section headings, footers and swipe captions 3.29, menu and question text 2.96, placeholders, chevrons and the switch's off track 1.72 (iOS 26.5 gives the same, except the delete question's text at 4.61 and headings at 3.20); in dark, menu text 3.31, placeholders and chevrons 2.40 to 2.48. These are the system's own colors, under 4.5:1 by default, so the app relies on Apple's second route: with Increase Contrast they reach SC1's and SC2's ratios. Primary text, the colored status words and the accent pass by default (the accent as page dots on the grouped background 6.04 in light and 10.12 in dark; as a checkmark on a row 6.74 and 8.29), and so does a chosen segment's text (21 in light, 4.84 in dark). SC6 and SC8 fail by default too, and SC7 in light. | iPhone 15 simulator, iOS 27.2, and iPhone 15 Pro simulator, iOS 26.5 (light and dark) (portrait, default size) |
| SC4 | T3, T4, T10, T12 | passes | Apple's second configuration for translucency: Increase Contrast and Bold Text on with Reduce Transparency off, in light and dark, for three walk tests that reach the translucent parts (Now with the tab bar over a scrolled list, a reminder's details with its glass Back and Edit buttons over scrolled content and its delete question, Settings with its glass buttons and the How It Nudges tutorial): 39 screens on each simulator, each appearance. Content shows through the bars, but the glass under the labels and glyphs stays light in light and dark in dark, with Increase Contrast's border: tab labels 16.0 to 20.5, Edit 16.6 to 20.7, the delete question 15.2 to 21. The one low spot is the system's status bar clock while bright content (a Done button) scrolls under the top edge: the system's, not the app's text, and only while scrolling, so not counted (the developer's decision, #262's Comments). | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light and dark, Increase Contrast and Bold Text on, Reduce Transparency off) |
| SC5 | T2, T3, T5, T6, T7, T10, T12, T15, T17 | passes | Judged by the developer (#262's Comments): a disabled control (a save checkmark with no title, Reset with nothing to reset, the tag sheet's Add with no name, All Tags \| Any Tag before a tag is chosen, Buy Pro while the store can't load, a tutorial's first-page back button, My Day's day buttons at either end) is exempt; a reminder's Locked rows while Nudging (their segmented choices 3.55 in light, 3.72 in dark, with the settings on) count as disabled; the system's delete question's message, 4.36 in light with the settings on on iOS 27.2 (4.65 on iOS 26.5), passes; placeholders, chevrons and the switch's off track at 4.45 in light, with the settings on, pass. A placeholder in dark with the settings on, 4.26, the system's own color as in light, passes too. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light and dark, the three settings on) |
| SC6 | T5 | fails | My Day's zero counts: a count of zero is a disabled button, which the system dims below `secondaryLabel`. The number and its word are 1.74 in light by default, 2.14 with the settings on, 2.48 in dark by default and 2.88 with the settings on, so neither route passes. The developer judged them text a person reads, not a disabled control (#262's Comments). A count above zero passes. The fix-ticket write-up is in #262's Comments. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light and dark, with and without the three settings) |
| SC7 | T13, T14 | fails | Two hints use SwiftUI's hierarchical `.secondary` style rather than `secondaryLabel`, and Increase Contrast doesn't raise it: the Quiet Hours empty hint is 3.89 in light by default and 3.87 with the settings on (5.32 in dark, which passes). Invite Someone's suggested addresses use the same style; the walk can't reach that list, so it's judged from the code (the developer's decision, #262's Comments). The fix-ticket write-up is in #262's Comments. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light and dark, with and without the three settings); code for Invite Someone |
| SC8 | T12 | fails | The tutorials' step numbers are fixed white on the accent: 6.74 in light by default and 10.47 with Increase Contrast, but 1.68 in dark by default and 1.19 with Increase Contrast, where the accent is light. The design system's OnAccent token (black in dark) would give 12.49 and 17.71. The tutorials open only from Settings. The fix-ticket write-up is in #262's Comments. | iPhone 15 simulator, iOS 27.2; iPhone 15 Pro simulator, iOS 26.5 (portrait, default size, light and dark, with and without the three settings) |
| SC9 | T2, T3, T9, T14, T15, T16, T17 | passes | The screens the walk can't reach (Choose a New Time, Pause and Resume, a received reminder waiting and accepted, Invite Someone, a connection's Delivery Mode, the Pro screen from Settings and Send To, Send a Test Nudge's Sent, the Delete All Data question), judged from the code and #261's default-setting shots (the developer's decision, #262's Comments): they use the same system colors and design-system tokens as the walk's screens, which pass with Increase Contrast (SC1, SC2). The one exception found is Invite Someone's suggested addresses (SC7). | Code; #261's shots, iPhone 15 simulator, iOS 27.2 |
| SC10 | T1, T11, T17 | passes | The notification, the permission prompts, the alarm and the purchase sheet are the system's, drawn with its own colors. The alarm's two app colors are its tint, the accent's dark variant, and its Open button's black text on it (DI3): 12.49, the on-accent pair. | Code; DESIGN.md's contrast table |

### Reduced Motion (RM)

| Ref | Tasks | Result | What was checked and seen | Ran on |
| --- | --- | --- | --- | --- |
| RM1 | T5 to T8, T10 | fails | The app's own animations that carry meaning (inventory rows 1 to 3), read from the code and watched in screen recordings of part of the walk with Reduce Motion on, and My Day again with it off. Reduce Motion was turned on through the simulator's accessibility setting; My Day shows it took: with it on, Next Day changes the day in one frame at 30 fps; with it off, the page slides for about 0.3 s. A Tags row that leaves under its Delete question changes in one frame too, and the code turns off the Reminders rows' and the Tags rows' animation the same way. The day change is a move between pages and a row leaving is a status change, so the criteria ask for a dissolve, not removal (Criteria, Reduced Motion): with Reduce Motion on the motion is removed outright. The fix-ticket write-up is in #265's Comments. | iPhone 15 simulator, iOS 27.2 (portrait, default size, light) |
| RM2 | All | untested | The system's transitions (inventory rows 6 to 9): pushing a page, presenting and dismissing a sheet or the onboarding cover, alerts and questions, menus. In the recording with Reduce Motion on, a push still slides the new page in while the old one moves a shorter way and dims (two speeds), and a sheet still slides down with the screen behind it growing back from its shrunk card (scaling). Apple's pages leave open whether these count against an app (Criteria, Reduced Motion), and iOS has its own setting, Prefer Cross-Fade Transitions, that the simulator recording didn't set. The iPhone has to see each with Reduce Motion on, and with Prefer Cross-Fade Transitions on and off. Alerts, questions and menus weren't pulled from the recording. The alarm, notifications, permission prompts, the purchase sheet, the contact picker and Messages are the system's (as LT17 and DI3 found). | iPhone 15 simulator, iOS 27.2 (portrait, default size, light) |
| RM3 | All | untested | The system's controls the app uses (inventory rows 10 to 14, and row 1's swipe), from the code only: My Day's paging, which snaps the nearest day into place when a swipe ends, the tab bar, which the app sets to minimize when a list scrolls down (a scaling, one of the named triggers), Liquid Glass buttons and My Day's day buttons that react to a press, spinners while the store loads, an invite is prepared and Pro is bought (spinning, named), switches, pickers and the search field. Apple's docs say nothing on how Liquid Glass or the tab bar's minimizing respond to Reduce Motion. The walk's scrolls didn't minimize the tab bar with Reduce Motion on or off, so the recording doesn't show it: the iPhone has to scroll a long list down and up with Reduce Motion on, and press the glass buttons. | Code only; iPhone 15 simulator, iOS 27.2, for the tab bar |
| RM4 | T3, T4, T6, T8, T12 to T16 | passes | The app's other motion (inventory rows 4 and 5), from the same recordings and the code. The tutorials' Next and Back slide the whole page sideways for about 0.4 s with Reduce Motion on: the code animates them whatever the setting. That slide is on one axis, at one speed, follows the person's own tap and shows a move to the next page; it is none of Apple's named triggers (depth, scaling, spinning, vortex, multi-axis or multi-speed motion), so it passes. On Reminders and Sent, filters, Sort and search redraw at once with either setting; Now, Sent and the details change without animation. Nothing moves by itself: no animated symbol, no carousel, and the minute's update redraws text without motion. | iPhone 15 simulator, iOS 27.2 (portrait, default size, light) |

#### Animation inventory

#265 lists every animation, transition and moving symbol here; #267 works through it on the iPhone. Rows 1 to 5 are the app's own; the rest are the system's.

| # | Screen | Animation | Tasks | With Reduce Motion on | iPhone check |
| --- | --- | --- | --- | --- | --- |
| 1 | My Day | Previous Day, Next Day and Today slide the pages sideways to the day. A swipe moves the pages under the finger, and the system's paging snaps the nearest day into place when it ends. | T5 | Buttons: removed, not dissolved; the day changes at once (code; seen, RM1, a gap). Swipe: the system's snap, not watched (RM3). | Tap Next Day and Today: no slide. Swipe a day part way and let go: watch the snap. |
| 2 | Reminders, Mine | A row that leaves (Done, Delete, or the minute taking it out of the filter) closes up. | T6, T8, T10 | Removed, not dissolved (code; RM1, a gap). | Mark a Nudging row Done in a filtered list: the row goes at once. |
| 3 | Tags tab | A row that leaves closes up, a Sort choice, filter or search slides the rows to their places, and the last tag's delete swaps in the empty state. | T7 | Removed, not dissolved (code; a row leaving seen in one frame, RM1, a gap). | Sort the tags: rows jump to their places. |
| 4 | Tutorial sheets (How It Nudges, How Quiet Hours Work, How Sharing Works, How Alarm Sounds Work) | Next and Back slide the whole page sideways, about 0.4 s. A swipe moves the page under the finger. | T12, T13, T14 | Unchanged: the code animates them whatever the setting (seen, RM4). One axis, one speed: passes. | Next and Back: confirm it is one sideways slide, with no scaling or depth. |
| 5 | Reminders, Sent: filters, Sort, search, Clear Filters; Now and the details | The list or screen redraws. | T3, T4, T6, T8, T15, T16 | None, with either setting (code; RM4). | None. |
| 6 | Every pushed page: details, Tag details, the form's pages, Settings' pages, Connections, a connection | The system's push: the new page slides in, the old one moves a shorter way and dims. | T2, T3, T4, T6, T7, T11 to T17 | Unchanged (seen, RM2). | Open a reminder's details, with Prefer Cross-Fade Transitions on and off. |
| 7 | Every sheet (New and Edit Reminder, Filter, Add Schedule, Invite, Disconnect, tutorials, Pro from Send To, Choose a New Time) and the onboarding cover | The system's: slides up, and the screen behind shrinks to a card. | T1 to T3, T5 to T7, T9, T12 to T17 | Unchanged (seen, RM2). | Open and close New Reminder, and watch the screen behind. |
| 8 | Alerts and questions (Delete, Discard Changes, Delete All Data, Disconnect) | The system's: appears in place. | T3, T10, T12, T14, T15 | Not watched (RM2). | Delete a reminder from its details. |
| 9 | Menus (Filter, Sort, Repeat, strength, pace) | The system's: the menu grows out of its button. | T2, T5, T6, T7, T15 | Not watched (RM2). | Open the Sort menu. |
| 10 | Tab bar | Minimizes when a list scrolls down; the selected tab's capsule moves between tabs. | All | Not seen: the walk's scrolls didn't minimize it with either setting (RM3). | Scroll Reminders down and up; switch tabs. |
| 11 | Toolbar and prominent buttons; My Day's day buttons | Liquid Glass reacts to a press. | All | System's, not watched (RM3). | Press and hold Next Day. |
| 12 | Store loading (every tab), Invite Someone, the Pro screen | The system's spinner, while waiting. | T1, T14, T17 | System's, not watched (RM3). | Invite Someone: watch the spinner. |
| 13 | Switches, date and time pickers, Mine \| Sent, the search field, the keyboard, swipe tiles, the large title | The system's controls; swipe tiles and the large title follow the finger. | All | System's (RM3). | None beyond rows 6 to 12. |
| 14 | The alarm, notifications, permission prompts, the purchase sheet, the contact picker, Messages | The system's screens. | T1, T11, T14, T17 | System's (RM2). | None. |
