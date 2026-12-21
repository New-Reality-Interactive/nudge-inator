import SwiftUI

/// A choice in a list, with a checkmark when it's chosen: a tag on
/// the Tags page. VoiceOver reads it as selected, so the checkmark isn't the only signal.
struct CheckmarkRow: View {
    let title: Text
    let isChecked: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            CheckmarkLabel(title: title, isChecked: isChecked)
        }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .rowPressHighlight()
    }
}

/// A `CheckmarkRow` for a choice that turns on and off on its own, as a day of the week does.
/// VoiceOver is given a switch for it: a button with the toggle and selected traits said "On" for
/// a day just turned off (#640).
struct CheckmarkSwitchRow: View {
    let title: Text
    /// Writing it may be refused, as for a repeat's last day, which stays on.
    @Binding var isOn: Bool

    var body: some View {
        CheckmarkRow(title: title, isChecked: isOn) {
            isOn.toggle()
        }
        .accessibilityRepresentation {
            Toggle(isOn: $isOn) { title }
        }
    }
}

/// A choice's title with a checkmark when it's chosen: a `CheckmarkRow`'s. Whatever holds it marks it
/// selected for VoiceOver.
struct CheckmarkLabel: View {
    let title: Text
    let isChecked: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack {
            // Not the button's tint. A set style isn't dimmed when disabled, so a locked row takes
            // DESIGN.md's secondary label (ticket 16).
            title
                .foregroundStyle(Color(uiColor: isEnabled ? .label : .secondaryLabel))
            Spacer()
            if isChecked {
                Image(systemName: "checkmark")
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
        }
    }
}

#Preview {
    List {
        CheckmarkRow(title: Text(verbatim: "#home"), isChecked: true) {}
        CheckmarkRow(title: Text(verbatim: "#money"), isChecked: false) {}
    }
}
