import SwiftUI

/// The Pro screen in a sheet of its own, with Cancel to close it: what Invite Someone opens for a
/// person without Pro who already holds their Free connection (#477).
struct ProSheet: View {
    let pro: ProModel

    var body: some View {
        NavigationStack {
            ProScreen(pro: pro)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        DiscardingCancelButton(hasChanges: false)
                    }
                }
        }
    }
}
