import SwiftUI

/// First launch (the mockup's `onboardSheet`): how nudges reach you, then one Continue that raises
/// the notification prompt and then the alarm prompt. No close or cancel: the HIG's pre-alert
/// screen has one button and always leads to the system prompt. Presented as a full-screen cover,
/// which scrolls, so it works in landscape and at the largest text size.
struct OnboardingView: View {
    let step: AppModel.Onboarding
    /// While the prompts are up, so a second tap does nothing.
    let isAsking: Bool
    let continueToPrompts: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.s5) {
                title
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                switch step {
                case .welcome: WelcomeFeatures(place: .onboarding)
                case .alarmsOnly: WelcomeFeature.ringsAsAlarms.view(on: .onboarding)
                }
                Button(action: continueToPrompts) {
                    Text("Continue", comment: "Onboarding: the only button, which goes on to the system's permission prompts.")
                        .fontWeight(.semibold)
                        .prominentButtonLabel()
                        .frame(maxWidth: .infinity, minHeight: Design.Spacing.rowMin)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isAsking)
            }
            .padding(.horizontal, Design.Spacing.s5)
            .padding(.vertical, Design.Spacing.s5)
            // The readable column as a plain frame, not `centeredInReadableColumn()`: in this
            // full-screen cover at the largest text size, that modifier's measured margin never
            // settled while the phone turned, and the app hung until iOS stopped it (#555).
            .frame(maxWidth: Design.Spacing.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemBackground))
        // Belt and braces: a full-screen cover has no swipe to dismiss, and Apple's docs don't
        // say it can't gain one.
        .interactiveDismissDisabled()
    }

    private var title: Text {
        switch step {
        case .welcome:
            Text("Welcome to \(Bundle.appDisplayName)", comment: "Onboarding: the title of the first-launch screen. The placeholder is the app's name.")
        case .alarmsOnly:
            Text("Alarms for Urgent Nudges", comment: "Onboarding: the title of the screen before the alarm prompt, when only alarms are still to be asked for.")
        }
    }
}

/// The welcome's four points. The How It Nudges sheet's first page lists them too, so they can be
/// found again (HIG, Onboarding; #470).
struct WelcomeFeatures: View {
    let place: WelcomeFeature.Place

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.s5) {
            ForEach(WelcomeFeature.allCases, id: \.self) { $0.view(on: place) }
        }
    }
}

enum WelcomeFeature: CaseIterable {
    case nudgesUntilDone
    case ringsAsAlarms
    case chooseWhatBreaksThrough
    case staysOnYourIPhone

    /// Where the points show. How It Nudges is where a person who updated learns what changed,
    /// since the app has no What's New screen, so only it adds a note to a point (#459).
    enum Place {
        case onboarding
        case howItNudges
    }

    func note(on place: Place) -> LocalizedStringResource? {
        switch (self, place) {
        case (.ringsAsAlarms, .howItNudges):
            LocalizedStringResource("Choose the sound alarms ring with in Settings, under Default Alarm Sound, and for each reminder, under Sound on its form.", comment: "How It Nudges only, not onboarding: under the point \"Urgent nudges ring as alarms\". Default Alarm Sound is the Settings row, and Sound is the reminder form's row.")
        default:
            nil
        }
    }

    func view(on place: Place) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.s4) {
            Image(systemName: symbol)
                .font(.title2)
                // Not the accent, which the mockup uses: DESIGN.md keeps it for things you can tap.
                .foregroundStyle(Color(uiColor: .secondaryLabel))
                .frame(minWidth: Design.Spacing.s5 + Design.Spacing.s4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                Text(title).font(.headline)
                Group {
                    Text(text)
                    if let note = note(on: place) { Text(note) }
                }
                .font(.subheadline)
                .foregroundStyle(Color(uiColor: .secondaryLabel))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Also the How It Nudges sheet's row for the point (#470).
    var symbol: String {
        switch self {
        case .nudgesUntilDone: "bell"
        case .ringsAsAlarms: "alarm"
        case .chooseWhatBreaksThrough: "moon.fill"
        case .staysOnYourIPhone: "lock"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .nudgesUntilDone: LocalizedStringResource("Nudges until you're done", comment: "Onboarding and How It Nudges: the title of the first point.")
        case .ringsAsAlarms: LocalizedStringResource("Urgent nudges ring as alarms", comment: "Onboarding and How It Nudges: the title of the point about alarms.")
        case .chooseWhatBreaksThrough: LocalizedStringResource("You choose what breaks through", comment: "Onboarding and How It Nudges: the title of the point about Break Through Focus.")
        case .staysOnYourIPhone: LocalizedStringResource("Stays on your iPhone", comment: "Onboarding and How It Nudges: the title of the point about privacy.")
        }
    }

    var text: LocalizedStringResource {
        switch self {
        case .nudgesUntilDone:
            LocalizedStringResource("Reminders keep coming back until you tap Done: at a steady pace, or more often and more insistently.", comment: "Onboarding and How It Nudges: under \"Nudges until you're done\".")
        case .ringsAsAlarms:
            LocalizedStringResource("When it really matters, your iPhone rings and vibrates like an alarm, even on silent and in a Focus. Stopping the alarm only quiets it: the next nudge still comes, and only Done ends the reminder.", comment: "Onboarding and How It Nudges: under \"Urgent nudges ring as alarms\".")
        case .chooseWhatBreaksThrough:
            LocalizedStringResource("Each Gentle or Firm reminder has a Break Through Focus switch. Turn it off and a Focus can hold its nudges, and nothing rings. Relentless always breaks through.", comment: "Onboarding and How It Nudges: under \"You choose what breaks through\".")
        case .staysOnYourIPhone:
            LocalizedStringResource("Your own reminders stay on this iPhone. Reminders you send or receive via an approved share, go through your iCloud. There's no account and no server of ours involved.", comment: "Onboarding and How It Nudges: under \"Stays on your iPhone\".")
        }
    }
}

#Preview("Welcome") {
    OnboardingView(step: .welcome, isAsking: false) {}
}

#Preview("Welcome, largest text, dark") {
    OnboardingView(step: .welcome, isAsking: false) {}
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}

#Preview("Alarms only") {
    OnboardingView(step: .alarmsOnly, isAsking: false) {}
}
