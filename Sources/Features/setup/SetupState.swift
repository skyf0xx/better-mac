import DeskCore
import DeskRuntime
import Foundation

/// What this launch has to do, from where the app is and what earlier launches did.
@MainActor
struct SetupState {
    private static let key = "setup-done"
    private static let unfinishedKey = "setup-unfinished"
    private static let featuresKey = "features-shown"
    /// `open "build/Better Mac.app" --args -runInPlace YES`
    private static let inPlaceArgument = "runInPlace"

    let settings: SettingsStore

    var plan: SetupPlan {
        SetupPlan(
            place: InstallPlace(appPath: Product.app.path, home: URL.homeDirectory.path),
            runsInPlace: UserDefaults.standard.bool(forKey: Self.inPlaceArgument),
            wasConfigured: (try? settings.load(Bool.self, for: Self.key)) == true, hasAccessibility: Permission.accessibility.isGranted
        )
    }

    /// The setup window is open. Losing this costs one click, so errors are ignored.
    var isUnfinished: Bool {
        get { (try? settings.load(Bool.self, for: Self.unfinishedKey)) == true }
        nonmutating set {
            if newValue { try? settings.save(true, for: Self.unfinishedKey) } else { try? settings.remove(Self.unfinishedKey) }
        }
    }

    /// True once. An error only means the list is not offered, and the menu still has it.
    func takeFeaturesOffer() -> Bool {
        guard (try? settings.load(Bool.self, for: Self.featuresKey)) != true else { return false }
        return (try? settings.save(true, for: Self.featuresKey)) != nil
    }

    func markConfigured() throws { try settings.save(true, for: Self.key) }
    /// Makes the next install start from the beginning.
    func forget() throws {
        try settings.remove(Self.key)
        try settings.remove(Self.featuresKey)
    }
}
