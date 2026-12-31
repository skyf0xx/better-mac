import Foundation

/// Looks up private macOS functions while running, so one that disappears costs a feature instead of the launch.
enum PrivateSymbol {
    private static let skyLight = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    private static let services = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"

    static func find<Function>(_ name: String, as type: Function.Type) -> Function? {
        for library in [skyLight, services] {
            if let handle = dlopen(library, RTLD_LAZY), let symbol = dlsym(handle, name) {
                return unsafeBitCast(symbol, to: type)
            }
        }
        return nil
    }
}
