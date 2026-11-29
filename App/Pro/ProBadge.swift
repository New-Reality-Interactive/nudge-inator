import SwiftUI

/// The Pro badge (the mockup `2026-11-28-pro-screen`, its Pro badge state): an outlined capsule
/// reading Pro, in caption and secondary text with the strength badge's neutral border. On Send To,
/// for a person without Pro, it stands in every Connection's row in place of a checkmark (#540).
struct ProBadge: View {
    var body: some View {
        Text("Pro", comment: "The badge on a Send To row the person can't send to without Pro. Also what VoiceOver reads after the person's name.")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color(uiColor: .secondaryLabel))
            .padding(.vertical, Design.Size.badgeVerticalPadding)
            .padding(.horizontal, Design.Spacing.s2)
            .overlay(Capsule().strokeBorder(Color.neutral))
    }
}

#if DEBUG
#Preview("Badge") {
    List {
        HStack {
            Text(verbatim: "Sam Okafor")
            Spacer()
            ProBadge()
        }
    }
}
#endif
