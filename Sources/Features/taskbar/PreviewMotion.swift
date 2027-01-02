import AppKit
import SwiftUI

/// How the previews move. Every part of one change uses the same time and curve, so the cards stay in step with the panel.
@MainActor
enum PreviewMotion {
    static let change = 0.35
    static let dismissal = 0.25
    static let press = 0.12
    /// Above 1, everything plays slower. Only the playground changes it.
    static var slowdown = 1.0

    static func duration(_ seconds: Double) -> Double {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : seconds * slowdown
    }

    /// For the cards.
    static var animation: Animation? {
        let time = duration(change)
        return time > 0 ? .timingCurve(0.3, 0, 0.2, 1, duration: time) : nil
    }

    /// For the panel.
    static func run(_ seconds: Double, _ changes: () -> Void, then finish: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration(seconds)
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
            changes()
        } completionHandler: {
            MainActor.assumeIsolated(finish)
        }
    }
}
