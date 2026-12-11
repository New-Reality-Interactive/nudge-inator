import SwiftUI
import UIKit

/// With Reduce Motion on, motion that carries meaning (a move to another day, a row leaving a list)
/// is replaced with a dissolve rather than removed (#605, Apple's Reduced Motion criteria). A List
/// closes the gap a row leaves by moving the rows below it up, whatever transition the row has, so
/// the dissolve is UIKit's cross-dissolve of the whole window: the screen as it was fades into the
/// screen as it is, with nothing moving.
enum ReduceMotion {
    /// About as long as the slide it stands in for.
    static let duration: TimeInterval = 0.3

    /// Cross-dissolves the foreground window into whatever this run of the main loop changes on it.
    /// The change itself must not be animated, or it would still move under the fade.
    @MainActor
    static func crossDissolveScreen() {
        guard let window = UIWindow.foregroundKey else { return }
        UIView.transition(
            with: window,
            duration: duration,
            options: [.transitionCrossDissolve, .allowUserInteraction],
            animations: {}
        )
    }
}

extension View {
    /// A change of `value` animates, or with Reduce Motion on cross-dissolves the screen with nothing
    /// moving (`ReduceMotion`).
    func animatesOrDissolves(value: some Equatable) -> some View {
        animatesOrDissolves(value: value, unlessChanged: true)
    }

    /// As `animatesOrDissolves(value:)`, except that with Reduce Motion on a change of `value` that
    /// comes with a change of `context` (a sort, filter or search the person chose) is left alone,
    /// without a dissolve.
    func animatesOrDissolves(value: some Equatable, unlessChanged context: some Equatable) -> some View {
        modifier(AnimatesOrDissolves(value: value, context: context))
    }
}

private struct AnimatesOrDissolves<Value: Equatable, Context: Equatable>: ViewModifier {
    let value: Value
    let context: Context

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Change: Equatable {
        let value: Value
        let context: Context
    }

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? nil : .default, value: value)
            .onChange(of: Change(value: value, context: context)) { old, new in
                if reduceMotion, old.value != new.value, old.context == new.context {
                    ReduceMotion.crossDissolveScreen()
                }
            }
    }
}
